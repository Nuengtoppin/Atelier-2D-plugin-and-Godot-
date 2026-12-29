@tool
extends RefCounted

const UI = preload("xy_pin_check.gd")
const Buttons = preload("edit20_palette_check.gd")
const Nav = preload("canvas_navigation_check.gd")

# Real editor's root receives each mouse/key event. This adapter captures only
# draw commands, to verify glyph orientation and world-label values independent
# of the display backend.
class Trace extends RefCounted:
	var transform := Transform2D.IDENTITY
	var ticks := [[], []]
	var labels := []
	var valid := true
	func draw_set_transform(p, angle): transform = Transform2D(angle, p)
	func draw_set_transform_matrix(matrix): transform = matrix
	func draw_circle(_p, _r, _c, _filled, _width, _aa): pass
	func draw_rect(_r, _c): pass
	func draw_arc(_p, radius, start, end, _count, _c, _width, _aa):
		valid = valid and radius >= 0.0 and absf(end - start) <= PI / 2.0 + 0.0001
	func draw_line(_a, _b, _c, _width, _aa = false): pass
	func draw_polyline(_points, _color, _width, _aa): pass
	func draw_string_outline(_font, _p, _text, _align, _width, _px, _stroke, _color): pass
	func draw_string(font, p, string, align, width, px, _color):
		valid = valid and is_equal_approx(transform.determinant(), 1.0)
		if string.is_valid_int():
			var axis := 0 if is_zero_approx(transform.get_rotation()) else 1
			valid = valid and is_equal_approx(transform.get_rotation(), -axis * PI / 2.0)
			ticks[axis].append([int(string), transform.origin])
		else:
			var bounds := Rect2(p - Vector2(0, font.get_ascent(px)), font.get_string_size(string, align, width, px))
			valid = valid and transform == Transform2D.IDENTITY
			labels.append([string, bounds])

static func trace(canvas) -> Trace:
	var overlay = canvas.ruler_overlay
	var capture := Trace.new()
	canvas.ruler_overlay = capture
	canvas.draw_rulers()
	canvas.ruler_overlay = overlay
	return capture

static func verified_ticks(canvas, captured: Trace) -> bool:
	if not captured.valid or captured.transform != Transform2D.IDENTITY:
		return false
	for axis in 2:
		if captured.ticks[axis].size() < 2:
			return false
		for pair in captured.ticks[axis]:
			var screen_position = pair[1][axis] - (2 if axis == 0 else -2)
			var expected = canvas.camera().origin[axis] + pair[0] * canvas.camera()[axis][axis]
			if absf(screen_position - expected) > 0.51:
				return false
	return true

static func button(tree, at: Vector2, down: bool, mouse_button := MOUSE_BUTTON_LEFT, mask := -1):
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = mouse_button
	event.pressed = down
	event.button_mask = mask if mask >= 0 else ((1 << (mouse_button - 1)) if down else 0)
	tree.root.push_input(event, true)

static func motion(tree, at: Vector2, mask := 0):
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = at - tree.root.get_mouse_position()
	event.screen_relative = event.relative
	event.button_mask = mask
	tree.root.push_input(event, true)

static func key(tree, code: Key, alt := false):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.alt_pressed = alt
		tree.root.push_input(event, true)

