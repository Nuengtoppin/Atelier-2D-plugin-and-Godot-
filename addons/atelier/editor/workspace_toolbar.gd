@tool
extends RefCounted

## Owns layout only. The same controls move between Godot and Edit, so a
## picker, a brush stroke or a value change still has exactly one handler.
const L = preload("localization.gd")


class Placement:
	var item: Control
	var parent: Node
	var index: int
	var previous_width := -1.0

	func _init(control: Control, destination: Container, width := 0.0):
		item = control
		parent = item.get_parent()
		index = item.get_index()
		if width > 0.0:
			previous_width = item.custom_minimum_size.x
			item.custom_minimum_size.x = width
		item.reparent(destination, false)

	func restore():
		if is_instance_valid(item) and is_instance_valid(parent):
			if previous_width >= 0.0:
				item.custom_minimum_size.x = previous_width
			item.reparent(parent, false)
			parent.move_child(item, mini(index, parent.get_child_count() - 1))


class HintPlacement extends Placement:
	var flags: int
	var filter: int
	var hint: String
	var was_visible: bool
	var wrapping: TextServer.AutowrapMode
	var clipping: bool
	var min_height: float
	var line_limit: int
	var overrun: TextServer.OverrunBehavior

	func _init(label: Label, destination: Container, before: Control):
		flags = label.size_flags_horizontal
		filter = label.mouse_filter
		hint = label.tooltip_text
		was_visible = label.visible
		wrapping = label.autowrap_mode
		clipping = label.clip_text
		min_height = label.custom_minimum_size.y
		line_limit = label.max_lines_visible
		overrun = label.text_overrun_behavior
		label.max_lines_visible = 1
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.clip_text = true
		label.custom_minimum_size.y = 0
		super(label, destination)
		destination.move_child(label, before.get_index())
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.hide()

	func restore():
		if is_instance_valid(item):
			item.size_flags_horizontal = flags
			item.mouse_filter = filter
			item.tooltip_text = hint
			item.visible = was_visible
			item.autowrap_mode = wrapping
			item.clip_text = clipping
			item.custom_minimum_size.y = min_height
			item.max_lines_visible = line_limit
			item.text_overrun_behavior = overrun
		super()


# Only the advanced rows scroll. The active tool, status and exits remain
# outside this popup, including while it is closed.
class ToolDetails extends ScrollContainer:
	var body := VBoxContainer.new()
	var status: Label
	var ui_scale: float

	func _init(message: Label, scale_factor: float):
		ui_scale = scale_factor
		status = message
		follow_focus = true
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(body)
		body.minimum_size_changed.connect(_fit_rows)
		hide()

	func _fit_rows():
		# Flow rows know their final height only after the popup has a width.
		var requested := body.get_combined_minimum_size().y + 16 * ui_scale
		var height := clampf(requested, 84 * ui_scale, 232 * ui_scale)
		if not is_equal_approx(height, custom_minimum_size.y):
			custom_minimum_size.y = height
			if is_visible_in_tree():
				get_window().reset_size.call_deferred()

	func prepare(width: float):
		var requested := body.get_combined_minimum_size().x + 16 * ui_scale
		custom_minimum_size.x = minf(width - 48 * ui_scale, clampf(requested, 560 * ui_scale, 1050 * ui_scale))
		_fit_rows()
		scroll_horizontal = 0
		scroll_vertical = 0


var screen
var page_details: Dictionary[Control, ToolDetails] = {}
var exact_line: HBoxContainer
var number_widths: Dictionary[SpinBox, float] = {}
var influence_rows: Array[HBoxContainer] = []
var influence_navigation: bool
var mesh_handles := HBoxContainer.new()
var pose_shortcut_visible: bool
var brush_title_visible: bool
var reset_label: String
var row := HBoxContainer.new()
var fields := HBoxContainer.new()
var target := Label.new()
var more := Button.new()
var erase_row:=HBoxContainer.new()
var erase_section := Label.new()
var erase_size:=SpinBox.new()
var erase_label:=Label.new()
var erase_whole:=Button.new()
var ink_kind:=OptionButton.new()
var ink_fit:=OptionButton.new()
var pencil_options := Button.new()
var shape_kind := MenuButton.new()
var modifiers := MenuButton.new()
var fill_controls: Array[Control] = []
var stroke_controls: Array[Control] = []
var popup := PopupPanel.new()
var details := VBoxContainer.new()
var panels := HBoxContainer.new()
var shortcuts := HBoxContainer.new()
var advanced := HBoxContainer.new()
var magnet := HBoxContainer.new()
var colors := HBoxContainer.new()
var codes := HBoxContainer.new()
var stroke_code_label: Label
var fill_code_label: Label
var defaults := HBoxContainer.new()
var paper := HBoxContainer.new()
var select := HBoxContainer.new()
var restore_pick := Button.new()
var snap := HBoxContainer.new()
var exits := HBoxContainer.new()
var key_actions := HBoxContainer.new()
var footer := HBoxContainer.new()
var scroll: ScrollContainer
var palette: ScrollContainer
var borrowed: Array[Placement] = []
var hidden_fields: Array[Control] = []
var sections: Dictionary[String, HBoxContainer] = {}
var scale: float
var magnet_text: String
var magnet_icon: Texture2D
var magnet_disabled: bool
var magnet_name: String
var destination_minimum: Vector2
var navigation_visible: bool
var exit_label: String
var exit_hint: String
var exit_visible: bool
var phase_minimum: Vector2
var track_minimum: Vector2
var source_minimum: Vector2


