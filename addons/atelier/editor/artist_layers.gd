@tool
extends RefCounted

const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
var host
var dock=EditorDock.new()
var box=VBoxContainer.new()
var list=Tree.new()
var context=PopupMenu.new()
var status=Label.new()
var note=Label.new()
var header=Label.new()
var open_button:Button
var earlier:Button
var later:Button
var edit_button:Button
var fill_button:Button
var pick_button:Button
var help_button:MenuButton
var scene
var items={}
var rows=[]
var order=[]
var selected=[]
var signature=[]
var commands=[]
var context_groups={}
var syncing=false
var queued=false
var pending_selection=false
var alive=false
var primitive_mode=""
var primitive_drag=false
var primitive_start=Vector2.ZERO
var primitive_end=Vector2.ZERO
var primitive_scene

func toolbar(plugin):
	host=plugin
	open_button=host.button("Слои",show)
	open_button.icon=host.workspace.icon("CanvasLayer")
	open_button.tooltip_text="Художественные слои Atelier · отдельно от дерева Godot"

func setup():
	dock.name="AtelierArtwork"
	dock.title="Слои Atelier"
	dock.dock_icon=host.workspace.icon("CanvasLayer")
	dock.default_slot=EditorDock.DOCK_SLOT_LEFT_UR
	dock.add_child(box)
	header.text="Слои Atelier · верхние ближе к зрителю"
	box.add_child(header)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	var add=button(bar,"+ Линия","Новая открытая линия: без заливки",run.bind("line"))
	button(bar,"+ Контур","Замкнутый контур без заливки",run.bind("outline"))
	button(bar,"+ Форма","Замкнутый контур с заливкой и штрихом",run.bind("form"))
	add.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var style_bar=HBoxContainer.new()
	box.add_child(style_bar)
	var shapes=MenuButton.new()
	shapes.text="Фигуры"
	shapes.tooltip_text="Прямоугольник или эллипс · протяните рамку на холсте"
	shapes.get_popup().add_item("Прямоугольник",0)
	shapes.get_popup().add_item("Эллипс",1)
	shapes.get_popup().id_pressed.connect(func(id):run("rectangle" if id==0 else "ellipse"))
	style_bar.add_child(shapes)
	fill_button=button(style_bar,"Заливка","Включить / выключить заливку выбранного замкнутого контура, не меняя точки",toggle_fill)
	fill_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	earlier=button(style_bar,"↑","Поднять перед соседним рисунком, не меняя родителя",shift_layer.bind(-1))
	later=button(style_bar,"↓","Опустить за соседний рисунок, не меняя родителя",shift_layer.bind(1))
	var direct=HBoxContainer.new()
	box.add_child(direct)
	pick_button=button(direct,"Выбор","Щёлкайте по рисункам прямо в 2D; Shift добавляет",run.bind("pick"))
	edit_button=button(direct,"Узлы","Править выбранный контур. Щелчок по другому рисунку переключает узлы.",run.bind("nodes"))
	help_button=MenuButton.new()
	help_button.text="Инструменты…"
	help_button.tooltip_text="Короткие маршруты действий для выбранного рисунка"
	direct.add_child(help_button)
	button(direct,"Warp","Общая сетка для выбранного рисунка или группы/групп",run.bind("warp"))
	var actions=help_button.get_popup()
	for group in [
		["Кости / сетка","HelpBones",[["Создать цепь","chain"],["Тянуть сустав / конец","joint"],["Привязать рисунок","bind"],["Повернуть позу","pose"],["Сетка и веса","weights"]]],
		["Связи / маски","HelpLinks",[["Влияния / приоритеты","fx"],["Скользящий шов","slide"],["Стыки","joins"],["Автопатч","patch"]]],
		["Кисти температуры","HelpPaint",[["Шов","seam"],["Warp","linewarp"],["Кости","linebone"],["Физика","physics"]]],
		["Ключи / движение","HelpMotion",[["Ключи формы","keys"],["Групповой ключ","group_keys"],["Поле XY","xy"],["Моторчики","motors"]]]]:
		var popup=PopupMenu.new()
		popup.name=group[1]
		actions.add_child(popup)
		actions.add_submenu_item(group[0],group[1])
		for a in group[2]:
			popup.add_item(a[0])
			popup.set_item_metadata(popup.item_count-1,a[1])
		popup.index_pressed.connect(help_action.bind(popup))
	list.columns=2
	list.set_column_expand(0,true)
	list.set_column_expand(1,false)
	list.set_column_custom_minimum_width(1,56)
	list.hide_root=true
	list.select_mode=Tree.SELECT_MULTI
	list.allow_rmb_select=true
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y=90
	box.add_child(list)
	status.autowrap_mode=TextServer.AUTOWRAP_OFF
	status.clip_text=true
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	status.add_theme_color_override("font_color",Color("69dfc4"))
	box.add_child(status)
	note.autowrap_mode=TextServer.AUTOWRAP_OFF
	note.clip_text=true
	note.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(note)
	status.draw.connect(func():status.tooltip_text=status.text)
	note.draw.connect(func():note.tooltip_text=note.text)
	list.multi_selected.connect(on_multi)
	list.item_mouse_selected.connect(on_mouse)
	list.button_clicked.connect(on_layer_button)
	context.id_pressed.connect(on_command)
	for key in ["ArtistCreate","ArtistRig","ArtistBrush","ArtistKeys"]:
		var sub=PopupMenu.new()
		sub.name=key
		context.add_child(sub)
		sub.id_pressed.connect(on_command)
		context_groups[key]=sub
	host.menu.add_child(context)
	host.add_dock(dock)
	dock.visibility_changed.connect(schedule)
	alive=true
	schedule()
	if "--workshop" in OS.get_cmdline_user_args():open_workshop.call_deferred()

