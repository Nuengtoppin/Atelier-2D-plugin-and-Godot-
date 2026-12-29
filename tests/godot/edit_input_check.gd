@tool
extends RefCounted

## Command ownership in the real Edit window, including Godot's native Delete.
const UI = preload("edit20_palette_check.gd")
const Events = preload("window_gesture_check.gd")
const Actions = preload("workspace_actions_check.gd")
const Inspector = preload("edit21_inspector_check.gd")
const L = preload("res://addons/atelier/editor/localization.gd")
const Profile = preload("res://addons/atelier/runtime/ink_profile.gd")


static func key(tree, code: Key, ctrl := false, alt := false):
	Events.key(code, ctrl, false, alt)
	await UI.frames(tree, 8)


static func type_value(tree, field: LineEdit, value: String, clip: ScrollContainer):
	clip.ensure_control_visible(field)
	await UI.frames(tree, 6)
	Actions.click(field.get_global_rect().get_center())
	await UI.frames(tree, 4)
	assert(field.has_focus())
	Events.key(KEY_A, true)
	Events.key(KEY_DELETE)
	await UI.frames(tree, 2)
	assert(field.has_focus() and field.text.is_empty() and not has_confirmation(tree.root))
	for i in value.length():
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.keycode = value.unicode_at(i)
			event.unicode = event.keycode
			event.pressed = pressed
			Input.parse_input_event(event)
	await key(tree, KEY_ENTER)


static func has_confirmation(node: Node) -> bool:
	return visible_confirmation(node) != null


static func visible_confirmation(node: Node) -> ConfirmationDialog:
	for child in node.get_children(true):
		if child is Window and not child.visible: continue
		if child is ConfirmationDialog: return child
		var dialog := visible_confirmation(child)
		if dialog: return dialog
	return null


static func escape_confirmation(tree):
	var dialog := visible_confirmation(tree.root)
	assert(dialog != null)
	if dialog.is_embedded():
		await key(tree, KEY_ESCAPE)
		return
	# A native dialog owns a separate window. Pressing Esc can close it
	# before release, so keep the same destination for both events.
	var window_id := dialog.get_window_id()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.window_id = window_id
		event.keycode = KEY_ESCAPE
		event.pressed = down
		Input.parse_input_event(event)
	await UI.frames(tree, 8)


static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root(): break
	tree.root.size = Vector2i(1920, 1080)
	Input.use_accumulated_input = false
	await UI.frames(tree, 50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 25)
	var root := EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path == "res://Workshop.tscn" and root.get_child_count() == 0)
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var w = h.edit_screen
	await UI.click_button(tree, h.workspace.layers.edit_new)
	var art = h.chosen
	assert(w.commands.width.disabled and h.line_style.width_button.disabled)
	await Actions.tool(h, "line")
	await UI.click_button(tree, w.pen_new, w.toolbar_view.scroll)
	assert(h.pen.creation_kind == "line")
	await type_value(tree, h.pen.width.get_line_edit(), "1.25", w.toolbar_view.scroll)
	var start: Vector2 = w.canvas.global_position + Vector2(230, 260)
	Actions.drag(start, start + Vector2(420, 0))
	await check_line(h, art, history)
	await check_line_bends(h, art, history)
	await Actions.tool(h, "line")
	await key(tree, KEY_V, false, true)
	assert(w.mode == "pick" and h.chosen == art and w.canvas.has_focus())
	assert(not h.picking.path_intent() and h.picking.frame_allowed())
	var version := history.get_version()
	await key(tree, KEY_DELETE)
	assert(has_confirmation(tree.root))
	await escape_confirmation(tree)
	assert(not has_confirmation(tree.root) and h.chosen == art and history.get_version() == version)
	print("PASS + Path retains Open Path and Delete still asks about a selected whole layer")
	await check_style(h, art, history)
	await check_width(h, art, history)
	await check_nodes(h, art, history)
	await check_pen(h, history)
	tree.quit()


