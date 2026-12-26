@tool
extends HBoxContainer
## A view setting of the Edit canvas. Only editor metadata stores file paths.
## No scene nodes, imported resources, selection or history actions are needed.
const L10n = preload("localization.gd")
const SECTION = "atelier_reference"
const SVG_MAX_BYTES = 16 * 1024 * 1024
const SVG_MAX_PIXELS = 16 * 1024 * 1024

var screen
var picker := EditorFileDialog.new()
var folder := EditorFileDialog.new()
# LRU bounded by decoded bytes as well as count. The current image can
# still be displayed on its own when larger than the cache budget.
const CACHE_BYTES = 32 * 1024 * 1024
const CACHE_COUNT = 6
var cache := {}
var cache_bytes := 0
var error := AcceptDialog.new()
var shown := CheckBox.new()
var opacity := SpinBox.new()
var locked := CheckBox.new()
var x_pos := SpinBox.new()
var y_pos := SpinBox.new()
var percent := SpinBox.new()
var fit_button: Button
var remove_button: Button
var sequence := HBoxContainer.new()
var frame := SpinBox.new()
var follow := CheckBox.new()
var fps := SpinBox.new()
var reverse := CheckBox.new()
var status := Label.new()
var dropper := MenuButton.new()
var sample_target := []
var sample_channel := -1
var consume_release := false

var paths := PackedStringArray()
var texture: ImageTexture
var current := -1
var scene_id := 0
var scene_path := ""
var picking_for := 0

func setup(edit):
	screen = edit
	screen.scroll_wrap(self, screen.layout).hide()
	picker.title = L10n.pair("Подложка · кадры PNG/JPEG или один SVG как изображение", "Reference · PNG/JPEG frames or one rasterized SVG")
	picker.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	picker.access = EditorFileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.svg ; PNG / JPEG / SVG"])
	picker.files_selected.connect(load_files)
	screen.add_child(picker)
	folder.title = L10n.pair("Папка кадров подложки", "Reference Folder")
	folder.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	folder.access = EditorFileDialog.ACCESS_FILESYSTEM
	folder.dir_selected.connect(load_folder)
	screen.add_child(folder)
	screen.add_child(error)
	# Save As updates scene_file_path after the editor emits scene_saved.
	screen.host.scene_saved.connect(_on_scene_saved, CONNECT_DEFERRED)

	_check(self, shown, L10n.pair("Подложка", "Reference"))
	_spin(self, opacity, L10n.pair("Непрозрачность", "Opacity"), 0, 100, 1, "%")
	add_child(sequence)
	_spin(sequence, frame, L10n.pair("Кадр", "Frame"), 1, 1, 1)
	_check(sequence, follow, L10n.pair("Шкала клипа", "Follow clip"))
	_spin(sequence, fps, "FPS", 0.1, 240, 0.001)
	fps.tooltip_text = L10n.pair("Частота кадров подложки", "Reference frames per second")
	_check(sequence, reverse, L10n.pair("Обратно", "Reverse"))
	_check(self, locked, L10n.pair("Замок", "Lock"))
	locked.tooltip_text = L10n.pair("Защитить положение, масштаб, замену и удаление", "Lock position, scale, replacement and removal")
	_spin(self, x_pos, "X", -1000000, 1000000, 0.1)
	_spin(self, y_pos, "Y", -1000000, 1000000, 0.1)
	_spin(self, percent, L10n.pair("Масштаб", "Scale"), 0.01, 100000, 0.01, "%")
	fit_button = screen.button(self, L10n.pair("Вписать", "Fit reference"), fit)
	remove_button = screen.button(self, L10n.pair("Убрать", "Remove"), clear)
	status.custom_minimum_size.x = 160 * EditorInterface.get_editor_scale()
	status.clip_text = true
	add_child(status)
	move_child(status, 1)
	dropper.text = L10n.pair("Пипетка", "Eyedropper")
	dropper.tooltip_text = L10n.pair(
		"Цвет пикселя подложки с исходной прозрачностью, даже под замком. Выберите канал. ЛКМ по подложке сразу применяет цвет. Esc — отмена.",
		"Pick original reference RGBA, even when locked. Choose a channel, then click the reference to apply. Esc cancels.")
	screen.add_icon(dropper, "ColorPick")
	add_child(dropper)
	move_child(dropper, 1)
	var menu = dropper.get_popup()
	menu.add_item(L10n.pair("Заливка", "Fill"), 0)
	menu.add_item(L10n.pair("Штрих", "Stroke"), 1)
	menu.about_to_popup.connect(_sample_menu)
	menu.id_pressed.connect(_start_sample)
	set_process(false)

