@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const MeshData=preload("../runtime/weighted_mesh.gd")
const Silhouette=preload("silhouette.gd")
const ID=MeshData.ID
var host
var panel:=VBoxContainer.new()
var name_tag:=Label.new()
var hint:=Label.new()
var pick:=MenuButton.new()
var channel:=OptionButton.new()
var density:=SpinBox.new()
var radius:=SpinBox.new()
var power:=SpinBox.new()
const ExactWeights=preload("vertex_weights.gd")
var exact=ExactWeights.new()
var points=preload("mesh_points.gd").new()
var cage_pose=preload("mesh_pose.gd").new()
var paint:=Button.new()
var grid:=CheckBox.new()
var heat:=CheckBox.new()
var target
var bones:Array=[]
var before:Dictionary={}
var brush_owner
var reference:PackedVector2Array
var cursor:=Vector2.INF
var last:=Vector2.ZERO
var brush_button:=0
var active_id=""
var last_key:=""
var prepared:=false
var pose_button: Button
var draft_button:=Button.new()
var draft:=PackedVector2Array()
var draft_owner
var draft_cursor:=Vector2.INF

func button(row,title,cb):
	var b=Button.new()
	b.text=title
	b.pressed.connect(cb)
	row.add_child(b)
	return b

func spin(row,control,title,minimum,maximum,value):
	var l=Label.new()
	l.text=title
	row.add_child(l)
	control.min_value=minimum
	control.max_value=maximum
	control.value=value
	control.custom_minimum_size.x=76
	row.add_child(control)

