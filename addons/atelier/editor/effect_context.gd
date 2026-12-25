@tool
extends RefCounted

# A read-only view over the canonical document, not another effect stack.
const Art=preload("../runtime/art.gd")
const FX=preload("../runtime/effects.gd")
const Param=preload("../runtime/parameter.gd")
const Heat=preload("../runtime/line_heat.gd")
const MINT=Color("69dfc4")
const DIM=Color("aebfd1")
const GOLD=Color("d9b477")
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

func setup(plugin):
	host=plugin
	dock.name="AtelierEffects"
	dock.title="Воздействия"
	dock.dock_icon=host.workspace.icon("Curve")
	dock.default_slot=EditorDock.DOCK_SLOT_RIGHT_UL
	dock.add_child(box)
	menu_button=host.button("Воздействия",show)
	menu_button.icon=host.workspace.icon("Curve")
	menu_button.tooltip_text="Назначения выбранного рисунка, этапы расчёта и переход к инструменту"
	host.workspace.enabled.toggled.connect(func(on):
		menu_button.visible=on
		if not on:dock.close()
		schedule())
	var caption=Label.new()
	caption.text="Объект / контур"
	caption.modulate=MINT
	box.add_child(caption)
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
	anchor.prefix="Узел "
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
			host.update_overlays())
	rings.text="Метки"
	rings.tooltip_text="В режиме Выбор кольца показывают назначенные опоры, даже если воздействие выключено. Не перекрывают ручки редактирования."
	line.add_child(rings)
	rings.toggled.connect(func(_on):host.update_overlays())
	var help=Label.new()
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.text="Откройте эффект или назначьте новый. Магнит — помощь рисованию, не динамическая связь."
	help.modulate=DIM
	box.add_child(help)
	var tools=GridContainer.new()
	tools.columns=2
	box.add_child(tools)
	for pair in [["mesh","Сетка"],["keys","Ключ формы"],["slide","Точечный шов"],["joins","Стык участка"],["seam","Темп. шва"],["warp","Warp"],["linewarp","Темп. Warp"],["linebone","Темп. кости"],["surface","Поверхность"],["patch","Автопатч"]]:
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
		box.add_child(l)
	trace.modulate=DIM
	notice.modulate=GOLD
	var legend=Label.new()
	legend.text="Порядок этапов фиксирован. Приоритеты сравниваются внутри ключей / точечного шва либо внутри стыков, не между Warp и AutoPatch."
	legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	legend.modulate=DIM
	box.add_child(legend)
	host.add_dock(dock)
	alive=true
	for b in [host.group_keys.begin_button,host.group_keys.commit_button,host.group_keys.discard_button,host.group_keys.finish_button]:
		b.pressed.connect(schedule)
	host.group_keys.pose.value_changed.connect(func(_v):schedule())
	dock.visibility_changed.connect(func():
		schedule()
		host.update_overlays())
	schedule()

func make_button(parent,caption,fn):
	var b=Button.new()
	b.text=caption
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func close():
	alive=false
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
			if a is Art and a.owner==scene and not list.has(a) and not a.document.get("shapes",[]).is_empty():list.append(a)
	return list

func refresh():
	queued=false
	if not alive or not dock.is_visible_in_tree() or busy:return
	busy=true
	var next=selected_arts()
	var sig=str(next)
	if sig!=scope_key:
		scope_key=sig
		scope=next
		art_pick.clear()
		for a in scope:
			art_pick.add_item(str(a.name))
			art_pick.set_item_metadata(art_pick.item_count-1,a)
			art_pick.set_item_tooltip(art_pick.item_count-1,str(EditorInterface.get_edited_scene_root().get_path_to(a)))
		var chosen=host.chosen if host.chosen is Art and scope.has(host.chosen) else art
		art_pick.select(scope.find(chosen) if scope.has(chosen) else (0 if scope else -1))
	choose_art(false)
	if host.influences.editing() and host.influences.art==art and host.influences.shape==shape:
		anchor.set_value_no_signal(host.influences.index+1)
	busy=false
	refresh_rows()

