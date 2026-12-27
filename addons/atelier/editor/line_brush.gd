@tool
extends RefCounted
const L10n = preload("localization.gd")

const Heat=preload("../runtime/line_heat.gd")
var button=Button.new()
var level=preload("path_temperature.gd").new()
var brush_fields=HBoxContainer.new()
var strength_fields=HBoxContainer.new()
var pin_toggle=Button.new()
var pin_only=false
var mode=OptionButton.new()
var radius=SpinBox.new()
var power=SpinBox.new()
var cursor=Vector2.INF
var drag={}
var last=Vector2.ZERO
var reset_button=Button.new()
const LineSkin=preload("../runtime/line_skin.gd")
var target=OptionButton.new()
var channel="seam"
var bone_id=""
var owner_key=""

func choose(ui,i):
	cancel(ui)
	pin_toggle.set_pressed_no_signal(false)
	var key=target.get_item_metadata(i)
	channel=key[0]
	bone_id=key[1]
	refresh(ui)
	ui.inspect()

func options(ui):
	var layer=ui.art.skin_owner() if ui.ready() else null
	var f=layer.field if layer else null
	var key=str([ui.art,ui.shape,f,f.order if f else []])
	if key==owner_key:return
	owner_key=key
	cancel(ui)
	pin_toggle.set_pressed_no_signal(false)
	target.clear()
	channel="seam"
	bone_id=""
	for item in [[L10n.t("Шов"),"seam"],[L10n.t("Физика"),"physics"],["Warp","warp"]]:
		target.add_item(item[0])
		target.set_item_metadata(target.item_count-1,[item[1],""])
	if f and f.order.size()>1:
		for j in f.order.size():
			var b=f.sources[j] if j<f.sources.size() else null
			target.add_item(L10n.t("Кость · ")+(str(b.name) if is_instance_valid(b) else str(f.order[j])))
			target.set_item_metadata(target.item_count-1,["bones",f.order[j]])
	if ui.ready() and ui.art.dynamic(ui.shape) and not ui.has_slide():
		target.select(1)
		channel="physics"

func separate(data,id):
	if not data.has("line_split"):data.line_split={}
	if data.line_split.has(id):return
	data.line_split[id]=true
	if data.get("line_maps",{}).has(id):
		if not data.has("line_physics"):data.line_physics={}
		if not data.line_physics.has(id):data.line_physics[id]=data.line_maps[id].duplicate(true)

func setup(ui):
	var row=HFlowContainer.new()
	ui.panel.add_child(row)
	button.text=L10n.t("Температура линии")
	button.toggle_mode=true
	row.add_child(button)
	ui.pick(row,target,138)
	row.add_child(level)
	level.setup(ui)
	pin_toggle.text=L10n.pair("Крепление","Pin")
	pin_toggle.toggle_mode=true
	pin_toggle.toggled.connect(func(on):
		cancel(ui)
		if on:button.button_pressed=true
		refresh(ui)
		ui.inspect())
	row.add_child(pin_toggle)
	row.add_child(brush_fields)
	target.item_selected.connect(func(i):choose(ui,i))
	target.tooltip_text=L10n.t("Карты независимы. Кости доступны для сетки с двумя и более костями.")
	button.toggled.connect(func(on):
		cancel(ui)
		if on:
			ui.soft.stop()
			ui.edit.button_pressed=true
		ui.inspect())
	for name in [L10n.t("Нагреть"),L10n.t("Охладить"),L10n.t("Сгладить"),L10n.t("Крепление")]:mode.add_item(name)
	ui.pick(brush_fields,mode,124)
	ui.spin(brush_fields,radius,L10n.t("Радиус"),240,40)
	radius.min_value=3
	brush_fields.add_child(strength_fields)
	ui.spin(strength_fields,power,L10n.t("Сила %"),100,35)
	power.min_value=1
	reset_button.text=L10n.t("Сброс карты")
	row.add_child(reset_button)
	reset_button.tooltip_text=L10n.pair("Удалить карту и крепления выбранного канала. Можно отменить.","Remove this channel’s map and pins. Undo restores them.")
	reset_button.pressed.connect(func():reset(ui))
	mode.item_selected.connect(func(_i):cancel(ui);refresh(ui))
	radius.value_changed.connect(func(_v):ui.host.redraw_atelier())

