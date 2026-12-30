@tool
extends RefCounted

## One live command per operation. The active tool, selection and transactions
## stay with Edit and the existing controllers. Only the last face of each
## group is a preference, scoped to this editor project.
const L = preload("localization.gd")
const Icons = preload("tabler_icons.gd")
const PREFERENCE := "atelier_tool_groups"
enum Role { MODE, DRAW, TOGGLE, ACTION }


class Command extends Button:
	var id: String
	var family: String
	var role: Role
	var handler: Callable
	var hint: String
	var shortcut_text: String


class Family extends HBoxContainer:
	var id: String
	var title: String
	var view: String
	var arrow: MenuButton
	# The last explicit choice reappears when the active tool leaves this
	# family. Neither reference controls the actual canvas mode.
	var preferred: Command
	var face: Command
	var items: Array[Command] = []


var screen
var actions = preload("tool_actions.gd").new()
var scale: float
var groups: Dictionary[String, Family] = {}
var commands: Dictionary[String, Command] = {}


func setup(owner):
	screen = owner
	actions.setup(owner)
	scale = EditorInterface.get_editor_scale()
	screen.persistent_tools.columns = 1
	_selection()
	_drawing()
	_rigging()
	_connections()
	_motion()
	_navigation()
	var settings := EditorInterface.get_editor_settings()
	for group: Family in groups.values():
		var id: String = settings.get_project_metadata(PREFERENCE, group.id, "")
		var item := _face_for(id)
		if not item or item.family != group.id:
			item = group.items[0]
		group.preferred = item
		_show(group, item)
		if group.items.size() > 1:
			_build_menu(group)
	# Expanding a dock can shrink the rail several frames after a tool
	# becomes active. Wait for the new scroll range. A user scrolling
	# changes value only, so looking at another group remains possible.
	screen.palette_scroll.get_v_scroll_bar().changed.connect(reveal, CONNECT_DEFERRED)
	fit()


func _group(id: String, title: String, view := "") -> Family:
	var group := Family.new()
	group.id = id
	group.title = title
	group.view = view
	group.add_theme_constant_override("separation", 1)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups[id] = group
	screen.persistent_tools.add_child(group)
	return group


func _add(group: Family, id: String, glyph: String, label: String, role := Role.MODE,
		action := Callable(), shortcut_text := "") -> Command:
	assert(not commands.has(id), id)
	var command := Command.new()
	group.add_child(command)
	command.id = id
	command.family = group.id
	command.role = role
	command.handler = action if action.is_valid() else screen.choose.bind(id)
	command.shortcut_text = shortcut_text
	command.accessibility_name = label + (" (" + shortcut_text + ")" if shortcut_text != "" else "")
	command.hint = command.accessibility_name
	command.accessibility_description = group.title
	command.tooltip_text = command.hint
	command.toggle_mode = role != Role.ACTION
	command.icon = Icons.icon(glyph, 21, Color.WHITE, scale)
	assert(command.icon != null, glyph)
	command.set_meta("atelier_icon_source", "tabler/" + glyph)
	command.set_meta("atelier_command", id)
	command.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	command.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command.focus_mode = Control.FOCUS_ALL
	_style(command)
	command.pressed.connect(screen.invoke.bind(id, true))
	command.draw.connect(_mark_locked.bind(command))
	command.hide()
	group.items.append(command)
	commands[id] = command
	if role == Role.MODE:
		screen.modes[id] = command
	elif role == Role.DRAW or id == "erase_path":
		screen.draw_buttons[id] = command
	return command


