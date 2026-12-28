@tool
extends VBoxContainer
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Controller=preload("../runtime/motion/controller.gd")
const Bank=preload("../runtime/motion/motor_bank.gd")
var host
var root
var owner_motor
var preview
var entries=[]
var data={}
var picked=-1
var request=[]
var names=OptionButton.new()
var assign_button: Button
var low=SpinBox.new()
var high=SpinBox.new()
var seconds=SpinBox.new()
var curve=OptionButton.new()
var graph=preload("motor_curve.gd").new()
var mode=OptionButton.new()
var all_auto=CheckBox.new()
var rows=VBoxContainer.new()
var scroll=ScrollContainer.new()
var hint=Label.new()
var phase=HSlider.new()
var busy=false
var signature=""

func row():
	var r=HBoxContainer.new()
	add_child(r)
	return r

func button(r,text,fn,tip=""):
	var b=Button.new()
	b.text=text
	b.tooltip_text=tip
	b.pressed.connect(fn)
	r.add_child(b)
	return b

func spin(r,p,text,min_v,max_v,step):
	p.prefix=text
	p.min_value=min_v
	p.max_value=max_v
	p.step=step
	p.custom_minimum_size.x=117
	r.add_child(p)

# Keep the selected target, assignment and playback visible even with the
# native bottom split at its minimum height. Details can scroll underneath.
func _build_controls():
	var controls = row()
	names.custom_minimum_size.x = 196
	names.fit_to_longest_item = false
	controls.add_child(names)
	names.item_selected.connect(select)
	assign_button = button(controls, L10n.t("Назначить"), save)
	button(controls, L10n.t("Снять"), erase)
	all_auto.text = L10n.t("При запуске сцены")
	all_auto.tooltip_text = L10n.t("Запустить сохранённые моторчики вместо автоматического клипа.")
	controls.add_child(all_auto)
	all_auto.toggled.connect(_set_autoplay)
	button(controls, L10n.t("▶  Пуск всех"), command.bind("play", -1), L10n.t("Запускает назначенные моторчики. Если назначений ещё нет, проверяет все входы."))
	button(controls, L10n.t("Пауза всех"), command.bind("pause", -1))
	button(controls, L10n.t("Сброс всех"), command.bind("reset", -1))

func _set_autoplay(on: bool):
	if busy or not is_instance_valid(owner_motor) or host.workspace.layers.protected(root, true):
		return
	host.change(owner_motor, "auto_motors", owner_motor.auto_motors, on, L10n.t("Автопуск моторчиков"))

func _build_settings():
	var options = row()
	spin(options, low, L10n.t("от"), -180, 180, 0.1)
	spin(options, high, L10n.t("до"), -180, 180, 0.1)
	spin(options, seconds, L10n.t("Сек"), 0.05, 360, 0.05)
	for text in Bank.CURVES.values():
		curve.add_item(text)
	for text in Bank.MODES.values():
		mode.add_item(text)
	options.add_child(curve)
	options.add_child(mode)
	button(options, L10n.t("Кривая…"), graph.open_editor)
	button(options, L10n.t("Ключи формы"), func(): go_to(false))
	button(options, L10n.t("Клип"), func(): go_to(true))
	button(options, L10n.t("Поле XY"), open_xy)
	button(options, L10n.t("На холсте"), func():
		host.clips.pad.enabled = not host.clips.pad.enabled
		host.redraw_atelier())

func setup(plugin):
	host = plugin
	graph.setup(self)
	_build_controls()
	_build_settings()
	add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var c=row()
	button(c,L10n.t("▶  Пуск"),command.bind("play",-2))
	button(c,L10n.t("Пауза"),command.bind("pause",-2))
	button(c,L10n.t("Сброс"),command.bind("reset",-2))
	phase.size_flags_horizontal=SIZE_EXPAND_FILL
	phase.max_value=1
	phase.step=0.001
	c.add_child(phase)
	phase.value_changed.connect(scrub)
	hint.clip_text=true
	add_child(hint)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop()
			sync(true)
		else:stop())
	host.workspace.add_page(self,L10n.t("Моторчики"))

func close():
	stop()
	host.workspace.pages.remove_child(self)
	queue_free()

func stop():
	if is_instance_valid(preview):
		preview.stop()
		preview.queue_free()
	preview=null
	signature=""
	if host:host.redraw_atelier()

func open_xy():
	for i in entries.size():
		if entries[i].kind=="axis_x":
			select(i)
			host.clips.pad.enabled=true
			host.redraw_atelier()
			return
	hint.text=L10n.t("Создайте клип с дорожкой «Поза XY» и нажмите «Сетка 3×3».")