func setup(plugin):
	host=plugin
	var row := HFlowContainer.new()
	panel.add_child(row)
	name_tag.custom_minimum_size.x=125
	name_tag.clip_text=true
	row.add_child(name_tag)
	pick.text=L10n.t("Кости ▾")
	row.add_child(pick)
	pick.get_popup().hide_on_checkable_item_selection=false
	pick.get_popup().index_pressed.connect(func(i):
		var menu=pick.get_popup()
		menu.set_item_checked(i,not menu.is_item_checked(i))
		hint.text=L10n.t("Для изменения состава нажмите «Сетка»"))
	var resolution := HBoxContainer.new()
	row.add_child(resolution)
	spin(resolution, density, L10n.t("Плотность"), 4, 48, 22)
	button(row,L10n.t("Сетка"),func():build(false)).tooltip_text=L10n.t("Создать или перестроить с сохранением весов")
	button(row,L10n.t("По контуру"),func():build(false,true)).tooltip_text=L10n.t("Построить заново по силуэту, перенести температуру. Ручные точки будут заменены.")
	button(row,L10n.pair("4 угла","4 corners"),build_quad).tooltip_text=L10n.pair("Простая сетка вокруг рисунка: четыре вершины, два треугольника.","Start with four corners and two triangles around the artwork.")
	draft_button.text=L10n.pair("Вручную","Manual")
	draft_button.toggle_mode=true
	draft_button.toggled.connect(toggle_draft)
	draft_button.tooltip_text=L10n.pair("Расставьте границу на холсте. Enter или первый узел завершает; Esc отменяет.","Click boundary vertices on the canvas. Enter or first vertex finishes; Esc cancels.")
	row.add_child(draft_button)
	button(row,L10n.t("Автовеса"),func():build(true)).tooltip_text=L10n.t("Заново распределить веса по расстоянию до костей")
	button(row,L10n.t("Снять"),clear_mesh)
	pose_button = button(row, L10n.t("Поза"), show_pose)
	button(row,L10n.t("В исходную"),reset_pose)
	var tools=HFlowContainer.new()
	panel.add_child(tools)
	paint.text=L10n.pair("Веса · кисть","Weights · brush")
	paint.toggle_mode=true
	paint.toggled.connect(toggle)
	points.button.text=L10n.pair("Основа · узлы","Rest · nodes")
	points.button.toggle_mode=true
	points.button.disabled=true
	points.button.toggled.connect(func(on):
		if on:
			stop()
			if not available() or not target.field or target.field.rings.is_empty() or target.field.pose_active or target.field.key_track:return
			host.stop_drawing()
			host.stop_move()
			host.rig.select(host.rig.OFF)
			points.button.set_pressed_no_signal(true)
			report()
		else:stop()
		host.redraw_atelier())
	tools.add_child(points.button)
	cage_pose.button.text=L10n.pair("Поза · изгиб","Pose · bend")
	cage_pose.button.toggle_mode=true
	cage_pose.button.disabled=true
	cage_pose.button.toggled.connect(func(on):
		stop()
		if on and available() and target.field and not target.field.rings.is_empty():
			host.stop_drawing()
			host.stop_move()
			host.rig.select(host.rig.OFF)
			cage_pose.button.set_pressed_no_signal(true)
			cage_pose.keys.sync(self)
			report()
		host.redraw_atelier())
	tools.add_child(cage_pose.button)
	cage_pose.handles.setup(panel,host)
	cage_pose.setup(self)
	cage_pose.handles.move_button.pressed.connect(cage_pose.numeric_move.bind(self))
	cage_pose.handles.bar.hide()
	cage_pose.button.toggled.connect(func(_on):cage_pose.handles.bar.visible=cage_pose.button.button_pressed)
	cage_pose.reset.text=L10n.t("Сброс изгиба")
	cage_pose.reset.tooltip_text=L10n.t("Сбрасывает только сдвиги вершин общей сетки, не кости, ключи, форму основы или карты весов.")
	cage_pose.reset.disabled=true
	cage_pose.reset.pressed.connect(reset_cage)
	tools.add_child(cage_pose.reset)
	tools.add_child(paint)
	exact.setup(self,tools)
	channel.custom_minimum_size.x=142
	channel.fit_to_longest_item=false
	tools.add_child(channel)
	channel.item_selected.connect(func(_i):
		cancel()
		active_id=selected_id()
		exact.describe(self)
		host.redraw_atelier())
	spin(tools,radius,L10n.t("Радиус"),3,350,48)
	spin(tools,power,L10n.t("Сила %"),1,100,45)
	for item in [heat,grid]:
		item.text=L10n.t("Цвет") if item==heat else L10n.t("Рёбра")
		item.button_pressed=true
		item.toggled.connect(func(_v):host.redraw_atelier())
		tools.add_child(item)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y=36
	panel.add_child(hint)
	plugin.workspace.add_page(panel,L10n.t("Веса"))
	panel.visibility_changed.connect(func():
		if not panel.is_visible_in_tree():stop()
		else:sync())

func close():
	stop()
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func selected_id():
	return channel.get_item_metadata(channel.selected) if channel.selected>=0 else ""

func editing():
	return draft_button.button_pressed or exact.mode.button_pressed or paint.button_pressed or points.button.button_pressed or cage_pose.button.button_pressed

func stop():
	clear_draft()
	exact.stop()
	cage_pose.stop(self)
	cage_pose.keys.reset()
	cage_pose.button.set_pressed_no_signal(false)
	cage_pose.handles.bar.hide()
	points.cancel()
	points.button.set_pressed_no_signal(false)
	cancel()
	paint.set_pressed_no_signal(false)
	cursor=Vector2.INF
	host.redraw_atelier()

# Multiple selected folders can share the existing silhouette skin owner only
# when the chosen descendants exactly cover an existing common artistic group.
# We do not reparent drawings or deform unselected sibling artwork silently.
func art_cover(n):
	var result=[]
	if n is Art and n.is_visible_in_tree():result.append(n)
	for a in n.find_children("*","Node2D",true,false):
		if a is Art and a.is_visible_in_tree():result.append(a)
	return result

