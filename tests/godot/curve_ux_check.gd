@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const Events = preload("window_gesture_check.gd")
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
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	w.modes.pen.pressed.emit()
	var line=h.chosen
	assert(w.mode=="pen" and h.pen.target==line and h.pen.creation_kind=="")
	await UI.frames(tree)
	assert(not h.pen.smooth_next)
	# This scenario measures the original unstyled miter strip. Choose
	# those exact controls explicitly, leaving fresh defaults covered below.
	await modifier(tree,w,20)
	await modifier(tree,w,30)
	assert(h.pen.new_stroke_style().is_empty())
	await continuation(tree,w,true)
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
	# The preview fixture needs both channels even after a saved fill-only brush.
	h.pen.brush = [Color("#f09353"), Color("#512f46"), 4.0]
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
	await open_joins(h,tree,w,c)
	await unified(h,tree,w,c,root)
	await pen_gestures(h,tree,w,c,history)
	await steady_pen(h,tree,w,c)
	await endpoint_and_node_input(h, tree, w, c, history)
	tree.quit()

static func right_click(pos: Vector2):
	Events.button(pos, true, MOUSE_BUTTON_RIGHT)
	Events.button(pos, false, MOUSE_BUTTON_RIGHT)

static func alt_press(pos: Vector2):
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	event.alt_pressed = true
	Input.parse_input_event(event)

# Send both presses of a real double-click. The first release can already
# finish an existing corner, or select a node before the second press.
static func endpoint_and_node_input(h, tree, w, c, history):
	var accumulated := Input.use_accumulated_input
	Input.use_accumulated_input = false
	var actions = preload("workspace_actions_check.gd")
	var buttons = preload("edit20_palette_check.gd")
	await buttons.click_button(tree, h.workspace.layers.edit_new)
	var art = h.chosen
	await actions.tool(h, "pen")
	if h.snap.magnet.button_pressed: await actions.tool(h, "magnet")
	c.zoom = 1.0
	var a: Vector2 = c.global_position + c.drawable_rect().position + Vector2(160, 160)
	var b := a + Vector2(220, 0)
	var end := b + Vector2(230, 0)
	for pos in [a, b, end]: actions.click(pos)
	await UI.frames(tree, 4)
	var ids = art.document.shapes[0].point_ids.duplicate()
	var stamp = history.get_version()
	Events.button(b, true, MOUSE_BUTTON_LEFT, 0, true)
	Events.motion(b, b + Vector2.DOWN * 2)
	Events.button(b + Vector2.DOWN * 2, false, MOUSE_BUTTON_LEFT, 0, true)
	assert(history.get_version() == stamp and art.document.shapes[0].curve.get_point_in(1) == Vector2.ZERO)
	actions.click(end + Vector2(0, 40)) # a fourth point in the active stroke
	var away := end + Vector2(30, 60)
	right_click(away)
	assert(art.document.shapes[0].point_ids == ids)
	stamp = history.get_version()
	actions.click(end)
	actions.double_click(end + Vector2.ONE)
	await UI.frames(tree, 4)
	assert(h.pen.finished_path and h.pen.active == "" and not art.document.shapes[0].closed)
	right_click(away)
	assert(history.get_version() == stamp and art.document.shapes[0].point_ids == ids)
	actions.click(a)
	assert(h.pen.at_start and h.pen.extending)
	actions.click(a - Vector2(65, 20))
	right_click(away)
	right_click(away)
	assert(art.document.shapes[0].point_ids == ids)
	print("PASS Pen double-click stays finished, RMB steps back only new anchors in either direction")

	await actions.tool(h, "nodes")
	var original = art.document
	stamp = history.get_version()
	var mid := b.lerp(end, 0.5)
	alt_press(b)
	Events.motion(b, b + Vector2.DOWN * 2)
	Events.button(b + Vector2.DOWN * 2, false)
	actions.drag(mid, mid + Vector2.DOWN * 6)
	assert(is_same(art.document, original) and history.get_version() == stamp)
	actions.drag(mid, mid + Vector2.DOWN * 7)
	assert(art.document.shapes[0].point_ids == ids and art.document.shapes[0].curve.get_point_out(1) != Vector2.ZERO)
	assert(History.native(w) and is_same(art.document, original))
	alt_press(b)
	Events.button(b + Vector2.UP * 20, false)
	var pulled = art.document.shapes[0].curve
	assert(pulled.get_point_out(1) != Vector2.ZERO and pulled.get_point_out(1).is_equal_approx(-pulled.get_point_in(1)))
	assert(History.native(w) and is_same(art.document, original))
	print("PASS Pen Shift, Nodes Alt and straight segment ignore micro-drags, deliberate pulls still bend")

	actions.click(mid)
	actions.double_click(mid)
	await UI.frames(tree, 4)
	var divided = art.document
	assert(divided.shapes[0].curve.point_count == 4)
	stamp = history.get_version()
	var near := mid + Vector2.RIGHT * 3
	actions.click(near)
	actions.double_click(near)
	await UI.frames(tree, 4)
	assert(is_same(art.document, divided) and history.get_version() == stamp and h.nodes.selection[0] == 2)
	right_click(mid)
	await UI.frames(tree, 4)
	var menu = h.nodes.node_menu
	await buttons.select_item(tree, menu, menu.get_item_index(2))
	assert(art.document.shapes[0].point_ids == ids and History.native(w) and is_same(art.document, divided))
	assert(History.native(w) and is_same(art.document, original))
	print("PASS double-click splits once, nearby repeat keeps the anchor, RMB removal and undo restore IDs")

	await local_profile(h, tree, w, c, art, a.lerp(b, 0.5))
	await actions.tool(h, "form")
	actions.click(a)
	actions.click(b)
	Events.key(KEY_ENTER)
	await UI.frames(tree, 4)
	assert(art.document.shapes[-1].curve.point_count == 2 and not art.document.shapes[-1].closed)
	right_click(away)
	assert(art.document.shapes[-1].curve.point_count == 1 and art.document.shapes[0].point_ids == ids)
	Input.use_accumulated_input = accumulated
	print("PASS rejected early close leaves unfinished shape editable with RMB")

