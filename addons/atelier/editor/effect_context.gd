@tool
extends RefCounted
const L10n = preload("localization.gd")

# A read-only view over the canonical document, not another effect stack.
const Art=preload("../runtime/art.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const FX=preload("../runtime/effects.gd")
const Param=preload("../runtime/parameter.gd")
const Heat=preload("../runtime/line_heat.gd")
const MINT=Color("69dfc4")
const DIM=Color("aebfd1")
const GOLD=Color("d9b477")
const SOURCE=Color("ffd180")
const FINAL=Color("73e5f3")
static var MASKED=L10n.pair("МАСКА 0%","MASK 0%")
static var QUIET=L10n.t("В ПОКОЕ")
static var ACTIVE=L10n.t("ДЕЙСТВУЕТ")
static var OFF=L10n.t("ВЫКЛ.")
static var WARN=L10n.t("ПРОВЕРИТЬ")
static var READY=L10n.t("НАЗНАЧЕНО")
static var LIMITED=L10n.t("ОГРАНИЧЕНО")
static var STAGES={0:L10n.t("Входы · параметры"),1:L10n.t("1 · Привязка / сетка"),2:L10n.t("2 · Ключи и точечный шов"),3:L10n.t("3 · Мягкий контур"),4:"4 · Warp",5:L10n.t("5 · Поверхность"),6:L10n.t("6 · Стыки участков"),7:L10n.t("7 · Отрисовка")}
var host
var dock=EditorDock.new()
var box=VBoxContainer.new()
var rows=VBoxContainer.new()
var art_pick=OptionButton.new()
var shape_pick=OptionButton.new()
var anchor=SpinBox.new()
var notice=Label.new()
var trace=Label.new()
var rings=CheckBox.new()
var preview=OptionButton.new()
var preview_hint=Label.new()
var scope_label=Label.new()
var timer=Timer.new()
var watched:Node2D
var dirty=false
var solution={}
var card_details=[]
var card_states=[]
var card_reasons=[]
var priority_buttons=[]
var source_cache_key=[]
var source_cache_path=PackedVector2Array()
var art
var shape
var scope=[]
var data=[]
var queued=false
var alive=false
var busy=false
var menu_button
var scope_key=""
var shape_key=""
var row_key=""
var row_epoch=0
var widgets=[]
var actions={}
var assignment_toggle=Button.new()
var effects=preload("effect_tree.gd").new()

func finish_context(cancel:bool)->bool:
	return effects.finish(cancel)

func overlay_visible()->bool:
	if not alive or not host.edit_screen.active:return true
	if not effects.overlay.button_pressed and effects.hidden_mode!=host.edit_screen.mode:
		effects.overlay.set_pressed_no_signal(true)
	return effects.overlay.button_pressed

func setup(plugin):
	host=plugin
	dock.name="AtelierEffects"
	dock.title=L10n.t("Воздействия")
	dock.dock_icon=host.workspace.icon("Curve")
	dock.default_slot=EditorDock.DOCK_SLOT_RIGHT_UL
	host.workspace.wrap_dock(dock,box)
	menu_button=host.button(L10n.t("Воздействия"),show)
	menu_button.icon=host.workspace.icon("Curve")
	menu_button.tooltip_text=L10n.t("Назначения выбранного рисунка, этапы расчёта и переход к инструменту")
	host.workspace.enabled.toggled.connect(func(on):
		menu_button.visible=on
		if not on:dock.close()
		schedule())
	var caption=Label.new()
	caption.text=L10n.t("Воздействия · объект / контур")
	caption.modulate=MINT
	box.add_child(caption)
	scope_label.clip_text=true
	scope_label.modulate=DIM
	box.add_child(scope_label)
	effects.setup(self)
	for p in [art_pick,shape_pick]:
		p.fit_to_longest_item=false
		p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		box.add_child(p)
	art_pick.item_selected.connect(func(_i):
		if not busy:choose_art())
	shape_pick.item_selected.connect(func(_i):
		if not busy:choose_shape())
	var line=HBoxContainer.new()
	box.add_child(line)
	anchor.prefix=L10n.t("Узел ")
	anchor.min_value=1
	anchor.max_value=1
	anchor.step=1
	anchor.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(anchor)
	anchor.value_changed.connect(func(_v):
		if not busy:
			var f=host.influences
			if f.editing() and f.art==art and f.shape==shape:
				f.index=int(anchor.value)-1
				f.inspect()
			refresh_rows()
			host.redraw_atelier())
	rings.text=L10n.t("Метки")
	rings.tooltip_text=L10n.t("В режиме Выбор кольца показывают назначенные опоры, даже если воздействие выключено. Не перекрывают ручки редактирования.")
	line.add_child(rings)
	rings.toggled.connect(func(_on):host.redraw_atelier())
	var preview_row=HBoxContainer.new()
	box.add_child(preview_row)
	var preview_title=Label.new()
	preview_title.text=L10n.t("Контур:")
	preview_row.add_child(preview_title)
	preview.fit_to_longest_item=false
	preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for title in [L10n.t("Без сравнения"),L10n.t("Исходник"),L10n.t("Результат"),L10n.t("Оба контура")]:
		preview.add_item(title)
	preview.tooltip_text=L10n.t("Диагностика, не переключение данных: исходная кривая в текущей системе координат слоя; результат — видимая геометрия после воздействий и отсечений.")
	preview_row.add_child(preview)
	preview.select(0)
	preview.item_selected.connect(func(_i):
		update_preview_hint()
		host.redraw_atelier())
	preview_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	preview_hint.custom_minimum_size.x=140
	preview_hint.draw.connect(func():preview_hint.tooltip_text=preview_hint.text)
	preview_hint.modulate=DIM
	box.add_child(preview_hint)
	update_preview_hint()
	assignment_toggle.text=L10n.t("Добавить / открыть эффект  ▸")
	assignment_toggle.toggle_mode=true
	assignment_toggle.alignment=HORIZONTAL_ALIGNMENT_LEFT
	assignment_toggle.tooltip_text=L10n.t("Показать существующие инструменты назначения. Это не новый порядок деформаций.")
	box.add_child(assignment_toggle)
	var tools=GridContainer.new()
	tools.columns=2
	box.add_child(tools)
	tools.hide()
	assignment_toggle.toggled.connect(func(on):
		assignment_toggle.text=L10n.t("Добавить / открыть эффект  ")+("▾" if on else "▸")
		tools.visible=on)
	for pair in [["soft",L10n.t("Мягкий контур")],["physics",L10n.pair("Температура · физика","Temperature · physics")],["mesh",L10n.t("Сетка")],["keys",L10n.t("Ключ формы")],["slide",L10n.t("Точечный шов")],["joins",L10n.t("Стык участка")],["seam",L10n.t("Темп. шва")],["warp","Warp"],["linewarp",L10n.t("Темп. Warp")],["linebone",L10n.t("Темп. кости")],["surface",L10n.t("Поверхность")],["patch",L10n.t("Автопатч")]]:
		var b=make_button(tools,pair[1],open_tool.bind(pair[0]))
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.clip_text=true
		actions[pair[0]]=b
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=95
	box.add_child(scroll)
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",4)
	scroll.add_child(rows)
	for l in [trace,notice]:
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x=140
		l.draw.connect(func():l.tooltip_text=l.text)
		box.add_child(l)
	trace.modulate=DIM
	notice.modulate=GOLD
	var legend=Label.new()
	legend.text=L10n.pair("Группы назначений · приоритеты внутри 2 и 6.","Assignment groups · priorities within 2 and 6.")
	legend.tooltip_text=L10n.pair("Параметры и ключи задают смещения при расчёте позы с сеткой. Затем сглаживание, мягкий контур, Warp, поверхность, швы и отрисовка. Порядок фиксирован.","Parameters and keys supply offsets for the skinned pose. Smoothing, soft contour, Warp, Surface, joins and rendering follow in fixed order.")
	legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	legend.custom_minimum_size.x=140
	legend.modulate=DIM
	box.add_child(legend)
	timer.wait_time=0.16
	timer.one_shot=false
	box.add_child(timer)
	timer.timeout.connect(poll)
	host.add_dock(dock)
	alive=true
	for b in [host.group_keys.begin_button,host.group_keys.commit_button,host.group_keys.discard_button,host.group_keys.finish_button]:
		b.pressed.connect(schedule)
	host.group_keys.pose.value_changed.connect(func(_v):schedule())
	dock.visibility_changed.connect(func():
		if dock.is_visible_in_tree() and host.workspace.enabled.button_pressed:
			timer.start()
		else:
			timer.stop()
			watch_art(null)
		schedule()
		host.redraw_atelier())
	if dock.is_visible_in_tree():timer.start()
	schedule()

func comparison_block_reason():
	if not read_ready():return L10n.t("Выберите контур.")
	if not art.is_visible_in_tree() or (art.preview_layer!="" and (shape.layers.is_empty() or shape.layers[0]!=art.preview_layer)):return L10n.t("Контур скрыт.")
	if host.edit_screen.active and (host.edit_screen.mode in host.edit_screen.RIG_MODES or host.edit_screen.motion_visible() or host.edit_screen.mode=="joins"):
		return L10n.t("Сравнение вернётся в режим «Выбор».")
	if host.group_keys.active or host.keys.editing() or host.workspace.key_held() or host.influences.editing() or host.patch_tool.editing() or host.weights.editing() or host.surface.active() or host.pen.enabled.button_pressed or host.warp_tool.active:return L10n.t("Сравнение вернётся в режим «Выбор».")
	return ""

func update_preview_hint():
	var mode=preview.selected
	var labels=["",L10n.t("Исходник: янтарная пунктирная линия."),L10n.t("Результат: голубая линия (видимый контур)."),L10n.t("Янтарный пунктир — исходник; голубой — результат.")]
	preview_hint.text=labels[clampi(mode,0,3)]
	if mode>0:
		var why=comparison_block_reason()
		if why!="":preview_hint.text+="\n"+why
	preview_hint.visible=mode>0 and not image_ready()
	preview_hint.tooltip_text=L10n.t("Исходник расположен в текущей системе координат слоя, без весовой деформации, ключей, Warp и швов; перемещение/поворот всего слоя сохраняется. Результат показывает видимый контур, а не освещение или ширину обычного штриха. Во время записи ключа, работы кистью или сеткой сравнение временно скрыто. Никаких изменений в ресурсе.")

# The editor redraw signal covers parameter scrub, skin updates and upstream
# contact changes. Coalesce diagnostics instead of rebuilding cards per frame.
func watch_art(n):
	if n==watched:return
	if is_instance_valid(watched) and watched.draw.is_connected(on_art_draw):
		watched.draw.disconnect(on_art_draw)
	watched=n
	if is_instance_valid(watched):watched.draw.connect(on_art_draw)
	dirty=true

func on_art_draw():
	dirty=true
	if preview.selected>0 and alive and dock.is_visible_in_tree():
		# Selection already observes visible Art draws; for inspected group
		# members it may not yet be watching this exact contour.
		host.update_overlays.call_deferred()

func poll():
	if dirty and alive and dock.is_visible_in_tree() and not busy:
		dirty=false
		refresh_rows()

func make_button(parent,caption,fn):
	var b=Button.new()
	b.text=caption
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func close():
	alive=false
	timer.stop()
	watch_art(null)
	host.remove_dock(dock)
	dock.queue_free()
	host=null

func show():
	host.workspace.enabled.button_pressed=true
	dock.make_visible()
	refresh()

func schedule():
	if alive and not queued:
		queued=true
		refresh.call_deferred()

func selected_arts():
	var list=[]
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene):return list
	for n in EditorInterface.get_selection().get_selected_nodes():
		if not is_instance_valid(n) or not n.is_inside_tree():continue
		var children=[n] if n is Art else n.find_children("*","Node2D",true,false)
		for a in children:
			if a is Art and a.owner==scene and not list.has(a) and (a is ImageLayer or not a.document.get("shapes",[]).is_empty()):list.append(a)
	return list

