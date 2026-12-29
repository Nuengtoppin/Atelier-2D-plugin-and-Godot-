@tool
extends RefCounted

const Buttons = preload("edit20_palette_check.gd")

# All gesture events enter through Input and the editor Window, including both
# wheel transitions and the native Scene shortcuts. Never call a tool handler.
static func button(at: Vector2, down: bool, index := MOUSE_BUTTON_LEFT, mask := 0, shift := false, ctrl := false):
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = index
	event.button_mask = mask
	if down and index == MOUSE_BUTTON_LEFT:
		event.button_mask |= MOUSE_BUTTON_MASK_LEFT
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
	event.pressed = down
	Input.parse_input_event(event)

static func motion(start: Vector2, at: Vector2, mask := MOUSE_BUTTON_MASK_LEFT):
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = at - start
	event.screen_relative = event.relative
	event.button_mask = mask
	Input.parse_input_event(event)

static func key(code: Key, ctrl := false, shift := false, alt := false):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.alt_pressed = alt
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.pressed = down
		Input.parse_input_event(event)

static func wheel(canvas, at: Vector2, index: MouseButton):
	var zoom = canvas.zoom
	var local = at - canvas.global_position
	var anchor = canvas.camera().affine_inverse() * local
	for down in [true, false]:
		button(at, down, index, MOUSE_BUTTON_MASK_LEFT)
	assert(canvas.zoom > zoom if index == MOUSE_BUTTON_WHEEL_UP else canvas.zoom < zoom)
	assert((canvas.camera() * anchor).distance_to(local) < 0.01)
	assert(canvas.held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))

static func snapshot(art) -> Array:
	var result := []
	for shape in art.document.shapes:
		var curve: Curve2D = shape.curve
		var points := PackedVector2Array()
		for i in curve.point_count:
			points.append(curve.get_point_position(i))
			points.append(curve.get_point_in(i))
			points.append(curve.get_point_out(i))
		result.append([shape.svg_id, shape.point_ids.duplicate(), points])
	return result

static func anchor(host, index: int) -> Vector2:
	var curve = host.chosen.document.shapes[0].curve
	return host.edit_screen.canvas.global_position + host.nodes.matrix() * curve.get_point_position(index)

static func drag_with_zoom(host) -> Vector2:
	var canvas = host.edit_screen.canvas
	var start := anchor(host, 1)
	button(start, true)
	assert(host.nodes.drag != null and canvas.held)
	var at := start + Vector2(32, 24)
	motion(start, at)
	wheel(canvas, at, MOUSE_BUTTON_WHEEL_UP)
	var next := at + Vector2(19, -13)
	motion(at, next)
	wheel(canvas, next, MOUSE_BUTTON_WHEEL_DOWN)
	assert(host.nodes.drag != null and anchor(host, 1).distance_to(next) < 0.1)
	return next

static func check_first_shapes(host, history: UndoRedo):
	var tree = host.get_tree()
	var root = EditorInterface.get_edited_scene_root()
	var screen = host.edit_screen
	var canvas = screen.canvas
	for add in [screen.folder_button, host.workspace.layers.edit_new]:
		var before := history.get_current_action()
		await Buttons.click_button(tree, add)
		var layer = host.chosen
		assert(root.get_child_count() == 1 and layer.owner == root)
		assert(layer.get_parent() == root.get_child(0) and history.get_current_action() == before + 1)
		key(KEY_Z, true)
		await Buttons.frames(tree, 5)
		assert(root.get_child_count() == 0 and history.get_current_action() == before)
		key(KEY_Z, true, true)
		await Buttons.frames(tree, 5)
		assert(layer.owner == root and layer.get_parent() == root.get_child(0))
		key(KEY_Z, true)
		await Buttons.frames(tree, 5)
		assert(root.get_child_count() == 0)
	print("PASS first folder and empty drawing undo and redo with their implicit Figure")
	for tool in ["rectangle", "ellipse"]:
		assert(root.get_child_count() == 0)
		var action := history.get_current_action()
		await Buttons.click_button(tree, screen.draw_buttons[tool], screen.palette_scroll)
		var start = canvas.global_position + Vector2(260, 200)
		var finish = start + Vector2(180, 125)
		button(start, true)
		motion(start, finish)
		button(finish, false)
		await Buttons.frames(tree, 4)
		var art = host.chosen
		assert(art and art.owner == root and art.figure == root.get_child(0), str([tool, screen.mode, host.workspace.layers.status.text]))
		assert(art.document.shapes[0].closed and art.document.shapes[0].curve.point_count == 5)
		var geometry := snapshot(art)
		assert(history.get_current_action() == action + 1, str([tool, action, history.get_current_action()]))
		key(KEY_Z, true)
		await Buttons.frames(tree, 5)
		assert(root.get_child_count() == 0 and history.get_current_action() == action)
		key(KEY_Z, true, true)
		await Buttons.frames(tree, 5)
		assert(art.owner == root and snapshot(art) == geometry)
		key(KEY_Z, true)
		await Buttons.frames(tree, 5)
		assert(root.get_child_count() == 0)
	print("PASS first rectangle and ellipse each share a single native history entry with their Figure")
	# Check the actual editor dirty marker as well as UndoRedo's action index.
	var path: String = root.scene_file_path
	assert(path != "" and not path in EditorInterface.get_unsaved_scenes())
	await Buttons.click_button(tree, screen.redo_button, screen.category_scroll)
	assert(root.get_child_count() == 1 and path in EditorInterface.get_unsaved_scenes())
	await Buttons.click_button(tree, screen.undo_button, screen.category_scroll)
	assert(root.get_child_count() == 0 and not path in EditorInterface.get_unsaved_scenes())
	assert(history.has_redo())
	print("PASS toolbar Redo and Undo use native Scene history and restore the clean save marker")

