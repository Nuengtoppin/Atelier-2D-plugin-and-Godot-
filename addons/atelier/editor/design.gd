@tool
extends RefCounted

const Art=preload("../runtime/art.gd")
const Param=preload("../runtime/parameter.gd")
const FX=preload("../runtime/effects.gd")
const MINT=Color("69dfc4")
const DIM=Color("aebfd1")
var host
var dock=EditorDock.new()
var box=VBoxContainer.new()
var rows=VBoxContainer.new()
var scope
var info
var note
var snapshot
var topic
var nav={}
var tools={}
var fx_mode=0
var part=[]
var open_button
var widgets={}
var saved={}
var queued=false
var alive=false
var drag=""
var signature=""
var visible_tracks=[]
var shared_box=VBoxContainer.new()
var shared_widgets={}
var shared_signature=""
var shared_drag={}
var shared_source_list=[]
var scale=1.0

func menu(caption,entries):
	var b=MenuButton.new()
	b.text=caption+" ▾"
	host.menu.add_child(b)
	var p=b.get_popup()
	for a in entries:
		if a.size()==1:p.add_separator(a[0])
		else:p.add_item(a[0])
	p.index_pressed.connect(func(i):activate(entries[i][1]))

func toolbar(plugin):
	host=plugin
	scale=EditorInterface.get_editor_scale()
	open_button=host.button("Параметры",show_dock)
	open_button.icon=host.workspace.icon("Animation")
	menu("Форма",[["Узлы контура","nodes"],["Перо","pen"],["Рамка","frame"],["Создать общую решётку Warp","warp"],["Сетка и веса","weights"],["Поверхность рисунка","surface"],["Проверить документ","document"]])
	menu("Температура",[["Сетка"],["Веса костей","mesh"],["Линия"],["Шов","seam"],["Действие Warp","linewarp"],["Вес кости","linebone"],["Физика","physics"]])
	menu("Связи",[["Влияния и приоритеты","fx"],["Скользящий шов","slide"],["Стыки","joins"],["Автопатч","patch"]])
	menu("Движение",[["Ключи формы","keys"],["Групповой ключ","group_keys"],["Клипы по времени","clips"],["Поле XY","xy"],["Моторчики и кривые","motors"]])

func enabled_changed(on):
	open_button.visible=on
	if alive and not on:dock.close()

func activate(id):
	var w=host.workspace
	if id=="fx" and (host.keys.editing() or w.key_held()):
		w.run("fx")
		return
	if not w.layers.guard(id):return
	if id=="xy":
		w.run("clips")
		host.clips.open_pad()
		dock.make_visible()
		schedule()
		return
	if id=="mesh":
		w.run("weights")
		if not host.weights.paint.disabled:host.weights.paint.button_pressed=true
		return
	if id in ["seam","linewarp","linebone","physics","fx","slide"]:
		w.run("fx")
		var f=host.influences
		f.sync()
		change_part(0 if id=="fx" else (1 if id=="slide" else 2))
		dock.make_visible()
		if not f.ready():return
		f.edit.button_pressed=true
		if id=="slide" or id=="fx":return
		var h=f.heat
		var key={"seam":"seam","linewarp":"warp","linebone":"bones","physics":"physics"}[id]
		for i in h.target.item_count:
			if h.target.get_item_metadata(i)[0]==key:
				h.target.select(i)
				h.choose(f,i)
				if not h.button.disabled:h.button.button_pressed=true
				else:f.hint.text="Карта недоступна для этого контура. Проверьте тип шва и привязку."
				return
		f.hint.text="Для веса линии нужна сетка с двумя или более костями."
		return
	if id=="keys":dock.make_visible()
	w.run(id)

func show_dock():
	host.workspace.enabled.button_pressed=true
	dock.make_visible()
	# Returning from a motor/clip stops its preview. Otherwise opening the
	# dock is inspection only; it need not interrupt a drawing gesture.
	if is_instance_valid(host.rig.root) and (host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree()):host.workspace.run("keys")
	schedule()