func refresh():
	queued=false
	if not alive or not dock.is_visible_in_tree() or busy:return
	busy=true
	var next=selected_arts()
	# Follow an explicit path or ordered A/B pair once. Inspection can
	# then move freely between members without changing canvas selection.
	var source={}
	if host.edit_screen.active and host.picking.path_intent() and next.size() in [1,2]:
		var ordered=host.picking.selected_paths()
		if ordered.size()==next.size() and ordered.size()==host.picking.path_targets.size() and ordered[0].art in next:
			source=ordered[0]
	var sig=str([next,source.get("art"),source.get("id")])
	var changed=sig!=scope_key
	if changed:
		scope_key=sig
		scope=next
		art_pick.clear()
		for a in scope:
			art_pick.add_item(str(a.name))
			art_pick.set_item_metadata(art_pick.item_count-1,a)
			art_pick.set_item_tooltip(art_pick.item_count-1,str(EditorInterface.get_edited_scene_root().get_path_to(a)))
		var chosen=host.chosen if host.chosen is Art and scope.has(host.chosen) else art
		if source:chosen=source.art
		art_pick.select(scope.find(chosen) if scope.has(chosen) else (0 if scope else -1))
	choose_art(false,source.get("id","") if changed else "")
	var paths=[]
	for selected in EditorInterface.get_selection().get_selected_nodes():
		if is_instance_valid(selected):paths.append(str(selected.name))
	var context=L10n.t("Выделение: ")+(", ".join(paths) if not paths.is_empty() else L10n.t("нет"))
	scope_label.text=context
	scope_label.tooltip_text=context+L10n.t(" · рисунков в контексте: %d")%scope.size()
	if host.influences.editing() and host.influences.art==art and host.influences.shape==shape:
		anchor.set_value_no_signal(host.influences.index+1)
	busy=false
	refresh_rows()

func choose_art(update=true,preferred_id=""):
	var a=art_pick.get_item_metadata(art_pick.selected) if art_pick.selected>=0 else null
	var next=[]
	if is_instance_valid(a):
		next=a.document.get("shapes",[]).filter(func(s):return s.curve and s.curve.point_count>=2)
	var sig=str([a,next])
	if shape_key!=sig or preferred_id!="":
		var prev=preferred_id if preferred_id!="" else (shape.svg_id if is_instance_valid(shape) else "")
		shape_key=sig
		art=a
		shape_pick.clear()
		var idx=-1
		for s in next:
			shape_pick.add_item((s.contour_name if s.contour_name!="" else str(s.svg_id))+(L10n.t(" · замкнут") if s.closed else L10n.t(" · линия")))
			shape_pick.set_item_metadata(shape_pick.item_count-1,s)
			if s.svg_id==prev:idx=shape_pick.item_count-1
		if next and idx<0:idx=0
		shape_pick.select(idx)
	watch_art(art if is_instance_valid(art) else null)
	choose_shape(update)

func choose_shape(update=true):
	var next=shape_pick.get_item_metadata(shape_pick.selected) if shape_pick.selected>=0 else null
	var changed=next!=shape
	shape=next
	anchor.max_value=maxi(1,shape.curve.point_count) if is_instance_valid(shape) and shape.curve else 1
	anchor.editable=is_instance_valid(shape)
	if changed:anchor.set_value_no_signal(1)
	if update:refresh_rows()
	host.redraw_atelier()

func read_ready():
	if not is_instance_valid(art) or not art.is_inside_tree() or art.owner!=EditorInterface.get_edited_scene_root() or not is_instance_valid(shape) or not shape.curve or not art.document.get("shapes",[]).has(shape):return false
	return EditorInterface.get_selection().get_selected_nodes().any(func(n):return is_instance_valid(n) and (n==art or n.is_ancestor_of(art)))

func image_ready() -> bool:
	if not is_instance_valid(art) or not art is ImageLayer or not art.is_inside_tree() or art.owner!=EditorInterface.get_edited_scene_root():return false
	return EditorInterface.get_selection().get_selected_nodes().any(func(n):return is_instance_valid(n) and (n==art or n.is_ancestor_of(art)))

