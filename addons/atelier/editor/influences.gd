@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const FX=preload("../runtime/effects.gd")
const PointLinks=preload("point_links.gd")
var soft=preload("soft_tool.gd").new()
var heat=preload('line_brush.gd').new()
var host
var member:Node
var member_roots=[]
var member_paths=[]
var panel=VBoxContainer.new()
var shapes=OptionButton.new()
var guide=OptionButton.new()
var mode=OptionButton.new()
var row=OptionButton.new()
var earlier: Button
var later: Button
var assign_button: Button
var detach_button: Button
var apply_button: Button
var blend=OptionButton.new()
var priority=SpinBox.new()
var strength=SpinBox.new()
var radius=SpinBox.new()
var lo=SpinBox.new()
var hi=SpinBox.new()
var travel=HSlider.new()
var travel_label=Label.new()
var enabled=CheckBox.new()
var edit=Button.new()
var hint=Label.new()
var trace=Label.new()
var index=0
var art
var shape
var token=""
var scrub=false
var dragging=false
var initial=0.0
var scrub_art
var last_preview=0.0
# Updated from the emitted stroke during draw, never the guide alone.
var travel_probe={}
var live_frame=0
var signature=""
var pair_bar=HBoxContainer.new()
var paired=CheckBox.new()
var source_mobility=SpinBox.new()
var target_mobility=SpinBox.new()

func line():
	var box=HBoxContainer.new()
	panel.add_child(box)
	return box

func btn(box,name,cb) -> Button:
	var b=Button.new()
	b.text=name
	b.pressed.connect(cb)
	box.add_child(b)
	return b

func pick(box,picker,width):
	picker.fit_to_longest_item=false
	picker.custom_minimum_size.x=width
	box.add_child(picker)

func spin(box,s,label,maxval,value):
	var l=Label.new()
	l.text=label
	box.add_child(l)
	s.max_value=maxval
	s.value=value
	s.custom_minimum_size.x=70
	box.add_child(s)

func setup(plugin):
	host=plugin
	var a=line()
	pick(a,shapes,155)
	shapes.item_selected.connect(_choose_shape)
	edit.text=L10n.t("Точки")
	edit.toggle_mode=true
	a.add_child(edit)
	edit.toggled.connect(func(on):
		if not on:
			heat.stop(self)
			soft.stop()
		if on:
			host.stop_drawing()
			host.stop_move()
			host.keys.stop()
			host.weights.stop()
			host.patch_tool.stop()
			host.rig.select(host.rig.OFF)
		host.redraw_atelier())
	pick(a,guide,190)
	pick(a,mode,171)
	for item in [L10n.t("Ближайшая точка"),L10n.t("По ходу"),L10n.t("Выпуклая форма"),L10n.t("Узел → узел"),L10n.t("Свободная зона")]:mode.add_item(item)
	mode.add_item(L10n.t("Внутри треугольника"))
	assign_button = btn(a, L10n.t("Назначить шов"), bind_slide)
	detach_button = btn(a,L10n.t("Снять шов"),detach)
	var b=line()
	spin(b,lo,L10n.t("От %"),100,0)
	spin(b,hi,L10n.t("До %"),100,100)
	spin(b,radius,L10n.t("Соседи"),40,1)
	travel_label.text=L10n.t("Ход")
	b.add_child(travel_label)
	travel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	travel.step=0.1
	b.add_child(travel)
	travel.drag_started.connect(func():
		if writable() and channel_owner("slide")=="":begin_scrub())
	travel.value_changed.connect(move_slide)
	travel.drag_ended.connect(func(_changed):finish())
	var c=line()
	pick(c,row,158)
	row.item_selected.connect(func(_i):select_row())
	earlier = btn(c, "↑", func(): reorder(-1))
	later = btn(c, "↓", func(): reorder(1))
	enabled.text=L10n.t("Вкл")
	c.add_child(enabled)
	pick(c,blend,119)
	blend.add_item(L10n.t("Добавить"))
	blend.add_item(L10n.t("Смешать"))
	spin(c,priority,L10n.t("Приоритет"),100,0)
	spin(c,strength,L10n.t("Сила %"),100,100)
	apply_button = btn(c, L10n.t("Применить"), apply)
	panel.add_child(pair_bar)
	paired.text=L10n.t("Парная зона (эксп.)")
	paired.tooltip_text=L10n.t("Внутри свободно, снаружи источник и опора делят поправку. Поддержана одна пара на Figure, простая выпуклая опора; без Warp, soft, поверхности, стыков и целевой сетки.")
	pair_bar.add_child(paired)
	spin(pair_bar,source_mobility,L10n.t("Податл. ист. %"),100,100)
	spin(pair_bar,target_mobility,L10n.t("Опоры %"),100,100)
	for control in [source_mobility,target_mobility]:
		control.tooltip_text=L10n.t("Относительная податливость, 0 — удерживать; общая сила задаёт долю полной поправки.")
	pair_bar.hide()
	heat.setup(self)
	soft.setup(self)
	for label2 in [trace,hint]:
		label2.clip_text=true
		panel.add_child(label2)
	plugin.workspace.add_page(panel,L10n.t("Влияния"))
	panel.visibility_changed.connect(func():
		if panel.is_visible_in_tree():sync(true)
		else:stop())

