@tool
extends RefCounted
const L10n = preload("localization.gd")

const Controller=preload("../runtime/motion/controller.gd")
const Art=preload("../runtime/art.gd")
const Param=preload("../runtime/parameter.gd")
const Gesture=preload("gesture.gd")
var host
var panel=VBoxContainer.new()
var source=OptionButton.new()
var track=OptionButton.new()
var title=LineEdit.new()
var edit=Button.new()
var auto=CheckBox.new()
const ParameterSlider = preload("parameter_slider.gd")
var slider := ParameterSlider.new()
var number=SpinBox.new()
var lane=preload("track_sheet.gd").new()
var hint=Label.new()
var art
var bone
var shape
var id=""
var list=[]
var moving=-1
var tools=preload("keyform_tools.gd").new()
var gesture={}
var scrub: bool:
	get: return scrub_node != null
var scrub_track := ""
var scrub_slider: ParameterSlider
var initial=0.0
var scrub_node
var scrub_prop=""
var preview_raw=0.0
var signature=""
var overview=OptionButton.new()
var switching=false
var quick=[]


func action(row,caption,callback):
	var b=Button.new()
	b.text=caption
	row.add_child(b)
	b.pressed.connect(callback)

func setup(plugin):
	host=plugin
	var row=HBoxContainer.new()
	panel.add_child(row)
	for picker in [track,source]:
		picker.fit_to_longest_item=false
		picker.custom_minimum_size.x=170
		row.add_child(picker)
	track.item_selected.connect(_track_chosen)
	source.item_selected.connect(func(_i):choose())
	title.placeholder_text=L10n.t("Имя параметра")
	title.custom_minimum_size.x=130
	row.add_child(title)
	action(row,L10n.t("Назначить"),assign)
	edit.text=L10n.t("Править форму")
	edit.toggle_mode=true
	edit.toggled.connect(func(on):
		cancel()
		if on:
			host.stop_drawing()
			host.stop_move()
			host.weights.stop()
			host.rig.select(host.rig.OFF)
		refresh())
	row.add_child(edit)
	auto.text=L10n.t("Автоключ")
	auto.button_pressed=true
	row.add_child(auto)
	tools.setup(panel,host.redraw_atelier)
	var scope=Label.new()
	scope.text=L10n.pair("Форма · точки","Shape points")
	scope.tooltip_text=L10n.pair("Для трансформации рисунка откройте «Групповой ключ» даже для одного слоя.","Use Group key for whole-drawing transforms, even for a single layer.")
	tools.row.add_child(scope)
	tools.row.move_child(scope,0)
	var bar=HBoxContainer.new()
	panel.add_child(bar)
	overview.custom_minimum_size.x=165
	overview.tooltip_text=L10n.t("Выбрать дорожку фигуры")
	overview.fit_to_longest_item=false
	overview.item_selected.connect(jump)
	bar.add_child(overview)
	for direction in [-1,1]:
		var step_button=Button.new()
		step_button.text="‹" if direction<0 else "›"
		step_button.tooltip_text=L10n.t("Предыдущий ключ") if direction<0 else L10n.t("Следующий ключ")
		step_button.pressed.connect(step_key.bind(direction))
		bar.add_child(step_button)
	bar.add_child(number)
	number.custom_minimum_size.x=112
	var stack=VBoxContainer.new()
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_child(stack)
	stack.add_child(slider)
	stack.add_child(lane)
	lane.picked.connect(sheet_pick)
	lane.moved.connect(sheet_move)
	lane.motor.connect(func(i):
		if not host.workspace.layers.guard("motors"):return
		sheet_pick(i,null)
		edit.button_pressed=false
		host.motors.request=[art,"manual" if id==Param.MANUAL else "angle/"+str(id)]
		host.workspace.run("motors")
		host.motors.command("play",-2))
	lane.scrubbing.connect(func(on):
		if on and ready():
			start_scrub()
		else:finish_scrub())
	stack.size_flags_vertical=Control.SIZE_EXPAND_FILL
	lane.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	slider.drag_started.connect(start_scrub.bind("", slider))
	slider.drag_ended.connect(func(_changed): finish_scrub())
	slider.edit_requested.connect(set_angle)
	slider.edit_cancelled.connect(cancel_scrub)
	number.value_changed.connect(set_angle)
	action(bar,"0",func():set_angle(0))
	for x in [45,90]:
		action(bar,str(x)+"°",set_angle.bind(x))
		quick.append(bar.get_child(-1))
	action(bar,L10n.t("+ Ключ"),func():record({}))
	action(bar,L10n.t("Удалить"),remove)
	hint.clip_text=true
	panel.add_child(hint)
	plugin.workspace.add_page(panel,L10n.t("Ключи"))
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():
			sync(true)
		else:
			host.workspace.capture_key()
			stop())