func _check(row, box: CheckBox, title):
	box.text = title
	box.toggled.connect(_changed)
	row.add_child(box)

func _spin(row, box: SpinBox, title, low, high, step, unit = ""):
	var label := Label.new()
	label.text = title
	row.add_child(label)
	box.suffix = unit
	box.min_value = low
	box.max_value = high
	box.step = step
	box.custom_minimum_size.x = 100 * EditorInterface.get_editor_scale()
	box.value_changed.connect(_changed)
	row.add_child(box)

func can_choose():
	return screen.active and is_instance_valid(screen.current_scene) and screen.current_scene is Node2D \
		and not screen.gesture_active() and (paths.is_empty() or not locked.button_pressed)

func choose():
	if not can_choose(): return
	picking_for = scene_id
	picker.popup_centered_ratio(0.7)

func choose_folder():
	if not can_choose(): return
	picking_for = scene_id
	if not paths.is_empty() and DirAccess.dir_exists_absolute(paths[0].get_base_dir()):
		folder.current_dir = paths[0].get_base_dir()
	folder.popup_centered_ratio(0.7)

func load_folder(path: String):
	if picking_for != scene_id or not can_choose(): return
	var dir = DirAccess.open(path)
	var files := PackedStringArray()
	if dir:
		for file in dir.get_files():
			if file.get_extension().to_lower() in ["png", "jpg", "jpeg"]:
				files.append(path.path_join(file))
	if files.is_empty():
		error.dialog_text = L10n.pair("В папке нет доступных PNG/JPEG", "No accessible PNG/JPEG files in folder") + "\n" + path
		error.popup_centered()
		return
	load_files(files, true)

func load_files(files: PackedStringArray, expand_folder = false):
	if picking_for != scene_id or not can_choose() or files.is_empty(): return
	var order := Array(files)
	order.sort_custom(func(a, b):
		var cmp = a.get_file().naturalnocasecmp_to(b.get_file())
		return a < b if cmp == 0 else cmp < 0)
	# A hidden frame has no current texture. Identify it by the path at
	# the logical playhead, including when refreshing an existing sequence.
	if expand_folder and not paths.is_empty():
		var previous = paths.size() - int(frame.value) if reverse.button_pressed else int(frame.value) - 1
		var index = order.find(paths[previous])
		if index >= 0:
			if paths.size() > 1:
				# An explicit folder refresh should pick up changed files.
				_forget_frames()
				texture = null
			paths = PackedStringArray(order)
			current = index if texture else -1
			_set_frame_range(paths.size() - index if reverse.button_pressed else index + 1)
			_changed()
			return
	# Folder and multi-select sequences stay PNG/JPEG only, so an SVG
	# beside exported frames cannot change the timing.
	if order.size() > 1 and order.any(func(path): return path.get_extension().to_lower() == "svg"):
		error.dialog_text = L10n.pair("Выберите один SVG или серию PNG/JPEG.", "Choose a single SVG or a PNG/JPEG sequence.")
		error.popup_centered()
		return
	_forget_frames()
	var first = _decode(order[0])
	if first == null:
		error.dialog_text = L10n.pair("Не удалось открыть подложку PNG/JPEG/SVG", "Cannot read PNG/JPEG/SVG reference") + "\n" + order[0]
		if order[0].get_extension().to_lower() == "svg":
			error.dialog_text += L10n.pair("\nНужен автономный SVG с размерами или viewBox. Попробуйте экспорт в PNG.", "\nUse a self-contained SVG with dimensions or a viewBox. Try exporting to PNG.")
		error.popup_centered()
		return
	paths = PackedStringArray(order)
	_restore({})
	current = 0
	texture = first
	# Showing the scroll row changes the available height. Fit after layout
	# so a tall image stays inside the canvas even on a narrow screen.
	_changed()
	await get_tree().process_frame
	await get_tree().process_frame
	if texture == first and screen.active:
		fit()

