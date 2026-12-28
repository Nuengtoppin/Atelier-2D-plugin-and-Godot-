extends Node2D
## Two instances of the same Live template. The controls address Left only.
const L=preload("res://addons/atelier/runtime/localization.gd")
const SIZE=Vector2(960,640)
const PAPER=Color("f2f4ef")
const INK=Color("153935")
const DIM=Color("516b65")
const LIME=Color("c7f695")
const PALE=Color("dfede6")
@onready var left=$Left
@onready var right=$Right
var x_axis:String
var y_axis:String
var displayed=Vector2.ZERO
@onready var horizontal := HSlider.new()
@onready var vertical := HSlider.new()
@onready var play := Button.new()
@onready var repeat := Button.new()
@onready var reset := Button.new()

func _ready():
	var axes=left.get_node("Figure").get_meta("atelier_xy_controls").values()[0]
	x_axis=axes.x
	y_axis=axes.y
	make_button(play,L.pair("Запустить surge","Play surge"),Rect2(58,433,288,46),true)
	make_button(repeat,L.pair("По кругу","Loop"),Rect2(58,492,140,41))
	make_button(reset,L.pair("Сброс","Reset"),Rect2(206,492,140,41))
	repeat.toggle_mode=true
	play.pressed.connect(start)
	reset.pressed.connect(clear)
	repeat.toggled.connect(func(_value):
		if left.get_parameter("surge")!=null:start())
	make_axis(horizontal,442)
	make_axis(vertical,506)
	get_viewport().size_changed.connect(fit)
	fit()
	sync_controls()

func fit():
	var viewport=get_viewport_rect().size
	scale=Vector2.ONE*minf(viewport.x/SIZE.x,viewport.y/SIZE.y)
	position=((viewport-SIZE*scale)*0.5).round()

func box(color:Color,radius:int=10)->StyleBoxFlat:
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	return style

func make_button(button:Button,caption:String,area:Rect2,primary=false):
	button.text=caption
	button.position=area.position
	button.size=area.size
	button.add_theme_font_size_override("font_size",17)
	button.add_theme_stylebox_override("normal",box(LIME if primary else Color("315852")))
	button.add_theme_stylebox_override("hover",box(Color("ddffb7") if primary else Color("41736b")))
	button.add_theme_stylebox_override("pressed",box(Color("9be6c5")))
	for state in ["font_color","font_hover_color","font_focus_color"]:
		button.add_theme_color_override(state,INK if primary else Color.WHITE)
	button.add_theme_color_override("font_pressed_color",INK)
	button.add_theme_color_override("font_hover_pressed_color",INK)
	add_child(button)

func make_axis(slider:HSlider,y:int):
	slider.position=Vector2(581,y)
	slider.size=Vector2(240,28)
	slider.max_value=100
	slider.step=1
	slider.value_changed.connect(adjust)
	add_child(slider)

func start():
	left.release_parameter(x_axis)
	left.release_parameter(y_axis)
	left.play_action("surge",1.0,repeat.button_pressed)
	sync_controls()

func adjust(_value):
	# A handoff keeps the other displayed coordinate, including mid-clip.
	var x=horizontal.value
	var y=vertical.value
	left.release_parameter("surge")
	left.set_parameter(x_axis,x)
	left.set_parameter(y_axis,y)
	sync_controls()

func clear():
	left.release_parameter("surge")
	left.release_parameter(x_axis)
	left.release_parameter(y_axis)
	repeat.button_pressed=false
	sync_controls()

func sync_controls():
	displayed=Vector2(left.get_parameter(x_axis),left.get_parameter(y_axis))
	horizontal.set_value_no_signal(displayed.x)
	vertical.set_value_no_signal(displayed.y)
	queue_redraw()

func _process(_delta):
	if displayed!=Vector2(left.get_parameter(x_axis),left.get_parameter(y_axis)):
		sync_controls()

func label(text:String,x:int,y:int,size:int,color:Color=INK):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,SIZE),PAPER)
	label("Wave",34,63,38)
	label(L.pair("Одна фигура · два экземпляра","One figure · two instances"),171,60,21,DIM)
	label("Tide   /   2 s   /   24 fps",725,59,17,DIM)
	for i in 2:
		var x=32+i*456
		var art=[left,right][i].get_node("Figure/Wave")
		var s=art.styled_shape(art.document.shapes[0])
		draw_style_box(box(Color.WHITE,17),Rect2(x,99,440,261))
		draw_circle(Vector2(x+29,135),6,Color("008b90") if i==0 else Color("82968e"))
		label(L.pair("A   Управление","A   Interactive") if i==0 else L.pair("B   Исходная форма","B   At rest"),x+46,142,19)
		draw_line(Vector2(x+24,302),Vector2(x+416,302),Color("dee7e2"),1)
		label(L.pair("Толщина","Width")+"  %.1f"%s.width,x+25,337,16,DIM)
		label(L.pair("Альфа","Alpha")+"  %d %%"%roundi(s.stroke.a*100),x+294,337,16,DIM)
	draw_style_box(box(INK,17),Rect2(32,377,896,184))
	label(L.pair("Действие","Action"),58,413,17,PALE)
	label(L.pair("Параметры","Parameter values"),400,413,17,PALE)
	label(L.pair("X   Форма","X   Shape"),400,462,17,Color.WHITE)
	label(L.pair("Y   Штрих","Y   Stroke"),400,526,17,Color.WHITE)
	label(str(int(horizontal.value)),850,462,20,LIME)
	label(str(int(vertical.value)),850,526,20,LIME)
	label(L.pair("Потяни ползунок, чтобы перейти от клипа к ручному управлению.","Move a slider to take over from the clip."),34,605,17,DIM)