func stop():
	soft.stop()
	heat.stop(self)
	dragging=false
	if scrub:cancel_scrub()
	edit.set_pressed_no_signal(false)
	host.redraw_atelier()

func close():
	stop()
	host.workspace.pages.remove_child(panel)
	panel.queue_free()

func ready():
	return not host.group_keys.active and is_instance_valid(art) and art.is_inside_tree() and not host.workspace.layers.protected(art) and is_instance_valid(shape) and shape.curve and index<shape.curve.point_count

# Explicit member from Effects stays editable only inside its original
# selection. Never silently choose the first Art in a selected Figure.
func inspect_member(n):
	member=n
	member_roots=host.picking.roots.duplicate()
	member_paths=host.picking.path_targets.duplicate()
	return target_art()==n

func target_art():
	if is_instance_valid(member) and host.edit_screen.active and member.is_inside_tree() and member.figure==host.rig.root:
		if host.picking.roots==member_roots and host.picking.path_targets==member_paths and member_roots.any(func(n):return is_instance_valid(n) and (n==member or n.is_ancestor_of(member))):
			return member
	member=null
	member_roots.clear()
	member_paths.clear()
	return host.chosen if host.chosen is Art and is_instance_valid(host.rig.root) else null

func writable():
	return ready() and panel.is_visible_in_tree() and art==target_art() and host.workspace.layers.pose_lock_reason().is_empty() and art.document.get("shapes",[]).has(shape)

func editing():
	return writable() and edit.button_pressed

func sync(force=false):
	if not panel.is_visible_in_tree():return
	var next=target_art()
	var items=[]
	var active=""
	if is_instance_valid(next) and host.nodes.art==next and host.nodes.active>=0 and host.nodes.active<next.document.shapes.size():
		active=next.document.shapes[host.nodes.active].svg_id
	var explicit: bool = host.edit_screen.active and host.picking.path_intent()
	var guide_path = {}
	if explicit:
		var selected: Array = host.picking.selected_paths()
		var exact: bool = selected.size() == host.picking.path_targets.size()
		if exact and selected.size() == 2 and selected[0].art == next and selected[1].art != next:
			guide_path = selected[1]
		active = selected[0].id if exact and (selected.size() == 1 or not guide_path.is_empty()) and selected[0].art == next else ""
	var sig = str([next, active, explicit, guide_path.get("art"), guide_path.get("id")])
	if next:
		for node in host.rig.root.find_children("*","Node2D",true,false):
			if not node is Art or node.figure!=next.figure:continue
			if host.edit_screen.active and host.workspace.layers.protected(node):continue
			for s in node.document.get("shapes",[]):
				if not s.curve or s.curve.point_count<2:continue
				if host.edit_screen.active and node!=next:
					if not PointLinks.visible_path(node,s):continue
					if guide_path and (node!=guide_path.art or s!=guide_path.shape):continue
				sig+=str([node,s,s.curve.point_count,s.contour_name])
				items.append([node,s])
	if not force and sig==signature:
		refresh()
		return
	stop()
	signature=sig
	art=next
	shapes.clear()
	guide.clear()
	for pair in items:
		var list=shapes if pair[0]==art else guide
		var label=pair[1].contour_name if pair[1].contour_name!="" else str(pair[1].svg_id)
		list.add_item((L10n.t("Контур · ") if list==shapes else str(pair[0].name)+" / ")+label)
		list.set_item_metadata(list.item_count-1,pair)
		list.set_item_tooltip(list.item_count-1,str(host.rig.root.get_path_to(pair[0]))+" / "+pair[1].svg_id)
		if list==shapes and (active if active!="" else art.effects.get("slide",{}).get("source"))==pair[1].svg_id:shapes.select(shapes.item_count-1)
	if host.edit_screen.active:guide.select(0 if guide_path and guide.item_count==1 else -1)
	if explicit and (active == "" or shapes.selected < 0 or shapes.get_item_metadata(shapes.selected)[1].svg_id != active):
		shapes.select(-1)
	select_shape()
	if ready():edit.button_pressed=true

