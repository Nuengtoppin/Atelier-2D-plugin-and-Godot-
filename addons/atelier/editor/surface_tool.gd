@tool
extends VBoxContainer
const L10n = preload("localization.gd")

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
var mesh=CheckBox.new()
var pick_decal=Button.new()
var binding=Label.new()
var status=Label.new()
var busy=false
var drag={}
var cursor=Vector2.INF
var leader
var decal
var shape
var edit_choice
var edit_scene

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
	button(a,L10n.t("Создать"),create)
	button(a,L10n.t("Наложить"),attach.bind(true))
	button(a,L10n.t("Отвязать"),attach.bind(false))
	button(a,L10n.t("Снять поверхность"),remove)
	var b=row()
	enabled.text=L10n.t("Объём")
	lighting.text=L10n.t("Свет")
	b.add_child(enabled)
	b.add_child(lighting)
	spin(b,amount,L10n.t("Высота"),0,100,0)
	spin(b,view,L10n.t("Поворот"),-100,100,0)
	spin(b,sx,L10n.t("Сдвиг X"),-100,100,0)
	spin(b,sy,L10n.t("Сдвиг Y"),-100,100,0)
	for p in [enabled,lighting]:p.toggled.connect(config)
	for p in [amount,view]:p.value_changed.connect(config)
	sx.value_changed.connect(move.bind("surface_x"))
	sy.value_changed.connect(move.bind("surface_y"))
	var c=row()
	mesh.text=L10n.pair("Карта высоты","Height mesh")
	mesh.toggled.connect(func(_on):host.redraw_atelier())
	c.add_child(mesh)
	pick_decal.text=L10n.pair("Выбрать на холсте","Pick on canvas")
	pick_decal.toggle_mode=true
	pick_decal.toggled.connect(func(on):
		if on:
			brush.button_pressed=false
			status.text=L10n.pair("Нажмите на линию или край рисунка. Затем «Наложить». Esc — отмена.","Click a line or outline, then Attach. Esc cancels.")
		else:refresh())
	c.add_child(pick_decal)
	binding.clip_text=true
	binding.add_theme_color_override("font_color",Color("7bdacf"))
	add_child(binding)
	brush.text=L10n.t("Кисть высоты")
	brush.toggle_mode=true
	brush.toggled.connect(func(_v):cancel())
	c.add_child(brush)
	spin(c,radius,L10n.t("Радиус"),3,350,55)
	spin(c,strength,L10n.t("Сила %"),1,100,25)
	button(c,L10n.t("Сброс высоты"),reset)
	button(c,L10n.t("Перепривязать контур"),rebind)
	status.clip_text=true
	add_child(status)
	host.workspace.add_page(self,L10n.t("Объём"))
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
	pick_decal.set_pressed_no_signal(false)
	if drag and is_instance_valid(drag.node):drag.node.relief_preview={}
	drag={}
	cursor=Vector2.INF
	host.redraw_atelier()

func sync():
	if not is_visible_in_tree() or busy:return
	cancel()
	leaders.clear()
	decals.clear()
	var root=host.rig.root
	var prev=leader
	var want=decal
	var prev_shape=shape
	var edit=host.edit_screen.active
	var scene=EditorInterface.get_edited_scene_root()
	if edit and (edit_choice!=host.chosen or edit_scene!=scene):
		prev=null
		want=null
		prev_shape=null
		if host.chosen is Art:
			var chosen=host.chosen
			if chosen.has_surface():
				prev=chosen.surface_target
				want=chosen
			elif chosen.document.get("shapes",[]).any(func(s):return s.closed and s.curve and s.fill.a>0):
				prev=chosen
			else:want=chosen
	elif not edit and host.chosen is Art:
		if host.chosen.has_surface():
			prev=host.chosen.surface_target
			want=host.chosen
		elif host.chosen.relief or not prev:prev=host.chosen
		else:want=host.chosen
	edit_choice=host.chosen if edit else null
	edit_scene=scene if edit else null
	var leader_index=-1
	var decal_index=-1
	var eligible=[]
	leader=null
	decal=null
	shape=null
	if is_instance_valid(root):
		for n in root.find_children("*","Node2D",true,false):
			if not n is Art or n.figure!=root:continue
			if edit and host.workspace.layers.protected(n):continue
			decals.add_item(L10n.t("Рисунок · ")+str(n.name))
			decals.set_item_metadata(decals.item_count-1,n)
			decals.set_item_tooltip(decals.item_count-1,str(root.get_path_to(n)))
			if n==want:decal_index=decals.item_count-1
			if n.surface_target:continue
			for s in n.document.get("shapes",[]):
				if not s.closed or not s.curve or s.fill.a<=0:continue
				if n.relief and n.relief.shape!=s.svg_id:continue
				leaders.add_item(L10n.t("Основа · ")+str(n.name)+" / "+s.svg_id)
				leaders.set_item_metadata(leaders.item_count-1,[n,s])
				leaders.set_item_tooltip(leaders.item_count-1,str(root.get_path_to(n))+" / "+s.svg_id)
				if n==prev:
					eligible.append(leaders.item_count-1)
					if not edit or s==prev_shape or not n.relief.is_empty():leader_index=leaders.item_count-1
	if edit:
		if leader_index<0 and eligible.size()==1:leader_index=eligible[0]
		leaders.select(leader_index)
		decals.select(decal_index)
	else:
		if leader_index>=0:leaders.select(leader_index)
		if decal_index>=0:decals.select(decal_index)
	select_leader(leaders.selected)

