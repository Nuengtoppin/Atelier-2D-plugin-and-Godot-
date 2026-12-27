@tool
extends Control
const L10n = preload("localization.gd")

# Shared drawing and hit testing for parameter and clock tracks.
signal picked(row,at)
signal ruler_seek(at)
signal moved(row,old_at,new_at)
signal motor(row)
signal scrubbing(on)
signal key_command(command,row_index,selected_times,destination)
signal group_key_command(command, selection, offset)
var selected_track=""
var key_selection={}
var selected_times:Array:
	get:return key_selection.get(selected_track,[])
	set(value):
		if not value or selected_track.is_empty():key_selection.erase(selected_track)
		else:key_selection[selected_track]=value
var rows=[]
var selected=-1
var timed=false
var frame_rate=0.0
var duration=1.0
var time_zoom=1.0
var time_start=0.0
var playhead=0.0
var top=0
var drag={}
var marquee={}
var preview_range=Vector2.ZERO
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

func pitch():return 23 if timed else 27

func page():
	return maxi(1,floori((size.y/sc-31)/pitch()))

func set_tracks(data,idx):
	rows=data
	selected=idx
	if timed:clamp_time_start()
	var by_identity={}
	for row in rows:
		if row.has("identity"):by_identity[row.identity]=row.marks
	for id in key_selection.keys():
		var available=by_identity.get(id,[])
		var retained=key_selection[id].filter(func(time):return available.has(time))
		if retained.is_empty():key_selection.erase(id)
		else:key_selection[id]=retained
	if not by_identity.has(selected_track):selected_track=""
	custom_minimum_size.y=(100 if timed else (31+clampi(rows.size(),3,8)*27))*sc
	layout()
	queue_redraw()

func selected_key_row()->int:
	if selected_track.is_empty():
		return -1
	return rows.find_custom(func(row):return row.get("identity","")==selected_track)

func left():
	return minf(305*sc,size.x*0.43)
func right():
	return maxf(left()+32,size.x-(36 if bar.visible else 24)*sc)

func visible_time()->float:
	return duration/time_zoom

func clamp_time_start():
	time_start=clampf(time_start,0,duration-visible_time())

func time_visible(time)->bool:
	return time>=time_start-0.000001 and time<=time_start+visible_time()+0.000001

func wheel_time(e:InputEventMouseButton):
	if not timed or not (e.ctrl_pressed or e.shift_pressed) or e.position.x<left():
		return false
	if drag:
		return true
	var direction=1.0 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0
	if e.ctrl_pressed:
		var ratio=clampf(inverse_lerp(left()+18*sc,right(),e.position.x),0,1)
		var cursor_time=time_start+ratio*visible_time()
		time_zoom=clampf(time_zoom*pow(1.25,direction),1.0,32.0)
		time_start=cursor_time-ratio*visible_time()
	else:
		time_start-=direction*visible_time()*0.16
	clamp_time_start()
	queue_redraw()
	return true

func xpos(v):
	var f=(v-time_start)/visible_time() if timed else (v+1.0)*0.5
	return lerpf(left()+18*sc,right(),clampf(f,0,1))

func position_at(p,i):
	var f=clampf(inverse_lerp(left()+18*sc,right(),p),0,1)
	if frame_rate>0:return clampf(roundf((time_start+f*visible_time())*frame_rate),0,roundf(duration*frame_rate)-1)/frame_rate
	return snappedf(time_start+f*visible_time(),0.01) if timed else roundf((f*2-1)*rows[i].limit)

func key_x(i,v):
	return xpos(float(v) if timed else float(v)/rows[i].limit)

func label(x,y,t,col=TEXT,width=-1,align=HORIZONTAL_ALIGNMENT_LEFT,sz=13):
	draw_string(get_theme_default_font(),Vector2(x,y),str(t),align,width,roundi(sz*sc),col)

func center_y(i):
	return (31+(i-top+0.5)*pitch())*sc

