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

# "end" is the end of the visible line entering the cut, "start" the
# beginning of the line leaving it. The two sides have independent profiles.
var fixed=CheckBox.new()
var pick_source=Button.new()
var pick_mask=Button.new()
var picking=""
var side=OptionButton.new()
var cap=OptionButton.new()
var length_box=SpinBox.new()
var transition=OptionButton.new()
var profiles={}
var profile_stamp=""
var remove_button=Button.new()
var whole_button=Button.new()
var swap_button=Button.new()
var preview_key=null
var preview_regions=[]

func setup_controls(row):
	for picker in [source,mask]:
		picker.fit_to_longest_item=false
		picker.custom_minimum_size.x=142
		picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(picker)
		var b=pick_source if picker==source else pick_mask
		b.text=L10n.pair("↖ Линия","↖ Source") if picker==source else L10n.pair("↖ Маска","↖ Mask")
		b.tooltip_text=L10n.pair("Выбрать на холсте. Esc отменяет.","Pick directly on the canvas. Esc cancels.")
		b.toggle_mode=true
		b.toggled.connect(func(on):begin_pick(picker if on else null))
		row.add_child(b)
	fixed.text=L10n.pair("На линии","Fixed cut")
	fixed.tooltip_text=L10n.pair("Режим без маски. Срез следует за отмеченным участком линии.","Mask-free cut. The boundary follows the painted range on the curve.")
	fixed.toggled.connect(func(on):
		if on:select_fixed()
		else:select_mask())
	row.add_child(fixed)
	var settings=HBoxContainer.new()
	panel.add_child(settings)
	for text in [L10n.pair("До среза","Before cut"),L10n.pair("После среза","After cut")]:side.add_item(text)
	side.item_selected.connect(func(_i):show_profile())
	settings.add_child(side)
	for text in [L10n.pair("Плоский","Butt"),L10n.pair("Круглый","Round"),L10n.pair("Остриё","Taper"),L10n.pair("Прозрачность","Fade"),L10n.pair("Остриё + α","Taper + α")]:cap.add_item(text)
	cap.item_selected.connect(func(_i):set_profile())
	settings.add_child(cap)
	length_box.min_value=0.1
	length_box.max_value=100000.0
	length_box.step=0.1
	length_box.custom_minimum_size.x=120
	length_box.prefix=L10n.pair("Длина","Length")
	length_box.value_changed.connect(func(_v):set_profile())
	settings.add_child(length_box)
	for text in [L10n.pair("Линейно","Linear"),L10n.pair("Плавно","Smooth")]:transition.add_item(text)
	transition.item_selected.connect(func(_i):set_profile())
	settings.add_child(transition)
	var tag=Label.new()
	tag.clip_text=true
	tag.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tag.text=L10n.pair("Маски складываются","Masks combine")
	tag.tooltip_text=L10n.pair("Оставить действует только на выбранную маску. На совпавшей границе определяет конец первая созданная маска.","Keep affects this mask only. At a shared boundary the oldest mask sets the cap.")
	settings.add_child(tag)
	return settings

func show_profile():
	var data=profiles.get("end" if side.selected==0 else "start",{})
	var taper=data.get("cap")=="taper"
	cap.select((4 if taper else 3) if data.get("alpha",false) else (2 if taper else 1 if data.get("cap")=="round" else 0))
	length_box.set_value_no_signal(data.get("length",18.0))
	transition.select(0 if data.get("curve")=="linear" else 1)
	transition.disabled=cap.selected<2
	length_box.editable=cap.selected>=2

func set_profile():
	var key="end" if side.selected==0 else "start"
	profiles[key]={"cap":["butt","round","taper","butt","taper"][cap.selected],"alpha":cap.selected>=3,"length":length_box.value,"curve":"linear" if transition.selected==0 else "smooth"}
	show_profile()
	if linked():
		var data=current_rule().duplicate(true)
		data.merge(profiles,true)
		save(data)

func update_profiles(force=false):
	var r=current_rule()
	var next=str([shape,target,fill,fixed.button_pressed,r.get("id",""),r.get("start"),r.get("end")])
	if not force and profile_stamp==next:return
	profile_stamp=next
	profiles={}
	for key in ["start","end"]:
		if r.has(key):profiles[key]=r[key].duplicate(true)
	show_profile()

func begin_pick(picker):
	cancel()
	brush.set_pressed_no_signal(false)
	if picker:
		picking="source" if picker==source else "mask"
		pick_source.set_pressed_no_signal(picker==source)
		pick_mask.set_pressed_no_signal(picker==mask)
		host.effect_context.effects.overlay.button_pressed=true
	refresh()

