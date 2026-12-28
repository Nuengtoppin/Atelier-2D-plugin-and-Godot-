@tool
extends VBoxContainer
const L10n = preload("localization.gd")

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
var axis_dialog=ConfirmationDialog.new()
var axis_fields=[]
var axis_error=Label.new()
var axis_target=[]
var stops=OptionButton.new()
var status=Label.new()
const Cels=preload("../runtime/motion/cels.gd")
var channels=preload("time_channels.gd").new()
var library=preload("clip_library.gd").new()
var game=preload("game_panel.gd").new()
var frame_box=SpinBox.new()
var cel_row=-1
var strip=preload("timeline_layout.gd").new()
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

func cel_clip():
	if is_instance_valid(motor) and selected!="" and motor.clips.has(selected) and motor.clips[selected].has("fps"):
		return motor.clips[selected]
	return {}

func protect_clock():
	return not is_instance_valid(figure) or host.workspace.layers.protected(figure,not figure.has_meta("animate_stage"))

func choose_export():
	if cel_clip().has("cels") or channels.clip().has("channels"):
		status.text=L10n.t("Запекание дорожек рисунка пока недоступно.")
		return
	if exporting:
		cancel_export=true
		return
	if selected=="" or not is_instance_valid(motor):
		status.text=L10n.t("Выберите временной клип.")
		return
	export_id=selected
	export_group=figure
	var scene=EditorInterface.get_edited_scene_root()
	var base=scene.scene_file_path.get_basename() if scene and scene.scene_file_path!="" else "res://Figure"
	destination.current_path=base+"_"+selected.validate_filename()+"_baked.scn"
	destination.popup_centered_ratio(0.65)

func progress(i,n):
	if not is_inside_tree() or not is_visible_in_tree() or cancel_export or not is_instance_valid(export_group) or export_group!=figure:return false
	status.text=L10n.t("Запекаю %s · %d / %d")%[export_id,i+1,n+1]
	return true