func open_workshop():
	# The launcher runs asynchronously during editor layout restoration. Do
	# not steal a different scene or an author's active grouped transaction.
	var first_scene_id=0
	for i in 45:
		if not alive:return
		var current=EditorInterface.get_edited_scene_root()
		var current_id=current.get_instance_id() if is_instance_valid(current) else 0
		if first_scene_id!=0 and current_id!=first_scene_id:return
		if current_id!=0:first_scene_id=current_id
		await host.get_tree().process_frame
	if not alive or host.group_keys.active or host.workspace.key_held():return
	var current=EditorInterface.get_edited_scene_root()
	if first_scene_id!=0 and (not is_instance_valid(current) or current.get_instance_id()!=first_scene_id):return
	# Godot can detach a dock during loading/rebuilding layout. The launch
	# helper must not call make_visible on a detached node; manual show()
	# remains available via the normal Layers button and dock menu.
	if not is_instance_valid(dock) or not dock.is_inside_tree():return
	EditorInterface.set_main_screen_editor("2D")
	if not dock.is_inside_tree():return
	show()
	host.workspace.run("pick")

func button(parent,caption,tip,fn):
	var b=Button.new()
	b.text=caption
	b.tooltip_text=tip
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func show():
	host.workspace.enabled.button_pressed=true
	dock.make_visible()
	schedule()

func enabled_changed(on):
	open_button.visible=on
	if alive and not on:
		context.hide()
		dock.close()

func close():
	alive=false
	host.remove_dock(dock)
	dock.queue_free()
	context.queue_free()

func help_action(i,popup):
	if i>=0 and i<popup.item_count:run(str(popup.get_item_metadata(i)))

func schedule():
	if not alive or queued:return
	queued=true
	refresh.call_deferred()

func collect(n,parent_row):
	for child in n.get_children():
		if child.owner!=scene:continue
		if child is Art or (child is Layer and not child is Art) or (child is Node2D and child.has_meta("atelier_group")):
			rows.append([child,parent_row])
			if child is Art:order.append(child)
			collect(child,child)
		else:collect(child,parent_row)

func depth(n,changed):
	var z=0
	while n is CanvasItem:
		z+=int(changed.get(n,n.z_index))
		if not n.z_as_relative or n.top_level:break
		n=n.get_parent()
	return clampi(z,RenderingServer.CANVAS_ITEM_Z_MIN,RenderingServer.CANVAS_ITEM_Z_MAX)

func above(a,b,changed):
	var az=depth(a,changed)
	var bz=depth(b,changed)
	return az>bz if az!=bz else a.is_greater_than(b)

func is_folder(n):
	return not n is Art and (n is Layer or n.has_meta("atelier_group"))

