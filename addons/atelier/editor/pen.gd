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
const HexField = preload("hex_field.gd")
var fill_hex = HexField.new()
var stroke_hex = HexField.new()
# A selection describes an existing path, never the defaults for the next one.
var brush = [Color("#f09353"), Color("#512f46"), 4.0]
var fill := ColorPickerButton.new()
var style_row:=HFlowContainer.new()
var style_title:=Label.new()
var fill_switch:=Button.new()
var stroke_switch:=Button.new()
var apply_style:=Button.new()
var copy_defaults=Button.new()
var style_signature=[]
var style_busy=false
var style_path=OptionButton.new()
var path_owner
var path_id=""
var preview={}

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
var temporary_ink=[]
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
	list.tooltip_text=L10n.pair("Выберите открытый путь для продолжения","Select an open path to continue")
	list.allow_reselect=true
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
	style_title.custom_minimum_size.x=130
	style_title.add_theme_color_override("font_color",Color("79ddca"))
	style_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	style_path.custom_minimum_size.x=115
	style_path.fit_to_longest_item=false
	style_path.item_selected.connect(func(idx):
		path_id=style_path.get_item_metadata(idx)
		style_sync()
		if host.edit_screen.active:host.edit_screen.refresh()
		host.redraw_atelier())
	style_row.add_child(style_path)
	for field in [fill,stroke]:
		field.get_popup().about_to_popup.connect(begin_preview)
		field.popup_closed.connect(finish_preview)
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
	brush = EditorInterface.get_editor_settings().get_project_metadata("atelier_pen", "brush", brush)
	fill.color=brush[0]
	style_row.add_child(fill_hex)
	fill_hex.setup(fill, fill_switch.text, _style)
	fill.custom_minimum_size.x=45
	style_row.add_child(stroke_switch)
	style_row.add_child(stroke)
	stroke.color=brush[1]
	style_row.add_child(stroke_hex)
	stroke_hex.setup(stroke, stroke_switch.text, _style)
	stroke.custom_minimum_size.x=45
	fill.color_changed.connect(func(c):style_changed(true,c))
	stroke.color_changed.connect(func(c):style_changed(false,c))
	fill_switch.toggled.connect(func(on):style_toggle(true,on))
	stroke_switch.toggled.connect(func(on):style_toggle(false,on))
	width.min_value = 0
	width.max_value = 256
	width.step = 0.1
	width.value = brush[2]
	width.value_changed.connect(func(value):
		if style_busy or not width.editable:return
		if style_target()!=null:
			if not preview and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				begin_preview()
				if preview:finish_width_on_release(preview)
			if preview:show_preview()
			else:_style()
		elif creating():
			remember(2,value)
			if creation_kind!="" and _shape():_style())
	width.suffix = "px"
	width.custom_minimum_size.x=75
	width.tooltip_text=L10n.pair("Толщина обводки в пикселях","Stroke width in pixels")
	style_row.add_child(width)
	apply_style.text=L10n.t("Применить")
	apply_style.tooltip_text=L10n.t("Применить цвета, прозрачность и толщину к выбранной кривой одной операцией")
	apply_style.pressed.connect(_style)
	style_row.add_child(apply_style)
	apply_style.hide() # Preserve legacy command for scripts.
	var sep=VSeparator.new()
	style_row.add_child(sep)
	host.snap.setup(host,style_row)
	copy_defaults.text=L10n.pair("Для новых путей","Use for new paths")
	copy_defaults.tooltip_text=L10n.pair("Запомнить цвета и ширину этого пути для рисования","Copy these colors and width to the drawing defaults")
	copy_defaults.pressed.connect(func():
		var s=style_target()
		if s and not copy_defaults.disabled:remember_edits(brush.duplicate(),[s.fill,s.stroke,s.width]))
	style_row.add_child(copy_defaults)
	use_brush()
	panel.add_child(hint)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 44
	host.workspace.add_page(panel,L10n.t("Перо"))
	EditorInterface.get_selection().selection_changed.connect(_selection)
	get_undo_redo().version_changed.connect(_history)
	_selection()

func close() -> void:
	finish_preview(false)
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
	if next and next.has_meta("atelier_image"):next=null
	if SceneLink.root(next,EditorInterface.get_edited_scene_root()):next=null
	if next==target and is_instance_valid(next):
		if not is_same(target.document,last_doc):_refresh()
		return
	creation_kind=""
	if draft:_cancel()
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
		if active=="":use_brush(true)
		host.workspace.show_page(panel)
	else:
		creation_kind=""
		extending=false
	_message()
	style_sync()

