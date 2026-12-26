@tool
extends LineEdit
const L10n = preload("localization.gd")

var picker: ColorPickerButton
var apply: Callable
var original := ""

func setup(button: ColorPickerButton, title: String, commit: Callable):
	picker = button
	apply = commit
	accessibility_name = title + " HEX"
	tooltip_text = accessibility_name + L10n.pair(
		" · RRGGBB сохраняет альфа-канал, RRGGBBAA задаёт его. Enter — применить, Esc — отменить ввод.",
		" · RRGGBB keeps alpha, RRGGBBAA sets it. Enter to apply, Esc to discard input.")
	custom_minimum_size.x = 112 * EditorInterface.get_editor_scale()
	select_all_on_focus = true
	picker.color_changed.connect(func(_color): sync_color())
	text_changed.connect(_validate)
	text_submitted.connect(_submit)
	focus_exited.connect(_stage)
	sync_color()

func sync_color():
	original = "#" + picker.color.to_html(picker.color.a != 1.0).to_upper()
	text = original
	remove_theme_color_override("font_color")

func _digits(value: String) -> String:
	return value.strip_edges().trim_prefix("#")

func _validate(value: String) -> bool:
	var digits = _digits(value)
	if digits.length() in [6, 8] and Color.html_is_valid(digits):
		remove_theme_color_override("font_color")
		return true
	add_theme_color_override("font_color", get_theme_color("error_color", "Editor"))
	return false

func _stage() -> bool:
	if text == original: return true
	if not editable or picker.disabled or not _validate(text):
		sync_color()
		return false
	var digits = _digits(text)
	var color = Color.html(digits)
	if digits.length() == 6: color.a = picker.color.a
	picker.color = color
	picker.color_changed.emit(color)
	return true

func _submit(_value: String):
	if not editable or picker.disabled or not _validate(text): return
	if _stage():
		release_focus()
		apply.call()

func _gui_input(event):
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		sync_color()
		release_focus()
		accept_event()
