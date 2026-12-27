@tool
extends HBoxContainer
const L10n = preload("localization.gd")

const Types=preload("../runtime/motion/channels.gd")
const Layer=preload("../runtime/layer.gd")
const Link=preload("scene_link.gd")
var ui
var kinds=OptionButton.new()
var target=OptionButton.new()
var numeric=SpinBox.new()
var choices=OptionButton.new()
var marker=LineEdit.new()
var tint=ColorPickerButton.new()
var file=EditorFileDialog.new()
var audio=Button.new()
var stream
var paths=[]
var active=-1
var waveform={}
var pending_parameter:Node
var graph=preload("time_graph.gd").new()
var graph_button=Button.new()
var clipboard_error=AcceptDialog.new()
var ripple_dialog=ConfirmationDialog.new()
var ripple_summary=Label.new()
var ripple_frames=SpinBox.new()
var ripple_error=Label.new()
var ripple_request={}

func setup(panel):
	ui=panel
	panel.add_child(self)
	panel.add_child(clipboard_error)
	setup_ripple(panel)
	panel.picker(self,kinds,142)
	for id in Types.NAMES:kinds.add_item(Types.NAMES[id])
	panel.picker(self,target,210)
	panel.spin(self,numeric,"", -100000,100000,0.1,0)
	panel.picker(self,choices,160)
	marker.placeholder_text=L10n.t("Метка")
	marker.custom_minimum_size.x=125
	add_child(marker)
	tint.custom_minimum_size.x=75
	tint.edit_alpha=false
	tint.tooltip_text=L10n.pair("Прозрачность задаётся отдельной дорожкой «Альфа».","Use the separate Alpha track for opacity.")
	add_child(tint)
	audio.text=L10n.t("Аудиофайл…")
	audio.custom_minimum_size.x=128
	audio.clip_text=true
	add_child(audio)
	file.file_mode=EditorFileDialog.FILE_MODE_OPEN_FILE
	file.access=EditorFileDialog.ACCESS_RESOURCES
	file.filters=PackedStringArray(["*.wav,*.ogg,*.mp3 ; WAV, Ogg, MP3"])
	add_child(file)
	audio.pressed.connect(func():file.popup_centered_ratio(0.65))
	file.file_selected.connect(func(path):
		stream=load(path) as AudioStream
		audio.text=path.get_file() if stream else L10n.t("Аудиофайл…"))
	panel.button(self,L10n.t("+ В кадр"),write_key)
	panel.button(self,L10n.t("− Из кадра"),remove_key)
	graph.setup(panel)
	graph_button.text=L10n.pair("График…","Graph…")
	graph_button.pressed.connect(graph.edit_channel)
	add_child(graph_button)
	kinds.item_selected.connect(func(_i):refresh())
	target.item_selected.connect(func(_i):active=-1;options())

func kind():
	return Types.NAMES.keys()[kinds.selected]

func clip():
	if is_instance_valid(ui.motor) and ui.motor.clips.has(ui.selected):return ui.motor.clips[ui.selected]
	return {}

func select_parameter(control):
	if not is_instance_valid(control) or not is_instance_valid(ui.figure) or not ui.figure.is_ancestor_of(control):return
	pending_parameter=control
	kinds.select(Types.NAMES.keys().find("parameter"))
	refresh()

func select_kind(index):
	kinds.select(index)
	refresh(true)