func _cancel() -> void:
	host.snap.clear()
	if draft and is_instance_valid(target):
		target.pen_preview=null
		target.queue_redraw()
		host.redraw_atelier()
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
	close_btn.disabled = not s or s.closed or s.curve.point_count < 2
	_message()

func _message() -> void:
	if not is_instance_valid(target):
		hint.text = L10n.t("Выберите векторный рисунок или нажмите «Создать → Рисунок».")
	elif not enabled.button_pressed:
		hint.text = L10n.t("Включите «Рисовать». Для прозрачной заливки поставьте A = 0, для отключения штриха — ширину 0.")
	else:
		var s := _shape()
		var mode := L10n.pair("Enter — новый путь · Первый узел — замкнуть · Выберите путь в списке, чтобы продолжить","Enter starts a new path · First node closes · Select an open path to continue")
		if s and (s.closed or not extending):mode=L10n.pair("Клик вне узла — новый путь","Click away from a node to start a new path")
		elif creation_kind=="outline":mode=L10n.t("Замкнутый контур: первая точка или Enter замкнуть, без заливки")
		elif creation_kind=="form":mode=L10n.t("Форма: первая точка или Enter замкнуть и залить")
		hint.text = mode + L10n.pair(". Тяните для изгиба. Shift от узла — пара ручек. Esc — отменить жест.",". Drag to curve. Shift-drag a node for paired handles. Esc cancels the gesture.")
	if host.workspace.draw_quick.alive:host.workspace.draw_quick.refresh()

func _choose(i: int) -> void:
	creation_kind=""
	active = list.get_item_text(i) if i > 0 else ""
	_sync_nodes_path()
	if i == 0: use_brush(true)
	extending = true
	_refresh()
	enabled.button_pressed = true

func _new() -> void:
	if is_instance_valid(target):
		_choose(0)

func begin_creation(which):
	creation_kind=which
	use_brush(true)
	creation_fill=fill.color
	creation_fill.a=0.0 if which!="form" else (creation_fill.a if creation_fill.a>0 else prior_fill_alpha)
	fill.color=creation_fill
	fill_hex.sync_color()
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
	else:
		active=""
		use_brush(true)
		_refresh()
		style_sync()

func _close() -> void:
	var s := _shape()
	if not s or s.closed or s.curve.point_count < 2:
		return
	var next := Contour.copy_shape(s)
	if creation_kind in ["outline","form"] and Contour.count(s)<3:
		hint.text=L10n.t("Для замкнутого контура нужны три точки.")
		return
	Contour.connect_ends(next)
	if creation_kind in ["outline","form"]:next.fill=fill.color
	elif next.has_meta("_atelier_pen_close"):
		var style=next.get_meta("_atelier_pen_close")
		next.fill=style.fill
		# Restore a fill-only brush on close unless the temporary ink was edited.
		if style.get("preview")==[next.stroke,next.width]:
			next.stroke=style.stroke
			next.width=style.width
		next.remove_meta("_atelier_pen_close")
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

func creating():
	var layers=host.workspace.layers
	return host.edit_screen.color_tools.active=="bucket" or creation_kind!="" or (layers.primitive_mode!="" and not layers.primitive_drawn) or (enabled.button_pressed and active=="")

func style_owner():
	if EditorInterface.get_selection().get_selected_nodes().size()>1:return null
	if enabled.button_pressed and is_instance_valid(target):return target
	return host.chosen if host.chosen is Art else null

func style_target():
	var n=style_owner()
	if creating() or not is_instance_valid(n):return null
	if enabled.button_pressed and n==target and _shape():return _shape()
	if enabled.button_pressed and n==target and active=="":return null
	var shapes=n.document.get("shapes",[])
	if host.nodes.art==n and host.nodes.toggle.button_pressed and host.nodes.active>=0 and host.nodes.active<shapes.size():
		var s=shapes[host.nodes.active]
		if s.compound_owner!="" and s.compound_owner!=s.svg_id:
			for parent in shapes:
				if parent.svg_id==s.compound_owner:return parent
		return s if s.curve else null
	var curves=shapes.filter(func(s):return s.curve and s.png.is_empty() and (s.compound_owner=="" or s.compound_owner==s.svg_id))
	if curves.size()==1:return curves[0]
	if n==path_owner and path_id!="":
		for s in curves:
			if s.svg_id==path_id:return s
	return null

func remember(channel, value):
	if brush[channel] == value: return
	var settings=EditorInterface.get_editor_settings()
	if channel==2 and value==0 and brush[2]>0:
		settings.set_project_metadata("atelier_pen","last_width",brush[2])
	if channel==1 and value.a==0 and brush[1].a>0:
		settings.set_project_metadata("atelier_pen","last_stroke_alpha",brush[1].a)
	brush[channel] = value
	settings.set_project_metadata("atelier_pen", "brush", brush)

