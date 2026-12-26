@tool
extends HSlider
# Godot's tick_count draws evenly spaced ticks. These are actual key positions.
var neutral=0.0
var marks=[]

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
