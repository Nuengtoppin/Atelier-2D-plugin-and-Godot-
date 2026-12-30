@tool
extends RefCounted
const L10n = preload("localization.gd")

# A transactional authoring session on one existing 1D bone-angle source.
# The scene keeps the original Art.parameters format and runtime solver.
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Param=preload("../runtime/parameter.gd")
const Gesture=preload("gesture.gd")
const FX=preload("../runtime/effects.gd")
var host
var panel=VBoxContainer.new()
var source=OptionButton.new()
var title=LineEdit.new()
var begin_button=Button.new()
var pose=SpinBox.new()
const ParameterSlider=preload("parameter_slider.gd")
var pose_slider=ParameterSlider.new()
var range_row=HBoxContainer.new()
var range_fields=[]
var edit_range=Button.new()
var policy=OptionButton.new()
var apply_range=Button.new()
var key_list=OptionButton.new()
var key_remove=Button.new()
var channel_remove=Button.new()
var scrubbing=false
var scrub_slider: ParameterSlider
var session_history:UndoRedo
var initial_raw=0.0
var preview_raw=0.0
var requested_nodes=[]
var explicit_session=false
var channel_target=OptionButton.new()
var channel_kind=OptionButton.new()
var channel_value=SpinBox.new()
var channel_apply=Button.new()
var channel_info=Label.new()
var channel_drafts={}
var channel_row=HBoxContainer.new()
var pose_buttons=[]
var commit_button=Button.new()
var discard_button=Button.new()
var finish_button=Button.new()
var hint=Label.new()
var member_list=Label.new()
var figure
var branch
var scene
var bone
var bones=[]
var members=[]
var token=""
var drafts={}
var handles={}
var tools=preload("keyform_tools.gd").new()
const Drawing=preload("keyform_transform.gd")
var scope=OptionButton.new()
var first_key=Button.new()
var hold=CheckBox.new()
var corner_button=Button.new()
var active=false
var mutating=false
var drag={}
var coordinate=0.0
var notice=""

func setup(plugin):
	host=plugin
	var row=HBoxContainer.new()
	panel.add_child(row)
	var label=Label.new()
	label.text=L10n.t("Общий параметр")
	row.add_child(label)
	source.tooltip_text=L10n.t("Один источник для нескольких рисунков: угол кости или именованный ползунок.")
	source.custom_minimum_size.x=150
	source.item_selected.connect(source_selected)
	row.add_child(source)
	title.placeholder_text=L10n.t("Имя действия")
	title.text=L10n.t("Общий сгиб")
	title.custom_minimum_size.x=140
	row.add_child(title)
	begin_button.text=L10n.t("Назначить / начать")
	begin_button.pressed.connect(begin)
	row.add_child(begin_button)
	panel.add_child(range_row)
	var labels=[L10n.pair("От","Min"),L10n.pair("Нейтраль","Neutral"),L10n.pair("До","Max")]
	for i in 3:
		var field=SpinBox.new()
		field.prefix=labels[i]
		field.custom_minimum_size.x=150*EditorInterface.get_editor_scale()
		ParameterSlider.limits(field,-100000,100000,0.001)
		field.value=Param.Shared.DEFAULT[i]
		range_fields.append(field)
		range_row.add_child(field)
	edit_range.text=L10n.pair("Диапазон","Range")
	edit_range.toggle_mode=true
	edit_range.toggled.connect(func(on):
		if on and bone is Param.Shared:
			for i in 3:range_fields[i].value=bone.domain[i]
		refresh())
	row.add_child(edit_range)
	policy.add_item(L10n.pair("Сохранить числа","Keep numbers"))
	policy.add_item(L10n.pair("Пропорционально","Rescale keys"))
	range_row.add_child(policy)
	apply_range.text=L10n.pair("Применить","Apply")
	apply_range.pressed.connect(func():preload("keyform_range.gd").apply(self))
	range_row.add_child(apply_range)
	var actions=HBoxContainer.new()
	panel.add_child(actions)
	pose.min_value=-179
	pose.max_value=180
	pose.step=1
	pose.suffix="°"
	pose.custom_minimum_size.x=100
	pose.value_changed.connect(set_pose)
	actions.add_child(pose)
	key_list.custom_minimum_size.x=125
	key_list.tooltip_text=L10n.pair("Ключи и нейтраль общего источника","Keys and rest position of the shared source")
	key_list.item_selected.connect(func(i):set_pose(key_list.get_item_metadata(i)))
	actions.add_child(key_list)
	key_remove.text=L10n.t("Удалить ключ")
	key_remove.tooltip_text=L10n.t("Удаляет сохранённый ключ текущего значения у всех участников; Undo восстанавливает его.")
	key_remove.pressed.connect(remove_key)
	actions.add_child(key_remove)
	for x in [0,45,90]:
		var button=Button.new()
		button.text=str(x)+"°"
		button.pressed.connect(func():set_pose(button.get_meta("pose_value")))
		actions.add_child(button)
		pose_buttons.append(button)
	commit_button.text=L10n.t("Записать ключ")
	commit_button.pressed.connect(commit)
	actions.add_child(commit_button)
	discard_button.text=L10n.t("Отменить черновик")
	discard_button.pressed.connect(discard)
	actions.add_child(discard_button)
	finish_button.text=L10n.t("Завершить")
	finish_button.pressed.connect(finish)
	actions.add_child(finish_button)
	pose_slider.min_value=-179
	pose_slider.max_value=180
	pose_slider.step=1
	pose_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pose_slider.tooltip_text=L10n.t("Общий источник. Один жест ползунка — одно Undo.")
	pose_slider.drag_started.connect(start_scrub.bind(pose_slider))
	pose_slider.edit_requested.connect(set_pose)
	pose_slider.edit_cancelled.connect(func():
		cancel_scrub()
		refresh())
	pose_slider.drag_ended.connect(finish_scrub)
	panel.add_child(pose_slider)
	tools.setup(panel,host.redraw_atelier)
	tools.row.add_child(scope)
	tools.row.move_child(scope,0)
	scope.add_item(L10n.pair("Форма · точки","Shape points"))
	scope.add_item(L10n.pair("Рисунок · трансформация","Whole drawing"))
	scope.item_selected.connect(choose_scope)
	first_key.text=L10n.pair("+ Первый ключ","+ First key")
	first_key.pressed.connect(start_key)
	tools.row.add_child(first_key)
	hold.text=L10n.pair("Ступени","Hold")
	hold.tooltip_text=L10n.pair("Удерживать форму предыдущего ключа от нейтрали до следующего. Только для выбранных рисунков.","Hold the previous shape outward from neutral until the next key. Applies to these drawings only.")
	hold.toggled.connect(set_hold)
	tools.row.add_child(hold)
	corner_button.pressed.connect(commit_corner)
	tools.row.add_child(corner_button)
	panel.add_child(channel_row)
	var channel_label=Label.new()
	channel_label.text=L10n.t("Свойство действия")
	channel_row.add_child(channel_label)
	channel_target.custom_minimum_size.x=120
	channel_target.item_selected.connect(func(_i):update_channel_kinds())
	channel_row.add_child(channel_target)
	channel_kind.custom_minimum_size.x=130
	channel_kind.item_selected.connect(func(_i):refresh_channel_value())
	channel_row.add_child(channel_kind)
	channel_value.min_value=0
	channel_value.max_value=100
	channel_value.step=1
	channel_value.suffix="%"
	channel_value.custom_minimum_size.x=100
	channel_value.value_changed.connect(stage_channel)
	channel_row.add_child(channel_value)
	channel_apply.text=L10n.t("+ Ключ свойства")
	channel_apply.pressed.connect(func():stage_channel(channel_value.value))
	channel_row.add_child(channel_apply)
	channel_remove.text=L10n.t("Снять свойство")
	channel_remove.tooltip_text=L10n.t("Прекращает управление этим свойством от общего источника. Исходная настройка не меняется.")
	channel_remove.pressed.connect(remove_channel)
	channel_row.add_child(channel_remove)
	channel_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(channel_info)
	for l in [member_list,hint]:
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		panel.add_child(l)
	hint.add_theme_color_override("font_color",Color("69dfc4"))
	plugin.workspace.add_page(panel,L10n.t("Групповые ключи"))
	refresh()

