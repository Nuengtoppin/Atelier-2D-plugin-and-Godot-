@tool
extends RefCounted

# A figure XY is a named view over two ordinary sources. The stable IDs live
# on the figure. Values, deformation keys, motors and time channels stay on
# the original axes, so pairing and unpairing never convert authored data.
const L10n=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const Art=preload("../runtime/art.gd")
const Pin=preload("xy_pin.gd")
const ParameterSlider=preload("parameter_slider.gd")
const META=&"atelier_xy_controls"
var host
var create_button
var dialog=preload("figure_xy_dialog.gd").new()
var box=VBoxContainer.new()
var items={}
var widgets={}
var signature=""
var all_keys
var drag={}
var expanded={}
var root

func setup(plugin,bar,sheet):
	host=plugin
	var d=host.workspace.desk
	create_button=d.button(bar,"+ XY",L10n.pair("Создать XY или объединить два ползунка","Create XY or pair two sliders"),open)
	sheet.add_child(box)
	box.hide()
	dialog.setup(self)
	EditorInterface.get_base_control().add_child(dialog)

func close():
	cancel()
	dialog.queue_free()
	host=null

func can_create(figure):
	if not is_instance_valid(figure) or figure!=host.workspace.desk.shared_current_figure():return false
	if not figure.is_inside_tree() or host.workspace.layers.protected(figure) or host.workspace.desk.pin_key(figure)=="":return false
	return not host.edit_screen.motion_visible() and not host.group_keys.active and not host.workspace.key_held() and not host.keys.editing() and not host.rig.has_preview()

func open(first=null):
	var figure=host.workspace.desk.shared_current_figure()
	if can_create(figure):dialog.open(figure,first)

func available(figure):
	var used=[]
	var found=Param.source_map(figure)
	for data in figure.get_meta(META,{}).values():
		if found.get(data.x) is Param.Shared and found.get(data.y) is Param.Shared:used.append_array([data.x,data.y])
	var list=[]
	for token in found:
		var n=found[token]
		if n is Param.Shared and n.owner==EditorInterface.get_edited_scene_root() and not used.has(token) and not host.workspace.layers.protected(n):list.append(n)
	return list

func art_selection(selection,figure):
	var list=[]
	for n in selection:
		if n is Art and n.figure==figure and is_instance_valid(host.group_keys.geometry_in(n,EditorInterface.get_edited_scene_root(),figure)):list.append(n)
	return list

func new_axis(label,domain):
	var n=Param.Shared.new()
	n.name=label.validate_node_name()
	n.parameter_title=label
	n.domain=domain
	n.value=domain[1]
	n.set_meta(Param.ID,Resource.generate_scene_unique_id()+"_"+str(n.get_instance_id()))
	return n

func store_definitions(h,figure,data):
	h.add_do_method(figure,"set_meta",META,null if data.is_empty() else data)
	h.add_undo_method(figure,"set_meta",META,figure.get_meta(META,{}) if figure.has_meta(META) else null)
	h.add_do_method(host.workspace.desk,"schedule")
	h.add_undo_method(host.workspace.desk,"schedule")

