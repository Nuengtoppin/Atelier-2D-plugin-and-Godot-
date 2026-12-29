@tool
extends "frame.gd"

# A detached coordinate frame. It never becomes part of a user's scene.
var proxy=Node2D.new()
var members=[]
var initial=[]
var shared=[]
var reference_inverse:=Transform2D.IDENTITY
var local_anchor:=Vector2.INF
# Never keep scene nodes alive. Keys are sorted instance IDs within a
# single edited scene. Values are the reference basis and local pivot.
const FRAME_LIMIT:=16
var saved_frames:={}
var scene_id:=0
var membership:Array=[]

func close(host):
	cancel(host)
	proxy.free()

func sync(host,nodes):
	var scene=EditorInterface.get_edited_scene_root()
	var current_id:int=scene.get_instance_id() if is_instance_valid(scene) else 0
	var ordered=nodes.filter(func(n):return is_instance_valid(n) and n.is_inside_tree())
	ordered.sort_custom(func(a,b):return a.get_instance_id()<b.get_instance_id())
	var ids=ordered.map(func(n):return n.get_instance_id())
	if current_id==scene_id and ids==membership:return
	cancel(host)
	if current_id!=scene_id:
		saved_frames.clear()
		scene_id=current_id
	elif membership.size()>1:
		saved_frames.erase(membership)
		saved_frames[membership]=[reference_inverse,local_anchor]
		if saved_frames.size()>FRAME_LIMIT:saved_frames.erase(saved_frames.keys()[0])
	for key in saved_frames.keys():
		for id in key:
			var node=instance_from_id(id)
			if not is_instance_valid(node) or not node.is_inside_tree() or not scene or not scene.is_ancestor_of(node):
				saved_frames.erase(key)
				break
	members=ordered
	membership=ids
	reference_inverse=Transform2D.IDENTITY
	if members.size()>1 and absf(members[0].global_transform.determinant())>0.000001:
		reference_inverse=members[0].global_transform.affine_inverse()
	proxy.transform=Transform2D.IDENTITY
	local_anchor=Vector2.INF
	if saved_frames.has(ids):
		reference_inverse=saved_frames[ids][0]
		local_anchor=saved_frames[ids][1]
	proxy.remove_meta(KEY)

func canvas(_node:Node2D)->Transform2D:
	return parent_canvas(_node)*proxy.transform

func parent_canvas(_node:Node2D)->Transform2D:
	return view_for(members[0])

# Follow the first member relative to selection time. Undo/redo therefore
# restore the frame orientation without storing editor state in the scene.
func frame_axes():
	if members.is_empty() or not is_instance_valid(members[0]):return Transform2D.IDENTITY
	var delta:Transform2D=members[0].global_transform*reference_inverse
	return Transform2D(delta.get_rotation(),Vector2.ZERO)

func layout(n:Node2D):
	if drag.is_empty() and local_anchor.is_finite() and not members.is_empty() and is_instance_valid(members[0]):
		proxy.set_meta(KEY,members[0].global_transform*local_anchor)
	var data=super.layout(n)
	if data.is_empty():return data
	var pts:PackedVector2Array=data.pts
	pts.append(pts[ROTATE])
	pts[ROTATE]=pts[2]+((pts[2]-pts[1]).normalized()+(pts[2]-pts[3]).normalized()).normalized()*18*Giz.scale_ui()
	data.pts=pts
	return data

func contains(data,p):
	if data.is_empty():return false
	var pts=data.pts
	return p.distance_to(pts[10])<=10*Giz.scale_ui() or Geometry2D.is_point_in_polygon(p,PackedVector2Array([pts[0],pts[2],pts[4],pts[6]]))

func hit(data,p):
	var handle=super.hit(data,p)
	if handle!=MOVE or data.is_empty() or contains(data,p):return handle
	for i in [0,2,4,6]:
		if p.distance_to(data.pts[i])<=23*Giz.scale_ui():return ROTATE
	return MOVE

func bounds(n:Node2D,_world=false):
	return frame_bounds(n,Transform2D.IDENTITY)

func frame_bounds(_node,axes):
	var result=null
	for node in members:
		if not is_instance_valid(node) or not node.is_inside_tree():return null
		var b=geometry_bounds(node,true,false,axes.inverse())
		if b!=null:result=b if result==null else result.merge(b)
	return result

func begin(host,n:Node2D,e):
	if prepare(host,n):super.begin(host,n,e)

func prepare(host,n:Node2D):
	if bounds(n)==null or members.any(func(member):return host.workspace.layers.protected(member,true)):return
	initial.clear()
	shared.clear()
	for node in members:
		if absf(parent_world(node).determinant())<0.000001:return
		initial.append([node,node.transform,node.global_transform])
	var groups={}
	for art in EditorInterface.get_edited_scene_root().find_children("*","Node2D",true,false):
		if art is Art and art.warp:
			if not groups.has(art.warp):groups[art.warp]=[]
			groups[art.warp].append(art)
	for grid in groups:
		var anchor=groups[grid][0].warp_space
		if not is_instance_valid(anchor) or covers(anchor):continue
		if groups[grid].all(covers):
			var xf=anchor.global_transform
			if absf(xf.determinant())>0.000001:shared.append([grid,grid.basis,xf,xf.affine_inverse()])
	return true

func numeric(host,xf):
	if not prepare(host,proxy):return
	drag={"kind":MOVE,"node":proxy,"axes":Transform2D.IDENTITY,"box":bounds(proxy),"base":Transform2D.IDENTITY}
	proxy.transform=xf
	apply_motion(host)
	finish(host)

func covers(node):
	return members.any(func(root):return root==node or root.is_ancestor_of(node))

func apply_motion(_host):
	for data in shared:data[0].basis=data[3]*proxy.transform*data[2]*data[1]
	for record in initial:
		var node=record[0]
		if is_instance_valid(node) and node.is_inside_tree():
			node.global_transform=proxy.transform*record[2]

func cancel(host):
	if not drag.is_empty():
		for data in shared:data[0].basis=data[1]
		for record in initial:
			if is_instance_valid(record[0]):record[0].transform=record[1]
	super.cancel(host)
	shared.clear()
	initial.clear()

func remember_anchor(_host,_node,_old,_value):
	# A multi-selection pivot is a temporary tool setting.
	pass

func reset(host,_node):
	cancel(host)
	local_anchor=Vector2.INF
	proxy.remove_meta(KEY)
	host.update_overlays()

func finish(host):
	if drag.kind==PIVOT and proxy.has_meta(KEY):
		local_anchor=members[0].to_local(proxy.get_meta(KEY))
	if drag.kind!=PIVOT and not proxy.transform.is_equal_approx(Transform2D.IDENTITY):
		var h=host.get_undo_redo()
		h.create_action(L10n.t("Общая рамка · %d")%members.size(),UndoRedo.MERGE_DISABLE,members[0])
		for data in shared:
			h.add_do_property(data[0],"basis",data[0].basis)
			h.add_undo_property(data[0],"basis",data[1])
		for record in initial:
			h.add_do_property(record[0],"transform",record[0].transform)
			h.add_undo_property(record[0],"transform",record[1])
		if proxy.has_meta(KEY):proxy.set_meta(KEY,proxy.transform*proxy.get_meta(KEY))
		proxy.transform=Transform2D.IDENTITY
		drag={}
		h.commit_action()
	drag={}
	shared.clear()
	initial.clear()