func close():
	stop()
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func cancel():
	gesture.clear()
	if host.group_keys.active:
		moving=-1
		return
	if is_instance_valid(art) and not art.preview_key.is_empty():
		art.preview_key={}
		art.queue_redraw()
	moving=-1
	host.redraw_atelier()

func stop():
	tools.reset()
	if host.edit_screen.active:cancel_scrub()
	else:finish_scrub()
	cancel()
	edit.set_pressed_no_signal(false)

func ready():
	return not host.group_keys.active and is_instance_valid(art) and art.is_inside_tree() and not host.workspace.layers.protected(art) and is_instance_valid(shape) and (not host.edit_screen.active or (art.owner==EditorInterface.get_edited_scene_root() and art.document.get("shapes",[]).has(shape) and (not is_instance_valid(bone) or not host.workspace.layers.protected(bone)))) and (id==Param.MANUAL or (is_instance_valid(bone) and bone.is_inside_tree()))

func bound():
	return ready() and id!="" and art.parameters.has(id)

func editing():
	return edit.button_pressed and bound() and panel.is_visible_in_tree()

func rebuild_overview():
	overview.clear()
	overview.add_item(L10n.t("Дорожки фигуры"))
	if not is_instance_valid(host.rig.root):return
	for node in host.rig.root.find_children("*","Node2D",true,false):
		if not node is Art or node.figure!=host.rig.root:continue
		for token in node.parameters:
			var param=node.parameters[token]
			if token!=Param.MANUAL and not Param.find_source(node.figure,str(token)) is Bone2D:continue
			for name in param.tracks:
				var marks=param.tracks[name].keys()
				marks.sort()
				var label=param.title+" · "+str(node.name)+" / "+name+"  "+str(marks)
				overview.add_item(label)
				var idx=overview.item_count-1
				overview.set_item_tooltip(idx,str(host.rig.root.get_path_to(node))+"  "+label)
				overview.set_item_metadata(idx,[node,token,name])
				if node==art and token==id and is_instance_valid(shape) and name==shape.svg_id:
					overview.select(idx)

func sheet_pick(i,v):
	if i+1>=overview.item_count:return
	if overview.selected!=i+1:jump(i+1)
	if bound() and v!=null:set_angle(v)

func sheet_move(i,old,v):
	if i+1!=overview.selected or not bound() or not keys().has(old):return
	if v==0 or keys().has(v):
		hint.text=L10n.t("Значение занято. Ноль защищён.")
		return
	move_key(old,int(v))

func update_sheet():
	if not panel.is_visible_in_tree():return
	var rows=[]
	var saved={}
	if is_instance_valid(host.rig.root):
		for child in host.rig.root.get_children():
			if child is Controller:saved=child.motors
	for i in range(1,overview.item_count):
		var data=overview.get_item_metadata(i)
		var node=data[0]
		if not is_instance_valid(node) or not node.parameters.has(data[1]):return
		var param=node.parameters[data[1]]
		if not param.tracks.has(data[2]):return
		var marks=param.tracks[data[2]].keys()
		if not marks.has(0):marks.append(0)
		marks.sort()
		node.refresh_values()
		var manual=data[1]==Param.MANUAL
		var val=node.values.get(data[1],0.0)
		var caption=param.title+" · "+str(node.name)
		if param.tracks.size()>1:caption+=" / "+data[2]
		var key=str(node.get_meta("atelier_motion_id",""))+"/"+("manual" if manual else "angle/"+str(data[1]))+"/"
		rows.append({"assigned":saved.has(key),"label":caption,"value":str(snappedf(val,0.1))+("%" if manual else "°"),"now":val,
			"marks":marks,"limit":100.0 if manual else 180.0,"motor":true})
	lane.set_tracks(rows,overview.selected-1)

