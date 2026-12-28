@tool
extends RefCounted

## Godot 4.7 uses the translated caption to size its title bar. At the
## window minimum the Russian caption can push the Inspector off screen.
## Only compact Atelier's own button. Godot selects screens by button.text,
## so keep the original string, icon, shortcut and click handler intact.
const STYLES := [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]
var button: Button
var bar: Control
var window: Window
var base: Control
var full_width := 0.0
var compact_width := -1
var tooltip := ""


func attach(screen: Control):
	if not is_instance_valid(screen) or not screen.is_inside_tree():
		return
	base = EditorInterface.get_base_control()
	var tabs := base.find_child("EditorMainScreenButtons", true, false)
	if not tabs or tabs.get_parent().get_class() != "EditorTitleBar":
		return
	var tab := tabs.get_node_or_null("Edit") as Button
	if not tab or not tab.icon or tab.text != "Edit" or tab.icon != base.get_theme_icon("Curve2D", "EditorIcons"):
		return
	# Leave customized buttons and other editor layouts alone.
	if tab.clip_text or tab.has_theme_constant_override("h_separation"):
		return
	if tab.has_theme_constant_override("icon_max_width"):
		return
	for key in STYLES:
		if tab.has_theme_stylebox_override(key):
			return
	button = tab
	bar = tabs.get_parent()
	window = screen.get_window()
	tooltip = button.tooltip_text
	window.size_changed.connect(fit, CONNECT_DEFERRED)
	bar.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	base.theme_changed.connect(restore)
	screen.tree_exiting.connect(close, CONNECT_ONE_SHOT)
	fit()


func fit():
	if not is_instance_valid(button) or not button.icon:
		return
	if not is_instance_valid(bar) or not is_instance_valid(window):
		return
	var width := button.get_combined_minimum_size().x
	var rest := bar.get_combined_minimum_size().x - width
	var available := window.size.x - rest - bar.global_position.x
	if compact_width < 0:
		full_width = width
	if full_width <= available:
		restore()
		return
	var icon_width := button.icon.get_width()
	var padding := clampi(floori((available - icon_width) * 0.5), 1, ceili(icon_width * 0.5))
	# At the smallest 1024 px layout even the icon can be four pixels
	# wider than the remaining space. Keep the original texture.
	var limit := clampi(floori(available) - padding * 2, ceili(icon_width * 0.75), icon_width)
	if compact_width == padding * 2 + limit:
		return
	compact_width = padding * 2 + limit
	button.clip_text = true
	button.tooltip_text = tooltip if tooltip else "Atelier · " + button.tr(button.text)
	button.add_theme_constant_override("h_separation", 0)
	button.add_theme_constant_override("icon_max_width", limit)
	for key in STYLES:
		var style := button.get_theme_stylebox(key).duplicate() as StyleBox
		style.content_margin_left = padding
		style.content_margin_right = padding
		button.add_theme_stylebox_override(key, style)


func restore():
	if compact_width < 0 or not is_instance_valid(button):
		return
	compact_width = -1
	button.clip_text = false
	button.tooltip_text = tooltip
	button.remove_theme_constant_override("h_separation")
	button.remove_theme_constant_override("icon_max_width")
	for key in STYLES:
		button.remove_theme_stylebox_override(key)


func close():
	restore()
	if is_instance_valid(window):
		window.size_changed.disconnect(fit)
	if is_instance_valid(bar):
		bar.minimum_size_changed.disconnect(fit)
	if is_instance_valid(base):
		base.theme_changed.disconnect(restore)
	button = null