static func check_selection(host, history: UndoRedo):
	var tree = host.get_tree()
	var screen = host.edit_screen
	var art = host.chosen
	var figure = host.rig.root
	var original := snapshot(art)
	var action := history.get_current_action()
	key(KEY_ESCAPE)
	for index in [0, 1]:
		var at := anchor(host, index)
		for down in [true, false]:
			button(at, down, MOUSE_BUTTON_LEFT, 0, true)
	assert(host.nodes.points_selected() == [0, 1])
	for category in ["rig", "deform", "motion", "draw"]:
		await Buttons.click_button(tree, screen.category_buttons[category], screen.category_scroll)
		assert(screen.category == category and screen.mode == "nodes" and host.chosen == art)
		assert(host.rig.root == figure and host.nodes.points_selected() == [0, 1])
		assert(snapshot(art) == original and history.get_current_action() == action)
	var at := anchor(host, 0)
	for down in [true, false]:
		button(at, down, MOUSE_BUTTON_LEFT, 0, false, true)
	assert(host.nodes.points_selected() == [1])
	for down in [true, false]:
		button(at, down, MOUSE_BUTTON_LEFT, 0, true)
	var end := drag_with_zoom(host)
	button(end, false)
	await Buttons.frames(tree, 4)
	var before: PackedVector2Array = original[0][2]
	var after: PackedVector2Array = snapshot(art)[0][2]
	var delta := after[0] - before[0]
	assert(not delta.is_zero_approx() and delta.is_equal_approx(after[3] - before[3]))
	for i in before.size():
		if i not in [0, 3]:
			assert(before[i] == after[i])
	assert(history.get_current_action() == action + 1)
	key(KEY_Z, true)
	await Buttons.frames(tree, 4)
	assert(snapshot(art) == original and history.get_current_action() == action)
	print("PASS Shift and Ctrl node selection survives all palette tabs, moves together and undoes in one step")

static func dismiss_over_drawing(host, history: UndoRedo):
	var tree = host.get_tree()
	var screen = host.edit_screen
	var canvas = screen.canvas
	var art = host.chosen
	var original := snapshot(art)
	var version := history.get_version()
	var group = screen.tool_palette.groups.select
	for popup in [group.arrow.get_popup(), screen.toolbar_view.popup]:
		if popup == screen.toolbar_view.popup:
			await Buttons.click_button(tree, screen.toolbar_view.more)
		else:
			await Buttons.click_button(tree, group.arrow, screen.palette_scroll)
		var at: Vector2 = canvas.global_position + canvas.size * 0.8
		assert(popup.visible and not Rect2(Vector2(popup.position), Vector2(popup.size)).has_point(at))
		button(at, true)
		await Buttons.frames(tree, 3)
		var captured: bool = canvas.held or screen.gesture_active()
		motion(at, at + Vector2(12, 4))
		button(at + Vector2(12, 4), false)
		await Buttons.frames(tree, 5)
		assert(not popup.visible and not captured and not screen.gesture_active(), popup.name)
		assert(screen.mode == "pen" and host.chosen == art and snapshot(art) == original)
		assert(history.get_version() == version)
	print("PASS a dismissing press and drag over Pen closes the popup without adding an anchor")