static func local_profile(h, tree, w, c, art, at: Vector2):
	var buttons = preload("edit20_palette_check.gd")
	var line = h.line_style
	await buttons.click_button(tree, line.width_button, w.context_rows[w.node_tools])
	var source = line.source()
	assert(line.canvas_mode and source.width * c.zoom < 24)
	var step: Vector2 = Vector2.UP * 6 * line.scale
	Events.button(at, true)
	Events.motion(at, at + step)
	await UI.frames(tree, 2)
	assert(line.drag and art.document.shapes[0] == source and "150%" in line.width_hint.text)
	Events.button(at + step, false)
	await UI.frames(tree, 4)
	var pin = line.source().line_style.profile[0]
	assert(is_equal_approx(pin.left, 1.5) and is_equal_approx(pin.right, 1.5))
	var grip = line.geometry(line.source()).handles[0]
	var left: Vector2 = c.global_position + grip.l
	alt_press(left)
	Events.button(left + step, false)
	await UI.frames(tree, 4)
	var asymmetric = line.source()
	pin = asymmetric.line_style.profile[0]
	assert(is_equal_approx(pin.left, 2.0) and is_equal_approx(pin.right, 1.5))
	var right: Vector2 = c.global_position + line.geometry(asymmetric).handles[0].r
	UI.drag(tree, right, right + step * 0.5)
	await UI.frames(tree, 4)
	pin = line.source().line_style.profile[0]
	assert(is_equal_approx(pin.left, 1.75) and is_equal_approx(pin.right, 1.25))
	assert(History.native(w) and line.source() == asymmetric)
	await UI.frames(tree, 4)
	Events.button(at, true, MOUSE_BUTTON_LEFT, 0, true)
	Events.button(at + Vector2.DOWN * 40 * line.scale, false)
	await UI.frames(tree, 4)
	var edited = art.document.shapes[0]
	pin = edited.line_style.profile[0]
	assert(is_equal_approx(pin.alpha, 0.6) and is_equal_approx(pin.left, 2.0) and is_equal_approx(pin.right, 1.5))
	assert(edited.width == source.width and edited.stroke == source.stroke and edited.point_ids == source.point_ids)
	assert(History.native(w) and History.native(w) and History.native(w) and line.source() == source)
	await buttons.click_button(tree, line.width_button, w.context_rows[w.node_tools])
	print("PASS direct thin stroke width scales to the grip, keeps side offsets and edits local alpha without splitting")

