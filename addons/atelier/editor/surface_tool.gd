@tool
extends VBoxContainer
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
var host
var leaders=OptionButton.new()
var decals=OptionButton.new()
var enabled=CheckBox.new()
var lighting=CheckBox.new()
var create_button:Button
var amount=SpinBox.new()
var view=SpinBox.new()
var sx=SpinBox.new()
var sy=SpinBox.new()
var radius=SpinBox.new()
var strength=SpinBox.new()
var brush=Button.new()
const Contour=preload("contour.gd")
var ink=Button.new()
var closed_ink=CheckBox.new()
var fill_ink=CheckBox.new()
var ink_color=ColorPickerButton.new()
var pitch=SpinBox.new()
var markers=CheckBox.new()
var rebind_bar=HBoxContainer.new()
var accept=Button.new()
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
	return b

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
	create_button=button(a,L10n.t("Создать"),create)
	button(a,L10n.t("Наложить"),attach.bind(true))
	button(a,L10n.t("Отвязать"),attach.bind(false))
	button(a,L10n.t("Снять поверхность"),remove)
	var b=row()
	enabled.text=L10n.t("Объём")
	lighting.text=L10n.t("Свет")
	lighting.tooltip_text=L10n.pair("Меняет только освещение. Проекция зависит от высоты, поворота и наклона.","Shading only. Height, rotation and tilt control projection.")
	amount.tooltip_text=L10n.pair("Высота 0 оставляет поверхность плоской. Поворот и наклон двигают наложения при ненулевой высоте, даже без света.","Height 0 keeps the surface flat. At nonzero height, Rotation and Tilt move attachments even with Light off.")
	b.add_child(enabled)
	b.add_child(lighting)
	spin(b,amount,L10n.t("Высота"),0,100,0)
	spin(b,view,L10n.t("Поворот"),-100,100,0)
	spin(b,pitch,L10n.pair("Наклон Y","Tilt Y"),-100,100,0)
	spin(b,sx,L10n.t("Сдвиг X"),-100,100,0)
	spin(b,sy,L10n.t("Сдвиг Y"),-100,100,0)
	for p in [enabled,lighting]:p.toggled.connect(config)
	for p in [amount,view,pitch]:p.value_changed.connect(config)
	sx.value_changed.connect(move.bind("surface_x"))
	sy.value_changed.connect(move.bind("surface_y"))
	var c=row()
	ink.text=L10n.pair("Рисовать по поверхности","Draw on surface")
	ink.toggle_mode=true
	ink.toggled.connect(func(on):
		cancel()
		if on:brush.button_pressed=false
		refresh())
	ink.tooltip_text=L10n.pair("Ведите ЛКМ внутри поверхности. Esc — выход.","Drag inside the surface. Esc exits.")
	a.add_child(ink)
	a.move_child(ink,1)
	closed_ink.text=L10n.pair("Замкнуть","Close stroke")
	closed_ink.toggled.connect(func(_on):cancel())
	a.add_child(closed_ink)
	a.move_child(closed_ink,2)
	fill_ink.text=L10n.pair("Заливка","Fill")
	fill_ink.toggled.connect(func(on):
		ink_color.disabled=not on
		if drag.has("screen"):cancel())
	ink_color.color=Color("168fcb")
	ink_color.edit_alpha=false
	ink_color.custom_minimum_size.x=42
	ink_color.disabled=true
	ink_color.tooltip_text=L10n.pair("Цвет замкнутого штриха","Closed stroke fill color")
	a.add_child(fill_ink)
	a.move_child(fill_ink,3)
	a.add_child(ink_color)
	a.move_child(ink_color,4)
	closed_ink.toggled.connect(func(on):
		fill_ink.visible=on and closed_ink.visible
		ink_color.visible=fill_ink.visible)
	mesh.text=L10n.pair("Карта высоты","Height mesh")
	mesh.toggled.connect(func(_on):host.redraw_atelier())
	c.add_child(mesh)
	markers.text=L10n.pair("Высоты","Heights")
	markers.tooltip_text=L10n.pair("Синий и оранжевый показывают высоту с учётом ограничения изгиба. Прозрачность материала не меняется.","Blue to orange previews effective height after bend limiting. Material opacity stays unchanged.")
	markers.button_pressed=true
	markers.toggled.connect(func(_on):host.redraw_atelier())
	c.add_child(markers)
	add_child(rebind_bar)
	accept.text=L10n.pair("Применить перепривязку","Apply rebind")
	accept.pressed.connect(apply_rebind)
	rebind_bar.add_child(accept)
	button(rebind_bar,L10n.pair("Отмена","Cancel"),func():cancel();refresh())
	rebind_bar.hide()
	pick_decal.text=L10n.pair("Выбрать на холсте","Pick on canvas")
	pick_decal.toggle_mode=true
	pick_decal.toggled.connect(func(on):
		if on:
			ink.button_pressed=false
			brush.button_pressed=false
			pick_decal.set_pressed_no_signal(true)
			status.text=L10n.pair("Нажмите на линию или край рисунка. Затем «Наложить». Esc — отмена.","Click a line or outline, then Attach. Esc cancels.")
		else:refresh())
	c.add_child(pick_decal)
	binding.clip_text=true
	binding.add_theme_color_override("font_color",Color("7bdacf"))
	binding.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(binding)
	brush.text=L10n.t("Кисть высоты")
	brush.tooltip_text=L10n.pair("ЛКМ поднимает, ПКМ опускает. Карта общая для всех наложений этой основы.","Left raises, right lowers. All attachments on this surface share its height map.")
	brush.toggle_mode=true
	brush.toggled.connect(func(on):
		if on:ink.button_pressed=false
		cancel())
	c.add_child(brush)
	spin(c,radius,L10n.t("Радиус"),3,350,55)
	spin(c,strength,L10n.t("Сила %"),1,100,25)
	button(c,L10n.t("Сброс высоты"),reset)
	button(c,L10n.t("Перепривязать контур"),rebind)
	var review=Button.new()
	review.text=L10n.pair("Проверить привязку","Preview rebind")
	review.pressed.connect(rebind.bind(true))
	b.add_child(review)
	visibility_changed.connect(func():review.visible=host.edit_screen.active)
	status.clip_text=true
	add_child(status)
	host.workspace.add_page(self,L10n.t("Объём"))
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop(self)
			sync()
		else:
			ink.button_pressed=false
			brush.button_pressed=false
			cancel())

