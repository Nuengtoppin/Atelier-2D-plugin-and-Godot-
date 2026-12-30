@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Param=preload("../runtime/parameter.gd")
const FX=preload("../runtime/effects.gd")
const ParameterSlider=preload("parameter_slider.gd")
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
var drag: String:
	get: return host.keys.scrub_track if is_instance_valid(host) else ""
var signature=""
var visible_tracks: Array[Track] = []
var browser=preload("figure_browser.gd").new()
var shared_box=VBoxContainer.new()
var shared_widgets={}
# A parameter scrub owns only the value it last wrote. A scene switch or
# external edit can invalidate that preview without granting it a new owner.
class SharedDrag:
	var source: Param.Shared
	var slider: ParameterSlider
	var start: float
	var last: float

	func begin(control: Param.Shared, sender: ParameterSlider):
		source = control
		slider = sender
		start = control.value
		last = start

	func is_empty() -> bool:
		return not is_instance_valid(source)

	func clear():
		source = null
		slider = null
		start = 0.0
		last = 0.0

# A track describes a visible row, never a copy of the keyed data. Keep
# the saved token as-is when looking up old source IDs in the document.
class Track:
	var key: String
	var node: Art
	var token: Variant
	var shape: String
	var title: String
	var manual: bool

	func _init(art: Art, driver: Variant, contour: String, caption: String):
		key = str([art.get_instance_id(), driver, contour])
		node = art
		token = driver
		shape = contour
		title = caption
		manual = driver == Param.MANUAL

	func exists() -> bool:
		return is_instance_valid(node) and node.is_inside_tree() and node.parameters.has(token) \
			and node.parameters[token].get("tracks", {}).has(shape)

enum TrackRow { TITLE, SLIDER, VALUE, REVERT, PLAY }

# Keep existing widget positions for editor integrations that inspect a row.
enum SharedRow { TITLE, SLIDER, VALUE, MENU, MARKS }
enum PinRow { SLIDER, VALUE, TITLE, CARD }

var shared_drag := SharedDrag.new()
var shared_source_list: Array:
	get: return shared_widgets.keys()
var scale=1.0
var advanced=CheckButton.new()
var create_control:Button
var correct_pose:Button
var pin_toggle:Button
var pin_opacity:OptionButton
var pin_bar=HBoxContainer.new()
var pin_box=PanelContainer.new()
var pin_rows=VBoxContainer.new()
var pin_widgets={}
var pin_layout=preload("canvas_pin_layout.gd").new()
var pin_state={}
var hidden_pins={}

const Controller=preload("../runtime/motion/controller.gd")
const Field=Controller.Field
const XYPin=preload("xy_pin.gd")
var pairs=preload("figure_xy.gd").new()
var xy_pins={}
var xy_owner=""
var xy_state={}
var xy_preview
var field_box=VBoxContainer.new()
var field_widgets={}
var field_signature=""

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
	open_button=host.button(L10n.t("Параметры"),show_dock)
	open_button.icon=host.workspace.icon("Animation")
	menu(L10n.t("Форма"),[[L10n.t("Узлы контура"),"nodes"],[L10n.t("Перо"),"pen"],[L10n.t("Рамка"),"frame"],[L10n.t("Создать общую решётку Warp"),"warp"],[L10n.t("Сетка и веса"),"weights"],[L10n.t("Поверхность рисунка"),"surface"],[L10n.t("Проверить документ"),"document"]])
	menu(L10n.t("Температура"),[[L10n.t("Сетка")],[L10n.t("Веса костей"),"mesh"],[L10n.t("Линия")],[L10n.t("Шов"),"seam"],[L10n.t("Действие Warp"),"linewarp"],[L10n.t("Вес кости"),"linebone"],[L10n.t("Физика"),"physics"]])
	menu(L10n.t("Связи"),[[L10n.t("Влияния и приоритеты"),"fx"],[L10n.t("Скользящий шов"),"slide"],[L10n.t("Стыки"),"joins"],[L10n.t("Автопатч"),"patch"]])
	menu(L10n.t("Движение"),[[L10n.t("Ключи формы"),"keys"],[L10n.t("Групповой ключ"),"group_keys"],[L10n.t("Клипы по времени"),"clips"],[L10n.t("Поле XY"),"xy"],[L10n.t("Моторчики и кривые"),"motors"]])

func enabled_changed(on):
	open_button.visible=on
	if alive and not on:dock.close()

func activate(id):
	var w=host.workspace
	if host.edit_screen.active and host.edit_screen.motion_visible() and id in ["motors","clips","xy","keys","group_keys"]:
		host.edit_screen.leave_motion()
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
				else:f.hint.text=L10n.t("Карта недоступна для этого контура. Проверьте тип шва и привязку.")
				return
		f.hint.text=L10n.t("Для веса линии нужна сетка с двумя или более костями.")
		return
	if id=="keys":dock.make_visible()
	w.run(id)