func refresh():
	queued=false
	if not alive:return
	var next=EditorInterface.get_edited_scene_root()
	var same=scene==next
	scene=next
	rows=[]
	order=[]
	if scene is Node2D:
		if scene is Art or is_folder(scene):
			rows.append([scene,null])
			if scene is Art:order.append(scene)
			collect(scene,scene)
		else:collect(scene,null)
	order.sort_custom(func(a,b):return above(a,b,{}))
	var rank={}
	for i in order.size():rank[order[i]]=i
	for i in range(rows.size()-1,-1,-1):
		var n=rows[i][0]
		var parent=rows[i][1]
		if parent:rank[parent]=mini(rank.get(n,99999),rank.get(parent,99999))
	var requested=EditorInterface.get_selection().get_selected_nodes()
	var identity=rows.map(func(row):
		var n=row[0]
		return [n,row[1],str(n.name),rank.get(n,99999),n.is_visible_in_tree(),n.visible,effective_locked(n),n.get_meta("_edit_lock_",false),depth(n,{})])
	syncing=true
	if not same or identity!=signature:
		var old={}
		if same:
			for n in items:
				if is_instance_valid(n):old[n]=items[n].collapsed
		signature=identity
		rebuild(rank,old)
	for n in items:
		var item=items[n]
		if n in requested:
			if not item.is_selected(0):item.select(0)
		elif item.is_selected(0):item.deselect(0)
	selected=requested.filter(func(n):return items.has(n))
	var first=selected[0] if selected.size()==1 else null
	var before=stack_plan(first,-1)
	var after=stack_plan(first,1)
	var lock=pose_lock_reason()
	edit_button.disabled=not lock.is_empty() or not (first is Art and host.picking.allowed(first))
	var shape=closed_shape(first)
	fill_button.disabled=not lock.is_empty() or not is_instance_valid(shape) or protected(first)
	fill_button.text=("Без заливки" if shape.fill.a>0 else "Залить") if is_instance_valid(shape) else "Заливка"
	fill_button.tooltip_text="У замкнутого рисунка можно отдельно переключить заливку. Если кривых несколько, выберите нужную в «Узлах»." if fill_button.disabled else "Переключить заливку, не меняя контур и связи."
	earlier.disabled=not lock.is_empty() or not before.has("changes")
	later.disabled=not lock.is_empty() or not after.has("changes")
	earlier.tooltip_text=lock if not lock.is_empty() else before.get("why","Поднять на один видимый уровень")
	later.tooltip_text=lock if not lock.is_empty() else after.get("why","Опустить на один видимый уровень")
	if not lock.is_empty():note.text=lock
	elif rows.is_empty():note.text="Нет рисунков. Нажмите «+ Линия», «+ Форма» или импортируйте SVG."
	elif host.rig.mode.selected==host.rig.JOINT:note.text="Суставы: тяните за круг в начале или конце звена. Последний конец обведён золотым. Меняется rest и длина, не поза."
	elif host.rig.mode.selected==host.rig.POSE:note.text="Поза: потяните середину кости, чтобы повернуть её. Длину меняет инструмент «Суставы»."
	elif host.nodes.toggle.button_pressed:note.text="Узлы: тяните точки и ручки. Щёлкните на другом рисунке, чтобы переключиться; ПКМ точки — точные операции."
	elif host.picking.mode=="pick":note.text="ЛКМ — рисунок; Shift — добавить/снять; Ctrl — снять; Alt — папка. Двойной щелчок — узлы, Alt+двойной — внутрь группы. Перетаскивание выделенного от 5 px — рамка."
	elif host.picking.mode=="lasso":note.text="Лассо: обведите рисунки; Shift — добавить, Ctrl — снять, Esc отменить область."
	elif host.move_tool.button_pressed:note.text="Рамка: перенос и ручки. Shift — пропорции / 15°, Ctrl — опора; Esc отменить. Alt+V — снова выбор."
	else:note.text="Выбор или Узлы — прямо на холсте. Глаз и замок действуют на ветку. Стрелки — безопасный порядок рисунков и групп."
	syncing=false

func rebuild(rank,old):
	list.clear()
	items.clear()
	var root=list.create_item()
	var children={}
	for row in rows:
		if not children.has(row[1]):children[row[1]]=[]
		children[row[1]].append(row[0])
	build_group(null,root,children,rank,old)

func build_group(parent,tree_parent,children,rank,old):
	var branches=children.get(parent,[])
	branches.sort_custom(func(a,b):
		var x=rank.get(a,99999)
		var y=rank.get(b,99999)
		return a.is_greater_than(b) if x==y else x<y)
	for n in branches:
		var item=list.create_item(tree_parent)
		item.set_metadata(0,n)
		item.set_text(0,str(n.name))
		item.set_icon(0,host.workspace.icon("Curve2D" if n is Art else "Folder"))
		var tip="Рисунок · порядок "+str(order.find(n)+1)+" · Z "+str(depth(n,{})) if n is Art else "Группа рисунков (не меняет родителей Godot)"
		if not n.is_visible_in_tree():tip+=" · скрыт"
		if effective_locked(n):tip+=" · защищён"
		item.set_tooltip_text(0,tip)
		item.set_selectable(1,false)
		item.add_button(1,host.workspace.icon("GuiVisibilityVisible" if n.visible else "GuiVisibilityHidden"),0,false,"Скрыть ветку" if n.visible else "Показать ветку")
		item.add_button(1,host.workspace.icon("Lock" if effective_locked(n) else "Unlock"),1,false,"Снять собственный замок" if n.get_meta("_edit_lock_",false) else "Защитить ветку от правки")
		if not n.is_visible_in_tree():item.set_button_color(1,0,Color("8593a6"))
		if effective_locked(n):item.set_button_color(1,1,Color("ffb64f"))
		item.collapsed=old.get(n,false)
		if not n.is_visible_in_tree():item.set_custom_color(0,Color("8593a6"))
		items[n]=item
		build_group(n,item,children,rank,old)

func effective_locked(n):
	while is_instance_valid(n):
		if n.get_meta("_edit_lock_",false):return true
		if n==scene:break
		n=n.get_parent()
	return false

func protected(n,descendants=false):
	if not is_instance_valid(n):return false
	if effective_locked(n) or (n is CanvasItem and not n.is_visible_in_tree()):return true
	if descendants:
		for child in n.find_children("*","Node2D",true,false):
			if (child is Layer or child.has_meta("atelier_group") or child is Bone2D) and effective_locked(child):return true
	return false

