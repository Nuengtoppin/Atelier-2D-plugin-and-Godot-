@tool
extends RefCounted

const Art=preload("../runtime/art.gd")
const FX=preload("../runtime/effects.gd")
const Gesture=preload("gesture.gd")
const GOLD=Color("#ffb86b")
const MINT=Color("#70e3bf")
const DIM=Color("#879fb780")

var host
var nodes
var pending={}
var candidates=[]
var hover={}
var pointer=Vector2.ZERO
var pressed=false

func setup(ui):
	nodes=ui
	host=ui.host

func current(node,s):
	return is_instance_valid(node) and node is Art and node.is_inside_tree() and node.owner==EditorInterface.get_edited_scene_root() and is_instance_valid(node.figure) and node.figure==host.rig.root and is_instance_valid(s) and node.document.get("shapes",[]).has(s) and s.curve and s.point_ids.size()==s.curve.point_count and not host.workspace.layers.protected(node) and node.is_visible_in_tree()

func source_ok():
	if pending.is_empty() or not host.workspace.enabled.button_pressed or not nodes.usable() or not host.workspace.layers.pose_lock_reason().is_empty():return false
	var a=pending.art
	var s=pending.shape
	return current(a,s) and nodes.art==a and a==host.chosen and nodes.active>=0 and a.document.shapes[nodes.active]==s and s.point_ids.find(pending.id)==pending.index and not a.effects.has("slide")

func valid_targets(mode,a):
	var result=[]
	var seen_meshes={}
	for n in a.figure.find_children("*","Node2D",true,false):
		if not n is Art or n==a or not FX.safe(a,n):continue
		for s in n.document.get("shapes",[]):
			if not current(n,s) or s.curve.point_count<2:continue
			if mode==FX.MESH:
				var mesh=FX.MeshAnchor.mesh_for(a,n)
				if mesh and not seen_meshes.has(mesh) and not host.workspace.layers.protected(mesh,true):
					seen_meshes[mesh]=true
					result.append({"node":n,"shape":s,"mesh":mesh})
				continue
			n.refresh_values()
			var xf=n.get_viewport_transform()*n.global_transform*s.matrix
			if absf(xf.determinant())<0.000001:continue
			var marks=[]
			var path=xf*n.before_warp(s,marks if mode==FX.POINT else null)
			if path.size()<2:continue
			var data={"node":n,"shape":s,"path":path}
			if mode==FX.POINT:
				var pts=[]
				for i in marks.size():
					var index=roundi(marks[i])
					if absf(marks[i]-index)>0.00001 or index<0 or index>=s.point_ids.size():continue
					if Gesture.joined(s) and index==s.curve.point_count-1:continue
					if s.point_ids.count(s.point_ids[index])!=1:continue
					pts.append({"point":path[i],"id":s.point_ids[index]})
				if pts.is_empty():continue
				data.points=pts
			elif mode==FX.ZONE:
				if not s.closed:continue
				var poly=FX.zone_polygon(path)
				if poly.is_empty():continue
				data.poly=poly
			result.append(data)
	return result

func start(a,s,i,mode):
	cancel()
	if not current(a,s) or not nodes.usable() or not host.workspace.layers.pose_lock_reason().is_empty() or i<0 or i>=s.point_ids.size() or s.point_ids.count(s.point_ids[i])!=1 or absf(nodes.matrix().determinant())<0.000001:return
	if a.effects.has("slide"):
		nodes.info.text="У рисунка уже есть точечная связь. Снимите её во «Влияниях»."
		return
	for token in a.parameters:
		if a.parameters[token].get("channels",{}).has("slide"):
			nodes.info.text="Ход уже управляется параметром. Сначала снимите его назначение."
			return
	pending={"art":a,"shape":s,"index":i,"id":s.point_ids[i],"mode":mode}
	candidates=valid_targets(mode,a)
	pointer=nodes.matrix()*s.curve.get_point_position(i)
	if candidates.is_empty():
		cancel("Нет подходящей направляющей в этой Figure.")
		return
	nodes.info.text="Связь: наведите на "+("узел" if mode==FX.POINT else "контур" if mode==1 else "внутренность выпуклой зоны")+"; ЛКМ/отпустить · Esc отмена."
	if mode==FX.MESH:nodes.info.text="Выберите точку внутри подсвеченной треугольной сетки · Esc отмена."
	host.update_overlays()