func setup(owner):
	screen = owner
	scale = EditorInterface.get_editor_scale()
	screen.layout.add_child(row)
	row.add_child(screen.mode_caption)
	row.add_child(target)
	for label in [screen.mode_caption, target]:
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		label.custom_minimum_size.y = 33 * scale
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	target.add_theme_color_override("font_color", Color("9cb5ca"))
	target.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll = screen.scroll_wrap(fields, row)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	screen.toolbar_rows.append(scroll)
	fields.add_child(erase_row)
	erase_row.hide()
	erase_section.mouse_filter = Control.MOUSE_FILTER_PASS
	erase_row.add_child(erase_section)
	erase_row.add_child(erase_size)
	erase_size.min_value=2
	erase_size.max_value=150
	erase_size.value=16
	erase_size.suffix="px"
	erase_size.value_changed.connect(func(v):screen.host.workspace.layers.erase_radius=v)
	erase_row.add_child(erase_label)
	erase_label.custom_minimum_size.x=140*scale
	erase_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	erase_row.add_child(erase_whole)
	erase_whole.text=L.pair("Удалить целый контур","Delete whole path")
	erase_whole.pressed.connect(func():
		var layers=screen.host.workspace.layers
		if layers.primitive_mode!="erase_path" or layers.primitive_drag:return
		layers.erase_path()
		layers.cancel_primitive()
		screen.refresh())
	fields.add_child(restore_pick)
	restore_pick.hide()
	restore_pick.text = L.pair("Вернуть выделение", "Restore selection")
	restore_pick.tooltip_text = L.pair("Снова выделить те же объекты или контуры. Ctrl+Z отменяет правку документа.", "Reselect the same objects or paths. Ctrl+Z undoes the document edit.")
	restore_pick.pressed.connect(func(): screen.host.picking.restore_selection())
	fields.add_child(shape_kind)
	shape_kind.hide()
	fields.add_child(modifiers)
	modifiers.hide()
	modifiers.about_to_popup.connect(_modifier_menu)
	modifiers.get_popup().id_pressed.connect(_modifier_choice)
	for option in [ink_kind,ink_fit]:
		fields.add_child(option)
		option.hide()
	ink_kind.add_item(L.pair("Штрих","Stroke"))
	ink_kind.add_item(L.pair("Кисть · заливка","Brush · fill"))
	ink_kind.tooltip_text=L.pair("Кисть создаёт отдельную заливку цветом штриха. Круглый наконечник, постоянная ширина. Нажим доступен для штриха.","Brush creates an independent fill in the stroke color. Round tip, constant width. Pressure applies to strokes.")
	ink_kind.item_selected.connect(func(i):
		screen.host.workspace.layers.pencil_options.draw_fill=i==1
		screen.canvas.grab_focus()
		screen.refresh())
	for title in [L.pair("Точно","Precise"),L.pair("Плавно","Smooth"),L.pair("Прямо","Straight")]:ink_fit.add_item(title)
	ink_fit.tooltip_text=L.pair("Форма следующего штриха","Next stroke shape")
	ink_fit.item_selected.connect(func(i):
		screen.host.workspace.layers.pencil_options.quick_preset(i)
		screen.canvas.grab_focus())
	fields.add_child(pencil_options)
	pencil_options.text = L.pair("Параметры…", "Options…")
	pencil_options.tooltip_text = L.pair("Точность, сглаживание и углы следующего штриха. ПКМ на холсте.", "Precision, smoothing and corners for the next stroke. Also on canvas right-click.")
	pencil_options.pressed.connect(_open_pencil_options)
	pencil_options.hide()
	row.add_child(more)
	more.focus_mode = Control.FOCUS_ACCESSIBILITY
	more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	more.text = L.pair("Ещё", "More")
	more.tooltip_text = L.pair("Дополнительные настройки и панели", "More settings and panels")
	more.pressed.connect(open_more)
	screen.host.weights.draft_button.toggled.connect(_start_outline)
	screen.exit_scroll = screen.scroll_wrap(exits, row)
	screen.exit_scroll.size_flags_horizontal = Control.SIZE_SHRINK_END
	screen.exit_scroll.hide()
	exits.minimum_size_changed.connect(screen.fit_header)
	exits.add_child(key_actions)
	key_actions.hide()
	screen.add_child(popup)
	popup.add_child(details)
	details.add_theme_constant_override("separation", roundi(6 * scale))
	for group in [advanced, magnet, codes, colors, defaults, paper, panels, shortcuts]:
		details.add_child(group)
		group.add_theme_constant_override("separation", roundi(5 * scale))
	screen.next_colors.setup(screen.host)
	defaults.add_child(screen.next_colors)


