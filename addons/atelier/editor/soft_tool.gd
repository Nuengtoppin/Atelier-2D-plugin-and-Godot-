@tool
extends RefCounted
const L10n = preload("localization.gd")

var materials=MenuButton.new()
var library=preload("soft_library.gd").new()
var cold=CheckBox.new()
var paint=Button.new()
var level=preload("path_temperature.gd").new()
var pin=Button.new()
var active=CheckBox.new()
var grab=Button.new()
var elastic=SpinBox.new()
var free_rope=CheckBox.new()
var stretch=SpinBox.new()
var damping=SpinBox.new()
var gravity=SpinBox.new()
var area=SpinBox.new()
var held_art
var held_shape
var syncing=false

func setup(ui):
	var row=HFlowContainer.new()
	ui.panel.add_child(row)
	materials.text=L10n.pair("Материал ▾","Material ▾")
	var menu=materials.get_popup()
	for label in [L10n.pair("Верёвка","Rope"),L10n.pair("Ткань","Cloth"),L10n.pair("Упругий контур","Elastic outline")]:menu.add_item(label)
	library.setup(ui,materials)
	menu.id_pressed.connect(func(id):
		if id==library.MENU:library.open(ui)
		else:preset(ui,id))
	row.add_child(materials)
	cold.text=L10n.pair("Жёсткие участки ≤5%","Rigid spans ≤5%")
	cold.tooltip_text=L10n.pair("На открытой линии синие участки карты физики могут двигаться и поворачиваться без изгиба. Одно крепление задаёт ось, два фиксируют участок.","Deep cold physics spans move and rotate without bending on open paths. One pin pivots, two hold the span still.")
	cold.toggled.connect(func(_on):
		if not syncing and not cold.disabled:apply(ui))
	row.add_child(cold)
	row.add_child(level)
	level.setup(ui,true)
	paint.text=L10n.pair("Кисть","Brush")
	paint.tooltip_text=L10n.pair("Вернуть локальную температуру и открыть кисть. Общее значение запоминается.","Restore local values and open the brush. The whole path value is remembered.")
	paint.pressed.connect(func():open_brush(ui,1 if cold.button_pressed else 0))
	row.add_child(paint)
	pin.text=L10n.pair("Крепление","Pin")
	row.add_child(pin)
	pin.pressed.connect(func():open_brush(ui,3))
	active.text=L10n.t("Мягкий контур")
	row.add_child(active)
	active.toggled.connect(func(on):
		if syncing or not ui.ready():return
		apply(ui)
		grab.button_pressed=on)
	grab.text=L10n.t("Тянуть")
	grab.toggle_mode=true
	row.add_child(grab)
	row.move_child(active,0)
	row.move_child(grab,1)
	grab.toggled.connect(func(on):
		release()
		if on:
			ui.heat.stop(ui)
			ui.edit.button_pressed=true
		ui.inspect())
	ui.spin(row,elastic,L10n.t("Упругость %"),100,52)
	ui.spin(row,damping,L10n.t("Затухание"),30,5)
	damping.min_value=1
	free_rope.text=L10n.pair("Свободная нить","Free rope")
	free_rope.tooltip_text=L10n.pair("Нить сохраняет длину, но не стремится к нарисованной форме. Закрепления остаются.","No return to the drawn shape; pins remain. Stretch resistance is separate.")
	row.add_child(free_rope)
	free_rope.toggled.connect(func(_value):
		if not syncing and active.button_pressed:apply(ui))
	ui.spin(row,stretch,L10n.pair("Сопр. растяжению %","Stretch resistance %"),100,90)
	ui.spin(row,gravity,L10n.t("Тяжесть"),1500,0)
	ui.spin(row,area,L10n.t("Площадь %"),100,95)
	for control in [elastic,damping,gravity,area,stretch]:
		control.value_changed.connect(func(_value):
			if not syncing and active.button_pressed:apply(ui))
	ui.btn(row,L10n.t("Сброс позы"),func():reset(ui))

func open_brush(ui,mode):
	if not ui.writable() or pin.disabled:return
	if mode!=3 and ui.FX.Heat.get_map(ui.art,ui.shape,"physics").get("whole_path",false):
		ui.heat.set_level(ui,level,level.slider.value,false)
	ui.host.workspace.desk.change_part(2)
	ui.heat.target.select(1)
	ui.heat.choose(ui,1)
	ui.heat.mode.select(mode)
	ui.heat.pin_toggle.set_pressed_no_signal(mode==3)
	ui.heat.refresh(ui)
	ui.heat.button.button_pressed=true