func export_clip(path):
	if exporting or not is_instance_valid(export_group) or figure!=export_group or export_id!=selected:return
	if path.get_extension().to_lower()!="scn":path+=".scn"
	for opened in EditorInterface.get_open_scenes():
		if ProjectSettings.localize_path(path)==opened:
			status.text=L10n.t("Укажите отдельный файл. Выбранная сцена открыта.")
			return
	var baker=preload("baker.gd").new()
	exporting=true
	cancel_export=false
	export_button.text=L10n.t("Отмена")
	var packed=await baker.bake(export_group,[export_id],fps.value,progress)
	exporting=false
	export_button.text=L10n.t("Запечь…")
	if not packed:
		status.text=baker.error
		return
	if cancel_export:return
	var err=ResourceSaver.save(packed,path,ResourceSaver.FLAG_COMPRESS)
	if err==OK:
		EditorInterface.get_resource_filesystem().update_file(path)
		status.text=L10n.t("Сохранено · ")+path
	else:status.text=L10n.t("Ошибка записи · ")+error_string(err)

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
	game.setup(self)
	library.setup(self)
	var a=row()
	picker(a,list,125)
	title.placeholder_text=L10n.t("Имя клипа")
	title.custom_minimum_size.x=110
	a.add_child(title)
	spin(a,length,L10n.t("сек"),0.1,3600,0.1,3)
	button(a,L10n.t("+ Клип"),create)
	button(a,L10n.t("Длительность"),resize_clip)
	button(a,L10n.pair("Библиотека…","Library…"),library.open_library)
	auto.text=L10n.t("При запуске")
	a.add_child(auto)
	button(a,L10n.t("Поле XY"),open_pad)
	button(a,L10n.t("Сетка 3×3"),make_grid)
	button(a,L10n.t("Записать позу"),record_pose)
	var b=row()
	button(b,"◀",play.bind(-1))
	button(b,"▶",play.bind(1))
	button(b,L10n.t("Пауза"),pause)
	button(b,L10n.t("К основе"),stop)
	button(b,L10n.t("В игру…"),game.show_game)
	spin(b,rate,"×",0.05,10,0.05,1)
	loop.text=L10n.t("Повтор")
	loop.button_pressed=true
	b.add_child(loop)
	spin(b,fps,"FPS",1,120,1,24)
	export_button.text=L10n.t("Запечь…")
	export_button.pressed.connect(choose_export)
	b.add_child(export_button)
	destination.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	destination.access=EditorFileDialog.ACCESS_RESOURCES
	destination.filters=PackedStringArray([L10n.t("*.scn ; Запечённая сцена Atelier")])
	destination.file_selected.connect(export_clip)
	add_child(destination)
	spin(b,seconds,L10n.t("с"),0,3,0.01,0)
	spin(b,frame_box,L10n.t("Кадр"),1,1,1,1)
	frame_box.visible=false
	frame_box.value_changed.connect(func(v):
		var clip=cel_clip()
		if not busy and clip:seek((v-1)/clip.fps))
	timeline.step=0.01
	timeline.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_child(timeline)
	lane.timed=true
	add_child(lane)
	lane.picked.connect(pick_row)
	lane.ruler_seek.connect(func(at):
		pause()
		seek(at))
	lane.moved.connect(move_key)
	lane.key_command.connect(func(command,row_index,selected_times,destination):
		channels.edit_keys(command,row_index-extra_start(),selected_times,destination))
	lane.group_key_command.connect(channels.edit_group_keys)
	lane.motor.connect(func(i):
		pick_row(i,null)
		host.motors.request=[figure,"axis_x"] if track().get("source","")=="xy" else [entries[i].node,entries[i].kind]
		host.workspace.run("motors")
		host.motors.command("play",-2))
	var c=row()
	picker(c,targets,220)
	source.add_item(L10n.t("Время"))
	source.add_item(L10n.t("Поза XY"))
	picker(c,source,108)
	spin(c,x,"X",-100,100,1,0)
	spin(c,y,"Y",-100,100,1,0)
	spin(c,value,"%",-100,100,0.1,0)
	button(c,L10n.t("+ Ключ"),record)
	picker(c,stops,135)
	button(c,L10n.t("Удалить ключ"),remove_key)
	channels.setup(self)
	status.clip_text=true
	add_child(status)
	strip.arrange(self,a,b,c)
	add_child(axis_dialog)
	axis_dialog.title=L10n.pair("Диапазоны XY · весь клип","XY ranges · entire clip")
	axis_dialog.dialog_hide_on_ok=false
	var box=VBoxContainer.new()
	axis_dialog.add_child(box)
	var fields=GridContainer.new()
	fields.columns=2
	box.add_child(fields)
	box.add_child(axis_error)
	axis_error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	axis_error.add_theme_color_override("font_color",Color("ffbc80"))
	for axis in ["X","Y"]:
		for caption in [L10n.pair("от","min"),L10n.pair("до","max")]:
			var field=SpinBox.new()
			spin(fields,field,axis+" "+caption,-100000,100000,0.001,0)
			field.custom_minimum_size.x=152*EditorInterface.get_editor_scale()
			axis_fields.append(field)
	axis_dialog.confirmed.connect(apply_axes)
	list.item_selected.connect(func(i):
		stop()
		selected=list.get_item_text(i)
		sync())
	targets.item_selected.connect(func(_i):pick_target())
	source.item_selected.connect(func(_i):pick_target())
	stops.item_selected.connect(jump)
	auto.toggled.connect(func(on):
		if not busy and is_instance_valid(motor) and selected!="" and not protect_clock():
			host.change(motor,"autoplay",motor.autoplay,selected if on else "",L10n.t("Автозапуск клипа")))
	seconds.value_changed.connect(seek)
	timeline.value_changed.connect(seek)
	x.value_changed.connect(move_axes)
	y.value_changed.connect(move_axes)
	value.value_changed.connect(preview)
	visibility_changed.connect(func():
		strip.on_visibility()
		if is_visible_in_tree():
			host.workspace.stop()
			sync()
			if timeline_bookmark.get("figure")==figure and timeline_bookmark.get("clip")==selected:
				restore_cursor(timeline_bookmark.time)
			timeline_bookmark.clear()
		else:
			var position=seconds.value
			stop()
			restore_cursor(position)
		host.redraw_atelier())
	host.workspace.add_page(self,L10n.t("Клипы"))