func go_to(timed):
	if picked<0:return
	var e=entries[picked]
	var node=e.node
	if e.kind=="shared":
		host.workspace.run("pick")
		if timed:host.workspace.desk.shared_command(3,node)
		else:host.workspace.desk.shared_edit(node)
		return
	if e.kind=="warp" and e.drawings:node=e.drawings[0]
	host.focus(node)
	host.workspace.run("clips" if timed else "keys")
	if timed:
		if e.clip!="":
			host.clips.selected=e.clip
			host.clips.sync()
		for i in host.clips.entries.size():
			var item=host.clips.entries[i]
			if item.node==e.node and item.kind==e.kind:
				host.clips.targets.select(i)
				host.clips.pick_target()
				break
	elif e.kind=="manual" or e.kind.begins_with("angle/"):
		for i in range(1,host.keys.overview.item_count):
			var item=host.keys.overview.get_item_metadata(i)
			if item[0]==e.node and ("manual" if item[1]==Art.Param.MANUAL else "angle/"+str(item[1]))==e.kind:
				host.keys.jump(i)
				break

func add_target(node,kind,label,drawings,lo=0.0,hi=100.0,clip=""):
	var uid=str(node.get_instance_id())+"/"+kind+"/"+clip
	if data.has(uid):return
	var id=node.get_meta(Controller.UID,"")
	var key=str(id)+"/"+kind+"/"+clip
	var config={"id":id,"kind":kind,"label":label,"clip":clip,"low":float(lo),"high":float(hi),"seconds":1.5,"mode":"swing","curve":"ease"}
	var assigned=owner_motor and owner_motor.motors.has(key)
	if assigned:config=owner_motor.motors[key].duplicate(true)
	data[uid]=config
	entries.append({"node":node,"kind":kind,"key":key,"uid":uid,"label":label,"drawings":drawings,"assigned":assigned,"clip":clip})

func sync(force=false):
	if not is_visible_in_tree() or busy:return
	var figure=host.rig.root
	var nodes=figure.find_children("*","Node2D",true,false) if is_instance_valid(figure) else []
	var shared=figure.find_children("*","",true,false).filter(func(n):return n is Art.Param.Shared and Art.Param.source_figure(n)==figure) if is_instance_valid(figure) else []
	var saved=null
	if is_instance_valid(figure):
		for child in figure.get_children():
			if child is Controller:saved=child
	var sig=str([figure,nodes,shared,saved,hash(saved.motors) if saved else 0,hash(saved.clips) if saved else 0])
	if not force and sig==signature:
		all_auto.set_pressed_no_signal(saved and saved.auto_motors)
		return
	var last=entries[picked].uid if picked>=0 else ""
	stop()
	signature=sig
	root=figure
	owner_motor=saved
	entries.clear()
	names.clear()
	data.clear()
	picked=-1
	for n in rows.get_children():
		rows.remove_child(n)
		n.queue_free()
	all_auto.set_pressed_no_signal(owner_motor and owner_motor.auto_motors)
	all_auto.disabled=not owner_motor or owner_motor.motors.is_empty()
	for control in shared:
		if Art.Param.find_source(figure,str(control.get_meta(Art.Param.ID,"")))!=control or host.workspace.layers.protected(control):continue
		var related=host.workspace.desk.shared_targets(control)
		if related.is_empty() or related.any(func(a):return host.workspace.layers.protected(a)):continue
		add_target(control,"shared",control.parameter_title,[control],control.domain[0],control.domain[2])
	for art in nodes:
		if not art is Art or art.figure!=figure:continue
		for token in art.parameters:
			if token!=Art.Param.MANUAL and not Art.Param.find_source(figure,str(token)) is Bone2D:continue
			var param=art.parameters[token]
			var limits=[0]
			for keys in param.tracks.values()+param.get("line_keys",{}).values():limits.append_array(keys.keys())
			var manual=token==Art.Param.MANUAL
			var kind="manual" if manual else "angle/"+str(token)
			var title=param.title+" · "+str(art.name)
			add_target(art,kind,title,[art],limits.min(),limits.max() if limits.max()!=limits.min() else 100)
		if art.effects.has("slide") and art.effects.slide.mode==1:add_target(art,"slide",L10n.t("Ход шва · ")+str(art.name),[art])
		if art.warp and is_instance_valid(art.warp_space):
			var space=art.warp_space
			add_target(space,"warp","Warp · "+str(space.name),nodes.filter(func(item):return item is Art and item.warp and item.warp_space==space))
		if art.relief:add_target(art,"view",L10n.t("Объём · ")+str(art.name),[art],-80,80)
		if art.has_surface():
			add_target(art,"offset_x","X · "+str(art.name),[art],-65,65)
			add_target(art,"offset_y","Y · "+str(art.name),[art],-65,65)
	if owner_motor:
		var field=host.clips.selected if host.clips.figure==figure else ""
		for config in owner_motor.motors.values():
			if config.kind in ["axis_x","axis_y"] and owner_motor.clips.has(config.clip):
				field=config.clip
				break
		for name in owner_motor.clips:
			if field!="" and owner_motor.clips.has(field) and field!=name:continue
			if not owner_motor.clips[name].tracks.values().any(func(t):return t.source=="xy"):continue
			var bounds=Controller.Field.bounds(owner_motor.clips[name])
			add_target(figure,"axis_x",name+" · X",[],bounds[0],bounds[1],name)
			add_target(figure,"axis_y",name+" · Y",[],bounds[2],bounds[3],name)
			break
	if not entries:
		request=[]
		hint.text=L10n.t("Создайте параметр во вкладке «Ключи» или выберите рисунок с Warp, объёмом или швом по ходу.")
		return
	preview=Controller.new()
	figure.add_child(preview,false,Node.INTERNAL_MODE_BACK)
	if owner_motor:preview.clips=owner_motor.clips
	var links={}
	var initial=0
	var axis_index=-1
	for i in entries.size():
		var e=entries[i]
		if e.kind=="axis_x":axis_index=i
		names.add_item(e.label)
		links[e.uid]=e.drawings
		if e.uid==last or (last=="" and e.node==host.chosen):initial=i
		add_row(i)
	if axis_index>=0 and host.clips.figure==figure and host.clips.selected==entries[axis_index].clip and last=="":initial=axis_index
	if request:
		for i in entries.size():
			if entries[i].node==request[0] and entries[i].kind==request[1]:initial=i
		request=[]
	preview.setup_motors(data,links)
	scroll.custom_minimum_size.y=clampi(entries.size(),2,7)*37*EditorInterface.get_editor_scale()
	select(initial)

