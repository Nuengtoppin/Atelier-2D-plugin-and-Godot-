@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const R=preload("res://addons/atelier/runtime/screen_renderer.gd")

static func move(tree,pos):
	var e=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(2050,1400)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	w.draw_buttons.line.pressed.emit()
	var line=h.chosen
	await UI.frames(tree)
	c.offset=Vector2(120,100)
	c.zoom=2
	var origin=c.global_position+c.offset
	var first=origin+Vector2(100,60)
	var mid=first+Vector2(0,100)
	var last=mid+Vector2(0,210)
	UI.click(tree,first)
	await UI.frames(tree,3)
	var doc=line.document
	var version=history.get_version()
	UI.mouse(tree,mid,true)
	move(tree,mid+Vector2(36,12))
	await UI.frames(tree,4)
	assert(is_same(doc,line.document) and history.get_version()==version and line.pen_preview==h.pen.draft)
	assert(line.pen_preview.width>0 and line.pen_preview.fill.a==0)
	assert(line.overlay_paths.size()==1 and line.overlay_paths[0][1].size()>2 and line.overlay_paths[0][3]==line.pen_preview.width)
	var key=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	tree.root.push_input(key,true)
	UI.mouse(tree,mid,false)
	await UI.frames(tree,3)
	assert(not line.pen_preview and is_same(line.document,doc) and history.get_version()==version)
	UI.mouse(tree,mid,true)
	move(tree,mid+Vector2(36,12))
	UI.mouse(tree,mid+Vector2(0,48),false)
	assert(line.document.shapes[0].curve.get_point_out(1).is_equal_approx(Vector2(0,24)))
	assert(History.native(w) and history.get_version()==version)
	assert(History.native(w,true))
	UI.click(tree,last)
	w.pen_finish.pressed.emit()
	w.modes.nodes.pressed.emit()
	await UI.frames(tree)
	assert(h.nodes.art==line and w.tangent.item_count==4)
	print("PASS Pen viewport live ink, open fill suppression, Escape, final release and one undo")
	var ids=line.document.shapes[0].point_ids.duplicate()
	var left=mid-Vector2(60,0)
	UI.drag(tree,mid,left)
	assert(line.document.shapes[0].curve.get_point_out(1).is_equal_approx(Vector2(0,24)))
	assert(History.native(w))
	UI.click(tree,mid)
	w.tangent.select(3)
	w.tangent.item_selected.emit(3)
	await UI.frames(tree,3)
	UI.drag(tree,mid,left)
	var s=line.document.shapes[0]
	assert(C.node_mode(s,1)==3 and absf(s.curve.get_point_out(1).x)>0.1)
	assert(s.point_ids==ids and absf(s.curve.get_point_in(1).normalized().dot(s.curve.get_point_out(1).normalized())+1)<0.001)
	assert(History.native(w) and History.native(w,true))
	for mode in [1,2,0]:
		w.tangent.select(mode)
		w.tangent.item_selected.emit(mode)
		s=line.document.shapes[0]
		assert(C.node_mode(s,1)==mode)
		if mode==2:assert(s.curve.get_point_in(1).is_equal_approx(-s.curve.get_point_out(1)))
		var previous=s.curve.get_point_in(1)
		var handle=c.global_position+h.nodes.matrix()*C.handle(s,1,"out")
		UI.drag(tree,handle,handle+Vector2(32,8))
		var curve=line.document.shapes[0].curve
		var incoming=curve.get_point_in(1)
		var outgoing=curve.get_point_out(1)
		assert(not outgoing.is_equal_approx(s.curve.get_point_out(1)))
		if mode==0:assert(incoming.is_equal_approx(previous))
		if mode==1:
			assert(is_equal_approx(incoming.length(),previous.length()))
			assert(incoming.normalized().is_equal_approx(-outgoing.normalized()))
		if mode==2:assert(incoming.is_equal_approx(-outgoing))
		UI.click(tree,left)
	print("PASS Pen to Nodes, manual vs auto on vertical path, smooth, symmetric, cusp, IDs")
	w.draw_buttons.rectangle.pressed.emit()
	var a=origin+Vector2(300,80)
	var corner=a+Vector2.ONE*192
	UI.drag(tree,a,corner)
	var rect=h.chosen
	w.modes.nodes.pressed.emit()
	await UI.frames(tree)
	var width=rect.document.shapes[0].width
	var original=rect.document.shapes[0].point_ids.duplicate()
	for cells in [6,9]:
		var tip=corner+Vector2.ONE*64*cells
		UI.drag(tree,corner,tip)
		await UI.frames(tree,4)
		s=rect.document.shapes[0]
		assert(s.point_ids==original and s.width==width)
		var path=rect.contour(s)
		assert(R.needs_bevel(path) and (c.global_position+h.nodes.matrix()*s.curve.get_point_position(2)).distance_to(tip)<0.01)
		var sides=R.affine_stroke_sides(path,width)
		assert(sides.left.size()>4 and sides.right.size()==sides.left.size())
		assert(History.native(w))
	print("PASS 3x3 square at 200 percent, 6 and 9 grid diagonals, original width and IDs")
	# Edit an existing filled shape with Pen, without replacing the scene resource.
	w.modes.pen.pressed.emit()
	h.pen.list.select(1)
	h.pen.list.item_selected.emit(1)
	await UI.frames(tree,4)
	var old=rect.document
	version=history.get_version()
	var dest=corner+Vector2(70,44)
	UI.mouse(tree,corner,true)
	move(tree,dest)
	await UI.frames(tree,4)
	assert(rect.pen_preview and is_same(old,rect.document) and history.get_version()==version)
	assert(rect.overlay_paths.any(func(row):return row[2] and (h.canvas_for(rect)*row[0]*row[1]).has(dest-c.global_position)))
	assert(rect.overlay_paths.any(func(row):return not row[2] and row[3]==width))
	UI.mouse(tree,dest,false)
	assert(not rect.pen_preview and History.native(w))
	print("PASS filled Pen drag updates fill and stroke before release")
	w.modes.nodes.pressed.emit()
	await UI.frames(tree,3)
	UI.click(tree,a)
	var e=InputEventMouseButton.new()
	e.shift_pressed=true
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=corner
	e.pressed=true
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)
	UI.mouse(tree,corner,false)
	assert(h.nodes.points_selected().size()==2)
	w.tangent.item_selected.emit(3)
	var auto=rect.document.shapes[0]
	assert(C.node_mode(auto,0)==3 and C.node_mode(auto,2)==3)
	assert(auto.point_ids==original)
	var saved=PackedScene.new()
	assert(saved.pack(root)==OK)
	var file="res://tests/proof/CurveUX.tscn"
	assert(ResourceSaver.save(saved,file)==OK)
	var instance=ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var restored=instance.get_node(root.get_path_to(rect)).document.shapes[0]
	assert(restored.point_ids==original and C.node_mode(restored,0)==3 and C.node_mode(restored,2)==3)
	instance.free()
	print("PASS multiple selected nodes, closure and mode persistence through save/load")
	tree.quit()
