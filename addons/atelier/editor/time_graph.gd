@tool
extends "motor_curve.gd"

const Channels=preload("../runtime/motion/channels.gd")
const MODES=["linear","hold","ease_in","ease_out","ease_in_out","custom"]
var ui
var overview=Control.new()
var segment=OptionButton.new()
var shape_menu=OptionButton.new()
var draft={}
var times=[]
var target=[]
var index=-1
var left
var right
var descending=false

func setup(panel):
	ui=panel
	sc=EditorInterface.get_editor_scale()
	ui.add_child(self)
	exclusive=true
	var box=VBoxContainer.new()
	add_child(box)
	overview.custom_minimum_size=Vector2(540,96)*sc
	overview.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	box.add_child(overview)
	overview.draw.connect(paint_overview)
	overview.gui_input.connect(pick_interval)
	var row=HBoxContainer.new()
	box.add_child(row)
	row.add_child(segment)
	segment.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(shape_menu)
	for label in [L10n.pair("Линия","Linear"),L10n.pair("Удержание","Hold"),L10n.pair("Разгон","Ease in"),L10n.pair("Торможение","Ease out"),L10n.pair("Плавно","Ease in/out"),L10n.pair("Своя кривая","Custom")]:
		shape_menu.add_item(label)
	graph.custom_minimum_size=Vector2(540,245)*sc
	box.add_child(graph)
	box.add_child(info)
	graph.draw.connect(paint)
	graph.gui_input.connect(input)
	segment.item_selected.connect(select_segment)
	shape_menu.item_selected.connect(change_mode)
	confirmed.connect(apply)

func edit_channel():
	var c=ui.channels
	var path_name=c.paths[c.target.selected] if c.target.selected>=0 else ""
	var rows=c.clip().get("channels",[])
	index=rows.find_custom(func(t):return t.kind==c.kind() and str(t.path)==path_name)
	if index<0 or c.kind() in Channels.DISCRETE or c.kind()=="color" or rows[index]["keys"].size()<2:
		ui.status.text=L10n.pair("Выберите числовую дорожку с двумя ключами.","Choose a numeric channel with at least two keys.")
		return
	ui.pause()
	target=[ui.motor,ui.selected,rows[index]]
	draft=rows[index].duplicate(true)
	if not draft.has("transitions"):draft.transitions={}
	title=ui.selected+"  ·  "+draft.label
	times=draft["keys"].keys()
	times.sort()
	segment.clear()
	for j in times.size()-1:
		segment.add_item("%.3f → %.3f s    ·    %.3f → %.3f"%[times[j],times[j+1],draft["keys"][times[j]],draft["keys"][times[j+1]]])
	select_segment(clampi(times.bsearch(ui.seconds.value+0.000001,false)-1,0,times.size()-2))
	popup_centered()

func select_segment(i):
	segment.select(i)
	left=times[i]
	right=times[i+1]
	var shape=draft.transitions.get(left,"linear")
	path=shape.duplicate() if shape is Curve else base("linear")
	shape_menu.select(5 if shape is Curve else MODES.find(shape))
	point=-1
	refresh()

func change_mode(i):
	shape_menu.select(i)
	if i==0:draft.transitions.erase(left)
	else:draft.transitions[left]=path if i==5 else MODES[i]
	refresh()

func refresh():
	if shape_menu.selected==5:super.refresh()
	else:info.text=L10n.pair("Выберите интервал и форму перехода между ключами.","Choose a time interval and the transition between its keys.")
	graph.queue_redraw()
	overview.queue_redraw()

func input(event):
	if shape_menu.selected!=5:return
	if event is InputEventMouse and draft["keys"][right]<draft["keys"][left]:
		event=event.duplicate()
		event.position.y=2.0*area().get_center().y-event.position.y
	super.input(event)
	overview.queue_redraw()
	path.set_point_value(0,0)
	path.set_point_value(path.point_count-1,1)
	draft.transitions[left]=path

func screen(p):
	return super.screen(Vector2(p.x,1.0-p.y) if descending else p)

func paint():
	if times.is_empty():return
	graph.draw_rect(Rect2(Vector2.ZERO,graph.size),Color("101623"))
	var a=float(draft["keys"][left])
	var b=float(draft["keys"][right])
	descending=b<a
	var line=PackedVector2Array()
	for j in 5:
		var u=j/4.0
		graph.draw_line(screen(Vector2(u,0)),screen(Vector2(u,1)),Color("33485c"))
		graph.draw_line(screen(Vector2(0,u)),screen(Vector2(1,u)),Color("33485c"))
		graph.draw_string(ThemeDB.fallback_font,screen(Vector2(0,u))+Vector2(-48,5)*sc,String.num(lerpf(a,b,u),2),HORIZONTAL_ALIGNMENT_LEFT,-1,int(12*sc))
		graph.draw_string(ThemeDB.fallback_font,screen(Vector2(u,0))+Vector2(-20,22)*sc,String.num(lerpf(left,right,u),3)+" s",HORIZONTAL_ALIGNMENT_LEFT,-1,int(12*sc))
	for j in 241:
		var u=j/240.0
		var v=Channels.fraction(draft.transitions.get(left,"linear"),u)
		line.append(screen(Vector2(u,v if a!=b else 0.0)))
	graph.draw_polyline(line,GOLD,2.5*sc,true)
	if shape_menu.selected==5:
		for j in path.point_count:graph.draw_circle(screen(path.get_point_position(j)),5*sc,GREEN)
	descending=false

func apply():
	var rows=ui.channels.clip().get("channels",[])
	if index>=rows.size() or target!=[ui.motor,ui.selected,rows[index]]:return
	var data=ui.motor.clips.duplicate(true)
	data[ui.selected].channels[index]=draft
	ui.commit(data,L10n.pair("Интерполяция во времени","Time interpolation"))
	ui.channels.pick(index,ui.seconds.value)

func pick_interval(event):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var t=event.position.x/overview.size.x*ui.channels.clip().duration
		select_segment(clampi(times.bsearch(t,false)-1,0,times.size()-2))

func paint_overview():
	if times.is_empty() or not ui.channels.clip():return
	var size_px=overview.size
	var duration=ui.channels.clip().duration
	var values=draft["keys"].values()
	var low=float(values.min())
	var span=maxf(0.000001,float(values.max())-low)
	overview.draw_rect(Rect2(Vector2.ZERO,size_px),Color("101623"))
	overview.draw_rect(Rect2(left/duration*size_px.x,0,(right-left)/duration*size_px.x,size_px.y),Color("30465a"))
	var line=PackedVector2Array()
	for i in times.size():
		var at=times[i]
		var end=times[i+1] if i+1<times.size() else duration
		var count=maxi(1,ceili((end-at)/duration*size_px.x))
		for step in count+1:
			var t=lerpf(at,end,float(step)/count)
			var weight=Channels.fraction(draft.transitions.get(at,"linear"),float(step)/count)
			var y=(lerpf(draft["keys"][at],draft["keys"].get(end,draft["keys"][at]),weight)-low)/span
			var p=Vector2(t/duration*size_px.x,6*sc+(1.0-y)*(size_px.y-12*sc))
			line.append(p)
			if step==0:overview.draw_circle(p,4*sc,GREEN)
	overview.draw_polyline(line,GOLD,1.8*sc,true)
