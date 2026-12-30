@tool
extends HBoxContainer
# One mode selector beside the existing Pose brush. The Parameters dock still
# owns the slider, range, animation channels and undo for source values.
const L = preload("localization.gd")
const Param = preload("../runtime/parameter.gd")
var mode := OptionButton.new()
var record := Button.new()
var source
var options := []
var shown := []

static func topology_lock() -> String:
	return L.pair("Сначала снимите ключи сетки. Основа защищена.", "Remove mesh keys first. The rest mesh is protected.")

static func diagnostic(track) -> String:
	match track.error:
		"topology":return L.pair("Топология изменилась. Показана базовая поза.", "Topology changed. Showing base pose.")
		"samples":return L.pair("Проверьте вершины ключей. Показана базовая поза.", "Check key vertices. Showing base pose.")
		"source":return L.pair("Параметр потерян или ID неоднозначен. Показана базовая поза.", "Missing or ambiguous parameter. Showing base pose.")
	if not track.limit or not is_instance_valid(track.source):return ""
	var r=track.limit
	return (L.pair("Грань %d · ключи %s → %s · предел %s", "Face %d · keys %s → %s · limit %s")
		% [r.face+1, track.source.display_value(r.start), track.source.display_value(r.end), track.source.display_value(r.bound)])

func setup(w):
	mode.fit_to_longest_item=false
	mode.custom_minimum_size.x=160*EditorInterface.get_editor_scale()
	mode.item_selected.connect(choose.bind(w))
	record.pressed.connect(toggle_key.bind(w))
	add_child(mode)
	add_child(record)

func reset():
	source=null
	options.clear()
	shown.clear()
	mode.clear()
	record.hide()

func sync(w):
	if not w.cage_pose.button.button_pressed or not w.available() or not w.target.field:return
	var track=w.target.field.key_track
	var list=[]
	for n in Param.source_map(w.target.figure).values():
		if not n is Param.Shared:continue
		if track and track.id!=str(n.get_meta(Param.ID,"")):continue
		list.append([n,n.parameter_title])
	if list!=options or not mode.item_count:
		options=list
		mode.clear()
		mode.add_item(L.pair("Базовая поза","Base pose"))
		for row in list:
			mode.add_item(L.pair("Ключ · ", "Key · ")+row[1])
			mode.set_item_metadata(mode.item_count-1,row[0])
			mode.set_item_tooltip(mode.item_count-1,str(w.target.figure.get_path_to(row[0])))
			if source==row[0]:mode.select(mode.item_count-1)
		if mode.selected<=0:source=null
	mode.disabled=list.is_empty()
	mode.tooltip_text=L.pair("В «Параметрах» создайте общий параметр этой Figure.", "Create a shared parameter in this Figure first.") if mode.disabled else L.pair("Базовая поза или ключ сетки. Потяните для записи при текущем значении параметра.","Base pose or mesh key. Drag to write at the current parameter value.")
	update_status(w)

func choose(index,w):
	if index<0 or index>=mode.item_count or not w.available() or not w.target.field:return
	w.cage_pose.stop(w)
	source=mode.get_item_metadata(index) if index>0 else null
	if is_instance_valid(source):w.host.workspace.desk.show_dock()
	w.report()
	w.host.edit_screen.refresh()
	w.host.redraw_atelier()

func reason(w) -> String:
	var track=w.target.field.key_track
	if track and track.error:return diagnostic(track)
	if mode.selected<=0:
		return L.pair("Выберите ключ сетки. Базовая поза защищена.", "Choose the mesh key. Base pose is protected.") if track else ""
	if not is_instance_valid(source) or not w.host.workspace.desk.shared_ok(source) or Param.source_figure(source)!=w.target.figure or (track and track.source!=source):
		return L.pair("Проверьте источник и защиту участников.", "Check the source and member locks.")
	var x=source.key_position()
	if roundi(x)==0:return L.pair("Нейтраль · выберите другое значение в «Параметрах».", "Neutral · choose another value in Parameters.")
	if absf(x-roundf(x))>0.001:return L.pair("Выберите деление параметра.", "Choose a parameter tick.")
	return ""

# A delayed click must never turn "add key" into removing another key or
# detaching a damaged track after selection, driver or source changes.
func token(f) -> Array:
	return [f.get_instance_id(),f.key_track.error if f.key_track else "",source,
		source.key_position() if is_instance_valid(source) else 0.0]

func update_status(w) -> String:
	var track=w.target.field.key_track
	shown=token(w.target.field)
	var issue=diagnostic(track) if track else ""
	var damaged:bool=track!=null and not track.error.is_empty()
	record.visible=damaged or mode.selected>0
	if damaged:
		record.text=L.pair("Снять ключи","Detach keys")
		record.tooltip_text=issue
		record.disabled=false
		return issue
	if mode.selected<=0:return issue if issue else reason(w)
	if w.cage_pose.active():return issue
	var why=reason(w)
	if not is_instance_valid(source):
		record.disabled=true
		return why
	var x=roundi(source.key_position())
	var present:bool=track!=null and track.samples.has(x)
	record.text=(L.pair("− Ключ ","− Key ") if present else L.pair("+ Ключ ","+ Key "))+source.caption()
	record.disabled=not why.is_empty()
	record.tooltip_text=why if why else (L.pair("Удалить ключ при этом значении", "Remove the key at this value") if present else L.pair("Записать текущую форму как ключ", "Record the current shape as a key"))
	return why if why else issue

func write(owner,offsets:PackedVector2Array) -> Dictionary:
	var data=owner.skin_data.duplicate(true)
	var f=owner.field
	var base:PackedVector2Array=data.get("pose_offsets",PackedVector2Array())
	var delta:=offsets.duplicate()
	if base:
		for i in delta.size():delta[i]-=base[i]
	if not f.key_track:
		data.pose_keys={"source":str(source.get_meta(Param.ID)), "topology_signature":f.topology_signature, "samples":{}}
	data.pose_keys.samples[roundi(source.key_position())]=delta
	return data

func toggle_key(w):
	if not w.available() or w.cage_pose.active() or not w.cage_pose.button.button_pressed or not w.target.field:return
	var node=w.target
	node.update_skin()
	var f=node.field
	if token(f)!=shown or not record.visible or record.disabled:
		w.report()
		return
	var track=f.key_track
	var data=node.skin_data.duplicate(true)
	var title=L.pair("Снять ключ сетки","Remove mesh key")
	if track and track.error:
		data.erase("pose_keys")
		title=L.pair("Снять повреждённые ключи сетки","Detach invalid mesh keys")
	else:
		if mode.selected<=0 or reason(w):return
		if track and data.pose_keys.samples.erase(roundi(source.key_position())):
			if not data.pose_keys.samples:data.erase("pose_keys")
		else:
			if not f.valid or f.safety<1.0 or (track and track.clamped):return
			data=write(node,f.pose_offsets)
			title=L.pair("Ключ сетки","Mesh key")
	w.host.change(node,"skin_data",node.skin_data,data,title)
	w.sync()
	w.host.workspace.desk.schedule()
	w.host.effect_context.schedule()
