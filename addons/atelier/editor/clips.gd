@tool
extends VBoxContainer

const Controller=preload("../runtime/motion/controller.gd")
const Art=preload("../runtime/art.gd")
const Field=preload("../runtime/motion/pose_field.gd")
var pad=preload("xy_pad.gd").new()
var host
var figure
var motor
var list=OptionButton.new()
var title=LineEdit.new()
var length=SpinBox.new()
var rate=SpinBox.new()
var loop=CheckBox.new()
var targets=OptionButton.new()
var source=OptionButton.new()
var timeline=HSlider.new()
var seconds=SpinBox.new()
var x=SpinBox.new()
var y=SpinBox.new()
var value=SpinBox.new()
var stops=OptionButton.new()
var status=Label.new()
var lane=preload("track_sheet.gd").new()
var selected=""
var entries=[]
var busy=false
var selected_key=""
var auto=CheckBox.new()
var fps=SpinBox.new()
var destination=EditorFileDialog.new()
var exporting=false
var cancel_export=false
var export_group
var export_id=""
var export_button=Button.new()

func choose_export():
	if exporting:
		cancel_export=true
		return
	if selected=="" or not is_instance_valid(motor):
		status.text="Выберите временной клип."
		return
	export_id=selected
	export_group=figure
	var scene=EditorInterface.get_edited_scene_root()
	var base=scene.scene_file_path.get_basename() if scene and scene.scene_file_path!="" else "res://Figure"
	destination.current_path=base+"_"+selected.validate_filename()+"_baked.scn"
	destination.popup_centered_ratio(0.65)

func progress(i,n):
	if not is_inside_tree() or not is_visible_in_tree() or cancel_export or not is_instance_valid(export_group) or export_group!=figure:return false
	status.text="Запекаю %s · %d / %d"%[export_id,i+1,n+1]
	return true

func export_clip(path):
	if exporting or not is_instance_valid(export_group) or figure!=export_group or export_id!=selected:return
	if path.get_extension().to_lower()!="scn":path+=".scn"
	for opened in EditorInterface.get_open_scenes():
		if ProjectSettings.localize_path(path)==opened:
			status.text="Укажите отдельный файл. Выбранная сцена открыта."
			return
	var baker=preload("baker.gd").new()
	exporting=true
	cancel_export=false
	export_button.text="Отмена"
	var packed=await baker.bake(export_group,[export_id],fps.value,progress)
	exporting=false
	export_button.text="Запечь…"
	if not packed:
		status.text=baker.error
		return
	if cancel_export:return
	var err=ResourceSaver.save(packed,path,ResourceSaver.FLAG_COMPRESS)
	if err==OK:
		EditorInterface.get_resource_filesystem().update_file(path)
		status.text="Сохранено · "+path
	else:status.text="Ошибка записи · "+error_string(err)

func row():
	var r=HBoxContainer.new()
	add_child(r)
	return r

func button(r,text,fn):
	var b=Button.new()
	b.text=text
	b.pressed.connect(fn)
	r.add_child(b)

func spin(r,s,caption,lo,hi,step,start):
	s.min_value=lo
	s.max_value=hi
	s.step=step
	s.value=start
	s.prefix=caption
	s.custom_minimum_size.x=96
	r.add_child(s)

func picker(r,p,width):
	p.fit_to_longest_item=false
	p.custom_minimum_size.x=width
	r.add_child(p)