func reason():
	if not read_ready() and not image_ready():return L10n.t("Выберите рисунок или папку с рисунками.")
	if not host.workspace.layers.pose_lock_reason().is_empty():return L10n.t("Правится поза: назначения только для чтения. Завершите ключ, чтобы редактировать воздействия.")
	if host.workspace.layers.protected(art):return L10n.t("Слой скрыт или защищён. Назначения только для чтения.")
	return ""

func add(name,detail,action="",extra={},state=READY,why=""):
	var stage=int(name.get_slice(" · ",0))
	var r={"name":name,"detail":detail,"action":action,"extra":extra,"stage":stage if stage in STAGES else 0,"state":state,"why":why}
	data.append(r)
	return r

func shape_of(n,id):
	if not is_instance_valid(n) or not n is Art or not n.is_inside_tree():return null
	for s in n.document.get("shapes",[]):
		if s.svg_id==id and s.curve:return s
	return null

func guide_name(n,id):
	var s=shape_of(n,id)
	if not s or n.figure!=art.figure:return L10n.t("направляющая потеряна")
	return str(n.name)+" / "+str(id)

func map_detail(channel,index):
	var m=Heat.get_map(art,shape,channel)
	var stored=art.effects.get(Heat.storage(channel),{}).has(shape.svg_id)
	if m.is_empty():return L10n.t("топология изменилась") if stored else ""
	var pins=m.get("pins",{}).size()
	if channel=="bones":
		var text=[]
		for id in m.get("channels",{}):
			var copy=m.duplicate()
			copy.weights=m.channels[id]
			var name=str(id)
			var skin=art.skin_owner()
			if skin and skin.field:
				var k=skin.field.order.find(id)
				if k>=0 and k<skin.field.sources.size() and is_instance_valid(skin.field.sources[k]):name=str(skin.field.sources[k].name)
			text.append("%s %d%%"%[name,roundi(100*Heat.weight(copy,index))])
		return ", ".join(text)+L10n.t(" · креплений %d")%pins
	var rule=art.effects.get("slide",{})
	var at=rule.index if channel=="seam" and rule.get("source")==shape.svg_id and rule.get("count")==shape.curve.point_count and rule.get("index",-1)>=0 and rule.index<shape.curve.point_count else -1
	var local=L10n.t("%d%% у узла · креплений %d")%[roundi(100*Heat.weight(m,index,at)),pins]
	if m.get("whole_path",false):
		return L10n.pair("Весь контур %d%% · ","Whole path %d%% · ")%roundi(100*m.path_value)+local
	return local

func add_heat(channel,index,effective,action,name):
	var detail=map_detail(channel,index)
	if detail!="":
		if channel=="physics" and not art.effects.get("line_split",{}).has(shape.svg_id) and not art.effects.get("line_physics",{}).has(shape.svg_id):detail+=L10n.t(" · унаследована от карты шва")
		var invalid=detail==L10n.t("топология изменилась")
		if channel=="warp" and effective and not invalid and is_zero_approx(Heat.weight(Heat.get_map(art,shape,channel),index)):
			add(name,detail,action,{},MASKED,L10n.pair("Узел %d · вклад Warp равен нулю из-за маски.","Vertex %d · mask reduces Warp contribution to zero.")%(index+1))
			return
		add(name,detail+(L10n.t(" · действует") if effective and not invalid else L10n.t(" · подготовлена (нет активного воздействия)")),action,{},WARN if invalid else (ACTIVE if effective else READY),L10n.t("Перерисуйте карту на актуальном контуре.") if invalid else (L10n.t("Карта есть, но управляющий эффект сейчас не применяется.") if not effective else ""))
	
func channel_owners(kind):
	if not is_instance_valid(art):return []
	var ids=art.parameters.keys().filter(func(id):return art.parameters[id].get("channels",{}).has(kind))
	ids.sort()
	return ids

func channel_owner(kind):
	var ids=channel_owners(kind)
	for id in ids:
		if id==Param.MANUAL or is_instance_valid(source_node(str(id))):return str(id)
	return str(ids[0]) if not ids.is_empty() else ""

func param_name(id):
	return art.parameter_name(id) if art.has_method("parameter_name") else str(art.parameters[id].get("title",id))

func channel_status(kind):
	var id=channel_owner(kind)
	if id=="":return ""
	var msg=L10n.t(" · параметр «%s»")%param_name(id)
	if id!=Param.MANUAL and not is_instance_valid(source_node(id)):msg+=L10n.t(" (источник потерян)")
	if channel_owners(kind).size()>1:msg+=L10n.t(" · конфликт назначений")
	return msg

func channel_value(kind,base):
	if art.has_method("parameter_value"):
		art.refresh_values()
		return art.parameter_value(kind,base)
	return base

func source_node(id):
	if not is_instance_valid(art.figure):return null
	var found=null
	for candidate in art.figure.find_children("*","",true,false):
		if str(candidate.get_meta(Param.ID,""))!=id:continue
		var f=candidate.get_parent()
		while is_instance_valid(f) and not f.has_meta("atelier_group"):f=f.get_parent()
		if f!=art.figure:continue
		if not candidate is Bone2D and (not candidate.get_script() or not candidate.get_script().resource_path.ends_with("/shared_parameter.gd")):continue
		if found!=null:return null
		found=candidate
	return found

# Status is about the selected material node for stage 2, otherwise about
# the whole selected contour. Do not equate an enabled rule with a movement.
func key_status(token,r,i):
	if not r.enabled:return [OFF,L10n.t("Включите правило в его свойствах.")]
	if r.strength<=0:return [QUIET,L10n.t("Сила 0%. Увеличьте силу, чтобы правило влияло на форму.")]
	if token!=Param.MANUAL and not is_instance_valid(source_node(str(token))):
		return [WARN,L10n.t("Источник потерян или его ID неоднозначен. Исполнитель берёт нейтраль 0; восстановите назначение в Параметрах.")]
	var samples=art.parameters[token].tracks.get(shape.svg_id,{})
	var invalid=samples.values().any(func(v):return v.size()!=shape.curve.point_count)
	if invalid:return [WARN,L10n.t("Некоторые ключи пропускаются: изменилось число узлов. Проверьте ключевые формы.")]
	var delta=Param.shape_sample(art,shape,token)
	if art.preview_key.get("shape")==shape.svg_id and art.preview_key.get("id")==token:
		for j in art.preview_key.delta:delta[j]+=art.preview_key.delta[j]
	if delta[i].is_zero_approx():return [QUIET,L10n.t("На выбранном узле при текущем значении нет поправки.")]
	if solution.get("rank",PackedInt32Array()).size()>i and r.priority<solution.rank[i]:
		return [LIMITED,L10n.t("Этот узел уступает ключу с большим приоритетом (%d).")%solution.rank[i]]
	return [ACTIVE,L10n.t("Вклад выбранного узла в фазе 2, до Warp; последующие воздействия могут изменить итог.")]

func slide_status(rule,id_ok):
	if not rule.enabled:return [OFF,L10n.t("Включите шов в его свойствах.")]
	if rule.strength<=0:return [QUIET,L10n.t("Сила 0%. Увеличьте силу, чтобы шов влиял.")]
	if not id_ok:return [WARN,L10n.t("Исходный узел изменился. Снимите и назначьте связь заново.")]
	var problem=solution.get("warning","")
	if problem!="":return [LIMITED if solution.get("blocked",false) or solution.get("warp_fallback",false) else WARN,problem]
	if solution.has("warp_end"):return [ACTIVE,L10n.pair("Цель пересчитана с учётом Warp обоих рисунков.","Target accounts for both drawings’ Warp fields.")]
	if not solution.has("path"):
		if absf((art.global_transform*shape.matrix).determinant())<0.000001:return [WARN,L10n.t("Нулевой масштаб. Восстановите масштаб рисунка.")]
		return [WARN,L10n.t("Направляющая недоступна. Проверьте её контур и назначение.")]
	if rule.mode==FX.ZONE and not solution.get("contact",false):return [QUIET,L10n.t("Точка внутри зоны: граница не пересечена.")]
	if rule.get("paired",false):return [ACTIVE,L10n.t("Парная поправка ограничена поддерживаемой выпуклой парой. Податливость обеих сторон в свойствах шва.")]
	if solution.has("start") and solution.has("end") and solution.start.is_equal_approx(solution.end):
		return [QUIET,L10n.t("Опорная точка уже на направляющей.")]
	return [ACTIVE,L10n.t("Шов действует до Warp.")]