func can_set_level(ui,bar):
	if not ui.writable() or not bar.is_visible_in_tree() or bar.whole.disabled:return false
	return bar.channel=="physics" if bar.direct else (bar.channel==channel and channel in ["physics","warp","seam"])

func start_level(ui,bar):
	if not can_set_level(ui,bar) or drag:return false
	ui.soft.release()
	drag={"level":bar,"art":ui.art,"shape":ui.shape,"key":bar.channel,"effects":ui.art.effects,
		"map":profile(ui,bar.channel).duplicate(true)}
	return true

func current_level(ui,bar):
	if drag.get("level")!=bar or not can_set_level(ui,bar):return false
	return ui.art==drag.art and ui.shape==drag.shape and bar.channel==drag.key and is_same(ui.art.effects,drag.effects)

func preview_level(ui,bar,v):
	if not current_level(ui,bar):
		cancel(ui)
		return
	drag.map.path_value=clampf(v*0.01,0,1)
	drag.map.whole_path=true
	drag.map.channel=drag.key
	bar.show_number(v)
	drag.art.line_preview=drag.map
	drag.art.queue_redraw()
	ui.inspect()

func finish_level(ui,bar,changed):
	if not current_level(ui,bar) or not changed:
		cancel(ui)
		return
	set_level(ui,bar,bar.slider.value,true)

func set_level(ui,bar,v,on,restore=false):
	if not can_set_level(ui,bar):
		cancel(ui)
		ui.refresh()
		return
	cancel(ui)
	ui.soft.release()
	var key=bar.channel
	var m=profile(ui,key).duplicate(true)
	if not on and not m.get("whole_path",false):
		ui.refresh()
		return
	if restore and on:
		# Starting from an existing painting, use its mean on first activation.
		if m.has("path_value"):v=100*m.path_value
		elif Heat.get_map(ui.art,ui.shape,key) and not m.weights.is_empty():
			var count=m.weights.size()-int(m.closed)
			var sum=0.0
			for i in count:sum+=m.weights[i]
			v=roundf(sum*100/maxi(count,1))
	m.whole_path=on
	if on:m.path_value=clampf(v*0.01,0,1)
	pin_toggle.set_pressed_no_signal(false)
	var title=L10n.pair("Температура всего контура","Whole path temperature") if on else L10n.pair("Вернуть раскраску контура","Restore path painting")
	save_map(ui,key,m,title)

func save_map(ui,key,m,title):
	if not ui.writable():return
	var data=ui.art.effects.duplicate(true)
	var id=ui.shape.svg_id
	if key in ["seam","physics"]:separate(data,id)
	var storage=Heat.storage(key)
	if not data.has(storage):data[storage]={}
	m.erase("channel")
	data[storage][id]=m
	ui.save(data,title)
	ui.host.redraw_atelier()

func cancel(ui):
	var bar=drag.get("level")
	if bar and bar.sliding:
		bar.aborted=true
		bar.set_process_input(false)
	if drag and is_instance_valid(drag.art):
		drag.art.line_preview={}
		drag.art.queue_redraw()
	drag={}
	if bar:bar.sync(ui,bar.channel,bar.whole.disabled)
	cursor=Vector2.INF
	ui.host.redraw_atelier()

func stop(ui):
	cancel(ui)
	button.set_pressed_no_signal(false)

func refresh(ui):
	options(ui)
	var rigid=ui.has_slide() and ui.art.effects.slide.mode==2
	if channel=="warp":rigid=false
	if channel=="bones":
		var layer=ui.art.skin_owner() if ui.ready() else null
		rigid=not layer or layer.field.missing or not layer.field.valid
		if ui.ready() and Heat.get_map(ui.art,ui.shape,"bones") and not LineSkin.available(ui.art,ui.shape):rigid=true
	button.disabled=not ui.ready() or rigid
	if button.disabled:stop(ui)
	level.sync(ui,channel,button.disabled or not ui.writable())
	var whole=level.visible and level.whole.button_pressed
	pin_toggle.visible=whole
	pin_toggle.disabled=level.whole.disabled
	pin_only=whole and pin_toggle.button_pressed
	brush_fields.visible=not whole or pin_only
	button.text=L10n.pair("Карта","Map") if whole else L10n.t("Температура линии")
	mode.visible=not pin_only
	strength_fields.visible=not pin_only
	target.disabled=not ui.ready()
	reset_button.text=L10n.t("Сброс костей") if channel=="bones" else L10n.t("Сброс карты")
	reset_button.disabled=not ui.writable() or Heat.get_map(ui.art,ui.shape,channel).is_empty()
	ui.radius.editable=not ui.ready() or Heat.get_map(ui.art,ui.shape).is_empty()