func button(parent,caption,tip,fn):
	var b=Button.new()
	b.text=caption
	b.tooltip_text=tip
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func label(parent,caption):
	var l=Label.new()
	l.text=caption
	l.clip_text=true
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func setup():
	partition(host.influences)
	dock.name="AtelierParameters"
	dock.title="Параметры"
	dock.dock_icon=host.workspace.icon("Animation")
	dock.default_slot=EditorDock.DOCK_SLOT_RIGHT_UL
	dock.add_child(box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	scope=button(bar,"Все","Переключить между всей фигурой и выделенной веткой",toggle_scope)
	scope.toggle_mode=true
	scope.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	snapshot=button(bar,"Снимок","Запомнить видимые значения до закрытия проекта. Стрелка у строки вернёт одно значение.",remember)
	snapshot.icon=host.workspace.icon("Camera2D")
	var jump=HBoxContainer.new()
	box.add_child(jump)
	button(jump,"1D / ключи","Открыть назначение ключей и дорожки",activate.bind("keys"))
	button(jump,"Группа","Один угол или ползунок для нескольких рисунков",activate.bind("group_keys"))
	button(jump,"XY","Поле 2D (две оси)",activate.bind("xy"))
	button(jump,"Мотор","Открыть моторчики и кривые",activate.bind("motors"))
	info=label(box,"")
	info.add_theme_color_override("font_color",MINT)
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size=Vector2(205,80)*scale
	box.add_child(scroll)
	var sheet=VBoxContainer.new()
	sheet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(sheet)
	sheet.add_child(shared_box)
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sheet.add_child(rows)
	rows.add_theme_constant_override("separation",1)
	note=label(box,"")
	note.add_theme_color_override("font_color",DIM)
	note.add_theme_font_size_override("font_size",int(13*scale))
	host.add_dock(dock)
	alive=true
	dock.visibility_changed.connect(schedule)
	schedule()
	if "--design" in OS.get_cmdline_user_args():open_scene.call_deferred()

func close():
	cancel_shared_drag()
	alive=false
	host.remove_dock(dock)
	dock.queue_free()
	host=null

func open_scene():
	for i in 45:
		if not alive:return
		await host.get_tree().process_frame
	if not alive:return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--design-scene="):continue
		var path="res://"+arg.get_slice("=",1).get_file()
		if not path.ends_with(".tscn") or not FileAccess.file_exists(path):return
		EditorInterface.open_scene_from_path(path)
		for i in 4:
			if not alive:return
			await host.get_tree().process_frame
		if not alive or not EditorInterface.get_edited_scene_root() or EditorInterface.get_edited_scene_root().scene_file_path!=path:return
	var scene=EditorInterface.get_edited_scene_root()
	if not scene:return
	EditorInterface.set_main_screen_editor("2D")
	var art=null
	for n in scene.find_children("*","Node2D",true,false):
		if n is Art and n.parameters:
			art=n
			break
	if art:
		host.focus(art)
		show_dock()
		if "--influence" in OS.get_cmdline_user_args():activate("fx")
	elif scene.has_node("Figure"):
		host.focus(scene.get_node("Figure"))
		if "--field" in OS.get_cmdline_user_args():activate("xy")
	if "--design-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://design_check.gd"):
		load("res://design_check.gd").check(host)

func toggle_scope():
	schedule()

func schedule():
	if alive and not queued:
		queued=true
		refresh.call_deferred()

func gather():
	var all=[]
	var root=host.rig.root
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if not is_instance_valid(root) and selected:
		root=selected[0]
		while root and not root.has_meta("atelier_group"):root=root.get_parent()
	if not is_instance_valid(root) or not root.is_inside_tree():return all
	for n in root.find_children("*","Node2D",true,false):
		if not n is Art or n.figure!=root:continue
		for token in n.parameters:
			var p=n.parameters[token]
			if token!=Param.MANUAL and not Param.find_source(root,str(token)) is Bone2D:continue
			var ok=not scope.button_pressed
			for s in selected:
				if s==n or s.is_ancestor_of(n) or (s is Bone2D and s.get_meta(Param.ID,"")==token):ok=true
			if not ok:continue
			for shape in p.tracks:
				var key=str([n.get_instance_id(),token,shape])
				all.append({"key":key,"node":n,"token":token,"shape":shape,"title":p.title,"manual":token==Param.MANUAL})
	return all