func _decode(path: String) -> ImageTexture:
	var ext = path.get_extension().to_lower()
	if ext not in ["png", "jpg", "jpeg", "svg"]: return null
	var file = FileAccess.open(path, FileAccess.READ)
	if not file: return null
	if ext == "svg" and file.get_length() > SVG_MAX_BYTES: return null
	var image := Image.new()
	var bytes = file.get_buffer(file.get_length())
	if ext == "svg":
		if not _rasterize_svg(bytes, image): return null
	else:
		var result = image.load_png_from_buffer(bytes) if ext == "png" else image.load_jpg_from_buffer(bytes)
		if result != OK or image.is_empty(): return null
	var result_texture = ImageTexture.create_from_image(image)
	var cost = image.get_data_size()
	if cost <= CACHE_BYTES:
		while cache.size() >= CACHE_COUNT or cache_bytes + cost > CACHE_BYTES:
			var oldest = cache.keys()[0]
			cache_bytes -= cache[oldest].cost
			cache.erase(oldest)
		cache[path] = {"texture": result_texture, "cost": cost}
		cache_bytes += cost
	return result_texture

# Inspect the viewport before allocating a raster. Only use Godot's
# in-memory SVG renderer. No ResourceLoader, scene import or external tools.
func _rasterize_svg(bytes: PackedByteArray, image: Image) -> bool:
	var xml := XMLParser.new()
	if xml.open_buffer(bytes) != OK: return false
	var root := false
	var stack := PackedStringArray()
	var result = xml.read()
	while result == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT:
			var tag = xml.get_node_name()
			if stack.is_empty():
				if root or tag != "svg" or not _valid_viewport(xml): return false
				root = true
			if tag in ["script", "foreignObject"]: return false
			for i in xml.get_attribute_count():
				if xml.get_attribute_name(i) in ["href", "xlink:href"]:
					if not xml.get_attribute_value(i).strip_edges().begins_with("#"): return false
			if not xml.is_empty(): stack.append(tag)
		elif xml.get_node_type() == XMLParser.NODE_ELEMENT_END:
			if stack.is_empty() or stack[-1] != xml.get_node_name(): return false
			stack.remove_at(stack.size() - 1)
		result = xml.read()
	if result != ERR_FILE_EOF or not root or not stack.is_empty(): return false
	return image.load_svg_from_buffer(bytes, 1.0) == OK and not image.is_empty()

func _valid_viewport(xml: XMLParser) -> bool:
	# Share numeric parsing with Add SVG, without interpreting any paint.
	var units = preload("importer.gd").new()
	var view = units._numbers(xml.get_named_attribute_value_safe("viewBox"))
	var pixels := 1.0
	for i in 2:
		var field = "width" if i == 0 else "height"
		var value = xml.get_named_attribute_value_safe(field).strip_edges()
		var size: float
		if value == "" or value == "100%":
			if view.size() != 4: return false
			size = view[i + 2]
		else:
			size = units._length(value, field)
		if not is_finite(size) or size <= 0 or size > 8192: return false
		pixels *= ceilf(size)
	return pixels <= SVG_MAX_PIXELS

func _frame_texture(path: String) -> ImageTexture:
	if cache.has(path):
		var hit = cache[path]
		cache.erase(path)
		cache[path] = hit
		return hit.texture
	return _decode(path)

func _forget_frames():
	cache.clear()
	cache_bytes = 0

func fit():
	if locked.button_pressed or not texture: return
	var canvas = screen.canvas
	var center = canvas.camera().affine_inverse() * (canvas.size * 0.5)
	var ratio = canvas.size / texture.get_size()
	x_pos.set_value_no_signal(center.x)
	y_pos.set_value_no_signal(center.y)
	percent.set_value_no_signal(90.0 * minf(ratio.x, ratio.y) / canvas.zoom)
	_changed()