func close():
	stop("")
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func curve_signature(s):
	var points=[]
	for i in s.curve.point_count:
		points.append([s.curve.get_point_position(i),s.curve.get_point_in(i),s.curve.get_point_out(i)])
	return [s.svg_id,s.point_ids.duplicate(),s.closed,s.matrix,points]

func geometry(a):
	return geometry_in(a,scene,figure)

func geometry_in(a,owner_scene,owner_figure):
	# Edit anchors after the existing skin / rigid pose, before later effects.
	# Nonlinear post stages are deliberately not inverted. The dashed overlay
	# shows this exact authoring plane while final artwork remains visible.
	if not is_instance_valid(a) or not a is Art or not a.is_inside_tree() or a.owner!=owner_scene or a.figure!=owner_figure:
		return null
	if host.workspace.layers.protected(a) or a.symbol or not a.soft_settings.is_empty() or not a.driven.is_empty():
		return null
	var shapes=a.document.get("shapes",[])
	if shapes.size()!=1:return null
	var s=shapes[0]
	if not s.curve or s.curve.point_count<2 or not s.png.is_empty() or s.svg_id=="" or s.point_ids.size()!=s.curve.point_count:return null
	var seen={}
	for id in s.point_ids:
		if id=="" or seen.has(id):return null
		seen[id]=true
	if absf(xf(a,s).determinant())<0.000001:return null
	return s

func xf(a,s):
	return host.canvas_for(a)*s.matrix

func candidates(selection):
	if selection.is_empty():return []
	var list=[]
	for n in selection:
		if not is_instance_valid(n) or not n.is_inside_tree() or host.workspace.layers.protected(n):return []
		if n is Art:
			if not list.has(n):list.append(n)
		elif n is Layer or n.has_meta("atelier_group"):
			for a in n.find_children("*","Node2D",true,false):
				if a is Art and not list.has(a):list.append(a)
		else:return []
	return list

func open(explicit=[],chosen_source=null):
	if active:
		host.workspace.show_page(panel)
		refresh()
		return
	scene=EditorInterface.get_edited_scene_root()
	explicit_session=not explicit.is_empty()
	var selected=explicit if explicit_session else EditorInterface.get_selection().get_selected_nodes()
	requested_nodes=selected.duplicate()
	branch=selected[0] if selected.size()==1 else null
	var list=candidates(selected)
	members.clear()
	bones.clear()
	source.clear()
	channel_target.clear()
	channel_kind.clear()
	figure=null
	bone=null
	notice=""
	if list.is_empty():
		notice=L10n.t("Выберите рисунок, группу или несколько рисунков через Shift.")
	else:
		figure=list[0].figure
		for a in list:
			var s=geometry(a)
			if not is_instance_valid(s):
				notice=L10n.t("Рисунок <%s> защищён, использует символ, физику, клип или имеет не одну редактируемую кривую. Выберите допустимые рисунки одной фигуры.")%a.name
				members.clear()
				break
			members.append({"art":a,"shape":s,"signature":curve_signature(s),"params":a.parameters.duplicate(true)})
		if not members.is_empty() and is_instance_valid(figure):
			for b in figure.find_children("*","",true,false):
				if not (b is Bone2D or b is Param.Shared) or Param.source_figure(b)!=figure or host.workspace.layers.protected(b):continue
				bones.append(b)
				source.add_item(L10n.t("Кость: ")+str(b.name) if b is Bone2D else b.parameter_title)
				source.set_item_tooltip(source.item_count-1,str(figure.get_path_to(b)))
			bones.append(null)
			source.add_item(L10n.t("+ Новый независимый параметр"))
			if is_instance_valid(chosen_source) and bones.has(chosen_source):source.select(bones.find(chosen_source))
			elif source.item_count==1:source.select(0)
			source_selected(source.selected)
	host.workspace.show_page(panel)
	refresh()

func fail(reason):
	notice=reason
	refresh()
	return false