func add_row(i):
	var e=entries[i]
	var r=HBoxContainer.new()
	rows.add_child(r)
	var p=button(r,"▶",toggle.bind(i),L10n.t("Запустить или приостановить этот моторчик"))
	p.custom_minimum_size.x=34
	var name_button=button(r,e.label,select.bind(i),str(root.get_path_to(e.node)))
	name_button.clip_text=true
	name_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	name_button.custom_minimum_size.x=201
	name_button.toggle_mode=true
	var meter=HSlider.new()
	meter.size_flags_horizontal=SIZE_EXPAND_FILL
	meter.min_value=0
	meter.max_value=1
	meter.step=0.001
	meter.tooltip_text=L10n.t("Фаза хода. Перетаскивание ставит этот моторчик на паузу.")
	meter.value_changed.connect(func(v):
		if picked!=i:select(i)
		scrub(v))
	r.add_child(meter)
	var number=Label.new()
	number.custom_minimum_size.x=73
	number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(number)
	var info=Label.new()
	info.custom_minimum_size.x=305
	info.clip_text=true
	r.add_child(info)
	button(r,"↺",command.bind("reset",i),L10n.t("Вернуть исходное значение"))
	e.merge({"play":p,"button":name_button,"meter":meter,"number":number,"info":info})

func select(i):
	if i<0 or i>=entries.size():return
	picked=i
	names.select(i)
	reveal.call_deferred()
	for j in entries.size():entries[j].button.set_pressed_no_signal(j==i)
	var e=entries[i]
	var c=data[e.uid]
	var lo=0 if c.kind in ["slide","warp"] else (-180 if c.kind.begins_with("angle/") else -100)
	var hi=180 if c.kind.begins_with("angle/") else 100
	var step=0.1
	if c.kind=="shared":
		lo=e.node.domain[0]
		hi=e.node.domain[2]
		step=minf(step,e.node.increment())
	elif c.kind in ["axis_x","axis_y"]:
		var bounds=Controller.Field.bounds(owner_motor.clips[e.clip])
		var offset=0 if c.kind=="axis_x" else 2
		lo=bounds[offset]
		hi=bounds[offset+1]
		step=0.001
	for p in [low,high]:preload("parameter_slider.gd").limits(p,lo,hi,step)
	low.value=c.low
	high.value=c.high
	seconds.value=c.seconds
	curve.set_item_disabled(Bank.CURVES.keys().find("custom"),not c.has("path"))
	curve.select(Bank.CURVES.keys().find(c.curve))
	mode.select(Bank.MODES.keys().find(c.mode))
	hint.text=L10n.t("Пуск проверяет движение. «Назначить» сохраняет настройки в сцене. Выход из вкладки возвращает исходную позу.")
	if c.kind.begins_with("angle/"):hint.text=L10n.t("Моторчик проверяет корректирующую форму по углу. Сам сустав остаётся в исходной позе.")
	if e.clip!="":hint.text=L10n.t("Ось поля XY · ")+e.clip+L10n.t("   Одновременно можно управлять двумя осями одного поля.")
	show_values()

