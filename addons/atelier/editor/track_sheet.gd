@tool
extends Control

# Shared drawing and hit testing for parameter and clock tracks.
signal picked(row,at)
signal moved(row,old_at,new_at)
signal motor(row)
signal scrubbing(on)
var rows=[]
var selected=-1
var timed=false
var duration=1.0
var playhead=0.0
var top=0
var drag={}
var hover=-1
var sc=1.0
var bar=VScrollBar.new()
const BG=Color("17212e")
const ALT=Color("1c2938")
const TEXT=Color("e7eef9")
const MUTED=Color("97adc8")
const MINT=Color("59dfc6")
const GOLD=Color("ffc46e")
const BLUE=Color("6bb5ff")

func _init():
	sc=EditorInterface.get_editor_scale()
	size_flags_vertical=SIZE_EXPAND_FILL
	mouse_default_cursor_shape=CURSOR_POINTING_HAND
	focus_mode=FOCUS_CLICK
	clip_contents=true
	add_child(bar)
	bar.value_changed.connect(func(v):top=int(v);queue_redraw())
	resized.connect(layout)
	mouse_exited.connect(func():hover=-1;queue_redraw())
	focus_exited.connect(cancel)
	custom_minimum_size.y=112*sc

func layout():
	bar.position=Vector2(size.x-14*sc,0)
	bar.size=Vector2(14*sc,size.y)
	bar.max_value=rows.size()
	bar.page=page()
	bar.step=1
	bar.visible=rows.size()>page()
	top=clampi(top,0,maxi(0,rows.size()-page()))
	bar.set_value_no_signal(top)

func page():
	return maxi(1,floori((size.y/sc-31)/27))

func set_tracks(data,idx):
	rows=data
	selected=idx
	custom_minimum_size.y=(31+clampi(rows.size(),3,8)*27)*sc
	layout()
	queue_redraw()

func left():
	return minf(305*sc,size.x*0.43)
func right():
	return maxf(left()+32,size.x-(36 if bar.visible else 24)*sc)

func xpos(v):
	var f=v/duration if timed else (v+1.0)*0.5
	return lerpf(left()+18*sc,right(),clampf(f,0,1))

func position_at(p,i):
	var f=clampf(inverse_lerp(left()+18*sc,right(),p),0,1)
	return snappedf(f*duration,0.01) if timed else roundf((f*2-1)*rows[i].limit)

func key_x(i,v):
	return xpos(float(v) if timed else float(v)/rows[i].limit)

func label(x,y,t,col=TEXT,width=-1,align=HORIZONTAL_ALIGNMENT_LEFT,sz=13):
	draw_string(get_theme_default_font(),Vector2(x,y),str(t),align,width,roundi(sz*sc),col)

func center_y(i):
	return (44.5+(i-top)*27)*sc

func diamond(x,y,r,color):
	draw_colored_polygon(PackedVector2Array([Vector2(x-r,y),Vector2(x,y-r),Vector2(x+r,y),Vector2(x,y+r)]),color)