# Only an explicit preview opens Timeline. A view preset never seeks or stops it.
var timeline_bookmark={}

func open_timeline() -> bool:
	if not host.edit_screen.active or host.keys.editing() or host.workspace.key_held() or host.group_keys.active:
		return false
	if host.edit_screen.motion_protected("clips"):
		return false
	host.workspace.run("clips")
	if not is_visible_in_tree():
		return false
	if selected.is_empty() and list.item_count > 0:
		list.select(0)
		list.item_selected.emit(0)
	return true

# Restores the source pose while preserving the editing cursor. Call
# before hiding the bottom panel or calling the legacy leave_motion().
func suspend_timeline():
	if not is_visible_in_tree():
		return
	timeline_bookmark={"figure":figure,"clip":selected,"time":seconds.value}
	stop()
	restore_cursor(timeline_bookmark.time)

func exit_timeline():
	# One exit also serves motor preview in Edit. leave_motion suspends the
	# timeline once, and only if that panel owns the preview.
	host.edit_screen.leave_motion()

func restore_cursor(position:float):
	seconds.set_value_no_signal(position)
	timeline.set_value_no_signal(position)
	if cel_clip():
		frame_box.set_value_no_signal(roundi(position*cel_clip().fps)+1)
	update_sheet()
	strip.update_readout()

func close():
	if is_instance_valid(strip.nav):strip.nav.show()
	cancel_export=true
	stop()
	host.workspace.pages.remove_child(self)
	queue_free()

# Paused XY edits are drafts. Remember even axes with no existing keys,
# since the clock only restores values for channels it has already bound.
var parameter_preview={}

func preview_parameter(n):
	if not parameter_preview.has(n):parameter_preview[n]=n.value

func clear_parameter_preview():
	if parameter_preview.is_empty():return
	for n in parameter_preview:
		if is_instance_valid(n):n.value=parameter_preview[n]
	parameter_preview.clear()
	host.redraw_atelier()
	host.workspace.desk.schedule()

func stop():
	# Cancel an unfinished pad drag before restoring its pre-preview values.
	if host.workspace.desk.pairs.drag.get("timeline",false):host.workspace.desk.pairs.cancel()
	clear_parameter_preview()
	pad.drag=""
	pad.selected=-1
	lane.cancel()
	if is_instance_valid(motor):
		motor.stop()
		if cel_clip():
			seconds.set_value_no_signal(0)
			timeline.set_value_no_signal(0)
	update_sheet()

func pause():
	if is_instance_valid(motor):motor.pause()