# Commit only an explicit user choice back to the existing selection.
# Rebuilding the list or inspecting a member of a group is passive.
func _choose_shape(i: int):
	if host.edit_screen.active and host.picking.path_intent():
		var pair = shapes.get_item_metadata(i)
		if not host.picking.select_path_targets([{"art": pair[0], "id": pair[1].svg_id}]):
			sync(true)
			hint.text = L10n.pair("Проверьте доступность контура.", "Check path access.")
			return
	var was_empty: bool = shape == null
	select_shape()
	if was_empty and ready():
		edit.button_pressed = true
	if host.edit_screen.active:
		host.edit_screen.refresh()


func select_shape():
	soft.stop()
	heat.stop(self)
	shape=shapes.get_item_metadata(shapes.selected)[1] if shapes.selected>=0 else null
	index=0
	token=""
	if has_slide():index=clampi(art.effects.slide.index,0,shape.curve.point_count-1)
	refresh()

# Compatible with named group property tracks; keep this dock a view of the
# same canonical parameter. Legacy standalone scenes still read their slider.
func channel_owners(kind):
	if not is_instance_valid(art):return []
	var ids=art.parameters.keys().filter(func(id):return art.parameters[id].get("channels",{}).has(kind))
	ids.sort()
	return ids

func channel_owner(kind):
	var ids=channel_owners(kind)
	for id in ids:
		if id==Art.Param.MANUAL or is_instance_valid(art.sources.get(str(id))):return str(id)
	return str(ids[0]) if not ids.is_empty() else ""

func param_name(id):
	return art.parameter_name(id) if art.has_method("parameter_name") else str(art.parameters[id].get("title",id))

func channel_notice(kind):
	var id=channel_owner(kind)
	if id=="":return ""
	var msg=L10n.t("Параметр «%s»")%param_name(id)
	if id!=Art.Param.MANUAL and not is_instance_valid(art.sources.get(id)):msg+=L10n.t(" (источник потерян)")
	if channel_owners(kind).size()>1:msg+=L10n.t(" · конфликт нескольких назначений")
	return msg

func focus_travel():
	if not writable() or not has_slide() or art.effects.slide.mode not in [1,2]:return
	index=art.effects.slide.index
	if index<0 or index>=shape.curve.point_count:return
	host.effect_context.effects.overlay.button_pressed=true
	heat.stop(self)
	soft.stop()
	edit.button_pressed=true
	token=FX.SEAM
	refresh()
	inspect()
	if travel.editable:
		travel.grab_focus()
		if art.effects.slide.mode==1 and art.effects.slide.enabled and not FX.solve(art,shape,index).blocked:
			hint.text=L10n.pair("Ход · тяните отмеченный узел по направляющей или двигайте ползунок. Готово — выход.","Travel · drag the marked node along the guide or use the slider. Done exits.")

func travel_value():
	if not is_instance_valid(art):return 0.0
	if art.has_method("parameter_value"):
		art.refresh_values()
		return art.parameter_value("slide",art.slide_position)
	return art.slide_position

func has_slide():
	return ready() and art.effects.get("slide",{}).get("source")==shape.svg_id

func refresh():
	soft.refresh(self)
	heat.refresh(self)
	row.clear()
	edit.disabled=not ready()
	var lock_reason = travel_lock_reason(art)
	assign_button.disabled = edit.disabled or lock_reason!=""
	assign_button.tooltip_text = lock_reason
	detach_button.disabled = not has_slide() or lock_reason!=""
	detach_button.tooltip_text = lock_reason
	guide.disabled = guide.item_count == 0
	guide.tooltip_text = ""
	if guide.selected < 0:
		guide.text = L10n.pair("Нет пути", "No guide") if guide.disabled else L10n.pair("Выберите путь", "Choose guide")
	if shapes.selected < 0:
		shapes.text = L10n.pair("Выберите контур", "Choose path")
	travel_label.text=L10n.t("Ход")
	travel.editable=false
	pair_bar.hide()
	if not ready():
		hint.text=L10n.t("Выберите в дереве векторный рисунок. Для шва нужен второй рисунок в той же Figure.")
		_rule_availability()
		if shapes.item_count > 0 and shapes.selected < 0:
			hint.text = L10n.pair("Укажите один контур сверху.", "Choose one path in the toolbar.")
		trace.text=""
		return
	var order=FX.ids(art,shape)
	for i in order.size():
		var id=order[i]
		row.add_item(str(i+1)+" · "+param_name(id))
		row.set_item_metadata(i,id)
		if token==id:row.select(i)
	if has_slide():
		var r=art.effects.slide
		if host.edit_screen.active:
			# Apply edits the existing assignment and cannot replace its B.
			guide.disabled=true
			guide.select(-1)
			guide.text=L10n.pair("B недоступна","B unavailable")
			guide.tooltip_text=L10n.pair("Чтобы выбрать другую B, снимите шов в Воздействиях.","To change B, remove this seam in Effects first.")
		for i in guide.item_count:
			var pair=guide.get_item_metadata(i)
			if pair[0]==art.slide_guide and pair[1].svg_id==r.guide:guide.select(i)
		mode.select(r.mode)
		lo.value=r.lo
		hi.value=r.hi
		radius.value=r.radius
		var current=travel_value()
		var owner_id=channel_owner("slide")
		if owner_id!="":travel_label.text=L10n.t("Ход")+" · "+param_name(owner_id).left(20)
		travel.editable=r.mode in [1,2] and owner_id==""
		travel.tooltip_text=channel_notice("slide")+L10n.t(" · Измените в панели Параметры.") if owner_id!="" else L10n.t("Положение узла вдоль направляющей.")
		travel.set_value_no_signal(current)
		row.add_item(L10n.t("Шов · №")+str(r.index+1))
		row.set_item_metadata(row.item_count-1,FX.SEAM)
		if token==FX.SEAM or token=="":row.select(row.item_count-1)
	select_row()

