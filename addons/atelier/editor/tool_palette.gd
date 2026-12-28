@tool
extends RefCounted
## Presentation only. EditScreen owns button identity, state and tool selection.

const L10n = preload("localization.gd")
const ICONS = {
	"pick": "ToolSelect",
	"marquee": "ToolRectSelect",
	"lasso": "ToolSelect",
	"frame": "ToolScale",
	"nodes": "Curve2D",
	"pen": "CurvePoint",
	"chain": "Bone2D",
	"joint": "Bone2D",
	"bind": "Skeleton2D",
	"pose": "ToolRotate",
	"warp": "Grid",
	"weights": "Polygon2D",
	"fx": "Curve2D",
	"joins": "LinkButton",
	"patch": "TextureRect",
	"surface": "MeshInstance2D",
	"keys": "Key",
	"group_keys": "AnimationTrackGroup",
	"motors": "AnimationPlayer",
	"clips": "Animation",
	"xy": "CurveTexture",
	"line": "Curve2D",
	"outline": "Curve2D",
	"form": "Polygon2D",
	"rectangle": "RectangleShape2D",
	"ellipse": "CircleShape2D"
}
# The native editor theme supplies conventional selection and action icons.
# Small original line glyphs distinguish the authoring tools with no reliable
# one-to-one Godot icon; all colors and sizes are resolved from the theme.
const TOOL_GLYPHS = {
	"pick":"M4 3L20 12L13 13L10 20Z",
	"marquee":"M3 8V4H8M16 4H21V8M21 16V20H16M8 20H3V16M3 11V13M21 11V13M11 4H13M11 20H13",
	"lasso":"M8 17C-1 15 2 4 12 4C24 4 24 16 13 17C4 19 5 13 9 14C13 15 13 20 6 22",
	"frame":"M5 7V17M7 19H17M19 17V7M17 5H7M3 3H7V7H3ZM17 3H21V7H17ZM17 17H21V21H17ZM3 17H7V21H3ZM9 12H15M12 9V15",
	"zoom":"M16 16L22 22M10 3A7 7 0 1 0 10 17A7 7 0 1 0 10 3M7 10H13M10 7V13",
	"width":"M3 19C8 11 15 13 21 5M3 5H21M6 3H3V8M18 3H21V8M12 5V19M9 19L12 22L15 19",
	"fit":"M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15M7 8H17V16H7Z",
	"dropper":"M15 5L18 2Q23 1 22 6L19 9M12 4L20 12M14 6L4 16L3 21L8 20L18 10",
	"bucket":"M4 3L13 12M3 13L13 3L21 11L11 21ZM5 11H20M20 15Q16 21 20 21Q24 21 20 15Z",
	"nodes":"M3 19C3 9 10 5 21 5 M3 19L10 19 M14 5L21 5 M2 17H5V21H2Z M19 3H23V7H19Z",
	"pen":"M5 19L7 12L17 2L22 7L12 17Z M7 12L12 17 M4 22L5 19",
	"line":"M3 20C6 3 12 3 21 12 M2 18H5V22H2Z M19 10H23V14H19Z",
	"outline":"M12 3L22 11L13 22L2 13Z",
	"form":"M4 20L4 7L12 3L21 9L18 21Z M8 18L18 8 M5 14L15 4 M13 20L20 13",
	"pencil":"M3 21L4 16L17 3Q18 2 19 3L21 5Q22 6 21 7L8 20ZM14 6L18 10M4 16L8 20",
	"erase_path":"M3 14L14 3L22 11L12 21H10ZM8 9L16 17M11 21H22",
	"rectangle":"M3 5H21V19H3Z",
	"ellipse":"M12 4C24 4 24 20 12 20C0 20 0 4 12 4Z",
	"fill":"M3 21L21 3M5 14Q5 10 12 2L15 6M18 10Q23 21 12 21Q9 21 8 19",
	"chain":"M3 20L9 12L16 11L21 4 M3 17V23 M6 20H1 M9 9V15 M12 12H6 M16 8V14 M19 11H13 M21 1V7 M18 4H24",
	"joint":"M3 20L12 12L21 4 M12 8C17 8 17 16 12 16C7 16 7 8 12 8Z M7 3L3 3L3 7 M17 21H21V17",
	"bind":"M2 5H10V19H2Z M14 5L22 12L14 19Z M7 12H17",
	"pose":"M4 20L12 12L21 12 M4 9C4 3 14 2 19 6 M14 7L19 6L18 1",
	"weights":"M3 3H21L12 21Z M3 3L12 12L21 3 M12 12V21 M6 7L18 7",
	"fx":"M4 5H20 M4 12H20 M4 19H20 M8 2V8 M16 9V15 M10 16V22",
	"joins":"M2 6H11L11 18H2Z M13 9H22V15H13Z M8 12H16 M10 9L13 12L10 15",
	"patch":"M3 4H20V20H3Z M3 4L20 20 M7 4L20 17 M3 8L15 20 M15 4V8H20",
	"surface":"M3 18L12 3L21 18Z M3 18L12 12L21 18 M12 3V12 M12 12V18",
	"keys":"M12 3L21 12L12 21L3 12Z M12 8V16",
	"group_keys":"M7 3L13 9L7 15L1 9Z M17 9L23 15L17 21L11 15Z",
	"motors":"M3 12C3 2 12 2 12 12C12 22 21 22 21 12C21 2 12 2 12 12C12 22 3 22 3 12Z",
	"clips":"M3 6H21V18H3Z M8 6V18 M16 6V18 M11 9L15 12L11 15Z",
	"xy":"M4 4H20V20H4Z M12 4V20 M4 12H20 M14 8H18V12H14Z",
}