func raw(t):
	if t.manual:return t.node.manual_value
	var root=t.node.figure
	if is_instance_valid(root):
		for b in root.find_children("*","Bone2D",true,false):
			if b.get_meta(Param.ID,"")==t.token:return Param.angle(b)
	return null

func remember():
	for t in visible_tracks:
		if not is_instance_valid(t.node):continue
		var v=raw(t)
		if v!=null:saved[t.key]=v
	schedule()

func select_track(t):
	if host.group_keys.active:
		host.workspace.layers.status.text=host.group_keys.lock_reason()
		return false
	if host.workspace.key_held():
		host.workspace.layers.status.text="Сначала вернитесь к ключу или завершите режим. Параметры здесь только для просмотра."
		return false
	if not is_instance_valid(t.node) or not t.node.is_inside_tree() or host.workspace.layers.protected(t.node):return false
	var k=host.keys
	if not is_instance_valid(host.rig.root):host.focus(t.node)
	if not k.panel.is_visible_in_tree():host.workspace.run("keys")
	if not k.panel.is_visible_in_tree():return false
	k.rebuild_overview()
	for i in range(1,k.overview.item_count):
		var data=k.overview.get_item_metadata(i)
		if data[0]==t.node and data[1]==t.token and data[2]==t.shape:
			if k.overview.selected!=i or not k.bound() or host.chosen!=t.node:k.jump(i)
			if not k.bound() or k.id!=t.token or k.art!=t.node or k.shape.svg_id!=t.shape:return false
			k.edit.button_pressed=true
			return true
	return false

func start(t):
	if drag!="" or not select_track(t):return
	drag=t.key
	host.keys.initial=host.keys.read_raw()
	host.keys.scrub=true

func adjust(v,t):
	if drag=="" and not select_track(t):return
	if drag!="" and drag!=t.key:return
	var k=host.keys
	if k.bound() and k.art==t.node and k.id==t.token and k.shape.svg_id==t.shape:k.set_angle(v)

func finish(_changed,t):
	if drag==t.key:
		host.keys.finish_scrub()
		drag=""
		schedule()

func revert(t):
	if not saved.has(t.key) or not select_track(t):return
	var k=host.keys
	var x=saved[t.key]
	if t.manual:host.change(t.node,"manual_value",t.node.manual_value,x,"Вернуть значение параметра")
	else:host.change(k.bone,"rotation",k.bone.rotation,k.bone.rest.get_rotation()+deg_to_rad(x),"Вернуть угол")
	host.rig.solve()
	k.refresh()

func play(t):
	if not host.workspace.layers.guard("motors"):return
	if not select_track(t):return
	host.keys.edit.button_pressed=false
	host.motors.request=[t.node,"manual" if t.manual else "angle/"+str(t.token)]
	host.workspace.run("motors")
	host.motors.command("play",-2)

func reset_rows():
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	widgets.clear()

func add_track(t):
	var group=VBoxContainer.new()
	rows.add_child(group)
	group.add_theme_constant_override("separation",0)
	var row=HBoxContainer.new()
	row.add_theme_constant_override("separation",1)
	group.add_child(row)
	var title=button(row,t.title,str(t.node.name)+" / "+t.shape+" · открыть дорожку",select_track.bind(t))
	title.flat=true
	title.clip_text=true
	title.alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x=89*scale
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size",int(13*scale))
	var slider=HSlider.new()
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.min_value=-100 if t.manual else -180
	slider.max_value=-slider.min_value
	slider.step=1
	slider.tick_count=3
	slider.tooltip_text="Поза · в центре основа. Перетащите для изменения."
	slider.drag_started.connect(start.bind(t))
	slider.value_changed.connect(adjust.bind(t))
	slider.drag_ended.connect(finish.bind(t))
	group.add_child(slider)
	var value=Label.new()
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x=43*scale
	value.add_theme_font_size_override("font_size",int(13*scale))
	row.add_child(value)
	var undo=button(row,"↶","Вернуть это значение из снимка",revert.bind(t))
	undo.custom_minimum_size.x=30*scale
	undo.flat=true
	var run=button(row,"","Открыть моторчик и проиграть",play.bind(t))
	run.icon=host.workspace.icon("Play")
	run.flat=true
	widgets[t.key]=[title,slider,value,undo,run]