func closed_shape(n):
	if not is_instance_valid(n) or not n is Art:return null
	var shapes=n.document.get("shapes",[])
	if host.nodes.art==n and host.nodes.toggle.button_pressed and host.nodes.active>=0 and host.nodes.active<shapes.size():
		var s=shapes[host.nodes.active]
		return s if s.curve and s.closed else null
	var closed=shapes.filter(func(s):return s.curve and s.closed)
	return closed[0] if closed.size()==1 else null

func toggle_fill():
	if not guard("fill"):return
	var n=host.chosen
	var shape=closed_shape(n)
	if not is_instance_valid(shape):
		status.text="Выберите замкнутый контур. Открытая линия не получает заливку."
		return
	var next=preload("contour.gd").copy_shape(shape)
	if next.fill.a>0:
		next.set_meta("_atelier_fill_alpha",next.fill.a)
		next.fill.a=0
	else:next.fill.a=clampf(float(next.get_meta("_atelier_fill_alpha",1.0)),0.01,1.0)
	var err=preload("topology.gd").new().commit(host,n,next,"Переключить заливку")
	status.text=err if err!="" else "Заливка изменена; контур, точки и связи не менялись."
	schedule()

func on_layer_button(item,_column,id,mouse_button):
	if mouse_button!=MOUSE_BUTTON_LEFT:return
	var n=item.get_metadata(0)
	if not is_instance_valid(n) or not items.has(n):return
	var reason=pose_lock_reason()
	if not reason.is_empty():
		status.text=reason
		return
	if protected(n.get_parent()):
		status.text="Сначала снимите замок или откройте видимость родительской папки."
		return
	host.workspace.stop()
	var h=host.get_undo_redo()
	h.create_action("Видимость слоя" if id==0 else "Защита слоя",UndoRedo.MERGE_DISABLE,scene)
	if id==0:
		h.add_do_property(n,"visible",not n.visible)
		h.add_undo_property(n,"visible",n.visible)
	else:
		var old=n.get_meta("_edit_lock_") if n.has_meta("_edit_lock_") else null
		h.add_do_method(n,"set_meta","_edit_lock_",null if old else true)
		h.add_undo_method(n,"set_meta","_edit_lock_",old)
	h.commit_action()
	host.sync()
	host.workspace.run("pick")
	schedule()

func on_multi(_item,_column,_on):
	if syncing or pending_selection:return
	pending_selection=true
	apply_selection.call_deferred()

func apply_selection():
	if not pending_selection:return
	pending_selection=false
	if not alive:return
	if pose_drag():
		status.text="Завершите или отмените правку ключа перед сменой выделения."
		schedule()
		return
	var targets=[]
	for n in items:
		if is_instance_valid(n) and items[n].is_selected(0):targets.append(n)
	host.picking.select_nodes(targets)
	schedule()

func on_mouse(_position,mouse_button):
	if mouse_button!=MOUSE_BUTTON_RIGHT:return
	var at=list.get_item_at_position(_position)
	if not at:return
	if pose_drag():
		status.text="Завершите или отмените правку ключа."
		return
	var n=at.get_metadata(0)
	if not is_instance_valid(n):return
	var sel=EditorInterface.get_selection().get_selected_nodes()
	# Right-click a member of the current selection without collapsing it.
	pending_selection=false
	if n not in sel:host.picking.select_nodes([n])
	show_context()

func canvas_input(e):
	if primitive_mode!="":return primitive_input(e)
	if host.picking.mode=="" or host.picking.dragging_frame or not host.picking.trace.is_empty() or not host.picking.pending_frame.is_empty():return false
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_RIGHT or not e.pressed or pose_drag():return false
	var overlap=host.picking.overlap_candidates(e.position,host.picking.target_kind,e.alt_pressed)
	if overlap.is_empty():return false
	var n=overlap[0].node
	var sel=EditorInterface.get_selection().get_selected_nodes()
	if not sel.any(func(other):return other==n or other.is_ancestor_of(n)):
		host.picking.select_nodes([n])
	show_context(overlap,e.position,e.alt_pressed)
	return true

func pose_drag():
	return is_instance_valid(host.keys.art) and (host.keys.moving>=0 or not host.keys.art.preview_key.is_empty())

func inspect_key():
	var w=host.workspace
	if not w.key_held():return
	var a=w.key_context.art
	if not is_instance_valid(a):return
	var s=a.document.get("shapes",[]).filter(func(x):return x.svg_id==w.key_context.shape)
	if s.is_empty():return
	a.refresh_values()
	var info=Art.FX.solve(a,s[0],0)
	var trace=[]
	for row in info.trace:trace.append(str(row[0])+": "+("уступил" if row[2] else str(row[1].snapped(Vector2(0.1,0.1)))))
	status.text="Влияния · только чтение · опорная точка 0 (до последующих деформеров)\n"+("\n".join(trace) if not trace.is_empty() else "Нет записанных воздействий.")

