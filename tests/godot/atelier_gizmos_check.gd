@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const Inspect=preload("edit21_inspector_check.gd")
const G=preload("res://addons/atelier/editor/gizmos.gd")

static func shot(h,label):
	await Inspect.frames(h.get_tree(),8)
	if DisplayServer.get_name()!="headless":
		RenderingServer.force_draw(true)
		print("capture ",label)
		var image=h.get_tree().root.get_texture().get_image()
		assert(image.save_png("user://Atelier-"+label+".png")==OK)
	print("PASS ",label," ",h.edit_screen.mode," zoom ",h.edit_screen.canvas.zoom," ",OS.get_user_data_dir())

static func view(h,a,z,pos):
	var c=h.edit_screen.canvas
	c.zoom=z
	c.offset=c.size*0.5-(a.global_transform*a.document.shapes[0].matrix*pos)*z
	h.edit_screen.update_view_label()
	c.queue_redraw()

static func check(h):
	print("Gizmo check running")
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await Inspect.frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	print("scene ready")
	var sleeve=root.get_node("Figure_Copy/sleeve/Sleeve")
	var panel=sleeve.get_node("Cloth/Panel")
	var fold=sleeve.get_node("Cloth/Fold")
	var band=sleeve.get_node("Cuff/Band")
	var w=h.edit_screen
	var c=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await Inspect.frames(tree,32)
	w.choose("pick")
	h.focus(panel)
	await Inspect.frames(tree,14)
	w.choose("nodes")
	await Inspect.frames(tree,12)
	var n=h.nodes
	var s=panel.document.shapes[0]
	assert(n.art==panel and n.usable())
	for tool in w.node_tools.get_children():
		if tool is CheckButton and tool.text==LocaleText.t("Итог"):tool.button_pressed=true
	for z in [2.0,4.0]:
		view(h,panel,z,Vector2(120,176))
		await Inspect.frames(tree,3)
		var xf=n.matrix()
		var p=xf*s.curve.get_point_position(2)
		I.click(c,p)
		I.click(c,xf*s.curve.get_point_position(5),true)
		assert(n.points_selected()==[2,5])
		var items=G.Gesture.handles(s,xf)
		assert(G.nearest(items,p+Vector2(8,0))[0]==2)
		assert(G.nearest(items,p+Vector2(12,0)).is_empty())
		await shot(h,"Nodes"+str(int(z*100)))
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var before=undo.get_version()
	var p0=s.curve.get_point_position(2)
	var p1=s.curve.get_point_position(5)
	var at=n.matrix()*p0
	var dest=at+Vector2(24,16)
	I.mouse(c,at,1,true)
	I.motion(c,dest,1)
	I.mouse(c,dest,1,false)
	var moved=panel.document.shapes[0].curve
	assert(undo.get_version()!=before)
	assert((moved.get_point_position(2)-p0).is_equal_approx(moved.get_point_position(5)-p1))
	undo.undo()
	assert(undo.get_version()==before and panel.document.shapes[0].curve.get_point_position(2)==p0)
	s=panel.document.shapes[0]
	print("PASS group drag and Undo")
	var edge=G.segment(s,n.matrix(),2)
	I.click(c,edge[edge.size()/2])
	assert(n.edges==[2] and n.selection.is_empty())
	I.mouse(c,G.segment(s,n.matrix(),4)[G.segment(s,n.matrix(),4).size()/2],1,true,true,false,true)
	I.mouse(c,G.segment(s,n.matrix(),4)[G.segment(s,n.matrix(),4).size()/2],1,false,true,false,true)
	assert(n.edges==[2,3,4])
	print("PASS segment")
	for tool in w.node_tools.get_children():
		if tool is CheckButton and tool.text==LocaleText.t("Итог"):tool.button_pressed=false
	w.choose("pen")
	h.pen._choose(1)
	w.refresh()
	assert(h.pen._shape()==panel.document.shapes[0])
	await Inspect.frames(tree,8)
	view(h,panel,2.0,Vector2(120,176))
	await shot(h,"Pen")
	w.choose("pick")
	w.targets.select(2)
	w.targets.item_selected.emit(2)
	await Inspect.frames(tree,8)
	I.click(c,I.find_hit(h,panel))
	await shot(h,"Fill")
	w.targets.select(0)
	w.targets.item_selected.emit(0)
	h.focus(fold)
	await Inspect.frames(tree,14)
	w.choose("nodes")
	await Inspect.frames(tree,10)
	view(h,fold,4.0,Vector2(112,185))
	I.click(c,n.matrix()*fold.document.shapes[0].curve.get_point_position(0))
	await Inspect.frames(tree,8)
	# Parameters and the native Inspector may share a tab group.
	var dock:Node=EditorInterface.get_inspector()
	while dock and not dock is EditorDock:dock=dock.get_parent()
	assert(dock is EditorDock)
	dock.make_visible()
	await Inspect.frames(tree)
	assert(EditorInterface.get_inspector().is_visible_in_tree())
	var inspector=Inspect.panel(h,fold)
	assert(inspector and inspector.link_rows.size()==1)
	inspector.expand_links.button_pressed=true
	inspector.assignments.get_child(0).pressed.emit()
	assert(n.focus_link)
	await shot(h,"Fold")
	h.focus(panel)
	await Inspect.frames(tree,10)
	w.choose("joins")
	await Inspect.frames(tree,12)
	var j=h.joins
	for i in j.guides.item_count:
		if j.guides.get_item_metadata(i)[0]==band:j.guides.select(i)
	j.limits()
	assert(j.valid())
	for i in 4:j.nums[i].value=[4,5,1,2][i]
	j.flip.button_pressed=true
	view(h,panel,4.0,Vector2(120,266))
	await shot(h,"Join")
	j.save()
	assert(panel.seam_rules.size()==1)
	assert(G.assignments(band,band.document.shapes[0]).size()==1)
	w.choose("nodes")
	await Inspect.frames(tree,12)
	edge=G.segment(s,n.matrix(),3)
	I.click(c,edge[edge.size()/2])
	await Inspect.frames(tree,8)
	inspector=Inspect.panel(h,panel)
	assert(inspector.link_rows.size()==1)
	inspector.expand_links.button_pressed=true
	inspector.assignments.get_child(0).pressed.emit()
	await shot(h,"Assigned")
	inspector.assignments.get_child(1).pressed.emit()
	assert(w.mode=="joins" and j.rules.selected==1)
	print("PASS roundtrip")
	tree.quit()