func select_leader(i):
	cancel()
	leader=null
	shape=null
	if i>=0 and i<leaders.item_count:
		var pair=leaders.get_item_metadata(i)
		leader=pair[0]
		shape=pair[1]
	var first=-1
	for j in decals.item_count:
		var other=decals.get_item_metadata(j)
		var blocked=other==leader or not other.relief.is_empty() or (host.edit_screen.active and is_instance_valid(other.surface_target) and other.surface_target!=leader)
		decals.set_item_disabled(j,blocked)
		if not blocked and first<0:first=j
	if decals.selected<0 or decals.is_item_disabled(decals.selected):decals.select(-1 if host.edit_screen.active else first)
	select_decal(decals.selected)

func select_decal(i):
	cancel()
	decal=decals.get_item_metadata(i) if i>=0 and i<decals.item_count and not decals.is_item_disabled(i) else null
	refresh()

func refresh():
	busy=true
	var data=leader.relief if is_instance_valid(leader) else {}
	enabled.disabled=data.is_empty() or (host.edit_screen.active and not leader_writable())
	lighting.disabled=enabled.disabled
	mesh.disabled=enabled.disabled
	pick_decal.disabled=enabled.disabled
	brush.disabled=enabled.disabled or not data.get("enabled",false)
	if brush.disabled:brush.button_pressed=false
	enabled.set_pressed_no_signal(data.get("enabled",false))
	lighting.set_pressed_no_signal(data.get("light",true))
	amount.editable=not enabled.disabled
	view.editable=amount.editable
	amount.set_value_no_signal(data.get("height",0))
	view.set_value_no_signal(data.get("view",0))
	var linked=is_instance_valid(decal) and is_instance_valid(leader) and decal.surface_target==leader
	sx.editable=linked and (not host.edit_screen.active or (leader_writable() and writable(decal)))
	sy.editable=sx.editable
	binding.visible=not data.is_empty()
	if data:
		var followers=[]
		for i in decals.item_count:
			var n=decals.get_item_metadata(i)
			if is_instance_valid(n) and n.surface_target==leader:followers.append(str(n.name))
		binding.text=str(leader.name)+"  ·  "+L10n.pair("Карта высоты","Height map")+"  →  "+(", ".join(followers) if followers else L10n.pair("нет привязок","no attachments"))
		binding.tooltip_text=binding.text
	sx.set_value_no_signal(decal.surface_x if linked else 0)
	sy.set_value_no_signal(decal.surface_y if linked else 0)
	status.text=L10n.t("Выберите замкнутую заливку и нажмите «Создать». Исходная поверхность плоская.")
	if data:
		status.text=L10n.t("ЛКМ поднимает, ПКМ опускает. Высота 0 — плоскость. Сдвиг X/Y двигает наложенный рисунок.")
		if not linked:status.text=L10n.t("Выберите плоский рисунок и нажмите «Наложить». Поднимите высоту для объёма.")
		if leader.surface_field().prepare(leader) or data.enabled:
			if leader.surface_field().warning!="":status.text=leader.surface_field().warning
	if host.edit_screen.active:
		if not is_instance_valid(leader):status.text=L10n.t("Выберите явную замкнутую заливку в списке «Основа».")
		elif not leader_writable():status.text=L10n.t("Опора или связанный рисунок защищён. Снимите замок или откройте видимость для правки.")
		elif data and not linked and leader.surface_field().warning.is_empty():status.text=L10n.t("Выберите явный рисунок для наложения; высота и поворот меняют существующую поверхность.")
	busy=false
	host.redraw_atelier()

func writable(n):
	return is_visible_in_tree() and is_instance_valid(n) and n.is_inside_tree() and n.owner==EditorInterface.get_edited_scene_root() and n.figure==host.rig.root and not host.workspace.layers.protected(n) and host.workspace.layers.pose_lock_reason().is_empty()