func cancel(message=""):
	pending={}
	candidates=[]
	hover={}
	pressed=false
	if message!="":nodes.info.text=message
	if is_instance_valid(host):host.update_overlays()

func target_at(pos):
	var best=12.0
	var result={}
	for candidate in candidates:
		var n=candidate.node
		var s=candidate.shape
		if not current(n,s):continue
		var mode=pending.mode
		if mode==FX.MESH:
			var mesh=FX.MeshAnchor.mesh_for(pending.art,n)
			if not mesh or mesh!=candidate.mesh or host.workspace.layers.protected(mesh,true):continue
			var xf=mesh.get_viewport_transform()
			if absf(xf.determinant())<0.000001:continue
			var anchor=FX.MeshAnchor.capture(mesh,xf.affine_inverse()*pos)
			if not anchor.is_empty():result={"node":n,"shape":s,"point":pos,"mesh":mesh,"anchor":anchor}
		elif mode==FX.POINT:
			for mark in candidate.points:
				var d=mark.point.distance_to(pos)
				if d<best:
					best=d
					result={"node":n,"shape":s,"point":mark.point,"id":mark.id}
		elif mode==1:
			var hit=FX.project(candidate.path,pos,-1)
			var d=hit.point.distance_to(pos)
			if d<best:
				best=d
				result={"node":n,"shape":s,"point":hit.point,"travel":hit.fraction}
		elif mode==FX.ZONE:
			if Geometry2D.is_point_in_polygon(pos,candidate.poly):
				# Prefer the last (drawn on top) candidate when zones overlap.
				result={"node":n,"shape":s,"point":pos}
	return result

func bind(target):
	if not source_ok() or target.is_empty() or not current(target.node,target.shape) or not FX.safe(pending.art,target.node):return false
	var a=pending.art
	var s=pending.shape
	var t=target.shape
	var mode=pending.mode
	if mode==FX.POINT and t.point_ids.count(target.get("id",""))!=1:return false
	if mode==FX.ZONE:
		var fresh=target.node.global_transform*t.matrix*target.node.before_warp(t)
		if not t.closed or FX.zone_polygon(fresh).is_empty():return false
	var data=a.effects.duplicate(true)
	if not data.has("orders"):data.orders={}
	data.orders[s.svg_id]=FX.ids(a,s)
	var rule={"source":s.svg_id,"guide":t.svg_id,"count":s.curve.point_count,"index":pending.index,"anchor_id":pending.id,"mode":mode,"radius":1,"lo":0.0,"hi":100.0,"priority":50,"strength":100.0,"enabled":true}
	if mode==FX.POINT:rule.target_id=target.id
	var mesh_data={}
	var prior_mesh_data={}
	if mode==FX.MESH:
		var mesh=FX.MeshAnchor.mesh_for(a,target.node)
		if not mesh or mesh!=target.mesh or host.workspace.layers.protected(mesh,true):return false
		prior_mesh_data=mesh.skin_data
		mesh_data=prior_mesh_data.duplicate(true)
		if mesh_data.get("mesh_anchor_id","")=="":mesh_data.mesh_anchor_id=Resource.generate_scene_unique_id()+"_"+str(Time.get_ticks_usec())
		rule.mesh_anchor=target.anchor.duplicate(true)
		rule.mesh_anchor.id=mesh_data.mesh_anchor_id
		rule.mesh_anchor.owner=a.figure.get_path_to(mesh)
	data.slide=rule
	var undo=host.get_undo_redo()
	undo.create_action("Связь узла",UndoRedo.MERGE_DISABLE,a)
	if mode==FX.MESH and mesh_data!=prior_mesh_data:
		undo.add_do_property(target.mesh,"skin_data",mesh_data)
		undo.add_undo_property(target.mesh,"skin_data",prior_mesh_data)
	undo.add_do_property(a,"slide_guide",target.node)
	undo.add_do_property(a,"effects",data)
	undo.add_undo_property(a,"slide_guide",a.slide_guide)
	undo.add_undo_property(a,"effects",a.effects)
	if mode==1:
		undo.add_do_property(a,"slide_position",100.0*target.travel)
		undo.add_undo_property(a,"slide_position",a.slide_position)
	undo.commit_action()
	host.effect_context.schedule()
	return true