func choose_art(update=true):
	var a=art_pick.get_item_metadata(art_pick.selected) if art_pick.selected>=0 else null
	var next=[]
	if is_instance_valid(a):
		next=a.document.get("shapes",[]).filter(func(s):return s.curve and s.curve.point_count>=2)
	var sig=str([a,next])
	if shape_key!=sig:
		var prev=shape.svg_id if is_instance_valid(shape) else ""
		shape_key=sig
		art=a
		shape_pick.clear()
		var idx=-1
		for s in next:
			shape_pick.add_item(str(s.svg_id)+(" · замкнут" if s.closed else " · линия"))
			shape_pick.set_item_metadata(shape_pick.item_count-1,s)
			if s.svg_id==prev:idx=shape_pick.item_count-1
		if next and idx<0:idx=0
		shape_pick.select(idx)
	choose_shape(update)

func choose_shape(update=true):
	var next=shape_pick.get_item_metadata(shape_pick.selected) if shape_pick.selected>=0 else null
	var changed=next!=shape
	shape=next
	anchor.max_value=maxi(1,shape.curve.point_count) if is_instance_valid(shape) and shape.curve else 1
	anchor.editable=is_instance_valid(shape)
	if changed:anchor.set_value_no_signal(1)
	if update:refresh_rows()
	host.update_overlays()

func read_ready():
	if not is_instance_valid(art) or not art.is_inside_tree() or art.owner!=EditorInterface.get_edited_scene_root() or not is_instance_valid(shape) or not shape.curve or not art.document.get("shapes",[]).has(shape):return false
	return EditorInterface.get_selection().get_selected_nodes().any(func(n):return is_instance_valid(n) and (n==art or n.is_ancestor_of(art)))

func reason():
	if not read_ready():return "Выберите рисунок или папку с рисунками."
	if not host.workspace.layers.pose_lock_reason().is_empty():return "Правится поза: назначения только для чтения. Завершите ключ, чтобы редактировать воздействия."
	if host.workspace.layers.protected(art):return "Слой скрыт или защищён. Назначения только для чтения."
	return ""

func add(name,detail,action="",extra={}):
	var r={"name":name,"detail":detail,"action":action,"extra":extra}
	data.append(r)
	return r

func shape_of(n,id):
	if not is_instance_valid(n) or not n is Art or not n.is_inside_tree():return null
	for s in n.document.get("shapes",[]):
		if s.svg_id==id and s.curve:return s
	return null

func guide_name(n,id):
	var s=shape_of(n,id)
	if not s or n.figure!=art.figure:return "направляющая потеряна"
	return str(n.name)+" / "+str(id)

func map_detail(channel,index):
	var m=Heat.get_map(art,shape,channel)
	var stored=art.effects.get(Heat.storage(channel),{}).has(shape.svg_id)
	if m.is_empty():return "топология изменилась" if stored else ""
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
		return ", ".join(text)+" · креплений %d"%pins
	var rule=art.effects.get("slide",{})
	var at=rule.index if channel=="seam" and rule.get("source")==shape.svg_id and rule.get("count")==shape.curve.point_count and rule.get("index",-1)>=0 and rule.index<shape.curve.point_count else -1
	return "%d%% у узла · креплений %d"%[roundi(100*Heat.weight(m,index,at)),pins]

func add_heat(channel,index,effective,action,name):
	var detail=map_detail(channel,index)
	if detail!="":
		if channel=="physics" and not art.effects.get("line_split",{}).has(shape.svg_id) and not art.effects.get("line_physics",{}).has(shape.svg_id):detail+=" · унаследована от карты шва"
		add(name,detail+(" · действует" if effective else " · подготовлена (нет активного воздействия)"),action)
	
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
	var msg=" · параметр «%s»"%param_name(id)
	if id!=Param.MANUAL and not is_instance_valid(source_node(id)):msg+=" (источник потерян)"
	if channel_owners(kind).size()>1:msg+=" · конфликт назначений"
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