func sync():
	if not is_visible_in_tree() or busy:return
	busy=true
	if figure!=host.rig.root:
		cel_row=-1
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
		channels.hide()
		lane.set_tracks([],-1)
		strip.sync()
		status.text=L10n.t("Выберите рисунок или группу Atelier в дереве.")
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
	var clip=cel_clip()
	frame_box.visible=not clip.is_empty()
	export_button.disabled=clip.has("cels") or channels.clip().has("channels")
	lane.frame_rate=clip.get("fps",0.0)
	seconds.step=0.000001 if clip else 0.01
	timeline.step=seconds.step
	length.min_value=0.000001 if clip else 0.1
	length.step=seconds.step if clip else 0.1
	if clip:
		frame_box.max_value=clip.frames
		fps.set_value_no_signal(clip.fps)
	fps.editable=not clip.has("cels")
	fps.tooltip_text=L10n.pair("Примените длительность и FPS. Время ключей сохраняется.","Apply duration and FPS. Key times stay in seconds.")
	length.editable=not clip.has("cels")
	for control in title.get_parent().get_children():
		if control is Button and control.text in [L10n.t("Длительность"),L10n.t("Удалить клип")]:control.disabled=clip.has("cels")
	list.tooltip_text=selected if selected!="" else L10n.t("Текущий клип")
	if selected!="":
		length.set_value_no_signal(motor.clips[selected].duration)
		timeline.max_value=motor.clips[selected].duration
		seconds.max_value=timeline.max_value
		timeline.set_value_no_signal(seconds.value)
	for art in figure.find_children("*","Node2D",true,false):
		if not art is Art or art.figure!=figure:continue
		if art.relief:entry(art,"view",L10n.t("Объём · поворот"))
		if art.has_surface():
			entry(art,"offset_x",L10n.t("Рисунок X"))
			entry(art,"offset_y",L10n.t("Рисунок Y"))
		if art.parameters.has(Art.Param.MANUAL):entry(art,"manual",art.parameters[Art.Param.MANUAL].title)
		if art.effects.has("slide") and art.effects.slide.mode==1:entry(art,"slide",L10n.t("Ход шва"))
		if art.warp and is_instance_valid(art.warp_space):entry(art.warp_space,"warp","Warp")
	busy=false
	channels.refresh()
	pick_target()
	strip.sync()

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

func xy_bounds():
	if not is_instance_valid(motor) or not motor.clips.has(selected):return Field.DEFAULT_AXES
	return Field.bounds(motor.clips[selected])

func edit_axes():
	if not is_instance_valid(motor) or not motor.clips.has(selected) or protect_clock():
		status.text=L10n.pair("Сначала выберите доступный клип.","Select an editable clip first.")
		return
	var bounds=xy_bounds()
	for i in 4:axis_fields[i].value=bounds[i]
	axis_target=[motor,selected]
	axis_error.text=""
	axis_dialog.popup_centered()

func apply_axes():
	if not is_instance_valid(motor) or axis_target!=[motor,selected] or not motor.clips.has(selected) or protect_clock():return
	var bounds=axis_fields.map(func(field):return field.value)
	if not Field.XY.valid_axes(bounds):
		axis_error.text=L10n.pair("На каждой оси минимум должен быть меньше максимума.","Each axis needs a minimum below its maximum.")
		return
	if bounds==xy_bounds():
		axis_dialog.hide()
		return
	var data=motor.clips.duplicate(true)
	var clip=data[selected]
	for t in clip.tracks.values():
		if t.source!="xy":continue
		for p in t.samples:
			if p.x<bounds[0]-0.00001 or p.x>bounds[1]+0.00001 or p.y<bounds[2]-0.00001 or p.y>bounds[3]+0.00001:
				axis_error.text=L10n.pair("За границей диапазона останется поза ","Range would exclude pose ")+str(p)
				return
	for cfg in motor.motors.values():
		if cfg.get("clip","")!=selected or cfg.kind not in ["axis_x","axis_y"]:continue
		var i=0 if cfg.kind=="axis_x" else 2
		if minf(cfg.low,cfg.high)<bounds[i] or maxf(cfg.low,cfg.high)>bounds[i+1]:
			axis_error.text=L10n.pair("Сначала сузьте диапазон моторчика XY.","Narrow the XY motor range first.")
			return
	axis_dialog.hide()
	clip.axes=bounds
	commit(data,L10n.pair("Диапазоны XY","XY ranges"))
	seek(seconds.value)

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
	var bounds=xy_bounds()
	var step=1.0 if bounds==Field.DEFAULT_AXES else 0.001
	preload("parameter_slider.gd").limits(x,bounds[0],bounds[1],step)
	preload("parameter_slider.gd").limits(y,bounds[2],bounds[3],step)
	x.visible=source.selected==1
	y.visible=x.visible
	status.text=L10n.t("Ромб — ключ. Перетаскивайте ромбы по времени. Нажмите на треугольник у параметра для моторчика.")
	if x.visible:status.text=L10n.t("Потяните маркер. Значение → + Ключ. Shift и ЛКМ переносят узел. Двойной щелчок добавляет позу.")
	if selected=="":status.text=L10n.t("Введите имя и длительность нового клипа.")
	if entries.is_empty() and selected!="":status.text=L10n.t("Выберите тип дорожки, объект и значение, затем нажмите «+ В кадр».")
	busy=false
	update_sheet()
	if host.edit_screen.active:host.edit_screen.refresh()
	host.redraw_atelier()