func input(e):
	if pending.is_empty():return false
	if not source_ok():
		cancel("Связь отменена: изменился рисунок или режим.")
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel("Связь отменена.")
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
		if e.pressed:cancel("Связь отменена.")
		return true
	if e is InputEventMouseMotion:
		pointer=e.position
		hover=target_at(pointer)
		if not hover.is_empty() and pending.mode==FX.MESH:nodes.info.text="Сетка: %s · треугольник %d · ЛКМ отпустить"%[hover.mesh.name,hover.anchor.at/3+1]
		elif not hover.is_empty():nodes.info.text="Цель: %s / %s · отпустите ЛКМ"%[hover.node.name,hover.shape.svg_id]
		else:nodes.info.text="Наведите на подсвеченную цель · Esc отмена."
		host.update_overlays()
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			pressed=true
			pointer=e.position
			hover=target_at(pointer)
		elif pressed:
			pointer=e.position
			candidates=valid_targets(pending.mode,pending.art)
			hover=target_at(pointer)
			if bind(hover):cancel("Связь сохранена. ПКМ по кольцу → свойства / снять.")
			else:
				pressed=false
				nodes.info.text="Укажите подходящую цель; Esc отменяет."
		host.update_overlays()
		return true
	return false

func draw(overlay,shape,transform):
	if not pending.is_empty():
		if not source_ok():return
		var a=transform*shape.curve.get_point_position(pending.index)
		for c in candidates:
			if not current(c.node,c.shape):continue
			if pending.mode==FX.MESH:
				var mesh=FX.MeshAnchor.mesh_for(pending.art,c.node)
				if not mesh or mesh!=c.mesh:continue
				var pts=mesh.get_viewport_transform()*mesh.global_transform*mesh.field.posed
				for e in mesh.field.edges:overlay.draw_line(pts[e.x],pts[e.y],DIM,1.0,true)
			elif pending.mode==FX.POINT:
				for mark in c.points:overlay.draw_arc(mark.point,6,0,TAU,20,DIM,1.3,true)
			else:overlay.draw_polyline(c.path,DIM,1.4,true)
		var dest=hover.get("point",pointer)
		overlay.draw_dashed_line(a,dest,MINT,1.5,7.0)
		overlay.draw_arc(a,10,0,TAU,24,GOLD,2.0,true)
		if not hover.is_empty():overlay.draw_arc(dest,9,0,TAU,24,MINT,2.2,true)
		return
	var r=nodes.art.effects.get("slide",{})
	if r.get("source")!=shape.svg_id or r.get("count")!=shape.curve.point_count or r.get("index",-1)<0 or r.index>=shape.point_ids.size() or r.get("anchor_id")!=shape.point_ids[r.index]:return
	var a=transform*shape.curve.get_point_position(r.index)
	var data=FX.solve(nodes.art,shape,r.index)
	overlay.draw_arc(a,10,0,TAU,24,GOLD if r.enabled and data.warning=="" and not data.blocked else DIM,1.8,true)
	if data.has("end"):
		var b=nodes.art.get_viewport_transform()*data.end
		overlay.draw_dashed_line(a,b,GOLD,1.3,6.0)
		overlay.draw_arc(b,7,0,TAU,24,GOLD,1.3,true)