func close():
	cancel()
	host.workspace.pages.remove_child(self)
	queue_free()

func cancel():
	rebind_bar.hide()
	pick_decal.set_pressed_no_signal(false)
	if drag.has("data") and is_instance_valid(drag.node):drag.node.relief_preview={}
	drag={}
	cursor=Vector2.INF
	host.redraw_atelier()

func sync():
	if not is_visible_in_tree() or busy:return
	# A deferred selection refresh can arrive one frame after entering Surface.
	# Preserve only a live stroke on the same editable relief. sample_ink
	# still validates the field, its stamp and the transform at each sample.
	if drag.has("rebind") and preview_valid():return
	if drag.has("screen") and host.edit_screen.active and host.edit_screen.mode=="surface" and ink.button_pressed:
		if edit_scene==EditorInterface.get_edited_scene_root() and edit_choice==host.chosen and drag.node==leader and leader_writable():
			return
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
	var editable=leader_writable()
	create_button.visible=data.is_empty() or not host.edit_screen.active
	create_button.disabled=not data.is_empty() or not editable
	create_button.tooltip_text=L10n.pair("Создать карту высоты для выбранной заливки.","Create a height map for the selected fill.")
	amount.visible=not data.is_empty() or not host.edit_screen.active
	enabled.disabled=data.is_empty() or (host.edit_screen.active and not editable)
	lighting.disabled=enabled.disabled
	mesh.disabled=enabled.disabled
	markers.disabled=enabled.disabled
	pick_decal.disabled=enabled.disabled
	brush.disabled=enabled.disabled or not data.get("enabled",false)
	ink.visible=host.edit_screen.active
	ink.disabled=brush.disabled
	if ink.disabled:ink.set_pressed_no_signal(false)
	closed_ink.visible=ink.button_pressed and ink.visible
	fill_ink.visible=closed_ink.visible and closed_ink.button_pressed
	ink_color.visible=fill_ink.visible
	if brush.disabled:brush.button_pressed=false
	enabled.set_pressed_no_signal(data.get("enabled",false))
	lighting.set_pressed_no_signal(data.get("light",true))
	amount.editable=not enabled.disabled
	for kind in ["view","pitch"]:
		var box=view if kind=="view" else pitch
		var keyed=not data.is_empty() and has_tilt_keys(kind)
		box.editable=amount.editable and not keyed
		box.tooltip_text=L10n.pair("Основное значение. Наклоном управляет параметр.","Base value. A parameter controls this tilt.") if keyed else L10n.pair("От −100 до 100. Значение 0 оставляет эту ось без поворота. Для смещения нужна высота.","Range −100 to 100. Zero leaves this axis neutral. Raise Height to see the projection.")
	pitch.set_value_no_signal(data.get("pitch",0.0))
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
		elif not editable:status.text=L10n.t("Опора или связанный рисунок защищён. Снимите замок или откройте видимость для правки.")
		elif data and not data.enabled:status.text=L10n.pair("Включите «Объём» в дополнительных параметрах поверхности.","Enable Volume in the additional surface settings.")
		elif data and leader.surface_field().warning.is_empty():
			if data.height==0:status.text=L10n.pair("Высота 0 · плоскость. Поднимите высоту и задайте поворот или наклон. Свет необязателен.","Height 0 · flat. Raise Height, then adjust Rotation or Tilt. Light is optional.")
			elif ink.button_pressed:status.text=L10n.pair("Ведите ЛКМ по поверхности. Отпустите для привязки. Esc — выход.","Drag on the surface. Release to attach. Esc exits.")
			elif not linked:status.text=L10n.pair("Рисуйте по поверхности или выберите рисунок и нажмите «Наложить».","Draw on the surface or choose a drawing and click Attach.")
	if create_button.disabled:create_button.tooltip_text=status.text
	if drag.has("rebind"):
		status.text=L10n.pair("Новая основа изменит проекцию всех наложений. Проверьте результат. Esc — отмена.","New rest changes all attachments. Review the projection. Esc cancels.")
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