func setup(plugin):
	host=plugin
	pad.clips=self
	var a=row()
	picker(a,list,155)
	title.placeholder_text="Имя клипа"
	title.custom_minimum_size.x=145
	a.add_child(title)
	spin(a,length,"сек",0.1,3600,0.1,3)
	button(a,"+ Клип",create)
	button(a,"Длительность",resize_clip)
	button(a,"Удалить клип",delete_clip)
	auto.text="При запуске"
	a.add_child(auto)
	button(a,"Поле XY",open_pad)
	button(a,"Сетка 3×3",make_grid)
	button(a,"Записать позу",record_pose)
	var b=row()
	button(b,"◀",play.bind(-1))
	button(b,"▶",play.bind(1))
	button(b,"Пауза",pause)
	button(b,"К основе",stop)
	spin(b,rate,"×",0.05,10,0.05,1)
	loop.text="Повтор"
	loop.button_pressed=true
	b.add_child(loop)
	spin(b,fps,"FPS",1,120,1,24)
	export_button.text="Запечь…"
	export_button.pressed.connect(choose_export)
	b.add_child(export_button)
	destination.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	destination.access=EditorFileDialog.ACCESS_RESOURCES
	destination.filters=PackedStringArray(["*.scn ; Запечённая сцена Atelier"])
	destination.file_selected.connect(export_clip)
	add_child(destination)
	spin(b,seconds,"с",0,3,0.01,0)
	timeline.step=0.01
	timeline.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_child(timeline)
	lane.timed=true
	add_child(lane)
	lane.picked.connect(pick_row)
	lane.moved.connect(move_key)
	lane.motor.connect(func(i):
		pick_row(i,null)
		host.motors.request=[figure,"axis_x"] if track().get("source","")=="xy" else [entries[i].node,entries[i].kind]
		host.workspace.run("motors")
		host.motors.command("play",-2))
	var c=row()
	picker(c,targets,220)
	source.add_item("Время")
	source.add_item("Поза XY")
	picker(c,source,108)
	spin(c,x,"X",-180,180,1,0)
	spin(c,y,"Y",-180,180,1,0)
	spin(c,value,"%",-100,100,0.1,0)
	button(c,"+ Ключ",record)
	picker(c,stops,135)
	button(c,"Удалить ключ",remove_key)
	status.clip_text=true
	add_child(status)
	list.item_selected.connect(func(i):
		stop()
		selected=list.get_item_text(i)
		sync())
	targets.item_selected.connect(func(_i):pick_target())
	source.item_selected.connect(func(_i):pick_target())
	stops.item_selected.connect(jump)
	auto.toggled.connect(func(on):
		if not busy and is_instance_valid(motor) and selected!="":
			host.change(motor,"autoplay",motor.autoplay,selected if on else "","Автозапуск клипа"))
	seconds.value_changed.connect(seek)
	timeline.value_changed.connect(seek)
	x.value_changed.connect(move_axes)
	y.value_changed.connect(move_axes)
	value.value_changed.connect(preview)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop()
			sync()
		else:stop()
		host.update_overlays())
	host.workspace.add_page(self,"Клипы")

func close():
	cancel_export=true
	stop()
	host.workspace.pages.remove_child(self)
	queue_free()

func stop():
	if is_instance_valid(motor):motor.stop()
	update_sheet()

func pause():
	if is_instance_valid(motor):motor.pause()

func sync():
	if not is_visible_in_tree() or busy:return
	busy=true
	if figure!=host.rig.root:
		stop()
		selected=""
		selected_key=""
	figure=host.rig.root
	motor=null
	list.clear()
	targets.clear()
	entries.clear()
	stops.clear()
	if not is_instance_valid(figure):
		lane.set_tracks([],-1)
		status.text="Выберите рисунок или группу Atelier в дереве."
		busy=false
		return
	for n in figure.get_children():
		if n is Controller:motor=n
	if motor:
		if selected=="" and motor.clips.has(motor.autoplay):selected=motor.autoplay
		for id in motor.clips:
			list.add_item(id)
			if id==selected:list.select(list.item_count-1)
	selected=list.get_item_text(list.selected) if list.selected>=0 else ""
	auto.disabled=selected==""
	auto.set_pressed_no_signal(selected!="" and motor.autoplay==selected)
	if selected!="":
		length.set_value_no_signal(motor.clips[selected].duration)
		timeline.max_value=length.value
		seconds.max_value=length.value
		timeline.set_value_no_signal(seconds.value)
	for art in figure.find_children("*","Node2D",true,false):
		if not art is Art or art.figure!=figure:continue
		if art.relief:entry(art,"view","Объём · поворот")
		if art.has_surface():
			entry(art,"offset_x","Рисунок X")
			entry(art,"offset_y","Рисунок Y")
		if art.parameters.has(Art.Param.MANUAL):entry(art,"manual",art.parameters[Art.Param.MANUAL].title)
		if art.effects.has("slide") and art.effects.slide.mode==1:entry(art,"slide","Ход шва")
		if art.warp and is_instance_valid(art.warp_space):entry(art.warp_space,"warp","Warp")
	busy=false
	pick_target()