func selection_owner():
	var roots=host.picking.roots
	if roots.size()<2:return null
	if roots.any(func(n):return not is_instance_valid(n) or not n is Layer or host.workspace.layers.protected(n,true)):return null
	var selected={}
	for n in roots:
		for a in art_cover(n):selected[a]=true
	if selected.is_empty():return null
	var candidate=roots[0].get_parent()
	while candidate is Layer:
		if roots.all(func(n):return candidate.is_ancestor_of(n)):
			var all=art_cover(candidate)
			if all.size()==selected.size() and all.all(func(a):return selected.has(a)) and not host.workspace.layers.protected(candidate,true):return candidate
			return null
		candidate=candidate.get_parent()
	return null

func prepare_selection():
	if host.picking.roots.size()<2:return true
	var owner=selection_owner()
	if not owner:
		host.workspace.layers.status.text=L10n.t("Общая сетка требует полного набора рисунков одной существующей папки. Выберите папку или все её видимые части.")
		return false
	host.focus(owner)
	return true

func available():
	return not host.group_keys.active and is_instance_valid(target) and target.is_inside_tree() and not host.workspace.layers.protected(target,true) and is_instance_valid(host.rig.root) and host.rig.root.is_ancestor_of(target)

func mesh_lock_reason(node) -> String:
	var blocker=host.workspace.layers.protection_source(node,true)
	if blocker:
		return L10n.pair("Сетка защищена · %s","Mesh protected · %s") % blocker.name
	return ""

func sync():
	var root=host.rig.root
	var selected=host.chosen
	var next=null
	if is_instance_valid(root):
		if selected is Layer:
			next=selected.skin_owner()
			if next==null:next=selected
		elif available():next=target
		else:
			var units=[]
			for c in root.get_children():
				if c is Layer:units.append(c)
			if units.size()==1:next=units[0]
	if next!=target:
		stop()
		target=next
		active_id=""
		prepared=false
	var menu=pick.get_popup()
	var current=host.rig.bones()
	var key=str(current.map(func(b):return [b.get_instance_id(),b.name,b.get_meta(ID,"")]))
	if available() and target.field:key+=str([target.field.maps.keys(),target.field.cells])
	if available() and target.field:key+=str([target.field.rings.size(),target.field.rest.size(),target.skin_data.has("pose_offsets"),target.skin_data.has("pose_keys")])
	cage_pose.keys.sync(self)
	var lock=mesh_lock_reason(target)
	if is_instance_valid(target):key+=str(target.name)
	key+=lock
	if key==last_key and prepared:
		exact.describe(self)
		if points.button.button_pressed or cage_pose.button.button_pressed:report()
		return
	prepared=true
	last_key=key
	bones=current
	menu.clear()
	channel.clear()
	name_tag.text=str(target.name) if is_instance_valid(target) else L10n.t("Нет рисунка")
	name_tag.tooltip_text=(L10n.pair("Владелец сетки · %s","Mesh owner · %s")%name_tag.text) if lock.is_empty() else lock
	var mesh=target.field if available() else null
	if mesh:density.value=maxi(mesh.cells.x,mesh.cells.y)
	for i in bones.size():
		var b=bones[i]
		var id=b.get_meta(ID,"")
		menu.add_check_item(str(b.name),i)
		menu.set_item_checked(i,mesh==null or mesh.maps.is_empty() or mesh.maps.has(id))
		menu.set_item_tooltip(i,str(root.get_path_to(b)))
		if mesh and mesh.maps.has(id):
			channel.add_item(str(b.name))
			channel.set_item_metadata(channel.item_count-1,id)
			if active_id==id:channel.select(channel.item_count-1)
	paint.disabled=not mesh or channel.item_count<2
	exact.mode.disabled=paint.disabled
	paint.tooltip_text=lock if lock else (L10n.pair("Назначьте сетке хотя бы две кости.","Assign at least two bones to the mesh.") if paint.disabled else L10n.pair("Распределить веса между костями","Paint bone weights"))
	if mesh and mesh.key_track:points.button.tooltip_text=cage_pose.keys.topology_lock()
	else:points.button.tooltip_text=lock if lock else (L10n.pair("Сначала сбросьте изгиб сетки.","Reset the mesh pose first.") if mesh and target.skin_data.has("pose_offsets") else L10n.t("Топология основы: изменить/добавить/удалить вершину. Это не деформация рисунка."))
	cage_pose.button.tooltip_text=lock if lock else (L10n.pair("Сначала создайте силуэтную сетку.","Create a silhouette mesh first.") if not mesh or mesh.rings.is_empty() else L10n.pair("Тяните узлы или место внутри треугольника.","Drag a vertex or a point inside a triangle."))
	if exact.mode.disabled:exact.stop()
	active_id=selected_id()
	points.button.disabled=not mesh or mesh.rings.is_empty() or target.skin_data.has("pose_offsets") or mesh.key_track!=null
	cage_pose.button.disabled=not mesh or mesh.rings.is_empty()
	cage_pose.reset.disabled=not mesh or mesh.key_track!=null or not target.skin_data.has("pose_offsets")
	if cage_pose.button.disabled and cage_pose.button.button_pressed:stop()
	if (paint.disabled and paint.button_pressed) or (points.button.disabled and points.button.button_pressed):stop()
	if points.button.button_pressed or cage_pose.button.button_pressed:
		report()
		return
	if lock:hint.text=lock
	elif not available():hint.text=L10n.t("Выберите импортированный SVG, папку или векторный рисунок в дереве.")
	elif mesh and channel.item_count<mesh.maps.size():hint.text=L10n.t("Не найдена кость. Проверьте назначение и перестройте сетку.")
	elif bones.is_empty():hint.text=L10n.t("Можно создать сетку без костей. Затем выберите «Новая цепь», нарисуйте кости и нажмите «Сетка» ещё раз.")
	elif mesh and mesh.maps.is_empty():hint.text=L10n.t("Сетка готова. Отметьте кости и нажмите «Сетка» для назначения.")
	elif mesh:report()
	else:hint.text=L10n.t("Отметьте кости галочками и нажмите «Сетка». Для кисти нужны хотя бы две.")