func pose_lock_reason():
	if host.group_keys.active:return host.group_keys.lock_reason()
	if host.workspace.key_held():
		return host.workspace.key_description()+"\n↶ К ключу — продолжить. В основу — закончить режим."
	if pose_drag() or host.keys.editing():
		return "Правится ключ формы. Завершите жест и отключите «Править форму», чтобы изменить основу."
	if host.motors.is_visible_in_tree() and is_instance_valid(host.motors.preview):
		return "Идёт просмотр моторчиков. Выйдите из просмотра перед правкой основы."
	if host.clips.is_visible_in_tree() and is_instance_valid(host.clips.motor) and is_instance_valid(host.clips.motor.player):
		return "Открыт просмотр клипа / XY. Вернитесь к основе перед правкой рисунка."
	return ""

func command(title,id,why="",menu:PopupMenu=null):
	var index=commands.size()
	commands.append(id)
	var destination=menu if menu!=null else context
	destination.add_item(title,1000+index)
	if not why.is_empty():
		destination.set_item_disabled(destination.item_count-1,true)
		destination.set_item_tooltip(destination.item_count-1,why)

func context_group(title,key):
	var sub=context_groups[key]
	sub.clear()
	context.add_submenu_item(title,key)
	return sub

func show_context(overlap=[],overlap_pos=Vector2.ZERO,overlap_alt=false):
	var selection=EditorInterface.get_selection().get_selected_nodes()
	var one=selection[0] if selection.size()==1 else null
	var art=one if one is Art else null
	var usable=is_instance_valid(art) and host.picking.allowed(art)
	var closed=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.closed)
	var filled=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.closed and s.fill.a>0)
	var has_curve=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.curve.point_count>1)
	var lock=pose_lock_reason()
	var one_reason="Выберите один видимый, незаблокированный рисунок."
	var need_curve=one_reason if not usable else "Сначала нарисуйте или импортируйте кривую."
	context.clear()
	commands.clear()
	context.add_separator("Выбор · "+(str(one.name) if one else str(selection.size())))
	host.picking.add_overlap_menu(context,overlap,overlap_pos,overlap_alt)
	var ancestors=host.picking.ancestry(one)
	if not ancestors.is_empty():
		command("Родитель: "+str(ancestors[0].name),"parent")
		if ancestors.size()>1:command("Верхняя группа: "+str(ancestors[-1].name),"outer")
	command("Править узлы","nodes",lock if not lock.is_empty() else ("" if has_curve else need_curve))
	command("Перо","pen",lock if not lock.is_empty() else ("" if usable else one_reason))
	var create=context_group("Создать / оформление","ArtistCreate")
	command("Новая линия · открытая","line",lock,create)
	command("Новый контур · замкнутый без заливки","outline",lock,create)
	command("Новая фигура · заливка","form",lock,create)
	command("Прямоугольник","rectangle",lock,create)
	command("Эллипс","ellipse",lock,create)
	command("Переключить заливку","fill",lock if not lock.is_empty() else ("" if is_instance_valid(closed_shape(art)) and usable else "Выберите замкнутый контур."),create)
	context.add_separator("Воздействия")
	command("Воздействия… · назначения и порядок", "effects_context")
	command("Назначить / открыть общий Warp","warp",lock if not lock.is_empty() else ("" if not host.warp_tool.drawings().is_empty() else "Выберите рисунки с кривыми или их папку."))
	var rig_menu=context_group("Сетка / связи / поверхность","ArtistRig")
	command("Общая сетка по силуэту (треугольники)","weights",lock if not lock.is_empty() else ("" if (selection.size()==1 or host.weights.selection_owner()!=null) else "Выберите одну группу или все её видимые части."),rig_menu)
	command("Скользящий шов…","slide",lock if not lock.is_empty() else ("" if has_curve else need_curve),rig_menu)
	command("Связать участки (Стыки)…","joins",lock if not lock.is_empty() else ("" if closed else "Выберите замкнутый контур."),rig_menu)
	command("Поверхность рисунка…","surface",lock if not lock.is_empty() else ("" if filled else "Нужна замкнутая заливка."),rig_menu)
	command("Автопатч… · маска штриха","patch",lock if not lock.is_empty() else ("" if has_curve else need_curve),rig_menu)
	var brushes=context_group("Кисти температуры","ArtistBrush")
	command("Температура шва…","seam",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	command("Температура Warp…","linewarp",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	var keys_menu=context_group("Ключи формы / группы","ArtistKeys")
	if host.workspace.key_held():command("Вернуться к удержанному ключу","keys","",keys_menu)
	else:command("Ключи формы","keys","" if has_curve else need_curve,keys_menu)
	command("Групповой ключ…","group_keys",lock,keys_menu)
	context.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))

func on_command(id):
	if id>=1000 and id-1000<commands.size():run(commands[id-1000])

