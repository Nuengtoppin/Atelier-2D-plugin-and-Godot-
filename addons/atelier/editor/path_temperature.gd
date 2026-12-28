@tool
extends HBoxContainer
## One control, shared by Soft path and the three scalar temperature channels.
## The HSlider owns a transient preview. Release writes one effects change.
const L=preload("localization.gd")
const Heat=preload("../runtime/line_heat.gd")

signal cancel_requested

var heading: Label
var whole=Button.new()
var cold=Button.new()
var hot=Button.new()
var slider=HSlider.new()
var number=Label.new()
var channel=""
var direct=false
var sliding=false
var aborted=false

func setup(ui,soft=false):
	direct=soft
	if direct:
		heading = Label.new()
		heading.text = L.pair("Температура", "Temperature")
		add_child(heading)
	whole.text=L.pair("Весь контур","Whole path")
	whole.toggle_mode=true
	whole.tooltip_text=L.pair("Одно значение для выбранного контура. Отключите, чтобы вернуть раскраску. Крепления сохраняются.","Set one value for this path. Switch off to restore painted values. Pins stay in place.")
	add_child(whole)
	whole.pressed.connect(func():
		if direct and ui.writable() and not whole.button_pressed and not Heat.get_map(ui.art,ui.shape,"physics"):
			ui.soft.open_brush(ui,1 if ui.soft.cold.button_pressed else 0)
			ui.refresh()
			return
		ui.heat.set_level(ui,self,slider.value,whole.button_pressed,true))
	var dark=EditorInterface.get_base_control().get_theme_color("font_color","Button").get_luminance()>0.5
	cold.add_theme_color_override("font_color",Color("94beff" if dark else "174b90"))
	hot.add_theme_color_override("font_color",Color("ffba8d" if dark else "8a3600"))
	cold.pressed.connect(func():ui.heat.set_level(ui,self,0,true))
	hot.pressed.connect(func():ui.heat.set_level(ui,self,100,true))
	slider.custom_minimum_size.x=112*EditorInterface.get_editor_scale()
	slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	slider.scrollable=false
	slider.step=1
	slider.max_value=100
	number.custom_minimum_size.x=44*EditorInterface.get_editor_scale()
	number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for c in [cold,slider,hot,number]:add_child(c)
	slider.drag_started.connect(func():
		sliding=true
		aborted=not ui.heat.start_level(ui,self)
		set_process_input(not aborted))
	slider.value_changed.connect(func(v):
		if sliding:
			if aborted:sync(ui,channel,whole.disabled)
			else:ui.heat.preview_level(ui,self,v)
		else:ui.heat.set_level(ui,self,v,true))
	slider.drag_ended.connect(func(changed):
		set_process_input(false)
		sliding=false
		if not aborted:ui.heat.finish_level(ui,self,changed)
		aborted=false)
	slider.focus_exited.connect(func():
		if sliding and not aborted:ui.heat.cancel(ui))
	visibility_changed.connect(func():
		if sliding and not is_visible_in_tree():ui.heat.cancel(ui))
	cancel_requested.connect(func():ui.heat.cancel(ui))
	set_process_input(false)

func _notification(what):
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and sliding and not aborted:cancel_requested.emit()

func _input(e):
	if not sliding or aborted:return
	if e is InputEventKey and e.pressed and (e.keycode==KEY_ESCAPE or (e.is_command_or_control_pressed() and e.keycode in [KEY_Z,KEY_Y])):
		cancel_requested.emit()
		get_viewport().set_input_as_handled()

func show_number(v):
	number.text="%d%%"%roundi(v)
	slider.set_value_no_signal(v)

func sync(ui,key,blocked):
	channel=key
	visible=channel!="bones"
	if not visible:
		whole.set_pressed_no_signal(false)
		return
	var physics=channel=="physics"
	var m=Heat.get_map(ui.art,ui.shape,key) if ui.ready() else {}
	var active=m.get("whole_path",false)
	# Starting from a plain soft path, its existing default is a constant 50%.
	# Opening the tools never creates a map or changes a legacy seam profile.
	var plain=direct and not m and not ui.has_slide() and ui.ready()
	whole.set_pressed_no_signal(active or plain)
	whole.disabled=blocked
	cold.text=L.pair("Холод","Cold") if physics else "0%"
	hot.text=L.pair("Тепло","Hot") if physics else "100%"
	slider.tooltip_text=L.pair("Температура всего контура. Холод уменьшает подвижность, тепло увеличивает.","Temperature across this path. Cold reduces mobility, hot increases it.") if physics else L.pair("Влияние по всей длине, с учётом шва и креплений.","Influence along the path, respecting the seam and pins.")
	cold.tooltip_text=slider.tooltip_text
	hot.tooltip_text=slider.tooltip_text
	cold.disabled=blocked
	hot.disabled=blocked
	slider.editable=not blocked
	for c in [cold,slider,number,hot]:c.visible=active or plain
	if sliding and not aborted:return
	var v=m.get("path_value",1.0 if key=="warp" else 0.5)
	show_number(100*v)