func step_key(direction):
	if not bound():return
	var marks=keys().keys()
	if not marks.has(0):marks.append(0)
	marks.sort()
	if direction<0:marks.reverse()
	for mark in marks:
		if (mark-current())*direction>0.001:
			set_angle(mark)
			return

func jump(i):
	if host.group_keys.active or i<1:return
	var data=overview.get_item_metadata(i)
	if not is_instance_valid(data[0]):return
	host.focus(data[0])
	host.sync()
	var found=false
	for j in source.item_count:
		var token=list[j].get_meta(Param.ID,"") if j<list.size() else Param.MANUAL
		if token==data[1]:
			source.select(j)
			found=true
	for j in track.item_count:
		if track.get_item_metadata(j).svg_id==data[2] and found:
			track.select(j)
			choose()
			return
	hint.text=L10n.t("Проверьте исходную кость и контур этой дорожки.")

# When a path is explicit, the picker uses that exact validated resource.
# A missing or ambiguous target must not fall through to the first path.
func _select_path():
	if not host.edit_screen.active or not host.picking.path_intent() or host.workspace.key_held():
		return
	var target = host.picking.path_primary().get("shape") if host.pen.selected_path_count() == 1 else null
	for i in track.item_count:
		if track.get_item_metadata(i) == target:
			track.select(i)
			return
	track.select(-1)


func _track_chosen(i: int):
	if host.edit_screen.active and host.picking.path_intent():
		var path = track.get_item_metadata(i)
		if not host.picking.select_path_targets([{"art": art, "id": path.svg_id}]):
			_select_path()
			hint.text = L10n.pair("Проверьте видимость и доступность контура.", "Check path visibility and access.")
			return
	choose()


func sync(entering := false):
	var next=host.chosen if host.chosen is Art and is_instance_valid(host.rig.root) else null
	var bones=host.rig.bones() if next else []
	var sig=str([next,bones,next.document.get("shapes",[]) if next else []])
	if sig == signature:
		if entering:
			_select_path()
			choose()
		else:
			refresh()
		return
	stop()
	signature=sig
	art=next
	track.clear()
	source.clear()
	list=bones
	if art:
		for s in art.document.get("shapes",[]):
			if s.curve and s.curve.point_count>=2 and s.png.is_empty():
				track.add_item(str(art.name)+" · "+s.svg_id)
				track.set_item_metadata(track.item_count-1,s)
		for b in bones:
			source.add_item(L10n.t("Угол · ")+str(b.name))
			source.set_item_tooltip(source.item_count-1,str(host.rig.root.get_path_to(b)))
		source.add_item(L10n.t("Вручную · %"))
		for i in source.item_count:
			var token=bones[i].get_meta(Param.ID,"") if i<bones.size() else Param.MANUAL
			if art.parameters.has(token):
				source.select(i)
				break
	if panel.is_visible_in_tree():
		_select_path()
	choose()

func choose():
	stop()
	shape=track.get_item_metadata(track.selected) if track.selected>=0 else null
	bone=list[source.selected] if source.selected>=0 and source.selected<list.size() else null
	switching=true
	var limit=180 if bone else 100
	for control in [slider,number]:
		control.min_value=-limit
		control.max_value=limit
		control.step=1
	switching=false
	number.suffix="°" if bone else "%"
	for b in quick:b.text=str(45*(quick.find(b)+1))+number.suffix
	refresh()
	title.text=art.parameters[id].title if bound() else (L10n.t("Сгиб") if bone else L10n.t("Форма"))
	if bound() and panel.is_visible_in_tree() and not host.workspace.key_held():edit.button_pressed=true

func assign():
	if not ready():return
	cancel()
	var data=art.parameters.duplicate(true)
	var token=id if id!="" else Resource.generate_scene_unique_id()+"_"+str(bone.get_instance_id())
	var name=title.text.strip_edges()
	if name=="":name=L10n.t("Сгиб") if bone else L10n.t("Форма")
	if not data.has(token):data[token]={"tracks":{}}
	data[token].title=name
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Назначить параметр"),UndoRedo.MERGE_DISABLE,art)
	if id=="":
		h.add_do_method(bone,"set_meta",Param.ID,token)
		h.add_undo_method(bone,"remove_meta",Param.ID)
	h.add_do_property(art,"parameters",data)
	h.add_undo_property(art,"parameters",art.parameters)
	h.commit_action()
	refresh()
	edit.button_pressed=true