func refresh(prefer_chosen=false):
	var id=kind()
	var previous=paths[target.selected] if target.selected>=0 and target.selected<paths.size() else null
	paths.clear()
	target.clear()
	active=-1
	visible=not clip().is_empty()
	if not visible:return
	if is_instance_valid(pending_parameter):
		if not is_instance_valid(ui.figure) or not ui.figure.is_ancestor_of(pending_parameter) or id!="parameter":pending_parameter=null
	var scene=EditorInterface.get_edited_scene_root()
	var f=ui.figure
	var special=id in ["event","audio"]
	target.visible=not special
	var nodes=[f] if special else f.find_children("*","Node",true,false)
	for n in nodes:
		if not special and (n.owner!=scene or Link.root(n,scene) or ui.host.workspace.layers.effective_locked(n) or not Types.compatible(n,id)):continue
		if not special and n.has_meta("animate_slot"):continue
		if id=="drawing" and ui.host.workspace.layers.protected(n,true):continue
		var path=str(f.get_path_to(n))
		paths.append(path)
		target.add_item(str(path))
		# An explicit Animate request wins over the previous row, in either node order.
		if is_instance_valid(pending_parameter):
			if n==pending_parameter:target.select(paths.size()-1)
		elif path==previous or (previous==null and n==ui.host.chosen):target.select(paths.size()-1)
	if prefer_chosen and is_instance_valid(ui.host.chosen) and f.is_ancestor_of(ui.host.chosen):
		var chosen_path=str(f.get_path_to(ui.host.chosen))
		if paths.has(chosen_path):target.select(paths.find(chosen_path))
	pending_parameter=null
	options()

func options():
	var id=kind()
	choices.visible=id in ["drawing","visible"]
	marker.visible=id=="event"
	tint.visible=id=="color"
	audio.visible=id=="audio"
	numeric.visible=not (choices.visible or marker.visible or tint.visible or audio.visible)
	graph_button.visible=numeric.visible
	graph_button.tooltip_text=L10n.pair("Переход между ключами. Дорожка должна иметь два ключа.","Transition between keys. The track needs two keys.")
	choices.tooltip_text=L10n.pair("Рисунок или видимость удерживаются до следующего ключа.","Drawing or visibility holds until the next key.")
	choices.clear()
	if target.selected<0:return
	var n=ui.figure.get_node_or_null(paths[target.selected])
	if not n:return
	if id=="parameter":preload("parameter_slider.gd").limits(numeric,n.domain[0],n.domain[2],minf(0.1,n.increment()))
	elif id=="alpha":preload("parameter_slider.gd").limits(numeric,0,100,0.1)
	else:preload("parameter_slider.gd").limits(numeric,-100000,100000,0.1)
	match id:
		"drawing":
			choices.add_item(L10n.t("Пустой кадр"))
			for child in n.get_children():
				if child is Node2D:choices.add_item(str(child.name))
		"visible":
			choices.add_item(L10n.t("Показать"))
			choices.add_item(L10n.t("Скрыть"))
		"color":tint.color=n.modulate
		"parameter":numeric.value=n.value
		"rotation":numeric.value=n.rotation_degrees
		"x":numeric.value=n.position.x
		"y":numeric.value=n.position.y
		"sx":numeric.value=n.scale.x
		"sy":numeric.value=n.scale.y
		"alpha":numeric.value=n.modulate.a*100

func input_value():
	match kind():
		"drawing":return "" if choices.selected<1 else choices.get_item_text(choices.selected)
		"visible":return choices.selected==0
		"color":return tint.color
		"event":return marker.text.strip_edges()
		"audio":return stream
		"alpha":return clampf(numeric.value,0,100)
		_:return numeric.value

func time():
	var c=clip()
	if c.has("fps"):return clampi(roundi(ui.seconds.value*c.fps),0,c.frames-1)/c.fps
	return ui.seconds.value

func remove_key():
	write_key(true)