func _draw():
	if not is_inside_tree() or size.x<180:return
	draw_rect(Rect2(Vector2.ZERO,size),BG)
	var w=left()
	var h=31*sc
	var row_h=27*sc
	var cap=mini(rows.size(),top+page())
	draw_rect(Rect2(0,0,size.x,h),Color("25364a"))
	label(12*sc,21*sc,"ПАРАМЕТР",MUTED,w-138*sc,HORIZONTAL_ALIGNMENT_LEFT,12)
	label(w-124*sc,21*sc,"Значение",MUTED,69*sc,HORIZONTAL_ALIGNMENT_CENTER,12)
	label(w-57*sc,21*sc,"Мотор",MUTED,55*sc,HORIZONTAL_ALIGNMENT_CENTER,12)
	for i in range(top,cap):
		var y=center_y(i)
		var active=i==selected
		var bg=Color("28445b") if active else (Color("243647") if i==hover else (ALT if i%2 else BG))
		draw_rect(Rect2(0,y-row_h/2,size.x,row_h),bg)
		if active:draw_rect(Rect2(0,y-row_h/2,3*sc,row_h),MINT)
		var data=rows[i]
		var col=MINT if active else TEXT
		label(13*sc,y+5*sc,data.label,col,w-143*sc)
		label(w-126*sc,y+5*sc,data.value,MUTED if not active else TEXT,72*sc,HORIZONTAL_ALIGNMENT_CENTER)
		var motor_color=GOLD if data.get("running",false) else (MINT if data.get("assigned",false) else MUTED)
		var mid=Vector2(w-30*sc,y)
		if data.get("running",false):
			for dx in [-4,1]:draw_rect(Rect2(mid+Vector2(dx,-5)*sc,Vector2(3,10)*sc),motor_color)
		elif data.get("motor",true):
			draw_colored_polygon(PackedVector2Array([mid+Vector2(-4,-6)*sc,mid+Vector2(6,0)*sc,mid+Vector2(-4,6)*sc]),motor_color)
		else:label(mid.x-5*sc,y+4*sc,"—",MUTED)
		if data.get("xy",false):
			label(w+19*sc,y+5*sc,"Поле XY   ·   "+str(data.count)+" поз",BLUE)
			continue
		var keys=data.marks
		if not keys.is_empty():
			var a=key_x(i,keys[0])
			var b=key_x(i,keys[-1])
			draw_rect(Rect2(a,y-4*sc,b-a,8*sc),Color("306277") if active else Color("273e52"))
			draw_line(Vector2(a,y),Vector2(b,y),MINT if active else Color("6385a7"),sc)
		elif timed:label(w+20*sc,y+4*sc,"+ первый ключ",MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,12)
	for i in 41:
		var ratio=i/40.0
		var x=xpos(ratio*duration if timed else ratio*2-1)
		var major=i%5==0
		draw_line(Vector2(x,h-(8 if major else 4)*sc),Vector2(x,size.y if major else h),Color(0.52,0.66,0.8,0.22),sc)
		if major:
			var n=rows[selected].limit if selected>=0 and selected<rows.size() else 100.0
			var txt=("%.2f"%(ratio*duration)) if timed else str(snappedf((ratio*2-1)*n,0.1))
			if i==40:txt+=" с" if timed else ("°" if n==180 else "%")
			label(x-32*sc,18*sc,txt,MUTED,64*sc,HORIZONTAL_ALIGNMENT_CENTER,11)
	draw_line(Vector2(w,0),Vector2(w,size.y),Color("405770"),sc)
	for i in range(top,cap):
		var y=center_y(i)
		var d=rows[i]
		for k in d.marks:
			var x=key_x(i,k)
			var color=GOLD if i==selected and is_equal_approx(float(k),float(d.now)) else (MINT if i==selected else BLUE)
			if not timed and k==0:color=MUTED
			if drag.get("i")==i and drag.get("key")==k:
				x=key_x(i,drag.at)
				color=GOLD
			diamond(x,y,7*sc,BG)
			diamond(x,y,5.5*sc,color)
		if not timed:
			var mark=key_x(i,d.now)
			draw_line(Vector2(mark,y-10*sc),Vector2(mark,y+10*sc),GOLD,2*sc)
	if timed:
		var pos=xpos(playhead)
		draw_line(Vector2(pos,h-6*sc),Vector2(pos,size.y),GOLD,1.5*sc)
		draw_colored_polygon(PackedVector2Array([Vector2(pos-5*sc,h-7*sc),Vector2(pos+5*sc,h-7*sc),Vector2(pos,h+1*sc)]),GOLD)
	if not rows:label(15*sc,h+35*sc,"Выберите рисунок и назначьте параметр во вкладке «Ключи».",MUTED)

func cancel():
	if drag.get("scrub",false):scrubbing.emit(false)
	drag={}
	queue_redraw()

func _gui_input(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel()
		accept_event()
		return
	if not e is InputEventMouse or rows.is_empty():return
	var i=top+floori((e.position.y/sc-31)/27)
	if e.position.y<31*sc:i=selected if selected>=0 else 0
	if e is InputEventMouseMotion:
		hover=i
		if drag and drag.i<rows.size():
			drag.at=position_at(e.position.x,drag.i)
			if drag.scrub:picked.emit(drag.i,drag.at)
		tooltip_text="Моторчик параметра" if e.position.x<left() and e.position.x>left()-58*sc else "Щелчок — перейти. Перетащите ромб, чтобы сдвинуть ключ. Esc — отменить."
		queue_redraw()
		return
	if not e is InputEventMouseButton:return
	if e.pressed and e.button_index in [4,5]:
		bar.value+=1 if e.button_index==5 else -1
		accept_event()
		return
	if e.button_index!=1:return
	accept_event()
	if not e.pressed:
		var state=drag
		cancel()
		if state and not state.scrub and state.i<rows.size() and state.at!=state.key:
			moved.emit(state.i,state.key,state.at)
		return
	if i<0 or i>=rows.size():return
	if e.position.x<left():
		if e.position.x>left()-58*sc and rows[i].get("motor",true):motor.emit(i)
		else:picked.emit(i,null)
		return
	if rows[i].get("xy",false):
		picked.emit(i,null)
		return
	var near=null
	var best=9*sc
	if e.position.y>31*sc:
		for key in rows[i].marks:
			var d=absf(key_x(i,key)-e.position.x)
			if d<best:
				best=d
				near=key
	var at=near if near!=null else position_at(e.position.x,i)
	var scrub=near==null or (not timed and near==0)
	if scrub:
		if not timed:picked.emit(i,null)
		scrubbing.emit(true)
	picked.emit(i,at)
	drag={"i":i,"key":near,"at":at,"scrub":scrub}
	queue_redraw()

