@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")
const SceneLink=preload("scene_link.gd")

var host:EditorPlugin
func get_undo_redo() -> EditorUndoRedoManager:
	return host.get_undo_redo()

func update_overlays():
	host.update_overlays()

const Art = preload("../runtime/art.gd")
const Shape = preload("../runtime/shape.gd")
const Contour = preload("contour.gd")
const CYAN := Color("#63e4ef")
const ORANGE := Color("#ffb85a")

var panel := VBoxContainer.new()
var enabled := CheckButton.new()
var list := OptionButton.new()
var fill := ColorPickerButton.new()
var style_row:=HFlowContainer.new()
var style_title:=Label.new()
var fill_switch:=Button.new()
var stroke_switch:=Button.new()
var apply_style:=Button.new()
var style_signature=[]
var style_busy=false
var prior_fill_alpha=1.0
var prior_stroke_alpha=1.0
var stroke := ColorPickerButton.new()
var width := SpinBox.new()
var close_btn := Button.new()
var hint := Label.new()
var target: Art
var active := ""
var draft: Shape
var index := -1
var kind := ""
var start := Vector2.ZERO
var extending := true
var creation_kind=""
var creation_fill=Color.WHITE
var last_doc: Dictionary
var canvas: Control

func setup(plugin):
	host=plugin
	var row := HBoxContainer.new()
	panel.add_child(row)
	enabled.text = L10n.t("Рисовать")
	enabled.toggled.connect(_toggle)
	row.add_child(enabled)
	list.custom_minimum_size.x = 130
	list.item_selected.connect(_choose)
	row.add_child(list)
	_button(row,L10n.t("Новый"),_new)
	_button(row,L10n.t("Завершить"),_finish)
	close_btn.text = L10n.t("Замкнуть")
	close_btn.pressed.connect(_close)
	row.add_child(close_btn)
	style_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	style_row.add_theme_constant_override("h_separation",5)
	style_row.add_theme_constant_override("v_separation",2)
	host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,style_row)
	style_row.add_child(style_title)
	style_title.text=L10n.t("Рисунок")
	style_title.clip_text=true
	style_title.custom_minimum_size.x=96
	for sw in [fill_switch,stroke_switch]:
		sw.toggle_mode=true
		sw.focus_mode=Control.FOCUS_NONE
		sw.button_pressed=true
	fill_switch.text=L10n.t("Заливка")
	stroke_switch.text=L10n.t("Штрих")
	fill_switch.tooltip_text=L10n.t("Независимо показать / убрать заливку")
	stroke_switch.tooltip_text=L10n.t("Независимо показать / убрать обводку")
	style_row.add_child(fill_switch)
	style_row.add_child(fill)
	fill.color=Color("#f09353")
	fill.custom_minimum_size.x=45
	style_row.add_child(stroke_switch)
	style_row.add_child(stroke)
	stroke.color=Color("#512f46")
	stroke.custom_minimum_size.x=45
	fill.color_changed.connect(func(c):style_changed(true,c))
	stroke.color_changed.connect(func(c):style_changed(false,c))
	fill_switch.toggled.connect(func(on):style_toggle(true,on))
	stroke_switch.toggled.connect(func(on):style_toggle(false,on))
	width.min_value = 0
	width.max_value = 256
	width.step = 0.1
	width.value = 4
	width.suffix = "px"
	width.custom_minimum_size.x=75
	width.tooltip_text=L10n.t("Толщина штриха. Применить записывает оформление одним Undo.")
	style_row.add_child(width)
	apply_style.text=L10n.t("Применить")
	apply_style.tooltip_text=L10n.t("Применить цвета, прозрачность и толщину к выбранной кривой одной операцией")
	apply_style.pressed.connect(_style)
	style_row.add_child(apply_style)
	var sep=VSeparator.new()
	style_row.add_child(sep)
	host.snap.setup(host,style_row)
	panel.add_child(hint)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 44
	host.workspace.add_page(panel,L10n.t("Перо"))
	EditorInterface.get_selection().selection_changed.connect(_selection)
	get_undo_redo().version_changed.connect(_history)
	_selection()

func close() -> void:
	EditorInterface.get_selection().selection_changed.disconnect(_selection)
	get_undo_redo().version_changed.disconnect(_history)
	host.workspace.pages.remove_child(panel)
	panel.queue_free()
	host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,style_row)
	style_row.queue_free()

func _handles(object: Object) -> bool:
	return object is Art