func select_fx(i):
	var f=host.influences
	if i>=f.row.item_count:return
	change_part(0)
	f.row.select(i)
	f.select_row()

func stack(f):
	var list=[]
	var tokens=[]
	if f.ready():
		for i in f.row.item_count:
			var id=f.row.get_item_metadata(i)
			var r=FX.settings(f.art,f.shape,id)
			var name="Шов" if id==FX.SEAM else f.art.parameters[id].title
			list.append([name,r.priority,r.strength,r.enabled,id==f.token])
			tokens.append(id)
	info.text="Влияния  ·  узел "+str(f.index+1) if f.ready() else "Выберите рисунок"
	note.text="Выбор строки → правка внизу"
	var sig="fx"+str([tokens,list])
	if signature==sig:return
	signature=sig
	reset_rows()
	if not list:
		label(rows,"Нет коррекций или шва")
		return
	var title=label(rows,"Источник  ·  приоритет  ·  сила")
	title.add_theme_font_size_override("font_size",int(13*scale))
	title.modulate=DIM
	for i in list.size():
		var a=list[i]
		var line=HBoxContainer.new()
		rows.add_child(line)
		var b=button(line,a[0],"Выбрать для правки",select_fx.bind(i))
		b.clip_text=true
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.flat=not a[4]
		var priority=Label.new()
		priority.custom_minimum_size.x=43*scale
		priority.text=str(int(a[1]))
		line.add_child(priority)
		var weight=Label.new()
		weight.custom_minimum_size.x=52*scale
		weight.text=str(int(a[2]))+"%" if a[3] else "Выкл"
		line.add_child(weight)
		if a[4]:line.modulate=MINT
		elif not a[3]:line.modulate=DIM
	var caption=label(rows,"Вклад в выбранную точку")
	caption.modulate=DIM
	for j in 4:
		var l=label(rows,"")
		l.add_theme_font_size_override("font_size",int(13*scale))
		widgets[j]=l

func refresh():
	queued=false
	if not alive:return
	update_nav()
	if not dock.is_visible_in_tree():return
	var f=host.influences
	var fx=f.panel.is_visible_in_tree()
	var xy=host.clips.is_visible_in_tree() and host.clips.pad.active()
	scope.get_parent().visible=not fx and not xy
	shared_box.visible=not xy
	if not xy:refresh_shared()
	if xy:
		poses(host.clips)
		return
	if fx:
		stack(f)
		if f.ready() and widgets:
			f.art.refresh_values()
			var trace=FX.solve(f.art,f.shape,f.index).trace
			for i in widgets:
				var l=widgets[i]
				l.visible=i<trace.size()
				if not l.visible:continue
				var t=trace[i]
				l.text=str(t[0])+"   "+("уступил" if t[2] else str(t[1].snapped(Vector2(0.1,0.1))))
				l.tooltip_text=l.text
				l.modulate=Color("f7bb78") if t[2] else MINT
		return
	if drag=="":visible_tracks=gather()
	var keys=[]
	for t in visible_tracks:keys.append(t.key)
	var sig="params"+str(keys)
	if sig!=signature:
		signature=sig
		reset_rows()
		for t in visible_tracks:add_track(t)
	var k=host.keys
	var preview=host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree()
	var held=host.workspace.key_held()
	scope.text=("Выбор" if scope.button_pressed else "Все")+"  ·  "+str(keys.size())
	snapshot.disabled=preview or held or not keys
	info.text="Ключ приостановлен · только чтение" if host.workspace.key_held() else ("Просмотр  ·  текущая поза" if preview else "Параметры фигуры")
	note.text="Выберите рисунок с ключами" if not keys else "Имя → ключи     ▶ → моторчик"
	if preview:note.text="Ключи формы  →  выход"
	for t in visible_tracks:
		if not is_instance_valid(t.node):continue
		var controls=widgets[t.key]
		var x=raw(t)
		var active=k.bound() and k.art==t.node and k.id==t.token and k.shape.svg_id==t.shape
		var unit="%" if t.manual else "°"
		if active and not preview and not held:
			info.text=("Вручную" if t.manual else str(k.bone.name))+"   →   "+t.title
		controls[0].text=t.title
		controls[0].modulate=MINT if active else Color.WHITE
		controls[0].flat=not active
		var blocked=host.workspace.layers.protected(t.node)
		controls[0].disabled=held or blocked
		controls[1].editable=x!=null and not preview and not held and not blocked
		controls[4].disabled=x==null or held or blocked
		if x!=null and t.key!=drag and not preview:controls[1].set_value_no_signal(x)
		if not preview:controls[2].text=str(roundi(x))+unit if x!=null else "?"
		controls[2].modulate=MINT if active else DIM
		controls[3].disabled=x==null or not saved.has(t.key) or is_equal_approx(x,saved[t.key]) or preview or held or blocked
		if saved.has(t.key):
			controls[3].tooltip_text="Вернуть "+str(snappedf(saved[t.key],0.01))+unit
			if not preview:note.text="↶  Вернуть значение из снимка"
	if held:note.text="↶ К ключу — продолжить. В основу — выйти. Здесь значения только для чтения."
	info.tooltip_text=info.text
	note.tooltip_text=note.text
	if preview:meter()