static func modifier(tree,w,id):
	var buttons=preload("edit20_palette_check.gd")
	var menu=w.toolbar_view.modifiers
	await buttons.click_button(tree,menu,w.toolbar_view.scroll)
	await buttons.select_item(tree,menu.get_popup(),menu.get_popup().get_item_index(id))
	await UI.frames(tree,4)

static func continuation(tree,w,smooth:bool):
	var buttons=preload("edit20_palette_check.gd")
	var menu=w.toolbar_view.modifiers
	await buttons.click_button(tree,menu,w.toolbar_view.scroll)
	var popup=menu.get_popup()
	await buttons.select_item(tree,popup,popup.get_item_index(11 if smooth else 10))
	await UI.frames(tree,5)
	assert(w.host.pen.smooth_next==smooth)

static func steady_pen(h,tree,w,c):
	if h.snap.magnet.button_pressed:await preload("workspace_actions_check.gd").tool(h,"magnet")
	for zoom in [0.5,1.0,4.0]:
		w.choose("new")
		await UI.frames(tree,5)
		if h.pen.smooth_next:await continuation(tree,w,false)
		var art=h.chosen
		art.transform=Transform2D(0.4,Vector2(0.7,1.3),0.2,Vector2(3,9))
		c.zoom=zoom
		var a=c.global_position+Vector2(180,240)
		UI.drag(tree,a,a+Vector2(0,30))
		assert(art.document.shapes[0].curve.get_point_out(0)!=Vector2.ZERO)
		var steps=[10,0,1,3,5,6,7,30]
		for i in steps.size():
			var p=a+Vector2((i+1)*83,0)
			UI.mouse(tree,p,true)
			move(tree,p+Vector2(0,30))
			assert(art.pen_preview.curve.get_point_in(i+1)!=Vector2.ZERO)
			UI.mouse(tree,p+Vector2(0,steps[i]),false)
			var curve=art.document.shapes[0].curve
			assert(curve.get_point_out(i+1)==Vector2.ZERO)
			assert((curve.get_point_in(i+1)!=Vector2.ZERO)==(steps[i]>=7))
			if i==1:
				assert(curve.get_point_in(1)!=Vector2.ZERO and curve.get_point_in(2)==Vector2.ZERO)
				assert(curve.sample(1,0.5).distance_to(curve.get_point_position(1).lerp(curve.get_point_position(2),0.5))<0.001)
		w.pen_finish.pressed.emit()
		UI.click(tree,a)
		assert(h.pen.at_start)
		var prev=a-Vector2(70,50)
		UI.drag(tree,prev,prev+Vector2(0,24))
		var reverse=art.document.shapes[0].curve
		assert(reverse.get_point_in(0)==Vector2.ZERO and reverse.get_point_out(0)!=Vector2.ZERO)
		# Keep Shift's existing diagonal step (tested in pen_gestures), and
		# verify the two axes in the actual canvas after a skewed transform.
		var actions=preload("workspace_actions_check.gd")
		var input=preload("rotation_ux_check.gd")
		await actions.tool(h,"line")
		var original=art.document
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			var origin=a+Vector2(90,-110)
			var end=origin+axis*137+axis.orthogonal()*13
			input.send(tree,origin,"press",true)
			input.send(tree,end,"motion",true)
			var preview=h.pen.draft
			assert(preview and preview.curve.point_count==2)
			var edge=h.pen._matrix(preview).basis_xform(preview.curve.get_point_position(1)-preview.curve.get_point_position(0))
			assert(absf(edge.cross(axis))<0.001 and edge.dot(axis)>136,str(edge))
			input.send(tree,end,"release",true)
			await UI.frames(tree,3)
			var actual=actions.point(h,art,1,1)-actions.point(h,art,1,0)
			assert(actual.distance_to(edge)<0.001 and h.pen.creation_kind=="line")
			assert(History.native(w) and is_same(art.document,original))
	print("PASS Pen 0/1/3/5/6/7/10/30 px release dead zone at 50/100/400%, first tangent, straight continuation and reverse")
	print("PASS Shift Line horizontal and vertical preview matches release at 50/100/400% over affine artwork with one Undo")