func create(figure,label,sources,limits,selection):
	if not can_create(figure):return L10n.pair("Выберите доступную фигуру.","Select an editable figure.")
	if label=="":return L10n.pair("Введите название XY.","Enter an XY name.")
	var data=figure.get_meta(META,{}).duplicate(true)
	for row in data.values():
		if row.title.nocasecmp_to(label)==0:return L10n.pair("Это имя XY уже занято.","This XY name is already in use.")
	var axes=sources.duplicate()
	var fresh=axes.is_empty()
	var drawings=[]
	if fresh:
		if selection:
			if selection!=EditorInterface.get_selection().get_selected_nodes():return L10n.pair("Выделение изменилось. Откройте окно заново.","Selection changed. Reopen this dialog.")
			drawings=art_selection(selection,figure)
			if not drawings:return L10n.pair("Нет доступных рисунков.","No editable artwork.")
		if not Param.Shared.valid_domain(limits.slice(0,3)) or not Param.Shared.valid_domain(limits.slice(3,6)):
			return L10n.pair("Минимум должен быть меньше максимума, нейтраль — внутри диапазона.","Min must be below max and rest must be within the range.")
		for n in figure.find_children("*","Node",true,false):
			if n is Param.Shared and Param.source_figure(n)==figure and n.parameter_title.to_lower() in [(label+" X").to_lower(),(label+" Y").to_lower()]:
				return L10n.pair("Имя оси занято. Выберите другое имя или объедините готовые ползунки.","Axis name in use. Rename the pair or use existing sliders.")
		axes=[new_axis(label+" X",limits.slice(0,3)),new_axis(label+" Y",limits.slice(3,6))]
	else:
		var free=available(figure)
		if axes.size()!=2 or axes[0]==axes[1] or not free.has(axes[0]) or not free.has(axes[1]):
			return L10n.pair("Выберите два разных свободных ползунка.","Select two different unpaired sliders.")
	var id="@xy/"+Resource.generate_scene_unique_id()+"_"+str(axes[0].get_instance_id())
	var order=0
	for other in data.values():order=maxi(order,other.get("order",0)+1)
	data[id]={"order":order,"title":label,"x":str(axes[0].get_meta(Param.ID)),"y":str(axes[1].get_meta(Param.ID))}
	var h=host.get_undo_redo()
	var scene=EditorInterface.get_edited_scene_root()
	h.create_action(L10n.pair("Создать XY · ","Create XY · ")+label,UndoRedo.MERGE_DISABLE,scene)
	if fresh:
		for n in axes:
			h.add_do_method(host,"attach",figure,n,scene)
			h.add_do_reference(n)
			h.add_undo_method(figure,"remove_child",n)
		for a in drawings:
			var params=a.parameters.duplicate(true)
			for n in axes:params[str(n.get_meta(Param.ID))]={"title":n.parameter_title,"tracks":{}}
			h.add_do_property(a,"parameters",params)
			h.add_undo_property(a,"parameters",a.parameters)
	store_definitions(h,figure,data)
	h.commit_action()
	host.workspace.desk.schedule()
	return ""

func unlink(id):
	if not can_create(root) or not items.has(id):return
	var data=root.get_meta(META,{}).duplicate(true)
	if not data.erase(id):return
	var h=host.get_undo_redo()
	var scene=EditorInterface.get_edited_scene_root()
	h.create_action(L10n.pair("Разъединить XY","Unpair XY"),UndoRedo.MERGE_DISABLE,scene)
	store_definitions(h,root,data)
	h.commit_action()
	host.workspace.desk.schedule()

func resolve(figure):
	root=figure
	items={}
	if not is_instance_valid(root) or not root.has_meta(META):
		cancel()
		return
	var sources=Param.source_map(root)
	var defs=root.get_meta(META)
	# Text scenes sort dictionary keys, not creation order.
	var ids=defs.keys()
	ids.sort_custom(func(a,b):return defs[a].get("order",0)<defs[b].get("order",0))
	for id in ids:
		var def=defs[id]
		var x=sources.get(def.x)
		var y=sources.get(def.y)
		if x is Param.Shared and y is Param.Shared and x!=y:
			items[id]={"title":def.title,"axes":[x,y]}
	if drag and not valid_drag():cancel()

func individually_visible(n):
	if host.workspace.desk.advanced.button_pressed or (host.group_keys.active and host.group_keys.bone==n):return true
	for id in items:
		if items[id].axes.has(n):return expanded.has(id)
	return true

func editable(id):
	if not items.has(id) or root!=host.workspace.desk.shared_current_figure():return false
	if host.group_keys.active or host.keys.editing() or host.workspace.key_held() or host.rig.has_preview() or host.motors.is_visible_in_tree():return false
	if host.workspace.layers.protected(root):return false
	var c=host.clips
	if c.is_visible_in_tree() and (c.figure!=root or not c.channels.clip() or c.protect_clock()):return false
	for n in items[id].axes:
		if not is_instance_valid(n) or not n.is_inside_tree() or host.workspace.layers.protected(n):return false
		if Param.find_source(root,str(n.get_meta(Param.ID,"")))!=n:return false
		if host.workspace.desk.shared_targets(n).any(func(a):return host.workspace.layers.protected(a)):return false
	return true

func value(axes):
	return Vector2(axes[0].value,axes[1].value)

func refresh_art(axes):
	var d=host.workspace.desk
	var affected={}
	for n in axes:
		if not is_instance_valid(n):continue
		for a in d.shared_targets(n):affected[a]=true
	for a in affected:a.refresh_values()
	host.redraw_atelier()
	d.schedule()

func start(id):
	if drag or not editable(id):return
	var c=host.clips
	var timeline=c.is_visible_in_tree()
	if timeline:
		c.pause()
		if c.motor.current!=c.selected:c.seek(c.seconds.value)
	var axes=items[id].axes
	drag={"id":id,"axes":axes,"before":value(axes),"timeline":timeline,"frame":c.seconds.value,"clip":c.selected,
		"auto_key":timeline and c.strip.auto_key_xy.button_pressed}