func leader_writable():
	if not writable(leader):return false
	if not host.edit_screen.active:return true
	if not is_instance_valid(shape) or not leader.document.get("shapes",[]).has(shape) or not shape.closed or not shape.curve or shape.fill.a<=0:return false
	for n in leader.figure.find_children("*","Node2D",true,false):
		if n is Art and n.surface_target==leader and host.workspace.layers.protected(n):return false
	return true

func create():
	if not leader_writable() or leader.relief or not is_instance_valid(shape) or shape not in leader.document.get("shapes",[]):return
	var data=Art.Relief.create(leader,shape)
	if not data:
		status.text=L10n.t("Не удалось построить поверхность. Проверьте замыкание и пересечения.")
		return
	mesh.button_pressed=true
	host.change(leader,"relief",leader.relief,data,L10n.t("Создать поверхность"))
	sync()

func rebind():
	if not leader_writable() or not leader.relief:return
	var data=Art.Relief.create(leader,shape)
	if not data:return
	for k in ["height","view","light","enabled","stamps"]:data[k]=leader.relief[k]
	host.change(leader,"relief",leader.relief,data,L10n.t("Перепривязать поверхность"))

func remove():
	if not is_visible_in_tree() or not host.workspace.layers.pose_lock_reason().is_empty():return
	if not leader_writable() or not leader.relief:return
	if leader.figure.find_children("*","Node2D",true,false).any(func(n):return n is Art and n.surface_target==leader and host.workspace.layers.protected(n)):return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Снять поверхность"),UndoRedo.MERGE_DISABLE,leader)
	for n in leader.figure.find_children("*","Node2D",true,false):
		if n is Art and n.surface_target==leader:
			h.add_do_property(n,"surface_target",null)
			h.add_undo_property(n,"surface_target",leader)
	h.add_do_property(leader,"relief",{})
	h.add_undo_property(leader,"relief",leader.relief)
	h.commit_action()
	sync()

func attach(on):
	if not leader_writable() or not leader.relief or not writable(decal) or decal==leader:return
	if host.edit_screen.active and on and (not decal.relief.is_empty() or (is_instance_valid(decal.surface_target) and decal.surface_target!=leader)):return
	if not on and decal.surface_target!=leader:return
	host.change(decal,"surface_target",decal.surface_target,leader if on else null,L10n.t("Наложение рисунка"))
	sync()

func config(_v):
	if busy or not leader_writable() or not leader.relief:return
	var data=leader.relief.duplicate(true)
	data.height=amount.value
	data.view=view.value
	data.light=lighting.button_pressed
	data.enabled=enabled.button_pressed
	host.change(leader,"relief",leader.relief,data,L10n.t("Параметры поверхности"))
	refresh()

func move(v,key):
	if not busy and writable(decal) and decal.surface_target==leader and (not host.edit_screen.active or leader_writable()):host.change(decal,key,decal.get(key),v,L10n.t("Сдвиг на поверхности"))

func reset():
	if not leader_writable() or not leader.relief:return
	var data=leader.relief.duplicate(true)
	data.stamps=PackedVector4Array()
	host.change(leader,"relief",leader.relief,data,L10n.t("Очистить карту высоты"))

func active():
	return brush.button_pressed and leader_writable() and leader.relief and leader.relief.enabled

func xf():
	return host.canvas_for(leader)

# An exact mapped cursor on a shared edge/vertex can fall outside both strict
# triangles by a few floating-point ULPs after the resized canvas's inverse.
# Retain the existing inverse first. Only the editor brush fallback accepts a
# small barycentric tolerance; deterministic triangle order, no runtime map
# change, no extrapolation away from the surface.
func cursor_material(f,q:Vector2)->Vector2:
	if not q.is_finite():return Vector2.INF
	var mapped=f.unmap(q)
	if mapped.is_finite():return mapped
	var grid=f.field
	for k in range(0,grid.triangles.size(),3):
		var i=grid.triangles[k]
		var j=grid.triangles[k+1]
		var h=grid.triangles[k+2]
		var a=grid.posed[i]
		var x=grid.posed[j]-a
		var y=grid.posed[h]-a
		var det=x.cross(y)
		if det<=0.00000001:continue
		var d=q-a
		var u=d.cross(y)/det
		var v=x.cross(d)/det
		var w=1.0-u-v
		if minf(w,minf(u,v)) < -0.00001:continue
		var weights=Vector3(maxf(0.0,w),maxf(0.0,u),maxf(0.0,v))
		weights/=weights.x+weights.y+weights.z
		return grid.rest[i]*weights.x+grid.rest[j]*weights.y+grid.rest[h]*weights.z
	return Vector2.INF