func guard(id):
	if not alive:return true
	if host.group_keys.active:
		if id=="group_keys":return true
		status.text=host.group_keys.lock_reason()
		return false
	var reason=pose_lock_reason()
	if id in ["rectangle","ellipse","line","outline","form","fill","new","group","folder","svg","warp","pen","nodes","joins","surface","import","patch","weights","mesh","fx","slide","seam","linewarp","linebone","physics","chain","joint","bind","pose","frame","document","clips","motors","xy","group_keys"] and not reason.is_empty():
		status.text=reason
		host.label.text="  Правка основы заблокирована"
		return false
	if id in ["rectangle","ellipse","line","outline","form","fill","new","folder","svg","warp","pen","nodes","joins","surface","import","patch","weights","mesh","fx","slide","seam","linewarp","linebone","physics","chain","joint","bind","pose","frame","document","clips","motors","xy","keys"]:
		var collective=id in ["warp","frame","chain","joint","pose","weights","mesh","import","document","clips","motors","xy"]
		for n in EditorInterface.get_selection().get_selected_nodes():
			if protected(n,collective):
				status.text="Слой скрыт или защищён. Откройте видимость / снимите замок, чтобы редактировать."
				return false
		if id in ["chain","joint","pose","clips","motors","xy"] and protected(host.rig.root,true):
			status.text="В этой фигуре есть защищённые слои. Снимите замок для общей правки."
			return false
	return true

func run(id):
	if not alive or id=="unavailable":return
	if id in ["parent","outer"]:
		host.picking.parent_choice(id=="outer")
		return
	if id=="effects_context":
		host.effect_context.show()
		return
	if not guard(id):return
	status.text=""
	if id in ["rectangle","ellipse"]:
		begin_primitive(id)
		return
	if id=="fill":
		toggle_fill()
		return
	if id in ["line","outline","form"]:
		var pen=host.pen
		host.workspace.run("new")
		if pen.enabled.button_pressed:pen.begin_creation(id)
		return
	host.workspace.desk.activate(id)

func begin_primitive(id):
	if not guard(id):return
	host.workspace.run("pick")
	primitive_mode=id
	primitive_scene=EditorInterface.get_edited_scene_root()
	host.pen.style_sync()
	status.text=("Прямоугольник" if id=="rectangle" else "Эллипс")+" · протяните рамку ЛКМ на холсте; Esc — отменить."
	host.update_overlays()

func cancel_primitive():
	host.snap.clear()
	primitive_mode=""
	primitive_drag=false
	primitive_scene=null
	if alive:host.update_overlays()

func primitive_input(e):
	if EditorInterface.get_edited_scene_root()!=primitive_scene or not guard(primitive_mode):
		cancel_primitive()
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel_primitive()
		status.text="Создание фигуры отменено."
		return true
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			cancel_primitive()
			status.text="Создание фигуры отменено."
			return true
		if e.button_index!=MOUSE_BUTTON_LEFT:return false
		if e.pressed:
			primitive_drag=true
			primitive_start=host.snap.point(e.position)
			primitive_end=primitive_start
		elif primitive_drag:
			primitive_end=host.snap.point(e.position)
			var rect=Rect2(primitive_start,primitive_end-primitive_start).abs()
			var mode=primitive_mode
			cancel_primitive()
			if rect.size.x>=4 and rect.size.y>=4:
				create_primitive(mode,rect)
			else:status.text="Слишком маленькая рамка. Выберите фигуру и протяните её."
		host.update_overlays()
		return true
	if e is InputEventMouseMotion and primitive_drag:
		primitive_end=host.snap.point(e.position)
		host.update_overlays()
		return true
	return false

func draw_primitive(overlay):
	if not primitive_drag or primitive_mode=="":return false
	var rect=Rect2(primitive_start,primitive_end-primitive_start).abs()
	if primitive_mode=="rectangle":
		overlay.draw_rect(rect,Color("69dfc4"),false,1.5)
	else:
		var pts=PackedVector2Array()
		for i in range(49):
			var t=TAU*float(i)/48.0
			pts.append(rect.get_center()+Vector2(cos(t),sin(t))*rect.size*0.5)
		overlay.draw_polyline(pts,Color("69dfc4"),1.5,true)
	return true

func create_primitive(mode,rect):
	if not guard(mode):return
	if not is_instance_valid(host.rig.root):host.new_group()
	var parent=host.destination()
	if not is_instance_valid(parent):return
	var xf=parent.get_viewport_transform()*parent.global_transform
	if absf(xf.determinant())<0.000001:
		status.text="Нулевой масштаб группы."
		return
	var inv=xf.affine_inverse()
	var art=host.item("Rectangle" if mode=="rectangle" else "Ellipse",null,true)
	var contour=preload("contour.gd")
	var shape=contour.fresh({})
	shape.fill=host.pen.fill.color
	shape.stroke=host.pen.stroke.color
	shape.width=host.pen.width.value
	if shape.fill.a==0:shape.set_meta("_atelier_fill_alpha",host.pen.prior_fill_alpha)
	if shape.stroke.a==0:shape.set_meta("_atelier_stroke_alpha",host.pen.prior_stroke_alpha)
	if mode=="rectangle":
		for q in [rect.position,rect.position+Vector2(rect.size.x,0),rect.end,rect.position+Vector2(0,rect.size.y)]:
			shape.curve.add_point(inv*q)
	else:
		var center=rect.get_center()
		var radius=rect.size*0.5
		const KAPPA=0.5522847498307936
		for i in 4:
			var t=PI*0.5*i
			var q=center+Vector2(cos(t)*radius.x,sin(t)*radius.y)
			var tangent=Vector2(-sin(t)*radius.x,cos(t)*radius.y)*KAPPA
			shape.curve.add_point(inv*q,inv.basis_xform(-tangent),inv.basis_xform(tangent))
	contour.connect_ends(shape)
	shape.ensure_ids()
	art.document=contour.replace({},shape)
	host.add_tree(parent,art,"Создать векторную фигуру")
	host.focus(art)
	status.text="Фигура создана. Нажмите «Узлы»; все точки и ручки редактируемы."