func begin():
	if active or members.is_empty() or source.selected<0 or source.selected>=bones.size():return false
	if EditorInterface.get_edited_scene_root()!=scene or Param.selection_figure(EditorInterface.get_selection().get_selected_nodes())!=figure:return fail(L10n.t("Сцена или фигура сменилась. Откройте групповой режим снова."))
	if not explicit_session and EditorInterface.get_selection().get_selected_nodes()!=requested_nodes:
		return fail(L10n.t("Выделение изменилось. Откройте групповой режим для текущих рисунков."))
	for m in members:
		if geometry(m.art)!=m.shape or curve_signature(m.shape)!=m.signature:return fail(L10n.t("Изменился рисунок. Откройте групповой режим снова."))
		if not m.art.preview_key.is_empty() or not m.art.preview_channels.is_empty():return fail(L10n.t("Сначала завершите другую правку."))
	bone=bones[source.selected]
	var new_source=bone==null
	if not new_source and (not is_instance_valid(bone) or not bone.is_inside_tree() or Param.source_figure(bone)!=figure or host.workspace.layers.protected(bone)):return fail(L10n.t("Источник недоступен или перемещён в другую фигуру."))
	var name=title.text.strip_edges()
	if name=="":name=L10n.t("Общий параметр")
	if new_source:
		for n in figure.find_children("*","",true,false):
			if n is Param.Shared and Param.source_figure(n)==figure and n.parameter_title.nocasecmp_to(name)==0:
				return fail(L10n.t("Такое имя уже есть. Выберите существующий параметр или другое имя."))
		var bounds=range_fields.map(func(field):return field.value)
		if not Param.Shared.valid_domain(bounds):
			return fail(L10n.pair("Начало должно быть меньше конца, а нейтраль внутри диапазона.","Min must be below max and neutral must lie in the range."))
		bone=Param.Shared.new()
		bone.domain=bounds
		bone.value=bounds[1]
		bone.name=name.validate_node_name()
		bone.parameter_title=name
		token=Resource.generate_scene_unique_id()+"_"+str(bone.get_instance_id())
		bone.set_meta(Param.ID,token)
	else:
		token=str(bone.get_meta(Param.ID,""))
		if bone is Param.Shared:name=bone.parameter_title
	var create=token==""
	if create:token=Resource.generate_scene_unique_id()+"_"+str(bone.get_instance_id())
	for b in figure.find_children("*","",true,false):
		if b!=bone and (b is Bone2D or b is Param.Shared) and Param.source_figure(b)==figure and str(b.get_meta(Param.ID,""))==token:return fail(L10n.t("Два источника имеют одинаковый ID."))
	var changes={}
	for m in members:
		var a=m.art
		if not a.parameters.has(token):
			var data=a.parameters.duplicate(true)
			data[token]={"title":name,"tracks":{}}
			changes[a]=data
	if new_source or create or not changes.is_empty():
		var h=host.get_undo_redo()
		mutating=true
		h.create_action(L10n.t("Назначить общий параметр"),UndoRedo.MERGE_DISABLE,scene)
		if new_source:
			h.add_do_method(host,"attach",figure,bone,scene)
			h.add_do_reference(bone)
			h.add_undo_method(figure,"remove_child",bone)
			bones[source.selected]=bone
			source.set_item_text(source.selected,name)
		elif create:
			h.add_do_method(bone,"set_meta",Param.ID,token)
			h.add_undo_method(bone,"remove_meta",Param.ID)
		for a in changes:
			h.add_do_property(a,"parameters",changes[a])
			h.add_undo_property(a,"parameters",a.parameters)
		h.commit_action()
		mutating=false
	for m in members:m.params=m.art.parameters.duplicate(true)
	coordinate=Param.source_value(bone)
	active=true
	choose_scope(1 if members.any(func(m):return m.art.parameters[token].get("channels",{}).has("drawing_x")) else 0)
	var manager=host.get_undo_redo()
	session_history=manager.get_history_undo_redo(manager.get_object_history_id(scene))
	if is_instance_valid(session_history) and not session_history.version_changed.is_connected(on_history):session_history.version_changed.connect(on_history)
	drafts.clear()
	handles.clear()
	channel_drafts.clear()
	drag.clear()
	scrubbing=false
	notice=""
	update_channel_targets()
	refresh()
	return true

func invalid_reason(check_params=true):
	if not active:return ""
	if EditorInterface.get_edited_scene_root()!=scene or not is_instance_valid(figure) or not figure.is_inside_tree():
		return L10n.t("Смена сцены: незаписанный групповой черновик отменён.")
	if not is_instance_valid(bone) or not bone.is_inside_tree() or not figure.is_ancestor_of(bone) or host.workspace.layers.protected(bone) or Param.find_source(figure,token)!=bone:
		return L10n.t("Изменился источник параметра; черновик отменён.")
	for m in members:
		var a=m.art
		if geometry(a)!=m.shape or not is_instance_valid(m.shape) or curve_signature(m.shape)!=m.signature:
			return L10n.t("Изменилась или закрыта основа участника; черновик отменён.")
		if not a.parameters.has(token) or (check_params and a.parameters!=m.params):
			return L10n.t("Изменились ключи участника; черновик отменён.")
	for a in channel_drafts:
		for kind in channel_drafts[a]:
			if not eligible_channel(a,kind):return L10n.t("Изменилось свойство участника; черновик отменён.")
	if pending() and not is_equal_approx(Param.source_value(bone),coordinate):
		return L10n.t("Источник изменён вне группового редактора; черновик отменён.")
	return ""

func valid(check_params=true):
	var why=invalid_reason(check_params)
	if why!="":
		stop(why)
		return false
	return active

func sync():
	if not active or mutating:return
	if not valid():return
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if not selected.is_empty() and Param.selection_figure(selected)!=figure:
		stop(L10n.t("Выбрана другая фигура; незаписанный групповой черновик отменён."))
	elif not pending() and not scrubbing:
		coordinate=Param.source_value(bone)
		refresh()

func on_history():
	if not active or mutating:return
	if pending() or scrubbing:
		stop(L10n.t("История изменилась вне групповой правки; черновик отменён."))
		return
	if not valid(false):return
	for m in members:m.params=m.art.parameters.duplicate(true)
	coordinate=Param.source_value(bone)
	refresh()

func set_pose(v):
	if not active or not valid():return false
	if pending() or not drag.is_empty():
		pose.set_value_no_signal(display(coordinate))
		pose_slider.set_value_no_signal(display(coordinate))
		return fail(L10n.t("Сначала запишите или отмените черновик."))
	if scrubbing and not is_equal_approx(source_raw(), preview_raw):
		cancel_scrub()
		return fail(L10n.t("Значение изменено извне. Предпросмотр не записан."))
	var x=clampf(roundf(float(v)),-179,180)
	if bone is Param.Shared:x=clampf(snappedf(v,bone.increment()),bone.domain[0],bone.domain[2])
	var prop="value" if bone is Param.Shared else "rotation"
	var value=x if bone is Param.Shared else bone.rest.get_rotation()+deg_to_rad(x)
	mutating=true
	if scrubbing:
		bone.set(prop,value)
		preview_raw=source_raw()
	else:host.change(bone,prop,bone.get(prop),value,L10n.t("Поза общего действия"))
	mutating=false
	coordinate=Param.source_value(bone)
	solve_figure_pose()
	notice=""
	refresh()
	return true

