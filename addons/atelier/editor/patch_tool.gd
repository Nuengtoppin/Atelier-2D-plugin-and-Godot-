@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Seams=preload("../runtime/seams.gd")
const Patch=preload("../runtime/autopatch.gd")
var host
var panel=VBoxContainer.new()
var source=OptionButton.new()
var mask=OptionButton.new()
var band=CheckBox.new()
var brush=Button.new()
var modes=OptionButton.new()
var size=SpinBox.new()
var enabled=CheckBox.new()
var hint=Label.new()
var ink
var shape
var target
var fill
var signature=""
var cursor=Vector2.INF
var drag={}
var last=Vector2.ZERO

func button(row,label,fn):
	var b=Button.new()
	b.text=label
	row.add_child(b)
	b.pressed.connect(fn)

func setup(plugin):
	host=plugin
	var row=HBoxContainer.new()
	panel.add_child(row)
	for picker in [source,mask]:
		picker.fit_to_longest_item=false
		picker.custom_minimum_size.x=238
		row.add_child(picker)
	source.item_selected.connect(func(_i):choose())
	mask.item_selected.connect(func(_i):select_mask())
	enabled.text=L10n.t("Включён")
	row.add_child(enabled)
	enabled.toggled.connect(func(on):
		cancel()
		if not linked():return
		var data=ink.patch_rule.duplicate(true)
		data.enabled=on
		save(data))
	button(row,L10n.t("Весь штрих"),all)
	button(row,L10n.t("Снять"),clear)
	var tools=HBoxContainer.new()
	panel.add_child(tools)
	brush.text=L10n.t("Разметка")
	brush.toggle_mode=true
	tools.add_child(brush)
	band.text=L10n.t("Отсечь заливку")
	tools.add_child(band)
	band.toggled.connect(func(on):
		if not valid():return
		cancel()
		var data=ink.patch_rule.duplicate(true) if linked() else data_for([])
		if on and host.edit_screen.active and not valid_clip():
			band.set_pressed_no_signal(false)
			hint.text=L10n.pair("Отсечение создаёт отверстие или неверный контур. Измените перекрытие. Исходная заливка сохранена.","Clip creates a hole or invalid contour. Adjust the overlap. Original fill retained.")
			return
		data.band=on
		save(data))
	brush.toggled.connect(func(on):
		cancel()
		if on:
			host.stop_drawing()
			host.keys.stop()
			host.weights.stop()
			host.stop_move()
			host.rig.select(host.rig.OFF)
		refresh())
	for label in [L10n.t("Скрывать внутри"),L10n.t("Оставлять"),L10n.t("Ластик")]:modes.add_item(label)
	tools.add_child(modes)
	var label=Label.new()
	label.text=L10n.t("Радиус")
	tools.add_child(label)
	size.min_value=2
	size.max_value=100
	size.value=12
	size.suffix="px"
	tools.add_child(size)
	size.value_changed.connect(func(_v):host.redraw_atelier())
	var help=Label.new()
	help.text=L10n.t("Бирюзовый — скрывать   ·   Золотой — оставить   ·   ПКМ — стереть")
	tools.add_child(help)
	hint.clip_text=true
	panel.add_child(hint)
	plugin.workspace.add_page(panel,L10n.t("Автопатч"))
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():sync(true)
		else:stop())

func close():
	stop()
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func cancel():
	drag={}
	cursor=Vector2.INF
	host.redraw_atelier()

func stop():
	cancel()
	brush.set_pressed_no_signal(false)

func editing():
	return panel.is_visible_in_tree() and brush.button_pressed and valid()

func valid():
	return not host.group_keys.active and is_instance_valid(ink) and is_instance_valid(target) and ink.is_inside_tree() and not host.workspace.layers.protected(ink) and target.is_inside_tree() and (not host.edit_screen.active or not host.workspace.layers.protected(target)) and ink!=target and ink.figure==target.figure and shape and fill and shape in ink.document.get("shapes",[]) and fill in target.document.get("shapes",[])

func writable():
	return source_writable() and valid()

func source_writable():
	return is_instance_valid(ink) and ink.is_inside_tree() and ink.owner==EditorInterface.get_edited_scene_root() and ink.figure==host.rig.root and not host.workspace.layers.protected(ink) and panel.is_visible_in_tree() and host.workspace.layers.pose_lock_reason().is_empty()

func linked():
	return valid() and ink.patch_mask==target and ink.patch_rule.get("source")==shape.svg_id and ink.patch_rule.get("mask")==fill.svg_id and ink.patch_rule.count==shape.curve.point_count and ink.patch_rule.closed==shape.closed