func preset(ui,id):
	if not ui.writable() or active.disabled or id<0 or id>2:return
	if ui.art.soft_settings.get(ui.shape.svg_id,{}).has("preset"):return
	var values=[[72,6,460,0],[35,9,180,60],[84,4,0,98]][id]
	active.set_pressed_no_signal(true)
	free_rope.set_pressed_no_signal(false)
	var controls=[elastic,damping,gravity,area]
	for i in controls.size():controls[i].set_value_no_signal(values[i])
	apply(ui)
	grab.button_pressed=true

func apply(ui):
	if not ui.writable():return
	release()
	var settings=ui.art.soft_settings.duplicate(true)
	var material=settings.get(ui.shape.svg_id,{})
	material.merge({"enabled":active.button_pressed,"elastic":elastic.value*0.01,
		"damping":damping.value,"gravity":gravity.value,"area":area.value*0.01},true)
	if material.has("preset"):material.merge(material.preset.settings,true)
	if free_rope.button_pressed and not ui.shape.closed:
		material.free_rope=true
		material.stretch=stretch.value*0.01
	else:
		material.erase("free_rope")
		material.erase("stretch")
	if cold.button_pressed:material.cold_rigid=true
	else:material.erase("cold_rigid")
	settings[ui.shape.svg_id]=material
	ui.host.change(ui.art,"soft_settings",ui.art.soft_settings,settings,L10n.t("Материал контура"))
	refresh(ui)
	ui.host.redraw_atelier()

func refresh(ui):
	syncing=true
	var data=ui.art.soft_settings.get(ui.shape.svg_id,{}) if ui.ready() else {}
	var rigid=ui.has_slide() and ui.art.effects.slide.enabled and ui.art.effects.slide.mode==2
	active.disabled=not ui.ready() or rigid
	materials.disabled=active.disabled
	var linked=data.get("preset")
	materials.text=L10n.pair("Материал ▾","Material ▾") if not linked else L10n.pair("Связь · ","Linked · ")+linked.title.left(15)+" ▾"
	materials.tooltip_text=L10n.pair("Материалы фигуры · сохранить или связать","Figure materials · save or link") if not linked else linked.title+L10n.pair(" · Отвяжите для локальной правки"," · Detach to edit locally")
	for i in 3:materials.get_popup().set_item_disabled(i,linked!=null)
	pin.disabled=active.disabled or not ui.host.edit_screen.active
	grab.tooltip_text=L10n.pair("Включите мягкий контур для симуляции. Тяните ЛКМ, отпустите для возврата.","Enable Soft path to simulate. Drag a free point and release to let it settle.")
	active.tooltip_text=L10n.pair("Отключите жёсткое скольжение.","Disable rigid sliding first.") if rigid else L10n.pair("Тяните свободный край. Шов останется на месте.","Drag a free edge. The seam stays pinned.")
	active.set_pressed_no_signal(data.get("enabled",false))
	paint.disabled=pin.disabled
	level.sync(ui,"physics",active.disabled or not ui.writable())
	cold.disabled=active.disabled or not active.button_pressed or ui.shape.closed
	cold.set_pressed_no_signal(data.get("cold_rigid",false))
	grab.disabled=active.disabled or not active.button_pressed
	if grab.disabled:stop()
	free_rope.disabled=active.disabled or not active.button_pressed or ui.shape.closed or linked!=null
	free_rope.set_pressed_no_signal(data.get("free_rope",false) and ui.ready() and not ui.shape.closed)
	stretch.set_value_no_signal(100*data.get("stretch",0.9))
	stretch.editable=not free_rope.disabled and free_rope.button_pressed
	stretch.visible=free_rope.button_pressed
	elastic.set_value_no_signal(100*data.get("elastic",0.52))
	damping.set_value_no_signal(data.get("damping",5))
	gravity.set_value_no_signal(data.get("gravity",0))
	area.set_value_no_signal(100*data.get("area",0.95))
	for control in [elastic,damping,gravity]:control.editable=not active.disabled and not linked
	elastic.editable=elastic.editable and not free_rope.button_pressed
	area.editable=not active.disabled and not linked and ui.shape.closed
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
		if e is InputEventMouseMotion and not (e.button_mask&MOUSE_BUTTON_MASK_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			release()
			return true
		held_art.pull(held_shape,e,ui.host.canvas_for(held_art))
		ui.host.redraw_atelier()
		if (e is InputEventMouseButton and ((e.button_index==MOUSE_BUTTON_LEFT and not e.pressed) or (e.button_index==MOUSE_BUTTON_RIGHT and e.pressed))) or (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE):release()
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
	var m=ui.heat.profile(ui,"physics")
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