func write_parameters(sources,remove=false):
	if sources.is_empty() or ui.protect_clock() or not clip():return
	var data=ui.motor.clips.duplicate(true)
	var c=data[ui.selected]
	if not c.has("channels"):c.channels=[]
	var at=time()
	var written=-1
	var scene=EditorInterface.get_edited_scene_root()
	for n in sources:
		if not is_instance_valid(n) or not n is Types.Shared or n.owner!=scene or not ui.figure.is_ancestor_of(n) or ui.host.workspace.layers.protected(n):return
		var path=str(ui.figure.get_path_to(n))
		var i=c.channels.find_custom(func(t):return t.kind=="parameter" and str(t.path)==path)
		if i<0:
			if remove:continue
			i=c.channels.size()
			c.channels.append({"kind":"parameter","path":path,"label":ui.host.workspace.desk.pairs.axis_name(n),"keys":{}})
		var keys=c.channels[i]["keys"]
		var time_key=at
		for old in keys:
			if absf(at-old)<0.000001:
				time_key=old
				break
		if remove:
			if not keys.erase(time_key):continue
			c.channels[i].get("transitions",{}).erase(time_key)
			if keys.is_empty():c.channels.remove_at(i)
		else:keys[time_key]=n.value
		written=i
	if written<0:return
	# Keying just the gaze must not throw away a pending head pose.
	var pending={}
	for other in ui.parameter_preview:
		if is_instance_valid(other) and not sources.has(other):pending[other]=other.value
	ui.commit(data,L10n.pair("Снять ключ XY","Remove XY key") if remove else L10n.pair("Ключ XY","Key XY"))
	if not remove:pick(written,null)
	ui.seek(at)
	for n in pending:
		ui.preview_parameter(n)
		n.value=pending[n]
	ui.host.redraw_atelier()
	ui.host.workspace.desk.schedule()

func write_key(remove=false):
	if ui.protect_clock() or not clip():return
	if target.selected<0:
		ui.status.text=L10n.t("Нет цели. Для смены рисунков положите варианты в одну папку Atelier.")
		return
	var path=paths[target.selected]
	var v=input_value()
	if not remove and (v==null or (kind()=="event" and v=="") or (kind() in ["sx","sy"] and is_zero_approx(v))):
		ui.status.text=L10n.t("Задайте значение дорожки.")
		return
	var data=ui.motor.clips.duplicate(true)
	var c=data[ui.selected]
	if not c.has("channels"):c.channels=[]
	var i=c.channels.find_custom(func(t):return t.kind==kind() and t.path==path)
	if i<0:
		if remove:return
		i=c.channels.size()
		var label=Types.NAMES[kind()]+(" · "+str(path).get_file() if str(path)!="." else "")
		c.channels.append({"kind":kind(),"path":path,"label":label,"keys":{}})
	var at=time()
	var row=c.channels[i]
	for old in row["keys"]:
		if absf(at-old)<0.000001:
			at=old
			break
	if remove:
		if not row["keys"].erase(at):return
		row.get("transitions",{}).erase(at)
		if row["keys"].is_empty():c.channels.remove_at(i)
	else:row["keys"][at]=v
	ui.commit(data,L10n.t("Ключ · ")+row.label)
	if not remove:active=i
	ui.seek(at)

func pick(i,at):
	if not clip() or i>=clip().get("channels",[]).size():return
	var t=clip().channels[i]
	kinds.select(Types.NAMES.keys().find(t.kind))
	refresh()
	active=i
	if not paths.has(t.path):return
	target.select(paths.find(t.path))
	options()
	if at!=null:ui.seek(at)
	follow()

func follow():
	if active<0 or active>=clip().get("channels",[]).size():return
	var t=clip().channels[active]
	if t.kind!=kind() or target.selected<0 or paths[target.selected]!=t.path:return
	var v=Types.sample(t,time())
	if v==null:return
	match t.kind:
		"drawing":
			choices.select(0)
			for k in choices.item_count:
				if choices.get_item_text(k)==v:choices.select(k)
		"visible":choices.select(0 if v else 1)
		"color":tint.color=v
		"event":marker.text=v
		"audio":
			stream=v
			audio.text=sound_name(v)
		_:numeric.value=v