func sync(force=false):
	if not panel.is_visible_in_tree():return
	var root=host.rig.root
	var nodes=root.find_children("*","Node2D",true,false) if is_instance_valid(root) else []
	var items=[]
	var sig=str([root,host.chosen])
	for n in nodes:
		if not n is Art or n.figure!=root:continue
		if host.edit_screen.active and host.workspace.layers.protected(n):continue
		for s in n.document.get("shapes",[]):
			if not s.curve or s.curve.point_count<2:continue
			items.append([n,s])
			sig+=str([n,s,s.curve.point_count,s.closed,s.stroke.a,s.fill.a,s.width])
	if not force and sig==signature:
		refresh()
		return
	signature=sig
	stop()
	source.clear()
	mask.clear()
	var chosen=-1
	for pair in items:
		var n=pair[0]
		var s=pair[1]
		for picker in [source,mask]:
			if picker==source and (s.stroke.a<=0 or s.width<=0) and (not s.closed or s.fill.a<=0):continue
			if picker==mask and (not s.closed or s.fill.a<=0):continue
			var index=picker.item_count
			picker.add_item((L10n.t("Рисунок · ") if picker==source else L10n.t("Заливка · "))+str(n.name)+" / "+s.svg_id)
			picker.set_item_metadata(index,pair)
			picker.set_item_tooltip(index,str(root.get_path_to(n))+" / "+s.svg_id)
			if picker==source and (n==host.chosen or (not host.edit_screen.active and chosen<0 and not n.patch_rule.is_empty())):chosen=index
	if chosen>=0:source.select(chosen)
	elif host.edit_screen.active:source.select(-1)
	choose()

func choose():
	cancel()
	ink=null
	shape=null
	mask.select(-1)
	if source.selected>=0:
		var pair=source.get_item_metadata(source.selected)
		ink=pair[0]
		shape=pair[1]
		for i in mask.item_count:
			var item=mask.get_item_metadata(i)
			mask.set_item_disabled(i,item[0]==ink)
			if item[0]==ink:continue
			if not host.edit_screen.active and mask.selected<0 and ink.patch_rule.is_empty():mask.select(i)
			if ink.patch_mask==item[0] and ink.patch_rule.get("mask")==item[1].svg_id:
				mask.select(i)
	select_mask()

func select_mask():
	cancel()
	target=null
	fill=null
	if mask.selected>=0:
		var pair=mask.get_item_metadata(mask.selected)
		target=pair[0]
		fill=pair[1]
	refresh()

func refresh():
	band.disabled=not valid() or not shape.closed or shape.fill.a<=0
	band.set_pressed_no_signal(linked() and ink.patch_rule.get("band",false))
	brush.disabled=not valid() or shape.stroke.a<=0 or shape.width<=0
	if brush.disabled:stop()
	enabled.disabled=not linked()
	enabled.set_pressed_no_signal(linked() and ink.patch_rule.enabled)
	if not valid():hint.text=L10n.t("Выберите штрих и закрытую заливку на разных рисунках одной Figure.")
	elif linked() and ink.clip_warning!="":hint.text=ink.clip_warning
	elif brush.disabled:hint.text=L10n.t("Для залитой полосы включите «Отсечь заливку». Маска должна пересекать край.")
	elif not linked() and not ink.patch_rule.is_empty():hint.text=L10n.t("У рисунка есть другая привязка. Первый мазок заменит её. Ctrl+Z вернёт прежнюю.")
	elif not ink.is_visible_in_tree() or not target.is_visible_in_tree():hint.text=L10n.t("Один из рисунков скрыт.")
	elif ink.get_index()<target.get_index() and ink.get_parent()==target.get_parent() and ink.z_index==target.z_index:
		hint.text=L10n.t("Заливка рисуется поверх штриха. Для видимых исключений поместите штрих ниже в дереве.")
	elif linked() and not ink.patch_rule.enabled:hint.text=L10n.t("Эффект выключен. Включите его для просмотра.")
	else:hint.text=L10n.t("Ведите ЛКМ по штриху. Shift — оставить. Esc — отменить. Выключите разметку для чистого просмотра.")
	host.redraw_atelier()

func valid_clip():
	for s in [shape,fill]:
		if not s.closed or s.fill.a<=0 or s.compound_owner!="" or not s.compound_curves.is_empty():return false
	var polygon=ink.contour(shape).duplicate()
	if polygon.size()>1 and polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
	var boundary=Patch.mask_path(ink,shape,target,fill.svg_id)
	if polygon.size()<3 or boundary.size()<3 or Geometry2D.triangulate_polygon(polygon).is_empty():return false
	return Seams.clip_band(polygon,boundary).error==""

func data_for(spans):
	return {"source":shape.svg_id,"count":shape.curve.point_count,"closed":shape.closed,"mask":fill.svg_id,"enabled":true,"band":linked() and ink.patch_rule.get("band",false),"spans":spans}