func report():
	if not available() or not target.field:return
	var m=target.field
	var status=L10n.t("%d вершин · %d треуг.   ") % [m.rest.size(),m.triangles.size()/3]
	if m.missing:status+=L10n.t("Нет кости. Обновите назначение. ")
	if m.safety<1.0:status+=L10n.t("Перегиб · влияние ограничено до %d%%. ") % roundi(m.safety*100)
	if exact.mode.button_pressed:
		hint.text=status+L10n.pair("Щелчок или рамка выделяет вершины. Shift меняет выбор. Золотые вершины защищены.","Click or drag a box to select vertices. Shift toggles selection. Gold vertices are protected.")
		return
	if cage_pose.button.button_pressed:
		hint.text=status+L10n.pair("Тяните узел или внутри грани · Shift — выделить · ПКМ/Esc — отменить","Drag a vertex or inside a face · Shift selects · RMB/Esc cancels")
		var issue=cage_pose.keys.update_status(self)
		if issue:hint.text=issue
		if cage_pose.clipped:hint.text=L10n.pair("Предел изгиба · треугольник складывается. Потяните назад или увеличьте радиус.","Bend limit · triangle would fold. Drag back or increase radius.")
		return
	if points.button.button_pressed:
		hint.text=status+L10n.t("ЛКМ внутри или на краю — добавить · тянуть — двигать · ПКМ — удалить · Esc — отменить")+L10n.pair(" · Ctrl+ЛКМ — поменять внутреннее ребро"," · Ctrl+LMB flips a diagonal")
		return
	hint.text=status+(L10n.t("ЛКМ добавить · ПКМ стереть · Shift сгладить · Esc отменить") if m.maps.size()>1 else L10n.t("Для кисти назначьте ещё одну кость."))