func corner():
	if not active or not is_instance_valid(figure) or not is_instance_valid(bone) or not bone is Param.Shared or absf(Param.fraction(bone))!=1:return {}
	for pair in figure.get_meta("atelier_xy_controls",{}).values():
		if pair.x!=token:continue
		var y=Param.find_source(figure,pair.y)
		if not y is Param.Shared or absf(Param.fraction(y))!=1:continue
		if not members.all(func(m):return is_instance_valid(m.art) and m.art.parameters.has(token) and m.art.parameters.has(pair.y)):continue
		var index=(2 if Param.fraction(bone)>0 else 0)+(6 if Param.fraction(y)>0 else 0)
		return {"y":pair.y,"index":index,"title":pair.title}
	return {}

func commit_corner():
	if not valid() or drag or scrubbing or handles or channel_drafts:return
	var pair=corner()
	if not pair:return
	var changes={}
	for m in members:
		var a=m.art
		if drafts and not drafts.has(a):continue
		var data=a.parameters.duplicate(true)
		var p=data[token]
		var path=m.shape.svg_id
		var shapes=p.get("xy_corners",{})
		var axes=shapes.get(path,{})
		var corners=axes.get(pair.y,{})
		if drafts:
			var delta=corners.get(pair.index,{})
			for i in drafts[a]:
				var point=m.shape.point_ids[i]
				delta[point]=delta.get(point,Vector2.ZERO)+drafts[a][i]
			corners[pair.index]=delta
			axes[pair.y]=corners
			shapes[path]=axes
			p.xy_corners=shapes
		else:
			if not corners.erase(pair.index):continue
			if not corners:axes.erase(pair.y)
			if not axes:shapes.erase(path)
			if not shapes:p.erase("xy_corners")
		changes[a]=data
	discard()
	batch(changes,L10n.pair("Поправка угла XY","XY corner correction"))

func set_hold(enabled):
	if not valid() or pending() or drag or scrubbing:return
	var changes={}
	for m in members:
		var data=m.art.parameters.duplicate(true)
		if enabled:data[token].hold=true
		else:data[token].erase("hold")
		if data!=m.art.parameters:changes[m.art]=data
	batch(changes,hold.text)

func choose_scope(i):
	scope.select(i)
	for index in [tools.POINT,tools.HANDLE]:tools.tool.set_item_disabled(index,i==1)
	tools.reset()
	tools.clear.visible=i==0
	if i==1:tools.tool.select(tools.MOVE)
	tools.update()
	notice=Drawing.reason(self) if i==1 else ""
	if i==1 and notice=="":notice=L10n.pair("Положение, угол и масштаб всей группы. Жёлтая точка — центр вращения.","Position, angle and scale for the entire group. The gold dot marks its pivot.")
	host.redraw_atelier()
	if active:refresh()

func start_key():
	if not valid() or pending() or scrubbing or drag or marks().size()!=1:return
	var target=90.0
	if bone is Param.Shared:
		target=bone.domain[2] if bone.domain[2]!=bone.domain[1] else bone.domain[0]
	if not set_pose(target):return
	if scope.selected==1:
		var initial=Drawing.begin(self,Vector2.ZERO,true)
		if not initial:return
		for item in initial.parts:
			channel_drafts[item.art]=item.values.duplicate()
			channel_drafts[item.art].drawing_frame=item.frame
	else:
		for m in members:drafts[m.art]={}
	commit()

func update_preview(a):
	if not is_instance_valid(a):return
	if not drafts.get(a,{}) and not handles.get(a,{}):a.preview_key={}
	else:
		var m=member(a)
		if m.is_empty():return
		a.preview_key={"shape":m.shape.svg_id,"delta":drafts.get(a,{}).duplicate(),"id":token,"handles":handles.get(a,{}).duplicate()}
	a.queue_redraw()

func member(a):
	for m in members:
		if m.art==a:return m
	return {}

func change_draft(a,point,offset):
	if not valid() or scrubbing or coordinate==0 or absf(roundf(coordinate)-coordinate)>0.001:return false
	var m=member(a)
	if m.is_empty() or point<0 or point>=m.shape.curve.point_count:return false
	var rule=FX.settings(a,m.shape,token)
	if not offset.is_zero_approx() and (not rule.enabled or rule.strength<=0):
		return fail(L10n.t("Вклад этого параметра отключён или равен нулю. Проверьте силу и приоритет в «Влияниях»."))
	var before=pre_anchors(a,m.shape)[point]
	var previous=drafts.get(a,{}).duplicate()
	var d=previous.duplicate()
	var v:Vector2=d.get(point,Vector2.ZERO)+offset
	if v.is_zero_approx():d.erase(point)
	else:d[point]=v
	if Gesture.joined(m.shape) and point==0:
		if v.is_zero_approx():d.erase(m.shape.curve.point_count-1)
		else:d[m.shape.curve.point_count-1]=v
	if d.is_empty():drafts.erase(a)
	else:drafts[a]=d
	update_preview(a)
	var realized=pre_anchors(a,m.shape)[point]-before
	if not offset.is_zero_approx() and realized.length()<0.0001:
		if previous.is_empty():drafts.erase(a)
		else:drafts[a]=previous
		update_preview(a)
		return fail(L10n.t("Вклад подавлен другим влиянием. Скрытая правка не записана; проверьте приоритет."))
	if not realized.is_equal_approx(offset):
		notice=L10n.t("Движение ограничено силой, смешиванием или приоритетом. Показан фактический вклад.")
	return true

func cancel_drag():
	if drag.is_empty():return
	restore_drag()
	drag.clear()

func restore_drag():
	if drag.get("whole",false):
		Drawing.restore(self)
		return
	drafts=drag.prior.duplicate(true)
	handles=drag.handles.duplicate(true)
	for item in drag.parts:update_preview(item.art)

func accumulate(target,a,delta):
	var result=target.get(a,{})
	for i in delta:
		var next=result.get(i,Vector2.ZERO)+delta[i]
		if next.is_zero_approx():result.erase(i)
		else:result[i]=next
	if result.is_empty():target.erase(a)
	else:target[a]=result