func reset(ui):
	cancel(ui)
	if not ui.writable():return
	var data=ui.art.effects.duplicate(true)
	var key=Heat.storage(channel)
	if channel in ["seam","physics"]:separate(data,ui.shape.svg_id)
	if data.has(key):
		data[key].erase(ui.shape.svg_id)
		if data[key].is_empty():data.erase(key)
		ui.save(data,L10n.t("Сбросить карту · ")+target.text)

func profile(ui,requested=""):
	var key=channel if requested=="" else requested
	var m=Heat.get_map(ui.art,ui.shape,key)
	if not m.is_empty():return m
	if key=="bones":return LineSkin.create(ui.art,ui.shape)
	var inherited=key=="physics" and ui.has_slide() and not ui.art.effects.get("line_split",{}).has(ui.shape.svg_id)
	m=Heat.create(ui.shape,ui.art.effects.get("slide",{}) if key=="seam" or inherited else {})
	if key=="physics" and not inherited:m.weights.fill(0.5)
	if key=="warp":m.weights.fill(1.0)
	return m

func anchor(ui):
	if channel!="seam":return -1
	return ui.art.effects.slide.index if ui.has_slide() and ui.art.effects.slide.count==ui.shape.curve.point_count else -1

func geometry(ui,m):
	var marks=[]
	var path=ui.xf()*ui.art.contour(ui.shape,marks)
	var dense=Heat.expand(path,marks,m,Vector2.ZERO,-1,[])
	var pts=dense.path
	var arc=[0.0]
	for i in range(1,pts.size()):arc.append(arc[-1]+pts[i-1].distance_to(pts[i]))
	var distances=[]
	var samples=PackedVector2Array()
	var k=0
	for t in m.knots:
		while k+1<pts.size() and dense.marks[k]<t-0.00001:k+=1
		if pts.is_empty():break
		samples.append(pts[k])
		distances.append(arc[k])
	return {"pts":pts,"arc":arc,"distances":distances,"samples":samples,"marks":dense.marks}

func nearest(g,p):
	var best=INF
	var at=0.0
	for i in range(1,g.pts.size()):
		var a=g.pts[i-1]
		var q=Geometry2D.get_closest_point_to_segment(p,a,g.pts[i])
		var d=p.distance_to(q)
		if d<best:
			best=d
			at=g.arc[i-1]+q.distance_to(a)
	return at if best<=maxf(8,minf(radius.value,24)) else -1.0

func dab(p):
	var m=drag.map
	var g=drag.geometry
	var center=nearest(g,p)
	if center<0:return
	var n=m.weights.size()-int(m.closed)
	var closest=-1
	var best=INF
	for i in n:
		var distance=absf(g.distances[i]-center)
		if m.closed:distance=minf(distance,g.arc[-1]-distance)
		if distance<best:
			best=distance
			closest=i
		if distance>=radius.value or drag.kind==3:continue
		var amount=(1.0-smoothstep(0.0,radius.value,distance))*power.value*0.01
		if amount<=drag.strength[i]:continue
		drag.strength[i]=amount
		var prior=drag.prior
		if drag.kind==2:
			var a=posmod(i-1,n) if m.closed else maxi(0,i-1)
			var b=(i+1)%n if m.closed else mini(n-1,i+1)
			m.weights[i]=lerpf(prior[i],(prior[a]+prior[b])*0.5,amount)
		else:
			m.weights[i]=clampf(prior[i]+amount*(1 if drag.kind==0 else -1),0,1)
		if channel=="bones":
			LineSkin.redistribute(m,drag.channels,bone_id,i,m.weights[i])
	if drag.kind==3 and closest>=0:
		if closest==drag.fixed:return
		if closest in m.pins:m.pins.erase(closest)
		else:m.pins[closest]=maxf(0.001,radius.value*m.arc[-1]/maxf(0.0001,g.arc[-1]))
	if m.closed:m.weights[-1]=m.weights[0]

func preview(ui):
	drag.map.channel=channel
	ui.art.line_preview=drag.map
	ui.art.queue_redraw()
	ui.inspect()