static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	await UI.frames(tree, 50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 20)
	if "--ruler-pin-case" in OS.get_cmdline_user_args():
		await check_pins(h, tree)
		return
	var screen = h.edit_screen
	var canvas = screen.canvas
	screen.create_figure.pressed.emit()
	screen.modes.pen.pressed.emit()
	await UI.frames(tree, 8)
	var art = h.chosen
	assert(screen.active and screen.mode == "pen" and h.pen.target == art)
	var scene = EditorInterface.get_edited_scene_root()
	var manager = h.get_undo_redo()
	var history = manager.get_history_undo_redo(manager.get_object_history_id(scene))
	var version = history.get_version()
	var selection = EditorInterface.get_selection().get_selected_nodes()
	var document = art.document
	var ruler: Button = canvas.ruler_button
	assert(ruler.is_visible_in_tree() and ruler.icon and ruler.toggle_mode)
	assert(tree.root.get_visible_rect().encloses(ruler.get_global_rect()))
	assert(ruler.accessibility_name == ("Режим линейки" if TranslationServer.get_tool_locale().begins_with("ru") else "Ruler Mode"))
	canvas.guides.rulers = true
	var gutter: float = canvas.ruler_gutter
	assert(canvas.drawable_rect().position.is_equal_approx(Vector2.ONE * gutter) and gutter >= 2.0 * canvas.ruler_px)
	var origin: Vector2 = canvas.global_position
	UI.click(tree, origin + Vector2(gutter - 1.0, 110.0))
	UI.click(tree, origin + Vector2(160.0, gutter - 1.0))
	assert(art.document.shapes.is_empty() and not canvas.held)
	print("PASS Ruler localized native icon, compact equal gutters and input exclusion")
	await Buttons.click_button(tree, ruler)
	assert(ruler.button_pressed and canvas.has_focus() and canvas.mouse_default_cursor_shape == Control.CURSOR_CROSS)
	for mirrored in [false, true]:
		if canvas.mirrored != mirrored:
			canvas.view_command(16)
		for zoom in [1.0, 2.0, 4.0]:
			canvas.zoom = zoom
			var start_world := Vector2(31.5, 88.5)
			var center: Vector2 = canvas.drawable_rect().get_center()
			canvas.offset = center - start_world * zoom
			if mirrored:
				canvas.offset.x = 2.0 * center.x - center.x - start_world.x * zoom
			canvas.queue_redraw()
			await UI.frames(tree, 2)
			assert(verified_ticks(canvas, trace(canvas)), str([zoom, mirrored]))
			for delta in [Vector2(30,40), Vector2(-30,40), Vector2(-30,-40), Vector2(30,-40), Vector2(0,40), Vector2(30,0), Vector2.ZERO]:
				var a: Vector2 = origin + canvas.camera() * start_world
				var b: Vector2 = origin + canvas.camera() * (start_world + delta)
				assert(canvas.drawable_rect().has_point(a-origin) and canvas.drawable_rect().has_point(b-origin), str([canvas.size, a-origin,b-origin]))
				motion(tree, a)
				button(tree, a, true)
				assert(canvas.held and canvas.ruler_origin.is_equal_approx(start_world))
				var reading := trace(canvas)
				assert(reading.labels.size() == 1 and reading.labels[0][0] == "X 31.5   Y 88.5")
				motion(tree, b, MOUSE_BUTTON_MASK_LEFT)
				await UI.frames(tree, 1)
				assert(canvas._measure_delta().is_equal_approx(delta))
				if delta.abs() == Vector2(30,40):
					assert(is_equal_approx(canvas._measure_delta().length(), 50.0))
					assert(absf(rad_to_deg(canvas._measure_delta().abs().angle()) - 53.130102) < 0.0001)
					var texts: Array = trace(canvas).labels.map(func(entry):return entry[0])
					assert(texts.any(func(label):return label.contains("50.0 px")), str(texts))
				button(tree, b, false)
				assert(not canvas.held and ruler.button_pressed and canvas.ruler_origin == Vector2.ZERO and trace(canvas).labels.is_empty())
			print("PASS Ruler signed world coordinates, length and angle at ", int(100 * zoom), "% mirror=", mirrored)
	var p: Vector2 = origin + canvas.drawable_rect().get_center()
	var q := p + Vector2(55, 60)
	button(tree, p, true)
	motion(tree, q, MOUSE_BUTTON_MASK_LEFT)
	var anchor: Vector2 = canvas.ruler_origin
	var delta: Vector2 = canvas._measure_delta()
	Nav.zoom_out(tree, canvas, q)
	assert(canvas.held and canvas.ruler_origin == anchor and canvas._measure_delta().is_equal_approx(delta))
	Nav.pan(tree, q, q + Vector2(32,-19), true)
	assert(canvas.held and not canvas.panning and canvas.ruler_origin == anchor and canvas._measure_delta().is_equal_approx(delta))
	var after_pan := q + Vector2(32,-19)
	button(tree, after_pan, true, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_LEFT)
	button(tree, after_pan, false, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MASK_LEFT)
	assert(not canvas.held and ruler.button_pressed and trace(canvas).labels.is_empty())
	button(tree, after_pan, false)
	print("PASS Ruler wheel and middle-pan preserve the world anchor; RMB clears only measurement")
	canvas.guides.rulers = false
	canvas.queue_redraw()
	button(tree, origin + Vector2(2, 2), true)
	motion(tree, p, MOUSE_BUTTON_MASK_LEFT)
	assert(canvas.held and canvas.drawable_rect().position == Vector2.ZERO and not trace(canvas).labels.is_empty())
	key(tree, KEY_ESCAPE)
	button(tree, p, false)
	assert(not ruler.button_pressed and not canvas.held and screen.mode == "pen")
	assert(history.get_version() == version and art.document == document and art.document.shapes.is_empty() and EditorInterface.get_selection().get_selected_nodes() == selection)
	print("PASS Hidden scales leave full canvas; Esc restores Pen and selection without document or Undo edits")
	key(tree, KEY_R)
	assert(ruler.button_pressed)
	key(tree, KEY_R)
	assert(not ruler.button_pressed and screen.mode == "pen")
	canvas.guides.rulers = true
	if canvas.mirrored:
		canvas.view_command(16)
	canvas.zoom = 1.0
	canvas.offset = Vector2(80, 60)
	await UI.frames(tree, 2)
	var create_at: Vector2 = origin + canvas.drawable_rect().get_center()
	motion(tree, create_at)
	button(tree, create_at, true)
	button(tree, create_at, false)
	assert(art.document.shapes.size() == 1)
	print("PASS R shortcut toggles transient tool; the next Pen click resumes ordinary drawing")
	tree.quit()