func apply_gesture(p):
	if drag.get("whole",false):
		Drawing.apply(self,p)
		return
	restore_drag()
	if p.distance_to(drag.start)<0.5:return
	var changes=tools.evaluate(drag,p)
	for item in drag.parts:
		var a=item.art
		var change=changes[a]
		if change.points.size()==1 and change.handles.is_empty() and drag.parts.size()==1:
			var i=change.points.keys()[0]
			change_draft(a,i,change.points[i])
			return
		var rule=FX.settings(a,item.shape,token)
		if not rule.enabled or rule.strength<=0:
			restore_drag()
			notice=L10n.pair("Влияние отключено. Проверьте силу.","Influence disabled. Check strength.")
			return
		accumulate(drafts,a,change.points)
		accumulate(handles,a,change.handles)
		update_preview(a)
		var now=pre_anchors(a,item.shape)
		for i in change.points:
			if (now[i]-item.anchors[i]-change.points[i]).length()>0.001:
				restore_drag()
				notice=L10n.pair("Проверьте приоритет и силу всех участников.","Check priority and strength on all members.")
				return

func discard():
	drag.clear()
	for m in members:
		if is_instance_valid(m.art):
			m.art.preview_key={}
			if not m.art.preview_channels.is_empty():
				m.art.preview_channels={}
				m.art.motion_version+=1
			m.art.queue_redraw()
	drafts.clear()
	handles.clear()
	channel_drafts.clear()
	notice=L10n.t("Черновик отменён. Сохранённые ключи не изменились.")
	refresh()

func finish():
	if not active:return
	if pending() or not drag.is_empty() or scrubbing:
		fail(L10n.t("Сначала запишите или отмените черновик."))
		return
	stop(L10n.t("Групповая правка завершена."))

func stop(reason=""):
	if is_instance_valid(session_history) and session_history.version_changed.is_connected(on_history):session_history.version_changed.disconnect(on_history)
	session_history=null
	if active:
		cancel_scrub()
		active=false
		discard()
	drag.clear()
	drafts.clear()
	handles.clear()
	channel_drafts.clear()
	bone=null
	token=""
	notice=reason
	if reason!="" and host.workspace.layers.alive:host.workspace.layers.status.text=reason
	refresh()

func commit():
	if not valid() or not drag.is_empty() or scrubbing or not pending():return false
	var x=roundi(coordinate)
	if x==0 or absf(coordinate-x)>0.001:return fail(L10n.pair("Выберите позицию ключа вне нейтрали.","Choose a key position away from neutral."))
	var changes={}
	for m in members:
		var a=m.art
		if drafts.has(a) or handles.has(a):
			changes[a]=a.PoseTangents.write(a,m.shape,token,x,drafts.get(a,{}),handles.get(a,{}),true)
	for a in channel_drafts:
		var data=changes.get(a,a.parameters.duplicate(true))
		if not data[token].has("channels"):data[token]["channels"]={}
		for kind in channel_drafts[a]:
			if kind=="drawing_frame":continue
			var channel=data[token].channels.get(kind,{"base":channel_base(a,kind),"samples":{}})
			if kind=="drawing_x":channel.frame=channel_drafts[a].drawing_frame
			channel.samples[x]=channel_drafts[a][kind]
			data[token].channels[kind]=channel
		changes[a]=data
	# Clear previews before any history listener recomputes geometry.
	discard()
	var h=host.get_undo_redo()
	mutating=true
	h.create_action(L10n.t("Групповой ключ ")+str(display(x)),UndoRedo.MERGE_DISABLE,scene)
	for a in changes:
		h.add_do_property(a,"parameters",changes[a])
		h.add_undo_property(a,"parameters",a.parameters)
	h.commit_action()
	mutating=false
	for m in members:m.params=m.art.parameters.duplicate(true)
	notice=L10n.pair("Записано рисунков: %d · ключ %s","Saved drawings: %d · key %s")%[changes.size(),display(x)]
	refresh()
	return true

func display(key):
	return bone.display_value(key) if bone is Param.Shared else key

func refresh():
	if not is_instance_valid(panel):return
	var names=PackedStringArray()
	for m in members:
		if is_instance_valid(m.art):names.append(str(m.art.name))
	member_list.text=L10n.t("Участники: ")+", ".join(names) if not names.is_empty() else L10n.t("Участники не выбраны.")
	source.disabled=active or bones.is_empty()
	title.editable=not active and (source.selected<0 or source.selected>=bones.size() or not is_instance_valid(bones[source.selected]) or bones[source.selected] is Bone2D)
	begin_button.disabled=active or members.is_empty() or bones.is_empty()
	edit_range.visible=active and bone is Param.Shared
	if not edit_range.visible:edit_range.set_pressed_no_signal(false)
	var resizing=edit_range.button_pressed
	edit_range.disabled=pending() or scrubbing or not drag.is_empty()
	policy.visible=resizing
	apply_range.visible=resizing
	apply_range.disabled=edit_range.disabled
	range_row.visible=resizing or (not active and source.selected>=0 and source.selected<bones.size() and bones[source.selected]==null)
	var driver=bone if active else (bones[source.selected] if source.selected>=0 and source.selected<bones.size() else null)
	var unit=driver.unit() if driver is Param.Shared else ("°" if driver is Bone2D else "%")
	var shortcuts=[0,45,90]
	if driver is Param.Shared and driver.domain!=Param.Shared.DEFAULT:shortcuts=driver.domain.duplicate()
	for c in [pose,pose_slider]:
		if driver is Param.Shared:ParameterSlider.limits(c,driver.domain[0],driver.domain[2],driver.increment())
		elif driver is Bone2D:ParameterSlider.limits(c,-179,180,1)
		else:ParameterSlider.limits(c,-100,100,1)
		c.set_value_no_signal(display(coordinate))
		c.editable=active and not pending() and drag.is_empty()
	pose.suffix=unit
	for i in pose_buttons.size():
		var b=pose_buttons[i]
		b.visible=shortcuts.find(shortcuts[i])==i
		b.text=String.num(shortcuts[i],3).trim_suffix(".0")+unit
		b.set_meta("pose_value",shortcuts[i])
		b.disabled=not pose.editable
	commit_button.disabled=not active or not pending() or not drag.is_empty() or scrubbing
	discard_button.disabled=not active or (not pending() and drag.is_empty())
	finish_button.disabled=not active or pending() or not drag.is_empty() or scrubbing
	tools.row.visible=active
	scope.disabled=pending() or not drag.is_empty() or scrubbing
	tools.tool.disabled=not drag.is_empty()
	if scope.selected==1 and active:
		var problem=Drawing.reason(self)
		tools.info.text=problem if problem else L10n.pair("Угол, положение и масштаб всей группы","Group position, rotation and scale")
		tools.info.tooltip_text=tools.info.text
	hold.visible=scope.selected==0
	hold.disabled=pending() or not drag.is_empty() or scrubbing
	if active:
		hold.set_pressed_no_signal(members.all(func(m):return is_instance_valid(m.art) and m.art.parameters.get(token,{}).get("hold",false)))
	var pair=corner()
	corner_button.visible=scope.selected==0 and not pair.is_empty()
	if pair:
		var saved=members.any(func(m):return m.art.parameters[token].get("xy_corners",{}).get(m.shape.svg_id,{}).get(pair.y,{}).has(pair.index))
		corner_button.disabled=scrubbing or not drag.is_empty() or not handles.is_empty() or not channel_drafts.is_empty() or (not saved and not drafts)
		corner_button.text=(L10n.pair("Удалить угол XY","Delete XY corner") if saved and not drafts else L10n.pair("Записать угол XY","Save XY corner"))+" · "+pair.title
		corner_button.tooltip_text=L10n.pair("Только смещения узлов при крайних X и Y. Обычная запись меняет X.","Point offsets at both extremes only. Regular commit changes X.")
	first_key.visible=active and marks().size()==1
	first_key.disabled=pending() or scrubbing or not drag.is_empty()
	channel_row.visible=active
	channel_info.visible=active
	refresh_channel_value()
	refresh_marks()
	hint.text=notice if notice!="" else (L10n.t("Тяните цветные узлы. Пунктир — до Warp, поверхности и шва; конечный рисунок отображается одновременно. Ключ в сцене и F5 появится только после записи.") if active else L10n.t("Назначьте один существующий источник или новый именованный ползунок."))
	if active and coordinate==0:hint.text+=L10n.pair(" Нейтраль — исходная форма."," Neutral is the original shape.")
	if pending():hint.text+=L10n.t(" Черновик: %d кривых, %d свойств.")%[members.filter(func(m):return drafts.has(m.art) or handles.has(m.art)).size(),channel_drafts.size()]
	if is_instance_valid(host):
		host.redraw_atelier()
		host.workspace.desk.schedule()
		host.effect_context.schedule()
		if host.edit_screen.active:host.edit_screen.refresh()

