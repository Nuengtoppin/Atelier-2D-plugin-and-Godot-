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

	func _init(label: Label, destination: Container, before: Control):
		flags = label.size_flags_horizontal
		filter = label.mouse_filter
		hint = label.tooltip_text
		was_visible = label.visible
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
		super()


var screen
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
var pencil_options := Button.new()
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
var defaults := HBoxContainer.new()
var paper := HBoxContainer.new()
var select := HBoxContainer.new()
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
	fields.add_child(pencil_options)
	pencil_options.text = L.pair("Сглаживание…", "Smoothing…")
	pencil_options.tooltip_text = L.pair("Точность, сглаживание и углы следующего штриха. ПКМ на холсте.", "Precision, smoothing and corners for the next stroke. Also on canvas right-click.")
	pencil_options.pressed.connect(_open_pencil_options)
	pencil_options.hide()
	row.add_child(more)
	more.focus_mode = Control.FOCUS_ACCESSIBILITY
	more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	more.text = L.pair("Ещё", "More")
	more.tooltip_text = L.pair("Дополнительные настройки и панели", "More settings and panels")
	more.pressed.connect(open_more)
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


func _open_pencil_options():
	var layers = screen.host.workspace.layers
	if layers.primitive_mode == "pencil" and not layers.primitive_drag and layers.pencil_options:
		layers.pencil_options.open(layers.box)


func open_more():
	popup.reset_size()
	var corner := more.get_screen_position() + Vector2(more.size.x, more.size.y + 2 * scale)
	corner.x -= popup.size.x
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
			fill_controls.append(label)
		else:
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
	_mount_motion(host)


func leave():
	popup.hide()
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
	# Indices were recorded at removal time, so undo placements in reverse.
	while not borrowed.is_empty():
		var entry: Placement = borrowed.pop_back()
		entry.restore()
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
	for control in [weights.points.button, weights.cage_pose.button, weights.paint, weights.exact.mode, weights.heat, weights.grid]:
		borrow(control, sections.weights)
	sections.weights.move_child(mesh_handles, -1)
	var handles = weights.cage_pose.handles
	borrow(handles.level, mesh_handles)
	_borrow_falloff(handles, mesh_handles)
	for control in [joins.edge_pick, joins.pick, joins.sources, joins.guides, joins.flip, joins.branch_pick]:
		borrow(control, sections.joins)
	borrowed.append(HintPlacement.new(joins.status, footer, screen.view_label))
	reset_label = joins.cancel_button.text
	joins.cancel_button.text = L.pair("Сбросить выбор (Esc)", "Reset picks (Esc)")
	for control in [patch.brush, patch.modes, patch.pick_source, patch.pick_mask, patch.remove_button]:
		borrow(control, sections.patch)
	for control in [host.surface.brush, host.surface.pick_decal]:
		borrow(control, sections.surface)


func _mount_influences(host):
	var fx = host.influences
	var navigation = host.workspace.desk.part[0].get_parent()
	influence_navigation = navigation.visible
	navigation.hide()
	for field in [fx.shapes, fx.edit]:
		borrow(field, sections.fx)
	# Same order as Design.partition. Controls left in the original page
	# still own detailed numeric settings and advanced editing.
	for controls in [
		[fx.row, fx.earlier, fx.later, fx.enabled],
		[fx.guide, fx.mode],
		[fx.heat.target, fx.heat.button],
		[fx.soft.active, fx.soft.grab, fx.soft.materials],
	]:
		var group := HBoxContainer.new()
		sections.fx.add_child(group)
		influence_rows.append(group)
		for field in controls:
			borrow(field, group)
	borrowed.append(HintPlacement.new(fx.hint, footer, screen.view_label))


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
	snap.visible = mode == "pen" or (mode == "nodes" and not host.nodes.in_pose())
	magnet.visible = snap.visible
	advanced.visible = mode == "nodes" and not host.nodes.in_pose()
	pencil_options.visible = mode == "pencil"
	pencil_options.disabled = host.workspace.layers.primitive_drag or screen.locked
	var pen = host.pen
	var stroke_only: bool = mode == "pencil" or (mode == "pen" and pen.creation_kind == "line")
	var fill_only: bool = screen.color_tools.active == "bucket"
	for control in fill_controls:
		control.visible = not stroke_only
	for control in stroke_controls:
		control.visible = not fill_only
	colors.visible = screen.style_slot.visible
	codes.visible = colors.visible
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
	screen.notice.visible = screen.locked or host.rig.has_preview() or not (screen.info.visible or screen.pen_hint.visible or screen.rig_hint.visible)
	for label in [screen.info, screen.pen_hint, screen.rig_hint]:
		if screen.notice.visible:
			label.hide()
		label.tooltip_text = label.text
	if not borrowed.is_empty():
		for label in [host.joins.status, host.influences.hint]:
			var context := "joins" if label == host.joins.status else "fx"
			label.visible = mode == context and not screen.locked
			if label.visible:
				label.tooltip_text = label.text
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
		if pen.creating():
			target.text = L.pair("Новый", "New")
		elif pen.style_target():
			target.text = L.pair("Выбор", "Selected")
		else:
			target.text = "" if pen.style_path.visible else L.pair("Выбор пути", "Choose path")
	elif mode == "weights" and host.weights.cage_pose.button.button_pressed:
		target.text = L.pair("Поза", "Pose")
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
	screen.strip.channel.custom_minimum_size.x = (97 if compact else 130) * scale
	screen.strip.kind.fit_to_longest_item = false
	screen.strip.kind.custom_minimum_size.x = (98 if compact else 134) * scale
	screen.view_label.visible = not tiny
	more.text = "…" if tiny else L.pair("Ещё", "More")
	palette.size_flags_stretch_ratio = 3.4 if compact else 2.2
	screen.timeline_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	screen.timeline_button.text = L.pair("Время", "Time") if tiny else L.pair("Таймлайн", "Timeline")