func diamond(x,y,r,color):
	draw_colored_polygon(PackedVector2Array([Vector2(x-r,y),Vector2(x,y-r),Vector2(x+r,y),Vector2(x,y+r)]),color)

func _draw():
	if not is_inside_tree() or size.x<180:return
	draw_rect(Rect2(Vector2.ZERO,size),BG)
	var w=left()
	var h=31*sc
	var row_h=pitch()*sc
	var cap=mini(rows.size(),top+page())
	draw_rect(Rect2(0,0,size.x,h),Color("25364a"))
	label(12*sc,21*sc,L10n.t("ДОРОЖКА") if frame_rate else L10n.t("ПАРАМЕТР"),MUTED,w-138*sc,HORIZONTAL_ALIGNMENT_LEFT,12)
	label(w-124*sc,21*sc,L10n.t("Значение"),MUTED,69*sc,HORIZONTAL_ALIGNMENT_CENTER,12)
	label(w-57*sc,21*sc,L10n.t("Тип") if frame_rate else L10n.t("Мотор"),MUTED,55*sc,HORIZONTAL_ALIGNMENT_CENTER,12)
	for i in range(top,cap):
		var y=center_y(i)
		var active=i==selected
		var bg=Color("28445b") if active else (Color("243647") if i==hover else (ALT if i%2 else BG))
		draw_rect(Rect2(0,y-row_h/2,size.x,row_h),bg)
		if active:draw_rect(Rect2(0,y-row_h/2,3*sc,row_h),MINT)
		var data=rows[i]
		var col=MINT if active else TEXT
		var kind=data.get("kind","")
		var ink={"audio":MINT,"event":GOLD,"drawing":Color("8fc8ff"),"rotation":Color("b8a2f9"),"color":Color("efa2cf"),"alpha":Color("efa2cf")}.get(kind,BLUE)
		if timed:draw_rect(Rect2(6*sc,y-6*sc,3*sc,12*sc),ink)
		label(15*sc,y+5*sc,data.label,col,w-143*sc)
		label(w-126*sc,y+5*sc,data.value,MUTED if not active else TEXT,72*sc,HORIZONTAL_ALIGNMENT_CENTER)
		var motor_color=GOLD if data.get("running",false) else (MINT if data.get("assigned",false) else MUTED)
		var mid=Vector2(w-30*sc,y)
		if data.get("running",false):
			for dx in [-4,1]:draw_rect(Rect2(mid+Vector2(dx,-5)*sc,Vector2(3,10)*sc),motor_color)
		elif data.get("motor",true):
			draw_colored_polygon(PackedVector2Array([mid+Vector2(-4,-6)*sc,mid+Vector2(6,0)*sc,mid+Vector2(-4,6)*sc]),motor_color)
		elif timed and kind!="":
			var words={"drawing":L10n.t("Кадр"),"visible":L10n.t("Вид"),"audio":L10n.t("Звук"),"event":L10n.t("Метка"),"alpha":L10n.t("Альфа"),"parameter":L10n.t("Парам."),"color":L10n.t("Цвет"),"rotation":L10n.t("Угол"),"sx":L10n.t("Шир."),"sy":L10n.t("Выс.")}
			label(mid.x-27*sc,y+4*sc,words.get(kind,kind.to_upper()),ink,54*sc,HORIZONTAL_ALIGNMENT_CENTER,11)
		elif data.has("spans") and not data.has("channel"):label(mid.x-20*sc,y+4*sc,L10n.t("Кадр"),BLUE)
		else:label(mid.x-5*sc,y+4*sc,"—",MUTED)
		if data.get("xy",false):
			label(w+19*sc,y+5*sc,L10n.t("Поле XY   ·   ")+str(data.count)+L10n.t(" поз"),BLUE)
			continue
		if data.has("spans"):
			for segment in data.spans:
				if timed and (segment[1]<time_start or segment[0]>time_start+visible_time()):continue
				var start=xpos(segment[0])
				var end=xpos(segment[1])
				var r=Rect2(start,y-8*sc,maxf(1,end-start-2*sc),16*sc)
				draw_rect(r,Color("3b586e") if segment[2] else (Color("226760") if active else Color("285877")),not segment[2])
				if segment.size()>4 and segment[4]:
					var peaks=segment[4]
					for j in peaks.size():
						var time=segment[0]+j*segment[5]/peaks.size()
						if timed and not time_visible(time):continue
						var x=xpos(time)
						if x>=end:break
						draw_line(Vector2(x,y-peaks[j]*8*sc),Vector2(x,y+peaks[j]*8*sc),MINT,1.3*sc)
				if segment[3]!="" and r.size.x>50*sc:label(start+10*sc,y+4*sc,segment[3],TEXT,r.size.x-14*sc,HORIZONTAL_ALIGNMENT_LEFT,11)
			continue
		var keys=data.marks
		if not keys.is_empty():
			var a=key_x(i,keys[0])
			var b=key_x(i,keys[-1])
			draw_rect(Rect2(a,y-4*sc,b-a,8*sc),Color("306277") if active else Color("273e52"))
			draw_line(Vector2(a,y),Vector2(b,y),MINT if active else Color("6385a7"),sc)
		elif timed:label(w+20*sc,y+4*sc,L10n.t("+ первый ключ"),MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,12)
	if timed and preview_range.y>preview_range.x:
		var start=xpos(preview_range.x)
		var end=xpos(preview_range.y)
		if end>start:draw_rect(Rect2(start,0,end-start,h),Color(MINT,0.15))
		if time_visible(preview_range.x):draw_line(Vector2(start,0),Vector2(start,size.y),Color(MINT,0.5),sc)
		if time_visible(preview_range.y):draw_line(Vector2(end,0),Vector2(end,size.y),Color(MINT,0.5),sc)
	for i in 41:
		var ratio=i/40.0
		var time=time_start+ratio*visible_time()
		var x=xpos(time if timed else ratio*2-1)
		var major=i%5==0
		draw_line(Vector2(x,h-(8 if major else 4)*sc),Vector2(x,size.y if major else h),Color(0.52,0.66,0.8,0.22),sc)
		if major:
			var n=rows[selected].limit if selected>=0 and selected<rows.size() else 100.0
			var txt=("%.2f"%time) if timed else str(snappedf((ratio*2-1)*n,0.1))
			if frame_rate>0:
				txt=str(mini(roundi(time*frame_rate)+1,roundi(duration*frame_rate)))
			elif i==40:txt+=L10n.t(" с") if timed else ("°" if n==180 else "%")
			label(x-32*sc,18*sc,txt,MUTED,64*sc,HORIZONTAL_ALIGNMENT_CENTER,11)
	draw_line(Vector2(w,0),Vector2(w,size.y),Color("405770"),sc)
	for i in range(top,cap):
		var y=center_y(i)
		var d=rows[i]
		var identity=d.get("identity","")
		var selected_keys=key_selection.get(identity,[])
		var dragging=drag.get("picked_keys",{}).get(identity,[])
		for k in d.marks:
			if timed and not time_visible(k) and not dragging.has(k):continue
			var x=key_x(i,k)
			var color=GOLD if i==selected and is_equal_approx(float(k),float(d.now)) else (MINT if i==selected else BLUE)
			if not timed and k==0:color=MUTED
			if k in selected_keys:color=GOLD
			if k in dragging:
				x=key_x(i,k+drag.at-drag.key)
			elif drag.get("i")==i and drag.get("key")==k:
				x=key_x(i,drag.at)
				color=GOLD
			diamond(x,y,7*sc,BG)
			diamond(x,y,5.5*sc,color)
		if not timed:
			var mark=key_x(i,d.now)
			draw_line(Vector2(mark,y-10*sc),Vector2(mark,y+10*sc),GOLD,2*sc)
	if timed and time_visible(playhead):
		var pos=xpos(playhead)
		draw_line(Vector2(pos,h-6*sc),Vector2(pos,size.y),GOLD,1.5*sc)
		draw_colored_polygon(PackedVector2Array([Vector2(pos-5*sc,h-7*sc),Vector2(pos+5*sc,h-7*sc),Vector2(pos,h+1*sc)]),GOLD)
	if timed and marquee.get("active",false):
		var end=marquee_end()
		var from=Vector2(xpos(marquee.anchor.x),clampf((31+(marquee.anchor.y-top)*pitch())*sc,h,size.y))
		var to=Vector2(xpos(end.x),clampf(marquee.point.y,h,size.y))
		var outline=Rect2(from,to-from).abs()
		draw_rect(outline,Color(BLUE,0.18))
		draw_rect(outline,BLUE,false,sc)
	if not rows:label(15*sc,h+35*sc,L10n.t("Выберите рисунок и назначьте параметр во вкладке «Ключи»."),MUTED)

