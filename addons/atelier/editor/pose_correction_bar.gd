@tool
extends HBoxContainer

const L=preload("localization.gd")
const Pose=preload("pose_correction.gd")
const Correction=preload("../runtime/pose_corrections.gd")
const Param=preload("../runtime/parameter.gd")
const RADII=[0.25,0.5,1.0]
var screen
var saved=MenuButton.new()
var radius=OptionButton.new()
var remove=Button.new()
var summary=Label.new()
var done=Button.new()
var next_radius=1.0
var menu_context=[]

func setup(view):
	screen=view
	hide()
	saved.tooltip_text=L.pair("Вернуть значения параметров выбранной поправки. Один шаг отмены.","Recall the drivers of a saved correction in one undoable step.")
	saved.get_popup().about_to_popup.connect(build_menu)
	saved.get_popup().id_pressed.connect(recall)
	add_child(saved)
	for value in RADII:radius.add_item(L.pair("Область ","Reach ")+str(roundi(100*value))+"%")
	radius.tooltip_text=L.pair("Насколько далеко действует поправка до соседних ключей. В сохранённой позе меняет её область, в новой — область следующей правки.","How far to blend towards adjacent keys. Changes the current saved correction or sets the reach of your next one.")
	radius.item_selected.connect(resize_reach)
	add_child(radius)
	remove.text=L.pair("Убрать поправку","Remove correction")
	remove.tooltip_text=L.pair("Убрать только эту поправку выбранного контура. Ctrl+Z вернёт её.","Remove only this correction from this path. Ctrl+Z restores it.")
	remove.pressed.connect(erase)
	add_child(remove)
	summary.clip_text=true
	summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(summary)
	done.text=L.pair("Готово","Done")
	done.tooltip_text=L.pair("Вернуться к узлам основы. Каждая правка уже записана при отпускании мыши.","Back to base nodes. Each edit is recorded on mouse release.")
	done.pressed.connect(func():screen.pose_mode.item_selected.emit(0))
	add_child(done)

func target():
	var n=screen.host.nodes
	if not n.in_pose() or n.pose.mode!=n.pose.CORRECTION or not n.usable():return null
	return n.art.document.shapes[n.active]

func unlocked():
	return not screen.locked and not screen.host.nodes.drag and not screen.host.rig.has_preview() and screen.host.workspace.layers.pose_lock_reason().is_empty()

func sync():
	var s=target()
	visible=s!=null
	if not visible:return
	var n=screen.host.nodes
	var art=n.art
	art.refresh_values()
	# Pins and native Undo change the source outside the node toolbar.
	# Avoid replacing a value while the artist is still typing.
	if art.parameters.has(n.pose.token) and not screen.pose_value.get_line_edit().has_focus():
		screen.pose_value.set_value_no_signal(Correction.position(art,n.pose.token))
	var path=s.svg_id
	var records=art.pose_corrections.get(path,[])
	var i=Pose.at_pose(art,path)
	var enabled=unlocked()
	saved.text=L.pair("Позы · ","Poses · ")+str(records.size())
	saved.disabled=not enabled or not records
	remove.disabled=not enabled or i<0
	done.disabled=n.drag!=null
	radius.disabled=not enabled
	radius.select(RADII.find(records[i].radius if i>=0 else next_radius))
	var why=n.pose.reason(n,s)
	var caption=Pose.describe(art,Pose.capture(art,s).axes)
	var mode=L.pair("Новая","New") if i<0 else "№%d"%(i+1)
	var influence=0.0
	for weight in Correction.weights(art,path).values():influence+=weight
	summary.text=why if why!="" else "%s · %d%% · %s"%[mode,roundi(influence*100),caption]
	summary.tooltip_text=summary.text+"\n"+L.pair("Процент показывает суммарное влияние поправок. Потяните узел или ручку и отпустите. Esc отменяет жест.","The percentage shows combined influence. Drag a point or handle and release. Esc cancels the gesture.")

func build_menu():
	var popup=saved.get_popup()
	popup.clear()
	menu_context=[]
	var s=target()
	if not s or not unlocked():return
	var art=screen.host.nodes.art
	art.refresh_values()
	menu_context=[art,s,art.pose_corrections]
	var records=art.pose_corrections.get(s.svg_id,[])
	for i in records.size():
		var entry=records[i]
		var ok=Correction.available(art,s.svg_id,entry)
		var suffix="" if ok else L.pair(" · нет источника"," · missing driver")
		popup.add_item("№%d  "%(i+1)+Pose.describe(art,entry.axes)+suffix,i)
		popup.set_item_disabled(i,not ok)
	# If the last key or a driver was removed, its correction can no longer
	# be recalled. Still allow an explicit, undoable cleanup of this sample.
	var separator=false
	for i in records.size():
		if not popup.is_item_disabled(i):continue
		if not separator:popup.add_separator()
		separator=true
		popup.add_item(L.pair("Убрать недоступную поправку №%d","Remove unavailable correction #%d")%(i+1),records.size()+i)

func recall(index):
	var s=target()
	if not s or not unlocked() or not menu_context:return
	var h=screen.host
	var n=h.nodes
	var art=n.art
	if art!=menu_context[0] or s!=menu_context[1] or not is_same(art.pose_corrections,menu_context[2]):return
	art.refresh_values()
	var records=art.pose_corrections.get(s.svg_id,[])
	if index>=records.size() and index<2*records.size():
		var old=index-records.size()
		if not Correction.available(art,s.svg_id,records[old]):update_sample(0.0,old)
		return
	if index<0 or index>=records.size() or not Correction.available(art,s.svg_id,records[index]):return
	var edits=[]
	for id in records[index].axes:
		var src=art if id==Param.MANUAL else art.sources[id]
		var prop="manual_value" if src==art else "rotation" if src is Bone2D else "value"
		var value=records[index].axes[id].at
		if src is Bone2D:value=src.rest.get_rotation()+deg_to_rad(value)
		if src.get(prop)==value:continue
		if h.workspace.layers.protected(src):
			n.pose.message=L.pair("Параметр защищён","Driver is locked")
			h.redraw_atelier()
			return
		edits.append([src,prop,value])
	if edits:
		var history=h.get_undo_redo()
		history.create_action(L.pair("Вернуть позу поправки","Recall correction pose"),UndoRedo.MERGE_DISABLE,art)
		for edit in edits:
			history.add_do_property(edit[0],edit[1],edit[2])
			history.add_undo_property(edit[0],edit[1],edit[0].get(edit[1]))
		history.commit_action()
		h.rig.solve()
	n.pose.message=""
	art.refresh_values()
	screen.refresh()
	h.workspace.desk.schedule()
	h.redraw_atelier()

func resize_reach(index):
	if index<0 or index>=RADII.size():return
	update_sample(RADII[index])

func erase():
	update_sample(0.0)

func update_sample(reach,stale=-1):
	var s=target()
	if not s or not unlocked():return
	var n=screen.host.nodes
	var art=n.art
	art.refresh_values()
	var path=s.svg_id
	var i=stale if stale>=0 else Pose.at_pose(art,path)
	if i<0:
		if reach>0.0:next_radius=reach
		return
	var data=art.pose_corrections.duplicate(true)
	if reach>0.0:data[path][i].radius=reach
	else:
		data[path].remove_at(i)
		if data[path].is_empty():data.erase(path)
	var label=L.pair("Область поправки","Correction reach") if reach>0.0 else remove.text
	n.host.change(art,"pose_corrections",art.pose_corrections,data,label)
	n.pose.message=""
	screen.refresh()
	n.host.redraw_atelier()