func hit(p):
	var best=10.0
	var result={}
	var ordered=members.duplicate()
	ordered.sort_custom(func(a,b):return host.picking.depth(a.art)>host.picking.depth(b.art) if host.picking.depth(a.art)!=host.picking.depth(b.art) else a.art.is_greater_than(b.art))
	for m in ordered:
		var a=m.art
		var s=m.shape
		var pts=xf(a,s)*pre_anchors(a,s)
		for i in pts.size():
			if i==pts.size()-1 and Gesture.joined(s):continue
			var d=pts[i].distance_to(p)
			if d<best:
				best=d
				result={"art":a,"point":i,"shape":s}
	return result

func draw(overlay):
	if not active or not valid():return
	if scope.selected==1:
		Drawing.draw(self,overlay)
		return
	for m in members:
		var a=m.art
		var pts=xf(a,m.shape)*pre_anchors(a,m.shape)
		var delta=pre_delta(a,m.shape)
		var path=xf(a,m.shape)*a.posed_contour(m.shape,null,delta)
		if path.size()>1 and (a.has_warp() or a.has_surface() or not a.seam_rules.is_empty() or a.effects.has("slide")):
			for i in range(1,path.size()):
				overlay.draw_dashed_line(path[i-1],path[i],Color(Color("69dfc4"),0.7),1.0,4)
		for i in pts.size():
			if i==pts.size()-1 and Gesture.joined(m.shape):continue
			var marked=drafts.get(a,{}).has(i)
			overlay.draw_circle(pts[i],6,Color("132135"))
			overlay.draw_circle(pts[i],4,Color("ffbb57") if marked else Color("6cf7d5"))
		tools.draw(overlay,a,m.shape,xf(a,m.shape),pts)

func input(e):
	if not active:return false
	if not valid():return true
	if e is InputEventKey and e.pressed:
		if e.alt_pressed and not e.shift_pressed and not e.echo and not e.is_command_or_control_pressed() and e.keycode in [KEY_N,KEY_V,KEY_L,KEY_G,KEY_M]:
			fail(lock_reason())
			return true
		if e.keycode==KEY_ESCAPE:
			if scrubbing:
				cancel_scrub()
				refresh()
			elif not drag.is_empty():
				cancel_drag()
				notice=L10n.t("Последний жест отменён.")
				refresh()
			elif pending():discard()
			else:finish()
			return true
		if e.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			commit()
			return true
		if e.keycode==KEY_Z and e.is_command_or_control_pressed() and (pending() or not drag.is_empty()):
			if not drag.is_empty():cancel_drag()
			else:discard()
			refresh()
			return true
		return false
	if not drag.is_empty():
		if host.edit_screen.active and e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel_drag()
			notice=L10n.t("Последний жест отменён: кнопка отпущена вне холста.")
			refresh()
			return true
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
			cancel_drag()
			refresh()
			return true
		if e is InputEventMouseMotion or (e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT):
			notice=""
			apply_gesture(e.position)
			if e is InputEventMouseButton:drag.clear()
			refresh()
			return true
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return false
	if not e.pressed:return true
	var h=hit(e.position)
	if tools.tool.selected==tools.POINT and e.shift_pressed and h:
		tools.toggle(h.art,h.point)
		host.redraw_atelier()
		return true
	if coordinate==0 or absf(roundf(coordinate)-coordinate)>0.001:
		fail(L10n.pair("Для правки выберите позицию вне нейтрали.","Choose a position away from neutral to edit."))
		return true
	if scope.selected==1:
		drag=Drawing.begin(self,e.position)
		refresh()
		return true
	if members.any(func(m):return m.art.drawing_transform()!=Transform2D.IDENTITY):
		fail(L10n.pair("Верните трансформацию в нейтраль для правки точек.","Reset the drawing transform before editing points."))
		return true
	var items=[]
	for m in members:
		items.append({"art":m.art,"shape":m.shape,"xf":xf(m.art,m.shape),"anchors":pre_anchors(m.art,m.shape)})
	drag=tools.begin(e,items,h)
	if drag:
		drag.prior=drafts.duplicate(true)
		drag.handles=handles.duplicate(true)
	refresh()
	return true