static func check_pins(h, tree):
	var screen = h.edit_screen
	var canvas = screen.canvas
	var fig = EditorInterface.get_edited_scene_root()
	var art = fig.get_node("LeftPupil")
	var axis = fig.get_node("HeadX")
	var desk = h.workspace.desk
	var pairs = desk.pairs
	h.focus(art)
	desk.show_dock()
	await UI.frames(tree, 18)
	pairs.command(0, "@xy/head")
	await UI.frames(tree)
	if not desk.is_pinned(axis):
		desk.toggle_pin(axis)
	if not desk.field_pinned(fig, "@xy/head"):
		pairs.widgets["@xy/head"].pin.pressed.emit()
	await UI.frames(tree, 8)
	var pin = desk.xy_pins["@xy/head"]
	var slider = desk.pin_box
	assert(pin.is_visible_in_tree() and slider.is_visible_in_tree())
	desk.dock.close()
	await UI.frames(tree)
	assert(pin.is_visible_in_tree() and slider.is_visible_in_tree())
	canvas.guides.rulers = true
	desk.refresh_pins()
	await UI.frames(tree, 4)
	print("RULER PIN BOUNDS ", canvas.drawable_rect(), " 1D ", slider.get_rect(), " XY ", pin.get_rect())
	assert(canvas.drawable_rect().encloses(slider.get_rect()) and canvas.drawable_rect().encloses(pin.get_rect()), "A pin covers the ruler strips")
	var ruler: Button = canvas.ruler_button
	await Buttons.click_button(tree, ruler)
	var pin_at: Vector2 = pin.global_position + pin.square.get_center()
	var title_at: Vector2 = desk.pin_widgets[axis][2].get_global_rect().get_center()
	var history = h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(fig))
	var version = history.get_version()
	var document = art.document
	var saved_camera: Transform2D = canvas.camera()
	for point in [pin_at, title_at]:
		motion(tree, point)
		button(tree, point, true)
		assert(not canvas.held and canvas.ruler_origin == Vector2.ZERO)
		button(tree, point, false)
		await UI.frames(tree, 2)
		assert(not canvas.held and canvas.camera() == saved_camera and history.get_version() == version and art.document == document)
		if not ruler.button_pressed:
			await Buttons.click_button(tree, ruler)
	print("PASS Real compact XY and 1D title overlay intercept ruler pointer gestures without document edits")
	var saved_axes: Vector2 = pairs.value(pairs.items["@xy/head"].axes)
	var start: Vector2 = canvas.global_position + canvas.drawable_rect().get_center() - Vector2(70, 0)
	assert(not pin.get_global_rect().has_point(start) and not slider.get_global_rect().has_point(start))
	motion(tree, start)
	button(tree, start, true)
	assert(canvas.held)
	var saved_anchor: Vector2 = canvas.ruler_origin
	motion(tree, pin_at, MOUSE_BUTTON_MASK_LEFT)
	assert(canvas.held and canvas.ruler_origin == saved_anchor)
	button(tree, pin_at, false)
	assert(not canvas.held and canvas.ruler_origin == Vector2.ZERO and pairs.value(pairs.items["@xy/head"].axes).is_equal_approx(saved_axes))
	assert(history.get_version() == version and art.document == document)
	print("PASS Ruler capture owns drag/release crossing real XY card; pin value and history remain unchanged")
	key(tree, KEY_ESCAPE)
	var layout=desk.xy_layout(fig)
	var id="xy:@xy/head"
	var grip:Vector2=pin.global_position+Vector2(42,10)*pin.sc
	UI.drag(tree,grip,canvas.global_position+Vector2(4,4))
	await UI.frames(tree,8)
	assert(layout.left.has(id) and canvas.drawable_rect().encloses(pin.get_rect()))
	var initial_gutter:float=canvas.drawable_rect().position.x
	var settings=EditorInterface.get_editor_settings()
	var width=settings.get_setting("editors/2d/ruler_width")
	settings.set_setting("editors/2d/ruler_width",maxf(32.0,float(width)+12.0))
	await UI.frames(tree,8)
	desk.refresh_pins()
	await UI.frames(tree,4)
	assert(canvas.drawable_rect().position.x>initial_gutter and canvas.drawable_rect().encloses(pin.get_rect()) and canvas.drawable_rect().encloses(slider.get_rect()),str([initial_gutter,canvas.drawable_rect(),pin.get_rect(),slider.get_rect()]))
	var at=pin.position
	canvas.view_command(16)
	await UI.frames(tree,4)
	assert(pin.position==at and canvas.drawable_rect().encloses(pin.get_rect()) and layout.left.has(id))
	canvas.view_command(16)
	# Explicitly exercise older saved positions which predate the gutter.
	# Runtime clamping must not silently rewrite actual authored floating positions.
	layout.left.erase(id)
	layout.loose[id]=Vector2.ZERO
	desk.refresh_pins()
	await UI.frames(tree,4)
	assert(canvas.drawable_rect().encloses(pin.get_rect()) and layout.loose[id]==Vector2.ZERO)
	canvas.view_command(1)
	await UI.frames(tree,8)
	desk.refresh_pins()
	await UI.frames(tree,4)
	assert(canvas.drawable_rect().position==Vector2.ZERO and pin.position==Vector2.ZERO and layout.loose[id]==Vector2.ZERO)
	canvas.view_command(1)
	await UI.frames(tree,8)
	desk.refresh_pins()
	await UI.frames(tree,4)
	assert(canvas.drawable_rect().encloses(pin.get_rect()) and layout.loose[id]==Vector2.ZERO)
	settings.set_setting("editors/2d/ruler_width",width)
	await UI.frames(tree,8)
	print("PASS Ruler-aware pin bounds at two ruler widths, left dock, mirror, floating coordinates and hidden rulers")
	tree.quit()