func _selection():
	var group := _group("select", L.pair("Выделение и трансформация", "Select and transform"))
	_add(group, "pick", "pointer", L.pair("Выбор", "Select"), Role.MODE, Callable(), "V / Alt+V")
	_add(group, "frame", "transform-point", L.pair("Трансформация", "Transform"), Role.MODE, Callable(), "Alt+G")
	_add(group, "marquee", "marquee-2", L.pair("Рамка выбора", "Box select"), Role.MODE, Callable(), "Alt+R")
	_add(group, "lasso", "lasso", L.pair("Лассо", "Lasso"), Role.MODE, Callable(), "Alt+L")
	_add(group, "scissors", "scissors", L.pair("Ножницы · разрезать штрих или вырезать из заливки", "Scissors · split stroke or cut out of fill"))
	_add(group, "parent", "corner-down-left", L.pair("На уровень выше", "Select parent"), Role.ACTION,
		screen.host.picking.parent_choice, "Alt+↑")
	_add(group, "outer", "arrows-maximize", L.pair("Внешняя группа", "Outermost group"), Role.ACTION,
		screen.host.picking.parent_choice.bind(true))


func _drawing():
	var group := _group("pen", L.pair("Рисование", "Drawing"), "draw")
	_add(group, "line", "line", L.pair("Линия · открытый путь", "Line · open path"), Role.DRAW)
	_add(group, "pen", "feather", L.pair("Перо · точки и ручки", "Pen · anchors and handles"))
	_add(group, "pencil", "pencil", L.pair("Карандаш и кисть · штрих или заливка", "Pencil and brush · stroke or fill"), Role.DRAW)
	# Keep the legacy outline command callable, but expose one closed-path
	# tool. Its paint comes from the same switches as a primitive.
	var outline := _add(group, "outline", "vector-bezier-circle", L.pair("Контур без заливки", "Unfilled path"), Role.DRAW)
	group.items.erase(outline)
	_add(group, "form", "vector-bezier-circle", L.pair("Замкнутый контур · заливка на верхней панели", "Closed path · set fill above"),
		Role.DRAW, func(): screen.choose(screen.host.pen.closed_preset()))
	group = _group("nodes", L.pair("Узлы и форма", "Nodes and shape"), "draw")
	_add(group, "nodes", "vector-bezier", L.pair("Узлы · точки и ручки", "Nodes · anchors and handles"), Role.MODE, Callable(), "N")
	screen.width_tool = _add(group, "width", "arrow-autofit-width", L.pair("Ширина и непрозрачность", "Width and opacity"),
		Role.TOGGLE, actions.toggle_width)
	var taper := _add(group, "taper", "vector-bezier-arc", L.pair("Остриё · ширина узла 0%", "Taper · 0% width at node"),
		Role.ACTION, actions.node_action.bind("taper"))
	# This one-shot edit belongs in the node modifier menu.
	group.items.erase(taper)
	group = _group("shapes", L.pair("Фигура", "Shape"), "draw")
	for id in ["rectangle", "ellipse"]:
		var subtype := L.t("Прямоугольник") if id == "rectangle" else L.t("Эллипс")
		var shape := _add(group, id, "rectangle" if id == "rectangle" else "point", subtype, Role.DRAW)
		shape.hint = group.title + " · " + subtype + L.pair(" · вид на верхней панели", " · choose type above")
	group = _group("color", L.pair("Цвет и оформление", "Color and paint"), "draw")
	screen.bucket = _add(group, "bucket", "bucket-droplet", L.pair("Заливка · под курсором", "Bucket · under pointer"),
		Role.TOGGLE, screen.color_tools.toggle.bind(screen, "bucket"))
	screen.dropper = _add(group, "dropper", "color-picker", L.pair("Пипетка · слой или подложка", "Eyedropper · layer or reference"),
		Role.TOGGLE, screen.color_tools.toggle.bind(screen, "dropper"), "I")
	screen.fill_button = _add(group, "fill", "paint", L.pair("Заливка · вкл/выкл у выбранной фигуры", "Toggle fill on selected shape"),
		Role.ACTION, screen.host.workspace.layers.toggle_fill)
	_add(group, "stroke", "brush", L.pair("Штрих · выбрать канал", "Stroke · select channel"),
		Role.ACTION, actions.paint_channel.bind(1))
	_add(group, "gradient", "color-swatch", L.pair("Градиент · тип заливки или штриха", "Gradient · fill or stroke type"),
		Role.ACTION, actions.open_gradient)
	group = _group("erase", L.pair("Ластик", "Eraser"), "draw")
	_add(group, "erase_path", "eraser", L.pair("Ластик · участок или целый контур", "Eraser · section or whole path"), Role.ACTION)