func move(i,old,dest):
	if not clip() or i>=clip().get("channels",[]).size():return
	var data=ui.motor.clips.duplicate(true)
	var keys=data[ui.selected].channels[i]["keys"]
	if not keys.has(old) or keys.has(dest) or dest<0 or dest>clip().duration:return
	keys[dest]=keys[old]
	keys.erase(old)
	var transitions=data[ui.selected].channels[i].get("transitions",{})
	if transitions.has(old):
		transitions[dest]=transitions[old]
		transitions.erase(old)
	ui.commit(data,L10n.t("Перенос ключа"))
	ui.seek(dest)

var clipboard={}

func edit_keys(command,index,selected_times,destination):
	var current=clip()
	if command=="paste" and clipboard.has("rows"):
		paste_group_keys(current,destination)
		return
	if ui.protect_clock() or index<0 or index>=current.get("channels",[]).size():
		return
	var channel=current.channels[index]
	var target_node=ui.figure.get_node_or_null(channel.path)
	if not is_instance_valid(target_node) or ui.host.workspace.layers.protected(target_node):
		return
	var keys=channel["keys"]
	if not selected_times.all(func(time):return keys.has(time)):
		return
	var easing=channel.get("transitions",{})
	if command=="copy":
		clipboard={"kind":channel.kind,"keys":{},"transitions":{}}
		var start=selected_times.min()
		for time in selected_times:
			clipboard["keys"][time-start]=keys[time]
			if easing.has(time):
				var mode=easing[time]
				clipboard.transitions[time-start]=mode.duplicate() if mode is Curve else mode
		return

	var next_keys=keys.duplicate()
	var next_easing=easing.duplicate()
	var replaced=[]
	if command in ["move","delete"]:
		for time in selected_times:
			next_keys.erase(time)
			next_easing.erase(time)
	if command in ["move","paste"]:
		if command=="paste" and clipboard.get("kind")!=channel.kind:
			ui.status.text=L10n.pair("Вставка требует дорожку того же типа.","Paste into a track of the same type.")
			return
		var incoming=clipboard["keys"] if command=="paste" else keys
		if command=="paste" and not can_paste_values(channel.kind,target_node,incoming.values()):
			ui.status.text=L10n.pair("Значения не подходят выбранной дорожке.","Values do not fit the selected track.")
			return
		var incoming_easing=clipboard.transitions if command=="paste" else easing
		var times=incoming.keys() if command=="paste" else selected_times
		var fps=current.get("fps",24.0)
		for time in times:
			var dest=roundf((time+destination)*fps)/fps
			if dest<0 or dest>current.duration or next_keys.has(dest):
				ui.status.text=L10n.pair("Ключ выйдет за клип или столкнётся с другим ключом.","A key would leave the clip or overlap another key.")
				return
			next_keys[dest]=incoming[time]
			if incoming_easing.has(time):
				var mode=incoming_easing[time]
				next_easing[dest]=mode.duplicate() if command=="paste" and mode is Curve else mode
			replaced.append(dest)
	var data=ui.motor.clips.duplicate(true)
	var target=data[ui.selected].channels[index]
	target["keys"]=next_keys
	target.transitions=next_easing
	var title={"move":L10n.pair("Сдвинуть ключи","Move keys"),"delete":L10n.pair("Удалить ключи","Delete keys"),"paste":L10n.pair("Вставить ключи","Paste keys")}
	ui.commit(data,title[command])
	if clip().channels[index]["keys"]==next_keys:
		ui.lane.selected_track=track_identity(channel)
		ui.lane.selected_times=replaced
		ui.update_sheet()

func group_clipboard_error(detail, copying=false):
	clipboard_error.title=L10n.pair("Копирование ключей отменено","Key copy cancelled") if copying else L10n.pair("Вставка ключей отменена","Key paste cancelled")
	clipboard_error.dialog_text=detail
	clipboard_error.popup_centered()

