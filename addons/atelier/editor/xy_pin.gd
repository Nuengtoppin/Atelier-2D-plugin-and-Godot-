@tool
extends Control

# Screen-space controller. Only the title can move the card. The field never
# edits samples or topology, including when double-clicking a recorded pose.
signal started
signal finished
signal cancelled
signal moved
signal changed(point)
signal expand
signal unpin

const L10n=preload("localization.gd")
const Pad=preload("xy_pad.gd")
const Field=Pad.Field
const MINT=Color("69dfc4")
const DIM=Color("acbed1")
const GOLD=Color("ffbc80")
const CARD=Vector2(136,162)
var sc=1.0
var embedded=false
var pair=false
var increments=Vector2.ONE
var title=""
var field={}
var points=[]
var point=Vector2.ZERO
var square=Rect2()
var close_rect=Rect2()
var drag=""
var grip=Vector2.ZERO
var over_close=false
var editable=true
var panel=panel_style(1.0)
var well=StyleBoxFlat.new()

static func panel_style(factor):
	var style=StyleBoxFlat.new()
	style.bg_color=Color("202b39f9")
	style.border_color=Color("46596d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(roundi(8*factor))
	style.shadow_color=Color("00000048")
	style.shadow_size=roundi(5*factor)
	return style

func _init():
	name="PinnedXY"
	mouse_filter=MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events=false
	well.bg_color=Color("121c29")
	well.border_color=Color("394d61")
	well.set_border_width_all(1)
	mouse_exited.connect(func():
		over_close=false
		queue_redraw())
	visibility_changed.connect(func():
		if not is_visible_in_tree():abort_drag())

func abort_drag():
	var was_point=drag=="point"
	drag=""
	if was_point:cancelled.emit()

func embed(factor):
	embedded=true
	sc=factor
	custom_minimum_size=Vector2.ONE*106*sc
	size_flags_horizontal=SIZE_SHRINK_BEGIN
	size_flags_vertical=SIZE_SHRINK_CENTER
	square=Rect2(Vector2.ONE*9*sc,Vector2.ONE*88*sc)

func arrange(canvas,scale_factor,saved,obstacles):
	# A short canvas shrinks the pad before it starts covering the drawing.
	var factor=minf(scale_factor,maxf(0.8*scale_factor,minf(canvas.x/390,canvas.y/430)))
	sc=minf(factor,minf((canvas.x-8)/CARD.x,(canvas.y-8)/CARD.y))
	if sc<0.58:return false
	size=(CARD*sc).round()
	square=Rect2(Vector2(15,28)*sc,Vector2.ONE*106*sc)
	close_rect=Rect2(Vector2(111,1)*sc,Vector2(24,23)*sc)
	var limit=(canvas-size).max(Vector2.ZERO).floor()
	if drag=="window":
		position=position.clamp(Vector2.ZERO,limit)
		return true
	var inset=Vector2.ONE*roundf(12*scale_factor)
	var preferred=saved*scale_factor if saved is Vector2 else inset
	preferred=preferred.round().clamp(Vector2.ZERO,limit)
	var gap=ceilf(8*sc)
	var blocked=[]
	for rect in obstacles:blocked.append(rect.grow(gap))
	if vacant(preferred,blocked):
		position=preferred
		return true
	# Try the edges of occupied cards in both directions. Keep authored
	# positions on resize, and prefer the nearest available slot on screen.
	var xs=[preferred.x,0.0,limit.x]
	var ys=[preferred.y,0.0,limit.y]
	for rect in blocked:
		xs.append(ceilf(rect.end.x))
		xs.append(floorf(rect.position.x-size.x))
		ys.append(ceilf(rect.end.y))
		ys.append(floorf(rect.position.y-size.y))
	var best=INF
	for x in xs:
		if x<0 or x>limit.x:continue
		for y in ys:
			if y<0 or y>limit.y:continue
			var at=Vector2(x,y)
			var score=at.distance_squared_to(preferred)
			if score<best and vacant(at,blocked):
				position=at
				best=score
	return best<INF

func vacant(at,blocked):
	var box=Rect2(at,size)
	for rect in blocked:
		if rect.intersects(box):return false
	return true

func show_field(id,axes,marks,current,enabled):
	var p=Field.clamp_point(axes,current)
	if title!=id or field.get("axes")!=axes:
		queue_redraw()
		abort_drag()
		title=id
		field={"axes":axes.duplicate()}
	if points!=marks or point!=p or editable!=enabled or not visible:queue_redraw()
	points=marks
	point=p
	editable=enabled
	if not editable and drag=="point":abort_drag()
	show()

func screen(p):
	var q=Field.XY.normalize(field,p.x,p.y)
	return square.position+(q+Vector2.ONE)*square.size/2

func seek(at,snap=false):
	var q=((at-square.position)*2/square.size-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)
	var dest=Field.to_units(field,q).snapped(increments) if pair else Pad.point_for(field,q)
	if snap:
		var distance=5*sc
		for pose in points:
			var d=screen(pose).distance_to(at)
			if d<distance:
				distance=d
				dest=pose
	changed.emit(Field.clamp_point(field.axes,dest))

func _gui_input(e):
	if not e is InputEventMouse:return
	accept_event()
	var at=e.position
	if e is InputEventMouseMotion:
		var hover=close_rect.has_point(at)
		if hover!=over_close:
			over_close=hover
			queue_redraw()
		if not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):abort_drag()
		if drag=="window":
			position=(position+at-grip).clamp(Vector2.ZERO,(get_parent().size-size).max(Vector2.ZERO)).round()
		elif drag=="point":seek(at)
		mouse_default_cursor_shape=CURSOR_POINTING_HAND if hover else (CURSOR_MOVE if not embedded and at.y<24*sc else (CURSOR_CROSS if editable and square.grow(7*sc).has_point(at) else CURSOR_ARROW))
		return
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return
	if not e.pressed:
		var action=drag
		drag=""
		if action=="point":finished.emit()
		elif action=="window":moved.emit()
		elif action=="close" and close_rect.has_point(at):unpin.emit()
		return
	if embedded:get_viewport().gui_release_focus()
	else:get_parent().grab_focus()
	if close_rect.has_point(at):drag="close"
	elif not embedded and at.y<23*sc:
		if e.double_click:expand.emit()
		else:
			grip=at
			drag="window"
	elif editable and square.grow(7*sc).has_point(at):
		drag="point"
		started.emit()
		seek(at,true)