func navigation(bottom):
	var bar=HBoxContainer.new()
	bottom.add_child(bar)
	topic=label(bar,"Atelier 2D")
	topic.modulate=MINT
	for a in [["keys","Ключи формы"],["group_keys","Групповой ключ"],["clips","Клип"],["motors","Моторчики"],["fx","Влияния"]]:
		nav[a[0]]=button(bar,a[1],a[1],activate.bind(a[0]))
		nav[a[0]].toggle_mode=true
		nav[a[0]].flat=true

func update_nav():
	var w=host.workspace
	if not w.pages.is_visible_in_tree() or not w.pages.get_current_tab_control():return
	var current=w.pages.get_current_tab_control()
	var modes={"keys":host.keys.panel,"group_keys":host.group_keys.panel,"clips":host.clips,"motors":host.motors,"fx":host.influences.panel}
	for id in nav:
		var on=current==modes[id]
		nav[id].set_pressed_no_signal(on)
		nav[id].flat=not on
		nav[id].modulate=MINT if on else Color.WHITE
	var title=str(current.name)
	if current==host.keys.panel:
		var k=host.keys
		title="Ключи формы"
		if k.bound():
			var source="Вручную" if k.id==Param.MANUAL else str(k.bone.name)
			title=source+"   →   "+str(k.art.parameters[k.id].title)+"   ·   "+str(k.shape.svg_id)
	if current==host.clips:title="Поле XY" if host.clips.source.selected==1 else "Клип по времени"
	if current==host.motors:title="Моторчики   ·   предпросмотр"
	if current==host.influences.panel:title="Влияния   ·   "+["Приоритеты","Шов","Температура","Мягкий контур"][fx_mode]
	topic.text="  "+title
	topic.tooltip_text=title

func change_part(i):
	var f=host.influences
	if i!=2:f.heat.stop(f)
	if i!=3:f.soft.stop()
	fx_mode=i
	for j in part.size():
		part[j].set_pressed_no_signal(i==j)
		part[j].flat=i!=j
		part[j].modulate=MINT if i==j else Color.WHITE
	for c in tools.slide:c.visible=i==1
	tools.rule.visible=i==0
	tools.brush.visible=i==2
	tools.soft.visible=i==3
	if f.ready():f.inspect()
	schedule()

func partition(f):
	var bar=HBoxContainer.new()
	f.panel.add_child(bar)
	f.panel.move_child(bar,0)
	for c in [f.shapes,f.edit]:c.reparent(bar,false)
	var gap=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	for s in ["Приоритеты","Шов","Температура","Мягкий контур"]:
		var b=button(bar,s,s,change_part.bind(part.size()))
		b.toggle_mode=true
		part.append(b)
	tools={"slide":[f.guide.get_parent(),f.lo.get_parent()],"rule":f.priority.get_parent(),"brush":f.heat.target.get_parent(),"soft":f.soft.active.get_parent()}
	change_part(0)