static func pen_gestures(h,tree,w,c,history):
	var input=preload("window_gesture_check.gd")
	w.choose("new")
	await UI.frames(tree,6)
	var art=h.chosen
	assert(w.mode=="pen" and h.pen.target==art)
	art.transform=Transform2D(0.37,Vector2(1.6,0.7),0.0,Vector2(12,33))
	c.zoom=4.0
	var a=c.global_position+Vector2(145,150)
	var b=a+Vector2(112,95)
	UI.click(tree,a)
	input.button(b,true,MOUSE_BUTTON_LEFT,0,true)
	input.motion(b,b+Vector2(42,-36))
	input.button(b+Vector2(42,-36),false,MOUSE_BUTTON_LEFT,0,true)
	await UI.frames(tree,4)
	var s=art.document.shapes[0]
	var m=h.pen._matrix(s)
	var edge=m.basis_xform(s.curve.get_point_position(1)-s.curve.get_point_position(0))
	var tangent=m.basis_xform(s.curve.get_point_out(1))
	assert(edge.x>95 and absf(edge.x-edge.y)<0.01 and tangent.x>25 and absf(tangent.x+tangent.y)<0.01,str([edge,tangent]))
	var tip=c.global_position+m*s.curve.get_point_position(1)
	UI.click(tree,tip)
	await UI.frames(tree,4)
	var changed=art.document.shapes[0]
	assert(changed.point_ids==s.point_ids and changed.curve.get_point_out(1)==Vector2.ZERO)
	assert(changed.curve.get_point_in(1)==s.curve.get_point_in(1) and s.curve.get_point_in(1)!=Vector2.ZERO)
	assert(History.native(w) and art.document.shapes[0].curve.get_point_out(1)==s.curve.get_point_out(1))
	assert(History.native(w,true))
	var version=history.get_version()
	assert(h.pen.active!="")
	input.button(b+Vector2(120,0),true,MOUSE_BUTTON_LEFT,0,false,true)
	input.button(b+Vector2(120,0),false,MOUSE_BUTTON_LEFT,0,false,true)
	await UI.frames(tree,4)
	assert(h.pen.active=="" and w.mode=="pen" and history.get_version()==version)
	assert(not art.document.shapes[0].closed and art.document.shapes.size()==1)
	print("PASS Pen Shift at affine 400%, corner keeps incoming tangent, Undo/Redo, Ctrl-click finish")

	test_projection()
	var snap=h.snap
	if not snap.magnet.button_pressed:
		input.key(KEY_M,false,false,true)
		await UI.frames(tree,5)
	assert(snap.magnet.button_pressed and snap.segments)
	var curve=changed.curve
	var near=c.global_position+m*curve.sample(0,0.43)
	var normal=m.basis_xform(curve.get_point_position(0).bezier_derivative(
		curve.get_point_position(0)+curve.get_point_out(0),
		curve.get_point_position(1)+curve.get_point_in(1),curve.get_point_position(1),0.43)).orthogonal().normalized()
	var dest=near+normal*3.0
	input.motion(tip,dest,0)
	await UI.frames(tree,4)
	assert(snap.marker.distance_to(near-c.global_position)<0.01,str([snap.marker,near-c.global_position]))
	art.set_meta("_edit_lock_",true)
	assert(snap.point(dest-c.global_position)==dest-c.global_position)
	art.remove_meta("_edit_lock_")
	print("PASS magnet projects on affine cubic at 400% and skips locked artwork")
	input.key(KEY_M,false,false,true)
	await UI.frames(tree,4)
	UI.click(tree,tip)
	assert(h.pen.active==s.svg_id)
	UI.click(tree,tip)
	assert(h.pen.active=="" and history.get_version()==version)
	UI.click(tree,tip)
	UI.click(tree,tip+Vector2(118,12))
	assert(art.document.shapes[0].curve.point_count==3)
	print("PASS click a corner to finish and resume the same path without adding a phantom point")
	for preset in ["outline","form"]:
		w.choose("new")
		w.draw_buttons[preset].pressed.emit()
		await UI.frames(tree,5)
		var owner=h.chosen
		UI.click(tree,a)
		input.button(b,true,MOUSE_BUTTON_LEFT,0,true)
		input.motion(b,b+Vector2(42,-36))
		input.button(b+Vector2(42,-36),false,MOUSE_BUTTON_LEFT,0,true)
		await UI.frames(tree,4)
		var shape=owner.document.shapes[0]
		var basis=h.pen._matrix(shape)
		var corner=c.global_position+basis*shape.curve.get_point_position(1)
		var direction=basis.basis_xform(shape.curve.get_point_out(1))
		assert(direction.x>25 and absf(direction.x+direction.y)<0.01)
		assert(absf((corner-a).x-(corner-a).y)<0.01)
		UI.mouse(tree,corner,true)
		UI.mouse(tree,corner+Vector2.ONE,false)
		var edited=owner.document.shapes[0]
		assert(edited.curve.get_point_out(1)==Vector2.ZERO and edited.curve.get_point_in(1)==shape.curve.get_point_in(1))
		UI.click(tree,corner+Vector2(115,-70))
		UI.click(tree,a)
		assert(owner.document.shapes[0].closed and (owner.document.shapes[0].fill.a>0)==(preset=="form"))
		assert(w.mode=="pick")
	print("PASS Outline and Shape constrain both Shift angles, tolerate click jitter and close with original fill rules")
	h.focus(art)
	w.modes.nodes.pressed.emit()
	await UI.frames(tree,5)
	assert(h.nodes.art==art and h.nodes.active==0)
	var path=art.document.shapes[0]
	var old_ids=path.point_ids.duplicate()
	var u=0.373
	var hit=c.global_position+h.nodes.matrix()*path.curve.sample(0,u)
	var handle=hit+Vector2(16,-22)
	UI.drag(tree,hit,handle)
	var result=art.document.shapes[0]
	assert(result.point_ids==old_ids and (c.global_position+h.nodes.matrix()*result.curve.sample(0,u)).distance_to(handle)<0.005)
	assert(History.native(w))
	await UI.frames(tree,4)
	preload("workspace_actions_check.gd").double_click(hit)
	await UI.frames(tree,6)
	var divided=art.document.shapes[0]
	assert(divided.curve.point_count==4 and divided.point_ids[0]==old_ids[0] and divided.point_ids[2]==old_ids[1])
	assert((c.global_position+h.nodes.matrix()*divided.curve.get_point_position(1)).distance_to(hit)<0.005)
	preload("workspace_actions_check.gd").verify_first_split(path, divided, u, h.nodes.matrix())
	assert(History.native(w) and art.document.shapes[0].point_ids==old_ids)
	print("PASS affine bend and double-click split use the exact same cubic parameter as the magnet")