func section(id: String) -> HBoxContainer:
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", roundi(4 * scale))
	fields.add_child(group)
	group.hide()
	sections[id] = group
	if id == "weights":
		group.add_child(mesh_handles)
	return group


func _modifier_label():
	var pen = screen.host.pen
	shape_kind.visible = screen.mode in ["rectangle", "ellipse"] and screen.color_tools.active == ""
	if shape_kind.visible:
		shape_kind.text = L.t("Прямоугольник") if screen.mode == "rectangle" else L.t("Эллипс")
		shape_kind.disabled = screen.locked or screen.host.workspace.layers.primitive_drag
	if screen.mode == "nodes":
		modifiers.visible = screen.color_tools.active == "" and not screen.host.nodes.in_pose() and not screen.host.line_style.canvas_mode
		modifiers.disabled = screen.locked or screen.gesture_active() or screen.paths.disabled or screen.host.pen.editing_line_key()
		modifiers.text = L.pair("Правка ▾", "Actions ▾")
		modifiers.tooltip_text = L.pair("Потяните сегмент для изгиба. Двойной щелчок добавит узел без изменения формы. Выберите узел для правки ручек или ширины.", "Drag a segment to bend. Double-click to insert a node without changing the curve. Select a node to edit handles or width.")
		return
	modifiers.visible = screen.mode in ["pen", "pencil", "rectangle", "ellipse"] and screen.color_tools.active == ""
	modifiers.disabled = screen.locked or pen.draft != null or screen.host.workspace.layers.primitive_drag
	var draw_pen: bool = screen.mode == "pen" and pen.creation_kind != "line"
	modifiers.text = L.pair("Стыки ▾", "Joins ▾") if screen.mode in ["rectangle","ellipse"] else L.pair("Концы и стыки ▾", "Caps and joins ▾")
	if draw_pen:
		modifiers.text = L.pair("Далее плавно ▾", "Next smooth ▾") if pen.smooth_next else L.pair("Далее прямо ▾", "Next straight ▾")
	modifiers.tooltip_text = L.pair("Концы и стыки нового штриха. Для выбранной линии — N, затем W.", "Caps and joins for new strokes. For a selected stroke, press N then W.")
	if draw_pen: modifiers.tooltip_text += "\n" + L.pair("После изгиба следующая линия идёт прямо или сохраняет касательную. Клик по концу убирает касательную. ПКМ — шаг назад.", "After a bend, continue straight or keep the tangent. Click the endpoint to clear its tangent. Right-click to step back.")


func _modifier_menu():
	var menu := modifiers.get_popup()
	menu.clear()
	if screen.mode == "nodes":
		screen.tool_palette.actions.node_menu(menu)
		return
	var pen = screen.host.pen
	if screen.mode == "pen" and pen.creation_kind != "line":
		menu.add_separator(L.pair("Продолжение после изгиба", "After a bend"))
		menu.add_radio_check_item(L.pair("Прямое", "Straight"), 10)
		menu.add_radio_check_item(L.pair("Плавное", "Smooth"), 11)
		menu.set_item_checked(menu.get_item_index(11 if pen.smooth_next else 10), true)
	if screen.mode == "pencil" or (screen.mode == "pen" and pen.creation_kind in ["", "line"]):
		menu.add_separator(L.pair("Концы нового штриха", "New stroke caps"))
		menu.add_radio_check_item(L.pair("Плоские", "Butt"), 20)
		menu.add_radio_check_item(L.pair("Квадратные", "Square"), 21)
		menu.add_radio_check_item(L.pair("Круглые", "Round"), 22)
		menu.set_item_checked(menu.get_item_index(20 + screen.host.line_style.CAPS.find(pen.brush_cap)), true)
	menu.add_separator(L.pair("Стыки нового штриха", "New stroke joins"))
	menu.add_radio_check_item(L.pair("Острые", "Miter"), 30)
	menu.add_radio_check_item(L.pair("Со скосом", "Bevel"), 31)
	menu.add_radio_check_item(L.pair("Скруглённые", "Round"), 32)
	menu.set_item_checked(menu.get_item_index(30 + screen.host.line_style.JOINS.find(pen.brush_join)), true)