func inspect_data():
	data=[]
	if not read_ready():return
	var i=clampi(int(anchor.value)-1,0,shape.curve.point_count-1)
	var n=art
	while n and n!=art.figure:
		if n.has_method("rebase") and is_instance_valid(n.get("driver")):add("1 · Кость",str(n.name)+" → "+str(n.driver.name),"bind")
		n=n.get_parent()
	var skin=art.skin_owner()
	if skin and skin.field:add("1 · Сетка костей","%s · костей %d · %s"%[skin.name,skin.field.order.size(),"готова" if skin.field.valid else "нужна проверка"],"mesh")
	add_heat("bones",i,skin!=null and skin.field.valid,"linebone","1 · Температура костей")
	if not art.parameters.is_empty():art.refresh_values()
	for token in FX.ids(art,shape):
		var r=FX.settings(art,shape,token)
		var p=art.parameters[token]
		var value=art.values.get(token,0.0)
		var unit="°" if source_node(str(token)) is Bone2D else "%"
		add("2 · "+param_name(token),("%s · %s%d%s · приоритет %d · сила %d%% · %s"%["вкл" if r.enabled else "выкл","+" if value>0 else "",roundi(value),unit,r.priority,roundi(r.strength),"смесь" if r.mix else "сложение"]),"fx",{"token":token})
	for token in art.parameters:
		var p=art.parameters[token]
		for kind in p.get("channels",{}):
			if kind not in ["warp","slide"]:continue
			var current=channel_value(kind,art.slide_position if kind=="slide" else 100.0)
			var state=" · выбранное назначение" if channel_owner(kind)==str(token) else " · уступает другому назначению"
			if token!=Param.MANUAL and not is_instance_valid(source_node(str(token))):state=" · источник потерян"
			add("Параметр · "+param_name(token),"%s · итог %.1f%% · ключей %d"%["Ход шва" if kind=="slide" else "Сила Warp",current,p.channels[kind].get("samples",{}).size()]+state,"parameter",{"token":str(token)})
	var slide=art.effects.get("slide",{})
	var has_slide=slide.get("source")==shape.svg_id
	var live_slide=false
	if has_slide:
		var id_ok=slide.get("index",-1)>=0 and slide.index<shape.curve.point_count and slide.get("count")==shape.curve.point_count and shape.point_ids.size()==shape.curve.point_count and slide.get("anchor_id",shape.point_ids[slide.index])==shape.point_ids[slide.index]
		var guide=guide_name(art.slide_guide,slide.guide)
		live_slide=id_ok and slide.enabled and slide.strength>0 and slide.mode!=2 and is_instance_valid(art.slide_guide) and shape_of(art.slide_guide,slide.guide)!=null and FX.safe(art,art.slide_guide)
		var details="%s · узел %d → %s\nсила %d%% · приоритет %d"%["вкл" if slide.enabled else "выкл",slide.index+1,guide,roundi(slide.strength),slide.priority]
		if not id_ok:details+=" · узел изменён"
		if live_slide and slide.mode in [FX.POINT,FX.ZONE,FX.MESH]:
			var info=FX.solve(art,shape,slide.index)
			if not info.warning.is_empty():details+=" · "+info.warning;live_slide=false
		if slide.mode in [1,2]:details+=" · ход %.1f%%"%channel_value("slide",art.slide_position)
		if slide.mode==FX.ZONE:
			if slide.get("paired",false):
				details+=" · парная зона · податливость %.0f/%.0f%%"%[slide.get("source_mobility",100.0),slide.get("target_mobility",100.0)]
			else:details+=" · внутри свободно, направляющая неподвижна"
		if slide.mode in [1,2]:details+=channel_status("slide")
		add("2 · "+["Точечный шов","Скользящий шов","Контакт целых форм","Узел → узел","Свободная зона","Крепление внутри сетки"][clampi(slide.mode,0,5)],details,"slide")
	var pair=FX.contact_plan(art) if FX.has_contact(art) else {}
	if pair.get("target")==art and pair.get("target_id")==shape.svg_id:
		var relation="Опора · "+str(pair.source.name) if is_instance_valid(pair.get("source")) else "Опора"
		var note="Парная поправка · источник задаёт податливость обеих сторон"
		if pair.get("warning","")!="":note=pair.warning
		add("2 · "+relation,note,"seam")
		live_slide=pair.get("warning","")=="" and pair.get("contact",false)
	add_heat("seam",i,live_slide,"seam","2 · Температура шва")
	var soft=art.soft_settings.get(shape.svg_id,{})
	if not soft.is_empty():add("3 · Мягкий контур","%s · упругость %d%% · затухание %.1f"%["вкл" if art.dynamic(shape) else "выкл",roundi(soft.get("elastic",0.0)*100),soft.get("damping",0.0)],"soft")
	add_heat("physics",i,art.dynamic(shape),"physics","3 · Температура мягкого контура")
	if art.warp:
		var grid=art.warp.grid
		var text="Опора: "+(str(art.warp_space.name) if is_instance_valid(art.warp_space) else "потеряна")
		if not grid.is_empty():text+=" · %d × %d"%[grid.x.size(),grid.y.size()]
		text+=" · "+("деформирует" if art.has_warp() else "решётка без изгиба")
		if art.warp.limited:text+=" · линейный запасной режим"
		text+=" · сила %.1f%%"%channel_value("warp",100.0)
		text+=channel_status("warp")
		add("4 · Warp",text,"warp")
	add_heat("warp",i,art.has_warp(),"linewarp","4 · Температура Warp")
	if not art.relief.is_empty():add("5 · Поверхность","%s · высота %d"%["вкл" if art.relief.get("enabled",true) else "выкл",roundi(art.relief.get("height",0))],"surface")
	if is_instance_valid(art.surface_target):add("5 · Наложение",str(art.surface_target.name)+" · "+("готово" if art.has_surface() else "неактивно"),"surface")
	var refs=art.seam_guides
	for k in art.seam_rules.size():
		var r=art.seam_rules[k]
		if r.source!=shape.svg_id:continue
		var g=refs[k] if k<refs.size() else null
		add("6 · Стык участка","%s · узлы %d → %d\n%s · приоритет %d"%["вкл" if r.enabled else "выкл",shape.point_ids.find(r.a)+1,shape.point_ids.find(r.b)+1,guide_name(g,r.shape),r.priority],"joins",{"join_index":k,"join_sig":join_signature(r)})
	if not art.patch_rule.is_empty() and art.patch_rule.get("source")==shape.svg_id:
		var r=art.patch_rule
		var text="%s · %s\nобласть %s · участков %d"%["вкл" if r.enabled else "выкл","штрих + заливка" if r.get("band",false) else "штрих",guide_name(art.patch_mask,r.mask),r.spans.size()]
		if not art.masked(shape) and r.enabled:text+=" · нет допустимой разметки"
		add("7 · Автопатч",text,"patch")