func rebind(preview=false):
	if not leader_writable() or not leader.relief:return
	if drag:return
	var data=Art.Relief.create(leader,shape)
	if not data:
		status.text=L10n.pair("Проверьте замыкание и пересечения контура.","Check closure and contour intersections.")
		return
	for k in ["height","view","light","enabled","stamps"]:data[k]=leader.relief[k]
	if leader.relief.has("pitch"):data.pitch=leader.relief.pitch
	if host.edit_screen.active and (preview or data.shape!=leader.relief.shape or data.ids!=leader.relief.ids):
		ink.button_pressed=false
		brush.button_pressed=false
		cancel()
		drag={"node":leader,"data":data,"rebind":leader.relief.duplicate(true)}
		leader.relief_preview=data
		rebind_bar.show()
		refresh()
	else:host.change(leader,"relief",leader.relief,data,L10n.t("Перепривязать поверхность"))

func preview_valid():
	return drag.has("rebind") and host.edit_screen.active and host.edit_screen.mode=="surface" and edit_scene==EditorInterface.get_edited_scene_root() and edit_choice==host.chosen and leader_writable() and drag.node==leader and leader.relief==drag.rebind and leader.relief_preview==drag.data and shape.point_ids==drag.data.ids

func apply_rebind():
	var data=drag.get("data",{})
	var ok=preview_valid()
	cancel()
	if ok:host.change(leader,"relief",leader.relief,data,L10n.t("Перепривязать поверхность"))
	refresh()

func has_tilt_keys(kind):
	return leader.parameters.values().any(func(rule):return rule.get("channels",{}).has(kind))

func remove():
	if not is_visible_in_tree() or not host.workspace.layers.pose_lock_reason().is_empty():return
	if not leader_writable() or not leader.relief:return
	if has_tilt_keys("view") or has_tilt_keys("pitch"):
		status.text=L10n.pair("Сначала снимите ключи поворота и наклона опоры.","Remove the surface turn and tilt keys first.")
		return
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
	if view.editable:data.view=view.value
	if pitch.editable and (pitch.value or data.has("pitch")):data.pitch=pitch.value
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