func _modifier_choice(id: int):
	if screen.mode == "nodes":
		screen.tool_palette.actions.node_choice(id)
		return
	var pen = screen.host.pen
	if id in [10, 11]:
		pen.smooth_next = id == 11
	elif id in [20, 21, 22]:
		pen.brush_cap = screen.host.line_style.CAPS[id - 20]
	elif id in [30, 31, 32]:
		pen.brush_join = screen.host.line_style.JOINS[id - 30]
	_modifier_label()
	screen.canvas.grab_focus()


func _open_pencil_options():
	var layers = screen.host.workspace.layers
	if layers.primitive_mode == "pencil" and not layers.primitive_drag and layers.pencil_options:
		layers.pencil_options.open(layers.box)


func _start_outline(on: bool):
	# A rejected draft stays in More with the reason in the status bar.
	if on and popup.visible and screen.host.weights.draft_button.button_pressed:
		popup.hide()
		screen.canvas.grab_focus.call_deferred()


func open_more():
	for view: ToolDetails in page_details.values():
		if view.visible:
			view.prepare(screen.get_window().size.x)
	popup.reset_size()
	var corner := more.get_screen_position() + Vector2(more.size.x, more.size.y + 2 * scale)
	corner.x -= popup.size.x
	if popup.is_embedded():
		corner.x = maxf(corner.x, 8 * scale)
	popup.popup(Rect2i(Vector2i(corner), popup.size))


func borrow(item: Control, place: Container, logical_width := 0.0):
	borrowed.append(Placement.new(item, place, logical_width * scale))


func enter():
	if not borrowed.is_empty():
		return
	var host = screen.host
	var pen = host.pen
	for control in [pen.fill_switch, pen.fill, pen.fill_hex]:
		if control.visible:
			fill_controls.append(control)
	for control in [pen.stroke_switch, pen.stroke, pen.stroke_hex, pen.width]:
		if control.visible:
			stroke_controls.append(control)
	for control in [pen.style_title, pen.apply_style, pen.copy_defaults]:
		borrow(control, colors)
	for pair in [[pen.fill_switch, pen.fill_hex], [pen.stroke_switch, pen.stroke_hex]]:
		var label := Label.new()
		label.text = pair[0].text
		codes.add_child(label)
		borrow(pair[1], codes)
		if pair[0] == pen.fill_switch:
			fill_code_label = label
			fill_controls.append(label)
		else:
			stroke_code_label = label
			stroke_controls.append(label)
	for control in pen.style_row.get_children():
		if control is VSeparator:
			borrow(control, colors)
	borrow(host.snap.magnet, snap)
	magnet_text = host.snap.magnet.text
	magnet_disabled = host.snap.magnet.disabled
	magnet_name = host.snap.magnet.accessibility_name
	destination_minimum = pen.primitive_destination.custom_minimum_size
	magnet_icon = host.snap.magnet.icon
	for control in [host.snap.radius, host.snap.options, host.snap.grid_step]:
		borrow(control, magnet)
	borrow(screen.strip.width_policy, defaults)
	navigation_visible = host.workspace.desk.topic.get_parent().visible
	host.workspace.desk.topic.get_parent().hide()
	track_minimum = host.keys.track.custom_minimum_size
	source_minimum = host.keys.source.custom_minimum_size
	_mount_operations(host)
	_mount_influences(host)
	_mount_pages(host)
	_mount_motion(host)


func leave():
	popup.hide()
	close_pages()
	_restore_fields()
	for control in fill_controls + stroke_controls:
		control.show()
	fill_controls.clear()
	stroke_controls.clear()
	screen.host.workspace.desk.topic.get_parent().visible = navigation_visible
	screen.host.workspace.desk.part[0].get_parent().visible = influence_navigation
	screen.host.joins.cancel_button.text = reset_label
	screen.host.keys.track.custom_minimum_size = track_minimum
	screen.host.keys.source.custom_minimum_size = source_minimum
	screen.host.snap.magnet.disabled = magnet_disabled
	screen.host.snap.magnet.accessibility_name = magnet_name
	screen.host.pen.primitive_destination.custom_minimum_size = destination_minimum
	screen.host.snap.magnet.text = magnet_text
	screen.host.snap.magnet.icon = magnet_icon
	screen.end_motion_button.text = exit_label
	screen.end_motion_button.tooltip_text = exit_hint
	screen.end_motion_button.visible = exit_visible
	screen.host.motors.phase.custom_minimum_size = phase_minimum
	for spin: SpinBox in number_widths:
		if is_instance_valid(spin):
			spin.custom_minimum_size.x = number_widths[spin]
	number_widths.clear()
	# Indices were recorded at removal time, so undo placements in reverse.
	while not borrowed.is_empty():
		var entry: Placement = borrowed.pop_back()
		entry.restore()
	for view: ToolDetails in page_details.values():
		view.free()
	page_details.clear()
	exact_line.free()
	_set_inline_influences(false)
	screen.host.influences.assign_button.show()
	screen.host.influences.apply_button.show()
	screen.host.warp_tool.arrange_controls()
	screen.host.weights.pose_button.visible = pose_shortcut_visible
	screen.host.brush_quick.title.visible = brush_title_visible
	for group in influence_rows:
		sections.fx.remove_child(group)
		group.queue_free()
	influence_rows.clear()
	for label in codes.get_children():
		codes.remove_child(label)
		label.queue_free()


