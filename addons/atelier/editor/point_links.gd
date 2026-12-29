@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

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

# Use the same preview layer and per-path visibility as canvas selection.
static func visible_path(node, s) -> bool:
	return s.ink_visible and s.png.is_empty() and (node.preview_layer.is_empty() or (not s.layers.is_empty() and s.layers[0] == node.preview_layer))

func current(node,s):
	return is_instance_valid(node) and node is Art and node.is_inside_tree() and node.owner==EditorInterface.get_edited_scene_root() and is_instance_valid(node.figure) and node.figure==host.rig.root and is_instance_valid(s) and node.document.get("shapes",[]).has(s) and visible_path(node,s) and s.curve and s.point_ids.size()==s.curve.point_count and not host.workspace.layers.protected(node) and node.is_visible_in_tree()

func source_ok():
	if pending.is_empty() or not host.workspace.enabled.button_pressed or not host.workspace.layers.pose_lock_reason().is_empty():return false
	var a=pending.art
	var s=pending.shape
	if not current(a,s) or s.point_ids.find(pending.id)!=pending.index or a.effects.has("slide"):return false
	if pending.get("staged",false):return host.joins.writable() and host.joins.art==a and host.joins.role_path(a,s,0)
	return nodes.usable() and nodes.art==a and a==host.chosen and nodes.active>=0 and a.document.shapes[nodes.active]==s

func valid_targets(mode,a,filter={}):
	var result=[]
	var seen_meshes={}
	for n in a.figure.find_children("*","Node2D",true,false):
		if not n is Art or n==a or not FX.safe(a,n):continue
		for s in n.document.get("shapes",[]):
			if not current(n,s) or s.curve.point_count<2:continue
			if not filter.is_empty() and (n!=filter.art or s!=filter.shape):continue
			if mode==FX.MESH:
				var mesh=FX.MeshAnchor.mesh_for(a,n)
				if mesh and not seen_meshes.has(mesh) and not host.workspace.layers.protected(mesh,true):
					seen_meshes[mesh]=true
					result.append({"node":n,"shape":s,"mesh":mesh})
				continue
			n.refresh_values()
			var xf=host.canvas_for(n)*s.matrix
			if absf(xf.determinant())<0.000001:continue
			var marks=[]
			var local=n.before_warp(s,marks if mode==FX.POINT else null)
			if local.size()<2:continue
			var path=xf*local
			var data={"node":n,"shape":s}
			var field=FX.WarpLink.new()
			if mode in [1,FX.POINT] and FX.WarpLink.active(n) and field.prepare(n,s):
				var world=n.global_transform*s.matrix*local
				var camera=host.viewport_for(n)
				if mode==1:
					var track=field.track(world)
					path=camera*track.points
					data.travel_marks=track.marks
				else:path=camera*field.display(world,marks)
			data.path=path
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

func start(a,s,i,mode,staged=false,filter={}):
	cancel()
	if not current(a,s) or (not staged and not nodes.usable()) or not host.workspace.layers.pose_lock_reason().is_empty() or i<0 or i>=s.point_ids.size() or s.point_ids.count(s.point_ids[i])!=1:return
	var matrix=host.canvas_for(a)*s.matrix if staged else nodes.matrix()
	if absf(matrix.determinant())<0.000001:return
	for r in a.branch_rules:
		if r.limb==s.svg_id and r.end==s.point_ids[i]:
			nodes.info.text=L10n.pair("Этим концом управляет развилка T/Y. Сначала снимите её.","This endpoint is attached to a T/Y fork. Detach it first.")
			return
	if a.effects.has("slide"):
		nodes.info.text=L10n.t("У рисунка уже есть точечная связь. Снимите её во «Влияниях».")
		return
	for token in a.parameters:
		if a.parameters[token].get("channels",{}).has("slide"):
			nodes.info.text=L10n.t("Ход уже управляется параметром. Сначала снимите его назначение.")
			return
	pending={"art":a,"shape":s,"index":i,"id":s.point_ids[i],"mode":mode,"staged":staged,"filter":filter}
	candidates=valid_targets(mode,a,filter)
	pointer=matrix*s.curve.get_point_position(i)
	if candidates.is_empty():
		cancel(L10n.t("Нет подходящей направляющей в этой Figure."))
		return
	nodes.info.text=L10n.t("Связь: наведите на ")+(L10n.t("узел") if mode==FX.POINT else L10n.t("контур") if mode==1 else L10n.t("внутренность выпуклой зоны"))+L10n.t("; ЛКМ/отпустить · Esc отмена.")
	if mode==FX.MESH:nodes.info.text=L10n.t("Выберите точку внутри подсвеченной треугольной сетки · Esc отмена.")
	host.redraw_atelier()