# Remember only deliberate changes. Applying a fill to a stroke-less SVG
# must not reset the width or switch off the next line.
func remember_edits(before, after):
	for i in 3:
		if before[i] == after[i]: continue
		var value = after[i]
		# A color edit on an already disabled channel is not a toggle.
		if i < 2 and before[i].a == 0 and value.a == 0:
			value.a = brush[i].a
		remember(i, value)

func use_brush(new_path=false):
	fill.color = brush[0]
	stroke.color = brush[1]
	width.set_value_no_signal(brush[2])
	# Start open paths with visible ink, without changing the shared fill-only
	# brush or overriding a later explicit zero on this path.
	temporary_ink=[]
	if new_path and creation_kind in ["","line"]:
		var settings=EditorInterface.get_editor_settings()
		if width.value<=0:
			width.set_value_no_signal(settings.get_project_metadata("atelier_pen","last_width",4.0))
		if stroke.color.a<=0:
			stroke.color.a=settings.get_project_metadata("atelier_pen","last_stroke_alpha",1.0)
		if creation_kind=="line":fill.color.a=0
		elif brush[1].a==0 or brush[2]==0:temporary_ink=[stroke.color,width.value]
	prior_fill_alpha = fill.color.a if fill.color.a > 0 else 1.0
	prior_stroke_alpha = stroke.color.a if stroke.color.a > 0 else 1.0
	fill_switch.set_pressed_no_signal(fill.color.a > 0)
	stroke_switch.set_pressed_no_signal(stroke.color.a > 0)
	fill_hex.sync_color()
	stroke_hex.sync_color()

func load_style(s):
	style_busy=true
	fill.color=s.fill
	stroke.color=s.stroke
	width.set_value_no_signal(s.width)
	fill_hex.sync_color()
	stroke_hex.sync_color()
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
	var owner=style_owner()
	if owner!=path_owner:
		path_owner=owner
		path_id=""
	var choices=[]
	if is_instance_valid(owner) and not creating() and not enabled.button_pressed and not host.nodes.toggle.button_pressed:
		for item in owner.document.get("shapes",[]):
			if item.curve and item.png.is_empty() and item.compound_owner in ["",item.svg_id]:choices.append(item.svg_id)
	style_path.visible=choices.size()>1
	if style_path.visible and style_path.get_meta("choices",[])!=choices:
		style_path.set_meta("choices",choices)
		style_path.clear()
		style_path.add_item(L10n.pair("Выбор пути","Choose path"))
		style_path.set_item_metadata(0,"")
		for id in choices:
			style_path.add_item(id)
			style_path.set_item_metadata(style_path.item_count-1,id)
	if style_path.visible:style_path.select(choices.find(path_id)+1)
	var s=style_target()
	if preview and (owner!=preview.owner or s!=preview.source):finish_preview(false)
	var signature=[owner,s.svg_id,s.fill,s.stroke,s.width] if s else [owner,creation_kind,w.layers.primitive_mode,host.edit_screen.color_tools.active=="bucket"]
	if signature!=style_signature:
		style_signature=signature
		if s:load_style(s)
		elif host.edit_screen.color_tools.active=="bucket":use_brush()
		elif w.layers.primitive_mode!="":use_brush(w.layers.primitive_mode=="pencil")
		else:
			fill_switch.set_pressed_no_signal(fill.color.a>0)
			stroke_switch.set_pressed_no_signal(stroke.color.a>0)
	var mixed=EditorInterface.get_selection().get_selected_nodes().size()>1
	var reason=""
	if mixed:reason=L10n.pair("Выберите один слой","Select one layer")
	elif owner and (SceneLink.root(owner,EditorInterface.get_edited_scene_root()) or (owner.symbol and not owner.symbol_master)):reason=L10n.pair("Откройте оригинал","Edit the original")
	elif host.workspace.layers.protected(owner):reason=L10n.pair("Слой закрыт","Layer locked")
	elif not s and not creating():reason=L10n.pair("Выберите путь","Choose a path")
	var protected=reason!=""
	style_title.text=reason if protected else (str(owner.name) if s else L10n.t("Новый контур"))
	style_title.tooltip_text=reason if protected else (str(owner.name)+" / "+s.svg_id if s else L10n.pair("Цвета следующего пути","Colors for the next path"))
	var bucket=host.edit_screen.color_tools.active=="bucket"
	if bucket and not protected:
		style_title.text=L10n.pair("Заливка","Bucket")
		style_title.tooltip_text=L10n.pair("Цвет для закрытого контура под курсором","Fill color for the closed path under the pointer")
	style_path.disabled=mixed or host.workspace.layers.protected(owner) or (owner!=null and owner.symbol!=null and not owner.symbol_master)
	copy_defaults.visible=s!=null
	copy_defaults.disabled=protected or not s or s.fill_gradient!=null or s.stroke_gradient!=null
	fill_switch.text=L10n.pair("Тон заливки","Fill tint") if s and s.fill_gradient else L10n.t("Заливка")
	stroke_switch.text=L10n.pair("Тон обводки","Stroke tint") if s and s.stroke_gradient else L10n.t("Штрих")
	fill_switch.disabled=protected or w.layers.primitive_mode=="pencil" or creation_kind=="line" or (s!=null and not s.closed)
	fill.disabled=fill_switch.disabled
	stroke_switch.disabled=protected or bucket
	stroke.disabled=stroke_switch.disabled
	fill_hex.editable=not fill.disabled
	stroke_hex.editable=not stroke.disabled
	width.editable=not protected and not bucket
	apply_style.disabled=protected or (s==null and creation_kind=="")
	apply_style.text=L10n.t("Применить") if s or creation_kind!="" else L10n.t("Цвета")