func clear():
	if locked.button_pressed: return
	paths = PackedStringArray()
	_forget_frames()
	_restore({})
	_changed()

func _restore(data: Dictionary):
	cancel_sample(false)
	current = -1
	texture = null
	shown.set_pressed_no_signal(data.get("shown", true))
	opacity.set_value_no_signal(data.get("opacity", 50))
	locked.set_pressed_no_signal(data.get("locked", false))
	x_pos.set_value_no_signal(data.get("x", 0))
	y_pos.set_value_no_signal(data.get("y", 0))
	percent.set_value_no_signal(data.get("scale", 100))
	_set_frame_range(data.get("frame", 1))
	follow.set_pressed_no_signal(data.get("follow", false))
	fps.set_value_no_signal(data.get("fps", 24))
	reverse.set_pressed_no_signal(data.get("reverse", false))

func _set_frame_range(number):
	frame.set_block_signals(true)
	frame.max_value = maxi(1, paths.size())
	frame.suffix = "/ %d" % paths.size()
	frame.custom_minimum_size.x = (90 + 18 * str(paths.size()).length()) * EditorInterface.get_editor_scale()
	frame.set_value_no_signal(number)
	frame.set_block_signals(false)

func sync_scene(scene):
	var id = scene.get_instance_id() if is_instance_valid(scene) else 0
	if id == scene_id: return
	picker.hide()
	folder.hide()
	_forget_frames()
	picking_for = 0
	scene_id = id
	scene_path = scene.scene_file_path if id else ""
	var data = {}
	if scene_path != "":
		data = EditorInterface.get_editor_settings().get_project_metadata(SECTION, scene_path.md5_text(), {})
	paths = data.get("paths", PackedStringArray())
	_restore(data)
	_refresh()

func _on_scene_saved(path):
	var scene = screen.current_scene
	if is_instance_valid(scene) and scene.get_instance_id() == scene_id and scene.scene_file_path == path and path != scene_path:
		scene_path = path
		if not paths.is_empty(): _save()

func _save():
	if scene_path == "": return
	var data = null
	if not paths.is_empty():
		data = {"paths": paths, "shown": shown.button_pressed, "opacity": opacity.value,
			"locked": locked.button_pressed, "x": x_pos.value, "y": y_pos.value, "scale": percent.value,
			"frame": frame.value, "follow": follow.button_pressed, "fps": fps.value, "reverse": reverse.button_pressed}
	EditorInterface.get_editor_settings().set_project_metadata(SECTION, scene_path.md5_text(), data)

func _changed(_value = null):
	_refresh()
	_save()

func _refresh():
	get_parent().visible = not paths.is_empty()
	sequence.visible = paths.size() > 1
	for box in [x_pos, y_pos, percent]: box.editable = not locked.button_pressed
	remove_button.disabled = locked.button_pressed
	frame.editable = not follow.button_pressed
	fps.editable = follow.button_pressed
	set_process(sequence.visible and follow.button_pressed and shown.button_pressed)
	_update_frame()
	screen.canvas.queue_redraw()

func _process(_delta):
	if screen.active: _update_frame(true)

func _update_frame(poll = false):
	if paths.is_empty(): return
	if follow.button_pressed:
		var seconds = screen.host.clips.seconds.value
		# The Clips SpinBox rounds time to microseconds.
		var number = clampi(1 + floori((seconds + 0.0000005) * fps.value), 1, paths.size())
		if frame.value != number: frame.set_value_no_signal(number)
	var index = int(frame.value) - 1
	if reverse.button_pressed: index = paths.size() - 1 - index
	if poll and index == current: return
	if not shown.button_pressed:
		current = -1
		texture = null
	elif index != current:
		current = index
		# Decode only the displayed frame. A missing file never reuses a stale image.
		texture = _frame_texture(paths[current])
		screen.canvas.queue_redraw()
	fit_button.disabled = locked.button_pressed or not texture
	status.text = paths[index].get_file()
	status.tooltip_text = paths[index]
	if texture and paths[index].get_extension().to_lower() == "svg":
		status.text = "%d × %d · " % [texture.get_width(), texture.get_height()] + status.text
		status.tooltip_text += L10n.pair("\nРастровая подложка SVG. Масштаб 100% — исходный размер.", "\nRasterized SVG reference. Scale 100% for original size.")
	if shown.button_pressed and not texture:
		status.text = L10n.pair("Нет кадра · ", "Missing frame · ") + status.text