func lock_reason():
	return L10n.t("Правится общий ключ. Запишите или отмените черновик, затем завершите режим «Групповой ключ».") if active else ""

func pending():
	return not drafts.is_empty() or not handles.is_empty() or not channel_drafts.is_empty()

func source_selected(i):
	if active or i<0 or i>=bones.size():return
	if bones[i] is Param.Shared:title.text=bones[i].parameter_title
	refresh()

func source_raw():
	return bone.value if bone is Param.Shared else bone.rotation

func start_scrub(control: ParameterSlider = null):
	if not active or scrubbing or pending() or not drag.is_empty():return
	scrub_slider = control
	scrubbing=true
	initial_raw=source_raw()
	preview_raw=initial_raw

func finish_scrub(_changed=true):
	if not scrubbing:return
	if not active:
		cancel_scrub()
		return
	if not valid():return
	scrub_slider = null
	if not is_equal_approx(source_raw(),preview_raw):
		scrubbing=false
		coordinate=Param.source_value(bone)
		fail(L10n.t("Значение изменено извне. Предпросмотр не записан."))
		return
	scrubbing=false
	mutating=true
	host.change(bone,"value" if bone is Param.Shared else "rotation",initial_raw,source_raw(),L10n.t("Поза общего действия"))
	mutating=false
	refresh()

func pre_delta(a,s):
	return FX.solve(a,s,-1,true).delta if not a.effects.is_empty() else a.offsets(s)

func pre_anchors(a,s):
	var result=a.base_anchors(s)
	var delta=pre_delta(a,s)
	for i in result.size():result[i]+=delta[i]
	return result

func eligible_channel(a,kind):
	if not is_instance_valid(a) or not member(a):return false
	if kind in Art.DRAWING or kind=="drawing_frame":return true
	if kind=="warp" and not a.has_warp():return false
	if kind=="slide" and (not a.effects.get("slide",{}).get("enabled",false) or a.effects.get("slide",{}).get("mode",-1) not in [1,2]):return false
	if kind in ["view","pitch"] and not a.relief:return false
	if kind in ["offset_x","offset_y"] and not a.has_surface():return false
	if kind not in ["warp","slide","view","pitch","offset_x","offset_y"]:return false
	for id in a.parameters:
		if id!=token and a.parameters[id].get("channels",{}).has(kind):return false
	return true

func channel_base(a,kind):
	if kind in Art.DRAWING:return Art.DRAWING[kind]
	var base=100.0
	match kind:
		"slide":base=a.slide_position
		"view","pitch":base=a.relief.get(kind,0.0)
		"offset_x":base=a.surface_x
		"offset_y":base=a.surface_y
	return float(a.parameters.get(token,{}).get("channels",{}).get(kind,{}).get("base",base))

# An older scene may still own a channel after its assignment was detached.
# Keep it available for explicit removal, never for staging.
func listed_channel(a,kind):
	return eligible_channel(a,kind) or (kind in ["slide","warp"] and is_instance_valid(a) and a.parameters.get(token,{}).get("channels",{}).has(kind))

func update_channel_targets():
	channel_target.clear()
	for m in members:
		var a=m.art
		if ["warp","slide","view","pitch","offset_x","offset_y"].any(func(kind):return listed_channel(a,kind)):
			channel_target.add_item(str(a.name))
			channel_target.set_item_metadata(channel_target.item_count-1,a)
	update_channel_kinds()

func update_channel_kinds():
	channel_kind.clear()
	if channel_target.selected>=0:
		var a=channel_target.get_item_metadata(channel_target.selected)
		for pair in [["warp",L10n.t("Сила Warp")],["slide",L10n.t("Ход шва")],
				["view",L10n.t("Объём · поворот")+" X"],["pitch",L10n.pair("Объём · наклон Y","Surface · tilt Y")],
				["offset_x",L10n.t("Рисунок X")],["offset_y",L10n.t("Рисунок Y")]]:
			if listed_channel(a,pair[0]):
				channel_kind.add_item(pair[1])
				channel_kind.set_item_metadata(channel_kind.item_count-1,pair[0])
	refresh_channel_value()

func refresh_channel_value():
	var enabled=active and channel_target.selected>=0 and channel_kind.selected>=0 and coordinate!=0 and not scrubbing and drag.is_empty()
	channel_value.editable=enabled
	channel_apply.disabled=not enabled
	channel_remove.disabled=true
	channel_info.text=L10n.pair("Доступны свойства Warp, скользящего шва и поверхности 2.5D после их назначения.","Assign a Warp, sliding seam or 2.5D surface to key its properties.") if channel_target.item_count==0 else L10n.pair("Свойство следует параметру. В нейтрали действует исходное значение.","The property follows the parameter. Neutral uses the original value.")
	if channel_target.selected<0 or channel_kind.selected<0:return
	var a=channel_target.get_item_metadata(channel_target.selected)
	if not is_instance_valid(a):return
	var kind=channel_kind.get_item_metadata(channel_kind.selected)
	var assigned=a.parameters.get(token,{}).get("channels",{}).has(kind)
	channel_remove.disabled=not active or pending() or scrubbing or not assigned
	if kind in ["slide","warp"] and not eligible_channel(a,kind):
		channel_value.editable=false
		channel_apply.disabled=true
		if kind=="warp":
			channel_info.text=L10n.pair("Сила Warp недоступна. «Снять свойство» удалит привязку параметра.","Warp strength is unavailable. Remove property unlinks this channel.") if assigned else L10n.pair("Управление силой Warp снято.","Warp strength control removed.")
		elif assigned:
			channel_info.text=L10n.pair("Ход шва недоступен. «Снять свойство» удалит привязку параметра.","Seam travel is unavailable. Remove property unlinks this channel.")
		else:
			channel_info.text=L10n.pair("Управление ходом шва снято.","Seam travel control removed.")
	a.refresh_values()
	ParameterSlider.limits(channel_value,0 if kind in ["warp","slide"] else -100,100,channel_value.step)
	channel_value.set_value_no_signal(a.parameter_value(kind,channel_base(a,kind)))