func entry(node,kind,label):
	var id=str(node.get_instance_id())+kind
	for item in entries:
		if item.uid==id:return
	var caption=label+" · "+str(node.name)
	targets.add_item(caption)
	targets.set_item_tooltip(entries.size(),str(figure.get_path_to(node)))
	entries.append({"node":node,"kind":kind,"label":caption,"uid":id})
	if id==selected_key or (selected_key=="" and node==host.chosen):targets.select(entries.size()-1)

func track_key():
	if targets.selected<0:return ""
	var t=entries[targets.selected]
	return str(t.node.get_meta(Controller.UID,""))+"/"+t.kind

func track():
	if not is_instance_valid(motor) or not motor.clips.has(selected):return {}
	return motor.clips[selected].tracks.get(track_key(),{})

func pick_target():
	if busy:return
	busy=true
	stops.clear()
	var t=track()
	if targets.selected>=0:
		var e=entries[targets.selected]
		selected_key=e.uid
		value.min_value=0 if e.kind in ["slide","warp"] else -100
		match e.kind:
			"manual":value.set_value_no_signal(e.node.manual_value)
			"slide":value.set_value_no_signal(e.node.slide_position)
			"offset_x":value.set_value_no_signal(e.node.surface_x)
			"offset_y":value.set_value_no_signal(e.node.surface_y)
			"view":value.set_value_no_signal(e.node.relief.view)
			_:value.set_value_no_signal(100)
	if t:
		source.select(1 if t.source=="xy" else 0)
		if motor.current==selected:update_value()
		var marks=t.samples.keys()
		marks.sort()
		for p in marks:
			stops.add_item(str(p)+" → "+str(t.samples[p]))
			stops.set_item_metadata(stops.item_count-1,p)
	source.disabled=not t.is_empty()
	x.visible=source.selected==1
	y.visible=x.visible
	status.text="Ромб — ключ. Перетаскивайте ромбы по времени. Нажмите на треугольник у параметра для моторчика."
	if x.visible:status.text="Потяните маркер. Значение → + Ключ. Shift и ЛКМ переносят узел. Двойной щелчок добавляет позу."
	if selected=="":status.text="Введите имя и длительность нового клипа."
	if entries.is_empty():status.text="Добавьте ручной параметр, шов по ходу или решётку Warp на рисунке внутри группы."
	busy=false
	update_sheet()
	host.update_overlays()

func pick_row(i,t):
	if i>=entries.size():return
	if targets.selected!=i:
		targets.select(i)
		pick_target()
	if t==null:
		update_value()
		return
	pause()
	seek(t)
	for j in stops.item_count:
		if stops.get_item_metadata(j)==t:stops.select(j)

func move_key(i,old,new_time):
	if targets.selected!=i or not track() or not track().samples.has(old):return
	if track().samples.has(new_time):
		status.text="В этой позиции уже есть ключ."
		return
	var data=motor.clips.duplicate(true)
	var samples=data[selected].tracks[track_key()].samples
	samples[new_time]=samples[old]
	samples.erase(old)
	commit(data,"Сдвинуть ключ клипа")
	seek(new_time)
	pick_row(i,new_time)

