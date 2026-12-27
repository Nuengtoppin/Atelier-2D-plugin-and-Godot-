@tool
extends RefCounted
const L10n = preload("localization.gd")

var active=CheckBox.new()
var grab=Button.new()
var elastic=SpinBox.new()
var damping=SpinBox.new()
var gravity=SpinBox.new()
var area=SpinBox.new()
var held_art
var held_shape
var syncing=false

func setup(ui):
	var row=ui.line()
	active.text=L10n.t("Мягкий контур")
	row.add_child(active)
	active.toggled.connect(func(on):
		if syncing or not ui.ready():return
		apply(ui)
		grab.button_pressed=on)
	grab.text=L10n.t("Тянуть")
	grab.toggle_mode=true
	row.add_child(grab)
	grab.toggled.connect(func(on):
		release()
		if on:
			ui.heat.stop(ui)
			ui.edit.button_pressed=true
		ui.inspect())
	ui.spin(row,elastic,L10n.t("Упругость %"),100,52)
	ui.spin(row,damping,L10n.t("Затухание"),30,5)
	damping.min_value=1
	ui.spin(row,gravity,L10n.t("Тяжесть"),1500,0)
	ui.spin(row,area,L10n.t("Площадь %"),100,95)
	for control in [elastic,damping,gravity,area]:
		control.value_changed.connect(func(_value):
			if not syncing and active.button_pressed:apply(ui))
	ui.btn(row,L10n.t("Сброс позы"),func():reset(ui))

func apply(ui):
	if not ui.writable():return
	release()
	var settings=ui.art.soft_settings.duplicate(true)
	settings[ui.shape.svg_id]={"enabled":active.button_pressed,"elastic":elastic.value*0.01,
		"damping":damping.value,"gravity":gravity.value,"area":area.value*0.01}
	ui.host.change(ui.art,"soft_settings",ui.art.soft_settings,settings,L10n.t("Материал контура"))
	refresh(ui)
	ui.host.redraw_atelier()

func refresh(ui):
	syncing=true
	var data=ui.art.soft_settings.get(ui.shape.svg_id,{}) if ui.ready() else {}
	var rigid=ui.has_slide() and ui.art.effects.slide.enabled and ui.art.effects.slide.mode==2
	active.disabled=not ui.ready() or rigid
	active.tooltip_text=L10n.pair("Отключите жёсткое скольжение.","Disable rigid sliding first.") if rigid else L10n.pair("Тяните свободный край. Шов останется на месте.","Drag a free edge. The seam stays pinned.")
	active.set_pressed_no_signal(data.get("enabled",false))
	grab.disabled=active.disabled or not active.button_pressed
	if grab.disabled:stop()
	elastic.set_value_no_signal(100*data.get("elastic",0.52))
	damping.set_value_no_signal(data.get("damping",5))
	gravity.set_value_no_signal(data.get("gravity",0))
	area.set_value_no_signal(100*data.get("area",0.95))
	for control in [elastic,damping,gravity]:control.editable=not active.disabled
	area.editable=not active.disabled and ui.shape.closed
	syncing=false

func release():
	if is_instance_valid(held_art) and held_art.bodies.has(held_shape.svg_id):
		held_art.bodies[held_shape.svg_id].release()
	held_art=null
	held_shape=null

func stop():
	release()
	grab.set_pressed_no_signal(false)

func reset(ui):
	release()
	if not ui.writable():return
	var body=ui.art.body_for(ui.shape)
	if body:
		body.reset()
		ui.art.motion_version+=1
		ui.art.queue_redraw()
		ui.host.redraw_atelier()

func input(ui,e):
	if not ui.writable():
		release()
		return false
	if is_instance_valid(held_art):
		if e is InputEventMouseMotion and not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):
			release()
			return true
		held_art.pull(held_shape,e,ui.host.canvas_for(held_art))
		ui.host.redraw_atelier()
		if (e is InputEventMouseButton and (not e.pressed or e.button_index==2)) or (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE):release()
		return true
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		grab.button_pressed=false
		return true
	if not e is InputEventMouseButton or e.button_index!=1 or not e.pressed:return false
	var candidates=[ui.art]
	for n in ui.host.rig.root.find_children("*","Node2D",true,false):
		if not ui.host.edit_screen.active and n!=ui.art and n.has_method("pull") and n.figure==ui.art.figure and not n.soft_settings.is_empty() and not ui.host.workspace.layers.protected(n):candidates.append(n)
	for n in candidates:
		for s in ([ui.shape] if ui.host.edit_screen.active else n.document.get("shapes",[])):
			if n.pull(s,e,ui.host.canvas_for(n)):
				held_art=n
				held_shape=s
				return true
	ui.hint.text=L10n.t("Возьмите свободный край линии. Жёлтая точка шва и белые крепления остаются на основе.")
	return true

func draw(ui,overlay):
	var m=ui.heat.profile(ui)
	var pts=ui.xf()*ui.art.anchors(ui.shape)
	var anchor=ui.heat.anchor(ui)
	if anchor>=0:
		overlay.draw_circle(pts[anchor],6,Color("162b40"))
		overlay.draw_circle(pts[anchor],4,Color("ffc654"))
	if not m.pins.is_empty():
		var g=ui.heat.geometry(ui,m)
		for j in m.pins:
			overlay.draw_circle(g.samples[j],6,Color("19304a"))
			overlay.draw_circle(g.samples[j],4,Color.WHITE)
