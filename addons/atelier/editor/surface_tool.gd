@tool
extends VBoxContainer

const Art=preload("../runtime/art.gd")
var host
var leaders=OptionButton.new()
var decals=OptionButton.new()
var enabled=CheckBox.new()
var lighting=CheckBox.new()
var amount=SpinBox.new()
var view=SpinBox.new()
var sx=SpinBox.new()
var sy=SpinBox.new()
var radius=SpinBox.new()
var strength=SpinBox.new()
var brush=Button.new()
var status=Label.new()
var busy=false
var drag={}
var cursor=Vector2.INF
var leader
var decal
var shape

func row():
	var r=HBoxContainer.new()
	add_child(r)
	return r

func button(r,text,fn):
	var b=Button.new()
	b.text=text
	b.pressed.connect(fn)
	r.add_child(b)

func spin(r,p,text,lo,hi,start):
	p.prefix=text
	p.min_value=lo
	p.max_value=hi
	p.value=start
	p.custom_minimum_size.x=125
	r.add_child(p)

func setup(plugin):
	host=plugin
	var a=row()
	for p in [leaders,decals]:
		p.fit_to_longest_item=false
		p.custom_minimum_size.x=212
		a.add_child(p)
	leaders.item_selected.connect(select_leader)
	decals.item_selected.connect(select_decal)
	button(a,"Создать",create)
	button(a,"Наложить",attach.bind(true))
	button(a,"Отвязать",attach.bind(false))
	button(a,"Снять поверхность",remove)
	var b=row()
	enabled.text="Объём"
	lighting.text="Свет"
	b.add_child(enabled)
	b.add_child(lighting)
	spin(b,amount,"Высота",0,100,0)
	spin(b,view,"Поворот",-100,100,0)
	spin(b,sx,"Сдвиг X",-100,100,0)
	spin(b,sy,"Сдвиг Y",-100,100,0)
	for p in [enabled,lighting]:p.toggled.connect(config)
	for p in [amount,view]:p.value_changed.connect(config)
	sx.value_changed.connect(move.bind("surface_x"))
	sy.value_changed.connect(move.bind("surface_y"))
	var c=row()
	brush.text="Кисть высоты"
	brush.toggle_mode=true
	brush.toggled.connect(func(_v):cancel())
	c.add_child(brush)
	spin(c,radius,"Радиус",3,350,55)
	spin(c,strength,"Сила %",1,100,25)
	button(c,"Сброс высоты",reset)
	button(c,"Перепривязать контур",rebind)
	status.clip_text=true
	add_child(status)
	host.workspace.add_page(self,"Объём")
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop()
			sync()
		else:
			brush.button_pressed=false
			cancel())

func close():
	cancel()
	host.workspace.pages.remove_child(self)
	queue_free()

func cancel():
	if drag and is_instance_valid(drag.node):drag.node.relief_preview={}
	drag={}
	cursor=Vector2.INF
	host.update_overlays()

func sync():
	if not is_visible_in_tree() or busy:return
	cancel()
	leaders.clear()
	decals.clear()
	var root=host.rig.root
	var prev=leader
	var want=decal
	if host.chosen is Art:
		if host.chosen.has_surface():
			prev=host.chosen.surface_target
			want=host.chosen
		elif host.chosen.relief or not prev:prev=host.chosen
		else:want=host.chosen
	leader=null
	decal=null
	shape=null
	if is_instance_valid(root):
		for n in root.find_children("*","Node2D",true,false):
			if not n is Art or n.figure!=root:continue
			decals.add_item("Рисунок · "+str(n.name))
			decals.set_item_metadata(decals.item_count-1,n)
			decals.set_item_tooltip(decals.item_count-1,str(root.get_path_to(n)))
			if n==want:decals.select(decals.item_count-1)
			if n.surface_target:continue
			for s in n.document.get("shapes",[]):
				if not s.closed or not s.curve or s.fill.a<=0:continue
				if n.relief and n.relief.shape!=s.svg_id:continue
				leaders.add_item("Основа · "+str(n.name)+" / "+s.svg_id)
				leaders.set_item_metadata(leaders.item_count-1,[n,s])
				if n==prev:leaders.select(leaders.item_count-1)
	select_leader(leaders.selected)

func select_leader(i):
	cancel()
	if i>=0:
		var pair=leaders.get_item_metadata(i)
		leader=pair[0]
		shape=pair[1]
	var first=-1
	for j in decals.item_count:
		var other=decals.get_item_metadata(j)
		var blocked=other==leader or not other.relief.is_empty()
		decals.set_item_disabled(j,blocked)
		if not blocked and first<0:first=j
	if decals.selected<0 or decals.is_item_disabled(decals.selected):decals.select(first)
	select_decal(decals.selected)

func select_decal(i):
	decal=decals.get_item_metadata(i) if i>=0 else null
	refresh()