func _rigging():
	var group := _group("bones", L.pair("Кости", "Bones"), "rig")
	_add(group, "chain", "bone", L.pair("Цепь костей", "Bone chain"))
	_add(group, "branch", "git-branch", L.pair("Ветвь · выбрать кость", "Branch · choose bone"),
		Role.ACTION, actions.choose_branch)
	_add(group, "joint", "vector", L.pair("Суставы · основа", "Joints · rest"))
	_add(group, "bind", "link", L.pair("Привязка", "Bind"))
	_add(group, "pose", "rotate", L.pair("FK · поза", "FK · pose"))
	screen.bones_button = _add(group, "bones", "eye", L.pair("Показывать кости при выборе", "Show bones during selection"),
		Role.TOGGLE, actions.toggle_bones)
	screen.create_figure = _add(group, "create_figure", "shape", L.pair("Новая Figure · группа рисунков", "New Figure · artwork group"),
		Role.ACTION, screen.host.new_group)
	group = _group("deform", L.pair("Деформация", "Deform"), "deform")
	_add(group, "warp", "mesh", L.pair("Warp · решётка", "Warp · lattice"))
	_add(group, "weights", "polygon", L.pair("Сетка и веса", "Mesh and weights"))
	_add(group, "surface", "sphere", L.pair("Поверхность", "Surface"))
	_add(group, "fx", "adjustments", L.pair("Воздействия", "Influences"))
	_add(group, "soft", "wave-sine", L.pair("Мягкий контур", "Soft path"), Role.TOGGLE, actions.open_influence.bind(3))
	_add(group, "heat", "temperature", L.pair("Температура", "Heat"), Role.TOGGLE, actions.open_influence.bind(2))


func _connections():
	var group := _group("connections", L.pair("Соединения", "Connections"), "deform")
	_add(group, "joins", "needle-thread", L.pair("Швы", "Stitches"))
	_add(group, "stitch_points", "point", L.pair("Шов · четыре точки", "Stitch · four points"),
		Role.TOGGLE, actions.open_stitch.bind(screen.host.joins.pick))
	_add(group, "stitch_edges", "line-dotted", L.pair("Шов · два участка", "Stitch · two spans"),
		Role.TOGGLE, actions.open_stitch.bind(screen.host.joins.edge_pick))
	_add(group, "stitch_fork", "git-fork", L.pair("Развилка T/Y", "T/Y fork"),
		Role.TOGGLE, actions.open_stitch.bind(screen.host.joins.branch_pick))
	_add(group, "slide", "route-2", L.pair("Скользящий шов", "Sliding seam"), Role.TOGGLE, screen.choose.bind("slide"))
	_add(group, "patch", "bandage", L.pair("Автопатч · видимость стыка", "AutoPatch · seam visibility"))
	_add(group, "magnet", "magnet", L.pair("Магнит · привязка указателя", "Magnet · snap pointer"),
		Role.ACTION, actions.toggle_magnet, "Alt+M")
	_add(group, "join", "arrows-join", L.pair("Соединить концы · меняет контур", "Join endpoints · edits path"),
		Role.ACTION, actions.node_action.bind("join"))


func _motion():
	var group := _group("motion", L.pair("Движение", "Motion"), "motion")
	_add(group, "keys", "keyframe", L.pair("Ключ формы", "Shape key"))
	_add(group, "group_keys", "keyframes", L.pair("Групповой ключ", "Group key"))
	_add(group, "parameters", "chart-line", L.pair("Параметры · 1D", "Parameters · 1D"), Role.ACTION,
		screen.host.workspace.desk.show_dock)
	_add(group, "xy", "chart-scatter", L.pair("Поле XY", "XY field"))
	_add(group, "motors", "propeller", L.pair("Моторчики", "Motors"))
	_add(group, "clips", "timeline", L.pair("Клипы · предпросмотр", "Clips · preview"))