func show_dock():
	host.workspace.enabled.button_pressed=true
	dock.make_visible()
	# Returning from a motor/clip stops its preview. Otherwise opening the
	# dock is inspection only; it need not interrupt a drawing gesture.
	if not host.edit_screen.active and is_instance_valid(host.rig.root) and (host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree()):host.workspace.run("keys")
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
	dock.title=L10n.t("Параметры")
	dock.dock_icon=host.workspace.icon("Animation")
	dock.default_slot=EditorDock.DOCK_SLOT_RIGHT_UL
	host.workspace.wrap_dock(dock,box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	scope=button(bar,L10n.t("Все"),L10n.t("Переключить между всей фигурой и выделенной веткой"),toggle_scope)
	scope.toggle_mode=true
	scope.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	snapshot=button(bar,L10n.t("Снимок"),L10n.t("Запомнить видимые значения до закрытия проекта. Стрелка у строки вернёт одно значение."),remember)
	snapshot.icon=host.workspace.icon("Camera2D")
	var create_bar=HBoxContainer.new()
	box.add_child(create_bar)
	create_control=button(create_bar,L10n.pair("+ Параметр","+ Parameter"),L10n.pair("Выберите рисунки. Новый ползунок хранится в Figure, ключи формы — на рисунках.","Select artwork. The slider belongs to the Figure. Shape keys stay on each drawing."),new_shared)
	create_control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	box.add_child(pin_bar)
	pin_toggle=button(pin_bar,L10n.pair("Ползунки на холсте","Canvas sliders"),L10n.pair("Показать или скрыть все карточки 1D и XY","Show or hide all pinned 1D and XY cards"),toggle_pin_visibility)
	pin_toggle.hide()
	pin_toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pin_toggle.clip_text=true
	pin_opacity=OptionButton.new()
	pin_opacity.focus_mode=Control.FOCUS_NONE
	pin_opacity.tooltip_text=L10n.pair("Прозрачность рамки 1D и XY; элементы управления остаются видимыми.","1D and XY frame opacity; controls remain visible.")
	for percent in range(0,101,10):pin_opacity.add_item(L10n.pair("Рамка ","Frame ")+str(percent)+"%",percent)
	pin_opacity.select(10)
	pin_opacity.item_selected.connect(func(index):set_pin_opacity(shared_current_figure(),pin_opacity.get_item_id(index)))
	pin_bar.add_child(pin_opacity)
	pin_bar.hide()
	var jump=HBoxContainer.new()
	box.add_child(jump)
	button(jump,L10n.t("1D / ключи"),L10n.pair("1D · ключи формы выбранного рисунка по одной оси","1D · shape keys for the selected drawing along one axis"),activate.bind("keys"))
	button(jump,L10n.t("Группа"),L10n.pair("Совместная правка нескольких рисунков одним углом или ползунком. Папка не создаётся.","Edit several drawings with one angle or slider. This creates no folder."),activate.bind("group_keys"))
	button(jump,"XY",L10n.t("Поле 2D (две оси)"),activate.bind("xy"))
	button(jump,L10n.t("Мотор"),L10n.t("Открыть моторчики и кривые"),activate.bind("motors"))
	correct_pose=button(box,preload("pose_correction.gd").title(),L10n.pair("Выберите рисунок и сдвиньте два параметра. Правьте узлы только в их сочетании. Для выхода из просмотра нажмите «Выйти».","Select artwork and move two drivers. Edit points for that combination. Exit preview first."),open_correction)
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
	sheet.add_child(browser)
	browser.setup(self)
	pairs.setup(host,create_bar,sheet)
	sheet.add_child(shared_box)
	sheet.add_child(field_box)
	advanced.text=L10n.pair("Подробные дорожки","Detailed tracks")
	advanced.tooltip_text=L10n.pair("Показать отдельные дорожки формы и источники","Show internal shape tracks and sources")
	advanced.toggled.connect(func(_value):schedule())
	sheet.add_child(advanced)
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

func close():
	pairs.close()
	stop_xy()
	sync_xy_cards("",[])
	cancel_shared_drag()
	clear_sliders()
	if is_instance_valid(pin_box):pin_box.queue_free()
	pin_layout.close()
	alive=false
	host.remove_dock(dock)
	dock.queue_free()
	host=null

func toggle_scope():
	schedule()

func schedule():
	if alive and not queued:
		queued=true
		refresh.call_deferred()

func gather() -> Array[Track]:
	var all: Array[Track] = []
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
				all.append(Track.new(n, token, shape, p.title))
	return all

func raw(t: Track):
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

func select_track(t: Track):
	if host.group_keys.active:
		host.workspace.layers.status.text=host.group_keys.lock_reason()
		return false
	if host.workspace.key_held():
		host.workspace.layers.status.text=L10n.t("Сначала вернитесь к ключу или завершите режим. Параметры здесь только для просмотра.")
		return false
	if not t.exists() or host.workspace.layers.protected(t.node):
		return false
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

func start(t: Track):
	if not drag.is_empty() or not select_track(t):
		return
	host.keys.start_scrub(t.key, widgets[t.key][TrackRow.SLIDER])

func adjust(v, t: Track):
	if drag=="" and not select_track(t):return
	if drag!="" and drag!=t.key:return
	var k=host.keys
	if k.bound() and k.art==t.node and k.id==t.token and k.shape.svg_id==t.shape:k.set_angle(v)

func finish(_changed, t: Track):
	if drag==t.key:
		host.keys.finish_scrub()
		schedule()

func revert(t: Track):
	if not saved.has(t.key) or not select_track(t):return
	var k=host.keys
	var x=saved[t.key]
	if t.manual:host.change(t.node,"manual_value",t.node.manual_value,x,L10n.t("Вернуть значение параметра"))
	else:host.change(k.bone,"rotation",k.bone.rotation,k.bone.rest.get_rotation()+deg_to_rad(x),L10n.t("Вернуть угол"))
	host.rig.solve()
	k.refresh()

func play(t: Track):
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

func add_track(t: Track):
	var group=VBoxContainer.new()
	rows.add_child(group)
	group.add_theme_constant_override("separation",0)
	var row=HBoxContainer.new()
	row.add_theme_constant_override("separation",1)
	group.add_child(row)
	var title=button(row,t.title,str(t.node.name)+" / "+t.shape+L10n.t(" · открыть дорожку"),select_track.bind(t))
	title.flat=true
	title.clip_text=true
	title.alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x=89*scale
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size",int(13*scale))
	var slider=ParameterSlider.new()
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.min_value=-100 if t.manual else -180
	slider.max_value=-slider.min_value
	slider.step=1
	slider.tooltip_text=L10n.pair("Бирюзовая риска — основа, жёлтые — ключи","Mint marks the rest pose, gold marks the keys")
	slider.drag_started.connect(start.bind(t))
	slider.edit_requested.connect(adjust.bind(t))
	slider.edit_cancelled.connect(host.keys.cancel_scrub)
	slider.drag_ended.connect(finish.bind(t))
	group.add_child(slider)
	var value=Label.new()
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x=43*scale
	value.add_theme_font_size_override("font_size",int(13*scale))
	row.add_child(value)
	var undo=button(row,"↶",L10n.t("Вернуть это значение из снимка"),revert.bind(t))
	undo.custom_minimum_size.x=30*scale
	undo.flat=true
	var run=button(row,"",L10n.t("Открыть моторчик и проиграть"),play.bind(t))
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
			var name=L10n.t("Шов") if id==FX.SEAM else f.art.parameters[id].title
			list.append([name,r.priority,r.strength,r.enabled,id==f.token])
			tokens.append(id)
	info.text=L10n.t("Влияния  ·  узел ")+str(f.index+1) if f.ready() else L10n.t("Выберите рисунок")
	note.text=L10n.t("Выберите строку для правки")
	var sig="fx"+str([tokens,list])
	if signature==sig:return
	signature=sig
	reset_rows()
	if not list:
		label(rows,L10n.t("Нет коррекций или шва"))
		return
	var title=label(rows,L10n.t("Источник  ·  приоритет  ·  сила"))
	title.add_theme_font_size_override("font_size",int(13*scale))
	title.modulate=DIM
	for i in list.size():
		var a=list[i]
		var line=HBoxContainer.new()
		rows.add_child(line)
		var b=button(line,a[0],L10n.t("Выбрать для правки"),select_fx.bind(i))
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
		weight.text=str(int(a[2]))+"%" if a[3] else L10n.t("Выкл")
		line.add_child(weight)
		if a[4]:line.modulate=MINT
		elif not a[3]:line.modulate=DIM
	var caption=label(rows,L10n.t("Вклад в выбранную точку"))
	caption.modulate=DIM
	for j in 4:
		var l=label(rows,"")
		l.add_theme_font_size_override("font_size",int(13*scale))
		widgets[j]=l

# The canvas already resolved the active seam. Refresh only existing clipped
# labels while dragging, with no row rebuild, extra solve or deferred refresh.
func update_fx_trace(trace):
	if not alive or not signature.begins_with("fx") or not dock.is_visible_in_tree():return
	for i in widgets:
		var l=widgets[i]
		var show=i<trace.size()
		if l.visible!=show:l.visible=show
		if not show:continue
		var t=trace[i]
		var value=str(t[0])+"   "+(L10n.t("уступил") if t[2] else str(t[1].snapped(Vector2(0.1,0.1))))
		if l.text!=value:
			l.text=value
			l.tooltip_text=value
		l.modulate=Color("f7bb78") if t[2] else MINT

func refresh():
	queued = false
	if not alive:
		return
	update_nav()
	refresh_pins()
	if not dock.is_visible_in_tree():
		return

	var influences = host.influences
	var fx: bool = influences.panel.is_visible_in_tree()
	var xy: bool = host.clips.is_visible_in_tree() and host.clips.pad.active()
	scope.get_parent().visible = true
	create_control.disabled = not can_new_shared()
	correct_pose.visible = host.edit_screen.active
	correct_pose.disabled = not can_correct()
	shared_box.visible = true
	refresh_shared()
	browser.refresh()
	advanced.visible = not fx and not xy
	rows.visible = fx or xy or advanced.button_pressed or (shared_widgets.is_empty() and pairs.items.is_empty())
	if xy:
		poses(host.clips)
	elif fx:
		stack(influences)
		if influences.ready() and widgets:
			influences.art.refresh_values()
			update_fx_trace(FX.solve(influences.art, influences.shape, influences.index).trace)
	else:
		_refresh_tracks()

func _refresh_tracks():
	if not drag.is_empty():
		for tracked in visible_tracks:
			if tracked.key == drag and not tracked.exists():
				host.keys.cancel_scrub()
				break
	if drag.is_empty():
		visible_tracks = gather()
	var ids := visible_tracks.map(func(t): return t.key)
	var next := "params" + str(ids)
	if next != signature:
		signature = next
		reset_rows()
		for track in visible_tracks:
			add_track(track)

	var preview: bool = host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree()
	var held: bool = host.workspace.key_held()
	_track_header(ids.size(), preview, held)
	for track in visible_tracks:
		if track.exists():
			_sync_track(track, preview, held)
	if held:
		note.text = L10n.t("↶ К ключу — продолжить. В основу — выйти. Здесь значения только для чтения.")
	info.tooltip_text = info.text
	note.tooltip_text = note.text
	if preview:
		meter()

func _track_header(count: int, preview: bool, held: bool):
	var total: int = shared_widgets.size() + pairs.items.size()
	scope.text = (L10n.t("Выбор") if scope.button_pressed else L10n.t("Все")) + "  ·  " + str(total if total else count)
	snapshot.disabled = preview or held or count == 0
	if held:
		info.text = L10n.t("Ключ приостановлен · только чтение")
	elif preview:
		info.text = L10n.t("Просмотр  ·  текущая поза")
	else:
		info.text = L10n.t("Параметры фигуры")
	if pairs.items and host.clips.is_visible_in_tree():
		note.text = L10n.pair("Поза → Ключ XY в текущем кадре", "Set pose → Key XY at this frame")
	elif preview:
		note.text = L10n.pair("Предпросмотр управляет позой; выйдите для ручной правки", "Preview owns the pose; exit to adjust manually")
	elif pairs.items:
		note.text = L10n.pair("XY · точка — поза, ⋯ — правка осей", "XY · drag to pose, ⋯ to edit axes")
	elif total == 0 and count == 0:
		note.text = L10n.pair("Выберите рисунки → + Параметр", "Select artwork → + Parameter")
	else:
		note.text = L10n.pair("Имя → ключи · меню → на холст, анимация", "Name → keys · menu → pin, animate")

func _sync_track(track: Track, preview: bool, held: bool):
	var keys = host.keys
	var controls: Array = widgets[track.key]
	var title: Button = controls[TrackRow.TITLE]
	var slider: ParameterSlider = controls[TrackRow.SLIDER]
	var value: Label = controls[TrackRow.VALUE]
	var restore: Button = controls[TrackRow.REVERT]
	var x = raw(track)
	var active: bool = keys.bound() and keys.art == track.node and keys.id == track.token and keys.shape.svg_id == track.shape
	var unit := "%" if track.manual else "°"
	if active and not preview and not held:
		info.text = (L10n.t("Вручную") if track.manual else str(keys.bone.name)) + "   →   " + track.title
	title.text = track.title
	title.modulate = MINT if active else Color.WHITE
	title.flat = not active
	var blocked: bool = held or host.workspace.layers.protected(track.node)
	title.disabled = blocked
	var marks: Array = track.node.parameters[track.token].tracks[track.shape].keys()
	marks.append(0)
	slider.set_marks(marks)
	slider.editable = x != null and not preview and not blocked
	controls[TrackRow.PLAY].disabled = x == null or blocked
	if not preview:
		if x != null and track.key != drag:
			slider.set_value_no_signal(x)
		value.text = str(roundi(x)) + unit if x != null else "?"
	value.modulate = MINT if active else DIM
	restore.disabled = x == null or not saved.has(track.key) or is_equal_approx(x, saved[track.key]) or preview or blocked
	if saved.has(track.key):
		restore.tooltip_text = L10n.t("Вернуть ") + str(snappedf(saved[track.key], 0.01)) + unit
		if not preview:
			note.text = L10n.t("↶  Вернуть значение из снимка")

func navigation(bottom):
	var bar=HBoxContainer.new()
	bottom.add_child(bar)
	topic=label(bar,"Atelier 2D")
	topic.modulate=MINT
	for a in [["keys",L10n.t("Ключи формы")],["group_keys",L10n.t("Групповой ключ")],["clips",L10n.t("Клип")],["motors",L10n.t("Моторчики")],["fx",L10n.t("Влияния")]]:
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
		title=L10n.t("Ключи формы")
		if k.bound():
			var source=L10n.t("Вручную") if k.id==Param.MANUAL else str(k.bone.name)
			title=source+"   →   "+str(k.art.parameters[k.id].title)+"   ·   "+str(k.shape.svg_id)
	if current==host.clips:title=L10n.t("Поле XY") if host.clips.source.selected==1 else L10n.t("Клип по времени")
	if current==host.motors:title=L10n.t("Моторчики   ·   предпросмотр")
	if current==host.influences.panel:title=L10n.t("Влияния   ·   ")+[L10n.t("Приоритеты"),L10n.t("Шов"),L10n.t("Температура"),L10n.t("Мягкий контур")][fx_mode]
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
	f.sync_action_buttons()
	tools.brush.visible=i==2
	tools.soft.visible=i==3
	if f.ready():f.inspect()
	if host.edit_screen.active and f.panel.is_visible_in_tree():
		host.edit_screen.toolbar_view.scroll.scroll_horizontal = 0
		host.edit_screen.refresh.call_deferred()
	schedule()

func partition(f):
	var bar=HBoxContainer.new()
	f.panel.add_child(bar)
	f.panel.move_child(bar,0)
	for c in [f.shapes,f.edit]:c.reparent(bar,false)
	var gap=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	for s in [L10n.t("Приоритеты"),L10n.t("Шов"),L10n.t("Температура"),L10n.t("Мягкий контур")]:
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
		c[TrackRow.SLIDER].set_value_no_signal(v)
		c[TrackRow.VALUE].text = str(roundi(v)) + ("%" if t.manual else "°")

func poses(c):
	var points=[]
	for i in c.stops.item_count:
		if c.stops.get_item_metadata(i) is Vector2:points.append(c.stops.get_item_metadata(i))
	var pos=Vector2(c.x.value,c.y.value)
	info.text=L10n.pair("Поле XY","XY field")+"  ·  X "+str(pos.x)+"   Y "+str(pos.y)
	note.text=L10n.t("Выбор позы не меняет ключи")
	var sig="xy"+str([c.selected,c.targets.selected,points])
	if sig!=signature:
		signature=sig
		reset_rows()
		var name=label(rows,c.targets.get_item_text(c.targets.selected))
		name.tooltip_text=name.text
		name.modulate=DIM
		if not points:
			label(rows,L10n.t("Нет поз. Создайте сетку 3×3."))
			return
		var order=points.duplicate()
		order.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
		var grid=GridContainer.new()
		grid.columns=3 if points.size()==9 else 2
		rows.add_child(grid)
		for p in order:
			var b=button(grid,"%s, %s"%[p.x,p.y],L10n.t("Выбрать позу ")+str(p),c.jump.bind(points.find(p)))
			b.add_theme_font_size_override("font_size",int(12*scale))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			b.clip_text=true
			b.custom_minimum_size.y=36*scale
			b.toggle_mode=true
			widgets[p]=b
		var msg=label(rows,L10n.t("Потяните маркер на холсте"))
		msg.modulate=DIM
	for p in widgets:
		widgets[p].set_pressed_no_signal(p==pos)
		widgets[p].modulate=MINT if p==pos else Color.WHITE


# Unlike old Art-specific manual tracks, these are scene-local sources.
# One slider per actual driver, irrespective of how many drawings/effect
# properties it controls. The current value lives on the driver node.
# Mesh users appear in the artwork list and slider locks. Contour tools
# deliberately request only Art.parameters tracks.
func shared_targets(control,include_mesh:=false):
	if not is_instance_valid(control):return []
	var root=Param.source_figure(control)
	if not is_instance_valid(root):return []
	var result=[]
	var id=str(control.get_meta(Param.ID,""))
	for a in root.find_children("*","Node2D",true,false):
		if not a is Art or a.figure!=root:continue
		var skin=a.skin_owner() if include_mesh else null
		if a.parameters.has(id) or (skin and skin.field.key_track and skin.field.key_track.id==id):result.append(a)
	return result

func shared_ok(control,navigate=false):
	if navigate and host.edit_screen.active and host.rig.has_preview():return false
	if not is_instance_valid(control) or not control.is_inside_tree() or host.workspace.layers.protected(control):return false
	var root=Param.source_figure(control)
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene.is_ancestor_of(control) or not is_instance_valid(root) or root!=shared_current_figure() or Param.find_source(root,str(control.get_meta(Param.ID,"")))!=control:return false
	if host.workspace.key_held() or host.keys.editing():return false
	if host.edit_screen.motion_visible() and not (navigate and host.edit_screen.active):return false
	if host.group_keys.active:return host.group_keys.bone==control and not host.group_keys.pending() and host.group_keys.drag.is_empty()
	return not shared_targets(control,true).any(func(a):return host.workspace.layers.protected(a))

func shared_edit(control):
	if not is_instance_valid(control):return
	cancel_shared_drag()
	if host.group_keys.active:
		if host.group_keys.bone==control:host.workspace.run("group_keys")
		return
	if not shared_ok(control,true):return
	if host.edit_screen.motion_visible():host.edit_screen.leave_motion()
	if not shared_ok(control):return
	var g=host.group_keys
	if g.open_mesh_source(control):return
	host.workspace.run("group_keys")
	if g.open_for_source(control):g.begin()

func shared_start(control, slider: ParameterSlider = null):
	if not shared_ok(control) or not shared_drag.is_empty():return
	if host.group_keys.active:
		host.group_keys.start_scrub(slider)
	else:
		shared_drag.begin(control, slider)

func shared_adjust(value,control):
	if not shared_ok(control):
		if shared_drag.source==control:cancel_shared_drag()
		return
	if not shared_drag.is_empty() and shared_drag.source!=control:return
	if host.group_keys.active:
		host.group_keys.set_pose(value)
	elif not shared_drag.is_empty() and shared_drag.source==control:
		if not is_equal_approx(control.value, shared_drag.last):
			cancel_shared_drag()
			return
		control.value=value
		shared_drag.last=control.value
	else:host.change(control,"value",control.value,float(value),L10n.t("Общий параметр ")+control.parameter_title)
	for a in shared_targets(control):a.refresh_values()
	host.redraw_atelier()
	refresh_effect_preview(control)
	schedule()

func shared_finish(_changed,control):
	if shared_drag.source==control:
		if not shared_ok(control) or host.group_keys.active or not is_equal_approx(control.value,shared_drag.last):
			cancel_shared_drag()
			return
		var start=shared_drag.start
		shared_drag.clear()
		host.change(control,"value",start,control.value,L10n.t("Общий параметр ")+control.parameter_title)
		refresh_effect_preview(control)
		schedule()
		return
	if host.group_keys.active and host.group_keys.bone==control:host.group_keys.finish_scrub()

func _make_slider(source: Param.Shared) -> ParameterSlider:
	var slider := ParameterSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.configure(source)
	slider.drag_started.connect(shared_start.bind(source, slider))
	slider.edit_requested.connect(shared_adjust.bind(source))
	slider.edit_cancelled.connect(_cancel_shared_slider.bind(source))
	slider.drag_ended.connect(shared_finish.bind(source))
	return slider

func _cancel_shared_slider(source: Param.Shared):
	var group = host.group_keys
	if group.active and group.bone == source:
		group.cancel_scrub()
		group.refresh()
	elif shared_drag.source == source:
		cancel_shared_drag()
	schedule()

func _sync_slider(source: Param.Shared, slider: ParameterSlider, caption: Label) -> Array:
	# A domain edit keeps the source node. Refresh limits in place while
	# blocking Range signals, before assigning the current value.
	slider.configure(source)
	slider.editable = shared_ok(source)
	slider.set_value_no_signal(source.value)
	var marks = shared_marks(source)
	slider.set_marks(marks, source.domain[1])
	slider.tooltip_text = scale_tip(source)
	caption.text = source.caption()
	return marks

func refresh_shared():
	var list = _visible_parameters()
	if not shared_drag.is_empty():
		var source := shared_drag.source
		if (source not in list and not is_pinned(source)) or not shared_ok(source) or host.group_keys.active:
			cancel_shared_drag()
	if list != shared_widgets.keys():
		_rebuild_parameter_rows(list)
	for source in list:
		if is_instance_valid(source):
			_sync_parameter_row(source, shared_widgets[source])

func _visible_parameters() -> Array:
	var list=[]
	var root=shared_current_figure()
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if is_instance_valid(root):
		for n in root.find_children("*","",true,false):
			if not n is Param.Shared or Param.source_figure(n)!=root or Param.find_source(root,str(n.get_meta(Param.ID,"")))!=n:continue
			if not pairs.individually_visible(n):continue
			var users=shared_targets(n,true)
			if not scope.button_pressed or users.any(func(a):return selected.any(func(s):return s==a or s==n or s.is_ancestor_of(a))):
				list.append(n)
	return list

func _rebuild_parameter_rows(list: Array):
	for c in shared_box.get_children():
		shared_box.remove_child(c)
		c.queue_free()
	shared_widgets.clear()
	if not list.is_empty():
		var caption=label(shared_box,L10n.t("Общие действия"))
		caption.modulate=MINT
	for n in list:
		shared_widgets[n] = _build_shared_row(n)

func _build_shared_row(n: Param.Shared) -> Array[Control]:
	var group=VBoxContainer.new()
	group.add_theme_constant_override("separation",1)
	shared_box.add_child(group)
	var row=HBoxContainer.new()
	group.add_child(row)
	var name=button(group,n.parameter_title,L10n.t("Открыть все рисунки этого параметра"),shared_edit.bind(n))
	group.move_child(name,0)
	name.alignment=HORIZONTAL_ALIGNMENT_LEFT
	name.flat=true
	name.clip_text=true
	name.custom_minimum_size.x=65*scale
	name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var slider := _make_slider(n)
	row.add_child(slider)
	var v=Label.new()
	v.custom_minimum_size.x=48*scale
	v.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	var menu=MenuButton.new()
	menu.text="⋯"
	menu.tooltip_text=L10n.pair("Действия параметра","Parameter actions")
	row.add_child(menu)
	var popup=menu.get_popup()
	for action in [
		L10n.pair("Править ключи","Edit keys"),
		L10n.pair("Назначить выбранным","Assign to selected"),
		L10n.pair("Выбрать связанные рисунки","Select affected artwork"),
		L10n.pair("На таймлайн","Animate"),
		L10n.pair("Закрепить на холсте","Pin on canvas"),
		L10n.pair("В нейтраль","Reset to neutral"),
		L10n.pair("Моторчик","Motor"),
		L10n.pair("Объединить в XY…","Pair as XY…"),
	]:
		popup.add_item(action)
	popup.set_item_as_checkable(4,true)
	popup.set_item_checked(4,is_pinned(n))
	menu.about_to_popup.connect(func():update_shared_menu(popup,n))
	popup.id_pressed.connect(func(i):shared_command(i,n))
	var marks=label(group,"")
	marks.add_theme_font_size_override("font_size",int(11*scale))
	marks.modulate=DIM
	return [name, slider, v, menu, marks]

func _sync_parameter_row(source: Param.Shared, controls: Array):
	var title: Button = controls[SharedRow.TITLE]
	var marks_label: Label = controls[SharedRow.MARKS]
	var count = shared_targets(source,true).size()
	title.text = source.parameter_title + " (" + str(count) + ")"
	title.tooltip_text = title.text + " · " + L10n.t("Открыть все рисунки этого параметра")
	title.disabled = not shared_ok(source, true) and not (host.group_keys.active and host.group_keys.bone == source)
	var marks := _sync_slider(source, controls[SharedRow.SLIDER], controls[SharedRow.VALUE])
	var values = marks.map(func(v): return String.num(v, 3).trim_suffix(".0"))
	marks_label.text = L10n.pair("Ключи: ", "Keys: ") + ", ".join(values)
	marks_label.tooltip_text = marks_label.text

func can_correct():
	var screen=host.edit_screen
	var art=host.chosen
	return screen.active and not screen.locked and not host.rig.has_preview() and art is Art and not art.has_meta("atelier_image") and host.picking.allowed(art)

func open_correction():
	if not can_correct() or host.edit_screen.gesture_active():return
	var screen=host.edit_screen
	if screen.mode!="nodes":screen.choose("nodes")
	if screen.mode!="nodes" or screen.pose_mode.disabled:return
	screen.pose_mode.item_selected.emit(host.nodes.pose.CORRECTION)
	screen.canvas.grab_focus()

func can_new_shared():
	if host.edit_screen.active and host.rig.has_preview():return false
	if host.group_keys.active or host.workspace.key_held() or host.keys.editing():return false
	if not host.edit_screen.active and host.edit_screen.motion_visible():return false
	return not host.group_keys.candidates(EditorInterface.get_selection().get_selected_nodes()).is_empty()

func new_shared():
	if not can_new_shared():return
	activate("group_keys")
	var g=host.group_keys
	var index=g.bones.find(null)
	if index<0:return
	g.source.select(index)
	g.source_selected(index)
	g.title.text=""
	g.title.grab_focus()

func shared_marks(n):
	var values=[0]
	var token=str(n.get_meta(Param.ID,""))
	var owners=[]
	for a in shared_targets(n,true):
		var skin=a.skin_owner()
		if skin and skin not in owners and skin.field.key_track and skin.field.key_track.id==token:
			owners.append(skin)
			for k in skin.field.key_track.samples:
				if not values.has(k):values.append(k)
		var p=a.parameters.get(token,{})
		for track in p.get("tracks",{}).values()+p.get("line_keys",{}).values():
			for k in track:
				if not values.has(k):values.append(k)
		for channel in p.get("channels",{}).values():
			for k in channel.get("samples",{}):
				if not values.has(k):values.append(k)
	values.sort()
	return values.map(n.display_value)

func scale_tip(n):
	return L10n.pair("От %s до %s · нейтраль %s · жёлтые риски — ключи","%s to %s · neutral %s · gold marks the keys")%[n.domain[0],n.domain[2],n.domain[1]]

func update_shared_menu(popup,n):
	var ok=shared_ok(n)
	popup.set_item_disabled(0,not shared_ok(n,true))
	popup.set_item_disabled(1,not ok or not can_new_shared())
	popup.set_item_disabled(2,not ok or shared_targets(n,true).is_empty())
	popup.set_item_disabled(3,not shared_ok(n,true) or host.group_keys.active)
	popup.set_item_checked(4,is_pinned(n))
	popup.set_item_disabled(5,not ok or host.group_keys.active)
	popup.set_item_disabled(6,not ok or host.group_keys.active)
	popup.set_item_disabled(7,not ok or not pairs.available(Param.source_figure(n)).has(n))

func shared_command(i,n):
	if not is_instance_valid(n):return
	if i==4:
		toggle_pin(n)
		return
	if i in [0,3] and host.edit_screen.motion_visible() and shared_ok(n,true):
		host.edit_screen.leave_motion()
	if not shared_ok(n):return
	match i:
		0:shared_edit(n)
		1:
			if not can_new_shared():return
			activate("group_keys")
			var g=host.group_keys
			var index=g.bones.find(n)
			if index>=0:
				g.source.select(index)
				g.source_selected(index)
		2:
			if not host.group_keys.active:host.picking.select_nodes(shared_targets(n,true))
		3:
			if host.group_keys.active:return
			activate("clips")
			host.clips.library.open_library(n)
		5:
			if not host.group_keys.active:shared_adjust(n.domain[1],n)
		6:
			if host.group_keys.active:return
			host.motors.request=[n,"shared"]
			activate("motors")
		7:pairs.open(n)

# One XY input pair per clip, even when it drives several drawings.
func xy_controller(root):
	var result
	if is_instance_valid(root):
		for child in root.get_children():
			if child is Controller:result=child
	return result

func xy_layout(root):
	var key=pin_key(root)
	if key=="":return {"pins":[],"positions":{}}
	if not xy_state.has(key):
		var data=EditorInterface.get_editor_settings().get_project_metadata("atelier_pinned_xy",key,{})
		# Migrate the original single-card preference in place on the next save.
		if not data.has("pins"):
			var id=data.get("clip","")
			var positions={}
			if id!="" and data.get("position") is Vector2:positions[id]=data.position
			data={"pins":[id] if id!="" else [],"positions":positions}
		xy_state[key]=data
	return xy_state[key]

func field_pinned(root,id):
	return xy_layout(root).pins.has(id)

func save_xy(root):
	var key=pin_key(root)
	if key!="" and EditorInterface.get_edited_scene_root().scene_file_path!="":
		EditorInterface.get_editor_settings().set_project_metadata("atelier_pinned_xy",key,xy_state[key])

func pin_dropped():
	var root=shared_current_figure()
	if xy_owner=="" or xy_owner!=pin_key(root):return
	var layout=xy_layout(root)
	for id in layout.pins:
		if layout.loose.has("xy:"+id):layout.positions[id]=layout.loose["xy:"+id]
		else:layout.positions.erase(id)
	refresh_pins()
	save_xy(root)

func stop_xy():
	for pin in xy_pins.values():
		if is_instance_valid(pin) and not pin.pair:pin.drag=""
	if is_instance_valid(xy_preview):
		xy_preview.clear_fields()
		host.redraw_atelier()
	xy_preview=null

func unpin_field(id):
	var root=shared_current_figure()
	if not field_pinned(root,id):return
	xy_layout(root).pins.erase(id)
	xy_layout(root).get("stack",[]).erase("xy:"+id)
	xy_layout(root).get("left",[]).erase("xy:"+id)
	save_xy(root)
	if is_instance_valid(xy_preview) and xy_preview==xy_controller(root):
		xy_preview.release_field(id)
		if xy_preview.field_players.is_empty():xy_preview=null
		host.redraw_atelier()
	refresh_pins()
	schedule()

func restore_fields(motor,points):
	if not can_seek_xy(motor):return
	for id in points:
		if field_pinned(motor.get_parent(),id) and motor.preview_field(id,points[id]):xy_preview=motor
	host.redraw_atelier()

func pin_field(id):
	var root=shared_current_figure()
	var motor=xy_controller(root)
	if pin_key(root)=="":return
	if not pairs.items.has(id) and (not is_instance_valid(motor) or not motor.clips.has(id)):return
	var c=host.clips
	var collapse=host.edit_screen.active and c.is_visible_in_tree() and c.motor==motor and c.selected==id and c.pad.active()
	var layout=xy_layout(root)
	if not layout.pins.has(id):layout.pins.append(id)
	hidden_pins.erase(pin_key(root))
	if collapse:
		var points=motor.field_points()
		points[id]=Vector2(c.x.value,c.y.value)
		host.edit_screen.leave_motion()
		restore_fields(motor,points)
	refresh_pins()
	save_xy(root)
	schedule()

func toggle_field(id):
	if field_pinned(shared_current_figure(),id):unpin_field(id)
	else:pin_field(id)

func open_field(id):
	if pairs.items.has(id):
		show_dock()
		return
	var root=shared_current_figure()
	var motor=xy_controller(root)
	if not is_instance_valid(motor) or not motor.clips.has(id) or host.edit_screen.gesture_active():return
	var c=host.clips
	# Switching pages stops the player. Hand the chosen input to the full
	# field, then reapply the other pinned inputs alongside that clip.
	var points=motor.field_points()
	if c.is_visible_in_tree() and c.motor==motor and field_pinned(root,c.selected):
		points[c.selected]=Vector2(c.x.value,c.y.value)
	var p=points.get(id,Vector2.ZERO)
	points.erase(id)
	if not c.is_visible_in_tree():
		if not host.workspace.layers.guard("clips"):return
		host.workspace.run("clips")
	elif c.protect_clock():return
	if not c.is_visible_in_tree() or c.motor!=motor:return
	if c.selected!=id:
		c.stop()
		c.selected=id
		c.sync()
	for i in c.entries.size():
		var entry=c.entries[i]
		var key=str(entry.node.get_meta(Controller.UID,""))+"/"+entry.kind
		if motor.clips[id].tracks.get(key,{}).get("source")=="xy":
			c.targets.select(i)
			c.open_pad(Field.clamp_point(c.xy_bounds(),p))
			restore_fields(motor,points)
			schedule()
			return

func refresh_fields(root,motor):
	var ids=[]
	if is_instance_valid(motor):
		for id in motor.clips:
			if motor.clips[id].get("tracks",{}).values().any(func(t):return t.source=="xy"):ids.append(id)
	var sig=str([motor,ids])
	if sig!=field_signature:
		field_signature=sig
		for child in field_box.get_children():
			field_box.remove_child(child)
			child.queue_free()
		field_widgets.clear()
		if ids:label(field_box,L10n.pair("Поля XY клипов","Clip XY fields")).modulate=MINT
		for id in ids:
			var row=HBoxContainer.new()
			field_box.add_child(row)
			var link=button(row,id,L10n.t("Поле XY")+" · "+id,open_field.bind(id))
			link.flat=true
			link.clip_text=true
			link.alignment=HORIZONTAL_ALIGNMENT_LEFT
			link.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var pin=button(row,"","",toggle_field.bind(id))
			pin.icon=host.workspace.icon("Pin")
			pin.toggle_mode=true
			field_widgets[id]=pin
	field_box.visible=not ids.is_empty()
	for id in ids:
		var b=field_widgets[id]
		var pinned=field_pinned(root,id)
		b.set_pressed_no_signal(pinned)
		b.modulate=MINT if pinned else Color.WHITE
		b.tooltip_text=L10n.pair("Открепить XY","Unpin XY") if pinned else L10n.pair("Закрепить XY на холсте","Pin XY on canvas")

func can_seek_xy(motor):
	if not is_instance_valid(motor) or not host.edit_screen.active or motor.get_parent()!=shared_current_figure():return false
	var c=host.clips
	if host.motors.is_visible_in_tree() or host.edit_screen.gesture_active() or host.rig.has_preview():return false
	if c.is_visible_in_tree():return c.motor==motor and c.source.selected==1 and not c.protect_clock()
	return not motor.player and motor.active_motors.is_empty() and host.workspace.layers.pose_lock_reason()=="" and not host.workspace.layers.protected(motor.get_parent(),true)

func seek_xy(p,id):
	var root=shared_current_figure()
	var motor=xy_controller(root)
	if xy_owner!=pin_key(root) or not field_pinned(root,id) or not can_seek_xy(motor) or not motor.clips.has(id):return
	var pin=xy_pins.get(id)
	if not is_instance_valid(pin) or not pin.visible:return
	p=Field.clamp_point(Field.bounds(motor.clips[id]),p)
	if host.clips.is_visible_in_tree() and host.clips.selected==id:
		host.clips.pad.set_point(p)
	else:
		if not motor.preview_field(id,p):return
		xy_preview=motor
		host.redraw_atelier()
	pin.point=p
	pin.queue_redraw()

func sync_xy_cards(key,ids):
	for id in xy_pins.keys():
		if key==xy_owner and ids.has(id):continue
		var pin=xy_pins[id]
		if is_instance_valid(pin):
			pin.hide()
			pin.queue_free()
		xy_pins.erase(id)
	xy_owner=key
	for id in ids:
		if xy_pins.has(id):continue
		var pin=XYPin.new()
		pin.hide()
		host.edit_screen.canvas.add_child(pin)
		pin.unpin.connect(unpin_field.bind(id))
		if pairs.items.has(id):pairs.connect_pad(pin,id)
		else:pin.changed.connect(seek_xy.bind(id))
		pin.title_input.connect(pin_layout.title_input.bind("xy:"+id,pin))
		pin.expand.connect(open_field.bind(id))
		xy_pins[id]=pin

func refresh_xy(root):
	var motor=xy_controller(root)
	var key=pin_key(root)
	var c=host.clips
	pairs.resolve(root)
	if dock.is_visible_in_tree():
		pairs.refresh()
		refresh_fields(root,motor)
	if xy_owner!=key or (is_instance_valid(xy_preview) and xy_preview!=motor):stop_xy()
	var layout=xy_layout(root)
	var ids=layout.pins.filter(func(id):return pairs.items.has(id) or (is_instance_valid(motor) and motor.clips.has(id)))
	sync_xy_cards(key,ids)
	var timeline=c.is_visible_in_tree()
	var blocked=timeline and (c.source.selected!=1 or c.motor!=motor)
	var show_clips=is_instance_valid(motor) and not host.motors.is_visible_in_tree() and not blocked
	if not host.edit_screen.active or xy_pins.is_empty() or hidden_pins.has(key):
		stop_xy()
		for pin in xy_pins.values():pin.hide()
		return
	var enabled=show_clips and can_seek_xy(motor)
	if is_instance_valid(xy_preview):
		if not show_clips:stop_xy()
		elif motor.field_players.is_empty():xy_preview=null
		elif not enabled and shared_drag.is_empty() and not pairs.drag and not timeline:stop_xy()
	var points=motor.field_points() if show_clips else {}
	for id in ids:
		var pin=xy_pins[id]
		var full=timeline and c.selected==id
		var linked=pairs.items.has(id)
		var clip=motor.clips.get(id,{}) if show_clips else {}
		var marks={}
		if not linked:
			if not clip or (full and c.pad.active()):
				pin.hide()
				continue
			for t in clip.tracks.values():
				if t.source=="xy":
					for p in t.samples:marks[p]=true
			if marks.is_empty():
				pin.hide()
				continue
		if not pin.fit_card(host.edit_screen.canvas.drawable_rect().size,scale):
			pin.hide()
			continue
		if linked:
			pairs.update_pad(pin,id,pairs.editable(id))
			continue
		var point=Vector2(c.x.value,c.y.value) if full else points.get(id,Vector2.ZERO)
		pin.show_field(id,Field.bounds(clip),marks.keys(),point,enabled)

func pin_key(root):
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(root) or not is_instance_valid(scene) or not (root==scene or scene.is_ancestor_of(root)):return ""
	if scene.scene_file_path=="":return str(scene.get_instance_id())+":"+str(root.get_instance_id())
	return (scene.scene_file_path+"|"+str(scene.get_path_to(root))).md5_text()

func pins_for(root):
	var key=pin_key(root)
	if key=="":return []
	if not pin_state.has(key):
		pin_state[key]=EditorInterface.get_editor_settings().get_project_metadata("atelier_pinned_parameters",key,[])
	return pin_state[key]

func is_pinned(n):
	return is_instance_valid(n) and pins_for(Param.source_figure(n)).has(str(n.get_meta(Param.ID,"")))

func toggle_pin(n):
	var root=Param.source_figure(n)
	var key=pin_key(root)
	if key=="" or Param.find_source(root,str(n.get_meta(Param.ID,"")))!=n:return
	var ids=pins_for(root).duplicate()
	var id=str(n.get_meta(Param.ID,""))
	if ids.has(id):ids.erase(id)
	else:ids.append(id)
	set_pins(root,ids)

func set_pins(root,ids):
	var key=pin_key(root)
	if key=="":return
	var layout=xy_layout(root)
	for old in pins_for(root):
		if not ids.has(old):
			layout.get("stack",[]).erase("1d:"+old)
			layout.get("left",[]).erase("1d:"+old)
	pin_state[key]=ids
	if EditorInterface.get_edited_scene_root().scene_file_path!="":EditorInterface.get_editor_settings().set_project_metadata("atelier_pinned_parameters",key,ids)
	if ids:hidden_pins.erase(key)
	for n in shared_widgets:
		if is_instance_valid(n) and Param.source_figure(n)==root:
			shared_widgets[n][SharedRow.MENU].get_popup().set_item_checked(4,is_pinned(n))
	refresh_pins()
	save_xy(root)

func toggle_pin_visibility():
	var key=pin_key(shared_current_figure())
	if key=="":return
	if hidden_pins.has(key):hidden_pins.erase(key)
	else:hidden_pins[key]=true
	refresh_pins()

func compact_pin_button(b):
	b.flat=true
	b.add_theme_color_override("font_color",DIM)
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",roundi(14*scale))
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		var style=b.get_theme_stylebox(state).duplicate()
		style.set_content_margin_all(0)
		b.add_theme_stylebox_override(state,style)
	b.custom_minimum_size=Vector2(22,24)*scale

func pin_menu(row,root):
	var menu=MenuButton.new()
	menu.text="⋯"
	menu.tooltip_text=L10n.pair("Закреплённые ползунки","Pinned sliders")
	compact_pin_button(menu)
	row.add_child(menu)
	var popup=menu.get_popup()
	popup.add_item(L10n.pair("Скрыть панель","Hide panel"))
	popup.add_item(L10n.pair("Закрыть панель и открепить все ползунки","Close panel and unpin all sliders"))
	popup.index_pressed.connect(func(i):
		if not is_instance_valid(root) or shared_current_figure()!=root:return
		if i==0:toggle_pin_visibility()
		elif i==1:set_pins(root,[]))
	var opacity=PopupMenu.new()
	popup.add_child(opacity)
	popup.add_submenu_node_item(L10n.pair("Непрозрачность рамки","Frame opacity"),opacity)
	for percent in range(0,101,10):
		opacity.add_radio_check_item(str(percent)+"%",percent)
	opacity.about_to_popup.connect(func():
		for i in opacity.item_count:
			opacity.set_item_checked(i,opacity.get_item_id(i)==xy_layout(root).get("opacity",100)))
	opacity.id_pressed.connect(func(percent):set_pin_opacity(root,percent))
	return menu

func set_pin_opacity(root,percent):
	if not is_instance_valid(root) or shared_current_figure()!=root:return
	xy_layout(root).opacity=clampi(percent,0,100)
	save_xy(root)
	refresh_pins()
	# The full XY field is drawn by the canvas, not a child card.
	host.edit_screen.canvas.queue_redraw()

func setup_pins():
	var canvas=host.edit_screen.canvas
	pin_layout.setup(canvas)
	pin_layout.dropped.connect(pin_dropped)
	pin_layout.scrolled.connect(refresh_pins)
	pin_box.name="PinnedParameters"
	setup_card(pin_box,pin_rows)

func setup_card(card,rows_box):
	host.edit_screen.canvas.add_child(card)
	card.mouse_filter=Control.MOUSE_FILTER_STOP
	card.mouse_force_pass_scroll_events=false
	var style=XYPin.panel_style(scale)
	style.set_content_margin_all(3*scale)
	card.add_theme_stylebox_override("panel",style)
	card.add_child(rows_box)
	card.hide()

func clear_sliders():
	for widgets in pin_widgets.values():
		var card=widgets[PinRow.CARD]
		if card!=pin_box:
			card.hide()
			card.queue_free()
	for c in pin_rows.get_children():
		pin_rows.remove_child(c)
		c.queue_free()
	pin_widgets.clear()

func refresh_pins():
	if not alive or not is_instance_valid(host.edit_screen.canvas) or not host.edit_screen.canvas.is_inside_tree():return
	if pin_box.get_parent()==null:setup_pins()
	var root=shared_current_figure()
	refresh_sliders(root)
	refresh_xy(root)
	var hidden=hidden_pins.has(pin_key(root))
	var controls_visible=host.edit_screen.active and (not pin_widgets.is_empty() or not xy_pins.is_empty())
	pin_toggle.visible=controls_visible
	pin_bar.visible=controls_visible
	pin_opacity.select(clampi(roundi(xy_layout(root).get("opacity",100)/10.0),0,10))
	pin_toggle.text=L10n.pair("Показать 1D/XY","Show pins") if hidden else L10n.pair("Скрыть 1D/XY","Hide pins")
	var active={}
	for n in pin_widgets:
		var card=pin_widgets[n][PinRow.CARD]
		if card.visible:active["1d:"+str(n.get_meta(Param.ID))]=card
	for id in xy_pins:
		if xy_pins[id].visible:active["xy:"+id]=xy_pins[id]
	var pad=host.clips.pad
	var blocked=pad.panel if pad.active() else Rect2()
	pin_layout.arrange(host.edit_screen.canvas.drawable_rect(),xy_layout(root),active,scale,blocked)

func refresh_sliders(root):
	var list := []
	if host.edit_screen.active and is_instance_valid(root):
		for id in pins_for(root):
			var source = Param.find_source(root, id)
			if source is Param.Shared:
				list.append(source)
	if list != pin_widgets.keys():
		clear_sliders()
		for source in list:
			pin_widgets[source] = _build_pin(root, source, source == list[0])
	if list.is_empty():
		pin_box.hide()
		return
	var width := clampf(host.edit_screen.canvas.drawable_rect().size.x - 40 * scale, 0, 284 * scale)
	var show_pin: bool = not hidden_pins.has(pin_key(root))
	for source in list:
		var row: Array = pin_widgets[source]
		var title: Label = row[PinRow.TITLE]
		var card: PanelContainer = row[PinRow.CARD]
		var caption: Label = row[PinRow.VALUE]
		title.text = "⠿ " + source.parameter_title
		title.tooltip_text = source.parameter_title + " · " + XYPin.drag_tip()
		card.visible = show_pin
		card.size = Vector2(width, card.get_combined_minimum_size().y)
		_sync_slider(source, row[PinRow.SLIDER], caption)
		caption.tooltip_text = caption.text

func _build_pin(root, n: Param.Shared, first: bool) -> Array[Control]:
	var card=pin_box
	var rows_box=pin_rows
	if not first:
		card=PanelContainer.new()
		rows_box=VBoxContainer.new()
		setup_card(card,rows_box)
	var row=HBoxContainer.new()
	row.add_theme_constant_override("separation",roundi(3*scale))
	rows_box.add_child(row)
	pin_menu(row,root)
	var t=label(row,n.parameter_title)
	t.mouse_filter=Control.MOUSE_FILTER_STOP
	t.mouse_default_cursor_shape=Control.CURSOR_MOVE
	t.gui_input.connect(pin_layout.title_input.bind("1d:"+str(n.get_meta(Param.ID)),t))
	t.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	t.add_theme_color_override("font_color",Color("e5eef7"))
	t.add_theme_font_size_override("font_size",roundi(13*scale))
	t.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var slider := _make_slider(n)
	slider.focus_mode=Control.FOCUS_NONE
	slider.scrollable=false
	slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x=76*scale
	row.add_child(slider)
	var v=Label.new()
	v.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	v.add_theme_color_override("font_color",MINT)
	v.add_theme_font_size_override("font_size",roundi(12*scale))
	v.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	v.custom_minimum_size.x=42*scale
	row.add_child(v)
	var unpin=button(row,"×",L10n.pair("Открепить","Unpin"),toggle_pin.bind(n))
	compact_pin_button(unpin)
	return [slider, v, t, card]

func refresh_effect_preview(control):
	if not is_instance_valid(host):return
	var w=host.weights
	if w.cage_pose.button.button_pressed and w.available() and w.target.field:
		w.target.update_skin()
		w.report()
	if is_instance_valid(control) and is_instance_valid(host.influences.art) and shared_targets(control).has(host.influences.art):
		host.influences.preview_parameter_values()
	host.effect_context.schedule()

func gesture_active() -> bool:
	return pin_layout.moving != "" or not pairs.drag.is_empty() or not shared_drag.is_empty()

func cancel_shared_drag():
	if shared_drag.is_empty():return
	var n=shared_drag.source
	var slider = shared_drag.slider
	var start=shared_drag.start
	var last=shared_drag.last
	shared_drag.clear()
	# Restore the *transient* preview; never add a history item in another scene.
	if is_instance_valid(n) and is_equal_approx(n.value,last):
		n.value=start
		for a in shared_targets(n):a.refresh_values()
	if is_instance_valid(slider):
		slider.discard_drag(n.value if is_instance_valid(n) else slider.value)
	if is_instance_valid(host):host.redraw_atelier()
	refresh_effect_preview(n)

func shared_current_figure():
	var nodes=EditorInterface.get_selection().get_selected_nodes()
	if not nodes.is_empty():return Param.selection_figure(nodes)
	var scene=EditorInterface.get_edited_scene_root()
	if is_instance_valid(scene) and scene.has_meta("atelier_group"):return scene
	# Keep the current figure for an empty selection only, not for foreign nodes.
	if is_instance_valid(scene) and is_instance_valid(host.rig.root) and scene.is_ancestor_of(host.rig.root):return host.rig.root
	return null