func refresh_rows():
	if not alive:return
	inspect_data()
	var msg=reason()
	for a in actions:
		actions[a].disabled=msg!="" or (a=="joins" and read_ready() and not shape.closed)
		actions[a].tooltip_text=msg if msg!="" else ("Стык участка принимает замкнутый исходный контур. Для свободной линии нужен точечный шов." if a=="joins" and read_ready() and not shape.closed else "")
	notice.text=msg
	notice.visible=not msg.is_empty()
	var sig=str([art,shape,data,msg])
	if sig!=row_key:
		row_key=sig
		row_epoch+=1
		for old in rows.get_children():
			rows.remove_child(old)
			old.queue_free()
		widgets=[]
		if data.is_empty():
			var l=Label.new()
			l.text="Нет назначенных воздействий." if read_ready() else "Здесь появятся назначения выбранного рисунка."
			l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(l)
		for r in data:
			var card=VBoxContainer.new()
			rows.add_child(card)
			var b=make_button(card,r.name+"  →",open_tool.bind(r.action,r.extra,row_epoch))
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text=true
			b.flat=true
			b.disabled=msg!=""
			b.tooltip_text=r.detail
			widgets.append(b)
			var l=Label.new()
			l.text=r.detail
			l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			l.modulate=DIM
			card.add_child(l)
			if r.action=="slide":
				var priority_button=make_button(card,"Приоритет и сила",open_tool.bind("fx",{"token":FX.SEAM},row_epoch))
				priority_button.disabled=msg!=""
			rows.add_child(HSeparator.new())
	trace.text=""
	if read_ready():
		var i=clampi(int(anchor.value)-1,0,shape.curve.point_count-1)
		var result=FX.solve(art,shape,i)
		var parts=[]
		for r in result.trace:parts.append("%s: %s"%[r[0],"уступил" if r[2] else str(r[1].snapped(Vector2(0.1,0.1)))])
		if not parts.is_empty():trace.text="Вклад в узел (до Warp): "+", ".join(parts)
		if result.warning!="":trace.text+="\n"+result.warning
	trace.visible=not trace.text.is_empty()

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
	if action=="" or reason()!="":return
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
	var other=explicit_guide() if action in ["slide","joins","patch"] else null
	if is_instance_valid(other) and other.figure!=n.figure:
		notice.text="Два рисунка должны принадлежать одной Figure. Папки внутри неё могут быть разными."
		notice.show()
		return
	var route="fx" if action=="soft" else ("group_keys" if action=="parameter" else action)
	if not host.workspace.layers.guard(route):return
	# Explicit card click can focus a member of an inspected group. Merely
	# selecting from the scope list above never changes the scene selection.
	if host.chosen!=n:host.focus(n)
	if action=="parameter":
		var source=source_node(extra.get("token",""))
		if is_instance_valid(source) and host.workspace.desk.has_method("shared_edit"):
			host.workspace.desk.shared_edit(source)
		else:
			notice.text="Источник параметра не найден. Проверьте назначение в Параметрах."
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
		if route=="slide" and is_instance_valid(other):match_pair(f.guide,other)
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
		if extra.has("join_index"):
			j.rules.select(extra.join_index+1)
			j.choose(extra.join_index+1)
		else:
			if match_pair(j.sources,n,id)>=0:
				if is_instance_valid(other):match_pair(j.guides,other)
				j.limits()
				if j.valid():j.choose(0)
	elif route=="patch" and host.patch_tool.panel.is_visible_in_tree():
		var p=host.patch_tool
		if match_pair(p.source,n,id)>=0:
			p.choose()
			if is_instance_valid(other) and match_pair(p.mask,other)>=0:p.select_mask()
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
			if leader_i>=0:p.select_leader(leader_i)
			else:
				p.leaders.select(-1)
				p.leader=null
				p.shape=null
				p.refresh()
				p.status.text="На выбранном контуре нет замкнутой заливки для объёма. Выберите другую явно."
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

func draw(overlay):
	if not alive or not rings.button_pressed or not dock.is_visible_in_tree() or not read_ready():return
	if host.group_keys.active or host.keys.editing() or host.workspace.key_held() or host.influences.editing() or host.patch_tool.editing() or host.weights.editing() or host.nodes.toggle.button_pressed or host.pen.enabled.button_pressed or host.warp_tool.active:return
	var indices=assigned_indices()
	if indices.is_empty():return
	var marks=[]
	var path=art.get_viewport_transform()*art.global_transform*shape.matrix*art.contour(shape,marks)
	if path.size()!=marks.size():return
	for i in path.size():
		if absf(marks[i]-roundf(marks[i]))<0.00001 and roundi(marks[i]) in indices:
			overlay.draw_arc(path[i],6.0,0,TAU,24,GOLD,1.3,true)