static func test_projection():
	var magnet=preload("res://addons/atelier/editor/gizmos.gd")
	var arc=[Vector2.ZERO,Vector2(0,16000),Vector2(16000,16000),Vector2(16000,0)]
	for t in [0.0,0.113,0.5,0.937,1.0]:
		var q=arc[0].bezier_interpolate(arc[1],arc[2],arc[3],t)
		var n=arc[0].bezier_derivative(arc[1],arc[2],arc[3],t).orthogonal().normalized()
		assert(magnet.nearest_cubic(arc,q+n*5.0).distance_to(q)<0.01)
	var loop=[Vector2.ZERO,Vector2(640,580),Vector2(-670,580),Vector2.ZERO]
	for t in [0.003,0.15,0.63,0.995]:
		var q=loop[0].bezier_interpolate(loop[1],loop[2],loop[3],t)
		assert(magnet.nearest_cubic(loop,q).distance_to(q)<0.001)
	var flat=[Vector2.ONE,Vector2.ONE,Vector2.ONE,Vector2.ONE]
	assert(magnet.nearest_cubic(flat,Vector2.ZERO)==Vector2.ONE)
	print("PASS nearest cubic tests endpoints, interior normals, loop and collapsed control hull")

static func open_joins(h,tree,w,c):
	for zoom in [0.5,1.0,2.0]:
		c.zoom=zoom
		c.offset=Vector2(100,100)
		for delta in [Vector2(290,80),Vector2(0,276),Vector2(-187,153),Vector2(-334,56)]:
			# One fresh layer per zoom/angle, as in the original width oracle.
			w.choose("new")
			assert(w.mode=="pen" and h.pen.target==h.chosen and h.pen.creation_kind=="")
			assert(h.chosen.document.shapes.is_empty())
			await UI.frames(tree,2)
			var art=h.chosen
			var start=c.global_position+c.offset+Vector2(195,74)
			var joint=start+Vector2(168,0)
			UI.click(tree,start)
			UI.click(tree,joint)
			await UI.frames(tree,3)
			var width=art.overlay_paths[0][3]
			assert(width>0)
			UI.click(tree,joint+delta)
			await UI.frames(tree,3)
			var shape=art.document.shapes[0]
			var path=art.overlay_paths[0][1]
			assert(not shape.closed and shape.curve.point_count==3 and art.overlay_paths[0][3]==width)
			var b=shape.curve.get_point_position(1)
			var k=path.find(b)
			assert(k>0 and k<path.size()-1)
			var sides=R.affine_stroke_sides(path,width)
			var mesh=R.strip_mesh(sides)
			# A smooth miter can have one or two cross-section rows even
			# when the old binary needs_bevel() predicate is false. Measure
			# the real tessellated coverage, not an assumed row index.
			var incoming=(b-path[0]).normalized()
			var outgoing=(path[-1]-b).normalized()
			for segment in [[path[0],b,incoming],[b,path[-1],outgoing]]:
				var center=segment[0].lerp(segment[1],0.5)
				var span=strip_cross_section(mesh,center,segment[2])
				assert(span.is_finite() and absf(span.x+width*0.5)<0.002 and absf(span.y-width*0.5)<0.002,str([zoom,delta,width,span]))
			# Joint coverage must remain continuous on both approaches,
			# including immediately around the shared centre.
			for unit in [incoming*-1,outgoing]:
				for d in [0.0,width*0.02,width*0.25,width*0.5,width]:
					var span=strip_cross_section(mesh,b+unit*d,unit)
					assert(span.is_finite() and span.x<=0.00002 and span.y>=-0.00002,str([zoom,delta,d,span]))
			var room=minf(path[k-1].distance_to(b),path[k+1].distance_to(b))
			var n0=Vector2(incoming.y,-incoming.x)
			var n1=Vector2(outgoing.y,-outgoing.x)
			var left=PackedVector2Array()
			var right=PackedVector2Array()
			R.append_join(left,right,b,n0,n1,width*0.5,room)
			var outer=left if n0.cross(n1)>0 else right
			var inner=right if n0.cross(n1)>0 else left
			for v in outer:
				assert(v.is_finite() and v.distance_to(b)<=width*0.5*R.MITER_LIMIT+0.002,str([zoom,delta,v]))
			for v in inner:
				assert(v.is_finite() and v.distance_to(b)<=sqrt(pow(width*0.5,2)+room*room)+0.002,str([zoom,delta,v]))
			w.pen_finish.pressed.emit()
	print("PASS open A-B-C actual strip width, continuous centre coverage and bounded join at 4 angles and 3 zooms")

