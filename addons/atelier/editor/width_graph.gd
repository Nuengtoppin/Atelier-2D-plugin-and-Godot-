@tool
extends Control

const Profile=preload("../runtime/ink_profile.gd")
const Left=Color("74e2c6")
const Right=Color("ffb278")
const Alpha=Color("a7c7ff")
var shape
var selected=""
signal requested(x:float)

func _gui_input(e):
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and shape:
		requested.emit(clampf((e.position.x-6)/maxf(1,size.x-12),0.0,1.0))
		accept_event()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("17202b"))
	if not shape:return
	var profile=Profile.prepare(shape)
	var w=size.x-12
	var h=size.y-12
	var y=size.y*0.5
	var max_level=1.5
	var pins=Profile.pins(shape,profile.source)
	for pin in pins:max_level=maxf(max_level,maxf(pin.left,pin.right))
	var a=PackedVector2Array()
	var b=PackedVector2Array()
	var alpha=PackedVector2Array()
	for i in 97:
		var u=i/96.0
		var t=Profile.at_arc(profile.source,u*profile.source[-1])
		var sample=Profile.sample(profile,t)
		var x=6+w*u
		a.append(Vector2(x,y-sample.x*h/(max_level*2)))
		b.append(Vector2(x,y+sample.y*h/(max_level*2)))
		alpha.append(Vector2(x,6+h*(1-sample.z)))
	draw_line(Vector2(6,y),Vector2(w+6,y),Color("5c6873"),1)
	for i in range(1,4):
		var x=6+w*i*0.25
		draw_line(Vector2(x,6),Vector2(x,h+6),Color("324454"),1)
	for i in a.size():
		if i%2==0:draw_line(a[i],b[i],Color("4aabbc40"),1.5)
	draw_polyline(a,Left,1.8,true)
	draw_polyline(b,Right,1.8,true)
	draw_polyline(alpha,Alpha,1.2,true)
	for pin in pins:
		var d=Profile.arc(profile.source,Profile.position(shape,pin))
		var x=6+w*d/profile.source[-1]
		var accent=Color.WHITE if pin.id==selected else Color("8ba3ad")
		draw_line(Vector2(x,4),Vector2(x,size.y-4),Color(accent,0.65),1.0)
		draw_circle(Vector2(x,y),4.0,accent,true,-1,true)
