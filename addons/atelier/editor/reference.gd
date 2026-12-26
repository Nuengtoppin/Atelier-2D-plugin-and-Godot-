@tool
extends HBoxContainer
## A view setting of the Edit canvas. Only editor metadata stores file paths.
## No reference texture or source path is written to the runtime scene.
const L10n = preload("localization.gd")
const SECTION = "atelier_reference"
const SvgRaster = preload("svg_raster.gd")
const Bitmap = preload("bitmap_reader.gd")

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
var opacity_slider := HSlider.new()
var resolution := OptionButton.new()
var replace_button: Button
var native_size := Vector2.ZERO
var render_scale := 1.0
var svg_source := false
var notices := PackedStringArray()
var decode_error := ""
var sliding := false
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
var dock_row: HBoxContainer
var dock_title: Button
var dock_eye: Button
var dock_lock: Button

# The separate Layers footer mirrors the actual reference controls. It has
# no TreeItem, scene owner or layer index and therefore cannot be exported.
func mount_footer(layers):
	dock_row = HBoxContainer.new()
	layers.box.add_child(dock_row)
	layers.box.move_child(dock_row, layers.list.get_index() + 1)
	dock_title = layers.button(dock_row, "", "", fit_reference)
	dock_title.clip_text = true
	dock_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dock_title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	dock_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock_eye = layers.button(dock_row, "", shown.text, func(): shown.button_pressed = not shown.button_pressed)
	dock_lock = layers.button(dock_row, "", locked.tooltip_text, func(): locked.button_pressed = not locked.button_pressed)
	for button in [dock_title, dock_eye, dock_lock]: button.flat = true
	visibility_changed.connect(_sync_footer)
	_sync_footer()

func _sync_footer():
	if not is_instance_valid(dock_row): return
	dock_row.visible = is_visible_in_tree() and not paths.is_empty()
	if not dock_row.visible: return
	dock_title.text = L10n.pair("Подложка","Reference") + " · " + paths[0].get_file()
	dock_title.tooltip_text = fit_button.text + "\n" + paths[0]
	dock_eye.icon = screen.host.workspace.icon("GuiVisibilityVisible" if shown.button_pressed else "GuiVisibilityHidden")
	dock_eye.tooltip_text = L10n.pair("Скрыть подложку","Hide reference") if shown.button_pressed else L10n.pair("Показать подложку","Show reference")
	dock_lock.icon = screen.host.workspace.icon("Lock" if locked.button_pressed else "Unlock")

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
	opacity_slider.custom_minimum_size.x = 100 * EditorInterface.get_editor_scale()
	opacity_slider.tooltip_text = L10n.pair("Непрозрачность подложки", "Reference opacity")
	add_child(opacity_slider)
	move_child(opacity_slider, opacity.get_index())
	opacity.share(opacity_slider)
	opacity_slider.drag_started.connect(func(): sliding = true)
	opacity_slider.drag_ended.connect(func(_changed_value):
		sliding = false
		_save())
	fit_button = screen.button(self, L10n.pair("Вписать", "Fit reference"), fit_reference)
	replace_button = screen.button(self, L10n.pair("Заменить…", "Replace…"), choose)
	for factor in [1, 2, 3, 4, 8]:
		resolution.add_item("SVG ×%d" % factor, factor)
	resolution.tooltip_text = L10n.pair("Разрешение без изменения размера на холсте", "Resolution without changing canvas size")
	resolution.item_selected.connect(_change_resolution)
	add_child(resolution)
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
	if "add_file" in screen:
		screen.add_file.open_reference()
		return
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

func load_files(files: PackedStringArray, expand_folder = false) -> bool:
	if picking_for != scene_id or not can_choose() or files.is_empty(): return false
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
			return true
	# Folder and multi-select sequences stay PNG/JPEG only, so an SVG
	# beside exported frames cannot change the timing.
	if order.size() > 1 and order.any(func(path): return not _is_bitmap(path)):
		error.dialog_text = L10n.pair("Выберите один SVG или серию PNG/JPEG.", "Choose a single SVG or a PNG/JPEG sequence.")
		error.popup_centered()
		return false
	var ordered := PackedStringArray(order)
	var saved := _settings_for(ordered)
	var scale: float = saved.get("render_scale", 1.0)
	var result := _read(order[0], scale) if order.size() == 1 else Bitmap.read(order[0])
	if result.has("error"):
		error.dialog_text = result.error + "\n" + order[0]
		error.popup_centered()
		return false
	_install(ordered, result.image, result.size, scale, result.warnings, result.get("origin", Vector2.ZERO), saved)
	return true

# The shared Add File transaction supplies an already validated image.
func install(path: String, image: Image, size: Vector2, scale: float = 1.0, warnings: PackedStringArray = PackedStringArray(), origin: Vector2 = Vector2.ZERO) -> bool:
	if not can_choose() or not image or image.is_empty() or not size.is_finite() or size.x <= 0 or size.y <= 0: return false
	var files := PackedStringArray([path])
	_install(files, image, size, scale, warnings, origin, _settings_for(files))
	return true

func _install(files: PackedStringArray, image: Image, size: Vector2, scale: float, warnings: PackedStringArray, origin: Vector2, saved: Dictionary):
	_forget_frames()
	paths = files
	var center := origin + size * 0.5
	if saved.is_empty():
		saved = {"x": center.x, "y": center.y}
	_restore(saved)
	native_size = size
	render_scale = scale
	notices = warnings
	var first := _make_texture(paths[0], image)
	current = 0
	texture = first
	_changed()
	_fit_after_layout(first)