func _borrow_falloff(handles, destination: HBoxContainer):
	borrow(handles.radius, destination, 148)
	borrow(handles.strength, destination, 158)
	borrow(handles.falloff, destination)


func _mount_operations(host):
	var warp = host.warp_tool
	var weights = host.weights
	var joins = host.joins
	var patch = host.patch_tool
	var group = host.group_keys
	for control in [host.keys.track, host.keys.source, host.keys.edit, host.keys.auto]:
		borrow(control, sections.keys)
	for control in [group.commit_button, group.discard_button, group.finish_button]:
		borrow(control, key_actions)
	for control in [warp.menu_button, warp.clear_cubic, warp.smooth, warp.lock]:
		borrow(control, sections.warp)
	_borrow_falloff(warp.handles, sections.warp)
	warp.arrange_controls()
	pose_shortcut_visible = weights.pose_button.visible
	brush_title_visible = host.brush_quick.title.visible
	weights.pose_button.hide() # FK already has its own entry in Bones.
	for control in [weights.name_tag, weights.points.button, weights.cage_pose.button, weights.paint, weights.exact.mode, weights.heat, weights.grid]:
		borrow(control, sections.weights)
	sections.weights.move_child(mesh_handles, -1)
	var handles = weights.cage_pose.handles
	borrow(weights.cage_pose.keys, mesh_handles)
	borrow(handles.level, mesh_handles)
	borrow(weights.cage_pose.brush, mesh_handles)
	_borrow_falloff(handles, mesh_handles)
	for control in [joins.mode_button, joins.edge_pick, joins.pick, joins.sources, joins.guides, joins.flip, joins.branch_pick]:
		borrow(control, sections.joins)
	borrow(joins.save_button, sections.joins)
	reset_label = joins.cancel_button.text
	joins.cancel_button.text = L.pair("Сбросить выбор (Esc)", "Reset picks (Esc)")
	for control in [patch.brush, patch.modes, patch.pick_source, patch.pick_mask, patch.remove_button]:
		borrow(control, sections.patch)
	var surface = host.surface
	for control in [surface.create_button, surface.amount, surface.brush, surface.pick_decal, surface.ink, surface.closed_ink,
			surface.fill_ink, surface.ink_color, surface.view, surface.pitch]:
		borrow(control, sections.surface)


func _mount_pages(host):
	var weights = host.weights
	borrow(weights.channel, sections.weights)
	# Keep numeric weights on one line in the scrolling toolbar.
	var exact = weights.exact.panel
	exact_line = HBoxContainer.new()
	exact.add_child(exact_line)
	for control in exact.get_children():
		if control != exact_line:
			borrow(control, exact_line)
	borrow(exact, sections.weights)
	_mount_page(weights.panel, sections.weights, weights.hint)
	_mount_page(host.warp_tool.panel, sections.warp, host.warp_tool.hint)
	_mount_page(host.joins, sections.joins, host.joins.status)
	_mount_page(host.patch_tool.panel, sections.patch, host.patch_tool.hint)
	_mount_page(host.influences.panel, sections.fx, host.influences.hint)
	_mount_page(host.surface, sections.surface, host.surface.status)


# The actual panel still owns tool visibility and its existing lifecycle.
# In Edit it contains its primary controls. Opening More reveals only details.
func _mount_page(page: Control, section: HBoxContainer, hint: Label):
	_fit_numbers(page)
	_fit_numbers(section)
	var view := ToolDetails.new(hint, scale)
	details.add_child(view)
	details.move_child(view, 0)
	page_details[page] = view
	borrowed.append(HintPlacement.new(hint, footer, screen.view_label))
	for control in page.get_children():
		borrow(control, view.body)
	var index := section.get_index()
	borrow(section, page)
	borrow(page, fields)
	fields.move_child(page, index)
	page.hide()