static func check(host):
	var tree = host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	Input.use_accumulated_input = false
	await Buttons.frames(tree, 48)
	EditorInterface.set_main_screen_editor("Edit")
	await Buttons.frames(tree, 24)
	var root = EditorInterface.get_edited_scene_root()
	var manager = host.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var screen = host.edit_screen
	var canvas = screen.canvas
	await check_first_shapes(host, history)
	await Buttons.click_button(tree, screen.modes.pen, screen.palette_scroll)
	await dismiss_over_drawing(host, history)
	# This fixture later drags both handles. Smooth continuation is opt-in.
	var continuation = screen.toolbar_view.modifiers
	await Buttons.click_button(tree, continuation, screen.toolbar_view.scroll)
	await Buttons.select_item(tree, continuation.get_popup(), continuation.get_popup().get_item_index(11))
	assert(host.pen.smooth_next)
	var art = host.chosen
	var origin = canvas.global_position + Vector2(280, 220)
	for offset in [Vector2.ZERO, Vector2(140, 50), Vector2(280, 0), Vector2(250, 170)]:
		var at = origin + offset
		button(at, true)
		motion(at, at + Vector2(30, 18))
		button(at + Vector2(30, 18), false)
	key(KEY_ENTER)
	await Buttons.click_button(tree, screen.modes.nodes, screen.palette_scroll)
	assert(screen.mode == "nodes" and host.chosen == art)
	var curve: Curve2D = art.document.shapes[0].curve
	assert(curve.point_count == 4 and not curve.get_point_in(1).is_zero_approx() and not curve.get_point_out(1).is_zero_approx())
	var original := snapshot(art)
	var action := history.get_current_action()
	var at := drag_with_zoom(host)
	var finish := at + Vector2(13, 11)
	button(finish, false)
	await Buttons.frames(tree, 3)
	assert(not canvas.held and host.nodes.drag == null and anchor(host, 1).distance_to(finish) < 0.1)
	var edited := snapshot(art)
	assert(history.get_current_action() == action + 1 and edited != original)
	key(KEY_Z, true)
	await Buttons.frames(tree, 4)
	assert(history.get_current_action() == action and snapshot(art) == original)
	print("PASS Window node drag, both wheel directions, release, one native Undo restores every point and handle")
	key(KEY_Z, true, true)
	await Buttons.frames(tree, 4)
	assert(history.get_current_action() == action + 1 and snapshot(art) == edited)
	key(KEY_Z, true)
	await Buttons.frames(tree, 4)
	assert(history.get_current_action() == action and snapshot(art) == original)
	print("PASS native Redo replays exact geometry and Undo restores the original")
	var version := history.get_version()
	assert(host.picking.select_path_targets([host.picking.path_ref([art, 0])]))
	screen.refresh()
	assert(host.picking.path_intent() and host.picking.selected_paths().size() == 1)
	at = drag_with_zoom(host)
	assert(snapshot(art) != original)
	var preview := snapshot(art)
	for id in ["warp", "weights", "bind"]:
		var why: String = host.workspace.path_scope_reason(id)
		assert(why != "" and screen.commands[id].disabled and screen.unavailable(id) == why)
		assert(not screen.invoke(id))
		screen.choose(id)
		assert(screen.mode == "nodes" and host.nodes.drag != null and canvas.held)
		assert(host.workspace.layers.status.text == why and not art.warp)
		assert(snapshot(art) == preview and history.get_version() == version)
	print("PASS whole-layer Warp, Mesh and Bind refuse a path without interrupting the active drag")
	# A mouse is already captured. Exercise the preset signal without
	# synthesizing a second pointer release over the toolbar.
	var camera: Transform2D = canvas.get_global_transform_with_canvas() * canvas.camera()
	for view in ["motion", "rig", "deform", "draw"]:
		screen.category_buttons[view].pressed.emit()
		await Buttons.frames(tree, 3)
		assert(screen.category == view and screen.mode == "nodes" and not screen.motion_visible())
		assert(host.chosen == art and canvas.held and host.nodes.drag != null)
		assert(snapshot(art) == preview and history.get_version() == version)
		var actual: Transform2D = canvas.get_global_transform_with_canvas() * canvas.camera()
		assert(actual.is_equal_approx(camera), str([view, camera, actual, canvas.get_global_rect()]))
		assert(anchor(host, 1).distance_to(at) < 0.1)
	key(KEY_ESCAPE)
	button(at, false)
	await Buttons.frames(tree, 4)
	assert(history.get_current_action() == action and history.get_version() == version and history.has_redo())
	assert(not canvas.held and host.nodes.drag == null and snapshot(art) == original)
	assert(host.picking.path_intent() and host.picking.selected_paths()[0].id == original[0][0])
	host.picking.clear_path_targets()
	print("PASS Window Escape restores every point and handle, preserves the redo branch and adds no undo step")

	at = drag_with_zoom(host)
	var stray := InputEventMouseMotion.new()
	stray.position = at + Vector2(280, 100)
	stray.global_position = stray.position
	stray.device = 32
	var pointer = canvas.last_pointer
	tree.root.push_input(stray, true)
	assert(canvas.held and host.nodes.drag != null and canvas.last_pointer == pointer)
	assert(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	key(KEY_Z, true)
	assert(not canvas.held and host.nodes.drag == null and snapshot(art) == original)
	button(at, false)
	assert(history.get_version() == version and history.has_redo())
	print("PASS stationary motion from another device leaves the drag intact and Ctrl+Z cancels only the preview")

	at = drag_with_zoom(host)
	key(KEY_V, false, false, true)
	assert(screen.mode == "pick" and host.chosen == art)
	assert(not canvas.held and host.nodes.drag == null and snapshot(art) == original)
	button(at, false)
	await Buttons.click_button(tree, screen.modes.nodes, screen.palette_scroll)
	at = drag_with_zoom(host)
	canvas.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	assert(not canvas.held and host.nodes.drag == null and snapshot(art) == original)
	button(at, false)
	assert(history.get_version() == version)
	print("PASS tool change and window focus loss release capture and restore exact geometry")

	# Another tool may replace only a tangent. Stable IDs and the same point
	# count are not proof that the old gesture still owns the document.
	var source: Dictionary = art.document
	for with_motion in [false, true]:
		at = drag_with_zoom(host)
		var incoming := source.duplicate()
		incoming.shapes = source.shapes.duplicate()
		incoming.shapes[0] = source.shapes[0].duplicate()
		var replacement: Curve2D = source.shapes[0].curve.duplicate()
		replacement.set_point_in(2, replacement.get_point_in(2) + Vector2(9, -17))
		incoming.shapes[0].curve = replacement
		art.document = incoming
		var expected := snapshot(art)
		assert(expected != original)
		if with_motion:
			motion(at, at + Vector2(14, -3))
		button(at + Vector2(17, 5), false)
		assert(not canvas.held and host.nodes.drag == null)
		assert(is_same(art.document, incoming) and snapshot(art) == expected)
		assert(history.get_version() == version and history.has_redo())
		art.document = source
	print("PASS replacing a curve during a drag preserves the incoming handles and history")

	var modified := InputEventKey.new()
	modified.keycode = KEY_SPACE
	modified.ctrl_pressed = true
	modified.pressed = true
	tree.root.push_input(modified, true)
	assert(not canvas.space_down and not canvas.panning)
	modified.pressed = false
	tree.root.push_input(modified, true)
	print("PASS modified Space cannot start free pan")

	await check_selection(host, history)
	await Buttons.click_button(tree, screen.category_buttons.rig)
	await Buttons.click_button(tree, screen.modes.chain, screen.palette_scroll)
	var start = canvas.global_position + Vector2(240, 430)
	button(start, true)
	button(start + Vector2(120, 20), false)
	key(KEY_ENTER)
	await Buttons.click_button(tree, screen.modes.joint, screen.palette_scroll)
	var bone = host.rig.bones()[0]
	var endpoint = canvas.global_position + host.rig.canvas() * host.rig.end(bone)
	var release = endpoint + Vector2(42, -30)
	action = history.get_current_action()
	button(endpoint + Vector2(2, 1), true)
	button(endpoint + Vector2(2, 1), false)
	assert(history.get_current_action() == action)
	button(endpoint, true)
	assert(host.rig.moving == bone)
	button(release, false)
	assert((canvas.global_position + host.rig.canvas() * host.rig.end(bone)).distance_to(release) < 0.1)
	assert(history.get_current_action() == action + 1 and not canvas.held)
	key(KEY_Z, true)
	await Buttons.frames(tree, 4)
	assert((canvas.global_position + host.rig.canvas() * host.rig.end(bone)).distance_to(endpoint) < 0.1)
	print("PASS joint ignores a stationary click and records a fast drag with only press and release")
	await check_panel_input(host, art, history)
	tree.quit()


static func scroll_panel(tree: SceneTree, panel: ScrollContainer, mask := 0):
	var at := panel.get_global_rect().get_center()
	if not mask:
		motion(at - Vector2.ONE, at, 0)
		await Buttons.frames(tree, 2)
	for down in [true, false]:
		button(at, down, MOUSE_BUTTON_WHEEL_DOWN, mask)
	await Buttons.frames(tree, 5)


static func check_panel_input(host, art, history: UndoRedo):
	var tree = host.get_tree()
	var w = host.edit_screen
	var c = w.canvas
	tree.root.size = Vector2i(1280, 720)
	host.focus(art)
	await Buttons.frames(tree, 14)
	await Buttons.click_button(tree, w.commands.nodes, w.palette_scroll)
	var inspector := EditorInterface.get_inspector()
	var dock: Node = inspector
	while dock and not dock is EditorDock:
		dock = dock.get_parent()
	assert(dock is EditorDock)
	dock.make_visible()
	await Buttons.frames(tree)
	c.fit()
	var version := history.get_version()
	var original := snapshot(art)
	var at := anchor(host, 1)
	button(at, true)
	motion(at, at + Vector2(17, 15))
	await Buttons.frames(tree, 3)
	assert(c.held and host.nodes.drag != null)
	var view: Transform2D = c.camera()
	var preview := snapshot(art)
	assert(preview != original)
	var context: ScrollContainer = w.toolbar_view.scroll
	inspector.scroll_vertical = 0
	context.scroll_horizontal = 0
	for panel in [inspector, w.palette_scroll, context]:
		await scroll_panel(tree, panel, MOUSE_BUTTON_MASK_LEFT)
		assert(c.held and host.nodes.drag != null and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
		assert(c.camera() == view and snapshot(art) == preview)
	assert(inspector.scroll_vertical > 0 and context.scroll_horizontal > 0)
	key(KEY_ESCAPE)
	button(at, false)
	await Buttons.frames(tree, 5)
	assert(snapshot(art) == original and history.get_version() == version and history.has_redo())
	print("PASS captured wheel scrolls Inspector and settings, palette leaves camera, preview, pointer and Redo intact")

	context.ensure_control_visible(host.pen.width)
	await Buttons.frames(tree, 7)
	var field: LineEdit = host.pen.width.get_line_edit()
	var number: float = host.pen.width.value
	for down in [true, false]:
		button(field.get_global_rect().get_center(), down)
	await Buttons.frames(tree, 4)
	assert(field.has_focus())
	var text := field.text
	key(KEY_A, true)
	for code in [KEY_3, KEY_1]:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = code
			e.unicode = code
			e.pressed = down
			Input.parse_input_event(e)
	# LineEdit records the completed text edit on the next deferred update.
	await Buttons.frames(tree, 4)
	assert(field.text == "31" and host.pen.width.value == number)
	key(KEY_Z, true)
	await Buttons.frames(tree, 4)
	assert(field.text == text and field.has_focus(), str([text, field.text, field.has_focus(), history.get_version(), version]))
	key(KEY_ESCAPE)
	await Buttons.frames(tree, 3)
	assert(w.mode == "nodes" and host.pen.width.value == number and history.get_version() == version)
	print("PASS number entry and local Ctrl+Z stay in the focused field without undoing a scene command")

	await Buttons.click_button(tree, w.timeline_button)
	assert(w.motion_visible())
	var timeline: ScrollContainer = host.workspace.bottom_view
	# Moving the playback row to Edit lets an empty timeline fit at 720p.
	# At the smallest default window Godot can use either scroll axis.
	tree.root.size = Vector2i(1024, 600)
	await Buttons.frames(tree, 24)
	var x := timeline.get_h_scroll_bar()
	var y := timeline.get_v_scroll_bar()
	assert((x.visible and x.max_value > x.page) or (y.visible and y.max_value > y.page),
		str([timeline.size, x.visible, x.max_value, x.page, y.visible, y.max_value, y.page]))
	timeline.scroll_horizontal = 0
	var before: Transform2D = c.camera()
	timeline.scroll_vertical = 0
	await scroll_panel(tree, timeline)
	assert((timeline.scroll_horizontal > 0 or timeline.scroll_vertical > 0) and c.camera() == before,
		str([timeline.scroll_horizontal, timeline.scroll_vertical, tree.root.gui_get_hovered_control(), before, c.camera()]))
	await Buttons.click_button(tree, w.timeline_button)
	assert(not w.motion_visible() and snapshot(art) == original and history.get_version() == version and history.has_redo())
	print("PASS ordinary wheel scrolls Timeline while the canvas and native history stay put")
