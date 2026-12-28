@tool
extends HSlider
# Godot's tick_count draws evenly spaced ticks. These are actual key positions.
var neutral=0.0
var marks=[]

# HSlider can keep sending local value changes after Escape or focus loss.
# Filter only the remaining events from that pointer. Each owner decides how
# to restore its source and owns the single history action on release.
signal edit_requested(next: float)
signal edit_cancelled

enum Capture { IDLE, ACTIVE, CANCELLED }
var _capture := Capture.IDLE
var _return_value := 0.0

func _init():
	drag_started.connect(_start_capture)
	drag_ended.connect(_finish_capture)
	value_changed.connect(_request_value)

func _start_capture():
	_capture = Capture.ACTIVE
	_return_value = value

func _finish_capture(_changed: bool):
	_capture = Capture.IDLE

func _request_value(next: float):
	if _capture == Capture.CANCELLED:
		set_value_no_signal(_return_value)
	else:
		edit_requested.emit(next)

func discard_drag(restored: float):
	if _capture == Capture.IDLE:
		return
	_capture = Capture.CANCELLED
	_return_value = restored
	set_value_no_signal(restored)

func _interrupt():
	if _capture == Capture.ACTIVE:
		discard_drag(_return_value)
		edit_cancelled.emit()

func _notification(what: int):
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_interrupt()

func _gui_input(event: InputEvent):
	if _capture != Capture.ACTIVE:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
			_interrupt()
			accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_interrupt()
		accept_event()
	elif event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_interrupt()

static func limits(control,low,high,increment):
	if control.min_value==low and control.max_value==high and control.step==increment:return
	# Range can emit value_changed when changing bounds, even during a UI refresh.
	var blocked=control.is_blocking_signals()
	control.set_block_signals(true)
	control.step=increment
	control.max_value=maxf(control.max_value,high)
	control.min_value=low
	control.max_value=high
	control.set_block_signals(blocked)

func configure(control):
	limits(self,control.domain[0],control.domain[2],control.increment())

func set_marks(keys,rest=0.0):
	if marks==keys and neutral==rest:return
	neutral=rest
	marks=keys.duplicate()
	queue_redraw()

func mark_ratio(x):
	return inverse_lerp(min_value,max_value,float(x))

func _draw():
	if max_value<=min_value:return
	var sc=EditorInterface.get_editor_scale()
	var inset=0.0
	if not get_theme_constant("center_grabber","HSlider"):
		inset=get_theme_icon("grabber","HSlider").get_width()*0.5
	for x in marks:
		if x<min_value or x>max_value:continue
		var t=mark_ratio(x)
		var px=lerpf(inset,size.x-inset,1.0-t if is_layout_rtl() else t)
		var rest=is_equal_approx(x,neutral)
		var color=Color("69dfc4") if rest else Color("ffbc80")
		var top=size.y*0.5+3*sc
		draw_line(Vector2(px,top),Vector2(px,top+(5 if rest else 3)*sc),color,2*sc)