func style_changed(is_fill,c):
	if style_busy or host.group_keys.active:return
	if (fill.disabled if is_fill else stroke.disabled):return
	if style_target()==null and creating():remember(0 if is_fill else 1,c)
	if is_fill:
		fill_switch.set_pressed_no_signal(c.a>0)
		if c.a>0:prior_fill_alpha=c.a
	else:
		stroke_switch.set_pressed_no_signal(c.a>0)
		if c.a>0:prior_stroke_alpha=c.a
	if preview:
		show_preview()
	elif style_target() or (creation_kind!="" and _shape()):_style()

# Popup changes are transient and use the same render path as Pen.
func finish_width_on_release(state):
	while is_same(state,preview) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and is_instance_valid(host):
		await host.get_tree().process_frame
	if is_same(state,preview):finish_preview()

func begin_preview():
	var s=style_target()
	if not s or draft or preview or not host.workspace.layers.guard("fill"):return
	preview={"owner":style_owner(),"source":s,"shape":Contour.copy_shape(s)}

func show_preview():
	if not preview or not is_instance_valid(preview.owner):return
	if style_target()!=preview.source or style_owner()!=preview.owner:return
	apply_fields(preview.source,preview.shape)
	preview.owner.pen_preview=preview.shape
	preview.owner.queue_redraw()
	host.redraw_atelier()

func finish_preview(commit=true):
	if preview.is_empty():return
	var state=preview
	preview={}
	var owner=state.owner
	if not is_instance_valid(owner):return
	if owner.pen_preview==state.shape:
		owner.pen_preview=null
		owner.queue_redraw()
		host.redraw_atelier()
	if commit and owner==style_owner() and state.source==style_target():_style()
	else:style_signature=[]

func style_toggle(is_fill,on):
	if style_busy or host.group_keys.active:return
	var picker=fill if is_fill else stroke
	if picker.disabled:return
	var c=picker.color
	if on:c.a=prior_fill_alpha if is_fill else prior_stroke_alpha
	else:
		if c.a>0:
			if is_fill:prior_fill_alpha=c.a
			else:prior_stroke_alpha=c.a
		c.a=0
	picker.color=c
	if is_fill: fill_hex.sync_color()
	else: stroke_hex.sync_color()
	if style_target()==null and creating():remember(0 if is_fill else 1,c)
	if not is_fill and on and width.value<=0:
		width.set_value_no_signal(4)
		if creating():remember(2,4)
	if style_target()!=null:_style()
	elif creation_kind!="" and _shape():_style()

func apply_fields(s,next):
	_set_style(next)
	if creation_kind=="" and not s.closed:next.fill=s.fill
	# Do not round imported stroke widths during a color-only edit.
	if is_equal_approx(width.value,clampf(snappedf(s.width,width.step),width.min_value,width.max_value)):next.width=s.width

func _style() -> void:
	if preview or not host.workspace.layers.guard("fill"):return
	var s=style_target()
	if not s and creation_kind!="":s=_shape()
	if s:
		var next:=Contour.copy_shape(s)
		apply_fields(s,next)
		if next.fill==s.fill and next.stroke==s.stroke and is_equal_approx(next.width,s.width):return
		_save_style(s,next)
	else:
		hint.text=L10n.t("Эти цвета и ширина будут использованы при создании контура.")

