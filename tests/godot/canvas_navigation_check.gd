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
	var buttons=preload("edit20_palette_check.gd")
	var a=c.global_position+Vector2(240,205)
	var b=a+Vector2(180,0)
	await buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var art=h.chosen
	for zoom in [0.5,1.0,1.6,3.0]:
		c.zoom=zoom
		c.offset=a-c.global_position
		var version=history.get_version()
		UI.mouse(tree,a,true)
		move(tree,a+Vector2(40,0))
		var at=a+Vector2(40,0)
		zoom_out(tree,c,at)
		move(tree,at+Vector2(23,0))
		assert(h.pen.draft)
		var handle=c.global_position+h.canvas_for(art)*h.pen.draft.curve.get_point_out(0)
		assert(handle.distance_to(at+Vector2(23,0))<0.1)
		key(tree,KEY_ESCAPE)
		UI.mouse(tree,at,false)
		assert(not h.pen.draft and art.document.shapes.is_empty() and history.get_version()==version)
	print("PASS Pen held wheel at four scales, cursor-relative tangent and Escape")
	c.zoom=1.0
	c.offset=a-c.global_position
	var orig=c.offset
	key(tree,KEY_SPACE)
	UI.drag(tree,a,b)
	key(tree,KEY_SPACE,false)
	assert(c.offset.is_equal_approx(orig+b-a) and art.document.shapes.is_empty())
	pan(tree,b,a,false)
	assert(c.offset.is_equal_approx(orig) and art.document.shapes.is_empty())
	await buttons.click_button(tree,w.hand_tool)
	assert(w.hand_tool.button_pressed)
	UI.drag(tree,a,b)
	assert(c.offset.is_equal_approx(orig+b-a) and art.document.shapes.is_empty())
	key(tree,KEY_ESCAPE)
	assert(not w.hand_tool.button_pressed and w.mode=="pen")
	pan(tree,b,a,false)
	assert(c.offset.is_equal_approx(orig))
	print("PASS Space and middle pan do not create points")
	UI.click(tree,a)
	UI.click(tree,b)
	UI.click(tree,b+Vector2(0,160))
	UI.click(tree,a+Vector2(0,160))
	UI.click(tree,a)
	await buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	for zoom in [0.5,1.0,1.6,3.0]:
		c.zoom=zoom
		c.offset=a-c.global_position
		var original=art.document
		UI.mouse(tree,a,true)
		move(tree,a+Vector2(25,20))
		var at=a+Vector2(25,20)
		zoom_out(tree,c,at)
		var shift=Vector2(30,-19)
		if zoom<1.5:pan(tree,at,at+shift,true)
		else:
			key(tree,KEY_SPACE)
			move(tree,at+shift)
			key(tree,KEY_SPACE,false)
		var end=at+shift+Vector2(19,26)
		move(tree,end)
		UI.mouse(tree,end,false)
		var pt=h.nodes.matrix()*art.document.shapes[0].curve.get_point_position(0)
		assert((c.global_position+pt).distance_to(end)<0.1)
		assert(History.native(w) and is_same(art.document,original))
	print("PASS Nodes wheel and MMB pan while holding LMB, final coordinates and single Undo")
	await buttons.click_button(tree,w.modes.pick)
	for zoom in [0.5,1.0,1.6,3.0]:
		c.zoom=zoom
		c.offset=a-c.global_position
		var start=a+Vector2(42,48)*zoom
		var initial=art.transform
		UI.mouse(tree,start,true)
		move(tree,start+Vector2(22,9))
		zoom_out(tree,c,start+Vector2(22,9))
		var end=start+Vector2(48,26)
		move(tree,end)
		UI.mouse(tree,end,false)
		assert((c.global_position+h.canvas_for(art)*Vector2(42,48)).distance_to(end)<0.2)
		assert(History.native(w) and art.transform.is_equal_approx(initial))
	print("PASS selection transform wheel and undo at four scales")
	c.zoom=1
	c.offset=a-c.global_position
	w.modes.chain.pressed.emit()
	await UI.frames(tree,5)
	UI.drag(tree,a,b)
	key(tree,KEY_ENTER)
	var r=h.rig
	assert(r.bones().size()==1)
	var bone=r.bones()[0]
	w.modes.joint.pressed.emit()
	await UI.frames(tree,4)
	for zoom in [0.5,1.0,1.6,3.0]:
		c.zoom=zoom
		c.offset=b-c.global_position-r.end(bone)*zoom
		var old=r.end(bone)
		UI.mouse(tree,b,true)
		assert(r.moving==bone)
		var at=b+Vector2(15,9)
		move(tree,at)
		zoom_out(tree,c,at)
		var end=at+Vector2(29,31)
		if zoom<2:move(tree,end)
		UI.mouse(tree,end,false)
		assert((c.global_position+r.canvas()*r.end(bone)).distance_to(end)<0.1)
		assert(History.native(w) and r.end(bone).distance_to(old)<0.01)
	print("PASS Rig joint wheel and undo at four scales")
	tree.quit()

static func key(tree,code,pressed=true):
	var e=InputEventKey.new()
	e.keycode=code
	e.pressed=pressed
	tree.root.push_input(e,true)

static func zoom_out(tree,c,at):
	var zoom=c.zoom
	var p=c.camera().affine_inverse()*(at-c.global_position)
	for down in [true,false]:
		var wheel=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
		wheel.button_mask=MOUSE_BUTTON_MASK_LEFT
		wheel.position=at
		wheel.global_position=at
		wheel.pressed=down
		tree.root.push_input(wheel,true)
	assert(c.zoom<zoom and (c.camera()*p+c.global_position).distance_to(at)<0.01)

static func pan(tree,a,b,held):
	var mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	for down in [true,false]:
		var m=InputEventMouseButton.new()
		m.position=a if down else b
		m.global_position=m.position
		m.button_index=MOUSE_BUTTON_MIDDLE
		m.button_mask=mask|MOUSE_BUTTON_MASK_MIDDLE if down else mask
		m.pressed=down
		tree.root.push_input(m,true)
		if down:
			var e=InputEventMouseMotion.new()
			e.position=b
			e.global_position=b
			e.button_mask=mask|MOUSE_BUTTON_MASK_MIDDLE
			tree.root.push_input(e,true)
