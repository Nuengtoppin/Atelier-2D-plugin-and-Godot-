@tool
extends RefCounted
const Test=preload("atelier_gizmos_check.gd")
const I=preload("edit09_check.gd")
const Inspect=preload("edit21_inspector_check.gd")

static func set_mode(w,idx):
	w.pose_mode.select(idx)
	w.pose_mode.item_selected.emit(idx)

static func pos(n,i,part):
	for item in n.pose.geometry(n,n.art.document.shapes[n.active]).items:
		if item[0]==i and item[1]==part:return item[2]
	return Vector2.INF

static func pull(h,i,part,delta,shot=""):
	var n=h.nodes
	var c=h.edit_screen.canvas
	var start=pos(n,i,part)
	print("grab ",i," ",part," ",start," ",n.pose.message)
	assert(start.is_finite())
	I.mouse(c,start,1,true)
	assert(n.drag==n.pose)
	I.motion(c,start+delta,1)
	assert(n.drag and n.pose.held.valid)
	if shot!="":await Test.shot(h,shot)
	I.mouse(c,start+delta,1,false)
	await Inspect.frames(h.get_tree(),6)
	var error=pos(n,i,part).distance_to(start+delta)
	print("cursor error ",error)
	assert(error<0.25 and n.art.pose_draft.is_empty())

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await Inspect.frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	var panel=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Panel")
	var w=h.edit_screen
	var c=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await Inspect.frames(tree,32)
	w.choose("pick")
	h.focus(panel)
	await Inspect.frames(tree,14)
	w.choose("nodes")
	await Inspect.frames(tree,10)
	var n=h.nodes
	var s=panel.document.shapes[0]
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var original=panel.parameters.duplicate(true)
	var start=s.curve.get_point_position(2)
	var tangent=s.curve.get_point_out(2)
	set_mode(w,1)
	await Inspect.frames(tree,6)
	Test.view(h,panel,2.0,Vector2(112,175))
	print("START ",n.pose.token," ",w.pose_value.value," ",n.pose.reason(n,s))
	assert(w.pose_value.value==20)
	await Test.shot(h,"Pose-Before")
	await pull(h,2,0,Vector2(65,-18),"Pose-Drag")
	assert(panel.document.shapes[0].curve.get_point_position(2)!=start and panel.parameters==original)
	await pull(h,2,2,Vector2(38,-24))
	assert(panel.document.shapes[0].curve.get_point_out(2)!=tangent)
	await Test.shot(h,"Pose-Base")
	undo.undo()
	undo.undo()
	await Inspect.frames(tree,4)
	assert(panel.document.shapes[0].curve.get_point_position(2)==start and panel.document.shapes[0].curve.get_point_out(2)==tangent)
	print("PASS base and undo")
	set_mode(w,2)
	await Inspect.frames(tree,5)
	var doc=panel.document
	var id=n.pose.token
	var v=undo.get_version()
	var a=pos(n,2,0)
	I.mouse(c,a,1,true)
	I.motion(c,a+Vector2(25,0),1)
	n.cancel_drag()
	assert(undo.get_version()==v and panel.pose_draft.is_empty() and panel.parameters==original)
	print("PASS cancel")
	await pull(h,2,0,Vector2(82,-12))
	await pull(h,2,2,Vector2(42,-30),"Pose-Handle")
	await pull(h,2,1,Vector2(-30,12))
	var keyed=panel.parameters.duplicate(true)
	assert(keyed[id].tracks.Panel.has(20) and keyed[id].bezier.Panel.has(20))
	assert(keyed[id].tracks.Panel[40]==original[id].tracks.Panel[40])
	assert(is_same(doc,panel.document) and s.curve.get_point_position(2)==start and s.curve.get_point_out(2)==tangent)
	undo.undo()
	assert(panel.parameters!=keyed)
	undo.redo()
	assert(panel.parameters==keyed)
	await Test.shot(h,"Pose-Key")
	print("PASS key edits, both handles and history")
	for x in [0,10,40,20]:
		w.pose_value.value=x
		await Inspect.frames(tree,8)
		assert(panel.values[id]==x)
		var eff=panel.pose_curve(s)
		if x in [0,40]:assert(eff.get_point_out(2)==tangent)
		if x==10:assert(eff.get_point_out(2).is_equal_approx(tangent+keyed[id].bezier.Panel[20][5]*0.5))
		if x==0:
			var at=pos(n,2,0)
			I.click(c,at)
			assert(n.drag==null and panel.parameters==keyed)
			await Test.shot(h,"Pose-Neutral")
		if x==40:await Test.shot(h,"Pose-Next")
	print("PASS neutral, interpolation, adjacent key")
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK)
	assert(ResourceSaver.save(scene,"user://pose_test.tscn")==OK)
	var copy=ResourceLoader.load("user://pose_test.tscn","",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var other=copy.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Panel")
	assert(other.parameters[id].bezier.Panel[20]==keyed[id].bezier.Panel[20])
	copy.free()
	print("PASS serialization")
	tree.quit()