# Assignment and property edits share the selected row. Re-evaluate on
# bind, undo, and tool changes even when the editor selection stays put.
func sync_action_buttons():
	if not host.edit_screen.active:
		return
	var part: int = host.workspace.desk.fx_mode
	var assigned: bool = part == 1 and has_slide()
	assign_button.visible = not assigned
	apply_button.visible = part == 0 or (assigned and token == FX.SEAM)
	if part == 1:
		priority.get_parent().visible = assigned and token == FX.SEAM


func _rule_availability():
	sync_action_buttons()
	var empty: bool = row.selected < 0
	row.disabled = empty
	if empty:
		row.text = L10n.pair("Нет влияний", "No influences")
	var ordered: int = row.item_count - (1 if has_slide() else 0)
	earlier.disabled = row.selected <= 0 or row.selected >= ordered
	later.disabled = empty or row.selected >= ordered - 1
	apply_button.disabled = empty
	enabled.disabled = empty
	priority.editable = not empty
	strength.editable = not empty
	blend.disabled = empty or token == FX.SEAM


func select_row():
	token=row.get_item_metadata(row.selected) if row.selected>=0 else ""
	_rule_availability()
	pair_bar.visible=token==FX.SEAM and has_slide() and art.effects.slide.mode==FX.ZONE
	if pair_bar.visible:
		paired.set_pressed_no_signal(art.effects.slide.get("paired",false))
		source_mobility.set_value_no_signal(art.effects.slide.get("source_mobility",100.0))
		target_mobility.set_value_no_signal(art.effects.slide.get("target_mobility",100.0))
	if token!="":
		var r=FX.settings(art,shape,token)
		priority.value=r.priority
		strength.value=r.strength
		enabled.button_pressed=r.enabled
		blend.select(int(r.get("mix",false)))
	inspect()

func preview_parameter_values():
	if not panel.is_visible_in_tree() or not ready():return
	if has_slide() and channel_owner("slide")!="":travel.set_value_no_signal(travel_value())
	inspect()

func _idle_hint() -> String:
	if host.edit_screen.active:
		match host.workspace.desk.fx_mode:
			0:
				if row.disabled:
					return L10n.pair("У контура нет назначений.", "This path has no influences.")
				return L10n.pair("Выберите влияние и нажмите «Применить».", "Choose an influence and click Apply.")
			1:
				if has_slide():
					return L10n.pair("«Ещё» — сила, приоритет и пределы шва. «Применить» сохраняет настройки.", "More opens strength, priority and seam limits. Apply saves the settings.")
				return L10n.pair("Выберите узел и направляющую. Нажмите «Назначить шов».", "Pick a node and guide, then click Assign seam.")
			2:
				if heat.level.whole.button_pressed:
					return heat.level.whole.tooltip_text
				return L10n.pair("Выберите канал и включите кисть.", "Choose a channel and enable the brush.")
			3:
				if soft.level.whole.button_pressed:
					return soft.level.slider.tooltip_text
				return L10n.pair("«Весь контур» — одна температура. «Кисть» — местная правка.", "Whole path sets a single temperature. Brush edits local values.")
	return L10n.t("ЛКМ — выбрать узел. «Назначить шов» сохраняет точку, путь и пределы. «Применить» — настройки влияния.")