func seam_problem(raw,index):
	if raw.contains("invalid source"):return L10n.t("Решатель не применил стыки: исходная форма не образует допустимый контур.")
	if raw.contains("unordered marks"):return L10n.t("Решатель не применил стыки: нарушен порядок опор.")
	if raw.contains("invalid result"):return L10n.t("Решатель сохранил исходную форму: результат стыков недопустим.")
	for error in raw.trim_prefix(L10n.t("Проверьте стыки · ")).split(","):
		var code=error.strip_edges()
		if code==str(index)+" conflict":return L10n.t("Этот стык уступил перекрывающемуся участку по приоритету/порядку.")
		if code==str(index)+" invalid binding":return L10n.t("Решатель не нашёл допустимые опоры. Переназначьте участок.")
		if code==str(index)+" degenerate":return L10n.t("Решатель не смог сопоставить дуги. Проверьте длину участка.")
	return ""

func inspect_mesh() -> bool:
	var skin=art.skin_owner()
	if skin and skin.field:
		var mesh_note=L10n.t("Опора: ")+str(skin.name)+" · "+str(skin.field.rest.size())+L10n.t(" вершин")
		var valid=skin.field.valid
		var state=(ACTIVE if skin.field.posed!=skin.field.rest else READY) if valid else WARN
		var why="" if valid else L10n.t("Проверьте опоры, топологию и владельца сетки.")
		if skin.field.missing:
			state=WARN
			why=L10n.t("Потеряны или неоднозначны ID костей. Исполнитель использует для них исходное преобразование.")
		elif valid and skin.field.safety<1.0:
			state=LIMITED
			why=L10n.t("Защита от переворота треугольников: %d%% деформации.")%roundi(skin.field.safety*100)
		var sources=skin.field.sources.map(func(b):return str(b.name) if is_instance_valid(b) else "?")
		if sources:mesh_note+=" · "+", ".join(sources)
		if skin.skin_data.has("pose_offsets"):mesh_note+=L10n.t(" · ручная поза")
		var track=skin.field.key_track
		if track:
			var driver=track.source
			var title=driver.parameter_title+" = "+driver.caption() if is_instance_valid(driver) else track.id
			mesh_note+="\n"+L10n.pair("Ключи сетки · %s · всего %d","Mesh keys · %s · count %d")%[title,track.samples.size()]
			var diagnostic=preload("mesh_key_edit.gd").diagnostic(track)
			if diagnostic:
				if state!=WARN:state=LIMITED if track.clamped else WARN
				why=(why+"\n"+diagnostic).strip_edges()
		add("1 · "+(L10n.t("Силуэтная сетка") if not skin.field.rings.is_empty() else L10n.t("Сетка костей")),L10n.t("%s · костей %d · %s")%[mesh_note,skin.field.order.size(),L10n.t("готова") if valid else L10n.t("нужна проверка")],"mesh",{},state,why)
	return skin!=null and skin.field.valid

func inspect_warp():
	if art.warp:
		var grid=art.warp.grid
		var text=L10n.t("Опора: ")+(str(art.warp_space.name) if is_instance_valid(art.warp_space) else L10n.t("потеряна"))
		if grid.has("bezier_net_v1"):
			var divisions=preload("../runtime/bezier_cage.gd").divisions(grid)
			text+=" · Bézier %d × %d → 64 × 64"%[divisions,divisions]
		elif grid.has("bezier_v1"):text+=" · Bézier 4 + 8 → 64 × 64"
		elif not grid.is_empty():text+=" · %d × %d"%[grid.x.size(),grid.y.size()]
		var amount=channel_value("warp",100.0)
		var state=ACTIVE
		var why=""
		if not is_instance_valid(art.warp_space) or not art.warp_space.is_inside_tree() or absf(art.warp_space.global_transform.determinant())<0.000001:
			state=WARN
			why=L10n.t("Восстановите опору Warp и ненулевой масштаб.")
		elif not art.has_warp() or amount<=0:
			state=QUIET
			why=L10n.t("Решётка без изгиба.") if not art.has_warp() else L10n.t("Сила Warp 0%.")
		elif art.warp.limited:
			state=LIMITED
			why=L10n.t("Плавная сетка ограничена; исполнитель использует линейный запасной режим.")
		text+=L10n.t(" · сила %.1f%%")%amount
		text+=channel_status("warp")
		add("4 · Warp",text,"warp",{},state,why)

func inspect_decal():
	if is_instance_valid(art.surface_target):
		var state=READY if art.has_surface() else WARN
		var why="" if art.has_surface() else L10n.t("Проверьте поверхностную опору (та же Figure, без цепочки наложений).")
		if art.has_surface() and not art.surface_target.relief.get("enabled",true):state=OFF;why=L10n.t("Поверхность опоры отключена.")
		add(L10n.t("5 · Наложение"),str(art.surface_target.name)+" · "+(L10n.t("готово") if art.has_surface() else L10n.t("неактивно")),"surface",{},state,why)