static func check_line(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var doc = art.document
	var version := history.get_version()
	var xf: Transform2D = art.global_transform
	var at := midpoint(h, art)
	var to := at + Vector2(0, 62)
	# No frame wait or preliminary click between the shortcut and the drag.
	Events.key(KEY_V)
	Actions.drag(at, to)
	await UI.frames(tree, 6)
	assert(w.mode == "pick" and art.document.shapes.size() == 1)
	var bent = art.document.shapes[0]
	assert(bent.point_ids == doc.shapes[0].point_ids and bent.curve.point_count == 2)
	for i in 2: assert(bent.curve.get_point_position(i) == doc.shapes[0].curve.get_point_position(i))
	var view = h.canvas_for(art) * bent.matrix
	assert((view * bent.curve.sample(0, 0.5) + w.canvas.global_position).distance_to(to) < 1)
	assert(history.get_version() == version + 1 and art.global_transform == xf and not art.has_meta("atelier_pivot"))
	await key(tree, KEY_Z, true)
	assert(history.get_version() == version and is_same(art.document, doc))
	# At 1.25 px a near miss used to scale the whole frame or miss the sample.
	var near := at + Vector2(0, 3)
	Actions.drag(near, near + Vector2(0, 62))
	await UI.frames(tree, 4)
	assert(art.global_transform == xf and not art.document.shapes[0].curve.get_point_out(0).is_zero_approx())
	await key(tree, KEY_Z, true)
	assert(history.get_version() == version and is_same(art.document, doc))
	Events.key(KEY_I)
	Actions.click(near)
	await UI.frames(tree, 4)
	assert(w.color_tools.stroke_bucket and h.pen.stroke.color == doc.shapes[0].stroke)
	await key(tree, KEY_V)
	Actions.drag(at, at + Vector2(0, 5))
	await UI.frames(tree, 4)
	assert(history.get_version() == version and is_same(art.document, doc))
	Events.button(at, true)
	Events.motion(at, to)
	await UI.frames(tree, 3)
	assert(art.pen_preview and w.gesture_active())
	await key(tree, KEY_ESCAPE)
	Events.button(to, false)
	await UI.frames(tree, 4)
	assert(not art.pen_preview and not w.gesture_active() and art.global_transform == xf)
	assert(history.get_version() == version and is_same(art.document, doc))
	var grip: Vector2 = w.canvas.global_position + h.frame.layout(art).pts[h.frame.MOVE_HANDLE]
	Actions.drag(grip, grip + Vector2(30, 20))
	await UI.frames(tree, 6)
	assert(art.global_transform != xf and history.get_version() == version + 1 and is_same(art.document, doc))
	await key(tree, KEY_Z, true)
	assert(art.global_transform.is_equal_approx(xf) and history.get_version() == version)
	print("PASS Line to V bends once at the pivot, keeping endpoints and IDs. Esc cancels and the move handle still moves the layer")


static func check_line_bends(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var doc = art.document
	var version := history.get_version()
	var a := Actions.point(h, art, 0, 0)
	var b := Actions.point(h, art, 0, 1)
	var axis := b - a
	var view: Transform2D = h.canvas_for(art) * doc.shapes[0].matrix
	# On a straight path the chord fraction differs from the cubic parameter.
	# Each row gives a grip, a pointer delta and the expected midpoint change.
	for row in [
		[0.5, Vector2(0, 7), Vector2(0, 7)],
		[0.125, Vector2(0, 56), Vector2(0, 35)],
		[0.875, Vector2(0, -56), Vector2(0, -35)],
		[0.25, Vector2(48, 64), Vector2(36, 48)],
		[0.5, Vector2(-160, 48), Vector2(-axis.x / 4, 48)],
		[0.5, Vector2(0, 84), Vector2(0, 84)],
	]:
		var at := a.lerp(b, row[0])
		Actions.drag(at, at + row[1])
		await UI.frames(tree, 3)
		var shape = art.document.shapes[0]
		assert(history.get_version() == version + 1 and shape.point_ids == doc.shapes[0].point_ids)
		assert(Actions.point(h, art, 0, 0) == a and Actions.point(h, art, 0, 1) == b)
		for t in [0.125, 0.5, 0.875]:
			var expected: Vector2 = a.lerp(b, t) + row[2] * (4 * t * (1 - t))
			var actual: Vector2 = h.edit_screen.canvas.global_position + view * shape.curve.sample(0, t)
			assert(actual.distance_to(expected) < 0.01, str([row, t, expected, actual]))
		await key(tree, KEY_Z, true)
		assert(is_same(art.document, doc))
	var center := a.lerp(b, 0.5)
	Actions.drag(center, center + Vector2(80, 0))
	assert(is_same(art.document, doc) and history.has_redo())
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 5)
	var first = art.document
	assert(history.get_version() == version + 1)
	# Re-gripping a curve still edits the picked point on its existing cubic.
	var grab := a.lerp(b, 0.25) + Vector2(0, 63)
	var target := grab + Vector2(0, 12)
	Actions.drag(grab, target)
	await UI.frames(tree, 4)
	var edited = art.document.shapes[0]
	assert(history.get_version() == version + 2 and edited.point_ids == doc.shapes[0].point_ids)
	assert((h.edit_screen.canvas.global_position + view * edited.curve.sample(0, 0.25)).distance_to(target) < 0.1)
	var root := EditorInterface.get_edited_scene_root()
	var scene := PackedScene.new()
	assert(scene.pack(root) == OK)
	var file := "res://tests/proof/LineBend.tscn"
	assert(ResourceSaver.save(scene, file) == OK)
	var copy = ResourceLoader.load(file, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var restored = copy.get_node(root.get_path_to(art))
	var saved = restored.document.shapes[0]
	assert(saved.point_ids == edited.point_ids and saved.svg_id == edited.svg_id)
	assert(restored.transform.is_equal_approx(art.transform) and saved.matrix.is_equal_approx(edited.matrix))
	assert(saved.curve.get_point_out(0).distance_to(edited.curve.get_point_out(0)) < 0.001)
	assert(saved.curve.get_point_in(1).distance_to(edited.curve.get_point_in(1)) < 0.001)
	copy.free()
	await key(tree, KEY_Z, true)
	assert(is_same(art.document, first))
	await key(tree, KEY_Z, true)
	assert(is_same(art.document, doc))
	print("PASS V first bend, off-center grip, diagonal limit, parallel pull, Redo, cubic re-grip and reload")


static func check_style(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var bar = w.toolbar_view
	await UI.click_button(tree, w.commands.parameters, w.palette_scroll)
	await UI.click_button(tree, bar.more)
	for b in bar.shortcuts.get_children():
		if b is Button and b.accessibility_name == L.t("Инспектор"):
			await UI.click_button(tree, b)
			break
	var inspector := EditorInterface.get_inspector()
	assert(not bar.popup.visible and inspector.is_visible_in_tree() and inspector.get_edited_object() == art)
	print("PASS More > Inspector reveals the selected Art even from a different dock tab")
	for width in [1.25, 300.0]:
		if width == 300.0:
			await Actions.tool(h, "nodes")
			await key(tree, KEY_W)
			var line = h.line_style
			await type_value(tree, line.fields.width.get_line_edit(), "300", line.panel)
			await UI.click_button(tree, line.button, bar.scroll)
		var panel = Inspector.panel(h, art)
		var doc = art.document
		var version := history.get_version()
		assert(panel.is_visible_in_tree() and panel.width.value == width and doc.shapes[0].width == width)
		await UI.click_button(tree, panel.style_apply, inspector)
		assert(is_same(art.document, doc) and history.get_version() == version)
		var hex := "BB7711" if width == 1.25 else "992244"
		await type_value(tree, panel.stroke_hex, hex, inspector)
		assert(art.document.shapes[0].width == width and art.document.shapes[0].stroke == Color(hex))
		assert(history.get_version() == version + 1)
		await key(tree, KEY_Z, true)
		assert(is_same(art.document, doc) and history.get_version() == version)
		print("PASS Inspector no-op, HEX and one Undo preserve width ", width)
	await key(tree, KEY_Z, true)
	assert(art.document.shapes[0].width == 1.25)


static func midpoint(h, art) -> Vector2:
	return Actions.point(h, art, 0, 0).lerp(Actions.point(h, art, 0, 1), 0.5)


static func check_width(h, art, history: UndoRedo):
	var w = h.edit_screen
	var tree = h.get_tree()
	var line = h.line_style
	await Actions.tool(h, "nodes")
	assert(not h.nodes.selection and not h.picking.path_intent() and w.canvas.has_focus())
	await key(tree, KEY_DELETE)
	assert(has_confirmation(tree.root))
	await escape_confirmation(tree)
	assert(not has_confirmation(tree.root) and h.chosen == art)
	var caption: String = w.mode_caption.text
	await UI.click_button(tree, line.width_button, w.toolbar_view.scroll)
	assert(line.canvas_mode and w.commands.width.button_pressed)
	var doc = art.document
	var version := history.get_version()
	var snapshot := Events.snapshot(art)
	var at := midpoint(h, art)
	var to := at - Vector2(0, 10)
	Events.button(at, true)
	Events.motion(at, to)
	await UI.frames(tree, 3)
	assert(line.drag and art.pen_preview != null)
	await key(tree, KEY_ESCAPE)
	Events.button(to, false)
	await UI.frames(tree, 4)
	assert(line.canvas_mode and not line.drag and art.pen_preview == null)
	assert(is_same(art.document, doc) and Events.snapshot(art) == snapshot)
	assert(Profile.pins(doc.shapes[0]).is_empty() and history.get_version() == version)
	await key(tree, KEY_ESCAPE)
	assert(not line.canvas_mode and not line.enabled() and not w.commands.width.button_pressed)
	assert(w.mode_caption.text == caption and w.tool_palette.groups.nodes.face == w.commands.nodes)
	assert(w.toolbar_view.modifiers.is_visible_in_tree() and not line.width_button.button_pressed)
	print("PASS Esc cancels a live Width draft and release, then restores the Nodes controls")
	await key(tree, KEY_W)
	assert(line.panel.visible and line.enabled())
	await key(tree, KEY_V, false, true)
	await key(tree, KEY_N)
	assert(w.mode == "nodes" and not line.panel.visible and not line.enabled())
	await UI.click_button(tree, line.width_button, w.toolbar_view.scroll)
	Actions.drag(midpoint(h, art), midpoint(h, art) - Vector2(0, 10))
	await UI.frames(tree, 8)
	assert(Profile.pins(art.document.shapes[0]).size() == 1)
	await key(tree, KEY_R)
	await key(tree, KEY_DELETE)
	assert(w.canvas.ruler_button.button_pressed and not has_confirmation(tree.root))
	assert(Profile.pins(art.document.shapes[0]).size() == 1 and history.get_version() == version + 1)
	await key(tree, KEY_R)
	await key(tree, KEY_DELETE)
	assert(not has_confirmation(tree.root) and Profile.pins(art.document.shapes[0]).is_empty())
	await key(tree, KEY_Z, true)
	assert(Profile.pins(art.document.shapes[0]).size() == 1)
	await key(tree, KEY_Z, true)
	assert(is_same(art.document, doc) and history.get_version() == version)
	await key(tree, KEY_ESCAPE)
	print("PASS W does not re-arm on tool switch and marker Delete is one local undoable action")


static func check_pending(h, art, history: UndoRedo):
	var w = h.edit_screen
	var tree = h.get_tree()
	var line = h.line_style
	var version := history.get_version()
	var doc = art.document
	assert(h.nodes.connection_pending() and w.gesture_active())
	assert(w.commands.width.disabled and line.width_button.disabled and line.button.disabled)
	for code in [KEY_W, KEY_V, KEY_I]: await key(tree, code)
	assert(w.mode == "nodes" and not w.color_tools.sampling)
	assert(h.nodes.connection_pending() and not line.panel.visible and not line.enabled())
	var at := midpoint(h, art)
	Actions.drag(at, at - Vector2(0, 20))
	await UI.frames(tree, 6)
	assert(h.nodes.connection_pending() and not line.drag)
	await key(tree, KEY_Z, true)
	assert(not h.nodes.connection_pending() and not w.gesture_active() and not line.button.disabled)
	assert(is_same(art.document, doc) and history.get_version() == version)
	assert(Profile.pins(doc.shapes[0]).is_empty() and art.pen_preview == null)


static func check_node_labels(h, art):
	var tree = h.get_tree()
	var w = h.edit_screen
	var at := Actions.point(h, art, 0, 1)
	for command in [4, 5]:
		Events.button(at, true, MOUSE_BUTTON_RIGHT)
		Events.button(at, false, MOUSE_BUTTON_RIGHT)
		await UI.frames(tree, 4)
		var menu = h.nodes.node_menu
		await UI.select_item(tree, menu, menu.get_item_index(command))
		var mode := 1 if command == 4 else 0
		assert(Actions.Contour.node_mode(art.document.shapes[0], 1) == mode)
		assert(h.nodes.tangents.selected == mode and w.tangent.selected == mode)
	await key(tree, KEY_Z, true)
	assert(w.tangent.selected == 1)
	await Actions.option(h, w.tangent, 3, w.context_rows[w.node_tools])
	var handle: Vector2 = at + h.nodes.matrix().basis_xform(art.document.shapes[0].curve.get_point_out(1))
	Actions.drag(handle, handle + Vector2(0, 20))
	await UI.frames(tree, 5)
	assert(Actions.Contour.node_mode(art.document.shapes[0], 1) == 1 and w.tangent.selected == 1)
	var doc = art.document
	Events.button(handle + Vector2(0, 20), true)
	preload("rotation_ux_check.gd").send(tree, handle + Vector2(0, 40), "motion", true)
	assert(h.nodes.tangents.selected == 0)
	await key(tree, KEY_ESCAPE)
	Events.button(handle + Vector2(0, 40), false)
	await UI.frames(tree, 5)
	assert(is_same(art.document, doc) and w.tangent.selected == 1 and h.nodes.tangents.selected == 1)
	for i in 3: await key(tree, KEY_Z, true)
	print("PASS Both Nodes selectors follow Smooth, Corner, Undo, manual Auto edit and Esc after Shift")


static func check_nodes(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var doc = art.document
	var version := history.get_version()
	Actions.double_click(midpoint(h, art))
	await UI.frames(tree, 8)
	assert(art.document.shapes[0].curve.point_count == 3)
	await check_node_labels(h, art)
	Actions.click(Actions.point(h, art, 0, 0), true)
	assert(h.nodes.points_selected().size() == 2)
	await key(tree, KEY_DELETE)
	assert(not has_confirmation(tree.root) and history.get_version() == version + 1)
	await key(tree, KEY_ESCAPE)
	Actions.click(Actions.point(h, art, 0, 1))
	await key(tree, KEY_DELETE)
	assert(not has_confirmation(tree.root) and art.document.shapes[0].curve.point_count == 2)
	await key(tree, KEY_Z, true)
	assert(art.document.shapes[0].curve.point_count == 3)
	await key(tree, KEY_Z, true)
	assert(is_same(art.document, doc) and history.get_version() == version)
	print("PASS Delete on an inserted node removes just that node and Undo restores it")
	Actions.click(Actions.point(h, art, 0, 0))
	await UI.frames(tree, 5)
	await UI.click_button(tree, w.commands.join, w.palette_scroll)
	assert(not h.nodes.pending_join.is_empty())
	await check_pending(h, art, history)
	print("PASS Pending endpoint join owns W and first Undo without leaving a pin")
	await UI.click_button(tree, h.workspace.layers.edit_new)
	var second = h.chosen
	await Actions.tool(h, "line")
	var start: Vector2 = w.canvas.global_position + Vector2(230, 420)
	Actions.drag(start, start + Vector2(420, 0))
	await key(tree, KEY_N)
	var at := Actions.point(h, second, 0, 0)
	Events.button(at, true, MOUSE_BUTTON_RIGHT)
	Events.button(at, false, MOUSE_BUTTON_RIGHT)
	await UI.frames(tree, 5)
	var menu = h.nodes.node_menu
	assert(menu.visible)
	await UI.select_item(tree, menu, menu.get_item_index(30))
	assert(not h.nodes.links.pending.is_empty())
	await check_pending(h, second, history)
	print("PASS Pending point link owns W and first Undo without leaving a pin")


static func check_pen(h, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var art = h.chosen
	await Actions.tool(h, "pen")
	await UI.click_button(tree, w.pen_new, w.toolbar_view.scroll)
	var start: Vector2 = w.canvas.global_position + Vector2(290, 210)
	Actions.click(start)
	Actions.click(start + Vector2(150, 0))
	await UI.frames(tree, 8)
	var version := history.get_version()
	var doc = art.document
	var snapshot := Events.snapshot(art)
	assert(doc.shapes.size() == 2 and doc.shapes[1].curve.point_count == 2)
	var at := start + Vector2(240, 0)
	var to := at + Vector2(30, 30)
	Events.button(at, true)
	Events.motion(at, to)
	await UI.frames(tree, 4)
	assert(h.pen.draft)
	await key(tree, KEY_ESCAPE)
	Events.button(to, false)
	await UI.frames(tree, 5)
	assert(not h.pen.draft and is_same(art.document, doc) and Events.snapshot(art) == snapshot)
	assert(history.get_version() == version and w.mode == "pen" and h.pen.enabled.button_pressed)
	await key(tree, KEY_DELETE)
	assert(not has_confirmation(tree.root) and art.document.shapes[1].curve.point_count == 1)
	await key(tree, KEY_Z, true)
	assert(is_same(art.document, doc) and history.get_version() == version)
	print("PASS Esc cancels the held Pen draft and Delete steps back only the last authored anchor")
	await key(tree, KEY_ENTER)
	assert(h.pen.finished_path)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = start + Vector2(250, 110)
	press.global_position = press.position
	press.alt_pressed = true
	press.pressed = true
	Input.parse_input_event(press)
	Events.motion(press.position, press.position + Vector2(30, 0))
	await UI.frames(tree, 4)
	assert(h.pen.draft)
	await key(tree, KEY_DELETE)
	assert(h.pen.draft and not has_confirmation(tree.root))
	await key(tree, KEY_ESCAPE)
	Events.button(press.position + Vector2(30, 0), false)
	await UI.frames(tree, 4)
	assert(not h.pen.draft and is_same(art.document, doc) and history.get_version() == version)
	print("PASS A held Alt stroke after Finish cannot delete the layer or leave a draft")
	await UI.click_button(tree, w.pen_new, w.toolbar_view.scroll)
	# Keep the first press away from the endpoints of the preceding path.
	start += Vector2(0, 92)
	Actions.drag(start, start + Vector2(35, 0))
	Actions.click(start + Vector2(150, 0))
	Actions.click(start + Vector2(150, 100))
	await UI.frames(tree, 5)
	doc = art.document
	version = history.get_version()
	var open = doc.shapes.back()
	assert(open.curve.point_count == 3 and not open.curve.get_point_out(0).is_zero_approx(), str(Events.snapshot(art)))
	for dy in [0, 3, 64]:
		Events.button(start, true)
		assert(not open.closed and h.pen.draft and is_same(art.document, doc))
		var end := start + Vector2(0, dy)
		if dy: Events.motion(start, end)
		Events.button(end, false)
		await UI.frames(tree, 5)
		var closed = art.document.shapes.back()
		assert(closed.closed and closed.curve.point_count == 4 and closed.point_ids.slice(0, 3) == open.point_ids)
		assert(closed.curve.get_point_position(3) == open.curve.get_point_position(0))
		assert(closed.curve.get_point_out(0) == open.curve.get_point_out(0))
		var tangent: Vector2 = closed.curve.get_point_in(3)
		if dy < 7: assert(tangent == open.curve.get_point_in(0))
		else: assert((h.canvas_for(art) * closed.matrix).basis_xform(tangent).is_equal_approx(start - end))
		assert(history.get_version() == version + 1)
		await key(tree, KEY_Z, true)
		assert(history.get_version() == version and is_same(art.document, doc))
	print("PASS Pen closes on release, preserving the first tangent on taps and pulling only the incoming side on a drag")