func inspect():
	host.workspace.desk.schedule()
	host.effect_context.schedule()
	if not ready():return
	art.refresh_values()
	var info=FX.solve(art,shape,index)
	var p=shape.curve.get_point_position(index)
	var base=art.base_anchors(shape)[index]
	var text=L10n.t("№%d · Основа %s  →  Сетка %s") % [index+1,p.snapped(Vector2.ONE),(base-p).snapped(Vector2.ONE)]
	for item in info.trace:
		text+="  →  "+item[0]+" "+(L10n.t("уступил") if item[2] else str(item[1].snapped(Vector2(0.1,0.1))))
	text+=L10n.t("  →  Итог ")+str((base+info.delta[index]).snapped(Vector2(0.1,0.1)))
	var m=FX.Heat.get_map(art,shape,heat.channel)
	if heat.channel=="bones" and m and m.channels.has(heat.bone_id):
		m=m.duplicate()
		m.weights=m.channels[heat.bone_id]
	if not m.is_empty():
		text+=L10n.t("  ·  Линия %d%%") % roundi(100*FX.Heat.weight(m,index,heat.anchor(self)))
	trace.text=text
	trace.tooltip_text=text
	hint.text = info.warning if not info.warning.is_empty() else _idle_hint()
	if soft.grab.button_pressed:
		hint.text=L10n.t("Тяните линию ЛКМ и отпускайте. Жёлтый — шов, белый — крепление. Esc при захвате — сброс.")
	elif heat.button.button_pressed:
		hint.text=L10n.t("ЛКМ — кисть · ПКМ — охладить · Shift — сгладить · белый — крепление · жёлтый — шов")
		if heat.channel=="physics":hint.text=L10n.t("Синий — плотнее · оранжевый — мягче · ")+L10n.t("включите «Мягкий контур», чтобы потянуть.")
		elif heat.channel=="warp":hint.text=L10n.t("Синий — исходное положение · оранжевый — вся деформация Warp. ПКМ уменьшает влияние.")
		elif heat.channel=="bones":hint.text=L10n.t("ЛКМ усиливает выбранную кость, ПКМ ослабляет. Белое крепление возвращает влияние сетки.")
		elif not has_slide():
			var pair=FX.contact_plan(art) if FX.has_contact(art) else {}
			if pair.get("target")==art and pair.get("target_id")==shape.svg_id:hint.text=L10n.t("Опора парной зоны: карта ограничивает податливость исходных узлов. Без карты все узлы доступны.")
			else:hint.text=L10n.t("Карту можно покрасить заранее. Назначьте точечный шов, чтобы увидеть движение.")
		elif not art.effects.slide.enabled:hint.text=L10n.t("Шов отключён. Включите его, чтобы увидеть влияние.")
		elif info.warning!="":hint.text=info.warning
		else:hint.text=L10n.t("Синий — не следует шву · оранжевый — следует шву · «Крепление» фиксирует точку на исходной форме.")
		if m.get("whole_path",false):
			hint.text=L10n.pair("Отключите «Весь контур», чтобы вернуть раскраску. Швы и крепления сохраняются.","Turn off Whole path to restore painting. Seams and pins stay in place.") if not heat.pin_only else L10n.pair("ЛКМ на линии — поставить или снять крепление.","Click the path to add or remove a pin.")
	elif has_slide() and art.effects.slide.mode==2 and info.warning=="":hint.text=L10n.t("Выпуклая форма движется целиком. Температура доступна для точечных швов.")
	elif not m.is_empty() and not heat.button.button_pressed and has_slide() and info.warning=="":hint.text=L10n.t("За влияние отвечает карта линии. «Сброс карты» вернёт настройку «Соседи».")
	if has_slide() and art.effects.slide.mode in [1,2]:hint.text=L10n.t("Ход %.1f%%   ") % travel_value()+hint.text
	if has_slide() and art.effects.slide.mode==FX.ZONE:
		hint.text=(L10n.t("Парная зона: податливость двух сторон; сила общей поправки. ") if art.effects.slide.get("paired",false) else L10n.t("Свободно внутри зоны; поправка только за границей. Направляющая неподвижна для этого шва. "))+hint.text
	if has_slide() and channel_owner("slide")!="":hint.text=channel_notice("slide")+L10n.t(" управляет ходом. ")+hint.text
	host.redraw_atelier()

func save(data,name):
	if not writable():return
	host.change(art,"effects",art.effects,data,name)
	refresh()

func link(data,node):
	if not writable():return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Скользящий шов"),UndoRedo.MERGE_DISABLE,art)
	h.add_do_property(art,"slide_guide",node)
	h.add_do_property(art,"effects",data)
	h.add_undo_property(art,"slide_guide",art.slide_guide)
	h.add_undo_property(art,"effects",art.effects)
	h.commit_action()
	refresh()

# Travel is keyed on the drawing. Removing or replacing the seam would
# leave its parameter driving a missing or unrelated guide.
func travel_lock_reason(subject) -> String:
	if is_instance_valid(subject) and subject.parameters.values().any(func(p):return p.get("channels",{}).has("slide")):
		return L10n.pair("В параметрах выберите «Ход шва» и нажмите «Снять свойство».","In Parameters, select Seam travel and click Remove property.")
	return ""