func adjust(p,id):
	if not drag or drag.id!=id:return
	if not valid_drag():
		cancel()
		return
	var axes=drag.axes
	for i in 2:
		var n=axes[i]
		if drag.timeline:host.clips.preview_parameter(n)
		n.value=snappedf(p[i],n.increment())
	drag.last=value(axes)
	refresh_art(axes)
	for pin in [widgets.get(id,{}).get("pad"),host.workspace.desk.xy_pins.get(id)]:
		if is_instance_valid(pin):
			pin.point=drag.last
			pin.queue_redraw()

func valid_drag():
	if not drag or not editable(drag.id) or drag.axes!=items[drag.id].axes:return false
	var c=host.clips
	return drag.timeline==c.is_visible_in_tree() and (not drag.timeline or (c.selected==drag.clip and c.seconds.value==drag.frame))

func cancel():
	if not drag:return
	var previous=drag
	drag={}
	for i in 2:
		var n=previous.axes[i]
		if is_instance_valid(n) and previous.has("last") and is_equal_approx(n.value,previous.last[i]):n.value=previous.before[i]
	if is_instance_valid(host):refresh_art(previous.axes)

func finish(id):
	if not drag or drag.id!=id:return
	if not valid_drag():
		cancel()
		return
	var done=drag
	drag={}
	if not done.has("last") or done.last==done.before:return
	if done.timeline:
		var clips=host.clips
		if done.auto_key and clips.strip.auto_key_xy.button_pressed:
			clips.channels.write_parameters(done.axes)
		return
	var h=host.get_undo_redo()
	h.create_action(L10n.pair("Поза XY · ","XY pose · ")+items[id].title,UndoRedo.MERGE_DISABLE,root)
	for i in 2:
		h.add_do_property(done.axes[i],"value",done.last[i])
		h.add_undo_property(done.axes[i],"value",done.before[i])
	h.commit_action()

func set_point(p,id):
	start(id)
	adjust(p,id)
	finish(id)

func numeric(v,id,i):
	if not items.has(id):return
	var p=value(items[id].axes)
	p[i]=v
	set_point(p,id)

func connect_pad(pad,id):
	pad.pair=true
	pad.started.connect(start.bind(id))
	pad.changed.connect(adjust.bind(id))
	pad.finished.connect(finish.bind(id))
	pad.cancelled.connect(cancel)

func update_pad(pad,id,enabled):
	var axes=items[id].axes
	var x=axes[0].domain
	var y=axes[1].domain
	pad.increments=Vector2(axes[0].increment(),axes[1].increment())
	pad.show_field(items[id].title,[x[0],x[2],y[0],y[2]],[Vector2(x[1],y[1])],value(axes),enabled)

func refresh():
	var d=host.workspace.desk
	create_button.disabled=not can_create(root)
	box.visible=not items.is_empty()
	var sig=str([root,items])
	if signature!=sig:
		signature=sig
		d.schedule()
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
		widgets.clear()
		all_keys=d.button(box,L10n.pair("Записать все XY","Key all XY"),L10n.pair("Записать обе оси всех XY в текущем кадре","Key both axes of every XY at this frame"),record.bind(""))
		for id in items:build_row(id)
	var c=host.clips
	var timeline=c.is_visible_in_tree()
	all_keys.visible=timeline and items.size()>1
	all_keys.disabled=not c.channels.clip() or drag.size()>0
	for id in items:
		var w=widgets[id]
		var enabled=editable(id)
		var pinned=d.field_pinned(root,id)
		w.pin.set_pressed_no_signal(pinned)
		w.pin.modulate=d.MINT if pinned else Color.WHITE
		w.pin.tooltip_text=L10n.pair("Открепить XY","Unpin XY") if pinned else L10n.pair("Закрепить XY на холсте","Pin XY on canvas")
		w.key.text=L10n.pair("Ключ XY","Key XY") if timeline else L10n.pair("В клип","Animate")
		w.key.tooltip_text=L10n.pair("Записать обе оси в текущем кадре","Key both axes at the current frame") if timeline else L10n.pair("Открыть клипы и выбрать дорожку X","Open clips and select the X channel")
		w.key.disabled=not enabled or not drag.is_empty()
		all_keys.disabled=all_keys.disabled or not enabled
		for i in 2:
			var n=items[id].axes[i]
			var control=w.numbers[i]
			ParameterSlider.limits(control,n.domain[0],n.domain[2],n.increment())
			control.editable=enabled
			if not control.get_line_edit().has_focus():control.set_value_no_signal(n.value)
			control.tooltip_text=n.parameter_title+" · "+d.scale_tip(n)
		update_pad(w.pad,id,enabled)