func conflicts():
	var n=target
	while n is Layer:
		if is_instance_valid(n.driver) or (n!=target and n.field):return true
		n=n.get_parent()
	for c in target.find_children("*","Node2D",true,false):
		if c is Layer and (c.field or is_instance_valid(c.driver)):return true
	return false

func clear_draft():
	if draft_owner != null and host.edit_screen.active:
		hint.text = L10n.pair("Граница сетки отменена.", "Mesh outline cancelled.")
	draft_button.set_pressed_no_signal(false)
	draft.clear()
	draft_owner=null
	draft_cursor=Vector2.INF

func can_start_manual():
	if not available():return false
	if target.field or not target.skin_data.is_empty():
		hint.text=L10n.pair("Сетка уже существует. Правьте основу; для новой сетки сначала явно снимите старую.","A mesh already exists. Edit rest nodes, or explicitly remove the old mesh first.")
		return false
	if conflicts():
		hint.text=L10n.t("Уберите жёсткую привязку или вложенную сетку перед назначением.")
		return false
	return true

func build_quad():
	if not can_start_manual():return
	stop()
	var box=host.frame.geometry_bounds(target,false,true)
	if box==null:return
	box=box.grow(maxf(maxf(box.size.x,box.size.y)*0.02,0.5))
	build_manual(PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]))

func toggle_draft(on):
	if on and not can_start_manual():
		draft_button.set_pressed_no_signal(false)
		return
	stop()
	if not on:return
	host.stop_drawing()
	host.stop_move()
	host.rig.select(host.rig.OFF)
	draft_button.set_pressed_no_signal(true)
	draft_owner=target
	hint.text=L10n.pair("ЛКМ — граница, первый узел или Enter — завершить; ПКМ — убрать последний; Esc — отменить.","LMB places boundary nodes; first node or Enter finishes; RMB removes last; Esc cancels.")
	host.redraw_atelier()

func build_manual(poly:PackedVector2Array):
	if not can_start_manual() or poly.size()<3:return false
	var m=Silhouette.new()
	m.vertices=poly.duplicate()
	var ring=PackedInt32Array()
	for i in poly.size():ring.append(i)
	m.rings.append(ring)
	if not m.triangulate():
		hint.text=m.error
		return false
	build(false,false,m)
	return true

func finish_draft() -> bool:
	if not draft_button.button_pressed or draft_owner != target or not available():
		return false
	if draft.size() < 3:
		hint.text = L10n.pair("Нужно хотя бы три вершины. ЛКМ добавляет точку, Esc отменяет.", "At least three vertices are needed. Click to add one, Esc cancels.")
		return false
	return build_manual(draft.duplicate()) and is_instance_valid(target) and target.field != null


func draft_input(e):
	if draft_owner!=target or not available():
		stop()
		return false
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:stop();return true
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			finish_draft()
			return true
		if e.keycode==KEY_BACKSPACE:
			if not draft.is_empty():draft.resize(draft.size()-1)
			host.redraw_atelier()
			return true
	if e is InputEventMouseMotion:
		draft_cursor=e.position
		host.redraw_atelier()
		return false
	if not e is InputEventMouseButton or e.button_index not in [1,2]:return false
	if not e.pressed:return true
	if e.button_index==2:
		if not draft.is_empty():draft.resize(draft.size()-1)
	elif draft.size()>=3 and (xf()*draft[0]).distance_to(e.position)<9*Giz.scale_ui():
		finish_draft()
	else:
		var tr=xf()
		if absf(tr.determinant())>0.000001:
			var p=tr.affine_inverse()*e.position
			if draft.is_empty() or (tr*draft[-1]).distance_to(e.position)>2:draft.append(p)
	host.redraw_atelier()
	return true