# SpinBox right-aligns the value and can scroll away its prefix. Measure
# each bounded range once at entry so scrubbing cannot move adjacent fields.
func _fit_numbers(root: Control):
	for spin: SpinBox in root.find_children("*", "SpinBox", true, false):
		if spin.prefix.is_empty() and spin.suffix.is_empty():
			continue
		var line := spin.get_line_edit()
		var font := line.get_theme_font("font")
		var size := line.get_theme_font_size("font_size")
		var padding := line.get_theme_stylebox("normal").get_minimum_size().x
		var arrows := spin.get_minimum_size().x - line.get_minimum_size().x
		var width := 0.0
		for endpoint in [spin.min_value, spin.max_value]:
			var value := String.num(endpoint).pad_decimals(step_decimals(spin.step))
			var text := ("%s %s %s" % [spin.prefix, value, spin.suffix]).strip_edges()
			width = maxf(width, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
		number_widths[spin] = spin.custom_minimum_size.x
		spin.custom_minimum_size.x = maxf(number_widths[spin], ceilf(width + padding + arrows + 4 * scale))


func close_pages(keep: Control = null):
	for page: Control in page_details:
		if page != keep and page.visible:
			popup.hide()
			page.hide()


func show_page(panel: Control) -> bool:
	close_pages(panel)
	if not page_details.has(panel):
		return false
	if screen.host.workspace.pages.is_visible_in_tree():
		screen.host.hide_bottom_panel()
	panel.show()
	return true


# Edit already names the active tool. Preserve the full spoken label while
# keeping the temperature scale and material menu together at normal width.
func _set_inline_influences(inline: bool):
	var fx = screen.host.influences
	fx.soft.active.accessibility_name = L.t("Мягкий контур") if inline else ""
	fx.soft.active.text = L.t("Вкл") if inline else L.t("Мягкий контур")
	fx.soft.level.heading.visible = not inline


func _mount_influences(host):
	var fx = host.influences
	_set_inline_influences(true)
	var navigation = host.workspace.desk.part[0].get_parent()
	influence_navigation = navigation.visible
	navigation.hide()
	borrow(fx.shapes, sections.fx, 138)
	borrow(fx.edit, sections.fx)
	# Same order as Design.partition. Other settings stay in More.
	for controls in [
		[fx.row, fx.earlier, fx.later, fx.enabled],
		[fx.guide, fx.mode, fx.assign_button, fx.travel_label, fx.travel],
		[fx.heat.target, fx.heat.button, fx.heat.level, fx.heat.pin_toggle, fx.heat.brush_fields],
		[fx.soft.active, fx.soft.grab, fx.soft.level, fx.soft.paint, fx.soft.pin, fx.soft.materials],
	]:
		var group := HBoxContainer.new()
		sections.fx.add_child(group)
		influence_rows.append(group)
		for field in controls:
			var width := 0.0
			if field == fx.travel:
				width = 148
			elif field == fx.heat.target:
				width = 108
			borrow(field, group, width)
	borrow(fx.apply_button, sections.fx)


func _mount_motion(host):
	var strip = host.clips.strip
	exit_label = strip.exit_button.text
	exit_hint = strip.exit_button.tooltip_text
	exit_visible = strip.exit_button.visible
	borrow(strip.exit_button, exits)
	strip.exit_button.tooltip_text = L.pair("Вернуть рисунок и закрыть просмотр. Esc на холсте.", "Restore the drawing and leave preview. Esc on the canvas.")
	borrow(strip.previous, sections.clips)
	for control in strip.transport:
		borrow(control, sections.clips)
	borrow(strip.next, sections.clips)
	borrow(host.clips.frame_box, sections.clips)
	borrow(host.clips.loop, sections.clips)
	phase_minimum = host.motors.phase.custom_minimum_size
	host.motors.phase.custom_minimum_size.x = 130 * scale
	borrow(host.motors.phase.get_parent(), sections.motors)


func sync():
	var host = screen.host
	var mode: String = screen.mode
	var drawing: bool = mode in ["pick", "frame", "marquee", "lasso", "pen", "nodes", "pencil", "rectangle", "ellipse"]
	for id in sections:
		sections[id].visible = mode == id
	for index in influence_rows.size():
		influence_rows[index].visible = host.workspace.desk.fx_mode == index
	sections.clips.visible = host.clips.is_visible_in_tree()
	sections.keys.visible = mode == "keys" and host.keys.panel.is_visible_in_tree() and not host.workspace.key_held()
	select.visible = mode in ["pick", "frame", "marquee", "lasso"] and screen.color_tools.active != "bucket"
	restore_pick.visible = select.visible and host.picking.can_restore()
	snap.visible = screen.supports_magnet()
	magnet.visible = snap.visible
	advanced.visible = mode == "nodes" and not host.nodes.in_pose()
	_modifier_label()
	erase_row.visible=mode=="erase_path"
	if erase_row.visible:
		var layers=host.workspace.layers
		var s=layers.erase_target()
		erase_label.text=host.pen.contour_caption(s) if s else L.pair("Выберите контур","Select a path")
		erase_label.tooltip_text=erase_label.text
		layers.sync_erase_access()
		var section_warning: String = layers.erase_section_warning
		var whole_warning: String = layers.whole_erase_reason()
		var idle: bool = not screen.locked and not layers.primitive_drag
		erase_whole.disabled = not idle or not whole_warning.is_empty()
		erase_whole.tooltip_text = whole_warning if not whole_warning.is_empty() else erase_whole.text
		erase_size.editable = idle and section_warning.is_empty()
		erase_section.text = L.pair("Участок · радиус","Section · radius") if section_warning.is_empty() else L.pair("Участок недоступен","Section unavailable")
		erase_size.tooltip_text = section_warning if not section_warning.is_empty() else L.pair("Экранный радиус по оси выбранного штриха","Screen radius on the selected stroke centerline")
		erase_section.tooltip_text = erase_size.tooltip_text
	pencil_options.visible = mode == "pencil"
	pencil_options.disabled = host.workspace.layers.primitive_drag or screen.locked
	var ink=host.workspace.layers.pencil_options
	for option in [ink_kind,ink_fit]:
		option.visible=pencil_options.visible
		option.disabled=pencil_options.disabled
	if pencil_options.visible and ink:
		ink_kind.select(int(ink.draw_fill))
		ink_fit.select(ink.preset)
		modifiers.visible=not ink.draw_fill
	var pen = host.pen
	var stroke_only: bool = screen.color_tools.stroke_bucket or mode == "pencil" or (mode == "pen" and pen.creation_kind == "line")
	var fill_only: bool = screen.color_tools.active == "bucket" and not stroke_only
	for control in fill_controls:
		control.visible = not stroke_only
	for control in stroke_controls:
		control.visible = not fill_only and not (control == pen.width and screen.color_tools.stroke_bucket)
	colors.visible = screen.style_slot.visible
	codes.visible = colors.visible
	if is_instance_valid(stroke_code_label):
		stroke_code_label.text = pen.stroke_switch.text
		fill_code_label.text = pen.fill_switch.text
	defaults.visible = drawing and not screen.locked
	screen.pen_close.visible = mode == "pen"
	screen.pen_finish.visible = mode == "pen"
	screen.pen_hint.visible = mode == "pen"
	screen.pen_cancel.visible = mode == "pen"
	screen.pen_cancel.text = L.pair("Отмена", "Cancel") if host.pen.draft else L.pair("Выйти", "Exit")
	screen.pen_cancel.tooltip_text = L.pair("Esc · отменить текущий жест или выйти из пера. Завершённые точки останутся.", "Esc · cancel the current gesture or leave Pen. Committed points are kept.")
	key_actions.visible = host.group_keys.active
	var preview: bool = host.rig.has_preview() and mode == "pose"
	screen.rig_apply.visible = preview
	screen.rig_reset.visible = preview
	if preview:
		screen.done_button.hide()
		screen.cancel_button.hide()
	screen.rig_hint.visible = screen.rig_tools.visible
	screen.info.visible = mode == "nodes"
	screen.notice.visible = screen.color_tools.sampling or screen.locked or host.rig.has_preview() or not (screen.info.visible or screen.pen_hint.visible or screen.rig_hint.visible)
	for label in [screen.info, screen.pen_hint, screen.rig_hint]:
		if screen.notice.visible:
			label.hide()
		label.tooltip_text = label.text
	for page: Control in page_details:
		var view := page_details[page]
		view.visible = page.visible
		view.status.visible = page.is_visible_in_tree() and not screen.locked
		if view.status.visible:
			view.status.tooltip_text = view.status.text
			screen.notice.hide()
	mesh_handles.visible = host.weights.cage_pose.button.button_pressed
	host.brush_quick.title.visible = mode != "weights" and brush_title_visible
	_sync_target(host, mode)
	_sync_brush(host.brush_quick)
	fit()


func _sync_target(host, mode: String):
	var pen = host.pen
	target.tooltip_text = ""
	target.text = ""
	if mode == "keys":
		if host.workspace.key_held():
			target.text = L.pair("Удержан", "Held")
	elif mode == "group_keys" or pen.editing_line_key():
		target.text = L.pair("Ключ", "Key")
	elif mode in screen.MOTION_MODES:
		target.text = L.pair("Просмотр", "Preview")
	elif mode == "warp" and host.warp_tool.members:
		var members: Array = host.warp_tool.members
		target.text = L.pair("Слоёв %d", "Layers %d") % members.size()
		var paths := PackedStringArray()
		for member in members:
			if is_instance_valid(member) and member.is_inside_tree():
				paths.append(str(screen.current_scene.get_path_to(member)))
		target.tooltip_text = "\n".join(paths)
	elif mode == "nodes" or (pen.primitive_destination.visible and screen.style_slot.visible and pen.creating()):
		# The pose or primitive picker already names the active write destination.
		pass
	elif screen.color_tools.active == "bucket":
		target.text = L.pair("Под курсором", "At cursor")
	elif mode in ["pick", "frame", "marquee", "lasso"] and (host.picking.roots.size() > 1 or pen.selected_path_count() > 1):
		target.text = preload("selection_summary.gd").title(host)
		target.tooltip_text = L.pair("Общие свойства в Инспекторе", "Shared properties in the Inspector")
	elif screen.style_slot.visible:
		target.tooltip_text = pen.style_title.tooltip_text
		if mode == "pen" and pen.creation_kind != "" and pen._shape():
			target.text = L.pair("Путь и кисть", "Path and brush")
			target.tooltip_text = L.pair("Цвет и толщина штриха меняют этот путь и настройки кисти. Концы и стыки действуют со следующего штриха.", "Stroke color and width change this path and the brush defaults. Caps and joins apply to the next stroke.")
		elif pen.creating():
			target.text = L.pair("Новый", "New")
		elif pen.style_target():
			target.text = L.pair("Выделено", "Selected")
		else:
			target.text = "" if pen.style_path.visible else L.pair("Выбор пути", "Choose path")
	elif mode == "weights" and host.weights.draft_button.button_pressed:
		target.text = L.pair("Граница", "Outline")
	elif mode == "weights" and host.weights.cage_pose.button.button_pressed:
		target.text = L.pair("Ключ сетки","Mesh key") if host.weights.cage_pose.keys.mode.selected>0 else L.pair("Поза", "Pose")
	elif mode == "weights" and (host.weights.paint.button_pressed or host.weights.exact.mode.button_pressed):
		target.text = L.t("Веса")
	elif mode in ["joint", "chain", "bind", "weights"]:
		target.text = L.pair("Основа", "Base")
	elif mode == "pose":
		target.text = L.pair("Поза", "Pose")
	target.visible = not target.text.is_empty()


# Range.share() in QuickBrush remains the only connection to the active
# brush. Keep inactive mesh fields hidden until the toolbar is returned.
func _restore_fields():
	for control in hidden_fields:
		if is_instance_valid(control):
			control.show()
	hidden_fields.clear()


func _sync_brush(quick):
	var sources: Array[Control] = []
	var fields_to_hide := []
	if screen.mode == "weights":
		# Paint is the only mesh operation using these settings. Keep the
		# inactive brush out of Rest, Pose and numeric vertex weights.
		fields_to_hide = [screen.host.weights.radius, screen.host.weights.power]
	elif quick.bar.visible:
		fields_to_hide = [quick.radius_source, quick.power_source]
	for field in fields_to_hide:
		if not field:
			continue
		var i: int = field.get_index()
		if i > 0 and field.get_parent().get_child(i - 1) is Label:
			sources.append(field.get_parent().get_child(i - 1))
		sources.append(field)
	if sources == hidden_fields:
		return
	_restore_fields()
	for control in sources:
		if control.visible:
			hidden_fields.append(control)
			control.hide()


func fit():
	var width: float = screen.size.x / scale
	var compact := width < 900.0
	var tiny := width < 580.0
	var caption: Label = screen.mode_caption
	var font := caption.get_theme_font("font")
	var label_width := font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x
	var limit := 110 if tiny else (164 if compact else 218)
	caption.custom_minimum_size.x = clampf(ceilf(label_width) + 18 * scale, 62 * scale, limit * scale)
	var button: Button = screen.host.snap.magnet
	if not borrowed.is_empty():
		screen.host.keys.track.custom_minimum_size.x = (131 if compact else 190) * scale
		screen.host.keys.source.custom_minimum_size.x = (136 if compact else 174) * scale
		button.icon = preload("tabler_icons.gd").icon("magnet", 20, Color.WHITE, scale)
		button.text = "" if compact else magnet_text
		button.accessibility_name = magnet_text
		screen.host.pen.primitive_destination.custom_minimum_size.x = 170 * scale
	caption.visible = width >= 430.0 or not screen.exit_scroll.visible
	var pose = screen.host.nodes.pose
	var pose_width := 223 if pose.mode == pose.CORRECTION else 156
	screen.pose_mode.custom_minimum_size.x = (102 if compact and pose.mode == 0 else pose_width) * scale
	screen.paths.custom_minimum_size.x = (102 if compact else 130) * scale
	screen.tangent.custom_minimum_size.x = (113 if compact else 146) * scale
	screen.tangent.fit_to_longest_item = false

	screen.strip.channel.fit_to_longest_item = false
	screen.strip.channel.custom_minimum_size.x = (100 if compact else 114) * scale
	screen.strip.kind.fit_to_longest_item = false
	screen.strip.kind.custom_minimum_size.x = 130 * scale
	screen.view_label.visible = not tiny
	more.text = L.pair("Ещё", "More")
	if screen.mode == "weights":
		more.text = L.pair("Сетка…", "Mesh…")
	elif screen.mode == "warp":
		more.text = L.pair("Решётка…", "Cage…")
	more.accessibility_name = more.text
	if tiny:
		more.text = "…"
	palette.size_flags_stretch_ratio = 3.4 if compact else 2.2
	screen.timeline_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	screen.timeline_button.text = L.pair("Время", "Time") if tiny else L.pair("Таймлайн", "Timeline")