func time_at(px: float) -> float:
	return time_start+clampf(inverse_lerp(left()+18*sc,right(),px),0,1)*visible_time()

func row_at(py: float) -> float:
	return top+clampf((py/sc-31)/pitch(),0,page())

func marquee_end() -> Vector2:
	var point: Vector2=marquee.point
	return Vector2(time_at(point.x),row_at(clampf(point.y,31*sc,size.y)))

func start_marquee(event: InputEventMouseButton):
	marquee={"anchor":Vector2(time_at(event.position.x),row_at(event.position.y)),
		"press":event.position,"point":event.position,"add":event.shift_pressed,"active":false}

func finish_marquee():
	var end=marquee_end()
	var start: Vector2=marquee.anchor
	var picked_keys=key_selection.duplicate(true) if marquee.add else {}
	for i in range(maxi(0,floori(minf(start.y,end.y))),mini(rows.size(),ceili(maxf(start.y,end.y)))):
		if i+0.5<minf(start.y,end.y) or i+0.5>maxf(start.y,end.y):continue
		var row=rows[i]
		if not row.has("identity"):continue
		var times=picked_keys.get(row.identity,[])
		for key in row.marks:
			if key>=minf(start.x,end.x)-0.000001 and key<=maxf(start.x,end.x)+0.000001 and not times.has(key):
				times.append(key)
		if not times.is_empty():picked_keys[row.identity]=times
	key_selection=picked_keys
	if not picked_keys.has(selected_track):
		selected_track="" if picked_keys.is_empty() else picked_keys.keys()[0]