func meter():
	if not alive or not dock.is_visible_in_tree() or not signature.begins_with("params"):return
	for t in visible_tracks:
		if not widgets.has(t.key) or not is_instance_valid(t.node):continue
		var v=t.node.values.get(t.token,0.0)
		var c=widgets[t.key]
		c[1].set_value_no_signal(v)
		c[2].text=str(roundi(v))+("%" if t.manual else "°")

func poses(c):
	var points=[]
	for i in c.stops.item_count:
		if c.stops.get_item_metadata(i) is Vector2:points.append(c.stops.get_item_metadata(i))
	var pos=Vector2(c.x.value,c.y.value)
	info.text="Поле XY    ·    X %d    Y %d"%[pos.x,pos.y]
	note.text="Выбор позы не меняет ключи"
	var sig="xy"+str([c.selected,c.targets.selected,points])
	if sig!=signature:
		signature=sig
		reset_rows()
		var name=label(rows,c.targets.get_item_text(c.targets.selected))
		name.tooltip_text=name.text
		name.modulate=DIM
		if not points:
			label(rows,"Нет поз. Создайте сетку 3×3.")
			return
		var order=points.duplicate()
		order.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
		var grid=GridContainer.new()
		grid.columns=3 if points.size()==9 else 2
		rows.add_child(grid)
		for p in order:
			var b=button(grid,"%d, %d"%[p.x,p.y],"Выбрать позу "+str(p),c.jump.bind(points.find(p)))
			b.add_theme_font_size_override("font_size",int(12*scale))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.clip_text=true
			b.custom_minimum_size.y=36*scale
			b.toggle_mode=true
			widgets[p]=b
		var msg=label(rows,"Потяните маркер на холсте")
		msg.modulate=DIM
	for p in widgets:
		widgets[p].set_pressed_no_signal(p==pos)
		widgets[p].modulate=MINT if p==pos else Color.WHITE


# Unlike old Art-specific manual tracks, these are scene-local sources.
# One slider per actual driver, irrespective of how many drawings/effect
# properties it controls. The current value lives on the driver node.
func shared_targets(control):
	if not is_instance_valid(control):return []
	var root=Param.source_figure(control)
	if not is_instance_valid(root):return []
	var result=[]
	for a in root.find_children("*","Node2D",true,false):
		if a is Art and a.figure==root and a.parameters.has(str(control.get_meta(Param.ID,""))):result.append(a)
	return result

func shared_ok(control):
	if not is_instance_valid(control) or not control.is_inside_tree() or host.workspace.layers.protected(control):return false
	var root=Param.source_figure(control)
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene.is_ancestor_of(control) or not is_instance_valid(root) or root!=shared_current_figure() or Param.find_source(root,str(control.get_meta(Param.ID,"")))!=control:return false
	if host.workspace.key_held() or host.keys.editing() or host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree():return false
	if host.group_keys.active:return host.group_keys.bone==control and not host.group_keys.pending() and host.group_keys.drag.is_empty()
	return not shared_targets(control).any(func(a):return host.workspace.layers.protected(a))

func shared_edit(control):
	if not is_instance_valid(control):return
	cancel_shared_drag()
	if host.group_keys.active:
		if host.group_keys.bone==control:host.workspace.run("group_keys")
		return
	if not shared_ok(control):return
	host.workspace.run("group_keys")
	var g=host.group_keys
	if g.open_for_source(control):g.begin()

func shared_start(control):
	if not shared_ok(control) or not shared_drag.is_empty():return
	if host.group_keys.active:
		host.group_keys.start_scrub()
	else:
		shared_drag={"source":control,"start":control.value,"last":control.value}

func shared_adjust(value,control):
	if not shared_ok(control):
		if shared_drag.get("source")==control:cancel_shared_drag()
		return
	if not shared_drag.is_empty() and shared_drag.source!=control:return
	if host.group_keys.active:
		host.group_keys.set_pose(value)
	elif not shared_drag.is_empty() and shared_drag.source==control:
		control.value=value
		shared_drag.last=control.value
	else:host.change(control,"value",control.value,float(value),"Общий параметр "+control.parameter_title)
	for a in shared_targets(control):a.refresh_values()
	host.update_overlays()
	refresh_effect_preview(control)
	schedule()