func cancel(message=""):
	pending={}
	candidates=[]
	hover={}
	pressed=false
	if message!="":nodes.info.text=message
	if is_instance_valid(host):host.redraw_atelier()

func target_at(pos):
	var best=12.0*Giz.scale_ui()
	var result={}
	for candidate in candidates:
		var n=candidate.node
		var s=candidate.shape
		if not current(n,s):continue
		var mode=pending.mode
		if mode==FX.MESH:
			var mesh=FX.MeshAnchor.mesh_for(pending.art,n)
			if not mesh or mesh!=candidate.mesh or host.workspace.layers.protected(mesh,true):continue
			var xf=host.viewport_for(mesh)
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
			var hit=FX.WarpLink.pick(candidate.path,candidate.travel_marks,pos) if candidate.has("travel_marks") else FX.project(candidate.path,pos,-1)
			if hit.is_empty():continue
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
	if FX.named_shape(a,s.svg_id)!=s or FX.named_shape(target.node,t.svg_id)!=t:return false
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
	undo.create_action(L10n.t("Связь узла"),UndoRedo.MERGE_DISABLE,a)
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
		cancel(L10n.t("Связь отменена: изменился рисунок или режим."))
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel(L10n.t("Связь отменена."))
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
		if e.pressed:cancel(L10n.t("Связь отменена."))
		return true
	if e is InputEventMouseMotion:
		if host.edit_screen.active and pressed and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel(L10n.t("Связь отменена: кнопка отпущена вне холста."))
			return true
		pointer=e.position
		hover=target_at(pointer)
		if not hover.is_empty() and pending.mode==FX.MESH:nodes.info.text=L10n.t("Сетка: %s · треугольник %d · ЛКМ отпустить")%[hover.mesh.name,hover.anchor.at/3+1]
		elif not hover.is_empty():nodes.info.text=L10n.t("Цель: %s / %s · отпустите ЛКМ")%[hover.node.name,hover.shape.svg_id]
		else:nodes.info.text=L10n.t("Наведите на подсвеченную цель · Esc отмена.")
		host.redraw_atelier()
		return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			pressed=true
			pointer=e.position
			hover=target_at(pointer)
		elif pressed:
			var prior_hover=hover
			var stationary=pointer.distance_to(e.position)<1.0
			pointer=e.position
			candidates=valid_targets(pending.mode,pending.art,pending.get("filter",{}))
			hover=target_at(pointer)
			# Never silently retarget to an overlapping object if the preview
			# at this exact cursor position became hidden, locked or stale.
			if host.edit_screen.active and stationary and not prior_hover.is_empty() and (hover.is_empty() or hover.node!=prior_hover.node or hover.shape!=prior_hover.shape):
				cancel(L10n.t("Цель изменилась. Выберите направляющую заново."))
				return true
			if bind(hover):cancel(L10n.t("Связь сохранена. ПКМ по кольцу → свойства / снять."))
			else:
				pressed=false
				nodes.info.text=L10n.t("Укажите подходящую цель; Esc отменяет.")
		host.redraw_atelier()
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
				var pts=host.viewport_for(mesh)*mesh.global_transform*mesh.field.posed
				for e in mesh.field.edges:overlay.draw_line(pts[e.x],pts[e.y],DIM,1.0,true)
			elif pending.mode==FX.POINT:
				for mark in c.points:overlay.draw_arc(mark.point,6,0,TAU,20,Color(Giz.B,0.65) if pending.get("staged",false) else DIM,1.3,true)
			else:overlay.draw_polyline(c.path,Color(Giz.B,0.65) if pending.get("staged",false) else DIM,1.4,true)
		var dest=hover.get("point",pointer)
		overlay.draw_dashed_line(a,dest,MINT,1.5,7.0)
		overlay.draw_arc(a,10,0,TAU,24,Giz.A,2.0,true)
		if not hover.is_empty():overlay.draw_arc(dest,9,0,TAU,24,Giz.B,2.2,true)
		return
	var r=nodes.art.effects.get("slide",{})
	if r.get("source")!=shape.svg_id or r.get("count")!=shape.curve.point_count or r.get("index",-1)<0 or r.index>=shape.point_ids.size() or r.get("anchor_id")!=shape.point_ids[r.index]:return
	var a=transform*shape.curve.get_point_position(r.index)
	var data=FX.solve(nodes.art,shape,r.index)
	Giz.ring(overlay,a,Giz.BAD if data.warning!="" else Giz.LINK if r.enabled and not data.blocked else Giz.IDLE)
	if data.has("end"):
		var b=host.viewport_for(nodes.art)*data.get("warp_end",data.end)
		Giz.ring(overlay,b,Giz.LINK,7)