# Use exactly the same canvas rectangle for display and pixel lookup.
func _rect(canvas) -> Rect2:
	var center = canvas.camera() * Vector2(x_pos.value, y_pos.value)
	var extent = texture.get_size() * (canvas.zoom * percent.value / 100.0)
	return Rect2(center - extent * 0.5, extent)

func _sample_context(channel: int) -> Array:
	if not screen.active or screen.locked or screen.gesture_active() or screen.host.rig.has_preview(): return []
	if not shown.button_pressed or not texture or opacity.value == 0: return []
	var pen = screen.host.pen
	var field = pen.fill if channel == 0 else pen.stroke
	if field.disabled or not field.is_visible_in_tree(): return []
	var owner = pen.style_owner()
	if not is_instance_valid(owner) or screen.host.workspace.layers.protected(owner): return []
	var shape = pen.style_target()
	if not shape and screen.mode not in ["pen", "rectangle", "ellipse"]: return []
	return [scene_id, screen.mode, owner, shape, pen.active, pen.creation_kind]

func _sample_menu():
	cancel_sample()
	var menu = dropper.get_popup()
	for i in 2:
		var context = _sample_context(i)
		menu.set_item_disabled(i, context.is_empty())
		var label = L10n.pair("Заливка", "Fill") if i == 0 else L10n.pair("Штрих", "Stroke")
		if not context.is_empty():
			label += " · " + (str(context[2].name) if context[3] else L10n.pair("Рисование", "Drawing"))
		menu.set_item_text(i, label)
		menu.set_item_tooltip(i, L10n.pair("Покажите подложку и выберите доступный контур или перо.", "Show the reference and select an editable path or Pen.") if context.is_empty() else dropper.tooltip_text)

func _start_sample(channel: int):
	sample_target = _sample_context(channel)
	if sample_target.is_empty(): return
	sample_channel = channel
	dropper.text = (L10n.pair("Заливка", "Fill") if channel == 0 else L10n.pair("Штрих", "Stroke")) + " · Esc"
	screen.canvas.mouse_default_cursor_shape = Control.CURSOR_CROSS
	screen.canvas.grab_focus()

func cancel_sample(restore_status = true):
	if sample_channel < 0: return
	sample_channel = -1
	sample_target.clear()
	dropper.text = L10n.pair("Пипетка", "Eyedropper")
	screen.canvas.mouse_default_cursor_shape = Control.CURSOR_ARROW
	if restore_status: _update_frame()

func sample_input(event) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var consumed = consume_release
		consume_release = false
		if not event.pressed and consumed: return true
	if sample_channel < 0: return false
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_sample()
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT: cancel_sample()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			consume_release = true
			_sample_at(event.position)
	return event is InputEventMouse

func _sample_at(point: Vector2):
	if sample_target != _sample_context(sample_channel):
		cancel_sample()
		return
	var area = _rect(screen.canvas)
	if not area.has_point(point):
		status.text = L10n.pair("Вне подложки", "Outside reference")
		return
	var image = texture.get_image()
	if not image or image.is_empty():
		status.text = L10n.pair("Кадр недоступен", "Frame unavailable")
		return
	var pixel = Vector2i((point - area.position) / area.size * Vector2(image.get_size()))
	var color = image.get_pixelv(pixel.min(image.get_size() - Vector2i.ONE))
	if color.a == 0:
		status.text = L10n.pair("Прозрачно", "Transparent pixel")
		return
	var fill = sample_channel == 0
	cancel_sample()
	var message = screen.host.pen.apply_sample(fill, color)
	if message != "":
		status.text = message
		status.tooltip_text = message
	screen.refresh()

func paint(canvas) -> bool:
	if not shown.button_pressed or not texture or opacity.value == 0: return false
	canvas.draw_texture_rect(texture, _rect(canvas), false, Color(1, 1, 1, opacity.value / 100.0))
	return true