func inspect_data():
	data=[]
	solution={}
	if image_ready():
		inspect_mesh()
		inspect_warp()
		inspect_decal()
		return
	if not read_ready():return
	var i=clampi(int(anchor.value)-1,0,shape.curve.point_count-1)
	art.refresh_values()
	# This is the actual solver trace, including conflicts and neutral zones;
	# it is shared by the cards and the node-level diagnostic line below.
	solution=FX.solve(art,shape,i)
	for token in art.parameters:
		var p=art.parameters[token]
		var style_samples=p.get("line_keys",{}).get(shape.svg_id,{})
		if style_samples:
			var keys=style_samples.keys()
			keys.sort()
			var driver=source_node(token)
			if driver and driver.has_method("display_value"):
				for idx in keys.size():keys[idx]=driver.display_value(keys[idx])
			add(L10n.pair("2 · Стиль линии","2 · Line style"),param_name(token)+" · "+str(keys),"nodes",{},ACTIVE if art.values.get(token,0.0)!=0 else READY)
		for kind in p.get("channels",{}):
			if kind not in ["warp","slide"]:continue
			if kind=="warp" and not art.warp:
				var detail=L10n.pair("Сила Warp · нет решётки · ключей %d","Warp strength · no grid · %d keys")%p.channels[kind].get("samples",{}).size()
				add(L10n.t("Параметр · ")+param_name(token),detail,"parameter",{"token":str(token)},WARN,host.warp_tool.channel_lock([art]))
				continue
			var current=channel_value(kind,art.slide_position if kind=="slide" else 100.0)
			var owner=channel_owner(kind)==str(token)
			var missing=token!=Param.MANUAL and not is_instance_valid(source_node(str(token)))
			var override=art.driven.has(kind) or art.preview_channels.has(kind)
			var note=L10n.t(" · выбранное назначение") if owner else L10n.t(" · уступает другому назначению")
			var why=""
			var state=ACTIVE if owner else LIMITED
			if not owner:why=L10n.t("Один канал свойства принимает одно назначение.")
			if missing:
				note=L10n.t(" · источник потерян")
				state=WARN
				why=L10n.t("Восстановите источник в Параметрах; его канал сейчас пропущен.")
			elif channel_owners(kind).size()>1:
				why+=L10n.t(" Есть несколько назначений этого канала; проверьте владельца.")
			if owner and override:
				state=LIMITED
				why+=L10n.t(" Сейчас итог подменён клипом, мотором или черновиком ключа.")
			add(L10n.t("Параметр · ")+param_name(token),L10n.t("%s · итог %.1f%% · ключей %d")%[L10n.t("Ход шва") if kind=="slide" else L10n.t("Сила Warp"),current,p.channels[kind].get("samples",{}).size()]+note,"parameter",{"token":str(token)},state,why.strip_edges())
	var n=art
	while n and n!=art.figure:
		if n.has_method("rebase") and is_instance_valid(n.get("driver")):
			add(L10n.t("1 · Кость"),str(n.name)+" → "+str(n.driver.name),"bind",{},ACTIVE if n.valid else WARN,"" if n.valid else L10n.t("Проверьте Figure и ненулевой масштаб опорной кости."))
		n=n.get_parent()
	var skinned:=inspect_mesh()
	add_heat("bones",i,skinned,"linebone",L10n.t("1 · Температура костей"))
	if not shape.curve_smoothing.is_empty():
		var segments=[]
		var wrong=0
		for token in shape.curve_smoothing:
			var at=shape.point_ids.find(token)
			var r=shape.curve_smoothing[token]
			if at<0 or not r is Dictionary or (at==shape.point_ids.size()-1 and not shape.closed) or shape.point_ids[(at+1)%shape.point_ids.size()]!=r.get("end",""):
				wrong+=1
				continue
			segments.append("%d: %d%%"%[at+1,roundi(clampf(float(r.get("gain",0)),0,1)*100)])
		add(L10n.t("2 · Коррекция кривой"),L10n.t("Участки · ")+", ".join(segments),"nodes",{},WARN if wrong else READY,L10n.t("Часть ID утрачена. Проверьте назначение участка.") if wrong else L10n.t("Условная поправка после весов/ключей; после Warp только без активной точечной связи. Не меняет исходник и не исправляет уже гладкую кривую."))
	for token in FX.ids(art,shape):
		var r=FX.settings(art,shape,token)
		var value=art.values.get(token,0.0)
		var driver=source_node(str(token))
		var unit="°" if driver is Bone2D else "%"
		var caption=str(roundi(value))+unit
		if driver is Param.Shared:
			value=driver.value
			caption=driver.caption()
		var status=key_status(token,r,i)
		add("2 · "+param_name(token),(L10n.pair("%s · %s%s · приоритет %d · сила %d%% · %s","%s · %s%s · priority %d · strength %d%% · %s")%[L10n.t("вкл") if r.enabled else L10n.t("выкл"),"+" if value>0 else "",caption,r.priority,roundi(r.strength),L10n.t("смесь") if r.mix else L10n.t("сложение")]),"fx",{"token":token},status[0],status[1])

	var slide=art.effects.get("slide",{})
	var has_slide=slide.get("source")==shape.svg_id
	var live_slide=false
	if has_slide:
		var id_ok=slide.get("index",-1)>=0 and slide.index<shape.curve.point_count and slide.get("count")==shape.curve.point_count and shape.point_ids.size()==shape.curve.point_count and slide.get("anchor_id",shape.point_ids[slide.index])==shape.point_ids[slide.index]
		var guide=guide_name(art.slide_guide,slide.guide)
		var status=slide_status(slide,id_ok)
		live_slide=status[0]==ACTIVE or (status[0]==QUIET and id_ok and slide.enabled and slide.strength>0)
		var details=L10n.t("%s · узел %d → %s\nсила %d%% · приоритет %d")%[L10n.t("вкл") if slide.enabled else L10n.t("выкл"),slide.index+1,guide,roundi(slide.strength),slide.priority]
		if slide.mode in [1,2]:details+=L10n.t(" · ход %.1f%%")%channel_value("slide",art.slide_position)
		if slide.mode==FX.ZONE:
			if slide.get("paired",false):
				details+=L10n.t(" · парная зона · податливость %.0f/%.0f%%")%[slide.get("source_mobility",100.0),slide.get("target_mobility",100.0)]
			else:details+=L10n.t(" · внутри свободно, направляющая неподвижна")
		if slide.mode in [1,2]:details+=channel_status("slide")
		var target=art.slide_guide
		if status[0]==ACTIVE and not solution.has("warp_end") and is_instance_valid(target) and (art.has_warp() or target.has_warp()) and (art.warp!=target.warp or art.warp_space!=target.warp_space):
			status=[LIMITED,L10n.pair("Связь вычисляется до разных Warp. Концы могут разойтись. Используйте общую решётку или стык рёбер.","Link solved before separate Warps. Ends may separate. Use a shared grid or edge stitches.")]
		add("2 · "+[L10n.t("Точечный шов"),L10n.t("Скользящий шов"),L10n.t("Контакт целых форм"),L10n.t("Узел → узел"),L10n.t("Свободная зона"),L10n.t("Крепление внутри сетки")][clampi(slide.mode,0,5)],details,"slide",{},status[0],status[1])
	var pair=FX.contact_plan(art) if FX.has_contact(art) else {}
	if pair.get("target")==art and pair.get("target_id")==shape.svg_id:
		var relation=L10n.t("Опора · ")+str(pair.source.name) if is_instance_valid(pair.get("source")) else L10n.t("Опора")
		var note=L10n.t("Парная поправка · источник задаёт податливость обеих сторон")
		var warning=str(pair.get("warning",""))
		var state=WARN if warning!="" else (LIMITED if pair.get("blocked",false) else (ACTIVE if pair.get("contact",false) else QUIET))
		add("2 · "+relation,note,"seam",{},state,warning if warning!="" else (L10n.t("Обе стороны удерживаются.") if pair.get("blocked",false) else (L10n.t("Граница не пересечена.") if state==QUIET else "")))
		live_slide=warning=="" and pair.get("contact",false) and not pair.get("blocked",false)
	add_heat("seam",i,live_slide,"seam",L10n.t("2 · Температура шва"))
	var soft=art.soft_settings.get(shape.svg_id,{})
	if not soft.is_empty():
		var dynamic=art.dynamic(shape)
		var body=art.bodies.get(shape.svg_id)
		var status=(ACTIVE if body!=null and not body.sleeping else READY) if dynamic else (WARN if soft.get("enabled",false) else OFF)
		var why=(L10n.t("Мягкий контур не сочетается с контактом целых форм.") if soft.get("enabled",false) and not dynamic else (L10n.t("Готов к перетягиванию.") if status==READY else ""))
		if dynamic and soft.get("cold_rigid",false):
			if shape.closed:
				status=LIMITED
				why=L10n.pair("Жёсткие участки доступны только на открытой линии.","Rigid spans require an open path.")
			elif body and body.rods:
				why=L10n.pair("Жёстких участков до Warp: %d. Крепления и шов удерживают свои точки.","Rigid spans before Warp: %d. Pins and links hold their points.")%body.rods.size()
			else:why=L10n.pair("Охладите участок карты физики до 5% или ниже.","Cool a span of the physics map to 5% or less.")
		add(L10n.t("3 · Мягкий контур"),L10n.t("%s · упругость %d%% · затухание %.1f")%[L10n.t("вкл") if dynamic else L10n.t("выкл"),roundi(soft.get("elastic",0.0)*100),soft.get("damping",0.0)],"soft",{},status,why)
	add_heat("physics",i,art.dynamic(shape),"physics",L10n.t("3 · Температура мягкого контура"))
	inspect_warp()
	add_heat("warp",i,art.has_warp() and channel_value("warp",100.0)>0.0,"linewarp",L10n.t("4 · Температура Warp"))
	var relief=art.relief_preview if art.relief_preview else art.relief
	if not relief.is_empty() and relief.get("shape")==shape.svg_id:
		var state=READY
		var why=L10n.t("Объёмная опора для освещения и наложений; не обязательно меняет собственный контур.")
		if not relief.get("enabled",true):state=OFF;why=L10n.t("Поверхность отключена.")
		elif not shape.closed or shape.point_ids!=relief.get("ids"):
			state=WARN;why=L10n.t("Изменены опоры. Перепривяжите поверхность.")
		elif relief.height==0:
			state=QUIET;why=L10n.t("Высота 0.")
		elif art.relief_field!=null and art.relief_field.warning!="":
			state=LIMITED;why=L10n.t("Последний расчёт: ")+art.relief_field.warning
		add(L10n.t("5 · Поверхность"),L10n.t("%s · высота %d")%[L10n.t("вкл") if relief.get("enabled",true) else L10n.t("выкл"),roundi(relief.get("height",0))],"surface",{},state,why)
	inspect_decal()
	var refs=art.seam_guides
	var seam_diagnostic=""
	if art.seam_rules.any(func(r):return r.source==shape.svg_id and r.enabled):
		# Ask the actual stage for this contour, not art.seam_warning left
		# over from the last path in a different contour of the same Art.
		art.contour(shape)
		seam_diagnostic=art.seam_warning
	for k in art.seam_rules.size():
		var r=art.seam_rules[k]
		if r.source!=shape.svg_id:continue
		var g=refs[k] if k<refs.size() else null
		var target=shape_of(g,r.shape)
		var idx_a=shape.point_ids.find(r.a)
		var idx_b=Heat.count(shape) if r.end_wrap else shape.point_ids.find(r.b)
		var state=READY
		var why=""
		if not r.enabled:state=OFF
		elif not target or g.figure!=art.figure:state=WARN;why=L10n.t("Переназначьте направляющую стыка.")
		elif idx_a<0 or idx_b<idx_a or not shape.closed or target.point_ids.find(r.c)<0 or (Heat.count(target) if r.guide_wrap else target.point_ids.find(r.d))<=target.point_ids.find(r.c):
			state=WARN;why=L10n.t("Нарушена привязка концов. Проверьте четыре опорных узла.")
		elif seam_diagnostic!="":
			var own_issue=seam_problem(seam_diagnostic,k)
			if own_issue!="":
				state=LIMITED;why=own_issue
		add(L10n.t("6 · Стык участка"),L10n.t("%s · узлы %d → %d\n%s · приоритет %d")%[L10n.t("вкл") if r.enabled else L10n.t("выкл"),idx_a+1,idx_b+1,guide_name(g,r.shape),r.priority],"joins",{"join_index":k,"join_sig":join_signature(r)},state,why)
	for branch in art.branch_rules:
		if shape.svg_id not in [branch.limb,branch.stem]:continue
		var text=branch.limb+" → "+branch.stem
		text+=L10n.pair(" · общий силуэт"," · shared silhouette") if branch.get("merge",false) else L10n.pair(" · касание"," · contact")
		if branch.get("match_width",false):text+=L10n.pair(" · согласованная ширина"," · matched width")
		add(L10n.pair("6 · Развилка T/Y","6 · T/Y fork"),text,"joins",{"branch":branch.id},READY)
	for entry in art.patch_entries(shape):
		var r=entry.rule
		var mask=entry.mask
		var text=L10n.t("%s · %s\nобласть %s · участков %d")%[L10n.t("вкл") if r.enabled else L10n.t("выкл"),L10n.t("штрих + заливка") if r.get("band",false) else L10n.t("штрих"),L10n.pair("на контуре","on path") if r.get("fixed",false) else guide_name(mask,r.mask),r.spans.size()]
		var state=READY
		var why=L10n.t("Отсечение при рисовании, не деформация формы.")
		if not r.enabled:state=OFF
		elif r.get("fixed",false):why=L10n.pair("Переход закреплён на линии","Transition pinned to path")
		elif not Art.Patch.applies(r,shape) or not is_instance_valid(mask) or not shape_of(mask,r.mask) or mask.figure!=art.figure:
			state=WARN;why=L10n.t("Нет допустимой разметки или маски. Проверьте назначение и топологию.")
		else:
			var polygon_mask=Art.Patch.mask_path(art,shape,mask,r.mask)
			if polygon_mask.size()<3:
				state=WARN;why=L10n.t("Маска недоступна: нужна видимая замкнутая заливка в той же Figure.")
			elif r.get("band",false):
				var polygon=art.contour(shape)
				if polygon.size()>1 and polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
				if polygon.size()<3 or Geometry2D.triangulate_polygon(polygon).is_empty():
					state=WARN;why=L10n.t("Исходная заливка не образует допустимую форму.")
				elif Art.Seams.clip_band(polygon,polygon_mask).error!="":
					state=LIMITED;why=L10n.t("Отверстие или некорректное отсечение. Сохранена исходная заливка.")
		add(L10n.t("7 · Автопатч"),text,"patch",{"mask":mask,"rule":r.duplicate(true)},state,why)