# Intersect every triangle with a line normal to the segment. Merge only
# contiguous signed intervals and return the interval containing the centre.
# A second leg at an almost reversal can intersect the same infinite normal;
# disconnected intervals are legitimate, never count them as extra width.
static func strip_cross_section(mesh:Dictionary,center:Vector2,axis:Vector2)->Vector2:
	var ranges=[]
	var normal=axis.orthogonal()
	for k in range(0,mesh.indices.size(),3):
		var hits=[]
		for j in 3:
			var a=mesh.points[mesh.indices[k+j]]-center
			var b=mesh.points[mesh.indices[k+(j+1)%3]]-center
			var x=a.dot(axis)
			var y=b.dot(axis)
			if absf(x)<0.000001:hits.append(a.dot(normal))
			if x*y<0.0:
				hits.append(a.lerp(b,x/(x-y)).dot(normal))
		if hits.size()>=2:ranges.append(Vector2(hits.min(),hits.max()))
	ranges.sort_custom(func(a,b):return a.x<b.x)
	var merged=[]
	for r in ranges:
		if merged.is_empty() or r.x>merged[-1].y+0.00002:merged.append(r)
		else:merged[-1].y=maxf(merged[-1].y,r.y)
	for r in merged:
		if r.x<=0.00002 and r.y>=-0.00002:return r
	return Vector2.INF