func input(ui,e):
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if drag:cancel(ui)
			else:stop(ui)
			ui.inspect()
			return true
		if e.ctrl_pressed:cancel(ui)
	if drag.has("level"):return true
	if not e is InputEventMouse:return false
	if level.visible and level.whole.button_pressed:
		if not pin_only:return e is InputEventMouseButton and e.button_index in [1,2]
		if e is InputEventMouseButton and e.button_index!=1:
			if e.button_index==2:cancel(ui)
			return e.button_index==2
	cursor=e.position
	if e is InputEventMouseButton and e.button_index in [1,2]:
		if e.pressed:
			if drag:
				cancel(ui)
				return true
			var m=profile(ui).duplicate(true)
			var g=geometry(ui,m)
			if nearest(g,cursor)<0:return true
			var strength=PackedFloat32Array()
			strength.resize(m.weights.size())
			var idx=anchor(ui)
			var fixed=m.starts[idx] if idx>=0 else -1
			if m.closed and fixed==m.weights.size()-1:fixed=0
			drag={"art":ui.art,"button":e.button_index,"map":m,"geometry":g,"strength":strength,
				"prior":m.weights.duplicate(),"fixed":fixed,"pins":m.pins.duplicate(),
				"kind":3 if pin_only else (1 if e.button_index==2 else (2 if e.shift_pressed else mode.selected))}
			if channel=="bones":
				drag.channels=m.channels.duplicate(true)
				drag.prior=m.channels[bone_id].duplicate()
				drag.coverage=m.weights.duplicate()
			last=cursor
			dab(cursor)
			preview(ui)
		elif drag and drag.button==e.button_index:
			var m=drag.map
			var changed=m.weights!=drag.prior or m.pins!=drag.pins
			if channel=="bones":changed=m.channels!=drag.channels or m.pins!=drag.pins or m.weights!=drag.coverage
			cancel(ui)
			if changed:
				save_map(ui,channel,m,L10n.t("Температура линии · ")+target.text)
			else:ui.inspect()
		return true
	if e is InputEventMouseMotion:
		if drag and ui.host.edit_screen.active and not e.button_mask & (1 << (drag.button-1)):
			cancel(ui)
			return true
		if drag and drag.kind!=3:
			var count=maxi(1,ceili(last.distance_to(cursor)/maxf(1.0,radius.value*0.25)))
			for i in count:dab(last.lerp(cursor,float(i+1)/count))
			last=cursor
			preview(ui)
		ui.host.redraw_atelier()
		return not drag.is_empty()
	return false

func draw(ui,overlay):
	var m=profile(ui)
	var g=geometry(ui,m)
	if g.pts.size()<2:return
	var idx=anchor(ui)
	if channel=="bones":
		m=m.duplicate()
		m.weights=m.channels[bone_id]
	var colors=PackedColorArray()
	for t in g.marks:
		var v=Heat.weight(m,t,idx)
		colors.append(Color("2866ed").lerp(Color("53ead4"),v*2) if v<0.5 else Color("53ead4").lerp(Color("ff7031"),v*2-1))
	overlay.draw_polyline_colors(g.pts,colors,5,true)
	if channel=="physics" and ui.art.dynamic(ui.shape):
		var body=ui.art.bodies.get(ui.shape.svg_id)
		if body:
			for span in body.rods:
				for index in [span.x,span.y]:
					var at=m.knots.bsearch(body.coordinates[index])
					if at<g.samples.size():overlay.draw_arc(g.samples[at],7,0,TAU,20,Color("ffda75"),2,true)
	for j in m.pins:
		overlay.draw_circle(g.samples[j],6,Color("19304a"))
		overlay.draw_circle(g.samples[j],4,Color.WHITE)
	if idx>=0:
		var at=g.samples[m.starts[idx]]
		overlay.draw_circle(at,8,Color("142b46"))
		overlay.draw_circle(at,6,Color("ffc654"))
	if cursor.is_finite():
		overlay.draw_arc(cursor,radius.value,0,TAU,48,Color.WHITE,1.3,true)
		var d=nearest(g,cursor)
		if d>=0:
			var i=clampi(g.arc.bsearch(d),0,g.pts.size()-1)
			var text="%d%%" % roundi(Heat.weight(m,g.marks[i],idx)*100)
			overlay.draw_string_outline(ui.panel.get_theme_default_font(),cursor+Vector2(12,-10),text,HORIZONTAL_ALIGNMENT_LEFT,-1,15,4,Color("132135"))
			overlay.draw_string(ui.panel.get_theme_default_font(),cursor+Vector2(12,-10),text,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color.WHITE)

