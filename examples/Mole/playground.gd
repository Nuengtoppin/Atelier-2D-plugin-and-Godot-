extends Node2D
const L10n = preload("res://addons/atelier/runtime/localization.gd")
# Gameplay only. No path to a bone or to an individual drawing.
@onready var left=$Left
@onready var right=$Right
const MINT=Color("69e5ca")
const BLUE=Color("88b9fa")
const WHITE=Color("ecf2fa")
const GREY=Color("a5b7cd")
var clock=0.0
var next_blink=2.2
var running=true
var cursor=false
var lamp
var tilt
var report
var serial=0
var report_until=0.0

func box(color,radius):
	var s=StyleBoxFlat.new()
	s.bg_color=color
	s.set_corner_radius_all(radius)
	return s

func _draw():
	draw_rect(Rect2(0,0,960,640),Color("101825"))
	for x in [26,490]:
		draw_style_box(box(Color("1a293c"),18),Rect2(x,96,444,480))
		draw_line(Vector2(x+22,438),Vector2(x+422,438),Color("32465e"),1)
	draw_line(Vector2(30,592),Vector2(930,592),Color("32465e"),1)

func label_at(x,y,w,h,txt,col,sz):
	var l=Label.new()
	l.position=Vector2(x,y)
	l.size=Vector2(w,h)
	l.text=txt
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",col)
	add_child(l)
	return l

func button_at(x,y,w,text,fn):
	var b=Button.new()
	b.text=text
	b.size=Vector2(w,36)
	b.position=Vector2(x,y)
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal",box(Color("2a425c"),8))
	b.add_theme_stylebox_override("hover",box(Color("3a5575"),8))
	b.add_theme_stylebox_override("pressed",box(Color("287871"),8))
	b.pressed.connect(fn)
	add_child(b)
	return b

func slider(y,txt,id,value):
	var data=left.controls()[id]
	label_at(48,y,93,26,txt,GREY,15)
	var meter=label_at(389,y,74,26,"",MINT,15)
	var s=HSlider.new()
	s.position=Vector2(139,y+2)
	s.size=Vector2(232,22)
	s.min_value=data.lo
	s.max_value=data.hi
	s.step=0.1
	s.focus_mode=Control.FOCUS_NONE
	add_child(s)
	s.value_changed.connect(func(v):
		left.set_parameter(id,v)
		meter.text=("%.1f"%v)+("°" if id=="tilt" else "%"))
	s.value=value
	return s

func blink():
	left.play_action("blink",1.0,false)
	report.text=L10n.pair("Left   /   blink   ·   пуск", "Left   /   blink   ·   started")
	report_until=clock+1

func _ready():
	label_at(30,15,650,40,L10n.pair("Atelier   /   Слепой крот", "Atelier   /   The Blind Mole"),WHITE,29)
	label_at(32,54,820,26,L10n.pair("Одна сцена  ·  два независимых экземпляра", "One scene  ·  two independent instances"),GREY,17)
	label_at(48,109,400,29,L10n.pair("01    Ручное управление", "01    Manual control"),MINT,19)
	label_at(512,109,400,29,L10n.pair("02    Управление из кода", "02    Script control"),BLUE,19)
	tilt=slider(449,L10n.pair("Наклон", "Tilt"),"tilt",-5.5)
	lamp=slider(481,L10n.pair("Фонарь", "Lamp"),"lamp",65)
	button_at(48,522,187,L10n.pair("Моргнуть", "Blink"),blink)
	var follow=button_at(246,522,200,L10n.pair("За курсором", "Follow cursor"),func():cursor=not cursor)
	follow.toggle_mode=true
	label_at(512,449,370,26,L10n.pair("Наклон и свет задаёт игровой скрипт.", "The game script controls tilt and light."),GREY,16)
	label_at(512,481,370,26,L10n.pair("Моргание запускается каждые 2,2 с.", "Blink triggers every 2.2 s."),GREY,16)
	var pause=button_at(512,522,182,L10n.pair("Пауза", "Pause"),toggle)
	pause.name="PauseRight"
	button_at(706,522,190,L10n.pair("Один цикл", "One cycle"),func():right.play_action("blink"))
	report=label_at(32,598,545,32,L10n.pair("Пробел   /   моргнуть левым кротом", "Space   /   make the left mole blink"),GREY,15)
	label_at(720,598,230,32,L10n.pair("Godot   ·   игровой запуск", "Godot   ·   game running"),GREY,15)
	left.action_finished.connect(func(id):
		report.text="Left   /   "+id+L10n.pair("   ·   завершено", "   ·   complete")
		report_until=clock+1.4)
	if "--game-capture" in OS.get_cmdline_user_args():capture()

func toggle():
	running=not running
	$PauseRight.text=L10n.pair("Пауза", "Pause") if running else L10n.pair("Продолжить", "Resume")
	if not running:right.release_parameter("blink")

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_SPACE:blink()

func _process(dt):
	if cursor:tilt.value=remap(clampf(get_local_mouse_position().x,40,460),40,460,-9,6)
	if not running:return
	clock+=dt
	if clock>report_until:report.text=L10n.pair("Пробел   /   моргнуть левым кротом", "Space   /   make the left mole blink")
	right.set_parameter("tilt",-1.5+7.5*sin(2.2*clock))
	right.set_parameter("lamp",50-50*sin(2.2*clock))
	if clock>=next_blink:
		next_blink+=2.2
		right.play_action("blink")

func capture():
	await get_tree().create_timer(0.45).timeout
	blink()
	await get_tree().create_timer(0.16).timeout
	await RenderingServer.frame_post_draw
	var img=get_viewport().get_texture().get_image()
	print("PLAYGROUND ",img.save_png("user://Atelier-Playground.png")," ",OS.get_user_data_dir())
	get_tree().quit()