static func _describe(button: Button, id: String):
	match id:
		"pick": button.tooltip_text = L10n.pair("Выбор · щёлкните по рисунку (Alt+V)","Select · click artwork (Alt+V)")
		"frame": button.tooltip_text = L10n.pair("Трансформация · двигайте, поворачивайте или меняйте размер выделенного (Alt+G)","Transform · move, rotate or resize selection (Alt+G)")
		"marquee": button.tooltip_text = L10n.pair("Рамка выбора · обведите нужные рисунки (Alt+R)","Box select · drag around artwork (Alt+R)")
		"pen": button.tooltip_text = L10n.pair("Перо · щёлкните для точки, тяните для изгиба","Pen · click to place a point, drag to curve")
		"joins": button.tooltip_text = L10n.pair("Швы · соедините концы и участки контуров","Stitches · connect path ends and spans")
		"fx": button.tooltip_text = L10n.pair("Воздействия · мягкий контур, швы и температура","Influences · soft path, seams and temperature")
		"weights": button.tooltip_text = L10n.pair("Сетка и веса · вершины и влияние костей","Mesh and weights · vertices and bone influence")
		"patch": button.tooltip_text = L10n.pair("Автопатч · один рисунок закрывает другой","AutoPatch · mask a drawing with another")
		"surface": button.tooltip_text = L10n.pair("Поверхность · высота, рельеф и привязка декора","Surface · height, relief and attached art")
		"pose": button.tooltip_text = L10n.pair("Проба позы · перетащите готовую кость","Test pose · drag an existing bone")
		"chain": button.tooltip_text = L10n.pair("Новая цепочка · создайте кости щелчками","New chain · click to create bones")

static func fit(tools: GridContainer, scroll: ScrollContainer):
	# Keep hit areas reachable above the timeline, with keyboard scrolling
	# available when even the compact grid does not fit.
	var scale := EditorInterface.get_editor_scale()
	var short := scroll.size.y < 180 * scale and scale > 1.2
	tools.columns = 3 if short else 2
	var rows := 6 if short else 8
	var height := clampf(floorf((scroll.size.y - 2 * (rows - 1)) / rows), 22 * scale, 34 * scale)
	for control in tools.get_children():
		if control is Button and control.visible:
			control.custom_minimum_size = Vector2((26 if short else 36) * scale, height)

static func compact(button: Button, id: String, persistent: bool, native_icon: String, warp_icon: Texture2D):
	var scale := EditorInterface.get_editor_scale()
	button.accessibility_name = button.text
	_describe(button, id)
	button.accessibility_description = button.tooltip_text
	button.custom_minimum_size = Vector2(36 if persistent else 38, 34) * scale
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	_style(button, persistent, scale)
	if id in ["bind", "joins", "motors"]:
		var row := button.get_parent()
		row.move_child(button, row.get_child_count() - 1)
		var separator := VSeparator.new()
		row.add_child(separator)
		row.move_child(separator, button.get_index())
	_set_icon(button, id, native_icon, warp_icon, scale * 0.9 if persistent else scale)
	# Keep a meaningful label if the selected theme has no icon.
	if button.icon:
		button.text = ""

static func _style(button: Button, persistent: bool, scale: float):
	button.add_theme_color_override("icon_pressed_color", Color("73eed3"))
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color("285366")
	selected.border_color = Color("68dfc7")
	selected.border_width_left = 3
	selected.set_corner_radius_all(4)
	button.add_theme_stylebox_override("pressed", selected)
	if persistent:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var box: StyleBox = button.get_theme_stylebox(state).duplicate()
			box.content_margin_left = 2 * scale
			box.content_margin_right = 2 * scale
			box.content_margin_top = scale
			box.content_margin_bottom = scale
			button.add_theme_stylebox_override(state, box)

static func _set_icon(button: Button, id: String, native_icon: String, warp_icon: Texture2D, scale: float):
	var color := button.get_theme_color("font_color", "Button")
	if id == "frame":
		button.icon = preload("tabler_icons.gd").icon("transform_point", 21, color, scale)
		if button.icon:
			button.set_meta("atelier_icon_source", "tabler/transform-point")
	elif id == "warp":
		button.icon = warp_icon
	elif TOOL_GLYPHS.has(id):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="21" height="21" viewBox="0 0 24 24"><path d="%s" stroke="#%s" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>' % [TOOL_GLYPHS[id], color.to_html(false)]
		var image := Image.new()
		if image.load_svg_from_string(svg, scale) == OK:
			button.icon = ImageTexture.create_from_image(image)
	else:
		add_icon(button, native_icon)

static func add_icon(button: Button, key: String, compact_label := false):
	var base := EditorInterface.get_base_control()
	if base.has_theme_icon(key, "EditorIcons"):
		button.icon = base.get_theme_icon(key, "EditorIcons")
		if compact_label:
			button.text = ""