func reveal():
	if picked>=0 and is_visible_in_tree():scroll.ensure_control_visible(entries[picked].button)

func settings():
	var c=data[entries[picked].uid].duplicate()
	c.low=low.value
	c.high=high.value
	c.seconds=seconds.value
	c.curve=Bank.CURVES.keys()[curve.selected]
	c.mode=Bank.MODES.keys()[mode.selected]
	return c

func setup_current():
	if picked<0:return
	var c=settings()
	var key=entries[picked].uid
	data[key]=c
	preview.active_motors[key]=c

func toggle(i):
	var running=preview.bank.states.get(entries[i].uid,{}).get("playing",false)
	command("pause" if running else "play",i)

func command(action,i):
	if picked<0 or not is_instance_valid(preview) or host.workspace.layers.protected(root,true):return
	if i>=0 and i!=picked:select(i)
	if action=="play":setup_current()
	if action=="reset" and i==-1:
		preview.preview_axes=false
		preview.axes=Vector2.ZERO
	for j in entries.size():
		if i!=-1 and j!=picked:continue
		if i==-1 and action=="play" and owner_motor and owner_motor.motors and not entries[j].assigned:continue
		if i==-1 and action=="play" and entries[picked].clip!="" and not owner_motor.motors and entries[j].clip=="":continue
		var uid=entries[j].uid
		match action:
			"play":preview.bank.start(uid)
			"pause":preview.bank.pause(uid)
			"reset":preview.bank.reset(uid)
	preview.evaluate_motors()
	show_values()

func scrub(t):
	if picked<0 or not is_instance_valid(preview) or host.workspace.layers.protected(root,true):return
	setup_current()
	preview.bank.seek(entries[picked].uid,t)
	preview.evaluate_motors()
	show_values()

func show_values():
	host.workspace.desk.meter()
	if picked<0 or not is_instance_valid(preview):return
	for e in entries:
		var uid=e.uid
		var c=data[uid]
		var state=preview.bank.states.get(uid,{})
		var playing=state.get("playing",false)
		e.play.text="Ⅱ" if playing else "▶"
		e.meter.set_value_no_signal(preview.bank.phase(uid))
		var unit="°" if e.kind.begins_with("angle/") else "%"
		if e.kind=="shared":unit=e.node.unit()
		elif e.kind in ["axis_x","axis_y"]:unit=""
		e.number.text=str(snappedf(preview.motor_values[uid],0.001))+unit if preview.motor_values.has(uid) else "—"
		e.info.text=("● " if e.assigned else "○ ")+str(c.seconds)+L10n.t(" с · ")+Bank.MODES[c.mode]+" · "+Bank.CURVES[c.curve]
		e.info.modulate=Color("69e5ca") if e.assigned else Color("afbed1")
	phase.set_value_no_signal(preview.bank.phase(entries[picked].uid))
	host.redraw_atelier()

func _process(dt):
	if not is_visible_in_tree() or not is_instance_valid(preview):return
	if preview.bank.advance(preview.active_motors,dt):
		preview.evaluate_motors()
		show_values()

func save():
	if picked<0 or not is_instance_valid(preview) or host.workspace.layers.protected(root,true):return
	var e=entries[picked]
	var config=settings()
	var node=e.node
	var fresh=not node.has_meta(Controller.UID)
	var id=Resource.generate_scene_unique_id() if fresh else node.get_meta(Controller.UID)
	config.id=id
	var key=str(id)+"/"+e.kind+"/"+e.clip
	var configs=owner_motor.motors.duplicate(true) if owner_motor else {}
	configs[key]=config
	var history=host.get_undo_redo()
	history.create_action(L10n.t("Назначить моторчик"),UndoRedo.MERGE_DISABLE,root)
	if not owner_motor:
		owner_motor=Controller.new()
		owner_motor.name="AtelierMotion"
		history.add_do_method(host,"attach",root,owner_motor,EditorInterface.get_edited_scene_root())
		history.add_do_reference(owner_motor)
		history.add_undo_method(root,"remove_child",owner_motor)
	if fresh:
		history.add_do_method(node,"set_meta",Controller.UID,id)
		history.add_undo_method(node,"remove_meta",Controller.UID)
	history.add_do_property(owner_motor,"motors",configs)
	if owner_motor.is_inside_tree():history.add_undo_property(owner_motor,"motors",owner_motor.motors)
	history.commit_action()
	sync(true)

func erase():
	if picked<0 or not owner_motor or host.workspace.layers.protected(root,true):return
	var configs=owner_motor.motors.duplicate(true)
	configs.erase(entries[picked].key)
	host.change(owner_motor,"motors",owner_motor.motors,configs,L10n.t("Снять моторчик"))
	sync(true)

