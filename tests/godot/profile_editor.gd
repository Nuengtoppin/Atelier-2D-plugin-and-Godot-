@tool
extends RefCounted

const Meter = preload("profile_meter.gd")
const Contour = preload("res://addons/atelier/editor/contour.gd")
const UI = preload("xy_pin_check.gd")
const Gestures = preload("window_gesture_check.gd")

# A phase comparison needs deterministic event coordinates. Opt in to the
# window route to exercise Godot's focus, capture and shortcut dispatch too.
static func send(canvas: Control, event: InputEvent):
	if "--window-input" in OS.get_cmdline_user_args():
		Input.parse_input_event(event)
	else:
		if event is InputEventMouse:
			event = event.xformed_by(Transform2D(0.0, -canvas.global_position))
		canvas._gui_input(event)

static func button(canvas: Control, at: Vector2, pressed: bool):
	var event = InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	send(canvas, event)

# Compare different toolbar layouts at the same physical drawing bounds.
# The editor still routes input to its original canvas. This spacer and
# the ruler setting exist only in the opt-in profiling process.
const FIXED_AREA := Rect2(416, 215, 1152, 640)


static func install_spacer(canvas) -> MarginContainer:
	var body: Container = canvas.get_parent()
	var spacer := MarginContainer.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)
	body.move_child(spacer, canvas.get_index())
	canvas.reparent(spacer, false)
	canvas.custom_minimum_size = FIXED_AREA.size
	canvas.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	canvas.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	canvas.guides.rulers = false
	return spacer


static func align_canvas(spacer: MarginContainer, canvas: Control):
	assert(spacer.get_global_rect().encloses(FIXED_AREA), str(spacer.get_global_rect()))
	var offset := FIXED_AREA.position - spacer.global_position
	spacer.add_theme_constant_override("margin_left", roundi(offset.x))
	spacer.add_theme_constant_override("margin_top", roundi(offset.y))
	await UI.frames(canvas.get_tree(), 5)
	assert(canvas.get_global_rect() == FIXED_AREA, str(canvas.get_global_rect()))


static func check(host):
	var tree = host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	OS.low_processor_usage_mode = false
	Input.use_accumulated_input = false
	await UI.frames(tree, 60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 30)
	var screen = host.edit_screen
	var canvas = screen.canvas
	var figure = EditorInterface.get_edited_scene_root().get_node("Figure")
	host.focus(figure)
	assert(host.rig.root == figure)
	screen.choose("pen")
	await UI.frames(tree, 8)
	var spacer: MarginContainer
	if "--fixed-canvas" in OS.get_cmdline_user_args():
		spacer = install_spacer(canvas)
		await UI.frames(tree, 6)
		await align_canvas(spacer, canvas)
		print("SCENE Fixed Edit region ", FIXED_AREA, " rulers=false")
	var art = host.chosen
	assert(art and host.pen.target == art and art.figure == figure)
	if "--window-input" not in OS.get_cmdline_user_args():
		# Do not mix stray hardware events into a deterministic direct-Control run.
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.grab_focus()
	var view: RID = tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", tree.root.size, " ", RenderingServer.get_current_rendering_method())
	print("SCENE Edit Willow + one open stroke, canvas=", canvas.size, " window=", tree.root.position, " window_input=", "--window-input" in OS.get_cmdline_user_args())
	for count in [6, 96]:
		var shape = Contour.fresh(art.document)
		shape.stroke = Color("512f46")
		shape.fill = Color.TRANSPARENT
		shape.width = 4.0
		shape.closed = false
		for i in count:
			shape.curve.add_point(Vector2(i * 92, sin(i * 0.3) * 30), Vector2(-28, 14), Vector2(28, -14))
		shape.ensure_ids()
		var doc = art.document.duplicate()
		doc.shapes = [shape]
		art.document = doc
		screen.choose("nodes")
		host.nodes.sync_document()
		screen.refresh()
		await UI.frames(tree, 12)
		if spacer:
			await align_canvas(spacer, canvas)
		for zoom in [1.0, 3.98, 6.96]:
			canvas.zoom = zoom
			canvas.offset = Vector2(250, 220) - (art.global_transform * shape.matrix * shape.curve.get_point_position(1)) * zoom
			canvas.queue_redraw()
			await UI.frames(tree, 8)
			var point = canvas.global_position + host.nodes.matrix() * shape.curve.get_point_position(1)
			var test = "Edit/%d/%.2f" % [count, zoom]
			var before := Gestures.snapshot(art)
			await drag_series(canvas, view, test, point, zoom, func(): return host.nodes.drag != null)
			assert(host.nodes.drag == null and art.document.shapes[0] == shape)
			assert(Gestures.snapshot(art) == before)
			await UI.frames(tree, 6)

	screen.choose("joint")
	await UI.frames(tree, 8)
	if spacer:
		await align_canvas(spacer, canvas)
	var rig = host.rig
	var bone = rig.bones()[-1]
	var original = rig.end(bone)
	canvas.zoom = 1.0
	canvas.offset += Vector2(350, 260) - rig.canvas() * original
	canvas.queue_redraw()
	await UI.frames(tree, 8)
	var start = canvas.global_position + rig.canvas() * original
	await drag_series(canvas, view, "Edit/Willow/joint", start, 1.0, func(): return rig.moving == bone)
	assert(rig.moving == null and rig.end(bone).is_equal_approx(original))
	if Meter.comparing_frames():
		print("PASS editor frame comparison")
		tree.quit()
		return
	# Measure only the synchronous work of refreshing a stable toolbar. Its
	# deferred inspector and rendering cost is covered by the frame series.
	var samples := []
	for i in 120:
		var tick := Time.get_ticks_usec()
		screen.refresh()
		if i >= 20:
			samples.append((Time.get_ticks_usec() - tick) / 1000.0)
	print("UI ", JSON.stringify({"case": "Willow/joint", "n": samples.size(), "refresh_ms": Meter.percentiles(samples)}))
	print("PASS editor profile")
	tree.quit()