func on_canvas(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		cancel()
		refresh()
		return true
	if not e is InputEventMouseButton:return e is InputEventMouse
	if not e.pressed:return true
	if e.button_index==MOUSE_BUTTON_RIGHT:
		cancel()
		refresh()
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT:return false
	var picker=source if picking=="source" else mask
	var best=INF
	var found=-1
	var depth=-INF
	for i in picker.item_count:
		if picker.is_item_disabled(i):continue
		var pair=picker.get_item_metadata(i)
		var node=pair[0]
		var s=pair[1]
		if not is_instance_valid(node) or not node.is_visible_in_tree() or host.workspace.layers.protected(node) or not node.styled_shape(s).ink_visible:continue
		if node.preview_layer!="" and not node.preview_layer in s.layers:continue
		var tr=host.canvas_for(node)*s.matrix
		var path=tr*Patch.posed(node,s,[])
		if path.size()<2:continue
		var distance=INF
		if picker==mask or s.closed and s.fill.a>0:
			if Geometry2D.is_point_in_polygon(e.position,path):distance=12.0
		var radius=maxf(8,s.width*maxf(tr.x.length(),tr.y.length())*0.5+3)
		for j in range(1,path.size()):
			var d=Geometry2D.get_closest_point_to_segment(e.position,path[j-1],path[j]).distance_to(e.position)
			if d<radius:distance=minf(distance,d)
		var z=host.picking.depth(node)
		if is_finite(distance) and (distance<best or distance==best and z>=depth):
			best=distance
			depth=z
			found=i
	if found>=0:
		picker.select(found)
		if picker==source:choose()
		else:select_mask()
	else:hint.text=L10n.pair("Здесь нет подходящего контура. Esc отменяет.","No eligible path here. Esc cancels.")
	return true

func setup(plugin):
	host=plugin
	var row=HBoxContainer.new()
	panel.add_child(row)
	var tools=setup_controls(row)
	source.item_selected.connect(func(_i):choose())
	mask.item_selected.connect(func(_i):select_mask())
	swap_button.text=L10n.pair("⇄ Роли","⇄ Roles")
	swap_button.tooltip_text=L10n.pair("Поменять исходную фигуру и маску местами.","Swap source and mask roles.")
	swap_button.pressed.connect(swap_roles)
	row.add_child(swap_button)
	enabled.text=L10n.t("Включён")
	row.add_child(enabled)
	enabled.toggled.connect(func(on):
		cancel()
		if not linked():return
		var data=current_rule().duplicate(true)
		data.enabled=on
		save(data))
	whole_button.text=L10n.t("Весь штрих")
	whole_button.pressed.connect(all)
	remove_button.text=L10n.t("Снять")
	remove_button.pressed.connect(clear)
	row.add_child(remove_button)
	brush.text=L10n.t("Разметка")
	brush.toggle_mode=true
	row.add_child(brush)
	row.add_child(whole_button)
	band.text=L10n.t("Отсечь заливку")
	row.add_child(band)
	band.toggled.connect(func(on):
		if not valid() or fixed.button_pressed:return
		cancel()
		var data=current_rule().duplicate(true) if linked() else data_for([])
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
	modes.tooltip_text=L10n.t("Бирюзовый — скрывать   ·   Золотой — оставить   ·   ПКМ — стереть")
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
	picking=""
	pick_source.set_pressed_no_signal(false)
	pick_mask.set_pressed_no_signal(false)
	if is_instance_valid(ink) and not ink.patch_preview.is_empty():ink.patch_preview={}
	drag={}
	cursor=Vector2.INF
	host.redraw_atelier()

func stop():
	cancel()
	brush.set_pressed_no_signal(false)

func editing():
	return panel.is_visible_in_tree() and (picking!="" or brush.button_pressed and valid())

func valid():
	if not source_writable() or host.group_keys.active or shape==null or not shape in ink.document.get("shapes",[]) or not shape.ink_visible:return false
	if fixed.button_pressed:return true
	return is_instance_valid(target) and target.is_inside_tree() and (not host.edit_screen.active or not host.workspace.layers.protected(target)) and ink.figure==target.figure and fill and fill in target.document.get("shapes",[]) and fill.ink_visible and (ink!=target or shape.svg_id!=fill.svg_id)

func matches(entry):
	if not shape or entry.rule.source!=shape.svg_id:return false
	if fixed.button_pressed:return entry.rule.get("fixed",false)
	return fill!=null and not entry.rule.get("fixed",false) and entry.mask==target and entry.rule.mask==fill.svg_id

func current_rule():
	if is_instance_valid(ink) and shape:
		for entry in ink.patch_entries(shape):
			if matches(entry):return entry.rule
	return {}

func writable():
	return source_writable() and valid()

func source_writable():
	return is_instance_valid(ink) and ink.is_inside_tree() and ink.owner==EditorInterface.get_edited_scene_root() and ink.figure==host.rig.root and not host.workspace.layers.protected(ink) and panel.is_visible_in_tree() and host.workspace.layers.pose_lock_reason().is_empty()

func linked():
	var r=current_rule()
	return valid() and r.get("count")==shape.curve.point_count and r.get("closed")==shape.closed

func sync(force=false):
	if not panel.is_visible_in_tree():return
	var root=host.rig.root
	var nodes=root.find_children("*","Node2D",true,false) if is_instance_valid(root) else []
	var items=[]
	var sig=str([root,host.chosen,host.picking.roots])
	for n in nodes:
		if not n is Art or n.figure!=root:continue
		if host.edit_screen.active and host.workspace.layers.protected(n):continue
		for s in n.document.get("shapes",[]):
			if not s.curve or not s.ink_visible or s.curve.point_count<2:continue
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
			picker.add_item((L10n.t("Рисунок · ") if picker==source else L10n.t("Заливка · "))+str(n.name)+" / "+(s.contour_name if s.contour_name!="" else s.svg_id))
			picker.set_item_metadata(index,pair)
			picker.set_item_tooltip(index,str(root.get_path_to(n))+" / "+s.svg_id)
			if picker==source and n==host.chosen:
				if chosen<0 or (host.nodes.art==n and host.nodes.active==n.document.shapes.find(s)):chosen=index
			elif picker==source and not host.edit_screen.active and chosen<0 and not n.patch_entries(s).is_empty():chosen=index
	if chosen>=0:source.select(chosen)
	elif host.edit_screen.active:source.select(-1)
	choose()
	if host.edit_screen.active:select_pair()

func pair_options(root,picker):
	var result=[]
	for i in picker.item_count:
		var pair=picker.get_item_metadata(i)
		if (pair[0]==root or root.is_ancestor_of(pair[0])) and pair[1].closed and pair[1].fill.a>0 and pair[0].is_visible_in_tree():result.append(i)
	return result

func select_pair():
	var roots=host.picking.roots.duplicate()
	if roots.size()!=2 or roots.any(func(n):return not is_instance_valid(n)):return
	if roots[0]==host.chosen:roots.reverse()
	var a=pair_options(roots[1],source)
	var b=pair_options(roots[0],mask)
	if a.size()!=1 or b.size()!=1:
		hint.text=L10n.pair("На выделении несколько контуров. Выберите исходный и маску на холсте.","Several eligible paths in selection. Pick source and mask on the canvas.")
		return
	source.select(a[0])
	choose()
	mask.select(b[0])
	select_mask()

func find_pair(picker,node,path):
	for i in picker.item_count:
		var pair=picker.get_item_metadata(i)
		if pair[0]==node and pair[1]==path:return i
	return -1

func swap_roles():
	if not valid() or fixed.button_pressed:return
	var a=find_pair(source,target,fill)
	var b=find_pair(mask,ink,shape)
	if a<0 or b<0:return
	source.select(a)
	choose()
	mask.select(b)
	select_mask()

func choose():
	cancel()
	ink=null
	shape=null
	mask.select(-1)
	fixed.set_pressed_no_signal(false)
	if source.selected>=0:
		var pair=source.get_item_metadata(source.selected)
		ink=pair[0]
		shape=pair[1]
		var current=ink.patch_entries(shape)
		for i in mask.item_count:
			var item=mask.get_item_metadata(i)
			var self_mask=item[0]==ink and item[1].svg_id==shape.svg_id
			mask.set_item_disabled(i,self_mask)
			if self_mask:continue
			if not host.edit_screen.active and mask.selected<0 and current.is_empty():mask.select(i)
			if current and current[0].mask==item[0] and current[0].rule.mask==item[1].svg_id:mask.select(i)
		if current and current[0].rule.get("fixed",false):
			select_fixed()
			return
	select_mask()

func select_fixed():
	cancel()
	fixed.set_pressed_no_signal(true)
	target=null
	fill=null
	update_profiles(true)
	refresh()

func select_mask():
	cancel()
	fixed.set_pressed_no_signal(false)
	target=null
	fill=null
	if mask.selected>=0:
		var pair=mask.get_item_metadata(mask.selected)
		target=pair[0]
		fill=pair[1]
	update_profiles(true)
	refresh()

func refresh():
	var ok=valid()
	var r=current_rule()
	swap_button.disabled=not ok or fixed.button_pressed or not shape.closed or shape.fill.a<=0
	update_profiles()
	pick_mask.disabled=not source_writable() or not shape
	fixed.disabled=pick_mask.disabled
	mask.disabled=pick_mask.disabled or fixed.button_pressed
	band.disabled=not ok or fixed.button_pressed or not shape.closed or shape.fill.a<=0
	band.set_pressed_no_signal(ok and r.get("band",false))
	brush.disabled=not ok or shape.stroke.a<=0 or shape.width<=0
	whole_button.disabled=brush.disabled or fixed.button_pressed
	remove_button.disabled=not source_writable() or r.is_empty()
	if brush.disabled and picking=="":stop()
	enabled.disabled=not linked()
	enabled.set_pressed_no_signal(linked() and r.enabled)
	if picking=="source":hint.text=L10n.pair("Щёлкните по исходному контуру на холсте. Esc отменяет.","Click the source path on the canvas. Esc cancels.")
	elif picking=="mask":hint.text=L10n.pair("Щёлкните по замкнутой заливке. Esc отменяет.","Click a closed fill. Esc cancels.")
	elif not ok:hint.text=L10n.pair("Выберите линию и маску или включите «На линии» для среза без маски.","Pick a source and a mask, or choose Fixed cut to paint directly on the line.")
	elif not r.is_empty() and not linked():hint.text=L10n.pair("Контур изменился. Удалите устаревшую связь и разметьте заново.","The path changed. Remove the stale link and paint again.")
	elif linked() and not r.enabled:hint.text=L10n.t("Эффект выключен. Включите его для просмотра.")
	elif fixed.button_pressed:hint.text=L10n.pair("Срез закреплён на линии. Разметка → ЛКМ скрывает, Shift оставляет, ПКМ стирает разметку.","Fixed cut. Paint with LMB to hide, Shift to keep, RMB to erase marks.")
	elif linked() and ink.clip_warning!="":hint.text=ink.clip_warning
	elif not linked() and shape.closed and shape.fill.a>0 and not fixed.button_pressed:
		hint.text=str(ink.name)+" → "+str(target.name)+" · "+L10n.pair("Красное — предпросмотр удаления. Нажмите «Отсечь заливку» для применения.","Red previews the removed fill. Press Clip fill to apply.")
	elif brush.disabled:hint.text=L10n.t("Для залитой полосы включите «Отсечь заливку». Маска должна пересекать край.")
	elif not ink.is_visible_in_tree() or not target.is_visible_in_tree():hint.text=L10n.t("Один из рисунков скрыт.")
	elif ink.get_index()<target.get_index() and ink.get_parent()==target.get_parent() and ink.z_index==target.z_index:
		hint.text=L10n.t("Заливка рисуется поверх штриха. Для видимых исключений поместите штрих ниже в дереве.")
	else:hint.text=L10n.pair("Срез следует за маской. ЛКМ размечает, Shift оставляет, ПКМ стирает, Esc отменяет.","Cut follows the mask. LMB paints, Shift keeps, RMB erases, Esc cancels.")
	host.redraw_atelier()

func valid_clip():
	for s in [shape,fill]:
		if not s.closed or s.fill.a<=0 or s.compound_owner!="" or not s.compound_curves.is_empty():return false
	var polygon=Patch.posed(ink,shape,[]).duplicate()
	if polygon.size()>1 and polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
	var boundary=Patch.mask_path(ink,shape,target,fill.svg_id)
	if polygon.size()<3 or boundary.size()<3 or Geometry2D.triangulate_polygon(polygon).is_empty():return false
	return Seams.clip_band(polygon,boundary).error==""

func data_for(spans):
	var data=current_rule().duplicate(true)
	data.merge({"source":shape.svg_id,"count":shape.curve.point_count,"closed":shape.closed,"mask":"" if fixed.button_pressed else fill.svg_id,"fixed":fixed.button_pressed,"enabled":true,"band":data.get("band",false),"spans":spans},true)
	data.merge(profiles,true)
	return data

func proposed(data):
	var entries=ink.patch_entries()
	var at=-1
	var max_order=-1
	for i in entries.size():
		var entry=entries[i]
		if not entry.rule.has("order"):
			entry.rule=entry.rule.duplicate()
			entry.rule.order=i
		max_order=maxi(max_order,entry.rule.order)
		if matches(entry):at=i
	if at>=0:entries.remove_at(at)
	if not data.is_empty():
		if not data.has("order"):data.order=max_order+1 if at<0 else at
		# Keep the latest selection in the legacy fields. Evaluation order
		# is persisted separately, unaffected by edits or selecting a row.
		entries.push_front({"rule":data,"mask":target})
	return Patch.properties(entries)

func save(data):
	if not source_writable() or (not data.is_empty() and not valid()):return
	var next=proposed(data)
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Автопатч · штрих"),UndoRedo.MERGE_DISABLE,ink)
	for key in next:
		h.add_do_property(ink,key,next[key])
		h.add_undo_property(ink,key,ink.get(key))
	h.commit_action()
	refresh()

func all():
	cancel()
	if not valid() or fixed.button_pressed:return
	var marks=[]
	ink.contour(shape,marks)
	if marks.is_empty():return
	var spans=[Vector3(0,marks[-1],Patch.HIDE)]
	if linked():
		for s in current_rule().spans:
			if s.z==Patch.KEEP:spans=Patch.paint(spans,s.x,s.y,Patch.KEEP)
	save(data_for(spans))

func clear():
	cancel()
	if source_writable() and current_rule():save({})

func xf():
	return host.canvas_for(ink)*shape.matrix

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if picking!="":return
	if panel.is_visible_in_tree() and valid() and not fixed.button_pressed and not current_rule().get("band",false) and shape.closed and shape.fill.a>0:
		var source_path=Patch.posed(ink,shape,[]).duplicate()
		if source_path.size()>1 and source_path[0]==source_path[-1]:source_path.resize(source_path.size()-1)
		var mask_path=Patch.mask_path(ink,shape,target,fill.svg_id)
		var key=hash([source_path,mask_path])
		if key!=preview_key:
			preview_key=key
			preview_regions=[]
			if source_path.size()>2 and mask_path.size()>2 and Seams.clip_band(source_path,mask_path).error=="":preview_regions=Geometry2D.intersect_polygons(source_path,mask_path)
		var x=xf()
		for item in preview_regions:
			if not Geometry2D.triangulate_polygon(item).is_empty():overlay.draw_colored_polygon(x*item,Color(1.0,0.2,0.18,0.34))
		if source_path.size()>2:
			source_path.append(source_path[0])
			overlay.draw_polyline(x*source_path,Color("55dfff"),1.6,true)
		if mask_path.size()>2:
			mask_path=mask_path.duplicate()
			mask_path.append(mask_path[0])
			overlay.draw_polyline(x*mask_path,Color("f9bb48"),1.6,true)
	if not editing():return
	var marks=[]
	var path=Patch.posed(ink,shape,marks)
	var spans=drag.spans if drag else (current_rule().spans if linked() else [])
	var x=xf()
	var mask_path=PackedVector2Array() if fixed.button_pressed else Patch.mask_path(ink,shape,target,fill.svg_id)
	if host.edit_screen.active and mask_path.size()>2:
		var boundary=x*mask_path
		boundary.append(boundary[0])
		overlay.draw_polyline(boundary,Color("f9bb48",0.8),1.8,true)
	var result=Patch.cut_many(path,marks,[{"rule":{"spans":spans,"fixed":fixed.button_pressed},"edges":Patch.EdgeBins.new(mask_path),"poly":mask_path}],Transform2D.IDENTITY,true)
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
	if picking!="":return on_canvas(e)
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
			ink.patch_preview=proposed(data_for(drag.spans))
		host.redraw_atelier()
		return not drag.is_empty()
	if not e is InputEventMouseButton or e.button_index not in [1,2]:return false
	if e.pressed:
		if drag:
			cancel()
			return true
		var marks=[]
		var pts=xf()*Patch.posed(ink,shape,marks)
		var arc=[0.0]
		for i in range(1,pts.size()):arc.append(arc[-1]+pts[i-1].distance_to(pts[i]))
		var mode=0 if e.button_index==2 or modes.selected==2 else (Patch.KEEP if modes.selected==1 or e.shift_pressed else Patch.HIDE)
		drag={"points":pts,"marks":marks,"arc":arc,"mode":mode,"spans":current_rule().spans if linked() else [],"button":e.button_index}
		last=cursor
		dab(cursor)
		ink.patch_preview=proposed(data_for(drag.spans))
	elif drag and drag.button==e.button_index:
		var spans=drag.spans
		drag={}
		ink.patch_preview={}
		if spans!=(current_rule().spans if linked() else []):save(data_for(spans) if spans or (linked() and current_rule().get("band",false)) else {})
	host.redraw_atelier()
	return true