func state_color(state):
	match state:
		ACTIVE:return MINT
		WARN,LIMITED:return GOLD
		_:return DIM

func route_supported(action):
	var route="fx" if action=="soft" else ("group_keys" if action=="parameter" else action)
	return not host.edit_screen.active or host.edit_screen.supports(route)

func refresh_rows():
	if not alive:return
	inspect_data()
	# Group the view without sorting the source or changing priority within a group.
	var groups := {}
	for r in data:
		if not groups.has(r.stage):groups[r.stage]=[]
		groups[r.stage].append(r)
	data=[]
	for stage_id in STAGES:
		if groups.has(stage_id):data.append_array(groups[stage_id])
	var image:=image_ready()
	shape_pick.visible=not image
	anchor.get_parent().visible=not image
	preview.get_parent().visible=not image
	assignment_toggle.visible=not image
	if image:assignment_toggle.button_pressed=false
	var msg=reason()
	var layers=effects.describe_assignments(self)
	for a in actions:
		var tool_msg=msg if route_supported(a) else L10n.t("Пока в обычном 2D.")
		if a in ["slide","joins"] and tool_msg=="":tool_msg=seam_scope_reason(a)
		actions[a].disabled=image or tool_msg!="" or (a=="joins" and read_ready() and not shape.closed)
		actions[a].tooltip_text=tool_msg if tool_msg!="" else (L10n.t("Стык участка принимает замкнутый исходный контур. Для свободной линии нужен точечный шов.") if a=="joins" and read_ready() and not shape.closed else "")
	notice.text=msg
	notice.visible=not msg.is_empty()
	# Rebuild only when identities/routes change, not during a numeric scrub.
	# Stale callbacks keep the epoch guard and read_ready guard.
	var structure=data.map(func(r):return [r.name,r.action,r.extra,r.stage])
	var sig=str([art,shape,structure,read_ready(),image])
	if sig!=row_key:
		row_key=sig
		row_epoch+=1
		for old in rows.get_children():
			rows.remove_child(old)
			old.queue_free()
		widgets=[]
		card_details=[]
		card_states=[]
		card_reasons=[]
		priority_buttons=[]
		if data.is_empty():
			var l=Label.new()
			l.text=L10n.t("Нет назначенных воздействий.") if read_ready() or image else L10n.t("Здесь появятся назначения выбранного рисунка.")
			l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(l)
		var stage=-1
		for r in data:
			if stage!=r.stage:
				stage=r.stage
				var heading=Label.new()
				heading.text=STAGES[stage]
				heading.modulate=MINT
				rows.add_child(heading)
			var card=VBoxContainer.new()
			card.add_theme_constant_override("separation",1)
			rows.add_child(card)
			var title=r.name.substr(r.name.find(" · ")+3) if r.name.contains(" · ") else r.name
			var head=HBoxContainer.new()
			card.add_child(head)
			var b=make_button(head,title+("  →" if r.action!="" else ""),open_tool.bind(r.action,r.extra,row_epoch))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text=true
			b.flat=true
			widgets.append(b)
			var status_line=Label.new()
			status_line.clip_text=false # reserve status text width; shrink title first
			head.add_child(status_line)
			card_states.append(status_line)
			var l=Label.new()
			l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			l.modulate=DIM
			card.add_child(l)
			card_details.append(l)
			var why_label=Label.new()
			why_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			card.add_child(why_label)
			card_reasons.append(why_label)
			if r.action=="slide":
				var priority_button=make_button(card,L10n.t("Приоритет и сила"),open_tool.bind("fx",{"token":FX.SEAM},row_epoch))
				priority_buttons.append(priority_button)
			rows.add_child(HSeparator.new())
	for i in data.size():
		var r=data[i]
		var button=widgets[i]
		var tool_msg=msg if route_supported(r.action) else L10n.t("Пока в обычном 2D.")
		if r.get("block","")!="":tool_msg=r.block
		button.disabled=tool_msg!="" or r.action==""
		button.tooltip_text=r.name+"\n"+r.detail+("\n"+r.why if r.why!="" else "")+("\n"+tool_msg if tool_msg!="" else "")
		card_states[i].text=r.state
		card_states[i].modulate=state_color(r.state)
		card_details[i].text=r.detail
		card_reasons[i].text="\n".join(PackedStringArray([r.why,r.get("block","")])).strip_edges()
		card_reasons[i].modulate=GOLD if r.get("block","") or r.state in [WARN,LIMITED] else DIM
		# Keep routine reasons in the tooltip; important limitations remain
		# visible without consuming the entire canvas-side dock.
		card_reasons[i].visible=r.get("block","")!="" or (r.why!="" and r.state in [WARN,LIMITED,OFF,QUIET,MASKED])
	for b in priority_buttons:b.disabled=msg!="" or not route_supported("fx")
	trace.text=""
	if read_ready():
		var parts=[]
		for r in solution.get("trace",[]):parts.append("%s: %s"%[r[0],L10n.t("уступил") if r[2] else str(r[1].snapped(Vector2(0.1,0.1)))])
		if not parts.is_empty():trace.text=L10n.t("Вклад узла до Warp: ")+", ".join(parts)
		if solution.get("warning","")!="":trace.text+=("\n" if trace.text!="" else "")+solution.warning
	trace.visible=not trace.text.is_empty()
	effects.sync(self,layers)
	preview.disabled=not read_ready()
	update_preview_hint()