func build(auto_weights,retrace=false,manual=null):
	stop()
	if not available():return
	if conflicts():
		hint.text=L10n.t("Уберите жёсткую привязку или вложенную сетку перед назначением.")
		return
	# Match Silhouette's rest coordinates even while previewing a bent pose.
	var box=host.frame.geometry_bounds(target,false,true)
	if box==null:
		hint.text=L10n.t("Не найден видимый контур.")
		return
	var selected=[]
	for i in bones.size():
		if pick.get_popup().is_item_checked(i) and is_instance_valid(bones[i]):selected.append(bones[i])
	if selected.is_empty() and (auto_weights or (target.field and not target.field.maps.is_empty())):
		hint.text=L10n.t("Отметьте хотя бы одну кость.")
		return
	var maximum=maxf(box.size.x,box.size.y)
	box=box.grow(maxf(maximum*0.02,0.5))
	var cells=Vector2i((box.size*density.value/maxf(box.size.x,box.size.y)).round()).max(Vector2i(3,3))
	var m=MeshData.new()
	var data={"bounds":box,"cells":cells,"maps":{}}
	var mesh=Silhouette.new()
	var old=target.field
	var preserve=manual==null and old and not old.rings.is_empty() and not retrace and maxi(old.cells.x,old.cells.y)==int(density.value)
	var protected=target.skin_data.get("protected_weights",{})
	if old and protected:
		var retained=selected.map(func(b):return b.get_meta(ID,""))
		if not preserve or old.maps.keys().any(func(id):return not id in retained):
			hint.text=L10n.pair("Для смены топологии или удаления костей сначала снимите защиту весов.","Unprotect weights before changing topology or removing bones.")
			return
	if old and old.key_track and not preserve:
		hint.text=cage_pose.keys.topology_lock()
		return
	if old and target.skin_data.has("pose_offsets") and not preserve:
		hint.text=L10n.t("Сначала сбросьте деформацию сетки: новый силуэт меняет её топологию.")
		return
	if preserve:
		data=target.skin_data.duplicate(true)
		data.maps={}
		data.erase("order")
	else:
		if manual!=null:
			mesh=manual
			for v in mesh.vertices:box=box.expand(v)
			data.bounds=box
		elif not mesh.build(target,maximum/density.value):
			hint.text=mesh.error
			push_warning(mesh.error)
			return
		mesh.write(data)
	m.configure(data)
	if selected.is_empty():
		host.change(target,"skin_data",target.skin_data,data,L10n.t("Сетка без костей"))
		prepared=false
		sync()
		host.redraw_atelier()
		return
	var maps:Dictionary={}
	var segments=[]
	var ids=[]
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Автовеса") if auto_weights else L10n.t("Сетка рисунка"),UndoRedo.MERGE_DISABLE,target)
	for b in selected:
		var id=b.get_meta(ID,"")
		if id=="":
			id=Resource.generate_scene_unique_id()+"_"+str(b.get_instance_id())
			h.add_do_method(b,"set_meta",ID,id)
			h.add_undo_method(b,"remove_meta",ID)
		ids.append(id)
		var xf=MeshData.rest_frame(b,host.rig.root)
		segments.append([xf.origin,xf*host.rig.local_tip(b)])
		var arr=PackedFloat32Array()
		arr.resize(m.rest.size())
		maps[id]=arr
	var space=target.frame(target)
	var softness=maxf(1.0,maximum*0.08*sqrt(absf(space.determinant())))
	for i in m.rest.size():
		if preserve and ExactWeights.pinned(target.skin_data,i):
			for id in ids:
				if old.maps.has(id):maps[id][i]=old.maps[id][i]
			continue
		var p=m.rest[i]
		var total=0.0
		if old and not auto_weights:
			for id in ids:
				if not old.maps.has(id):continue
				maps[id][i]=old.maps[id][i] if preserve else clampf(old.sampled(old.maps[id],p),0,1)
				total+=maps[id][i]
		if total<0.000001:
			total=0.0
			var q=space*p
			for j in ids.size():
				var v=segments[j]
				var near=Geometry2D.get_closest_point_to_segment(q,v[0],v[1])
				var influence=1.0/(1.0+q.distance_squared_to(near)/(softness*softness))
				maps[ids[j]][i]=influence
				total+=influence
		for id in ids:maps[id][i]/=total
	data.maps=maps
	data.order=ids
	h.add_do_property(target,"skin_data",data)
	h.add_undo_property(target,"skin_data",target.skin_data)
	h.commit_action()
	prepared=false
	sync()
	report()
	if ids.size()>1:paint.button_pressed=true