func refresh():
	busy=true
	var data=leader.relief if is_instance_valid(leader) else {}
	enabled.disabled=data.is_empty()
	lighting.disabled=enabled.disabled
	brush.disabled=enabled.disabled
	if brush.disabled:brush.button_pressed=false
	enabled.set_pressed_no_signal(data.get("enabled",false))
	lighting.set_pressed_no_signal(data.get("light",true))
	amount.editable=not enabled.disabled
	view.editable=amount.editable
	amount.set_value_no_signal(data.get("height",0))
	view.set_value_no_signal(data.get("view",0))
	var linked=is_instance_valid(decal) and is_instance_valid(leader) and decal.surface_target==leader
	sx.editable=linked
	sy.editable=linked
	sx.set_value_no_signal(decal.surface_x if linked else 0)
	sy.set_value_no_signal(decal.surface_y if linked else 0)
	status.text="Выберите замкнутую заливку и нажмите «Создать». Исходная поверхность плоская."
	if data:
		status.text="ЛКМ поднимает, ПКМ опускает. Высота 0 — плоскость. Сдвиг X/Y двигает наложенный рисунок."
		if not linked:status.text="Выберите плоский рисунок и нажмите «Наложить». Поднимите высоту для объёма."
		if leader.surface_field().prepare(leader) or data.enabled:
			if leader.surface_field().warning!="":status.text=leader.surface_field().warning
	busy=false
	host.update_overlays()

func writable(n):
	return is_visible_in_tree() and is_instance_valid(n) and n.is_inside_tree() and n.owner==EditorInterface.get_edited_scene_root() and n.figure==host.rig.root and not host.workspace.layers.protected(n) and host.workspace.layers.pose_lock_reason().is_empty()

func create():
	if not writable(leader) or leader.relief or not is_instance_valid(shape) or shape not in leader.document.get("shapes",[]):return
	var data=Art.Relief.create(leader,shape)
	if not data:
		status.text="Не удалось построить поверхность. Проверьте замыкание и пересечения."
		return
	host.change(leader,"relief",leader.relief,data,"Создать поверхность")
	sync()

func rebind():
	if not writable(leader) or not leader.relief:return
	var data=Art.Relief.create(leader,shape)
	if not data:return
	for k in ["height","view","light","enabled","stamps"]:data[k]=leader.relief[k]
	host.change(leader,"relief",leader.relief,data,"Перепривязать поверхность")

func remove():
	if not is_visible_in_tree() or not host.workspace.layers.pose_lock_reason().is_empty():return
	if not writable(leader) or not leader.relief:return
	if leader.figure.find_children("*","Node2D",true,false).any(func(n):return n is Art and n.surface_target==leader and host.workspace.layers.protected(n)):return
	var h=host.get_undo_redo()
	h.create_action("Снять поверхность",UndoRedo.MERGE_DISABLE,leader)
	for n in leader.figure.find_children("*","Node2D",true,false):
		if n is Art and n.surface_target==leader:
			h.add_do_property(n,"surface_target",null)
			h.add_undo_property(n,"surface_target",leader)
	h.add_do_property(leader,"relief",{})
	h.add_undo_property(leader,"relief",leader.relief)
	h.commit_action()
	sync()

func attach(on):
	if not writable(leader) or not leader.relief or not writable(decal) or decal==leader:return
	if not on and decal.surface_target!=leader:return
	host.change(decal,"surface_target",decal.surface_target,leader if on else null,"Наложение рисунка")
	sync()

func config(_v):
	if busy or not writable(leader) or not leader.relief:return
	var data=leader.relief.duplicate(true)
	data.height=amount.value
	data.view=view.value
	data.light=lighting.button_pressed
	data.enabled=enabled.button_pressed
	host.change(leader,"relief",leader.relief,data,"Параметры поверхности")
	refresh()

func move(v,key):
	if not busy and writable(decal) and decal.surface_target==leader:host.change(decal,key,decal.get(key),v,"Сдвиг на поверхности")

func reset():
	if not writable(leader) or not leader.relief:return
	var data=leader.relief.duplicate(true)
	data.stamps=PackedVector4Array()
	host.change(leader,"relief",leader.relief,data,"Очистить карту высоты")

func active():
	return brush.button_pressed and writable(leader) and leader.relief and leader.relief.enabled

func xf():
	return leader.get_viewport_transform()*leader.global_transform

func dab(p):
	if drag.last.is_finite() and p.distance_to(drag.last)<radius.value*0.25:return
	var f=leader.surface_field()
	if not f.prepare(leader):return
	var transform=xf()
	if absf(transform.determinant())<0.000001:return
	var q=f.unmap(transform.affine_inverse()*p)
	if not q.is_finite() or not Geometry2D.is_point_in_polygon(q,drag.data.loop):return
	var r=radius.value/maxf(0.001,transform.x.length())
	drag.data.stamps.append(Vector4(q.x,q.y,r,strength.value*0.01*(1 if drag.button==1 else -1)))
	drag.last=p
	leader.relief_preview=drag.data

func input(e):
	if not active():return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel()
		return true
	if not e is InputEventMouse:return false
	cursor=e.position
	if e is InputEventMouseButton and e.button_index in [1,2]:
		if e.pressed:
			drag={"node":leader,"data":leader.relief.duplicate(true),"last":Vector2.INF,"button":e.button_index}
			dab(cursor)
		elif drag:
			var data=drag.data
			cancel()
			if data!=leader.relief:host.change(leader,"relief",leader.relief,data,"Высота поверхности")
			refresh()
		host.update_overlays()
		return true
	if e is InputEventMouseMotion:
		if drag:dab(cursor)
		host.update_overlays()
		return not drag.is_empty()
	return false

func draw(overlay):
	if not active():return
	var f=leader.surface_field()
	if not f.prepare(leader):return
	var transform=xf()
	for i in f.field.rest.size():
		if f.profile[i]>0:
			overlay.draw_circle(transform*f.field.posed[i],2.7,Color("3ad6f8").lerp(Color("ff7e35"),f.field.heat[i]))
	if cursor.is_finite():overlay.draw_arc(cursor,radius.value,0,TAU,48,Color.WHITE,1.3,true)