func copy_group_keys(current, selection):
	var rows={}
	var start=INF
	for channel in current.get("channels",[]):
		var identity=track_identity(channel)
		var times=selection.get(identity,[])
		if times.is_empty():continue
		var keys=channel["keys"]
		if rows.has(identity) or not times.all(func(time):return keys.has(time)):
			group_clipboard_error(L10n.pair("Проверьте выбранные ключи дорожки «%s».","Check the selected keys on track “%s”.")%channel.label,true)
			return
		start=minf(start,times.min())
		var row={"kind":channel.kind,"path":str(channel.path),"label":channel.label,"keys":{},"transitions":{}}
		var easing=channel.get("transitions",{})
		for time in times:
			row["keys"][time]=keys[time]
			if easing.has(time):
				var mode=easing[time]
				row.transitions[time]=mode.duplicate() if mode is Curve else mode
		rows[identity]=row
	if rows.size()!=selection.size():
		group_clipboard_error(L10n.pair("Часть выделения недоступна. Выберите ключи заново.","Some selected keys are unavailable. Select the keys again."),true)
		return
	clipboard={"rows":rows.values(),"start":start}

func paste_group_keys(current, destination):
	if current.is_empty() or ui.protect_clock():
		group_clipboard_error(L10n.pair("Откройте доступный для правки клип.","Open an editable clip."))
		return
	var data=ui.motor.clips.duplicate(true)
	var next=data[ui.selected].get("channels",[])
	var updated={}
	const EPSILON=0.000001
	for row in clipboard.rows:
		var matching=next.filter(func(track):return track.kind==row.kind and str(track.path)==row.path)
		var label="%s · %s"%[L10n.t(row.label),row.path]
		if matching.size()!=1:
			group_clipboard_error(L10n.pair("Нужна одна дорожка того же типа и пути. Проверьте «%s».","The clip needs one track with the same type and path. Check “%s”.")%label)
			return
		var target_track=matching[0]
		label="%s · %s"%[L10n.t(target_track.label),row.path]
		var target_node=ui.figure.get_node_or_null(target_track.path)
		if not is_instance_valid(target_node) or not Types.compatible(target_node,row.kind) or ui.host.workspace.layers.protected(target_node):
			group_clipboard_error(L10n.pair("Цель дорожки «%s» недоступна для правки.","The target of track “%s” is unavailable for editing.")%label)
			return
		if not can_paste_values(row.kind,target_node,row["keys"].values()):
			group_clipboard_error(L10n.pair("Значения не подходят дорожке «%s».","Values do not fit track “%s”.")%label)
			return
		var keys=target_track["keys"]
		var transitions=target_track.get("transitions",{})
		var inserted=[]
		for time in row["keys"]:
			var dest=destination+(time-clipboard.start)
			if dest < -EPSILON or dest > current.duration+EPSILON:
				group_clipboard_error(L10n.pair("Ключ %.3f с выйдет за клип на дорожке «%s».","The key at %.3f s would leave the clip on track “%s”.")%[dest,label])
				return
			dest=clampf(dest,0.0,current.duration)
			if keys.keys().any(func(key):return absf(key-dest)<EPSILON):
				group_clipboard_error(L10n.pair("На дорожке «%s» уже есть ключ в %.3f с.","Track “%s” already has a key at %.3f s.")%[label,dest])
				return
			keys[dest]=row["keys"][time]
			if row.transitions.has(time):
				var mode=row.transitions[time]
				transitions[dest]=mode.duplicate() if mode is Curve else mode
			inserted.append(dest)
		target_track.transitions=transitions
		updated[track_identity(target_track)]=inserted
	ui.commit(data,L10n.pair("Вставить ключи дорожек","Paste keys across tracks"))
	if clip().get("channels",[])!=next:
		group_clipboard_error(ui.status.text)
		return
	ui.lane.key_selection=updated
	ui.update_sheet()