func ordinary(n):
	if not is_instance_valid(n) or not n is Art or n.get_child_count()>0:return false
	var p=n
	while p:
		if p is CanvasLayer or p is SubViewport:return false
		if p is CanvasItem:
			if p.y_sort_enabled or p.show_behind_parent or p.top_level or p.clip_children!=CanvasItem.CLIP_CHILDREN_DISABLED:return false
		if p==scene:return true
		p=p.get_parent()
	return false

# The prototype only promises sorting in a plain Atelier canvas. Native
# drawables, mixed CanvasLayers and instanced/custom nodes may render in
# the same band; conservatively refuse instead of moving past them.
func scope_problem():
	if not is_instance_valid(scene):return "Нет открытой сцены."
	var all=[scene]+scene.find_children("*","",true,false)
	for n in all:
		if n is CanvasLayer or n is SubViewport:
			return "Смешанные CanvasLayer/SubViewport: порядок этой сцены не перенастраивается."
		if not n is CanvasItem:continue
		if n.y_sort_enabled or n.show_behind_parent or n.top_level or n.clip_children!=CanvasItem.CLIP_CHILDREN_DISABLED:
			return "Особый порядок, Y Sort или маска Godot: перестановка недоступна."
		var script=n.get_script()
		if script==Art:continue
		if script==Layer:continue
		if script==null and n.get_class() in ["Node2D","Bone2D","Skeleton2D"]:continue
		return "В сцене есть чужой объект рисования Godot («%s»). Его порядок может измениться; Z не трогаем."%str(n.name)
	return ""

func plan_matches(expected,changed):
	var preview=order.duplicate()
	preview.sort_custom(func(a,b):return above(a,b,changed))
	return preview==expected

func descendants(n):
	return order.filter(func(a):return a==n or n.is_ancestor_of(a))

func group_plan(n,direction):
	var problem=scope_problem()
	if not problem.is_empty():return {"why":problem}
	if protected(n,true) or not n.z_as_relative:return {"why":"Группа защищена или находится в особом порядке."}
	var block=descendants(n)
	if block.is_empty():return {"why":"В группе пока нет рисунков."}
	var first=order.find(block[0])
	var last=order.find(block[-1])
	if last-first+1!=block.size():return {"why":"Группа перемежается с другими рисунками по Z."}
	var index=first-1 if direction<0 else last+1
	if index<0 or index>=order.size():return {"why":"Группа уже на границе."}
	var adjacent=order[index]
	while is_instance_valid(adjacent) and adjacent.get_parent()!=n.get_parent():
		adjacent=adjacent.get_parent()
	if not is_instance_valid(adjacent) or adjacent==n or not (adjacent is Art or is_folder(adjacent)):return {"why":"Сосед не в той же папке. Родителей не меняем."}
	if protected(adjacent,true) or not adjacent.z_as_relative:return {"why":"Соседняя ветка защищена / скрыта."}
	var other=descendants(adjacent)
	if other.is_empty():return {"why":"Соседняя группа пуста."}
	var start=order.find(other[0])
	var finish=order.find(other[-1])
	if finish-start+1!=other.size() or (direction<0 and finish!=first-1) or (direction>0 and start!=last+1):
		return {"why":"Группы перемежаются по Z. Не меняем чужой порядок."}
	for a in block+other:
		if not ordinary(a) or protected(a) or not a.z_as_relative:return {"why":"В ветке есть нестандартный / защищённый рисунок."}
	var wanted=order.duplicate()
	var lo=mini(first,start)
	var arranged=block+other if direction<0 else other+block
	for i in arranged.size():wanted[lo+i]=arranged[i]
	# Try moving one branch as a whole; preserve every leaf z and parent.
	var delta=depth(other[0],{})-depth(block[-1],{})+1 if direction<0 else depth(other[-1],{})-depth(block[0],{})-1
	var candidates=[{n:n.z_index+delta},{adjacent:adjacent.z_index-delta},{n:adjacent.z_index,adjacent:n.z_index}]
	for changes in candidates:
		var safe=true
		for branch in changes:
			var shift=int(changes[branch])-branch.z_index
			if changes[branch]<RenderingServer.CANVAS_ITEM_Z_MIN or changes[branch]>RenderingServer.CANVAS_ITEM_Z_MAX:safe=false
			for a in descendants(branch):
				if depth(a,changes)!=depth(a,{})+shift:safe=false
		if safe and plan_matches(wanted,changes):return {"changes":changes}
	# A run of equally stacked flat sibling branches may have no spare Z
	# between the two middle groups. Renumber this tie-only band, keeping
	# the exact order of every non-swapped branch.
	var tie=depth(block[0],{})
	var hi=lo+arranged.size()-1
	if arranged.all(func(a):return depth(a,{})==tie):
		while lo>0 and depth(order[lo-1],{})==tie:lo-=1
		while hi+1<order.size() and depth(order[hi+1],{})==tie:hi+=1
		var branches=[]
		for i in range(lo,hi+1):
			var branch=wanted[i]
			while is_instance_valid(branch) and branch.get_parent()!=n.get_parent():branch=branch.get_parent()
			if not is_instance_valid(branch) or not (branch is Art or is_folder(branch)) or protected(branch,true) or not branch.z_as_relative:
				return {"why":"В том же Z есть другая или защищённая ветка."}
			if not branches.has(branch):branches.append(branch)
		for branch in branches:
			if not descendants(branch).all(func(a):return depth(a,{})==tie and ordinary(a) and not protected(a) and a.z_as_relative):
				return {"why":"Другие ветки перемежаются по Z."}
		for offset in branches.size():
			var changes={}
			for j in branches.size():
				var branch=branches[j]
				var z=branch.z_index+offset-j
				if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:break
				changes[branch]=z
			if changes.size()==branches.size() and plan_matches(wanted,changes):return {"changes":changes}
	return {"why":"Нет безопасного Z для перестановки этих групп без изменения других рисунков."}