func ink_input(e):
	if (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE) or (e is InputEventMouseButton and e.pressed and e.button_index==2):
		ink.button_pressed=false
		return true
	if not e is InputEventMouse:return false
	if not leader_writable() or not leader.relief.get("enabled",false):
		ink.button_pressed=false
		return true
	if e is InputEventMouseMotion:
		if drag:
			if not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):cancel()
			else:sample_ink(e.position)
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if e.pressed:
		cancel()
		var f=leader.surface_field()
		if not f.prepare(leader) or absf(xf().determinant())<0.000001:return true
		var color=host.pen.brush[1]
		if color.a<=0:color.a=1
		var width=host.pen.brush[2]
		drag={"node":leader,"field":f,"stamp":f.stamp,"xf":xf(),"color":color,"width":width if width>0 else 4.0,
			"fill":ink_color.color if closed_ink.button_pressed and fill_ink.button_pressed else Color.TRANSPARENT,
			"points":PackedVector2Array(),"screen":PackedVector2Array(),"end":false}
		sample_ink(e.position)
	elif drag:
		sample_ink(e.position,true)
		if drag and drag.points.size()>1:
			var stroke=drag
			cancel()
			if closed_ink.button_pressed:
				if stroke.points[0].is_equal_approx(stroke.points[-1]):stroke.points.resize(stroke.points.size()-1)
				if stroke.end or not can_close(stroke.points):
					status.text=L10n.pair("Нужен простой контур целиком внутри опоры. Штрих не добавлен.","Draw a simple loop inside the surface. Stroke not added.")
					return true
				stroke.points.append(stroke.points[0])
			var layer=host.item("Ink",null,true)
			layer.transform=leader.transform
			layer.z_index=leader.z_index
			layer.surface_target=leader
			var path=Contour.fresh({})
			path.closed=closed_ink.button_pressed
			path.fill=stroke.fill
			path.stroke=stroke.color
			path.width=stroke.width
			for p in stroke.points:path.curve.add_point(p)
			path.ensure_ids()
			layer.document=Contour.replace({"surface_local":true},path)
			host.add_tree(leader.get_parent(),layer,L10n.pair("Штрих на поверхности","Ink on surface"))
			decal=layer
			sync()
		else:cancel()
	return true

func can_close(points:PackedVector2Array)->bool:
	if points.size()<3 or not Art.Relief.simple(points):return false
	if Geometry2D.triangulate_polygon(points).is_empty():return false
	var loop=points.duplicate()
	loop.append(points[0])
	return Geometry2D.clip_polyline_with_polygon(loop,leader.relief.loop).is_empty()

# Sample in the posed mesh, store in the original silhouette. Stop at the
# first exit so a stroke cannot bridge a gap in a concave shape.
func sample_ink(pos,finish=false):
	var f=drag.field
	if drag.node!=leader or leader.surface_field()!=f or xf()!=drag.xf or not f.prepare(leader) or f.stamp!=drag.stamp:
		cancel()
		return
	if drag.end:return
	var screen=drag.screen
	var start=screen[-1] if screen.size() else pos
	var distance=start.distance_to(pos)
	if screen.size() and distance<(0.5 if finish else 2.0):return
	var steps=maxi(1,ceili(distance/4.0))
	var inv=drag.xf.affine_inverse()
	for i in range(1,steps+1):
		var q=start.lerp(pos,float(i)/steps)
		var p=cursor_material(f,inv*q)
		if not p.is_finite() or not Geometry2D.is_point_in_polygon(p,leader.relief.loop):
			drag.end=true
			if screen.is_empty():status.text=L10n.pair("Начните штрих внутри поверхности.","Start the stroke inside the surface.")
			break
		drag.points.append(p)
		screen.append(q)
	host.redraw_atelier()

func input(e):
	if drag.has("rebind"):
		if not preview_valid() or (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE) or (e is InputEventMouseButton and e.pressed and e.button_index==2):
			cancel()
			refresh()
			return true
		return e is InputEventMouse
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if ink.button_pressed:return ink_input(e)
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

var mesh_boundary_key=null
var mesh_boundary_edges=[]