func _get_tooltip(at):
	if not field:return ""
	if close_rect.has_point(at):return L10n.pair("Открепить XY","Unpin XY")
	if not embedded and at.y<24*sc:return title+" · "+L10n.pair("Потяните для перемещения. Двойной щелчок откроет поле XY.","Drag to move. Double-click to open the XY field.")
	if not editable:return L10n.pair("Завершите текущую правку для просмотра XY","Finish the current edit to preview XY")
	var a=field.axes
	var limits="X   %s … %s\nY   %s … %s"%[number(a[0]),number(a[1]),number(a[2]),number(a[3])]
	if pair:return limits+"\n"+L10n.pair("Нейтраль · ","Rest · ")+str(points[0])
	return limits+"\n"+L10n.pair("Esc · выйти из просмотра","Esc · exit preview")

func number(v):
	return String.num(v,3).trim_suffix(".0")

func text_at(at,caption,tint,width,pts=12):
	var font=get_theme_default_font()
	var pixels=maxi(8,roundi(pts*sc))
	while pixels>8 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x>width*sc:
		if pts==13:
			caption=caption.trim_suffix("…").left(-1)+"…"
			if caption.length()<=1:break
		else:pixels-=1
	draw_string(font,(at*sc).round(),caption,HORIZONTAL_ALIGNMENT_LEFT,width*sc,pixels,tint)

func _draw():
	if not field:return
	panel.set_corner_radius_all(roundi(8*sc))
	panel.shadow_size=roundi(5*sc)
	well.set_corner_radius_all(roundi(5*sc))
	if not embedded:
		draw_style_box(panel,Rect2(Vector2.ZERO,size))
		for i in 3:
			for j in 2:draw_circle(Vector2(10+j*4,8+i*4)*sc,sc,Color("8397aa"),true,-1,true)
		text_at(Vector2(22,17),title,Color("e5eef7"),88,13)
		var center=close_rect.get_center()
		if over_close:draw_circle(center,9*sc,Color("455568"),true,-1,true)
		for d in [Vector2(3.5,3.5),Vector2(-3.5,3.5)]:draw_line(center-d*sc,center+d*sc,Color.WHITE if over_close else DIM,1.45*sc,true)
	draw_style_box(well,square.grow(7*sc))
	var a=square.position
	var b=square.end
	for i in 5:
		var grid=a.lerp(b,i*0.25).round()
		draw_line(Vector2(grid.x,a.y),Vector2(grid.x,b.y),Color("2b3a4b"))
		draw_line(Vector2(a.x,grid.y),Vector2(b.x,grid.y),Color("2b3a4b"))
	var zero=screen(Vector2.ZERO)
	var axis=Color("47847f")
	if zero.x>=a.x and zero.x<=b.x:draw_line(Vector2(zero.x,a.y),Vector2(zero.x,b.y),axis,1.3*sc)
	if zero.y>=a.y and zero.y<=b.y:draw_line(Vector2(a.x,zero.y),Vector2(b.x,zero.y),axis,1.3*sc)
	for pose in points:
		draw_circle(screen(pose),2.6*sc,MINT if editable else DIM,true,-1,true)
	var cursor=screen(point)
	var accent=GOLD if editable else DIM
	draw_line(Vector2(a.x,cursor.y),Vector2(b.x,cursor.y),Color(accent,0.42))
	draw_line(Vector2(cursor.x,a.y),Vector2(cursor.x,b.y),Color(accent,0.42))
	draw_circle(cursor,6*sc,Color("172333"),true,-1,true)
	draw_circle(cursor,5*sc,accent,false,2*sc,true)
	draw_circle(cursor,1.6*sc,Color.WHITE,true,-1,true)
	if embedded:return
	for i in 2:
		var x=10+i*63
		text_at(Vector2(x,156),"XY"[i],MINT,11)
		text_at(Vector2(x+13,156),number(point[i]),Color("f3f6fa"),48)