func keys():
	if not bound():return {}
	return art.parameters[id].tracks.get(shape.svg_id,{})

func read_raw():
	return bone.rotation if bone else art.manual_value

func current():
	return Param.angle(bone) if bone else art.manual_value

func refresh():
	host.workspace.desk.schedule()
	id=bone.get_meta(Param.ID,"") if is_instance_valid(bone) else Param.MANUAL
	if not scrub and panel.is_visible_in_tree():rebuild_overview()
	update_sheet()
	edit.disabled=not bound()
	tools.row.visible=bound() and edit.button_pressed
	if edit.disabled:edit.set_pressed_no_signal(false)
	slider.editable=ready()
	slider.set_marks(keys().keys()+[0])
	number.editable=ready()
	lane.queue_redraw()
	host.redraw_atelier()
	if host.edit_screen.active:host.edit_screen.refresh()
	if not ready():
		hint.text=L10n.t("Выберите в дереве сам векторный рисунок внутри Figure. Затем выберите кость или ручной параметр.")
		return
	art.refresh_values()
	number.set_value_no_signal(current())
	slider.set_value_no_signal(current())
	if not bound():
		hint.text=L10n.t("Укажите источник, введите имя и нажмите «Назначить». Угол измеряется от исходной позы кости.")
		return
	var marks=keys().keys()
	marks.sort()
	hint.text=art.parameters[id].title+"  ·  "+str(marks)+L10n.t(" | 0 — основа · Ползунок записывает положение · Тяните опорные точки 1D")
	if current()==0:hint.text+=L10n.t("   ·   Для коррекции выберите ненулевую позу")

func set_angle(v):
	if switching or not ready() or (is_instance_valid(bone) and host.workspace.layers.protected(bone)):return
	cancel()
	var x=clampf(roundf(v),slider.min_value,slider.max_value)
	var old=read_raw()
	var value=bone.rest.get_rotation()+deg_to_rad(x) if bone else x
	var target=bone if bone else art
	var prop="rotation" if bone else "manual_value"
	if scrub:
		if target != scrub_node or not is_equal_approx(old, preview_raw):
			cancel_scrub()
			return
		target.set(prop,value)
		preview_raw=read_raw()
	else:host.change(target,prop,old,value,L10n.t("Поза параметра"))
	host.rig.solve()
	var skin=art.skin_owner()
	if skin:skin.update_skin()
	refresh()

func start_scrub(track_key := "", control: ParameterSlider = null):
	if not ready() or scrub:
		return
	initial = read_raw()
	preview_raw = initial
	scrub_node = bone if bone else art
	scrub_prop = "rotation" if bone else "manual_value"
	scrub_track = track_key
	scrub_slider = control

func _end_scrub():
	scrub_node = null
	scrub_track = ""
	scrub_slider = null

func cancel_scrub():
	if not scrub:
		return
	var target = scrub_node
	var control = scrub_slider
	_end_scrub()
	if is_instance_valid(target) and is_equal_approx(target.get(scrub_prop), preview_raw):
		target.set(scrub_prop, initial)
		host.rig.solve()
		if is_instance_valid(art):
			var skin = art.skin_owner()
			if skin:
				skin.update_skin()
	if is_instance_valid(control):
		var restored: float = current() if ready() else control.value
		control.discard_drag(restored)
	refresh()

func finish_scrub():
	if not scrub:
		return
	if not ready() or scrub_node != (bone if bone else art) or not is_equal_approx(read_raw(), preview_raw):
		cancel_scrub()
		return
	var target = scrub_node
	_end_scrub()
	host.change(target, scrub_prop, initial, read_raw(), L10n.t("Поза параметра"))