func _button(row: HBoxContainer, title: String, action: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.pressed.connect(action)
	row.add_child(b)

func _paint(row: HBoxContainer, title: String, picker: ColorPickerButton, color: Color) -> void:
	var label := Label.new()
	label.text = title
	row.add_child(label)
	row.add_child(picker)
	picker.custom_minimum_size.x = 68
	picker.color = color
	picker.tooltip_text = L10n.t("Для отключения установите альфа-канал в 0")

func _selection() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var next=selected[0] as Art if selected.size()==1 else null
	if SceneLink.root(next,EditorInterface.get_edited_scene_root()):next=null
	if next==target and is_instance_valid(next):
		if not is_same(target.document,last_doc):_refresh()
		return
	creation_kind=""
	target=next
	active = ""
	extending = true
	enabled.disabled = not is_instance_valid(target)
	if enabled.disabled:
		enabled.set_pressed_no_signal(false)
	_refresh()

func _history() -> void:
	if is_instance_valid(target) and not is_same(target.document,last_doc):
		_refresh()

func _toggle(on: bool) -> void:
	_cancel()
	if on:
		host.workspace.show_page(panel)
	else:creation_kind=""
	_message()
	style_sync()

func _cancel() -> void:
	host.snap.clear()
	draft = null
	kind = ""
	index = -1
	update_overlays()

func _shape() -> Shape:
	if is_instance_valid(target):
		for s in target.document.get("shapes",[]):
			if s.svg_id == active and s.curve and s.png.is_empty():
				return s
	return null

func _refresh() -> void:
	_cancel()
	list.clear()
	list.add_item(L10n.t("＋ Новый"))
	if is_instance_valid(target):
		last_doc = target.document
		for s in last_doc.get("shapes",[]):
			if s.curve and s.png.is_empty():
				list.add_item(s.svg_id)
				if s.svg_id == active:
					list.select(list.item_count-1)
	var s := _shape()
	if s and creation_kind=="":
		load_style(s)
	close_btn.disabled = creation_kind=="line" or not s or s.closed or s.curve.point_count < 2
	_message()

func _message() -> void:
	if not is_instance_valid(target):
		hint.text = L10n.t("Выберите векторный рисунок или нажмите «Создать → Рисунок».")
	elif not enabled.button_pressed:
		hint.text = L10n.t("Включите «Рисовать». Для прозрачной заливки поставьте A = 0, для отключения штриха — ширину 0.")
	else:
		var s := _shape()
		var mode := L10n.t("Правка") if s and (s.closed or not extending) else L10n.t("ЛКМ — точка, протяжка — изгиб, первая точка — замкнуть")
		if creation_kind=="line":mode=L10n.t("Открытая линия: Enter закончить, без заливки")
		elif creation_kind=="outline":mode=L10n.t("Замкнутый контур: первая точка или Enter замкнуть, без заливки")
		elif creation_kind=="form":mode=L10n.t("Форма: первая точка или Enter замкнуть и залить")
		hint.text = mode + L10n.t(". Тяните узлы и ручки. Shift от узла — пара ручек. Enter — завершить, Esc — отменить жест.")
	if host.workspace.draw_quick.alive:host.workspace.draw_quick.refresh()

func _choose(i: int) -> void:
	active = list.get_item_text(i) if i > 0 else ""
	extending = true
	_refresh()
	enabled.button_pressed = true

func _new() -> void:
	if is_instance_valid(target):
		_choose(0)

func begin_creation(which):
	creation_kind=which
	creation_fill=fill.color
	creation_fill.a=0.0 if which!="form" else (creation_fill.a if creation_fill.a>0 else prior_fill_alpha)
	fill.color=creation_fill
	style_signature=[]
	style_sync()
	_message()

func _finish() -> void:
	_cancel()
	if creation_kind in ["outline","form"]:
		var s=_shape()
		if s and Contour.count(s)>=3 and not s.closed:_close()
		else:hint.text=L10n.t("Для замкнутого контура нужны три точки. Продолжите рисовать.")
		return
	extending = false
	if creation_kind=="line":
		creation_kind=""
		host.workspace.run("pick")
	else:_message()

func _close() -> void:
	if creation_kind=="line":return
	var s := _shape()
	if not s or s.closed or s.curve.point_count < 2:
		return
	var next := Contour.copy_shape(s)
	if creation_kind in ["outline","form"] and Contour.count(s)<3:
		hint.text=L10n.t("Для замкнутого контура нужны три точки.")
		return
	Contour.connect_ends(next)
	if creation_kind in ["outline","form"]:next.fill=fill.color
	_commit(next,L10n.t("Замкнуть контур"))
	if creation_kind!="" and _shape() and _shape().closed:
		creation_kind=""
		host.workspace.run("pick")

func _set_style(s: Shape) -> void:
	s.fill = fill.color
	if creation_kind!="":
		s.fill.a=0
	s.stroke = stroke.color
	s.width = width.value
	if s.fill.a==0:s.set_meta("_atelier_fill_alpha",prior_fill_alpha)
	if s.stroke.a==0:s.set_meta("_atelier_stroke_alpha",prior_stroke_alpha)

func style_owner():
	if enabled.button_pressed and is_instance_valid(target):return target
	return host.chosen if host.chosen is Art else null

func style_target():
	var n=style_owner()
	if creation_kind!="" or host.workspace.layers.primitive_mode!="" or not is_instance_valid(n):return null
	if enabled.button_pressed and n==target and _shape():return _shape()
	var shapes=n.document.get("shapes",[])
	if host.nodes.art==n and host.nodes.toggle.button_pressed and host.nodes.active>=0 and host.nodes.active<shapes.size():
		var s=shapes[host.nodes.active]
		return s if s.curve else null
	var curves=shapes.filter(func(s):return s.curve and s.png.is_empty())
	return curves[0] if curves.size()==1 else null

func load_style(s):
	style_busy=true
	fill.color=s.fill
	stroke.color=s.stroke
	width.value=s.width
	prior_fill_alpha=clampf(float(s.get_meta("_atelier_fill_alpha",s.fill.a if s.fill.a>0 else 1.0)),0.01,1.0)
	prior_stroke_alpha=clampf(float(s.get_meta("_atelier_stroke_alpha",s.stroke.a if s.stroke.a>0 else 1.0)),0.01,1.0)
	fill_switch.set_pressed_no_signal(fill.color.a>0)
	stroke_switch.set_pressed_no_signal(stroke.color.a>0)
	style_busy=false

func style_sync():
	host.context_inspector.schedule()
	if not is_instance_valid(style_row) or not is_instance_valid(host.workspace.enabled):return
	var w=host.workspace
	var drawing=w.enabled.button_pressed and host.menu.visible and host.rig.mode.selected==host.rig.OFF and not w.key_held() and not host.keys.editing() and not host.warp_tool.active and not host.weights.editing() and not host.influences.editing() and not host.patch_tool.editing() and not host.surface.active() and w.layers.pose_lock_reason().is_empty()
	style_row.visible=drawing
	if not drawing:return
	var s=style_target()
	var owner=style_owner()
	var signature=[owner,s.svg_id,s.fill,s.stroke,s.width] if s else [owner,creation_kind,w.layers.primitive_mode]
	if signature!=style_signature:
		style_signature=signature
		if s:load_style(s)
		else:
			fill_switch.set_pressed_no_signal(fill.color.a>0)
			stroke_switch.set_pressed_no_signal(stroke.color.a>0)
	style_title.text=(L10n.t("Правка · ")+str(owner.name)) if s else (L10n.t("Новый контур") if creation_kind!="" or w.layers.primitive_mode!="" else L10n.t("Новые цвета"))
	style_title.tooltip_text=L10n.t("Поля оформления относятся к этому контуру") if s else L10n.t("Цвета и ширина для следующего нового рисунка. После выбора существующей кривой показаны её свойства.")
	var protected=host.workspace.layers.protected(owner)
	fill_switch.disabled=protected or creation_kind=="line" or (s!=null and not s.closed)
	fill.disabled=fill_switch.disabled
	stroke_switch.disabled=protected
	stroke.disabled=protected
	width.editable=not protected
	apply_style.disabled=protected or (s==null and creation_kind=="")
	apply_style.text=L10n.t("Применить") if s or creation_kind!="" else L10n.t("Цвета")

func style_changed(is_fill,c):
	if style_busy or host.group_keys.active:return
	if is_fill:
		fill_switch.set_pressed_no_signal(c.a>0)
		if c.a>0:prior_fill_alpha=c.a
	else:
		stroke_switch.set_pressed_no_signal(c.a>0)
		if c.a>0:prior_stroke_alpha=c.a

func style_toggle(is_fill,on):
	if style_busy or host.group_keys.active:return
	var picker=fill if is_fill else stroke
	var c=picker.color
	if on:c.a=prior_fill_alpha if is_fill else prior_stroke_alpha
	else:
		if c.a>0:
			if is_fill:prior_fill_alpha=c.a
			else:prior_stroke_alpha=c.a
		c.a=0
	picker.color=c
	if not is_fill and on and width.value<=0:width.value=4
	if style_target()!=null:_style()
	elif creation_kind!="" and _shape():_style()

func _style() -> void:
	if not host.workspace.layers.guard("fill"):return
	var s=style_target()
	if not s and creation_kind!="":s=_shape()
	if s:
		var next:=Contour.copy_shape(s)
		_set_style(next)
		if creation_kind=="" and not s.closed:next.fill=s.fill
		if next.fill==s.fill and next.stroke==s.stroke and is_equal_approx(next.width,s.width):return
		var owner=style_owner()
		if not is_instance_valid(owner):return
		var error=preload("topology.gd").new().commit(host,owner,next,L10n.t("Оформление контура"))
		if error!="":hint.text=error
		style_signature=[]
		style_sync()
	else:
		hint.text=L10n.t("Эти цвета и ширина будут использованы при создании контура.")

func _commit(s: Shape, title: String) -> void:
	active = s.svg_id
	var error=preload("topology.gd").new().commit(host,target,s,title)
	_refresh()
	if error!="":hint.text=error

func _matrix(s: Shape) -> Transform2D:
	# The 2D editor applies pan and zoom through the viewport's global canvas.
	var base:Transform2D = host.canvas_for(target)
	return base * s.matrix if s else base

func _hit(s: Shape, cursor: Vector2) -> Array:
	var m := _matrix(s)
	var hit=Giz.nearest(Giz.Gesture.handles(s,m),cursor)
	if not hit:return []
	return [hit[0]%Contour.count(s),["anchor","in","out"][hit[1]]]

func _press(event: InputEventMouseButton) -> void:
	var s := _shape()
	start = event.position
	var m := _matrix(s)
	if is_zero_approx(m.determinant()):
		hint.text = L10n.t("Нулевой масштаб. Проверьте преобразование слоя.")
		return
	var hit := _hit(s,start) if s else []
	if not hit.is_empty():
		if hit[0] == 0 and hit[1] == "anchor" and not event.shift_pressed and extending and not s.closed and creation_kind!="line" and Contour.count(s) >= 2:
			_close()
			return
		draft = Contour.copy_shape(s)
		index = hit[0]
		kind = "pair" if event.shift_pressed and hit[1] == "anchor" else hit[1]
	elif not s or (not s.closed and extending):
		draft = Contour.copy_shape(s) if s else Contour.fresh(target.document)
		if not s or creation_kind!="":
			_set_style(draft)
		index = draft.curve.point_count
		var placement=host.snap.point(start,target,s.svg_id if s else "")
		draft.curve.add_point(m.affine_inverse() * placement)
		kind = "append"
	update_overlays()

func _move(cursor: Vector2, paired: bool) -> void:
	if not draft:
		return
	var m := _matrix(draft)
	if is_zero_approx(m.determinant()):
		_cancel()
		return
	var local := m.affine_inverse() * cursor
	if kind == "append" and cursor.distance_to(start) < 3.0:
		local = draft.curve.get_point_position(index)
	Contour.change(draft,index,kind,local,paired or kind in ["pair","append"])
	update_overlays()

func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if host.group_keys.active:return false
	if not enabled.button_pressed or not is_instance_valid(target) or not target.is_inside_tree() or host.workspace.layers.protected(target):
		return false
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed():
		if event.keycode == KEY_ESCAPE:
			if draft:
				_cancel()
			else:
				enabled.button_pressed = false
			return true
		if event.keycode == KEY_ENTER:
			_finish()
			return true
	if event is InputEventMouseMotion and draft:
		_move(event.position,event.shift_pressed)
		return true
	if event is InputEventMouseMotion and host.snap.magnet.button_pressed:
		var shape=_shape()
		host.snap.point(event.position,target,shape.svg_id if shape else "")
		update_overlays()
		return false
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel()
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event)
			elif draft:
				if event.position == start and kind != "append":
					_cancel()
				else:
					_move(event.position,event.shift_pressed)
					if draft:
						_commit(draft,L10n.t("Добавить точку") if kind == "append" else L10n.t("Изменить кривую"))
			return true
	return false

func _forward_canvas_draw_over_viewport(overlay: Control) -> void:
	canvas = overlay
	if not enabled.button_pressed or not is_instance_valid(target) or not target.is_inside_tree():
		return
	var s := draft if draft else _shape()
	if not s:
		return
	var m := _matrix(s)
	var items=Giz.Gesture.handles(s,m)
	var hit=Giz.nearest(items,overlay.get_local_mouse_position())
	var active=[index,1 if kind=="in" else 2 if kind=="out" else 0] if draft else []
	Giz.draw_curve(overlay,s,m,items,active,[],hit.slice(0,2),draft!=null,[],-1)
	if extending and not s.closed and s.curve.point_count>1:
		Giz.ring(overlay,m*s.curve.get_point_position(0),Giz.OK)