func cancel():
	if drag.get("scrub",false):scrubbing.emit(false)
	drag={}
	marquee={}
	queue_redraw()

func _gui_input(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel()
		accept_event()
		return
	if e is InputEventKey and e.pressed and not e.echo and not drag and marquee.is_empty():
		var row=selected_key_row()
		if key_selection.size()>1 and (e.keycode==KEY_DELETE or (e.is_command_or_control_pressed() and e.keycode==KEY_C)):
			group_key_command.emit("delete" if e.keycode==KEY_DELETE else "copy",key_selection.duplicate(true),0.0)
			accept_event()
			return
		if timed and e.is_command_or_control_pressed() and e.keycode==KEY_V:
			key_command.emit("paste",selected,[],playhead)
			accept_event()
			return
		if row>=0 and selected_times and (e.keycode==KEY_DELETE or (e.is_command_or_control_pressed() and e.keycode==KEY_C)):
			key_command.emit("delete" if e.keycode==KEY_DELETE else "copy",row,selected_times.duplicate(),0.0)
			accept_event()
			return
	if not e is InputEventMouse or (rows.is_empty() and not timed):return
	var i=top+floori((e.position.y/sc-31)/pitch())
	if e.position.y<31*sc:i=selected if selected>=0 else 0
	if e is InputEventMouseMotion:
		hover=i
		if (drag or marquee) and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel()
			return
		if marquee:
			marquee.point=e.position
			marquee.active=marquee.active or e.position.distance_to(marquee.press)>=4*sc
			accept_event()
			queue_redraw()
			return
		if drag.get("ruler",false):
			ruler_seek.emit(position_at(e.position.x,0))
		elif drag and drag.i<rows.size():
			drag.at=position_at(e.position.x,drag.i)
			if drag.scrub:picked.emit(drag.i,drag.at)
		if e.position.x<left() and e.position.x>left()-58*sc:
			tooltip_text=L10n.t("Моторчик параметра")
		elif timed:
			tooltip_text=L10n.pair("Тяните пустую область для рамки. Shift добавляет ключи, Esc отменяет жест. Тяните шкалу сверху для перемотки.","Drag empty space to box-select. Shift adds keys, Esc cancels. Drag the ruler above to scrub.")
		else:
			tooltip_text=L10n.t("Щелчок — перейти. Перетащите ромб, чтобы сдвинуть ключ. Esc — отменить.")
		queue_redraw()
		return
	if not e is InputEventMouseButton:return
	if e.pressed and e.button_index in [4,5]:
		if not wheel_time(e):bar.value+=1 if e.button_index==5 else -1
		accept_event()
		return
	if e.button_index!=1:return
	accept_event()
	if not e.pressed:
		if marquee:
			marquee.point=e.position
			if marquee.active:
				finish_marquee()
			elif i>=0 and i<rows.size():
				if not marquee.add:key_selection.clear()
				picked.emit(i,null if rows[i].get("xy",false) else position_at(e.position.x,i))
			cancel()
			return
		var state=drag
		cancel()
		if state and not state.scrub and state.i<rows.size() and state.at!=state.key:
			var picked_keys=state.get("picked_keys",{})
			if picked_keys.size()>1:
				group_key_command.emit("move",picked_keys,state.at-state.key)
			elif picked_keys.get(selected_track,[]).size()>1:
				key_command.emit("move",state.i,picked_keys[selected_track],state.at-state.key)
			else:
				moved.emit(state.i,state.key,state.at)
		elif state and not state.scrub and state.get("picked_keys",{}).get(selected_track,[]).has(state.key):
			key_selection.clear()
			selected_times=[state.key]
			queue_redraw()
		return
	if timed and e.position.y<31*sc and e.position.x>=left()+18*sc and e.position.x<=right():
		key_selection.clear()
		drag={"ruler":true,"scrub":true}
		scrubbing.emit(true)
		ruler_seek.emit(position_at(e.position.x,0))
		queue_redraw()
		return
	var in_rows=i>=0 and i<rows.size()
	if not in_rows and timed and e.position.y>=31*sc and e.position.x>=left()+18*sc and e.position.x<=right():
		start_marquee(e)
		return
	if not in_rows:return
	if e.position.x<left():
		if e.position.x>left()-58*sc and rows[i].get("motor",true):motor.emit(i)
		else:picked.emit(i,null)
		return
	var near=null
	var best=9*sc
	if e.position.y>31*sc:
		for key in rows[i].marks:
			if timed and not time_visible(key):continue
			var d=absf(key_x(i,key)-e.position.x)
			if d<best:
				best=d
				near=key
	if timed and near==null and e.position.y>=31*sc and e.position.x>=left()+18*sc and e.position.x<=right():
		start_marquee(e)
		return
	if rows[i].get("xy",false):
		picked.emit(i,null)
		return
	var track_id=rows[i].get("identity","")
	selected_track=track_id
	if near==null or track_id.is_empty():
		key_selection.clear()
	if not track_id.is_empty() and near!=null:
		if e.shift_pressed:
			var marked=selected_times.duplicate()
			if near in marked:marked.erase(near)
			else:marked.append(near)
			selected_times=marked
			picked.emit(i,near)
			queue_redraw()
			return
		if near not in selected_times:
			key_selection.clear()
			selected_times=[near]
	var at=near if near!=null else position_at(e.position.x,i)
	var scrub=near==null or (not timed and near==0)
	if scrub:
		if not timed:picked.emit(i,null)
		scrubbing.emit(true)
	picked.emit(i,at)
	drag={"i":i,"key":near,"at":at,"scrub":scrub,"picked_keys":key_selection.duplicate(true) if near in selected_times else {}}
	queue_redraw()