# The two selected contours are ordered even if the native selection
# contains the same layers in a different order. Never fall back to path 0.
func seam_scope_reason(action) -> String:
	if not host.edit_screen.active or not host.picking.path_intent():return ""
	var j=host.joins
	var b=j.explicit_path(1)
	if j.target_art()!=art or not j.role_path(art,shape,0):
		return L10n.pair("Выберите в Воздействиях первый контур A. Проверьте доступ к A и B.","Select the first path A in Effects. Check access to A and B.")
	if b and b.art==art:
		return L10n.pair("Для шва выберите B на другом слое.","Select B on another layer for this seam.")
	var saved=art.effects.get("slide",{})
	if action=="slide" and b and saved.get("source")==shape.svg_id and (art.slide_guide!=b.art or saved.get("guide")!=b.id):
		return L10n.pair("У A другая направляющая. Выберите только A для правки шва.","A uses a different guide. Select A alone to edit the seam.")
	return ""

func explicit_guide():
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=2 or not selected[0] is Art or not selected[1] is Art:return null
	if art==selected[0]:return selected[1]
	if art==selected[1]:return selected[0]
	return null

func match_pair(p,n,id=""):
	for j in p.item_count:
		var pair=p.get_item_metadata(j)
		if pair is Array and pair[0]==n and (id=="" or pair[1].svg_id==id):
			p.select(j)
			return j
	return -1

func join_signature(r):
	return [r.get("source"),r.get("shape"),r.get("a"),r.get("b"),r.get("c"),r.get("d"),r.get("guide_id")]

func open_tool(action,extra={},epoch=-1):
	if epoch>=0 and epoch!=row_epoch:return
	if action=="" or reason()!="" or not route_supported(action):return
	# An assignment row opens the existing owner through Layers. In particular,
	# opening a shared Warp must not create a new cage on the selected member.
	if extra.has("binding") and (host.edit_screen.active or image_ready()):
		var layers=host.workspace.layers
		var row=extra.binding
		for current in layers.deformers.entries.values():
			if current.mode==row.mode and current.key==row.key and current.owner==row.owner and (art==current.owner or art in current.members):
				layers.deformers.request(layers,current,layers.deformers.OPEN,true)
				return
		schedule()
		return
	if image_ready():return
	var n=art
	var id=shape.svg_id
	var i=clampi(int(anchor.value)-1,0,shape.curve.point_count-1)
	if action=="joins" and extra.has("join_index"):
		var index=int(extra.join_index)
		if index<0 or index>=n.seam_rules.size() or join_signature(n.seam_rules[index])!=extra.get("join_sig",[]):
			schedule()
			return
	if action=="fx" and extra.has("token"):
		if extra.token==FX.SEAM and n.effects.get("slide",{}).get("source")!=id:return
		if extra.token!=FX.SEAM and not FX.ids(n,shape).has(extra.token):return
	var scoped_seam=action in ["slide","joins"] and host.edit_screen.active and host.picking.path_intent() and not extra.has("branch")
	var guide_id=""
	if scoped_seam:
		var why=seam_scope_reason(action)
		if why!="":
			notice.text=why
			notice.show()
			return
		guide_id=host.joins.explicit_path(1).get("id","")
	var other=explicit_guide() if action in ["slide","joins","patch","surface"] else null
	if is_instance_valid(other) and other.figure!=n.figure:
		notice.text=L10n.t("Два рисунка должны принадлежать одной Figure. Папки внутри неё могут быть разными.")
		notice.show()
		return
	var route="fx" if action=="soft" else ("group_keys" if action=="parameter" else action)
	if not host.workspace.layers.guard(route):return
	var existing_warp := false
	if host.edit_screen.active and route == "warp" and art.warp:
		var drawings: Array = host.warp_tool.drawings()
		existing_warp = not drawings.is_empty() and drawings.all(func(a): return a.warp == art.warp)
	# Focusing the inspected Art would turn a contour selection into a layer.
	# Ask the workspace before that happens, including for the Mesh shortcut.
	var scope: String = host.workspace.path_scope_reason("weights" if route == "mesh" else route, existing_warp)
	if not scope.is_empty():
		notice.text = scope
		notice.show()
		return
	effects.overlay.button_pressed=true
	if existing_warp:
		host.workspace.run("warp", true)
		return
	# Explicit card click can focus a member of an inspected group. Merely
	# selecting from the scope list above never changes the scene selection.
	if host.edit_screen.active and route=="bind":
		host.workspace.run("bind")
		return
	if host.edit_screen.active and route in ["fx","slide","seam","linewarp","linebone","physics"]:
		if not host.influences.inspect_member(n):return
	elif host.chosen!=n and not scoped_seam:host.focus(n)
	if action=="nodes":
		host.workspace.run("nodes")
		var nodes=host.nodes
		var idx=n.document.get("shapes",[]).find(shape)
		for j in nodes.picker.item_count:
			if nodes.picker.get_item_metadata(j)==idx:
				nodes.picker.select(j)
				nodes.picker.item_selected.emit(j)
				break
		return
	if action=="parameter":
		var source=source_node(extra.get("token",""))
		if is_instance_valid(source) and host.workspace.desk.has_method("shared_edit"):
			host.workspace.desk.shared_edit(source)
		else:
			notice.text=L10n.t("Источник параметра не найден. Проверьте назначение в Параметрах.")
			notice.show()
		return
	if route=="bind":
		host.workspace.run("bind")
		return
	host.workspace.desk.activate(route)
	var f=host.influences
	if route in ["fx","slide","seam","linewarp","linebone","physics"] and f.panel.is_visible_in_tree():
		f.sync()
		if match_pair(f.shapes,n,id)<0:return
		f.select_shape()
		f.index=i
		if route=="slide":
			if f.has_slide():f.focus_travel()
			elif is_instance_valid(other):match_pair(f.guide,other,guide_id)
		if route=="fx" and extra.has("token"):
			for j in f.row.item_count:
				if f.row.get_item_metadata(j)==extra.token:
					f.row.select(j)
					f.select_row()
		if action=="soft":host.workspace.desk.change_part(3)
		if route in ["seam","linewarp","linebone","physics"]:
			var channel={"seam":"seam","linewarp":"warp","linebone":"bones","physics":"physics"}[route]
			for j in f.heat.target.item_count:
				if f.heat.target.get_item_metadata(j)[0]==channel:
					f.heat.target.select(j)
					f.heat.choose(f,j)
					if not f.heat.button.disabled:f.heat.button.button_pressed=true
					break
		f.inspect()
	elif route=="joins" and host.joins.is_visible_in_tree():
		var j=host.joins
		if extra.has("branch"):
			var fork=n.branch_rules.find_custom(func(r):return r.id==extra.branch)
			if fork>=0:j.select_branch(fork+1)
		elif extra.has("join_index"):
			j.rules.select(extra.join_index+1)
			j.choose(extra.join_index+1)
		else:
			if match_pair(j.sources,n,id)>=0:
				if is_instance_valid(other):match_pair(j.guides,other,guide_id)
				j.limits()
				if j.valid():j.choose(0)
	elif route=="patch" and host.patch_tool.panel.is_visible_in_tree():
		var p=host.patch_tool
		if match_pair(p.source,n,id)>=0:
			p.choose()
			var mask=extra.get("mask",other)
			var rule=extra.get("rule",{})
			if rule.get("fixed",false):p.select_fixed()
			elif is_instance_valid(mask) and match_pair(p.mask,mask,rule.get("mask",""))>=0:p.select_mask()
	if route=="surface" and host.surface.is_visible_in_tree():
		var p=host.surface
		if n.has_surface():
			var leader_i=match_pair(p.leaders,n.surface_target,n.surface_target.relief.shape)
			if leader_i>=0:p.select_leader(leader_i)
			for j in p.decals.item_count:
				if p.decals.get_item_metadata(j)==n:
					p.decals.select(j)
					p.select_decal(j)
					break
		else:
			var leader_i=match_pair(p.leaders,n,id)
			if leader_i>=0:
				p.select_leader(leader_i)
				if host.edit_screen.active and is_instance_valid(other):
					for j in p.decals.item_count:
						if p.decals.get_item_metadata(j)==other and not p.decals.is_item_disabled(j):
							p.decals.select(j)
							p.select_decal(j)
							break
			else:
				p.leaders.select(-1)
				p.leader=null
				p.shape=null
				p.refresh()
				p.status.text=L10n.t("На выбранном контуре нет замкнутой заливки для объёма. Выберите другую явно.")
	if route=="keys" and host.keys.panel.is_visible_in_tree():
		var k=host.keys
		for j in k.track.item_count:
			if k.track.get_item_metadata(j).svg_id==id:
				k.track.select(j)
				k.choose()
				break
	if route in ["fx","slide","seam","linewarp","linebone","physics"]:dock.make_visible()
	schedule()