func bind_slide():
	if not writable():
		return
	if guide.selected < 0:
		hint.text = L10n.pair("Нужен контур на другом слое.", "Choose a path on another layer.") if guide.disabled else L10n.pair("Выберите направляющую сверху.", "Choose the guide in the toolbar.")
		return
	var reason = travel_lock_reason(art)
	if reason!="":
		hint.text=reason
		return
	if host.edit_screen.active and art.effects.has("slide"):
		hint.text=L10n.pair("Связь уже есть. Снимите её перед новым назначением или измените свойства.","A link already exists. Detach it first or edit its properties.")
		return
	if mode.selected in [FX.POINT,FX.ZONE,FX.MESH]:
		hint.text=L10n.t("Для этого назначения: ПКМ по узлу → связь на холсте.")
		return
	var pair=guide.get_item_metadata(guide.selected)
	if host.edit_screen.active:
		# A picker can outlive a visibility, selection or lock change.
		var j=host.joins
		var scoped=host.picking.path_intent()
		if (not j.links.current(art,shape) or not j.links.current(pair[0],pair[1])
				or FX.named_shape(art,shape.svg_id)!=shape or FX.named_shape(pair[0],pair[1].svg_id)!=pair[1]
				or (scoped and (j.target_art()!=art or not j.role_path(art,shape,0) or not j.role_path(pair[0],pair[1],1)))):
			hint.text=L10n.pair("Проверьте выбор, видимость и блокировку A и B.","Check the selection, visibility and locks for A and B.")
			return
	if not is_instance_valid(pair[0]) or not FX.safe(art,pair[0]):
		hint.text=L10n.t("Связь отклонена: цикл или направляющая в другой Figure.")
		return
	if hi.value<=lo.value:
		hint.text=L10n.t("Конец пути должен быть больше начала.")
		return
	if mode.selected==2 and (not shape.closed or not pair[1].closed):
		hint.text=L10n.t("Для контакта целых форм нужны два замкнутых контура.")
		return
	var data=art.effects.duplicate(true)
	if not data.has("orders"):data.orders={}
	data.orders[shape.svg_id]=FX.ids(art,shape)
	var r=data.get("slide",{"priority":50,"strength":100.0})
	r.merge({"source":shape.svg_id,"guide":pair[1].svg_id,"count":shape.curve.point_count,"index":index,"mode":mode.selected,"radius":radius.value,"lo":lo.value,"hi":hi.value,"enabled":true},true)
	r.erase("mesh_anchor")
	data.slide=r
	r.anchor_id=shape.point_ids[index]
	token=FX.SEAM
	link(data,pair[0])

func detach():
	if not writable() or not has_slide():return
	var reason = travel_lock_reason(art)
	if reason!="":
		hint.text=reason
		return
	var data=art.effects.duplicate(true)
	data.erase("slide")
	token=""
	link(data,null)

func apply():
	if not writable() or token=="":return
	var data=art.effects.duplicate(true)
	if not data.has("orders"):data.orders={}
	data.orders[shape.svg_id]=FX.ids(art,shape)
	var r={"enabled":enabled.button_pressed,"priority":int(priority.value),"strength":strength.value,"mix":blend.selected==1}
	if token==FX.SEAM:
		if (mode.selected in [FX.POINT,FX.ZONE,FX.MESH] or data.slide.mode==FX.MESH) and data.slide.mode!=mode.selected:
			hint.text=L10n.t("Новое назначение делается через ПКМ по узлу на холсте.")
			return
		if hi.value<=lo.value:
			hint.text=L10n.t("Конец пути должен быть больше начала.")
			return
		if data.slide.mode in [1,2] and mode.selected not in [1,2] and channel_owner("slide")!="":
			mode.select(data.slide.mode)
			hint.text=travel_lock_reason(art)
			return
		data.slide.merge({"radius":radius.value,"mode":mode.selected,"lo":lo.value,"hi":hi.value},true)
		data.slide.merge(r,true)
		if mode.selected!=FX.POINT:data.slide.erase("target_id")
		if mode.selected!=FX.MESH:data.slide.erase("mesh_anchor")
		if mode.selected==FX.ZONE and paired.button_pressed:
			var target=art.slide_guide
			var target_shape=FX.named_shape(target,data.slide.guide)
			if not is_instance_valid(target) or target.owner!=EditorInterface.get_edited_scene_root() or host.workspace.layers.protected(target) or not target_shape:
				hint.text=L10n.t("Парная зона: опора защищена или потеряна.")
				return
			data.slide.paired=true
			data.slide.source_mobility=source_mobility.value
			data.slide.target_mobility=target_mobility.value
			if not art.effects.slide.get("paired",false):data.slide.target_points=target_shape.point_ids.duplicate()
			var records=FX.contact_figures.get(art.figure.get_instance_id(),{})
			var total=records.size()+int(not records.has(art.get_instance_id()))
			# Validate proposed settings on current snapshot before saving.
			if data.slide.enabled:
				var plan=FX.contact_snapshot(art,target,shape,target_shape,data.slide,total)
				if not plan.warning.is_empty():
					hint.text=plan.warning
					return
		else:
			for field in ["paired","source_mobility","target_mobility","target_points"]:data.slide.erase(field)
	else:
		if not data.has("rules"):data.rules={}
		if not data.rules.has(shape.svg_id):data.rules[shape.svg_id]={}
		data.rules[shape.svg_id][token]=r
	save(data,L10n.t("Влияние · ")+row.get_item_text(row.selected))