# The eyedropper commits just one channel. Do not implicitly apply or
# discard a staged edit in another field.
func apply_sample(is_fill:bool,color:Color)->String:
	var layers=host.workspace.layers
	if not layers.guard("fill"):return layers.status.text
	var s=style_target()
	var brush_only=s==null
	if brush_only and not creating():return style_title.text
	if brush_only and creation_kind!="" and not is_fill:s=_shape()
	if s:
		if not brush_only:
			var other_changed=stroke.color!=s.stroke if is_fill else fill.color!=s.fill
			var shown_width=clampf(snappedf(s.width,width.step),width.min_value,width.max_value)
			if other_changed or not is_equal_approx(width.value,shown_width):
				return L10n.pair("Сначала примените другие изменения стиля.", "Apply the other pending style edits first.")
		var next=Contour.copy_shape(s)
		if is_fill:next.fill=color
		else:next.stroke=color
		if s.fill!=next.fill or s.stroke!=next.stroke:
			var message=_save_style(s,next)
			if message!="":return message
		elif not brush_only:load_style(s)
	if brush_only:
		var field=fill if is_fill else stroke
		field.color=color
		field.color_changed.emit(color)
	if not is_fill and width.value<=0:return L10n.pair("Цвет задан. Ширина штриха 0.", "Color set. Stroke width is 0.")
	return ""

func _save_style(s,next)->String:
	var owner=style_owner()
	if not is_instance_valid(owner):return L10n.t("Рисунок защищён или скрыт.")
	var error=preload("topology.gd").new().commit(host,owner,next,L10n.t("Оформление контура"))
	if error!="":hint.text=error

	style_signature=[]
	style_sync()
	return error

# Keep Nodes on the authored path even after Finish arms a fresh Pen stroke.
func _sync_nodes_path():
	var nodes=host.nodes
	if active=="" or not is_instance_valid(target) or nodes.art!=target:return
	for i in nodes.picker.item_count:
		var idx=nodes.picker.get_item_metadata(i)
		if idx>=target.document.shapes.size() or target.document.shapes[idx].svg_id!=active:continue
		if nodes.active!=idx:
			nodes.picker.select(i)
			nodes.picker.item_selected.emit(i)
		return

func _commit(s: Shape, title: String) -> void:
	active = s.svg_id
	if kind=="append":extending=true
	var error=preload("topology.gd").new().commit(host,target,s,title)
	_refresh()
	if error=="":_sync_nodes_path()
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
		if hit[0] == 0 and hit[1] == "anchor" and not event.shift_pressed and extending and not s.closed and Contour.count(s) >= 2:
			_close()
			return
		draft = Contour.copy_shape(s)
		index = hit[0]
		kind = "pair" if event.shift_pressed and hit[1] == "anchor" else hit[1]
	else:
		# Only an explicit path choice or an in-progress stroke extends a path.
		if s and (s.closed or not extending):
			_new()
			s=null
			m=_matrix(null)
		draft = Contour.copy_shape(s) if s else Contour.fresh(target.document)
		if not s or creation_kind!="":
			_set_style(draft)
			# Only a fresh ordinary Pen path defers its fill until explicit close.
			if not s and draft.fill.a>0:
				var style={"fill":draft.fill}
				if temporary_ink==[draft.stroke,draft.width]:
					style.preview=temporary_ink
					style.stroke=brush[1]
					style.width=brush[2]
				draft.set_meta("_atelier_pen_close",style)
				draft.fill.a=0
		index = draft.curve.point_count
		var placement=host.snap.point(start,target,s.svg_id if s else "")
		draft.curve.add_point(m.affine_inverse() * placement)
		kind = "append"
	if draft:
		draft.ensure_ids()
		target.pen_preview=draft
		target.queue_redraw()
		host.redraw_atelier()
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
	var mode=Contour.node_mode(draft,index)
	var mirror=paired or kind in ["pair","append"] or mode==2
	Contour.change(draft,index,kind,local,mirror)
	if kind in ["anchor","append"]:
		Contour.update_auto(draft)
	elif mode in [1,3]:
		if not mirror:
			var v=local-draft.curve.get_point_position(index)
			var j=Contour.incoming_index(draft,index)
			if kind=="in":
				draft.curve.set_point_out(index,-v.normalized()*_shape().curve.get_point_out(index).length())
			else:
				draft.curve.set_point_in(j,-v.normalized()*_shape().curve.get_point_in(Contour.incoming_index(_shape(),index)).length())
		if mode==3:Contour.set_mode(draft,index,1)
	target.queue_redraw()
	host.redraw_atelier()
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
	if not enabled.button_pressed or not is_instance_valid(target) or not target.is_visible_in_tree():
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
