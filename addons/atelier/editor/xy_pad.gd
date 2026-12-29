@tool
extends RefCounted
const L10n = preload("localization.gd")

# Adapted from Controls/links/xy_editor.gd and blend/pad.gd.
const Field=preload("../runtime/motion/pose_field.gd")
const XY=Field.XY
const GREEN=Color("70e3bf")
const GOLD=Color("ffbc80")
const DIM=Color("b1c2d6")
var clips
var enabled=true
var panel=Rect2()
var square=Rect2()
var origin=Vector2(-1,-1)
var mode=0
var selected=-1
var drag=""
var press=Vector2.ZERO
var ghost=Vector2.ZERO
var field={}
var tag=""
var sc=1.0

static func panel_style(factor):
	var style=StyleBoxFlat.new()
	style.bg_color=Color("202b39f9")
	style.border_color=Color("46596d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(roundi(8*factor))
	style.shadow_color=Color("00000048")
	style.shadow_size=roundi(5*factor)
	return style

func slider_view():
	var ui=clips.host.motors
	return ui.is_visible_in_tree() and is_instance_valid(ui.preview) and ui.picked>=0 and ui.entries[ui.picked].clip==""

# Controls/links/motor_editor.gd preview, with the current phase as a handle.
# Full XY/phase overlays share the compact cards' canvas-local drawable bounds.
# Retain the native/legacy canvas fallback; never adjust authored coordinates.
func drawable(o)->Rect2:
	return o.drawable_rect() if o.has_method("drawable_rect") else Rect2(Vector2.ZERO,o.size)

func slider(o):
	var bounds=drawable(o)
	var ui=clips.host.motors
	var e=ui.entries[ui.picked]
	var cfg=ui.data[e.uid].duplicate()
	cfg.low=0.0
	cfg.high=1.0
	sc=minf(EditorInterface.get_editor_scale(),minf(bounds.size.x/280.0,bounds.size.y/150.0))
	if sc<0.28:
		clear_overlay()
		return
	panel.size=Vector2(268,143)*sc
	if origin.x<0:origin=Vector2(bounds.end.x-panel.size.x-32*sc,bounds.position.y+25*sc)
	panel.position=origin.clamp(bounds.position,(bounds.end-panel.size).max(bounds.position))
	square=Rect2(panel.position+Vector2(16,43)*sc,Vector2(236,58)*sc)
	o.draw_rect(panel,Color("101a29f7"))
	o.draw_rect(panel,Color("526781"),false,1)
	o.draw_rect(Rect2(panel.position,Vector2(panel.size.x,30*sc)),Color("25364a"))
	label(o,panel.position+Vector2(10,20)*sc,e.label,GREEN,222)
	label(o,panel.position+Vector2(246,20)*sc,"×")
	o.draw_rect(square,Color("26364a"))
	var path=PackedVector2Array()
	for j in 121:
		var t=j/120.0
		path.append(square.position+square.size*Vector2(t,1-ui.Bank.sample(cfg,t)))
	o.draw_polyline(path,GOLD,2*sc,true)
	var x=square.position.x+square.size.x*ui.preview.bank.phase(e.uid)
	o.draw_line(Vector2(x,square.position.y),Vector2(x,square.end.y),Color.WHITE,1.5)
	label(o,panel.position+Vector2(12,128)*sc,L10n.t("Пауза") if ui.preview.bank.states.get(e.uid,{}).get("playing",false) else L10n.t("▶ Пуск"),GREEN)
	label(o,panel.position+Vector2(101,128)*sc,e.number.text,Color.WHITE)
	label(o,panel.position+Vector2(190,128)*sc,L10n.t("Кривая…"),GREEN)

func motor_view():
	var ui=clips.host.motors
	return ui.is_visible_in_tree() and is_instance_valid(ui.preview) and ui.preview.player and ui.picked>=0 and ui.entries[ui.picked].clip!=""

func active():
	if enabled and (motor_view() or slider_view()):return true
	return enabled and clips.is_visible_in_tree() and clips.source.selected==1 and clips.selected!="" and clips.targets.selected>=0 and is_instance_valid(clips.motor)

func screen(q):
	return square.position+(q+Vector2.ONE)*square.size/2

func from_screen(p):
	return ((p-square.position)*2/square.size-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)

func center(i):
	return screen(XY.point(field,i))

func label(o,p,s,c=DIM,w=200):
	o.draw_string(ThemeDB.fallback_font,p,s,HORIZONTAL_ALIGNMENT_LEFT,w*sc,roundi(13*sc),c)

func clear_overlay():
	# A collapsed/small canvas must not keep the previous slider's hit area.
	panel=Rect2()
	square=Rect2()
	drag=""

func can_pin():
	return clips.host.edit_screen.active and clips.is_visible_in_tree() and clips.track().get("source")=="xy"

func draw(o):
	if not active():
		clear_overlay()
		return
	if slider_view():
		slider(o)
		return
	var live=motor_view()
	var t={}
	var title=""
	var pos=Vector2(clips.x.value,clips.y.value)
	var bounds=clips.xy_bounds()
	if live:
		var preview=clips.host.motors.preview
		title=preview.current
		bounds=Field.bounds(preview.clips[title])
		for item in preview.clips[title].tracks.values():
			if item.source=="xy":
				t=item
				break
		pos=Vector2(preview.player.manual.x,preview.player.manual.y) if preview.preview_axes or preview.bank.states else Vector2.ZERO
		mode=0
	else:
		title=clips.targets.get_item_text(clips.targets.selected)
		t=clips.track()
	field=Field.mesh(t if t else {"samples":{}},bounds)
	var key=str([live,title,clips.figure,clips.selected,clips.selected_key,field.axes,field.points])
	if key!=tag:
		selected=-1
		drag=""
		tag=key
	# Keep the minimum usable zoom if the 298 px panel still fits a short canvas.
	var area=drawable(o)
	sc=minf(EditorInterface.get_editor_scale(),minf(area.size.y/300.0,area.size.x/280.0))
	if sc<0.28:
		clear_overlay()
		return
	panel.size=Vector2(268,298)*sc
	var desk=clips.host.workspace.desk
	if origin.x<0:
		origin=Vector2(area.end.x-panel.size.x-32*sc,area.position.y+25*sc)
		if clips.host.edit_screen.active:
			for card in desk.pin_layout.cards.values():
				if not is_instance_valid(card) or not card.visible:continue
				if card.get_rect().intersects(Rect2(origin,panel.size)):
					var below=card.get_rect().end.y+8*sc
					if below+panel.size.y<=area.end.y:origin.y=below
	var previous=panel.position
	panel.position=origin.clamp(area.position,(area.end-panel.size).max(area.position))
	if previous!=panel.position and clips.host.edit_screen.active:desk.refresh_pins.call_deferred()
	square=Rect2(panel.position+Vector2(36,51)*sc,Vector2.ONE*196*sc)
	var frame=panel_style(sc)
	if clips.host.edit_screen.active:
		var opacity=clips.host.workspace.desk.pin_layout.layout.get("opacity",100)/100.0
		preload("canvas_pin_layout.gd").set_opacity(frame,opacity)
	o.draw_style_box(frame,panel)
	for i in 3:
		for j in 2:o.draw_circle(panel.position+Vector2(10+j*4,11+i*4)*sc,sc,Color("8397aa"),true,-1,true)
	label(o,panel.position+Vector2(22,20)*sc,"XY  ·  "+title,Color("e5eef7"),180 if can_pin() else 211)
	if can_pin():
		var icon=clips.host.workspace.icon("Pin")
		var pinned=clips.host.workspace.desk.field_pinned(clips.figure,clips.selected)
		o.draw_texture_rect(icon,Rect2(panel.position+Vector2(211,7)*sc,Vector2(16,16)*sc),false,GREEN if pinned else DIM)
	label(o,panel.position+Vector2(246,20)*sc,"×")
	var limits=bounds.map(func(v):return String.num(v,3).trim_suffix(".0"))
	label(o,panel.position+Vector2(12,42)*sc,"X %s … %s     Y %s … %s"%limits,DIM,244)
	o.draw_rect(square,Color("121c29",frame.bg_color.a))
	o.draw_rect(square,Color("394d61",frame.border_color.a),false,1)
	for i in range(1,4):
		var grid=square.position.lerp(square.end,i*0.25).round()
		o.draw_line(Vector2(grid.x,square.position.y),Vector2(grid.x,square.end.y),Color("2b3a4b"))
		o.draw_line(Vector2(square.position.x,grid.y),Vector2(square.end.x,grid.y),Color("2b3a4b"))
	pos=Field.clamp_point(bounds,pos)
	Field.position(field,pos)
	var weights=XY.weights(field)
	if weights.size()==3:
		var triangle=PackedVector2Array()
		for i in weights:triangle.append(center(i))
		o.draw_colored_polygon(triangle,Color("26564f"))
	for e in XY.edges(field):
		var manual=field.manual.has([e.x,e.y])
		o.draw_line(center(e.x),center(e.y),GREEN if manual else Color("71869e"),2.5 if manual else 1.4,true)
	var zero=XY.normalize(field,0.0,0.0)
	if absf(zero.x)<=1.0:
		o.draw_line(screen(Vector2(zero.x,-1)),screen(Vector2(zero.x,1)),GREEN,1.5)
	if absf(zero.y)<=1.0:
		o.draw_line(screen(Vector2(-1,zero.y)),screen(Vector2(1,zero.y)),GREEN,1.5)
	for i in field.points.size():
		var c=center(i)
		o.draw_circle(c,5.5*sc,GREEN if weights.get(i,0)>0 else DIM,true,-1,true)
		if weights.get(i,0)>0.001 and mode==0:
			label(o,c+Vector2(-48 if c.x>square.get_center().x else 10,-10 if c.y>square.get_center().y else 20)*sc,"%.0f%%"%(100*weights[i]),GREEN)
		if selected==i:o.draw_circle(c,10*sc,GOLD,false,2,true)
	var at=screen(ghost if drag=="node" else XY.cursor(field).clamp(-Vector2.ONE,Vector2.ONE))
	o.draw_circle(at,10*sc,GOLD,false,3,true)
	o.draw_circle(at,2.5*sc,Color.WHITE)
	label(o,panel.position+Vector2(12,271)*sc,L10n.pair("X %s   Y %s  ·  %d поз","X %s   Y %s  ·  %d poses")%[String.num(pos.x,3).trim_suffix(".0"),String.num(pos.y,3).trim_suffix(".0"),field.points.size()],GOLD,244)
	if live:
		label(o,panel.position+Vector2(12,290)*sc,L10n.t("Тянуть маркер · пауза X и Y"),GREEN,245)
		return
	for i in 3:label(o,panel.position+Vector2(12+84*i,290)*sc,[L10n.t("Точки"),L10n.t("Связи"),L10n.t("Автосетка")][i],GREEN if mode==i else DIM)

func units(q):
	return point_for(field,q)

static func point_for(f,q):
	var p=Field.to_units(f,q)
	var step=1.0 if f.axes==Field.DEFAULT_AXES else 0.001
	return Vector2(snappedf(p.x,step),snappedf(p.y,step))

func seek(q):
	set_point(units(q))

func set_point(p):
	if motor_view():
		var ui=clips.host.motors
		for e in ui.entries:
			if e.kind in ["axis_x","axis_y"]:ui.preview.bank.reset(e.uid)
		ui.preview.axes=p
		ui.preview.preview_axes=true
		ui.preview.evaluate_motors()
		ui.show_values()
		return
	clips.x.set_value_no_signal(p.x)
	clips.y.set_value_no_signal(p.y)
	clips.move_axes(0)
	for j in clips.stops.item_count:
		if clips.stops.get_item_metadata(j)==p:clips.stops.select(j)

func commit_mesh(t,points):
	Field.store_mesh(t,field,points)
	var data=clips.motor.clips.duplicate(true)
	data[clips.selected].tracks[clips.track_key()]=t
	clips.commit(data,L10n.t("Изменить поле XY"))
	clips.move_axes(0)
	selected=-1

func edge_click(hit,p):
	var t=clips.track().duplicate(true)
	if not t:return
	if hit>=0:
		if selected<0:
			selected=hit
			return
		var e=XY.edge(selected,hit)
		selected=-1
		if e.x==e.y or not XY.connect_pair(field,e):return
		XY.pin(field,e)
	else:
		var nearest=Vector2i(-1,-1)
		var best=8*sc
		for e in XY.edges(field):
			var d=p.distance_to(Geometry2D.get_closest_point_to_segment(p,center(e.x),center(e.y)))
			if d<best:
				best=d
				nearest=e
		if nearest.x<0:return
		var adjacent=XY.edges(field)[nearest]
		var other=XY.opposite(field,nearest,adjacent)
		if other.x<0 or not XY.crosses(field,nearest,other):return
		XY.flip(field,nearest,adjacent)
		XY.pin(field,other)
	commit_mesh(t,t.samples.keys())

func input(e):
	if not active() or not e is InputEventMouse or not panel.has_area() or not square.has_area() or (not field and not slider_view()):return false
	var p=e.position
	if e is InputEventMouseMotion:
		match drag:
			"slider":clips.host.motors.scrub(clampf((p.x-square.position.x)/square.size.x,0,1))
			"window":origin=(p-press).max(Vector2.ZERO)
			"cursor":seek(from_screen(p))
			"node":ghost=from_screen(p)
			_:return false
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if not e.pressed:
		if drag=="":return false
		if drag=="node" and selected>=0 and p.distance_to(press)>3:
			var t=clips.track().duplicate(true)
			var points=t.samples.keys()
			var dest=units(from_screen(p))
			if selected<points.size() and not t.samples.has(dest):
				var old=points[selected]
				t.samples[dest]=t.samples[old]
				t.samples.erase(old)
				points[selected]=dest
				var q=XY.normalize(field,dest.x,dest.y)
				field.points[selected]=[q.x,q.y]
				XY.rebuild(field)
				commit_mesh(t,points)
				seek(q)
		drag=""
		selected=-1 if mode==0 else selected
		return true
	if not panel.has_point(p):return false
	var local=(p-panel.position)/sc
	if local.y<31:
		if local.x>233:enabled=false
		elif local.x>=204 and can_pin():clips.host.workspace.desk.pin_field(clips.selected)
		else:
			drag="window"
			press=p-panel.position
	elif slider_view():
		var ui=clips.host.motors
		if local.y>107:
			if local.x<90:ui.toggle(ui.picked)
			elif local.x>173:ui.graph.open_editor()
		else:
			drag="slider"
			ui.scrub(clampf((p.x-square.position.x)/square.size.x,0,1))
	elif motor_view():
		if square.grow(10*sc).has_point(p):
			drag="cursor"
			seek(from_screen(p))
	elif local.y>273:
		selected=-1
		if local.x<173:mode=0 if local.x<90 else 1
		elif clips.track():
			field.manual=[]
			XY.rebuild(field)
			var t=clips.track().duplicate(true)
			commit_mesh(t,t.samples.keys())
	elif square.grow(10*sc).has_point(p):
		var hit=-1
		for i in field.points.size():
			if center(i).distance_to(p)<9*sc:hit=i
		if mode==1:
			edge_click(hit,p)
			drag="click"
		elif hit>=0:
			clips.jump(hit_index(hit))
			if e.shift_pressed:
				drag="node"
				selected=hit
				press=p
				ghost=XY.point(field,hit)
			else:drag="cursor"
		else:
			seek(from_screen(p))
			if e.double_click:clips.record()
			else:drag="cursor"
	return true

func hit_index(i):
	var p=clips.track().samples.keys()[i]
	for j in clips.stops.item_count:
		if clips.stops.get_item_metadata(j)==p:return j
	return -1

