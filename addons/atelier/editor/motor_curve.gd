@tool
extends ConfirmationDialog
const L10n = preload("localization.gd")

const Bank=preload("../runtime/motion/motor_bank.gd")
const GOLD=Color("#ffbc80")
const GREEN=Color("#70e3bf")
var graph=Control.new()
var info=Label.new()
var path:Curve
var original:Curve
var motors
var uid=""
var point=-1
var phase=0.0
var sc=1.0

func setup(ui):
	motors=ui
	sc=EditorInterface.get_editor_scale()
	ui.add_child(self)
	transient=true
	exclusive=true
	ok_button_text=L10n.t("Применить и назначить")
	cancel_button_text=L10n.t("Отмена")
	var box=VBoxContainer.new()
	add_child(box)
	graph.custom_minimum_size=Vector2(490,255)*sc
	graph.size_flags_vertical=Control.SIZE_EXPAND_FILL
	graph.mouse_default_cursor_shape=Control.CURSOR_CROSS
	box.add_child(graph)
	graph.draw.connect(paint)
	graph.gui_input.connect(input)
	box.add_child(info)
	var row=HBoxContainer.new()
	box.add_child(row)
	ui.button(row,L10n.t("Исходная"),func():path=original.duplicate();refresh())
	ui.button(row,L10n.t("Линия"),func():path=base("linear");refresh())
	ui.button(row,L10n.t("Плавно"),func():path=base("ease");refresh())
	ui.button(row,L10n.t("Импульс"),func():path=base("pulse");refresh())
	ui.button(row,L10n.t("Задержка"),func():path=base("hold");refresh())
	confirmed.connect(apply)

func base(kind):
	if kind=="pulse":return Bank.PULSE.duplicate()
	if kind=="hold":return Bank.HOLD.duplicate()
	var c=Curve.new()
	var slope=1.0 if kind=="linear" else 0.0
	c.add_point(Vector2.ZERO,slope,slope)
	c.add_point(Vector2.ONE,slope,slope)
	return c

func open_editor():
	if motors.picked<0 or not is_instance_valid(motors.preview):return
	var e=motors.entries[motors.picked]
	uid=e.uid
	title=L10n.t("Ход моторчика · ")+e.label
	var cfg=motors.settings()
	original=cfg.path.duplicate() if cfg.curve=="custom" and cfg.has("path") else base(cfg.curve)
	path=original.duplicate()
	phase=motors.preview.bank.phase(uid)
	point=-1
	refresh()
	popup_centered()

func apply():
	if motors.picked<0 or not is_instance_valid(motors.preview) or motors.entries[motors.picked].uid!=uid:return
	motors.data[uid].path=path.duplicate()
	motors.curve.select(Bank.CURVES.keys().find("custom"))
	motors.save()
	motors.scrub(phase)

func area():
	return Rect2(Vector2(49,20)*sc,graph.size-Vector2(76,55)*sc)

func screen(p):
	return area().position+Vector2(p.x,1-p.y)*area().size

func refresh():
	info.text=L10n.t("ЛКМ — добавить или тянуть точку. ПКМ — убрать. Shift и ЛКМ — наклон.")
	graph.queue_redraw()

func paint():
	if not path:return
	graph.draw_rect(Rect2(Vector2.ZERO,graph.size),Color("#101623"))
	for j in 5:
		var t=j/4.0
		graph.draw_line(screen(Vector2(t,0)),screen(Vector2(t,1)),Color("33485c"))
		graph.draw_line(screen(Vector2(0,t)),screen(Vector2(1,t)),Color("33485c"))
		graph.draw_string(ThemeDB.fallback_font,screen(Vector2(0,t))+Vector2(-44,5)*sc,"%d%%"%(100*t),HORIZONTAL_ALIGNMENT_LEFT,-1,int(13*sc),Color("adbed1"))
		graph.draw_string(ThemeDB.fallback_font,screen(Vector2(t,0))+Vector2(-15,23)*sc,L10n.t("%s с")%snappedf(t*motors.seconds.value,0.001),HORIZONTAL_ALIGNMENT_LEFT,-1,int(12*sc),Color("adbed1"))
	var line=PackedVector2Array()
	for j in 241:
		var t=j/240.0
		line.append(screen(Vector2(t,clampf(path.sample(t),0,1))))
	graph.draw_polyline(line,GOLD,2.5*sc,true)
	graph.draw_line(screen(Vector2(phase,0)),screen(Vector2(phase,1)),Color.WHITE,1.0)
	for j in path.point_count:
		graph.draw_circle(screen(path.get_point_position(j)),6*sc,GREEN if j!=point else Color.WHITE,true,-1,true)

func input(e):
	if not path or not e is InputEventMouse:return
	var uv=((e.position-area().position)/area().size).clamp(Vector2.ZERO,Vector2.ONE)
	var p=Vector2(uv.x,1-uv.y)
	if e is InputEventMouseButton:
		point=-1
		if not e.pressed:return
		for j in path.point_count:
			if screen(path.get_point_position(j)).distance_to(e.position)<11*sc:point=j
		if e.button_index==2:
			if point>0 and point<path.point_count-1:path.remove_point(point)
			point=-1
		elif e.button_index==1 and point<0:
			for j in path.point_count:
				if absf(path.get_point_position(j).x-p.x)<0.012:return
			point=path.add_point(p)
		refresh()
	elif e is InputEventMouseMotion and point>=0 and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if e.shift_pressed:
			var d=p-path.get_point_position(point)
			if absf(d.x)>0.01:
				var slope=clampf(d.y/d.x,-10,10)
				path.set_point_left_tangent(point,slope)
				path.set_point_right_tangent(point,slope)
		else:
			if point>0 and point<path.point_count-1:
				point=path.set_point_offset(point,clampf(p.x,path.get_point_position(point-1).x+0.005,path.get_point_position(point+1).x-0.005))
			path.set_point_value(point,p.y)
		phase=path.get_point_position(point).x
		graph.queue_redraw()