func update_sheet():
	host.workspace.desk.schedule()
	if not is_visible_in_tree():return
	var rows=[]
	var tracks=motor.clips[selected].tracks if is_instance_valid(motor) and motor.clips.has(selected) else {}
	for e in entries:
		if not is_instance_valid(e.node):return
		var key=str(e.node.get_meta(Controller.UID,""))+"/"+e.kind
		var t=tracks.get(key,{})
		var samples=t.get("samples",{})
		var xy=t.get("source","")=="xy"
		var marks=[] if xy else samples.keys()
		marks.sort()
		var v="—"
		if motor and motor.player and motor.player.values.has(key):v=str(snappedf(motor.overrides.get(key,motor.player.values[key]),0.1))+"%"
		rows.append({"label":e.label,"assigned":is_instance_valid(motor) and motor.motors.has(key+"/"),"motor":true,"marks":marks,"xy":xy,"count":samples.size(),"now":seconds.value,"value":v,"limit":100.0})
	lane.duration=maxf(0.01,timeline.max_value)
	lane.playhead=seconds.value
	lane.set_tracks(rows,targets.selected)

func commit(data,action,node=null,id=""):
	if host.workspace.layers.protected(figure,true):return
	var h=host.get_undo_redo()
	var scene=EditorInterface.get_edited_scene_root()
	h.create_action(action,UndoRedo.MERGE_DISABLE,figure)
	var creating=not motor
	if creating:
		motor=Controller.new()
		motor.name="AtelierMotion"
		h.add_do_method(host,"attach",figure,motor,scene)
		h.add_do_reference(motor)

	if node!=null:
		h.add_do_method(node,"set_meta",Controller.UID,id)
		h.add_undo_method(node,"remove_meta",Controller.UID)
	if motor.autoplay!="" and not data.has(motor.autoplay):
		h.add_do_property(motor,"autoplay","")
		h.add_undo_property(motor,"autoplay",motor.autoplay)
	h.add_do_property(motor,"clips",data)
	if creating:h.add_undo_method(figure,"remove_child",motor)
	else:h.add_undo_property(motor,"clips",motor.clips)
	h.add_do_method(self,"update_sheet")
	h.add_undo_method(self,"update_sheet")
	h.commit_action()
	sync()

func create():
	if not is_instance_valid(figure):return
	var id=title.text.strip_edges()
	if id=="" or (motor and motor.clips.has(id)):
		status.text="Укажите новое имя клипа."
		return
	var data=motor.clips.duplicate(true) if motor else {}
	data[id]={"duration":length.value,"tracks":{}}
	selected=id
	title.clear()
	commit(data,"Создать клип")

func delete_clip():
	if selected=="":return
	var data=motor.clips.duplicate(true)
	data.erase(selected)
	commit(data,"Удалить клип")

func resize_clip():
	if selected=="":return
	var data=motor.clips.duplicate(true)
	for t in data[selected].tracks.values():
		if t.source=="time" and t.samples.keys().max()>length.value:
			status.text="Сначала удалите ключи за пределами новой длительности."
			return
	data[selected].duration=length.value
	commit(data,"Длительность клипа")

func open_pad():
	if selected=="" or targets.selected<0:
		status.text="Создайте клип и выберите вход."
		return
	if track() and track().source!="xy":
		status.text="На этой дорожке уже есть время. Выберите другой вход или новый клип."
		return
	pad.enabled=true
	source.select(1)
	pick_target()
	seek(seconds.value)
	host.update_overlays()

func make_grid():
	open_pad()
	if pad.active() and (not track() or track().source=="xy"):record(true)

func record_pose():
	if selected=="" or not is_instance_valid(motor) or source.selected!=1:
		status.text="Выберите дорожку «Поза XY»."
		return
	if motor.current!=selected or not motor.player:seek(seconds.value)
	if not motor.player:return
	var data=motor.clips.duplicate(true)
	var pos=Vector2(x.value,y.value)
	var count=0
	for key in data[selected].tracks:
		var t=data[selected].tracks[key]
		if t.source!="xy" or not motor.player.values.has(key):continue
		Field.put(t,pos,float(motor.overrides.get(key,motor.player.values[key])))
		count+=1
	if count==0:
		status.text="Сначала назначьте сетку на нужные дорожки."
		return
	commit(data,"Записать позу XY")
	seek(seconds.value)
	status.text="Поза "+str(pos)+" · записано дорожек XY: "+str(count)