func reorder(step):
	if not writable() or token==FX.SEAM or token=="":return
	var order=FX.ids(art,shape)
	var i=order.find(token)
	if i<0 or i+step<0 or i+step>=order.size():return
	order.remove_at(i)
	order.insert(i+step,token)
	var data=art.effects.duplicate(true)
	if not data.has("orders"):data.orders={}
	data.orders[shape.svg_id]=order
	save(data,L10n.t("Порядок коррекций"))

func move_slide(x):
	if not writable() or not has_slide() or art.effects.slide.mode not in [1,2] or channel_owner("slide")!="":return
	if scrub:
		if art!=scrub_art:return
		art.slide_position=x
		last_preview=art.slide_position
		# Pointer input can exceed display refresh. Don't rebuild both docks,
		# solve the rig or render diagnostics on every raw event.
		# Edit's dock and canvas share one sample per rendered frame in draw_probe().
		if not dragging or not host.edit_screen.active:
			hint.text=L10n.pair("Ход %.1f%% · Esc отменяет","Travel %.1f%% · Esc cancels")%last_preview
		if host.edit_screen.active:host.edit_screen.canvas.queue_redraw()
		else:host.update_overlays()
		return
	else:host.change(art,"slide_position",art.slide_position,x,L10n.t("Ход шва"))
	inspect()

func begin_scrub():
	if scrub:cancel_scrub()
	travel_probe={}
	scrub_art=art
	initial=art.slide_position
	last_preview=initial
	scrub=true

func finish():
	if not scrub:return
	scrub=false
	var n=scrub_art
	scrub_art=null
	if not is_instance_valid(n) or not is_equal_approx(n.slide_position,last_preview):return
	if writable() and n==art and channel_owner("slide")=="":host.change(n,"slide_position",initial,n.slide_position,L10n.t("Ход шва"))
	elif is_equal_approx(n.slide_position,last_preview):n.slide_position=initial
	if is_instance_valid(n) and n==art and ready():inspect()

func cancel_scrub():
	if is_instance_valid(scrub_art) and is_equal_approx(scrub_art.slide_position,last_preview):
		scrub_art.slide_position=initial
		travel.set_value_no_signal(initial)
		host.redraw_atelier()
	travel_probe={}
	scrub_art=null
	scrub=false

func xf():
	return host.canvas_for(art)*shape.matrix

func anchor_pixels():
	var pts=xf()*art.anchors(shape)
	if not art.has_warp():return pts
	var field=FX.WarpLink.new()
	if not field.prepare(art,shape):return pts
	var camera=host.viewport_for(art)
	if absf(camera.determinant())<0.000001:return pts
	var inv=camera.affine_inverse()
	for i in pts.size():pts[i]=camera*field.forward(inv*pts[i])
	return pts

# Measure the real, post-cut centreline on this particular material path.
# If the marked part was masked, this shows the gap to the nearest visible run.
func measure_contact(destination):
	var slot=art.document.shapes.find(shape)
	var gap=INF
	var closest=Vector2.INF
	var tr=art.global_transform*shape.matrix
	for item in art.overlay_paths:
		if item[2] or item[4]!=slot:continue
		var path=tr*item[1]
		for k in range(1,path.size()):
			var q=Geometry2D.get_closest_point_to_segment(destination,path[k-1],path[k])
			var d=q.distance_to(destination)
			if d<gap:
				closest=q
				gap=d
	return {"value":art.slide_position,"gap":gap,"point":closest,"target":destination,"held":dragging or scrub,"frame":live_frame}

func draw_probe(overlay,info,canvas):
	live_frame+=1
	travel_probe=measure_contact(info.get("warp_end",info.end))
	if not scrub:return
	var gap=travel_probe.gap
	var detail=L10n.pair("нет штриха","no stroke") if not is_finite(gap) else L10n.pair("зазор %.3f","gap %.3f")%gap
	var text=L10n.pair("Ход %.1f%%","Travel %.1f%%")%travel_probe.value+"  ·  "+detail
	# Don't leave the original Travel/coordinates visible while dragging.
	# Reuse the emitted ink point, including Warp and any cut segments.
	hint.text=text+L10n.pair("  ·  Esc отменяет","  ·  Esc cancels")
	var point=str(travel_probe.point.snapped(Vector2(0.1,0.1))) if is_finite(gap) else "—"
	trace.text=L10n.pair("№%d · Штрих %s  →  Цель %s","№%d · Stroke %s  →  Target %s")%[index+1,point,travel_probe.target.snapped(Vector2(0.1,0.1))]
	trace.tooltip_text=trace.text
	host.workspace.desk.update_fx_trace(info.trace)
	var font=overlay.get_theme_default_font()
	var px=roundi(13.0*EditorInterface.get_editor_scale())
	var extent=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
	var pos=(canvas*travel_probe.target+Vector2(12,-36)).clamp(Vector2(8,8),overlay.size-extent-Vector2(8,8))
	overlay.draw_rect(Rect2(pos,extent).grow(5),Color("162538ed"))
	overlay.draw_string(font,pos+Vector2(0,font.get_ascent(px)),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color("79f6d5" if gap<=0.01 else "ffb453"))