func stack_plan(n,direction):
	if not is_instance_valid(n):return {"why":"Выберите один рисунок или группу."}
	if is_folder(n):return group_plan(n,direction)
	if not n is Art:return {"why":"Выберите один рисунок или группу."}
	var problem=scope_problem()
	if not problem.is_empty():return {"why":problem}
	if not ordinary(n) or not host.picking.allowed(n) or not n.z_as_relative:
		return {"why":"Только простые видимые рисунки без Y Sort, отдельного CanvasLayer или маски Godot."}
	var i=order.find(n)
	if i<0 or i+direction<0 or i+direction>=order.size():return {"why":"Рисунок уже на границе видимого порядка."}
	var adjacent=order[i+direction]
	if adjacent.get_parent()!=n.get_parent() or not ordinary(adjacent) or not host.picking.allowed(adjacent) or not adjacent.z_as_relative:
		return {"why":"Сосед не в той же папке или использует особый порядок. Родителя не переносим."}
	var wanted=order.duplicate()
	wanted[i]=adjacent
	wanted[i+direction]=n
	if n.z_index!=adjacent.z_index:
		var swap={n:adjacent.z_index,adjacent:n.z_index}
		if plan_matches(wanted,swap):return {"changes":swap}
		return {"why":"Обмен изменил бы порядок других рисунков."}
	var depth0=depth(n,{})
	var lo=mini(i,i+direction)
	var hi=maxi(i,i+direction)
	while lo>0 and depth(order[lo-1],{})==depth0:lo-=1
	while hi+1<order.size() and depth(order[hi+1],{})==depth0:hi+=1
	for j in range(lo,hi+1):
		var part=order[j]
		if part.get_parent()!=n.get_parent() or not ordinary(part) or not host.picking.allowed(part) or not part.z_as_relative:
			return {"why":"На том же Z есть рисунки в другой ветке. Не меняем их порядок скрыто."}
	for offset in range(hi-lo+1):
		var change={}
		for j in range(lo,hi+1):
			var z=n.z_index+offset+lo-j
			if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:break
			change[wanted[j]]=z
		if change.size()==hi-lo+1 and plan_matches(wanted,change):return {"changes":change}
	return {"why":"Нет свободного диапазона Z для точного обмена этих соседей."}

func shift_layer(direction):
	var sel=EditorInterface.get_selection().get_selected_nodes()
	var lock=pose_lock_reason()
	if not lock.is_empty():
		status.text=lock
		return
	var plan=stack_plan(sel[0] if sel.size()==1 else null,direction)
	if not plan.has("changes"):
		status.text=plan.get("why","Нельзя изменить порядок.")
		return
	var h=host.get_undo_redo()
	h.create_action("Художественный порядок Atelier",UndoRedo.MERGE_DISABLE,scene)
	for n in plan.changes:
		if n.z_index==plan.changes[n]:continue
		h.add_do_property(n,"z_index",plan.changes[n])
		h.add_undo_property(n,"z_index",n.z_index)
	h.commit_action()
	status.text="Порядок изменён. Родители, кости и контуры остались прежними."
	schedule()


