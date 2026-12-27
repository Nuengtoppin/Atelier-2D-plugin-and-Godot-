@tool
extends RefCounted

const L=preload("localization.gd")
var mode=Button.new()
var amount=SpinBox.new()
var selected={}
var panel=HFlowContainer.new()
var info=Label.new()
var start=null
var end=Vector2.ZERO
var fingerprint=0
var shown=[]
var set_button:Button
var pin_button:Button
var free_button:Button
var all_button:Button

func setup(w,row):
	mode.text=L.pair("Вес %","Weight %")
	mode.toggle_mode=true
	mode.disabled=true
	mode.tooltip_text=L.pair("Выделяй вершины кликом или рамкой. Shift добавляет и убирает.","Click or box select vertices. Shift toggles membership.")
	row.add_child(mode)
	w.panel.add_child(panel)
	panel.hide()
	amount.step=0.1
	amount.suffix="%"
	amount.value=50.0
	panel.add_child(amount)
	set_button=w.button(panel,L.pair("Задать","Set"),apply.bind(w,"set"))
	pin_button=w.button(panel,L.pair("Закрепить","Protect"),apply.bind(w,"pin"))
	free_button=w.button(panel,L.pair("Снять защиту","Unprotect"),apply.bind(w,"free"))
	all_button=w.button(panel,L.pair("Все","All"),func():
		if not valid(w):return
		for i in w.target.field.rest.size():selected[i]=true
		describe(w))
	w.button(panel,L.pair("Сброс выбора","Clear selection"),func():selected.clear();describe(w))
	panel.add_child(info)
	mode.toggled.connect(func(on):
		w.stop()
		if on and valid(w):
			w.host.stop_drawing()
			w.host.stop_move()
			w.host.rig.select(w.host.rig.OFF)
			mode.set_pressed_no_signal(true)
			panel.show()
			describe(w)
		w.report())

func stop():
	mode.set_pressed_no_signal(false)
	panel.hide()
	shown.clear()
	selected.clear()
	start=null

func valid(w):
	return w.available() and w.target.field and w.target.field.maps.size()>=2 and w.target.field.maps.has(w.active_id)

func describe(w):
	if not mode.button_pressed:return
	if not valid(w):
		stop()
		return
	var current=hash(w.target.field.rest)
	if current!=fingerprint:
		selected.clear()
		fingerprint=current
	var entries=w.target.field.maps[w.active_id]
	var lo=1.0
	var hi=0.0
	var locked=0
	for i in selected:
		lo=minf(lo,entries[i])
		hi=maxf(hi,entries[i])
		if pinned(w.target.skin_data,i):locked+=1
	var state=[w.active_id,hash(selected),lo,hi,locked]
	set_button.disabled=selected.size()==locked
	pin_button.disabled=set_button.disabled or not w.target.skin_data.has("vertices")
	free_button.disabled=locked==0
	if shown==state:return
	shown=state
	var text=L.pair("Выбрано ","Selected ")+str(selected.size())
	if selected:
		if is_equal_approx(lo,hi):amount.set_value_no_signal(100*lo)
		text+=" · "+("%.1f%%"%(100*lo) if is_equal_approx(lo,hi) else "%.1f–%.1f%%"%[100*lo,100*hi])
		if locked:text+=L.pair(" · защищено "," · protected ")+str(locked)
	else:text+=L.pair(" · клик или рамка, Shift ±"," · click or box, Shift ±")
	info.text=text
	w.host.redraw_atelier()

# Rest coordinates identify a protected vertex across re-triangulation.
static func pinned(data,i):
	var pins=data.get("protected_weights",{})
	return not pins.is_empty() and data.has("vertices") and pins.has(data.vertices[i])

static func normalize(maps,id,i,value):
	var rest=0.0
	for token in maps:
		if token!=id:rest+=maps[token][i]
	for token in maps:
		if token==id:maps[id][i]=value
		else:maps[token][i]=(1.0-value)*(maps[token][i]/rest if rest>0.00001 else 1.0/(maps.size()-1))

func apply(w,action):
	if not valid(w) or not selected or not mode.button_pressed or start!=null:return
	var data=w.target.skin_data.duplicate(true)
	var pins=data.get("protected_weights",{})
	if action!="set" and not data.has("vertices"):
		info.text=L.pair("Для фиксации нужна сетка по контуру","Protection needs a silhouette mesh")
		return
	for i in selected:
		if i<0 or i>=w.target.field.rest.size():return
		match action:
			"pin":pins[data.vertices[i]]=true
			"free":pins.erase(data.vertices[i])
			"set":
				if not pinned(data,i):normalize(data.maps,w.active_id,i,amount.value/100.0)
	if pins:data.protected_weights=pins
	else:data.erase("protected_weights")
	if data!=w.target.skin_data:w.host.change(w.target,"skin_data",w.target.skin_data,data,L.pair("Веса вершин","Vertex weights"))
	describe(w)

func input(w,event):
	if not valid(w):stop();return false
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		if start==null:selected.clear()
		start=null
		describe(w)
		w.host.redraw_atelier()
		return true
	if event is InputEventMouseMotion and start!=null:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:start=null
		end=event.position
		w.host.redraw_atelier()
		return true
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return false
	end=event.position
	if event.pressed:start=end
	elif start!=null:
		var pts=w.xf()*w.target.field.posed
		var rect=Rect2(start,end-start).abs()
		var hit=[]
		if start.distance_to(end)<4.0:
			var best=10.0*EditorInterface.get_editor_scale()
			for i in pts.size():
				var d=pts[i].distance_to(end)
				if d<best:hit=[i];best=d
		else:
			for i in pts.size():
				if rect.has_point(pts[i]):hit.append(i)
		if not event.shift_pressed:selected.clear()
		for i in hit:
			if selected.has(i):selected.erase(i)
			else:selected[i]=true
		start=null
		describe(w)
	w.host.redraw_atelier()
	return true

func draw(w,overlay,pts):
	if not mode.button_pressed:return
	for i in pts.size():
		var col=Color("f7ad44") if pinned(w.target.skin_data,i) else Color("94b6ca")
		overlay.draw_circle(pts[i],3.2,col)
		if selected.has(i):overlay.draw_arc(pts[i],6.0,0,TAU,18,Color.WHITE,1.8,true)
	if start!=null:overlay.draw_rect(Rect2(start,end-start).abs(),Color("75dfcc"),false,1.4)