func setup_ripple(panel):
	ripple_dialog.title=L10n.pair("Сдвиг хвоста дорожек","Ripple keys")
	ripple_dialog.dialog_hide_on_ok=false
	panel.add_child(ripple_dialog)
	var content=VBoxContainer.new()
	ripple_dialog.add_child(content)
	content.add_child(ripple_summary)
	panel.spin(content,ripple_frames,L10n.pair("Сдвиг в кадрах","Shift in frames"),-1,1,1,1)
	content.add_child(ripple_error)
	ripple_dialog.confirmed.connect(apply_ripple)

func open_ripple():
	var current=clip()
	if current.is_empty() or ui.protect_clock() or ui.lane.key_selection.is_empty():return
	ui.pause()
	var selection=ui.lane.key_selection.duplicate(true)
	var start=INF
	for times in selection.values():
		start=minf(start,times.min())
	var selected_count=selection.size()
	ripple_summary.text=L10n.pair("Ключи от %.3f с включительно на выбранных дорожках (%d).","Move keys at or after %.3f s on the selected tracks (%d).")%[start,selected_count]
	ripple_error.text=""
	var frame_count=ceili(current.duration*current.get("fps",24.0))
	ripple_frames.min_value=-frame_count
	ripple_frames.max_value=frame_count
	ripple_frames.value=1
	ripple_request={"motor":ui.motor,"clip":ui.selected,"data":current,"selection":selection,"start":start}
	ripple_dialog.popup_centered()

func apply_ripple():
	if not is_instance_valid(ui.motor) or ui.motor!=ripple_request.motor or ui.selected!=ripple_request.clip or clip()!=ripple_request.data:
		ripple_error.text=L10n.pair("Клип изменился. Откройте сдвиг заново.","The clip changed. Reopen Ripple keys.")
		return
	if ripple_frames.value==0:
		ripple_error.text=L10n.pair("Задайте ненулевой сдвиг.","Enter a nonzero shift.")
		return
	var offset=ripple_frames.value/clip().get("fps",24.0)
	if edit_group_keys("ripple",ripple_request.selection,offset,ripple_request.start):
		ripple_dialog.hide()

func reject_group_edit(command,detail) -> bool:
	ui.status.text=detail
	if command=="ripple":ripple_error.text=detail
	return false

func edit_group_keys(command, selection: Dictionary, offset: float, ripple_start: float=0.0) -> bool:
	var current=clip()
	if current.is_empty() or ui.protect_clock():
		return reject_group_edit(command,L10n.pair("Откройте доступный для правки клип.","Open an editable clip."))
	if command=="copy":
		copy_group_keys(current,selection)
		return false
	var data=ui.motor.clips.duplicate(true)
	var next=data[ui.selected].get("channels",[])
	var updated={}
	const EPSILON=0.000001
	for channel in next:
		var identity=track_identity(channel)
		if not selection.has(identity):continue
		var node=ui.figure.get_node_or_null(channel.path)
		var times=selection[identity]
		var keys=channel["keys"]
		var easing=channel.get("transitions",{})
		if updated.has(identity) or not is_instance_valid(node) or not Types.compatible(node,channel.kind) or ui.host.workspace.layers.protected(node) or not times.all(func(time):return keys.has(time)):
			return reject_group_edit(command,L10n.pair("Проверьте ключи и доступность дорожки «%s».","Check keys and editability on track “%s”.")%channel.label)
		if command=="ripple":
			times=keys.keys().filter(func(time):return time>=ripple_start)
		var remaining=keys.duplicate()
		var transitions=easing.duplicate()
		var replaced=[]
		for time in times:
			remaining.erase(time)
			transitions.erase(time)
		if command=="ripple" and not remaining.is_empty() and times.min()+offset<=remaining.keys().max()+EPSILON:
			return reject_group_edit(command,L10n.pair("Сдвиг пересекает более ранний ключ дорожки «%s».","The shift crosses an earlier key on track “%s”.")%channel.label)
		if command in ["move","ripple"]:
			for time in times:
				var dest=time+offset
				if dest < -EPSILON or dest > current.duration+EPSILON:
					return reject_group_edit(command,L10n.pair("Ключ дорожки «%s» выйдет за клип.","A key on track “%s” would leave the clip.")%channel.label)
				dest=clampf(dest,0.0,current.duration)
				if remaining.keys().any(func(key):return absf(key-dest)<EPSILON):
					return reject_group_edit(command,L10n.pair("На дорожке «%s» совпадут ключи.","Keys would overlap on track “%s”.")%channel.label)
				remaining[dest]=keys[time]
				if easing.has(time):transitions[dest]=easing[time]
				replaced.append(dest)
		channel["keys"]=remaining
		channel.transitions=transitions
		updated[identity]=replaced
	if updated.size()!=selection.size():
		return reject_group_edit(command,L10n.pair("Часть выделения недоступна. Выберите ключи заново.","Some selected keys are unavailable. Select the keys again."))
	var titles={
		"move":L10n.pair("Сдвинуть ключи дорожек","Move keys across tracks"),
		"delete":L10n.pair("Удалить ключи дорожек","Delete keys across tracks"),
		"ripple":L10n.pair("Сдвиг хвоста дорожек","Ripple keys")
	}
	ui.commit(data,titles[command])
	if clip().get("channels",[])!=next:
		return reject_group_edit(command,ui.status.text)
	ui.lane.key_selection=updated
	ui.update_sheet()
	return true