func assigned_indices():
	var result=[]
	if not read_ready():return result
	var r=art.effects.get("slide",{})
	if r.get("source")==shape.svg_id and r.get("count")==shape.curve.point_count and r.get("index",-1)>=0 and r.index<shape.point_ids.size() and r.get("anchor_id",shape.point_ids[r.index])==shape.point_ids[r.index]:
		result.append(r.index)
	for j in art.seam_rules:
		if j.source==shape.svg_id:
			for id in [j.a,j.b]:
				var idx=shape.point_ids.find(id)
				if idx>=0 and not result.has(idx):result.append(idx)
	return result

# The raw outline is deliberately in screen-space of the current Art. It
# excludes skin, keys, joins, Warp and masks, but not layer/bone transforms.
# Explicitly close the final material segment if the Curve2D omits it.
func raw_outline():
	var c=shape.curve
	var key=[c,c.get_point_count(),shape.closed]
	for i in c.point_count:key.append([c.get_point_position(i),c.get_point_in(i),c.get_point_out(i)])
	if key==source_cache_key:return source_cache_path
	var path=c.tessellate(6,2.0)
	if shape.closed and c.point_count>1 and c.get_point_position(0)!=c.get_point_position(c.point_count-1):
		var segment=Curve2D.new()
		segment.add_point(c.get_point_position(c.point_count-1),Vector2.ZERO,c.get_point_out(c.point_count-1))
		segment.add_point(c.get_point_position(0),c.get_point_in(0))
		var tail=segment.tessellate(6,2.0)
		if tail.size()>1:path.append_array(tail.slice(1))
	source_cache_key=key
	source_cache_path=path
	return path

func preview_geometry():
	if not read_ready() or not art.is_visible_in_tree() or (art.preview_layer!="" and (shape.layers.is_empty() or shape.layers[0]!=art.preview_layer)):return {"source":PackedVector2Array(),"result":[]}
	var result=[]
	var source=PackedVector2Array()
	if preview.selected in [1,3]:
		source=host.canvas_for(art)*shape.matrix*raw_outline()
	if preview.selected in [2,3]:
		var index=art.document.get("shapes",[]).find(shape)
		# Renderer-emitted fill polygons, masked stroke runs and exact tapered
		# ink outlines. Do not draw the full centerline through a hidden interval.
		for path in host.picking.visible_geometry(art):
			if path[3]==index:result.append(path)
	return {"source":source,"result":result}

# Clip dashed stroke work to the viewport, including extreme zoom levels.
func visible_interval(a:Vector2,b:Vector2,rect:Rect2):
	var lo=0.0
	var hi=1.0
	var v=b-a
	for axis in 2:
		if absf(v[axis])<0.000001:
			if a[axis]<rect.position[axis] or a[axis]>rect.end[axis]:return Vector2(-1,-1)
			continue
		var p=(rect.position[axis]-a[axis])/v[axis]
		var q=(rect.end[axis]-a[axis])/v[axis]
		lo=maxf(lo,minf(p,q))
		hi=minf(hi,maxf(p,q))
		if hi<=lo:return Vector2(-1,-1)
	return Vector2(lo,hi)

func draw_preview(overlay):
	if preview.selected<=0:return
	var geometry=preview_geometry()
	for item in geometry.result:
		if item.size()>4:
			host.picking.draw_ink_outline(overlay,item[4],FINAL)
		elif item[0].size()>1:
			var path=item[0].duplicate()
			if item[1] and path[0]!=path[-1]:path.append(path[0])
			overlay.draw_polyline(path,FINAL,2.0,true)
	# Overlay the thin dashed source on top, keeping coincident result visible.
	# Dashed segment drawing is continuous in screen space, independent of
	# tessellation density and zoom; don't add any interactive handles.
	var path=geometry.source
	var phase=0.0
	var rect=Rect2(Vector2.ZERO,overlay.size).grow(2.0)
	for i in range(1,path.size()):
		var a=path[i-1]
		var b=path[i]
		var length=a.distance_to(b)
		if not length>0.000001 or not is_finite(length):continue
		var interval=visible_interval(a,b,rect)
		var start_phase=phase
		phase=fposmod(phase+fposmod(length,10.0),10.0)
		if interval.x<0:continue
		var d=length*interval.x
		var end=length*interval.y
		var dash_phase=fposmod(start_phase+fposmod(d,10.0),10.0)
		while d<end:
			var remaining=maxf(0.000001,(6.0 if dash_phase<6.0 else 10.0)-dash_phase)
			var step=minf(end-d,remaining)
			if step<=0.0000001 or d+step<=d:break
			if dash_phase<6.0:
				overlay.draw_line(a.lerp(b,d/length),a.lerp(b,(d+step)/length),SOURCE,1.3,true)
			d+=step
			if dash_phase+step>=9.9999:dash_phase=0.0
			else:dash_phase+=step

func draw(overlay):
	if not alive or not dock.is_visible_in_tree() or not read_ready():return
	# Live edit controls always win. The comparison is noninteractive and
	# shown in neutral effect inspection (and the regular Nodes view);
	# grouped key drafts and dedicated brushes/cages retain their own overlays.
	if comparison_block_reason()!="":return
	draw_preview(overlay)
	if not rings.button_pressed or host.nodes.toggle.button_pressed:return
	var indices=assigned_indices()
	if indices.is_empty():return
	var marks=[]
	var path=host.canvas_for(art)*shape.matrix*art.contour(shape,marks)
	if path.size()!=marks.size():return
	for i in path.size():
		if absf(marks[i]-roundf(marks[i]))<0.00001 and roundi(marks[i]) in indices:
			overlay.draw_arc(path[i],6.0,0,TAU,24,GOLD,1.3,true)