func draw(overlay):
	if not host.effect_context.overlay_visible():return
	if not editing():return
	if soft.grab.button_pressed:
		soft.draw(self,overlay)
		return
	var info=FX.solve(art,shape,index)
	var canvas=host.viewport_for(art)
	if info.has("path"):
		# Keep authored ink visible throughout the gesture. Drawing a second
		# cyan copy over the line can obscure both its colour and cut ends.
		if host.edit_screen.active and art.overlay_ready:draw_probe(overlay,info,canvas)
		var visible=info.warp_target.display(info.path) if info.has("warp_target") else info.path
		overlay.draw_polyline(canvas*visible,Color("f6ae45",0.46),1.5,true)
		overlay.draw_circle(canvas*info.get("warp_end",info.end),8,Color("f6ae45"),false,2,true)
		if dragging:return
		if info.has("guide_end"):
			overlay.draw_dashed_line(canvas*info.guide_start,canvas*info.guide_end,Color("ca95e8"),1.5,5)
			overlay.draw_arc(canvas*info.guide_end,6,0,TAU,20,Color("ca95e8"),1.5,true)
	if heat.button.button_pressed:
		heat.draw(self,overlay)
		return
	var pts=anchor_pixels()
	for i in pts.size():
		overlay.draw_circle(pts[i],5,Color("132135"))
		overlay.draw_circle(pts[i],3,Color("56e8cd"))
	overlay.draw_circle(pts[index],6,Color.WHITE,false,2,true)

# Picking ordinary Travel only needs the guide in world space. Solving
# the whole source pose here repeats the work done on the next redraw.
func travel_track():
	if not has_slide() or not is_instance_valid(art.slide_guide):return {}
	var rule=art.effects.slide
	if rule.mode!=1 or FX.WarpLink.active(art) or FX.WarpLink.active(art.slide_guide):
		return FX.solve(art,shape,index)
	var path=FX.guide_path(art)
	if rule.lo!=0 or rule.hi!=100:path=FX.section(path,rule.lo*0.01,rule.hi*0.01)
	return {"path":path} if path.size()>=2 else {}

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if not writable():
		soft.release()
		heat.cancel(self)
		if scrub:cancel_scrub()
		dragging=false
		return false
	if heat.drag.has("level"):
		if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:heat.cancel(self)
		return true
	if soft.grab.button_pressed:return soft.input(self,e)
	if heat.button.button_pressed:return heat.input(self,e)
	if dragging:
		if host.edit_screen.active and e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:
			dragging=false
			cancel_scrub()
			refresh()
			return true
		if (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE) or (e is InputEventMouseButton and e.pressed and e.button_index==2):
			dragging=false
			cancel_scrub()
			refresh()
			return true
		if e is InputEventMouseMotion or (e is InputEventMouseButton and not e.pressed and e.button_index==1):
			var info=travel_track()
			if info.has("path"):
				var camera=host.viewport_for(art)
				var hit
				if info.has("warp_target"):
					var track=info.warp_target.track(info.path)
					hit=FX.WarpLink.pick(camera*track.points,track.marks,e.position)
				else:hit=FX.project(camera*info.path,e.position,-1)
				if hit:
					# Dragging manipulates material travel directly. Do not rely
					# on a slider signal or its display quantisation for updates.
					var value=clampf(hit.fraction*100,0,100)
					travel.set_value_no_signal(value)
					if not is_equal_approx(art.slide_position,value):move_slide(value)
			if e is InputEventMouseButton:
				dragging=false
				finish()
			return true
		return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		stop()
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if not e.pressed:return true
	var pts=anchor_pixels()
	var best=11.0
	for i in pts.size():
		var d=e.position.distance_to(pts[i])
		if d<best:
			index=i
			best=d
	if best<11 and has_slide() and index==art.effects.slide.index and art.effects.slide.mode==1 and art.effects.slide.enabled and channel_owner("slide")=="" and not FX.solve(art,shape,index).blocked:
		dragging=true
		begin_scrub()
	inspect()
	return true