func reset_cage():
	stop()
	if not available() or not target.field or target.field.key_track or not target.skin_data.has("pose_offsets"):return
	var data=target.skin_data.duplicate(true)
	data.erase("pose_offsets")
	host.change(target,"skin_data",target.skin_data,data,L10n.t("Сброс деформации сетки"))
	prepared=false
	sync()
	report()

func clear_mesh():
	stop()
	if available() and target.field:
		if target.field.key_track:
			hint.text=cage_pose.keys.topology_lock()
			return
		host.change(target,"skin_data",target.skin_data,{},L10n.t("Снять сетку"))

func show_pose():
	stop()
	host.stop_drawing()
	host.stop_move()
	host.rig.select(host.rig.POSE)
	host.redraw_atelier()

func reset_pose():
	if not available() or not target.field:return
	stop()
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Исходная поза"),UndoRedo.MERGE_DISABLE,target)
	for b in bones:
		if target.field.maps.has(b.get_meta(ID,"")):
			h.add_do_property(b,"transform",b.rest)
			h.add_undo_property(b,"transform",b.transform)
	h.commit_action()

func toggle(on):
	exact.stop()
	cage_pose.stop(self)
	cage_pose.keys.reset()
	cage_pose.button.set_pressed_no_signal(false)
	cage_pose.handles.bar.hide()
	if not on:
		stop()
		return
	if not available() or not target.field:
		stop()
		return
	host.stop_drawing()
	host.stop_move()
	host.rig.select(host.rig.OFF)
	points.cancel()
	points.button.set_pressed_no_signal(false)
	active_id=selected_id()
	report()
	host.redraw_atelier()

func xf():
	return host.canvas_for(target)

func cancel():
	if before.is_empty():return
	if is_instance_valid(brush_owner):brush_owner.skin_data=before
	brush_owner=null
	before={}
	brush_button=0
	host.redraw_atelier()

