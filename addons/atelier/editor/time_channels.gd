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

func setup(panel):
	ui=panel
	panel.add_child(self)
	panel.picker(self,kinds,142)
	for id in Types.NAMES:kinds.add_item(Types.NAMES[id])
	panel.picker(self,target,210)
	panel.spin(self,numeric,"", -100000,100000,0.1,0)
	panel.picker(self,choices,160)
	marker.placeholder_text=L10n.t("Метка")
	marker.custom_minimum_size.x=125
	add_child(marker)
	tint.custom_minimum_size.x=75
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

func refresh():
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
	choices.clear()
	if target.selected<0:return
	var n=ui.figure.get_node_or_null(paths[target.selected])
	if not n:return
	if id=="parameter":preload("parameter_slider.gd").limits(numeric,n.domain[0],n.domain[2],minf(0.1,n.increment()))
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

func append_rows(rows):
	for t in clip().get("channels",[]):
		var marks=t["keys"].keys()
		marks.sort()
		var v=Types.sample(t,ui.seconds.value)
		var txt="—" if v==null else str(v)
		if v is float:txt=String.num(v,3 if t.kind=="parameter" else 2)
		if v is AudioStream:txt=sound_name(v)
		if v is Color:txt="#"+v.to_html(false)
		var row={"label":t.label,"value":txt,"marks":marks,"now":ui.seconds.value,"limit":1,"motor":false,"channel":true,"kind":t.kind}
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