func _navigation():
	var group := _group("navigation", L.pair("Навигация", "Navigation"))
	screen.hand_tool = _add(group, "hand", "hand-stop", L.pair("Рука", "Pan"),
		Role.TOGGLE, screen.toggle_hand, L.pair("Пробел или СКМ", "Space or MMB"))
	screen.magnifier = _add(group, "zoom", "zoom-in", L.pair("Масштаб · Shift для уменьшения", "Zoom · Shift to zoom out"),
		Role.TOGGLE, screen.color_tools.toggle.bind(screen, "zoom"))
	_add(group, "fit", "zoom-scan", L.pair("Вписать рисунок", "Fit art"), Role.ACTION, screen.canvas.fit, "F")


func _build_menu(group: Family):
	var shape := group.id == "shapes"
	var arrow: MenuButton = screen.toolbar_view.shape_kind if shape else MenuButton.new()
	group.arrow = arrow
	if not shape:
		group.add_child(arrow)
		arrow.custom_minimum_size.x = 18 * scale
		_style(arrow)
	arrow.icon = Icons.icon("chevron-down", 14, Color.WHITE, scale)
	arrow.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT if shape else HORIZONTAL_ALIGNMENT_CENTER
	arrow.tooltip_text = group.title
	arrow.accessibility_name = group.title
	# A tall menu near the bottom can be clamped over its own arrow.
	# Opening on press would deliver the same click's release to an item.
	arrow.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	arrow.focus_mode = Control.FOCUS_ACCESSIBILITY
	arrow.flat = false
	var menu := arrow.get_popup()
	menu.about_to_popup.connect(populate.bind(group))
	menu.id_pressed.connect(func(index):
		if index >= 0 and index < group.items.size():
			screen.invoke(group.items[index].id))


func populate(group: Family):
	# A menu is a projection of the current buttons. Opening it does not
	# select the first item, refresh Edit or change the current gesture.
	var menu := group.arrow.get_popup()
	menu.clear()
	for i in group.items.size():
		var item := group.items[i]
		var reason: String = screen.unavailable(item.id)
		var caption := item.accessibility_name
		if reason != "":
			caption += "  ·  " + reason
		if item.toggle_mode:
			menu.add_icon_radio_check_item(item.icon, caption, i)
			menu.set_item_checked(i, item.button_pressed)
		else:
			menu.add_icon_item(item.icon, caption, i)
		menu.set_item_metadata(i, item.id)
		item.tooltip_text = _describe(item, reason)
		menu.set_item_tooltip(i, item.tooltip_text)
		menu.set_item_disabled(i, not reason.is_empty())


func _show(group: Family, item: Command):
	if group.face:
		group.face.hide()
	group.face = item
	item.show()


func _face_for(id: String) -> Command:
	match id:
		"outline": return commands.form
		"taper": return commands.nodes
		_: return commands.get(id) as Command


func remember(id: String):
	var item := _face_for(id)
	if not item:
		return
	var group := groups[item.family]
	if group.preferred == item:
		return
	group.preferred = item
	if group.face != item:
		_show(group, item)
	EditorInterface.get_editor_settings().set_project_metadata(PREFERENCE, group.id, item.id)


func _describe(item: Command, reason: String) -> String:
	var hint := item.accessibility_description if item.id == "fill" else item.hint
	if item.id == "scissors":
		hint += L.pair("\nЩелчок по линии · прямоугольник на заливке · Ctrl — овал · Shift — квадрат или круг", "\nClick a stroke · drag on a fill · Ctrl for ellipse · Shift for square or circle")
	if item.id == "pick":
		hint += L.pair("\nТяните середину линии для изгиба · Alt+G — трансформация", "\nDrag the middle of a line to bend · Alt+G to transform")
	if item.id == "erase_path" and reason.is_empty():
		var target = screen.host.workspace.layers.erase_target()
		if target:
			hint += " · " + target.svg_id
	return hint if reason.is_empty() else hint + "\n" + reason