func save(data):
	if not source_writable() or (not data.is_empty() and not valid()):return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Автопатч · штрих"),UndoRedo.MERGE_DISABLE,ink)
	h.add_do_property(ink,"patch_mask",null if data.is_empty() else target)
	h.add_do_property(ink,"patch_rule",data)
	h.add_undo_property(ink,"patch_mask",ink.patch_mask)
	h.add_undo_property(ink,"patch_rule",ink.patch_rule)
	h.commit_action()
	refresh()

func all():
	cancel()
	if not valid():return
	var marks=[]
	ink.contour(shape,marks)
	if marks.is_empty():return
	var spans=[Vector3(0,marks[-1],Patch.HIDE)]
	if linked():
		for s in ink.patch_rule.spans:
			if s.z==Patch.KEEP:spans=Patch.paint(spans,s.x,s.y,Patch.KEEP)
	save(data_for(spans))

func clear():
	cancel()
	if source_writable() and not ink.patch_rule.is_empty():save({})

func xf():
	return host.canvas_for(ink)*shape.matrix

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if not editing():return
	var marks=[]
	var path=ink.contour(shape,marks)
	var spans=drag.spans if drag else (ink.patch_rule.spans if linked() else [])
	var x=xf()
	var mask_path=Patch.mask_path(ink,shape,target,fill.svg_id)
	if host.edit_screen.active and mask_path.size()>2:
		var boundary=x*mask_path
		boundary.append(boundary[0])
		overlay.draw_polyline(boundary,Color("f9bb48",0.8),1.8,true)
	var result=Patch.cut(path,marks,spans,mask_path)
	for pair in result.pieces:
		var color=Color("f9bb48") if pair[2]==Patch.KEEP else (Color("32e6cd") if pair[2]==Patch.HIDE else Color("adbfdf"))
		overlay.draw_line(x*pair[0],x*pair[1],color,4 if pair[3] else 2,true)
	if cursor.is_finite():overlay.draw_arc(cursor,size.value,0,TAU,48,Color.WHITE,1.5,true)

func dab(p):
	var pts=drag.points
	var arc=drag.arc
	var best=maxf(7,size.value)
	var center=-1.0
	for i in range(1,pts.size()):
		var q=Geometry2D.get_closest_point_to_segment(p,pts[i-1],pts[i])
		var distance=q.distance_to(p)
		if distance>=best:continue
		best=distance
		center=arc[i-1]+q.distance_to(pts[i-1])
	if center<0:return
	# Follow one connected arc. A narrow stroke's opposite side stays untouched.
	var centers=[center]
	if shape.closed:centers.append_array([center-arc[-1],center+arc[-1]])
	for c in centers:
		for i in range(1,pts.size()):
			var lo=maxf(arc[i-1],c-size.value)
			var hi=minf(arc[i],c+size.value)
			if hi<=lo:continue
			var a=remap(lo,arc[i-1],arc[i],drag.marks[i-1],drag.marks[i])
			var b=remap(hi,arc[i-1],arc[i],drag.marks[i-1],drag.marks[i])
			drag.spans=Patch.paint(drag.spans,a,b,drag.mode)

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if not writable():
		cancel()
		return false
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE:
			if drag:cancel()
			else:stop()
			return true
		if e.ctrl_pressed:cancel()
	if not e is InputEventMouse:return false
	cursor=e.position
	if e is InputEventMouseMotion:
		if drag and host.edit_screen.active and not e.button_mask & (1 << (drag.button-1)):
			cancel()
			return true
		if drag:
			var count=maxi(1,ceili(last.distance_to(cursor)/size.value))
			for j in count:dab(last.lerp(cursor,float(j+1)/count))
			last=cursor
		host.redraw_atelier()
		return not drag.is_empty()
	if not e is InputEventMouseButton or e.button_index not in [1,2]:return false
	if e.pressed:
		if drag:
			cancel()
			return true
		var marks=[]
		var pts=xf()*ink.contour(shape,marks)
		var arc=[0.0]
		for i in range(1,pts.size()):arc.append(arc[-1]+pts[i-1].distance_to(pts[i]))
		var mode=0 if e.button_index==2 or modes.selected==2 else (Patch.KEEP if modes.selected==1 or e.shift_pressed else Patch.HIDE)
		drag={"points":pts,"marks":marks,"arc":arc,"mode":mode,"spans":ink.patch_rule.spans if linked() else [],"button":e.button_index}
		last=cursor
		dab(cursor)
	elif drag and drag.button==e.button_index:
		var spans=drag.spans
		drag={}
		if spans!=(ink.patch_rule.spans if linked() else []):save(data_for(spans) if spans or (linked() and ink.patch_rule.get("band",false)) else {})
	host.redraw_atelier()
	return true