func can_paste_values(kind,target_node,values):
	if kind=="parameter":
		return values.all(func(value):return value>=target_node.domain[0] and value<=target_node.domain[2])
	if kind=="drawing":
		for value in values:
			if value=="":continue
			if not target_node.get_children().any(func(child):return child is Node2D and str(child.name)==value):
				return false
	return true

func peaks(s):
	if not s is AudioStreamWAV or not s.format in [AudioStreamWAV.FORMAT_8_BITS,AudioStreamWAV.FORMAT_16_BITS]:return []
	if waveform.has(s):return waveform[s]
	var bytes=s.data
	var result=[]
	var width=2 if s.format==AudioStreamWAV.FORMAT_16_BITS else 1
	var count=int(bytes.size()/width)
	for i in 512:
		var peak=0.0
		for j in range(int(i*count/512),int((i+1)*count/512),maxi(1,int(count/131072))):
			peak=maxf(peak,absf(bytes.decode_s16(j*2)/32768.0 if width==2 else bytes.decode_s8(j)/128.0))
		result.append(peak)
	if waveform.size()>=12:waveform.clear()
	waveform[s]=result
	return result

func sound_name(s):
	return s.resource_path.get_file() if not s.is_built_in() else L10n.t("Встроенный")

func track_identity(channel):
	return str([ui.figure.get_instance_id(),ui.selected,channel.kind,channel.path])

func append_rows(rows):
	for t in clip().get("channels",[]):
		var marks=t["keys"].keys()
		marks.sort()
		var v=Types.sample(t,ui.seconds.value)
		var txt="—" if v==null else str(v)
		if v is float:txt=String.num(v,3 if t.kind=="parameter" else 2)
		if v is AudioStream:txt=sound_name(v)
		if v is Color:txt="#"+v.to_html(false)
		var identity=track_identity(t)
		var row={"identity":identity,"label":t.label,"value":txt,"marks":marks,"now":ui.seconds.value,"limit":1,"motor":false,"channel":true,"kind":t.kind}
		if t.kind in ["audio","drawing","visible","event"]:
			row.spans=[]
			for i in marks.size():
				var start=marks[i]
				var end=marks[i+1] if i+1<marks.size() else clip().duration
				var data=t["keys"][start]
				if t.kind=="audio":
					end=minf(end,start+data.get_length())
					row.spans.append([start,end,false,"",peaks(data),data.get_length()])
				else:row.spans.append([start,end,not data,str(data)])
		rows.append(row)