static func unified(h,tree,w,c,root):
	var buttons=preload("edit20_palette_check.gd")
	w.create_figure.pressed.emit()
	w.show_category("draw",false)
	await UI.frames(tree,8)
	for id in ["line", "outline", "form"]:
		assert(w.draw_buttons[id].get_parent() == w.tool_palette.groups.pen)
	assert(w.tool_palette.groups.pen.items.filter(func(b): return b.visible).size() == 1)
	await buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var art=h.chosen
	assert(w.mode=="pen" and art==h.pen.target and art.document.shapes.is_empty())
	c.zoom=1
	c.offset=Vector2(80,80)
	var a=c.global_position+c.offset+Vector2(120,90)
	var b=a+Vector2(220,0)
	var d=b+Vector2(0,170)
	UI.click(tree,a)
	UI.click(tree,b)
	var enter=InputEventKey.new()
	enter.keycode=KEY_ENTER
	enter.pressed=true
	tree.root.push_input(enter,true)
	await UI.frames(tree,4)
	assert(h.pen.active=="" and w.mode=="pen" and h.pen.finished_path)
	await buttons.click_button(tree,w.pen_new,w.toolbar_view.scroll)
	UI.click(tree,d)
	UI.click(tree,d+Vector2(68,42))
	await UI.frames(tree,4)
	assert(art.document.shapes.size()==2 and art.document.shapes[0].curve.point_count==2)
	await buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(h.nodes.active==1)
	await buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	UI.click(tree,d+Vector2(-110,10))
	assert(art.document.shapes.size()==3 and art.document.shapes[1].curve.point_count==2)
	w.pen_paths.select(1)
	w.pen_paths.item_selected.emit(1)
	UI.click(tree,d)
	assert(art.document.shapes[0].curve.point_count==3 and art.document.shapes[0].fill.a==0)
	UI.click(tree,a)
	await UI.frames(tree,4)
	assert(art.document.shapes[0].closed)
	h.pen.fill_switch.button_pressed=false
	h.pen.fill_switch.button_pressed=true
	assert(art.document.shapes[0].fill.a>0)
	print("PASS visible Pen from Figure, Enter, new paths, explicit resume, first-node closure and fill")
	await buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(h.nodes.active==0)
	var mid=(a+b)*0.5
	var end=mid+Vector2(0,58)
	var before=art.document
	var ids=before.shapes[0].point_ids.duplicate()
	var offsets=PackedVector2Array([Vector2.ZERO,Vector2(1,5),Vector2.ZERO,Vector2.ZERO])
	var token=before.shapes[0].svg_id
	art.parameters={"@manual":{"title":"Probe","tracks":{token:{100:offsets}}}}
	UI.click(tree,mid)
	assert(h.nodes.edges==[0] and is_same(art.document,before))
	UI.mouse(tree,mid,true)
	move(tree,end)
	assert(not is_same(art.document,before))
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	UI.mouse(tree,end,false)
	assert(is_same(art.document,before))
	UI.drag(tree,mid,end)
	var s=art.document.shapes[0]
	assert(s.point_ids==ids and s.curve.point_count==4)
	assert((c.global_position+h.nodes.matrix()*s.curve.sample(0,0.5)).distance_to(end)<0.1)
	assert(History.native(w) and is_same(art.document,before))
	assert(History.native(w,true))
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK)
	var file="res://tests/proof/UnifiedPen.tscn"
	assert(ResourceSaver.save(scene,file)==OK)
	var copy=ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var restored=copy.get_node(root.get_path_to(art)).document.shapes[0]
	assert(restored.point_ids==ids and restored.curve.get_point_out(0)==s.curve.get_point_out(0))
	assert(copy.get_node(root.get_path_to(art)).parameters["@manual"].tracks[token][100]==offsets)
	copy.free()
	print("PASS segment click, direct bend, Escape, native Undo/Redo and save/load preserve point IDs")