func dab(p):
	if drag.last.is_finite() and p.distance_to(drag.last)<radius.value*0.25:return
	var f=leader.surface_field()
	if not f.prepare(leader):return
	var transform=xf()
	if absf(transform.determinant())<0.000001:return
	var posed=transform.affine_inverse()*p
	var q=cursor_material(f,posed) if host.edit_screen.active else f.unmap(posed)
	if not q.is_finite() or not Geometry2D.is_point_in_polygon(q,drag.data.loop):return
	var r=radius.value/maxf(0.001,transform.x.length())
	drag.data.stamps.append(Vector4(q.x,q.y,r,strength.value*0.01*(1 if drag.button==1 else -1)))
	drag.last=p
	leader.relief_preview=drag.data

func input(e):
	if pick_decal.button_pressed:
		if (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE) or not leader_writable():
			pick_decal.button_pressed=false
			return true
		if e is InputEventMouseButton and e.pressed:
			if e.button_index==2:pick_decal.button_pressed=false
			elif e.button_index==1:pick_at(e.position)
		return e is InputEventMouse
	if not active():
		if drag:cancel()
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel()
		return true
	if not e is InputEventMouse:return false
	cursor=e.position
	if e is InputEventMouseButton and e.button_index in [1,2]:
		if e.pressed:
			if drag:cancel()
			drag={"node":leader,"data":leader.relief.duplicate(true),"last":Vector2.INF,"button":e.button_index}
			dab(cursor)
		elif drag and drag.button==e.button_index:
			var data=drag.data
			cancel()
			if data!=leader.relief:host.change(leader,"relief",leader.relief,data,L10n.t("Высота поверхности"))
			refresh()
		host.redraw_atelier()
		return true
	if e is InputEventMouseMotion:
		if drag and host.edit_screen.active and (e.button_mask&(1<<(drag.button-1)))==0:
			cancel()
			return true
		if drag:dab(cursor)
		host.redraw_atelier()
		return not drag.is_empty()
	return false

func draw(overlay):
	if host.edit_screen.active and is_visible_in_tree() and is_instance_valid(leader) and leader.is_visible_in_tree() and not host.workspace.layers.protected(leader) and is_instance_valid(shape) and leader.document.get("shapes",[]).has(shape):
		var path=host.canvas_for(leader)*shape.matrix*leader.contour(shape)
		if path.size()>1:overlay.draw_polyline(path,Color("65d9df",0.7),1.5,true)
		if is_instance_valid(decal) and decal.is_visible_in_tree() and not host.workspace.layers.protected(decal):
			for s in decal.document.get("shapes",[]):
				if not s.curve:continue
				path=host.canvas_for(decal)*s.matrix*decal.contour(s)
				if path.size()>1:overlay.draw_polyline(path,Color("fdb95d",0.7),1.5,true)
	if not active() and not (mesh.button_pressed and leader_writable() and leader.relief):return
	var f=leader.surface_field()
	if not f.prepare(leader):return
	var transform=xf()
	if mesh.button_pressed:
		var lines=PackedVector2Array()
		var seen={}
		var ids=f.field.triangles
		for j in range(0,ids.size(),3):
			for k in 3:
				var a=ids[j+k]
				var b=ids[j+(k+1)%3]
				if minf(f.profile[a],f.profile[b])<=0:continue
				var key=Vector2i(mini(a,b),maxi(a,b))
				if seen.has(key):continue
				seen[key]=true
				lines.append(transform*f.field.posed[a])
				lines.append(transform*f.field.posed[b])
		if lines.size():overlay.draw_multiline(lines,Color("62dcea",0.32),1.0,true)
	for i in f.field.rest.size():
		if f.profile[i]>0:
			overlay.draw_circle(transform*f.field.posed[i],2.7,Color("3ad6f8").lerp(Color("ff7e35"),f.field.heat[i]))
	if cursor.is_finite():overlay.draw_arc(cursor,radius.value,0,TAU,48,Color.WHITE,1.3,true)

func pick_at(pos):
	var nearest=-1
	var distance=12.0*EditorInterface.get_editor_scale()
	for i in decals.item_count:
		var n=decals.get_item_metadata(i)
		if decals.is_item_disabled(i) or not writable(n):continue
		for s in n.document.get("shapes",[]):
			if not s.curve:continue
			var path=host.canvas_for(n)*s.matrix*n.contour(s)
			for j in range(1,path.size()):
				var d=pos.distance_to(Geometry2D.get_closest_point_to_segment(pos,path[j-1],path[j]))
				if d<distance:
					distance=d
					nearest=i
	if nearest<0:return
	decals.select(nearest)
	select_decal(nearest)
	if decal.surface_target!=leader:
		status.text=str(decal.name)+" → "+str(leader.name)+"  ·  "+L10n.pair("Нажмите «Наложить».","Press Attach.")