func sync(state):
	actions.sync(state)
	var tool := _face_for(actions.active_id())
	for item: Command in commands.values():
		if item.toggle_mode and item.id != "bones":
			item.set_pressed_no_signal(item == tool)
	# Only the group faces are visible. Hidden items get fresh reasons
	# when their menu opens. Invocation always runs its own preflight.
	for group: Family in groups.values():
		var shown := tool if tool and tool.family == group.id else group.preferred
		if shown and group.face != shown:
			_show(group, shown)
		if shown:
			shown.tooltip_text = _describe(shown, screen.unavailable(shown.id, state))
	if tool:
		var title: String = tool.accessibility_name
		if tool == screen.bucket and screen.color_tools.stroke_bucket:
			title = screen.host.pen.stroke_caption() + L.pair(" · под курсором", " · under pointer")
		screen.mode_caption.tooltip_text = title
		screen.mode_caption.text = groups.shapes.title if tool.family == "shapes" else title.get_slice(" · ", 0).get_slice(" (", 0)


func show_view(id: String, reveal: bool):
	var first: Family
	for group: Family in groups.values():
		if not group.arrow or group.id == "shapes":
			continue
		var focus := group.view == id
		if focus and not first:
			first = group
		# A view hints at related families; it is not their active tool.
		# Keep arrows neutral and reserve the teal accent for a pressed tool.
		var foreground := group.get_theme_color("font_color", "Button")
		var tint := foreground if focus else Color(foreground, 0.72)
		group.arrow.add_theme_color_override("icon_normal_color", tint)
		group.arrow.add_theme_stylebox_override("normal", _box("view_hint" if focus else "normal"))
	if first and reveal and screen.active:
		screen.palette_scroll.ensure_control_visible(first)


func reveal(id := ""):
	if not is_instance_valid(screen) or not screen.active:
		return
	var item := _face_for(actions.active_id())
	if not item: item = _face_for(id)
	if item and item.is_visible_in_tree():
		screen.palette_scroll.ensure_control_visible(item)


func fit():
	if groups.is_empty():
		return
	var height: float = screen.palette_scroll.size.y - 2 * (groups.size() - 1)
	var cell := clampf(floorf(height / groups.size()), 26 * scale, 36 * scale)
	for item: Command in commands.values():
		item.custom_minimum_size = Vector2(36 * scale, cell)


func _mark_locked(item: Command):
	# A protected key disables re-entry. Keep the current tool identifiable
	# even when Godot draws its disabled style instead of its pressed style.
	if item.disabled and item.button_pressed and item.id != "bones":
		item.draw_rect(Rect2(0, 0, 3 * scale, item.size.y), Color("68dfc7"))


func _style(button: Button):
	var foreground := button.get_theme_color("font_color", "Button")
	button.add_theme_color_override("icon_normal_color", foreground)
	button.add_theme_color_override("icon_hover_color", foreground)
	button.add_theme_color_override("icon_disabled_color", Color(foreground, 0.37))
	button.add_theme_color_override("icon_pressed_color", Color("73eed3"))
	button.add_theme_color_override("icon_hover_pressed_color", Color("98ffea"))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _box(state))


func _box(state: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.set_content_margin_all(0)
	box.set_corner_radius_all(roundi(3 * scale))
	var foreground: Color = screen.get_theme_color("font_color", "Button")
	box.bg_color = Color(foreground, 0.075)
	match state:
		"view_hint":
			box.bg_color = Color(foreground, 0.13)
			box.border_color = Color(foreground, 0.32)
			box.border_width_right = maxi(1, roundi(scale))
		"hover":
			box.bg_color = Color(foreground, 0.15)
			box.border_color = Color(foreground, 0.46)
			box.set_border_width_all(maxi(1, roundi(scale)))
		"pressed", "hover_pressed":
			box.bg_color = Color("285366") if state == "pressed" else Color("31647a")
			box.border_color = Color("68dfc7")
			box.border_width_left = roundi(3 * scale)
		"disabled":
			box.bg_color = Color(foreground, 0.018)
			box.set_corner_radius_all(0)
	return box


# Native Godot objects and standard file commands keep their editor icons.
static func add_icon(button: Button, key: String, compact_label := false):
	var base := EditorInterface.get_base_control()
	if base.has_theme_icon(key, "EditorIcons"):
		button.icon = base.get_theme_icon(key, "EditorIcons")
		if compact_label:
			button.text = ""