static func drag_series(canvas, view: RID, test: String, point: Vector2, zoom: float, active: Callable):
	button(canvas, point, true)
	assert(active.call())
	var rows := []
	var last = point
	var fixed := "--fixed-canvas" in OS.get_cmdline_user_args()
	var compare := Meter.comparing_frames()
	for i in (28 if compare else 120):
		var pos = point + Vector2(sin(i * 0.13) * 35, cos(i * 0.13) * 20)
		var event = InputEventMouseMotion.new()
		event.position = pos
		event.global_position = pos
		event.relative = pos - last
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		last = pos
		Meter.reset()
		var start := Time.get_ticks_usec()
		send(canvas, event)
		if i % 10 == 3 or i % 10 == 8:
			var wheel = InputEventMouseButton.new()
			wheel.position = pos
			wheel.global_position = pos
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if i % 10 == 3 else MOUSE_BUTTON_WHEEL_DOWN
			wheel.button_mask = MOUSE_BUTTON_MASK_LEFT
			wheel.pressed = true
			send(canvas, wheel)
			wheel = wheel.duplicate()
			wheel.pressed = false
			send(canvas, wheel)
		Meter.input = Time.get_ticks_usec() - start
		await RenderingServer.frame_post_draw
		if compare:
			if i in [3, 5, 8, 12, 24]:
				capture(canvas, test + "/" + str(i))
		elif i >= 20:
			rows.append(Meter.sample(view, Time.get_ticks_usec() - start))
		assert(active.call(), str([i, test, zoom, canvas.held, canvas.has_focus(), canvas.screen.mode]))
		assert(not fixed or canvas.get_global_rect() == FIXED_AREA)
		if i % 10 == 8:
			assert(is_equal_approx(canvas.zoom, minf(8.0, zoom * 1.15) / 1.15))
		elif i % 10 == 3:
			assert(is_equal_approx(canvas.zoom, minf(8.0, zoom * 1.15)))
	var cancel = InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	send(canvas, cancel)
	cancel = cancel.duplicate()
	cancel.pressed = false
	send(canvas, cancel)
	button(canvas, last, false)
	if compare:
		await RenderingServer.frame_post_draw
		capture(canvas, test + "/cancel")
	else:
		Meter.report(test, rows)

# Compare the actual art region. Rulers, status text, timers and the desktop
# cursor do not belong to the image of the drawing.
static func capture(canvas: Control, label: String):
	var rect := Rect2i(Vector2i(canvas.global_position) + Vector2i(44, 44), Vector2i(canvas.size) - Vector2i(70, 70))
	var area := canvas.get_viewport().get_texture().get_image().get_region(rect)
	print("FRAME ", label, " ", Meter.digest(area.get_data()), " ", rect)