func clipped_mesh_edges(f,loop):
	# Cache material intervals of each grid edge. Reproject exactly with pose,
	# instead of hiding the boundary band where relief height happens to be zero.
	var key=hash([loop,f.field.rest,f.field.triangles])
	if key==mesh_boundary_key:return mesh_boundary_edges
	mesh_boundary_key=key
	mesh_boundary_edges=[]
	var seen={}
	var ids=f.field.triangles
	for j in range(0,ids.size(),3):
		for k in 3:
			var a=ids[j+k]
			var b=ids[j+(k+1)%3]
			var edge=Vector2i(mini(a,b),maxi(a,b))
			if seen.has(edge):continue
			seen[edge]=true
			var pa=f.field.rest[a]
			var pb=f.field.rest[b]
			var d=pb-pa
			var length2=d.length_squared()
			if length2<0.00000001:continue
			for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([pa,pb]),loop):
				if piece.size()<2:continue
				mesh_boundary_edges.append([a,b,clampf((piece[0]-pa).dot(d)/length2,0,1),clampf((piece[-1]-pa).dot(d)/length2,0,1)])
	return mesh_boundary_edges

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if ink.button_pressed and drag.has("screen") and drag.screen.size()>1:
		# Ink samples use the camera at press. Display them in the live view.
		var view=overlay.gesture_view() if overlay.has_method("gesture_view") else Transform2D.IDENTITY
		if closed_ink.button_pressed:overlay.draw_dashed_line(view*drag.screen[-1],view*drag.screen[0],drag.color,1.5,5)
		overlay.draw_polyline(view*drag.screen,drag.color,maxf(1,drag.width*(view*drag.xf).x.length()),true)
	if host.edit_screen.active and is_visible_in_tree() and is_instance_valid(leader) and leader.is_visible_in_tree() and not host.workspace.layers.protected(leader) and is_instance_valid(shape) and leader.document.get("shapes",[]).has(shape):
		var path=host.canvas_for(leader)*shape.matrix*leader.contour(shape)
		if path.size()>1:overlay.draw_polyline(path,Color("65d9df",0.7),1.5,true)
		if not ink.button_pressed and is_instance_valid(decal) and decal.is_visible_in_tree() and not host.workspace.layers.protected(decal):
			for s in decal.document.get("shapes",[]):
				if not s.curve:continue
				path=host.canvas_for(decal)*s.matrix*decal.contour(s)
				if path.size()>1:overlay.draw_polyline(path,Color("fdb95d",0.7),1.5,true)
	if not active() and not ((mesh.button_pressed or markers.button_pressed) and leader_writable() and leader.relief):return
	var f=leader.surface_field()
	if not f.prepare(leader):return
	var transform=xf()
	if mesh.button_pressed:
		var lines=PackedVector2Array()
		for edge in clipped_mesh_edges(f,leader.relief.loop):
			var a=f.field.posed[edge[0]]
			var b=f.field.posed[edge[1]]
			lines.append(transform*a.lerp(b,edge[2]))
			lines.append(transform*a.lerp(b,edge[3]))
		if lines.size():overlay.draw_multiline(lines,Color("62dcea",0.32),1.0,true)
	if markers.button_pressed:
		var extent=maxf(0.001,minf(f.field.bounds.size.x,f.field.bounds.size.y)*0.26)
		for i in f.field.rest.size():
			if Geometry2D.is_point_in_polygon(f.field.rest[i],leader.relief.loop):
				var height=clampf(f.z[i]*f.gain/extent,0,1)
				overlay.draw_circle(transform*f.field.posed[i],2.7,Color("3ad6f8").lerp(Color("ff7e35"),height))
	if cursor.is_finite():overlay.draw_arc(cursor,radius.value,0,TAU,48,Color.WHITE,1.3,true)

func pick_at(pos):
	var nearest=-1
	var distance=12.0*EditorInterface.get_editor_scale()
	for i in decals.item_count:
		var n=decals.get_item_metadata(i)
		if decals.is_item_disabled(i) or not writable(n):continue
		var outlines=[]
		if n.has_method("image_outline"):
			var outline=host.canvas_for(n)*n.image_outline()
			if outline.size()>1:
				outline.append(outline[0])
				outlines.append(outline)
		for s in n.document.get("shapes",[]):
			if s.curve:outlines.append(host.canvas_for(n)*s.matrix*n.contour(s))
		for path in outlines:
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