func stage_channel(value):
	if not active or not valid() or coordinate==0 or absf(roundf(coordinate)-coordinate)>0.001 or scrubbing or not drag.is_empty() or channel_target.selected<0 or channel_kind.selected<0:return false
	var a=channel_target.get_item_metadata(channel_target.selected)
	var kind=channel_kind.get_item_metadata(channel_kind.selected)
	if not eligible_channel(a,kind):return false
	var next=clampf(float(value),channel_value.min_value,100)
	var d=channel_drafts.get(a,{}).duplicate()
	d[kind]=next
	channel_drafts[a]=d
	a.preview_channels=d.duplicate()
	a.motion_version+=1
	a.queue_redraw()
	notice=""
	refresh()
	return true

# The existing Parameters title must not assign contour tracks to a rig
# that only drives a mesh. Go through the guarded Layers action, then select
# the original source only if that very same mesh is still being edited.
func open_mesh_source(control) -> bool:
	var desk=host.workspace.desk
	if not host.edit_screen.active or desk.shared_targets(control):return false
	var users=desk.shared_targets(control,true)
	if not users:return false
	var owner=users[0].skin_owner()
	var layers=host.workspace.layers
	if users.any(func(a):return a.skin_owner()!=owner):
		layers.status.text=L10n.pair("Общий параметр нескольких сеток. Выберите сетку в слоях.", "Several meshes share this parameter. Select a mesh in Layers.")
		return true
	if host.edit_screen.gesture_active() or host.rig.has_preview():return true
	for row in layers.deformers.entries.values():
		if row.owner!=owner or row.mode!="weights":continue
		layers.deformers.request(layers,row,layers.deformers.OPEN)
		_select_mesh_key.call_deferred(owner,control)
		break
	return true

func _select_mesh_key(owner,control):
	if not is_instance_valid(host) or not is_instance_valid(owner) or not is_instance_valid(control):return
	var w=host.weights
	if host.edit_screen.mode!="weights" or w.target!=owner or not w.available() or not owner.field:return
	if not owner.field.key_track or owner.field.key_track.source!=control or w.cage_pose.active():return
	w.cage_pose.button.button_pressed=true
	var keys=w.cage_pose.keys
	keys.sync(w)
	for i in range(1,keys.mode.item_count):
		if keys.mode.get_item_metadata(i)==control:
			keys.mode.select(i)
			keys.choose(i,w)
			return

func open_for_source(control):
	if not is_instance_valid(control) or not (control is Param.Shared or control is Bone2D):return false
	if active:return bone==control
	var root=control.get_parent()
	while is_instance_valid(root) and not root.has_meta("atelier_group"):root=root.get_parent()
	if not is_instance_valid(root):return false
	var selected=[]
	for a in root.find_children("*","Node2D",true,false):
		if a is Art and a.figure==root and a.parameters.has(str(control.get_meta(Param.ID,""))):selected.append(a)
	if selected.is_empty():return false
	open(selected,control)
	return source.selected>=0 and bones[source.selected]==control

func marks():
	var list=[0]
	if not active:return list
	for m in members:
		if not is_instance_valid(m.art):continue
		var data=m.art.parameters.get(token,{})
		for k in data.get("tracks",{}).get(m.shape.svg_id,{}):
			if not list.has(k):list.append(k)
		for c in data.get("channels",{}).values():
			for k in c.get("samples",{}):
				if not list.has(k):list.append(k)
	list.sort()
	return list

func refresh_marks():
	var list=marks()
	pose_slider.set_marks(list.map(display),display(0))
	key_list.clear()
	for k in list:
		key_list.add_item(L10n.t("Ключ: ")+String.num(display(k),3).trim_suffix(".0"))
		key_list.set_item_metadata(key_list.item_count-1,display(k))
		if is_equal_approx(float(k),coordinate):key_list.select(key_list.item_count-1)
	if not list.has(roundi(coordinate)):key_list.select(-1)
	key_list.disabled=not active or pending() or scrubbing or not drag.is_empty()
	key_remove.disabled=key_list.disabled or coordinate==0 or not list.has(roundi(coordinate))

func batch(changes,label):
	if changes.is_empty():return false
	var h=host.get_undo_redo()
	mutating=true
	h.create_action(label,UndoRedo.MERGE_DISABLE,scene)
	for a in changes:
		h.add_do_property(a,"parameters",changes[a])
		h.add_undo_property(a,"parameters",a.parameters)
	h.commit_action()
	mutating=false
	for m in members:m.params=m.art.parameters.duplicate(true)
	refresh()
	return true

func remove_key():
	if not active or not valid() or pending() or scrubbing or not drag.is_empty() or coordinate==0:return false
	var k=roundi(coordinate)
	var changes={}
	for m in members:
		var a=m.art
		var data=a.parameters.duplicate(true)
		var t=data[token]
		var samples=t.tracks.get(m.shape.svg_id,{})
		samples.erase(k)
		a.PoseTangents.sync_time(t,m.shape.svg_id,k)
		for c in t.get("channels",{}).values():c.samples.erase(k)
		if t.get("channels",{}).has("drawing_x") and t.channels.drawing_x.samples.is_empty():
			for kind in Art.DRAWING:t.channels.erase(kind)
		if data!=a.parameters:changes[a]=data
	return batch(changes,L10n.t("Удалить общий ключ ")+str(k))

func remove_channel():
	if not active or not valid() or pending() or scrubbing or not drag.is_empty() or channel_target.selected<0 or channel_kind.selected<0:return false
	var a=channel_target.get_item_metadata(channel_target.selected)
	var kind=channel_kind.get_item_metadata(channel_kind.selected)
	var data=a.parameters.duplicate(true)
	if not data[token].get("channels",{}).has(kind):return false
	data[token].channels.erase(kind)
	return batch({a:data},L10n.t("Снять управление свойством"))

func cancel_scrub():
	if not scrubbing:return
	scrubbing=false
	# Restore only our own transient value. A newer Undo/scene edit wins.
	if is_instance_valid(bone):
		if is_equal_approx(source_raw(), preview_raw):
			bone.set("value" if bone is Param.Shared else "rotation", initial_raw)
		coordinate = Param.source_value(bone)
		solve_figure_pose()
	if is_instance_valid(scrub_slider):
		scrub_slider.discard_drag(display(coordinate) if is_instance_valid(bone) else scrub_slider.value)
	scrub_slider = null

func solve_figure_pose():
	# Multi-artist selection may leave the native rig editor without one root;
	# the session's verified Figure is still authoritative.
	if is_instance_valid(figure):
		for n in figure.find_children("*","Node2D",true,false):
			if n is Layer and n.figure==figure:
				n.solve()
				if n.field:n.update_skin()
	for m in members:
		if is_instance_valid(m.art):m.art.refresh_values()