func record(grid=false):
	if selected=="" or targets.selected<0:return
	var e=entries[targets.selected]
	var fresh=not e.node.has_meta(Controller.UID)
	var id=Resource.generate_scene_unique_id() if fresh else e.node.get_meta(Controller.UID)
	var key=str(id)+"/"+e.kind
	var data=motor.clips.duplicate(true)
	var tracks=data[selected].tracks
	if not tracks.has(key):
		tracks[key]={"id":id,"kind":e.kind,"label":e.label,"source":"xy" if source.selected else "time","samples":{}}
	var p=Vector2(x.value,y.value) if source.selected else seconds.value
	if grid:Field.grid(tracks[key],value.value)
	elif source.selected:Field.put(tracks[key],p,float(value.value))
	else:tracks[key].samples[p]=float(value.value)
	commit(data,"Ключ клипа",e.node if fresh else null,id)
	seek(seconds.value)

func remove_key():
	if stops.selected<0 or not track():return
	var data=motor.clips.duplicate(true)
	var tracks=data[selected].tracks
	var t=tracks[track_key()]
	if t.source=="xy":
		var p=Vector2(x.value,y.value)
		if not t.samples.has(p):
			status.text="Сначала выберите точку поля XY."
			return
		Field.erase(t,p)
	else:t.samples.erase(stops.get_item_metadata(stops.selected))
	if t.samples.is_empty():tracks.erase(track_key())
	commit(data,"Удалить ключ клипа")
	seek(seconds.value)

func jump(i):
	if i<0:return
	stops.select(i)
	var p=stops.get_item_metadata(i)
	if p is Vector2:
		x.set_value_no_signal(p.x)
		y.set_value_no_signal(p.y)
		move_axes(0)
	else:seek(p)
	value.set_value_no_signal(track().samples[p])

func clear_preview():
	if is_instance_valid(motor):motor.overrides.clear()

func play(direction):
	if selected=="":return
	clear_preview()
	motor.play_clip(selected,rate.value*direction,loop.button_pressed)
	if motor.message!="":status.text=motor.message

func seek(t):
	if busy or selected=="":return
	clear_preview()
	if source.selected==1:
		var stop=-1
		for i in stops.item_count:
			if stops.get_item_metadata(i)==Vector2(x.value,y.value):stop=i
		stops.select(stop)
	seconds.set_value_no_signal(t)
	timeline.set_value_no_signal(t)
	motor.seek(selected,t)
	motor.set_axes(Vector2(x.value,y.value))
	if motor.message!="":status.text=motor.message
	update_value()
	update_sheet()
	host.update_overlays()

func move_axes(_unused):
	if not busy:seek(seconds.value)

func preview(v):
	if busy or selected=="" or targets.selected<0:return
	pause()
	if not motor.open(selected):return
	var e=entries[targets.selected]
	if track():
		motor.overrides[track_key()]=v
		motor.apply()
		update_sheet()
	else:
		for art in figure.find_children("*","Node2D",true,false):
			if art is Art and (art==e.node or (e.kind=="warp" and art.warp_space==e.node)):
				if not motor.bindings.has(art):motor.bindings[art]={}
				var state=art.driven.duplicate()
				state[e.kind]=v
				art.drive(state)

func update_value():
	if motor and motor.player and motor.player.values.has(track_key()):value.set_value_no_signal(motor.overrides.get(track_key(),motor.player.values[track_key()]))

func _process(_dt):
	if not is_visible_in_tree() or not is_instance_valid(motor) or not motor.player:return
	var clock=motor.player.clocks.main
	if seconds.value!=clock.time:
		seconds.set_value_no_signal(clock.time)
		timeline.set_value_no_signal(clock.time)
		update_value()
		update_sheet()