func record(delta,handles={}):
	if not bound():return
	var x=roundi(current())
	if x==0:
		hint.text=L10n.t("Ноль защищён. Исходный рисунок меняется через «Узлы».")
		return
	if absf(x-current())>0.001:
		hint.text=L10n.t("Выберите целое значение параметра перед правкой.")
		return
	var data=art.PoseTangents.write(art,shape,id,x,delta,handles,true)
	host.change(art,"parameters",art.parameters,data,L10n.t("Ключ контура ")+str(x))
	refresh()

func remove():
	if not bound() or not keys().has(roundi(current())):return
	var data=art.parameters.duplicate(true)
	data[id].tracks[shape.svg_id].erase(roundi(current()))
	art.PoseTangents.sync_time(data[id],shape.svg_id,roundi(current()))
	host.change(art,"parameters",art.parameters,data,L10n.t("Удалить ключ"))
	refresh()

func move_key(old,cursor):
		if not bound() or not keys().has(old):return
		if cursor!=old and cursor!=0 and not keys().has(cursor):
			var data=art.parameters.duplicate(true)
			var samples=data[id].tracks[shape.svg_id]
			samples[cursor]=samples[old]
			samples.erase(old)
			art.PoseTangents.sync_time(data[id],shape.svg_id,old,cursor)
			var h=host.get_undo_redo()
			h.create_action(L10n.t("Сдвинуть ключ"),UndoRedo.MERGE_DISABLE,art)
			h.add_do_property(art,"parameters",data)
			h.add_undo_property(art,"parameters",art.parameters)
			var target=bone if bone else art
			var prop="rotation" if bone else "manual_value"
			h.add_do_property(target,prop,bone.rest.get_rotation()+deg_to_rad(cursor) if bone else float(cursor))
			h.add_undo_property(target,prop,read_raw())
			h.commit_action()
			refresh()
			return
		set_angle(old)

func xf():
	return host.canvas_for(art)*shape.matrix

func draw(overlay):
	if not editing():return
	var pts=xf()*art.anchors(shape)
	for i in pts.size():
		if i==pts.size()-1 and Gesture.joined(shape):continue
		overlay.draw_circle(pts[i],6,Color("132135"))
		overlay.draw_circle(pts[i],4,Color("ffbb57") if i==moving else Color("6cf7d5"))
	tools.draw(overlay,art,shape,xf(),pts)

func input(e):
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			cancel()
			return true
		if e.ctrl_pressed:cancel()
	if not e is InputEventMouse:return false
	if moving>=0:
		if host.edit_screen.active and e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			cancel()
			return true
		if e is InputEventMouseButton and e.pressed and e.button_index==2:
			cancel()
			return true
		var change=tools.evaluate(gesture,e.position)[art]
		art.preview_key={"shape":shape.svg_id,"delta":change.points,"handles":change.handles,"id":id}
		art.queue_redraw()
		host.redraw_atelier()
		if e is InputEventMouseButton and not e.pressed and e.button_index==1:
			var changed=e.position.distance_to(gesture.start)>0.5
			cancel()
			if changed:record(change.points,change.handles)
		return true
	if not e is InputEventMouseButton or not e.pressed or e.button_index!=1:return false
	if absf(xf().determinant())<0.000001:return true
	var pts=xf()*art.anchors(shape)
	var best=10.0
	for i in pts.size():
		var d=pts[i].distance_to(e.position)
		if d<best:
			moving=i
			best=d
	var hit={"art":art,"point":moving} if moving>=0 else {}
	moving=-1
	if tools.tool.selected==tools.POINT and e.shift_pressed and hit:
		tools.toggle(art,hit.point)
		host.redraw_atelier()
		return true
	if roundi(current())==0 or absf(current()-roundi(current()))>0.001 or (not auto.button_pressed and not keys().has(roundi(current()))):
		moving=-1
		hint.text=L10n.t("Выберите ненулевое целое значение и включите автоключ или нажмите «+ Ключ».")
		return true
	if art.drawing_transform()!=Transform2D.IDENTITY:
		hint.text=L10n.pair("Сначала верните трансформацию рисунка в нейтраль.","Reset the drawing transform to neutral before editing points.")
		return true
	gesture=tools.begin(e,[{"art":art,"shape":shape,"xf":xf(),"anchors":art.anchors(shape)}],hit)
	if gesture.is_empty():return false
	moving=hit.get("point",0)
	return true