func build_row(id):
	var d=host.workspace.desk
	var header=HBoxContainer.new()
	box.add_child(header)
	var label=d.label(header,items[id].title)
	label.tooltip_text=label.text
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.modulate=d.MINT
	var pin=d.button(header,"","",d.toggle_field.bind(id))
	pin.icon=host.workspace.icon("Pin")
	pin.toggle_mode=true
	var more=MenuButton.new()
	header.add_child(more)
	more.text="⋯"
	var popup=more.get_popup()
	popup.add_check_item(L10n.pair("Показать оба ползунка","Show both sliders"))
	popup.add_item(L10n.pair("Править ключи X","Edit X keys"))
	popup.add_item(L10n.pair("Править ключи Y","Edit Y keys"))
	popup.add_item(L10n.pair("В нейтраль","Reset to rest"))
	popup.add_item(L10n.pair("Снять ключ XY в кадре","Remove XY key at frame"))
	popup.add_item(L10n.pair("Разъединить · оставить ползунки","Unpair and keep sliders"))
	popup.add_item(L10n.pair("Поправка угла XY…","XY corner correction…"))
	popup.add_item(L10n.pair("Поле поз XY в клипе…","Clip XY pose field…"))
	more.about_to_popup.connect(func():
		if not items.has(id):return
		popup.set_item_checked(0,expanded.has(id))
		popup.set_item_disabled(1,not can_create(root))
		popup.set_item_disabled(2,not can_create(root))
		popup.set_item_disabled(3,not editable(id))
		popup.set_item_disabled(4,not host.clips.is_visible_in_tree() or not editable(id))
		popup.set_item_disabled(5,not can_create(root))
		popup.set_item_disabled(6,not can_create(root))
		popup.set_item_disabled(7,not can_create(root)))
	popup.index_pressed.connect(command.bind(id))
	var body=HBoxContainer.new()
	box.add_child(body)
	body.add_theme_constant_override("separation",roundi(6*d.scale))
	var pad=Pin.new()
	pad.embed(d.scale)
	connect_pad(pad,id)
	body.add_child(pad)
	var column=VBoxContainer.new()
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(column)
	var numbers=[]
	for i in 2:
		var spin=SpinBox.new()
		spin.prefix="XY"[i]
		spin.get_line_edit().expand_to_text_length=false
		spin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(numeric.bind(id,i))
		column.add_child(spin)
		numbers.append(spin)
	var key=d.button(column,"","",record.bind(id))
	key.icon=host.workspace.icon("Key")
	key.clip_text=true
	widgets[id]={"pad":pad,"pin":pin,"numbers":numbers,"key":key,"menu":popup}
	box.add_child(HSeparator.new())

func command(index,id):
	if not items.has(id):return
	var d=host.workspace.desk
	var axes=items[id].axes
	match index:
		0:
			if expanded.has(id):expanded.erase(id)
			else:expanded[id]=true
			d.schedule()
		1,2:
			var n=axes[index-1]
			if d.shared_targets(n).is_empty():d.shared_command(1,n)
			else:d.shared_edit(n)
		3:set_point(Vector2(axes[0].domain[1],axes[1].domain[1]),id)
		4:record(id,true)
		5:unlink(id)
		6:
			if not can_create(root):return
			if absf(Param.fraction(axes[0]))!=1 or absf(Param.fraction(axes[1]))!=1:
				host.workspace.layers.status.text=L10n.pair("Сначала переведите обе оси в угол вне нейтрали.","Set both axes to a non-neutral corner first.")
				return
			d.shared_edit(axes[0])
			var g=host.group_keys
			if g.active:
				g.notice=L10n.pair("Правьте узлы и нажмите «Записать угол XY». Enter запишет обычный ключ X.","Edit points and click Save XY corner. Enter writes a regular X key.") if g.corner() else L10n.pair("Для угла все участники X должны иметь ось Y.","All X members must also have Y to correct the corner.")
				g.refresh()
		7:
			if can_create(root):d.activate("xy")

func record(id,remove=false):
	var c=host.clips
	var d=host.workspace.desk
	if drag or (id!="" and not items.has(id)):return
	if not c.is_visible_in_tree():
		if id!="" and editable(id):
			d.activate("clips")
			c.channels.select_parameter(items[id].axes[0])
			d.dock.make_visible()
		return
	var sources=[]
	for key in items:
		if id!="" and key!=id:continue
		if not editable(key):return
		sources.append_array(items[key].axes)
	c.channels.write_parameters(sources,remove)

func axis_name(n):
	for id in items:
		var i=items[id].axes.find(n)
		if i>=0:return items[id].title+" "+"XY"[i]
	return n.parameter_title