func extra_start():
	return entries.size()+cel_clip().get("cels",[]).size()

func pick_row(i,t):
	# A click on a row's name exposes its controls. Scrubbing or dragging
	# keys must never resize the panel unexpectedly.
	if t==null:
		if i>=extra_start() and strip.current!="channel":strip.toggle("channel")
		elif i<entries.size() and strip.current!="key":strip.toggle("key")
	channels.active=-1
	if i>=extra_start():
		pause()
		cel_row=-1
		channels.pick(i-extra_start(),t)
		update_sheet()
		return
	if i>=entries.size():
		var clip=cel_clip()
		cel_row=i-entries.size()
		if not clip or cel_row>=clip.cels.size():return
		if t!=null:
			pause()
			seek(roundf(t*clip.fps)/clip.fps)
		else:update_sheet()
		return
	cel_row=-1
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
	if i>=extra_start():
		channels.move(i-extra_start(),old,new_time)
		return
	if i>=entries.size():
		var clip=cel_clip()
		var row=i-entries.size()
		if not clip or row>=clip.cels.size() or protect_clock():return
		for n in figure.find_children("*","Node2D",true,false):
			if n.owner==figure and n.get_meta("animate_index",-1)==clip.cels[row].index and host.workspace.layers.effective_locked(n):return
		var data=motor.clips.duplicate(true)
		var frames=data[selected].cels[row]["keys"]
		for j in frames.size():
			var k=frames[j]
			if k.at!=roundi(old*clip.fps):continue
			var dest=roundi(new_time*clip.fps)
			var end=k.at+k.span
			if dest<0 or dest>=end or (j>0 and dest<=frames[j-1].at):return
			if j>0:
				var prior=frames[j-1]
				if prior.at+prior.span==k.at or prior.at+prior.span>dest:prior.span=dest-prior.at
			k.at=dest
			k.span=end-dest
			commit(data,L10n.t("Сдвинуть кадр рисунка"))
			seek(dest/clip.fps)
			return
		return
	if targets.selected!=i or not track() or not track().samples.has(old):return
	if track().samples.has(new_time):
		status.text=L10n.t("В этой позиции уже есть ключ.")
		return
	var data=motor.clips.duplicate(true)
	var samples=data[selected].tracks[track_key()].samples
	samples[new_time]=samples[old]
	samples.erase(old)
	commit(data,L10n.t("Сдвинуть ключ клипа"))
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
	var clip=cel_clip()
	if clip:
		var frame=Cels.index_at(clip,seconds.value)
		frame_box.set_value_no_signal(frame+1)
		var hint=""
		for row in clip.get("cels",[]):
			var marks=[]
			var spans=[]
			for k in row["keys"]:
				marks.append(k.at/clip.fps)
				spans.append([k.at/clip.fps,(k.at+k.span)/clip.fps,k.blank,k.label])
			var current=Cels.at(row["keys"],frame)
			var txt=L10n.t("пусто") if not current or current.blank else str(current.at+1)+"–"+str(current.at+current.span)
			if current and current.label!="":hint+="  ·  "+current.label
			rows.append({"label":row.label,"motor":false,"marks":marks,"spans":spans,"now":frame/clip.fps,"value":txt,"limit":1})
		status.text=L10n.t("Кадр %d / %d   ·   %.2f кадр/с   ·   Полоса — рисунок, контур — пусто. Тяните ромб, чтобы сдвинуть начало.")%[frame+1,clip.frames,clip.fps]+hint
	channels.append_rows(rows)
	lane.duration=maxf(0.000001,timeline.max_value)
	lane.playhead=seconds.value
	lane.preview_range=strip.active_range()
	var idx=entries.size()+cel_row if clip and cel_row>=0 else targets.selected
	if channels.active>=0:idx=extra_start()+channels.active
	lane.set_tracks(rows,idx)
	strip.update_readout()