func shared_finish(_changed,control):
	if shared_drag.get("source")==control:
		if not shared_ok(control) or host.group_keys.active or not is_equal_approx(control.value,shared_drag.last):
			cancel_shared_drag()
			return
		var start=shared_drag.start
		shared_drag.clear()
		host.change(control,"value",start,control.value,"Общий параметр "+control.parameter_title)
		refresh_effect_preview(control)
		schedule()
		return
	if host.group_keys.active and host.group_keys.bone==control:host.group_keys.finish_scrub()

func refresh_shared():
	var list=[]
	var root=shared_current_figure()
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if is_instance_valid(root):
		for n in root.find_children("*","",true,false):
			if not n is Param.Shared or Param.source_figure(n)!=root or Param.find_source(root,str(n.get_meta(Param.ID,"")))!=n:continue
			var users=shared_targets(n)
			if not scope.button_pressed or users.any(func(a):return selected.any(func(s):return s==a or s==n or s.is_ancestor_of(a))):
				list.append(n)
	if not shared_drag.is_empty() and (not list.has(shared_drag.source) or not shared_ok(shared_drag.source) or host.group_keys.active):
		cancel_shared_drag()
	var sig=str(list)
	if sig!=shared_signature:
		shared_signature=sig
		for c in shared_box.get_children():
			shared_box.remove_child(c)
			c.queue_free()
		shared_widgets.clear()
		if not list.is_empty():
			var caption=label(shared_box,"Общие действия")
			caption.modulate=MINT
		for n in list:
			var row=HBoxContainer.new()
			shared_box.add_child(row)
			var name=button(row,n.parameter_title,"Открыть все рисунки этого параметра",shared_edit.bind(n))
			name.flat=true
			name.clip_text=true
			name.custom_minimum_size.x=65*scale
			name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var slider=HSlider.new()
			slider.min_value=-100
			slider.max_value=100
			slider.step=1
			slider.tick_count=3
			slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			slider.drag_started.connect(shared_start.bind(n))
			slider.value_changed.connect(shared_adjust.bind(n))
			slider.drag_ended.connect(shared_finish.bind(n))
			row.add_child(slider)
			var v=Label.new()
			v.custom_minimum_size.x=48*scale
			v.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(v)
			shared_widgets[n]=[name,slider,v]
	shared_source_list=list
	for n in list:
		if not is_instance_valid(n):continue
		var controls=shared_widgets[n]
		var count=shared_targets(n).size()
		controls[0].text=n.parameter_title+" ("+str(count)+")"
		controls[0].disabled=not shared_ok(n) and not (host.group_keys.active and host.group_keys.bone==n)
		controls[1].editable=shared_ok(n)
		controls[1].set_value_no_signal(n.value)
		controls[2].text=str(roundi(n.value))+"%"

func refresh_effect_preview(control):
	if not is_instance_valid(host):return
	if is_instance_valid(control) and is_instance_valid(host.influences.art) and shared_targets(control).has(host.influences.art):
		host.influences.preview_parameter_values()
	host.effect_context.schedule()

func cancel_shared_drag():
	if shared_drag.is_empty():return
	var n=shared_drag.source
	var start=shared_drag.start
	var last=shared_drag.last
	shared_drag.clear()
	# Restore the *transient* preview; never add a history item in another scene.
	if is_instance_valid(n) and is_equal_approx(n.value,last):
		n.value=start
		for a in shared_targets(n):a.refresh_values()
	if is_instance_valid(host):host.update_overlays()
	refresh_effect_preview(n)

func shared_current_figure():
	var nodes=EditorInterface.get_selection().get_selected_nodes()
	if not nodes.is_empty():return Param.selection_figure(nodes)
	var scene=EditorInterface.get_edited_scene_root()
	return scene if is_instance_valid(scene) and scene.has_meta("atelier_group") else null