func dab(p,blur):
	var m=target.field
	var keys=m.order
	var a=m.maps[active_id]
	var prior=a.duplicate()
	for i in reference.size():
		if ExactWeights.pinned(target.skin_data,i):continue
		var dist:float=p.distance_to(reference[i])
		if dist>=radius.value:continue
		var goal=0.0 if brush_button==2 else 1.0
		if blur:
			var sum=0.0
			var num=0
			for j in m.adjacent[i]:
				sum+=prior[j]
				num+=1
			goal=sum/maxi(num,1)
		var value=clampf(lerpf(a[i],goal,power.value*0.01*(1.0-smoothstep(0,radius.value,dist))),0,1)
		var rest=0.0
		for id in keys:
			if id!=active_id:rest+=m.maps[id][i]
		for id in keys:
			if id==active_id:continue
			m.maps[id][i]=(1.0-value)*(m.maps[id][i]/rest if rest>0.00001 else 1.0/(keys.size()-1))
		m.maps[active_id][i]=value
		a[i]=value

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if draft_button.button_pressed:return draft_input(e)
	if exact.mode.button_pressed:return exact.input(self,e)
	if cage_pose.button.button_pressed:
		if not available() or not target.field:stop()
		else:return cage_pose.input(self,e)
	if points.button.button_pressed and available() and target.field:return points.input(self,e)
	if not paint.button_pressed or not available() or not target.field:
		cancel()
		return false
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if before.is_empty():stop()
			else:cancel()
			return true
		if e.ctrl_pressed and e.keycode==KEY_Z:cancel()
	if not e is InputEventMouse:return false
	cursor=e.position
	if e is InputEventMouseButton and e.button_index in [1,2]:
		if e.pressed:
			if not before.is_empty():return true
			if not target.field.maps.has(active_id):return false
			before=target.skin_data
			brush_owner=target
			target.skin_data=before.duplicate(true)
			reference=xf()*target.field.posed
			brush_button=e.button_index
			last=cursor
			dab(cursor,e.shift_pressed)
		elif not before.is_empty() and e.button_index==brush_button:
			var old=before
			brush_owner=null
			before={}
			brush_button=0
			host.change(target,"skin_data",old,target.skin_data,L10n.t("Мазок весов"))
		else:return true
	elif e is InputEventMouseMotion:
		if not before.is_empty():
			if not e.button_mask & (1 << (brush_button-1)):
				cancel()
				return true
			var count=maxi(1,ceili(last.distance_to(cursor)/maxf(2,radius.value*0.2)))
			for i in count:dab(last.lerp(cursor,float(i+1)/count),e.shift_pressed)
			last=cursor
		else:
			host.redraw_atelier()
			return false
	else:return false
	target.update_skin(true)
	report()
	host.redraw_atelier()
	return true

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if draft_button.button_pressed and draft_owner==target and available():
		var pts=xf()*draft
		if pts.size()>1:overlay.draw_polyline(pts,Color("ffe2a5"),1.5,true)
		for v in pts:Giz.knob(overlay,v,Giz.HOT,false,false,true)
		if pts.size()>0 and draft_cursor.is_finite():overlay.draw_dashed_line(pts[-1],draft_cursor,Color("ffe2a5"),1.5,4)
		return
	if not available() or not target.field:return
	var m=target.field
	if not editing() and (not panel.is_visible_in_tree() or m.maps.size()>1):return
	var pts=xf()*m.posed
	if heat.button_pressed and editing() and m.maps.has(active_id):
		var values=m.maps[active_id]
		var colors=PackedColorArray()
		for w in values:
			var color=Color("205ee2").lerp(Color("20e5b3"),w*2) if w<0.5 else Color("20e5b3").lerp(Color("ff4d21"),w*2-1)
			color.a=0.5
			colors.append(color)
		for j in range(0,m.triangles.size(),3):
			var idx=m.triangles
			var a=idx[j]
			var b=idx[j+1]
			var c=idx[j+2]
			overlay.draw_polygon(PackedVector2Array([pts[a],pts[b],pts[c]]),PackedColorArray([colors[a],colors[b],colors[c]]))
	if grid.button_pressed:
		# One batched draw for unique mesh edges, including shared diagonals.
		var lines=PackedVector2Array()
		for edge in m.edges:
			lines.append(pts[edge.x])
			lines.append(pts[edge.y])
		var sparse=cage_pose.button.button_pressed and cage_pose.handles.level.selected!=cage_pose.handles.DETAIL
		if not lines.is_empty():overlay.draw_multiline(lines,Color(0.06,0.14,0.23,0.26 if sparse else 0.65),Giz.scale_ui(),true)
	exact.draw(self,overlay,pts)
	if cage_pose.button.button_pressed:
		cage_pose.draw(self,overlay,pts)
		return
	if points.button.button_pressed:
		points.draw(overlay,pts,m)
		return
	if not paint.button_pressed:return
	for b in bones:
		if not is_instance_valid(b) or b.get_meta(ID,"")!=active_id:continue
		var x=host.canvas_for(b)
		overlay.draw_line(x.origin,x*host.rig.local_tip(b),Color.WHITE,3,true)
	if cursor.is_finite():
		overlay.draw_arc(cursor,radius.value,0,TAU,48,Color.WHITE,1.5,true)