func commit(data,action,node=null,id="",selection=null,replace_id=""):
	if protect_clock() or (is_instance_valid(node) and host.workspace.layers.protected(node)):return
	if data.has(selected) and data[selected].get("actions",{}):
		var errors=Controller.Actions.validate(data[selected],data[selected].actions)
		if errors:
			status.text=errors[0]+L10n.t(" · Сначала измените привязку в «В игру…».")
			return
	clear_parameter_preview()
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
	if replace_id!="":
		var configs=motor.motors.duplicate(true)
		for key in configs.keys():
			if configs[key].get("clip","")!=replace_id:continue
			var cfg=configs[key]
			configs.erase(key)
			if selection=="":continue
			cfg.clip=selection
			if cfg.kind in ["axis_x","axis_y"]:
				cfg.label=selection+(" · X" if cfg.kind=="axis_x" else " · Y")
			var next_key=str(cfg.id)+"/"+cfg.kind+"/"+selection
			configs[next_key]=cfg
		h.add_do_property(motor,"motors",configs)
		h.add_undo_property(motor,"motors",motor.motors)
	if motor.autoplay!="" and not data.has(motor.autoplay):
		h.add_do_property(motor,"autoplay",selection if replace_id==motor.autoplay else "")
		h.add_undo_property(motor,"autoplay",motor.autoplay)
	h.add_do_property(motor,"clips",data)
	if creating:h.add_undo_method(figure,"remove_child",motor)
	else:h.add_undo_property(motor,"clips",motor.clips)
	if selection!=null:
		h.add_do_method(self,"restore_clip",figure,selection)
		h.add_undo_method(self,"restore_clip",figure,selected)
	h.add_do_method(self,"update_sheet")
	h.add_undo_method(self,"update_sheet")
	h.commit_action()
	sync()

func restore_clip(owner_figure,id):
	if owner_figure!=figure:return
	selected=id
	sync()

func create():
	if not is_instance_valid(figure) or host.workspace.layers.protected(figure,true):return
	var id=title.text.strip_edges()
	if id=="" or (motor and motor.clips.has(id)):
		status.text=L10n.t("Укажите новое имя клипа.")
		return
	var data=motor.clips.duplicate(true) if motor else {}
	data[id]={"duration":length.value,"tracks":{},"fps":fps.value,"frames":maxi(1,ceili(length.value*fps.value-0.00001))}
	title.clear()
	commit(data,L10n.t("Создать клип"),null,"",id)

func resize_clip():
	if cel_clip().has("cels"):return
	if selected=="":return
	var data=motor.clips.duplicate(true)
	for t in data[selected].get("channels",[]):
		if t["keys"].keys().max()>length.value:
			status.text=L10n.t("Есть ключи за пределами новой длины.")
			return
	for t in data[selected].tracks.values():
		if t.source=="time" and t.samples.keys().max()>length.value:
			status.text=L10n.t("Сначала удалите ключи за пределами новой длительности.")
			return
	data[selected].duration=length.value
	data[selected].fps=fps.value
	data[selected].frames=maxi(1,ceili(length.value*fps.value-0.00001))
	commit(data,L10n.t("Длительность клипа"))

func open_pad(point=null):
	if selected=="" or targets.selected<0:
		status.text=L10n.t("Создайте клип и выберите вход.")
		return
	if track() and track().source!="xy":
		status.text=L10n.t("На этой дорожке уже есть время. Выберите другой вход или новый клип.")
		return
	pad.enabled=true
	source.select(1)
	pick_target()
	if point is Vector2:pad.set_point(point)
	else:seek(seconds.value)
	host.redraw_atelier()