func _fit_after_layout(first: ImageTexture):
	# Showing the scroll row changes the available height. Fit after layout
	# so a tall image stays inside the canvas even on a narrow screen.
	await get_tree().process_frame
	await get_tree().process_frame
	if texture == first and screen.active:
		fit_reference()

func _change_resolution(index: int):
	if paths.size() != 1: return
	var scale := float(resolution.get_item_id(index))
	var result := _read(paths[0], scale)
	if result.has("error"):
		error.dialog_text = result.error
		error.popup_centered()
		_refresh()
		return
	_forget_frames()
	render_scale = scale
	native_size = result.size
	notices = result.warnings
	texture = _make_texture(paths[0], result.image)
	_changed()

func _read(path: String, scale: float) -> Dictionary:
	if _is_bitmap(path): return Bitmap.read(path)
	return SvgRaster.rasterize(path, scale)

func _is_bitmap(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and Bitmap.format_of(file.get_buffer(mini(8, file.get_length()))) != ""

func _decode(path: String) -> ImageTexture:
	var result := _read(path, render_scale) if paths.size() <= 1 else Bitmap.read(path)
	decode_error = result.get("error", "")
	if decode_error != "": return null
	native_size = result.size
	notices = result.warnings
	return _make_texture(path, result.image)

func _make_texture(path: String, image: Image) -> ImageTexture:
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

func _frame_texture(path: String) -> ImageTexture:
	if cache.has(path):
		var hit = cache[path]
		cache.erase(path)
		cache[path] = hit
		decode_error = ""
		if paths.size() > 1: native_size = hit.texture.get_size()
		return hit.texture
	return _decode(path)

func _forget_frames():
	cache.clear()
	cache_bytes = 0

func fit():
	fit_reference()

func fit_reference():
	if not texture or not screen.active or screen.gesture_active(): return
	var canvas = screen.canvas
	var ratio = canvas.size / (native_size * percent.value / 100.0)
	canvas.zoom = clampf(0.90 * minf(ratio.x, ratio.y), 0.001, 8.0)
	canvas.offset = canvas.size * 0.5 - Vector2(x_pos.value, y_pos.value) * canvas.zoom
	screen.update_view_label()
	canvas.queue_redraw()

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
	decode_error = ""
	native_size = data.get("native_size", Vector2.ZERO)
	svg_source = paths.size() == 1 and not _is_bitmap(paths[0])
	render_scale = data.get("render_scale", 1.0)
	notices = data.get("warnings", PackedStringArray())
	shown.set_pressed_no_signal(data.get("shown", true))
	opacity.set_value_no_signal(data.get("opacity", 100))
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
		data = _settings()
		var prefs: Dictionary = data.duplicate()
		prefs.erase("paths")
		EditorInterface.get_editor_settings().set_project_metadata(SECTION, _settings_key(paths), prefs)
	EditorInterface.get_editor_settings().set_project_metadata(SECTION, scene_path.md5_text(), data)

func _settings_key(files: PackedStringArray) -> String:
	return "file_" + (scene_path + "\n" + "\n".join(files)).md5_text()

func _settings_for(files: PackedStringArray) -> Dictionary:
	if scene_path.is_empty(): return {}
	return EditorInterface.get_editor_settings().get_project_metadata(SECTION, _settings_key(files), {})

func _settings() -> Dictionary:
	return {"paths": paths, "shown": shown.button_pressed, "opacity": opacity.value,
		"locked": locked.button_pressed, "x": x_pos.value, "y": y_pos.value, "scale": percent.value,
		"native_size": native_size, "render_scale": render_scale, "warnings": notices,
		"frame": frame.value, "follow": follow.button_pressed, "fps": fps.value, "reverse": reverse.button_pressed}

func snapshot() -> Dictionary:
	var data := _settings()
	data["scene_id"] = scene_id
	data["texture"] = texture
	data["index"] = current
	return data

func restore_snapshot(data: Dictionary):
	if data.get("scene_id", 0) != scene_id: return
	_forget_frames()
	paths = data.get("paths", PackedStringArray())
	_restore(data)
	texture = data.get("texture")
	if texture: current = data.index
	_changed()

func _changed(_value = null):
	_refresh()
	if not sliding: _save()

func _refresh():
	get_parent().visible = not paths.is_empty()
	_sync_footer()
	sequence.visible = paths.size() > 1
	for box in [x_pos, y_pos, percent]: box.editable = not locked.button_pressed
	remove_button.disabled = locked.button_pressed
	replace_button.disabled = locked.button_pressed
	resolution.visible = paths.size() == 1 and svg_source
	resolution.select(resolution.get_item_index(roundi(render_scale)))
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
	fit_button.disabled = not texture
	status.text = paths[index].get_file()
	status.tooltip_text = paths[index]
	if texture and svg_source:
		status.text = "%d × %d · " % [texture.get_width(), texture.get_height()] + status.text
		status.tooltip_text += L10n.pair("\nРастровая подложка SVG. Масштаб 100% — исходный размер.", "\nRasterized SVG reference. Scale 100% for original size.")
	if not notices.is_empty():
		status.text = "⚠ " + status.text
		status.tooltip_text += "\n" + "\n".join(notices)
	if shown.button_pressed and not texture:
		status.text = L10n.pair("Нет кадра · ", "Missing frame · ") + status.text
		status.tooltip_text += "\n" + decode_error

# Use exactly the same canvas rectangle for display and pixel lookup.
func _rect(canvas) -> Rect2:
	var center = canvas.camera() * Vector2(x_pos.value, y_pos.value)
	var extent = native_size * (canvas.zoom * percent.value / 100.0)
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
