@tool
extends "frame.gd"

# A detached coordinate frame. It never becomes part of a user's scene.
var proxy=Node2D.new()
var members=[]
var initial=[]
var shared=[]

func close(host):
	cancel(host)
	proxy.free()

func sync(host,nodes):
	if nodes==members:return
	cancel(host)
	members=nodes
	proxy.transform=Transform2D.IDENTITY
	proxy.remove_meta(KEY)

func canvas(_node:Node2D)->Transform2D:
	return parent_canvas(_node)*proxy.transform

func parent_canvas(_node:Node2D)->Transform2D:
	return view_for(members[0])

func bounds(_node:Node2D,_world=false):
	var result=null
	for node in members:
		if not is_instance_valid(node) or not node.is_inside_tree():return null
		var b=super.bounds(node,true)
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
	drag={"kind":MOVE}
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
	proxy.remove_meta(KEY)
	host.update_overlays()

func finish(host):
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