func make_grid():
	open_pad()
	if pad.active() and (not track() or track().source=="xy"):record(true)

func record_pose():
	if selected=="" or not is_instance_valid(motor) or source.selected!=1:
		status.text=L10n.t("Выберите дорожку «Поза XY».")
		return
	if motor.current!=selected or not motor.player:seek(seconds.value)
	if not motor.player:return
	var data=motor.clips.duplicate(true)
	var pos=Vector2(x.value,y.value)
	var count=0
	for key in data[selected].tracks:
		var t=data[selected].tracks[key]
		if t.source!="xy" or not motor.player.values.has(key):continue
		Field.put(t,pos,float(motor.overrides.get(key,motor.player.values[key])),xy_bounds())
		count+=1
	if count==0:
		status.text=L10n.t("Сначала назначьте сетку на нужные дорожки.")
		return
	commit(data,L10n.t("Записать позу XY"))
	seek(seconds.value)
	status.text=L10n.t("Поза ")+str(pos)+L10n.t(" · записано дорожек XY: ")+str(count)

func record(grid=false):
	if selected=="" or not is_instance_valid(motor) or targets.selected<0 or protect_clock() or host.workspace.layers.protected(entries[targets.selected].node):return
	var e=entries[targets.selected]
	var fresh=not e.node.has_meta(Controller.UID)
	var id=Resource.generate_scene_unique_id() if fresh else e.node.get_meta(Controller.UID)
	var key=str(id)+"/"+e.kind
	var data=motor.clips.duplicate(true)
	var tracks=data[selected].tracks
	if not tracks.has(key):
		tracks[key]={"id":id,"kind":e.kind,"label":e.label,"source":"xy" if source.selected else "time","samples":{}}
	var p=Vector2(x.value,y.value) if source.selected else seconds.value
	if grid:Field.grid(tracks[key],value.value,xy_bounds())
	elif source.selected:Field.put(tracks[key],p,float(value.value),xy_bounds())
	else:tracks[key].samples[p]=float(value.value)
	commit(data,L10n.t("Ключ клипа"),e.node if fresh else null,id)
	seek(seconds.value)

func remove_key():
	if stops.selected<0 or not track():return
	var data=motor.clips.duplicate(true)
	var tracks=data[selected].tracks
	var t=tracks[track_key()]
	if t.source=="xy":
		var p=Vector2(x.value,y.value)
		if not t.samples.has(p):
			status.text=L10n.t("Сначала выберите точку поля XY.")
			return
		Field.erase(t,p,xy_bounds())
	else:t.samples.erase(stops.get_item_metadata(stops.selected))
	if t.samples.is_empty():tracks.erase(track_key())
	commit(data,L10n.t("Удалить ключ клипа"))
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
	clear_parameter_preview()
	if is_instance_valid(motor):motor.overrides.clear()

func play(direction):
	if selected=="" or not is_instance_valid(motor) or protect_clock():return
	clear_preview()
	if not motor.open(selected):
		status.text=motor.message
		return
	var clock=motor.player.clocks.main
	var span=strip.active_range()
	if span.y>0:clock.preview_range=span
	else:
		clock.erase("preview_range")
		clock.erase("preview_wrapped")
	motor.play_clip(selected,rate.value*direction,loop.button_pressed)
	if motor.message!="":status.text=motor.message

func seek(t):
	if not busy and cel_clip():t=clampf(t,0,cel_clip().duration)
	if busy or selected=="" or not is_instance_valid(motor) or protect_clock():return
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
	channels.follow()
	if motor.message!="":status.text=motor.message
	update_value()
	update_sheet()
	host.redraw_atelier()

func move_axes(_unused):
	if not busy:seek(seconds.value)

func preview(v):
	if busy or selected=="" or not is_instance_valid(motor) or targets.selected<0 or protect_clock() or host.workspace.layers.protected(entries[targets.selected].node):return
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
		channels.follow()
		update_value()
		update_sheet()
		host.redraw_atelier()
