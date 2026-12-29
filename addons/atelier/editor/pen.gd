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
var primitive_destination:=OptionButton.new()
var fill_switch:=Button.new()
var stroke_switch:=Button.new()
var apply_style:=Button.new()
var copy_defaults=Button.new()
var style_signature=[]
var style_key={}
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
var finished_path := false
var dismiss_on_click := false
var at_start := false
var hover_position := Vector2.INF
var creation_kind=""
var creation_fill=Color.WHITE
var temporary_ink=[]
var last_doc: Dictionary
var canvas: Control
# Only endpoints created in this active drawing session can be stepped back.
var appended_ids:Array[String]=[]
var smooth_next:=false
var brush_cap:="round"
var brush_join:="round"

# Session defaults only. Existing material, imports and style keys are
# always read from their own shape by the regular W editor.
func new_stroke_style(closed:=false)->Dictionary:
	var style:={}
	if brush_join!="miter":style.join=brush_join
	if not closed and brush_cap!="butt":
		style.start={"cap":brush_cap}
		style.end={"cap":brush_cap}
	return style


const HANDLE_DRAG_PX := Giz.Gesture.HANDLE_DRAG_PX
var end_menu=PopupMenu.new()

func setup(plugin):
	host=plugin
	panel.add_child(end_menu)
	end_menu.add_item(L10n.pair("Завершить путь","Finish path"),1)
	end_menu.add_item(L10n.pair("Пришить к линии…","Stitch to curve…"),2)
	end_menu.id_pressed.connect(func(id):
		if id==1:_finish()
		else:stitch_endpoint())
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
	primitive_destination.add_item(L10n.pair("Новый слой","New layer"))
	primitive_destination.add_item(L10n.pair("В выбранный слой","Into selected layer"))
	primitive_destination.fit_to_longest_item=false
	primitive_destination.clip_text=true
	primitive_destination.allow_reselect=true
	primitive_destination.custom_minimum_size.x=105*EditorInterface.get_editor_scale()
	primitive_destination.tooltip_text=L10n.pair("Куда добавить следующий контур: отдельный слой или выбранный слой.","Where to place the next path: a separate layer or the selected layer.")
	primitive_destination.item_selected.connect(func(i):
		if not host.workspace.layers.set_primitive_append(i==1):
			primitive_destination.select(int(host.workspace.layers.primitive_append))
		if host.edit_screen.active:host.edit_screen.refresh())
	style_row.add_child(primitive_destination)
	primitive_destination.hide()
	style_path.custom_minimum_size.x=115
	style_path.fit_to_longest_item=false
	style_path.item_selected.connect(func(idx):
		var owner=style_owner()
		var requested:String=style_path.get_item_metadata(idx)
		if host.picking.has_method("select_path_targets"):
			if requested=="":
				host.picking.clear_path_targets()
			elif is_instance_valid(owner) and not host.picking.select_path_targets([{"art":owner,"id":requested}]):
				style_sync()
				return
		path_id=requested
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
	width.max_value = Contour.STROKE_WIDTH_MAX
	width.step = Contour.STROKE_WIDTH_STEP
	width.value = brush[2]
	width.value_changed.connect(func(value):
		if style_busy or not width.editable:return
		stroke_switch.set_pressed_no_signal(stroke.color.a>0 and value>0)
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
	finished_path=false
	at_start=false
	appended_ids.clear()
	if draft:_cancel()
	target=next
	active = ""
	extending = true
	enabled.disabled = not is_instance_valid(target)
	if enabled.disabled:
		enabled.set_pressed_no_signal(false)
	_refresh()

func _history() -> void:
	if editing_line_key():host.line_style.sync_key_strip.call_deferred()
	if is_instance_valid(target) and not is_same(target.document,last_doc):
		_refresh()

func _toggle(on: bool) -> void:
	finished_path=false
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
	dismiss_on_click=false
	host.snap.clear()
	if draft and is_instance_valid(target):
		target.pen_preview=null
		target.queue_redraw()
		host.redraw_atelier()
	draft = null
	hover_position=Vector2.INF
	kind = ""
	index = -1
	update_overlays()

func _shape() -> Shape:
	if is_instance_valid(target):
		for s in target.document.get("shapes",[]):
			if s.svg_id == active and s.ink_visible and s.curve and s.png.is_empty():
				return s
	return null

func _refresh() -> void:
	_cancel()
	list.clear()
	list.add_item(L10n.t("＋ Новый"))
	if is_instance_valid(target):
		last_doc = target.document
		for s in last_doc.get("shapes",[]):
			if s.curve and s.ink_visible and s.png.is_empty():
				list.add_item(s.contour_name if s.contour_name!="" else s.svg_id)
				list.set_item_metadata(list.item_count-1,s.svg_id)
				if s.svg_id == active:
					list.select(list.item_count-1)
	var s := _shape()
	# History also refreshes this list while Nodes owns the shared paint
	# fields. The last Pen path can belong to another contour of this Art.
	if s and enabled.button_pressed and creation_kind=="":
		load_style(s)
	close_btn.disabled = not s or s.closed or s.curve.point_count < 2
	_message()

func _message() -> void:
	if not is_instance_valid(target):
		hint.text = L10n.t("Выберите векторный рисунок или нажмите «Создать → Рисунок».")
	elif not enabled.button_pressed:
		hint.text = L10n.t("Включите «Рисовать». Для прозрачной заливки поставьте A = 0, для отключения штриха — ширину 0.")
	elif finished_path:
		hint.text=L10n.pair("Конец — продолжить · + Путь или Alt+щелчок — новый путь · Esc или щелчок снаружи — снять выделение","Click an end to resume · + Path or Alt-click to start another · Esc or click outside to deselect")
	else:
		var s := _shape()
		var mode := L10n.pair("Enter или Ctrl+щелчок вне узлов — завершить · Shift — шаг 45° · Alt — отдельный путь","Enter or Ctrl-click away to finish · Shift snaps to 45° · Alt starts separately")
		if s and extending and not s.closed:mode=L10n.pair("Конец — угол, повтор — завершить · Ctrl+щелчок вне узлов — завершить · Shift — шаг 45°","Click end to corner, again to finish · Ctrl-click away to finish · Shift snaps to 45°")
		if s and (s.closed or not extending):mode=L10n.pair("Клик вне узла — новый путь","Click away from a node to start a new path")
		elif creation_kind=="line":mode=L10n.pair("V — тяните середину для изгиба · Shift — 45° · N — узлы","V · Drag the middle to bend · Shift snaps to 45° · N for Nodes")
		elif creation_kind in ["outline","form"]:
			mode=L10n.pair("Первая точка или Enter — замкнуть · заливка на панели · Shift — шаг 45° · текущий конец — угол","First point or Enter to close · Set fill above · Shift snaps to 45° · Click end for a corner")
		if creation_kind!="line":
			var end_index=0 if at_start else -1
			var tangent=Vector2.ZERO
			if s and extending and not s.closed and s.curve.point_count:
				if not at_start:end_index=s.curve.point_count-1
				tangent=s.curve.get_point_in(end_index) if at_start else s.curve.get_point_out(end_index)
			if not tangent.is_zero_approx():
				mode=L10n.pair("Щёлкните по концу для прямого продолжения","Click the endpoint to continue straight")+" · "+mode
			else:
				mode=L10n.pair("Тяните от 7 пикселей для изгиба","Drag 7 px or more to bend")+" · "+mode
		hint.text = mode + L10n.pair(". Двойной щелчок по последней точке — завершить. ПКМ или Backspace — убрать новый узел. Shift+ПКМ по концу — шов. Esc — отменить жест.",". Double-click the last point to finish. Right-click or Backspace removes the last new point. Shift-right-click the end to stitch. Esc cancels the gesture.")
	if host.workspace.draw_quick.alive:host.workspace.draw_quick.refresh()

func _choose(i: int) -> void:
	finished_path=false
	appended_ids.clear()
	creation_kind=""
	active = list.get_item_metadata(i) if i > 0 else ""
	at_start=false
	_sync_nodes_path()
	if i == 0: use_brush(true)
	extending = true
	_refresh()
	enabled.button_pressed = true

func resume(s,from_start):
	if not is_instance_valid(target) or not target.document.shapes.has(s) or s.closed or not s.ink_visible:return
	for i in range(1,list.item_count):
		if list.get_item_metadata(i)!=s.svg_id:continue
		_choose(i)
		at_start=from_start
		_message()
		style_sync()
		update_overlays()
		return

func continue_near(cursor):
	var best=10.0*Giz.scale_ui()
	var choice=[]
	for s in target.document.get("shapes",[]):
		if not s.curve or s.closed or not s.ink_visible or s.curve.point_count<2 or not s.png.is_empty():continue
		if target.preview_layer!="" and (not s.layers or s.layers[0]!=target.preview_layer):continue
		var m=_matrix(s)
		if is_zero_approx(m.determinant()):continue
		for i in [0,s.curve.point_count-1]:
			var d=cursor.distance_to(m*s.curve.get_point_position(i))
			if d<best:
				best=d
				choice=[s,i==0]
	return choice

func _new(keep_preset := false) -> void:
	if is_instance_valid(target):
		var preset: String = creation_kind
		_choose(0)
		if keep_preset and preset != "":
			begin_creation(preset if preset == "line" else closed_preset())

func closed_preset() -> String:
	return "form" if brush[0].a>0 else "outline"

func begin_creation(which):
	finished_path=false
	at_start=false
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
	appended_ids.clear()
	at_start=false
	extending = false
	if creation_kind=="line":
		creation_kind=""
		host.workspace.run("pick")
	else:
		finished_path=host.edit_screen.active and _shape()!=null
		active=""
		use_brush(true)
		_refresh()
		style_sync()

func _closing_shape() -> Shape:
	var s := _shape()
	if not s or s.closed or s.curve.point_count < 2:return null
	if creation_kind in ["outline","form"] and Contour.count(s)<3:
		hint.text=L10n.t("Для замкнутого контура нужны три точки.")
		return null
	var next := Contour.copy_shape(s)
	Contour.connect_ends(next)
	if creation_kind in ["outline","form"]:next.fill=fill.color
	else:Contour.restore_fill(next)
	return next

func _close() -> void:
	var next := draft if kind=="close" else _closing_shape()
	if not next:return
	_commit(next,L10n.t("Замкнуть контур"))
	if creation_kind=="" and host.edit_screen.active and _shape() and _shape().closed:
		finished_path=true
		_message()
	if creation_kind!="" and _shape() and _shape().closed:
		creation_kind=""
		host.workspace.run("pick")

func stroke_caption()->String:
	var layers=host.workspace.layers
	if layers.primitive_mode=="pencil" and layers.pencil_options and layers.pencil_options.draw_fill:
		return L10n.pair("Цвет кисти","Brush color")
	return L10n.t("Штрих")

func stroke_only(s)->bool:
	return host.workspace.layers.primitive_mode=="pencil" or creation_kind=="line" or (s!=null and not s.closed)

func _set_style(s: Shape) -> void:
	apply_creation_style(s,false,creation_kind!="")

func apply_creation_style(s:Shape,defaults:bool,defer_fill:bool=false):
	s.fill = brush[0] if defaults else fill.color
	if defer_fill:s.fill.a=0
	s.stroke = brush[1] if defaults else stroke.color
	s.width = brush[2] if defaults else width.value
	if s.fill.a==0:s.set_meta("_atelier_fill_alpha",prior_fill_alpha)
	if s.stroke.a==0:s.set_meta("_atelier_stroke_alpha",prior_stroke_alpha)

func creating():
	var layers=host.workspace.layers
	return host.edit_screen.color_tools.active=="bucket" or creation_kind!="" or (layers.primitive_mode!="" and not layers.primitive_drawn) or (enabled.button_pressed and active=="")

func style_owner():
	if EditorInterface.get_selection().get_selected_nodes().size()>1:return null
	if enabled.button_pressed and is_instance_valid(target):return target
	return host.chosen if host.chosen is Art else null

func editing_line_key():
	return is_instance_valid(host) and host.line_keys.ready and is_instance_valid(host.line_keys.arm) and host.line_keys.arm.button_pressed and is_instance_valid(host.line_style.panel) and host.line_style.panel.is_visible_in_tree() and host.edit_screen.mode=="nodes"

# Color pickers and gradient handles verify source identity throughout a drag.
# Keep one transient sample until the path, driver, pose or key data changes.
# A sample must always be distinct from the original, even at neutral.
func key_sample(owner,s):
	var keys=host.line_keys
	if owner!=keys.art or s.svg_id!=keys.path or s!=host.line_style.source():return null
	var stamp=[owner,s,keys.token(),keys.position()]
	if style_key.get("stamp")!=stamp or not is_same(style_key.get("data"),owner.parameters):
		var value=keys.display(owner,s)
		style_key={"stamp":stamp,"data":owner.parameters,"source":s,"paint":value if value!=s else s.duplicate(false)}
	return style_key.paint

# A contour address is Art + SVG ID, not its index or the resource instance
# replaced by Undo/style edits. A compound hole has geometry of its own,
# but its enclosing contour owns the visible paint.
func selected_path_count()->int:
	return host.picking.path_targets.size() if host.picking.has_method("selected_paths") else 0

func vector_style_path(s)->bool:
	return is_instance_valid(s) and s.ink_visible and s.curve!=null and s.png.is_empty()

func visible_path_for(owner,s)->bool:
	return vector_style_path(s) and (owner.preview_layer=="" or (not s.layers.is_empty() and s.layers[0]==owner.preview_layer))

func paintable_shape(owner,id:String)->Shape:
	if not is_instance_valid(owner) or id=="":return null
	var shapes=owner.document.get("shapes",[])
	var paths=shapes.filter(func(s):return s.svg_id==id)
	if paths.size()!=1 or not visible_path_for(owner,paths[0]):return null
	var s:Shape=paths[0]
	if s.compound_owner!="" and s.compound_owner!=s.svg_id:
		paths=shapes.filter(func(p):return p.svg_id==s.compound_owner)
		if paths.size()!=1 or not visible_path_for(owner,paths[0]):return null
		s=paths[0]
		if s.compound_owner!="" and s.compound_owner!=s.svg_id:return null
	return s

func paint_target_for(owner,id:String)->Shape:
	var s=paintable_shape(owner,id)
	if s and editing_line_key():return key_sample(owner,s)
	return s

func style_target():
	var n=style_owner()
	if creating() or not is_instance_valid(n) or selected_path_count()>1:return null
	if enabled.button_pressed and n==target:
		return paint_target_for(n,active)
	var shapes=n.document.get("shapes",[])
	if selected_path_count()>0:
		var rows=host.picking.selected_paths()
		if rows.size()!=1 or rows[0].art!=n:return null
		return paint_target_for(n,rows[0].id)
	if host.nodes.art==n and host.nodes.toggle.button_pressed and host.nodes.active>=0 and host.nodes.active<shapes.size():
		return paint_target_for(n,shapes[host.nodes.active].svg_id)
	# If the remembered target became unavailable, do not silently recolor a
	# different visible path merely because it is now the sole candidate.
	if n==path_owner and path_id!="":return paint_target_for(n,path_id)
	var curves=shapes.filter(func(s):return visible_path_for(n,s) and (s.compound_owner=="" or s.compound_owner==s.svg_id))
	return paint_target_for(n,curves[0].svg_id) if curves.size()==1 else null

func contour_caption(s)->String:
	return s.contour_name if s.contour_name!="" else s.svg_id

func creation_caption()->String:
	var layers=host.workspace.layers
	if layers.primitive_mode!="":
		if layers.primitive_append:
			var owner=layers.primitive_target
			var label=L10n.pair("Новый штрих → ","New stroke → ") if layers.primitive_mode=="pencil" else L10n.pair("Новый контур → ","New path → ")
			return label+(str(owner.name) if is_instance_valid(owner) else L10n.pair("Выберите слой","Choose a layer"))
		var parent=layers.primitive_parent
		return L10n.pair("Новый слой → ","New layer → ")+(str(parent.name) if is_instance_valid(parent) else L10n.pair("Новая Figure","New Figure"))
	if not is_instance_valid(target):return L10n.pair("Новый слой","New layer")
	return L10n.pair("Новый контур → ","New path → ")+str(target.name)

func remember(channel, value):
	if brush[channel] == value: return
	var settings=EditorInterface.get_editor_settings()
	if channel==2 and value==0 and brush[2]>0:
		settings.set_project_metadata("atelier_pen","last_width",brush[2])
	if channel==0 and value.a==0 and brush[0].a>0:
		settings.set_project_metadata("atelier_pen","last_fill_alpha",brush[0].a)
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
	var settings=EditorInterface.get_editor_settings()
	if new_path and creation_kind in ["","line","outline"]:
		if width.value<=0:
			width.set_value_no_signal(settings.get_project_metadata("atelier_pen","last_width",4.0))
		if stroke.color.a<=0:
			stroke.color.a=settings.get_project_metadata("atelier_pen","last_stroke_alpha",1.0)
		if creation_kind in ["line","outline"]:fill.color.a=0
		elif brush[1].a==0 or brush[2]==0:temporary_ink=[stroke.color,width.value]
	prior_fill_alpha = brush[0].a if brush[0].a > 0 else settings.get_project_metadata("atelier_pen","last_fill_alpha",1.0)
	prior_stroke_alpha = stroke.color.a if stroke.color.a > 0 else settings.get_project_metadata("atelier_pen","last_stroke_alpha",1.0)
	fill_switch.set_pressed_no_signal(fill.color.a > 0)
	stroke_switch.set_pressed_no_signal(stroke.color.a > 0 and width.value > 0)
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
	stroke_switch.set_pressed_no_signal(stroke.color.a>0 and width.value>0)
	style_busy=false

func style_sync():
	if not editing_line_key():style_key={}
	host.context_inspector.schedule()
	if not is_instance_valid(style_row) or not is_instance_valid(host.workspace.enabled):return
	var w=host.workspace
	var drawing=w.enabled.button_pressed and (host.edit_screen.active or host.menu.visible) and host.rig.mode.selected==host.rig.OFF and not w.key_held() and not host.keys.editing() and not host.warp_tool.active and not host.weights.editing() and not host.influences.editing() and not host.patch_tool.editing() and not host.surface.active() and w.layers.pose_lock_reason().is_empty()
	style_row.visible=drawing
	if not drawing:return
	primitive_destination.visible=w.layers.primitive_mode in ["pencil","rectangle","ellipse"]
	if primitive_destination.visible:
		primitive_destination.set_item_disabled(1,w.layers.primitive_candidate()==null)
		primitive_destination.select(int(w.layers.primitive_append))
		primitive_destination.disabled=host.edit_screen.gesture_active()
		primitive_destination.tooltip_text=creation_caption()+"\n"+L10n.pair("Куда добавить следующий контур.","Where to place the next path.")
	var owner=style_owner()
	if owner!=path_owner:
		path_owner=owner
		path_id=""
	var choices=[]
	var choice_labels=[]
	if is_instance_valid(owner) and not creating() and not enabled.button_pressed and not host.nodes.toggle.button_pressed:
		for item in owner.document.get("shapes",[]):
			if visible_path_for(owner,item) and item.compound_owner in ["",item.svg_id]:
				choices.append(item.svg_id)
				var label=contour_caption(item)
				choice_labels.append(label+(" · "+item.svg_id if label!=item.svg_id else ""))
	style_path.visible=choices.size()>1
	if style_path.visible and style_path.get_meta("choices",[])!=[choices,choice_labels]:
		style_path.set_meta("choices",[choices,choice_labels])
		style_path.clear()
		style_path.add_item(L10n.pair("Выбор пути","Choose path"))
		style_path.set_item_metadata(0,"")
		for i in choices.size():
			style_path.add_item(choice_labels[i])
			style_path.set_item_metadata(style_path.item_count-1,choices[i])
	if style_path.visible:
		var explicit=host.picking.path_primary() if selected_path_count()==1 else {}
		var address=explicit.get("id",path_id)
		var paintable=paintable_shape(owner,address) if address!="" else null
		style_path.select(choices.find(paintable.svg_id if paintable else address)+1)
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
			stroke_switch.set_pressed_no_signal(stroke.color.a>0 and width.value>0)
	var path_count=selected_path_count()
	var mixed=EditorInterface.get_selection().get_selected_nodes().size()>1
	var bucket=host.edit_screen.color_tools.active=="bucket"
	var stroke_bucket=host.edit_screen.color_tools.stroke_bucket
	var reason=""
	# Bucket uses a separate explicit hit under the pointer; its brush does
	# not edit the previous selection. Other paint controls require one target.
	if not bucket:
		if path_count>1:reason=L10n.pair("Выберите один контур","Select one contour")
		elif mixed:reason=L10n.pair("Выберите один слой","Select one layer")
		elif owner and (SceneLink.root(owner,EditorInterface.get_edited_scene_root()) or (owner.symbol and not owner.symbol_master)):reason=L10n.pair("Откройте оригинал","Edit the original")
		elif host.workspace.layers.protected(owner) or (owner and not host.picking.inside(owner)):reason=L10n.pair("Слой закрыт или вне группы","Layer locked or outside group")
		elif not s and not creating():reason=L10n.pair("Выберите видимый контур","Choose a visible contour")
	var protected=reason!=""
	var caption=str(owner.name)+" / "+contour_caption(s) if s else creation_caption()
	style_title.text=reason if protected else caption
	if not protected and s and editing_line_key():style_title.text="◆ "+style_title.text
	style_title.tooltip_text=reason if protected else (str(owner.name)+" / "+s.svg_id if s else caption)
	if not protected and s and w.layers.primitive_mode in ["rectangle","ellipse"] and w.layers.primitive_drawn:
		style_title.tooltip_text+="\n"+L10n.pair("Оформление выбранного контура. Следующая фигура использует цвета кисти.","Selected contour paint. The next shape uses the brush colors.")+"\n"+creation_caption()
	if bucket and not protected:
		style_title.text=L10n.pair("Обводка · под курсором","Stroke · under pointer") if stroke_bucket else L10n.pair("Заливка · под курсором","Bucket · under pointer")
		style_title.tooltip_text=style_title.text if stroke_bucket else L10n.pair("Цвет для закрытого контура под курсором","Fill color for the closed path under the pointer")
	style_path.disabled=mixed or path_count>1 or host.workspace.layers.protected(owner) or (owner!=null and owner.symbol!=null and not owner.symbol_master)
	copy_defaults.visible=s!=null
	copy_defaults.disabled=protected or not s or s.fill_gradient!=null or s.stroke_gradient!=null
	fill_switch.text=L10n.pair("Тон заливки","Fill tint") if s and s.fill_gradient else L10n.t("Заливка")
	stroke_switch.text=L10n.pair("Тон обводки","Stroke tint") if s and s.stroke_gradient else stroke_caption()
	fill_switch.disabled=protected or stroke_only(s) or stroke_bucket
	fill.disabled=fill_switch.disabled
	stroke_switch.disabled=protected or (bucket and not stroke_bucket)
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
		stroke_switch.set_pressed_no_signal(c.a>0 and width.value>0)
		if c.a>0:prior_stroke_alpha=c.a
	# Bucket's color is only a brush, even if a stale Pen preview remains.
	if host.edit_screen.color_tools.active=="bucket":return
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
	if editing_line_key():preview.shape.set_meta(&"_line_width_draft",true)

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
		width.set_value_no_signal(EditorInterface.get_editor_settings().get_project_metadata("atelier_pen","last_width",4.0) if creating() else 4.0)
		if creating():remember(2,width.value)
	if host.edit_screen.color_tools.active=="bucket":return
	if style_target()!=null:_style()
	elif creation_kind!="" and _shape():_style()

func apply_fields(s,next):
	_set_style(next)
	if creation_kind=="" and not s.closed:next.fill=s.fill
	# Do not round imported stroke widths during a color-only edit.
	if is_zero_approx(width.value-clampf(snappedf(s.width,width.step),width.min_value,width.max_value)):next.width=s.width

func _style() -> void:
	if host.edit_screen.color_tools.active=="bucket" or preview or not host.workspace.layers.guard("fill"):return
	var s=style_target()
	if not s and creation_kind!="":s=_shape()
	if s:
		var next:=Contour.copy_shape(s)
		apply_fields(s,next)
		if next.fill==s.fill and next.stroke==s.stroke and next.width==s.width:return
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
			if other_changed or not is_zero_approx(width.value-shown_width):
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
	if not is_instance_valid(owner) or host.workspace.layers.protected(owner) or not host.picking.inside(owner):return L10n.t("Рисунок защищён или скрыт.")
	if selected_path_count()>1:return L10n.pair("Выберите один контур","Select one contour")
	if not creating() and style_target()!=s:return L10n.pair("Выбор контура изменился.","The selected path changed.")
	var error=""
	if editing_line_key():
		if s!=style_target() or style_key.get("paint")!=s:return L10n.pair("Выбор ключа изменился.","The selected key changed.")
		error=host.line_keys.store(owner,style_key.source,next,false)
		host.line_style.refresh()
		host.line_style.feedback(error)
		host.redraw_atelier()
	elif not owner.document.get("shapes",[]).has(s) or paintable_shape(owner,s.svg_id)!=s:
		return L10n.pair("Выбор или видимость контура изменились.","The selected path or its visibility changed.")
	else:
		error=preload("topology.gd").new().commit(host,owner,next,L10n.t("Оформление контура"))
		# A swatch, gradient stop or width edit replaces the Shape but keeps its ID.
		# Refresh the open panel before its next click checks resource identity.
		if error=="" and host.line_style.panel.visible:host.line_style.refresh()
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
	finished_path=false
	active = s.svg_id
	if kind in ["append","prepend"]:extending=true
	var topology=preload("topology.gd").new()
	var added=s.point_ids[index] if kind in ["append","prepend"] and index>=0 and index<s.point_ids.size() else ""
	var error=topology.prepend(host,target,s,title) if kind=="prepend" else topology.commit(host,target,s,title)
	_refresh()
	if error=="":
		if added!="":appended_ids.append(added)
		_sync_nodes_path()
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

func stitch_endpoint():
	var s=_shape()
	if not s or s.closed or s.curve.point_count<2:return
	var owner=target
	var token=s.point_ids[0 if at_start else s.curve.point_count-1]
	host.edit_screen.choose("joins")
	if host.joins.art==owner and host.joins.begin_branch_from(s,token):host.edit_screen.canvas.grab_focus()

# Session membership survives native Undo/Redo. Never remove a resumed
# endpoint or a point from a different path just because it is last.
func _owns_end(s)->bool:
	return extending and s!=null and not s.closed and s.curve.point_count>0 and s.point_ids.size()==s.curve.point_count and s.point_ids[0 if at_start else -1] in appended_ids

func step_back():
	if draft:
		_cancel()
		return
	var s=_shape()
	if not _owns_end(s):return
	var i=0 if at_start else s.curve.point_count-1
	# The current point may have acquired a link or authored keys. Use
	# existing guards, not a destructive generic node delete shortcut.
	var ops=preload("path_ops.gd")
	var problem=ops.blocker(target,s)
	if problem!="":
		hint.text=problem
		return
	var title=L10n.pair("Шаг пера назад","Pen step back")
	var err=""
	if s.curve.point_count==1:
		err=ops.save(host,target,s,[],title)
		if err=="":active=""
	else:
		var next=Contour.copy_shape(s)
		next.curve.remove_point(i)
		next.point_ids.remove_at(i)
		var op=preload("topology.gd").new()
		if i==0 and next.curve.point_count>1:
			op.old_marks=[1,s.curve.point_count-1]
			op.new_marks=[0,next.curve.point_count-1]
		err=op.commit(host,target,next,title)
	if err!="":hint.text=err;return
	_refresh()
	_sync_nodes_path()

static func _angle45(origin: Vector2, cursor: Vector2) -> Vector2:
	var offset := cursor-origin
	return origin+Vector2.from_angle(snappedf(offset.angle(),PI/4))*offset.length()

# Clicking the growing end breaks only the unused tangent. Dragging the
# same anchor still moves it. A resumed path may grow backwards.
func _growing_end() -> bool:
	var s := _shape()
	return kind=="anchor" and creation_kind!="line" and extending and s and not s.closed and index==(0 if at_start else s.curve.point_count-1)

func _corner_on_click():
	var s := _shape()
	var i := index
	var corner := _growing_end()
	_cancel()
	if not corner:return
	var handle := s.curve.get_point_in(i) if at_start else s.curve.get_point_out(i)
	if handle.is_zero_approx():
		if creation_kind=="" and s.curve.point_count>=2:_finish()
		return
	var reason=preload("path_ops.gd").blocker(target,s)
	if reason!="":
		hint.text=reason
		return
	var next=Contour.copy_shape(s)
	Contour.set_mode(next,i,0)
	if at_start:next.curve.set_point_in(i,Vector2.ZERO)
	else:next.curve.set_point_out(i,Vector2.ZERO)
	_commit(next,L10n.pair("Острый угол","Corner point"))

func _press(event: InputEventMouseButton) -> void:
	var s := _shape()
	start = event.position
	if event.double_click and s and extending and not s.closed and s.curve.point_count>=2:
		var last_index=0 if at_start else s.curve.point_count-1
		if start.distance_to(_matrix(s)*s.curve.get_point_position(last_index))<=10.0*Giz.scale_ui():
			_finish()
			return
	var m := _matrix(s)
	if is_zero_approx(m.determinant()):
		hint.text = L10n.t("Нулевой масштаб. Проверьте преобразование слоя.")
		return
	if creation_kind=="" and (not s or s.closed or not extending) and not event.alt_pressed and not event.shift_pressed:
		var choice=continue_near(start)
		if choice:
			# The first release on a corner may already have finished the path.
			if finished_path and event.double_click:return
			resume(choice[0],choice[1])
			return
	var hit := _hit(s,start) if s else []
	var empty_click:=false
	if finished_path and host.edit_screen.active and hit.is_empty() and event.get_modifiers_mask()==0:
		# Endpoints above still resume their original path. A deliberate drag
		# can start a fresh curve; an empty tap must not record a stray point.
		var pick=host.picking
		if pick.created_frame_press(event,target):return
		empty_click=not host.frame.contains(host.frame.layout(target),start) and pick.detail(start).is_empty()
	if hit.is_empty() and s and extending and not s.closed and creation_kind=="" and event.is_command_or_control_pressed():
		_finish()
		return
	if not hit.is_empty():
		if hit[0] == (s.curve.point_count-1 if at_start else 0) and hit[1] == "anchor" and not event.shift_pressed and extending and not s.closed and Contour.count(s) >= 2:
			draft = _closing_shape()
			if not draft:return
			index = hit[0]
			kind = "close"
		else:
			draft = Contour.copy_shape(s)
			index = hit[0]
			kind = "pair" if event.shift_pressed and hit[1] == "anchor" else hit[1]
	else:
		# Only an explicit path choice or an in-progress stroke extends a path.
		if s and (s.closed or not extending):
			_new()
			s=null
			m=_matrix(null)
		dismiss_on_click=empty_click
		draft = Contour.copy_shape(s) if s else Contour.fresh(target.document)
		if not s:draft.line_style=new_stroke_style(creation_kind in ["outline","form"])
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
		var placement=host.snap.point(start,target,s.svg_id if s else "",m)
		if s and event.shift_pressed and index>0:
			var origin=m*s.curve.get_point_position(0 if at_start else index-1)
			placement=m.affine_inverse()*_angle45(origin,start)
			host.snap.clear()
		if s and at_start:
			index=0
			draft.curve.add_point(placement,Vector2.ZERO,Vector2.ZERO,0)
			draft.point_ids.insert(0,draft.new_point_id())
			kind="prepend"
		else:
			draft.curve.add_point(placement)
			kind="append"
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
	# Pull only the arriving side of the seam. A tap, or returning to the
	# anchor, restores its original tangent, including a dragged first point.
	if kind=="close":
		var source := _shape()
		if not source:
			_cancel()
			return
		var v := source.curve.get_point_out(index) if at_start else source.curve.get_point_in(index)
		if creation_kind!="line" and cursor.distance_to(start)>=HANDLE_DRAG_PX:
			var end := _angle45(start,cursor) if paired else cursor
			v = m.affine_inverse().basis_xform(start-end)
		if at_start:draft.curve.set_point_out(index,v)
		else:draft.curve.set_point_in(Contour.incoming_index(draft,index),v)
		target.queue_redraw()
		host.redraw_atelier()
		update_overlays()
		return
	# Keep legacy click-built polylines straight too. Only Pen draws tangents.
	if creation_kind=="line" and kind=="append" and index>0:
		var pos=host.snap.point(cursor,target,draft.svg_id,m)
		if paired:
			pos=m.affine_inverse()*_angle45(m*draft.curve.get_point_position(index-1),cursor)
			host.snap.clear()
		draft.curve.set_point_position(index,pos)
		target.queue_redraw()
		host.redraw_atelier()
		update_overlays()
		return
	if creation_kind=="line" and kind=="append" and index==0:
		var origin:Vector2=m*draft.curve.get_point_position(0)
		var local_end:Vector2=host.snap.point(cursor,target,"",m)
		var endpoint:Vector2=m*local_end
		if paired:
			host.snap.clear()
			endpoint=_angle45(origin,cursor)
			local_end=m.affine_inverse()*endpoint
		if cursor.distance_to(start)>=3.0 and endpoint.distance_to(origin)>=3.0:
			if draft.curve.point_count==1:
				draft.curve.add_point(local_end)
				draft.ensure_ids()
			else:draft.curve.set_point_position(1,local_end)
		elif draft.curve.point_count>1:
			draft.curve.remove_point(1)
			draft.ensure_ids()
		target.queue_redraw()
		host.redraw_atelier()
		update_overlays()
		return
	if kind == "pair" and cursor.distance_to(start) < HANDLE_DRAG_PX:
		# Shift-pulling an existing anchor must not replace its handles on a tap.
		var original := _shape()
		if original and draft.curve.get_point_out(index) != original.curve.get_point_out(index):
			draft = Contour.copy_shape(original)
			target.pen_preview = draft
			target.queue_redraw()
			host.redraw_atelier()
			update_overlays()
		return
	var local := m.affine_inverse() * cursor
	if kind in ["append","prepend"] and cursor.distance_to(start) < (3.0 if creation_kind=="line" else HANDLE_DRAG_PX):
		local = draft.curve.get_point_position(index)
	elif paired and creation_kind!="line" and kind in ["append","prepend","in","out"]:
		local=m.affine_inverse()*_angle45(m*draft.curve.get_point_position(index),cursor)
	var mode=Contour.node_mode(draft,index)
	var mirror=paired or kind in ["pair","append","prepend"] or mode==2
	Contour.change(draft,index,"in" if kind=="prepend" else kind,local,mirror)
	# A deliberate drag still bends the arriving segment. Only the first
	# point must seed a tangent for the yet-to-be-drawn first segment.
	if not smooth_next and creation_kind!="line" and draft.curve.point_count>1:
		if kind=="append":draft.curve.set_point_out(index,Vector2.ZERO)
		elif kind=="prepend":draft.curve.set_point_in(index,Vector2.ZERO)
	if kind in ["anchor","append","prepend"]:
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
	if finished_path and host.edit_screen.active and host.picking.dragging_frame:
		return host.picking.explicit_frame(event)
	if event is InputEventKey and event.pressed and not event.echo and not event.is_command_or_control_pressed():
		if event.keycode == KEY_ESCAPE:
			if draft:
				_cancel()
			elif finished_path and host.edit_screen.active:
				host.picking.deselect()
			else:
				enabled.button_pressed = false
			return true
		if event.keycode == KEY_ENTER:
			_finish()
			return true
		if event.keycode==KEY_BACKSPACE:
			step_back()
			return true
	if event is InputEventMouseMotion and draft:
		_move(event.position,event.shift_pressed)
		return true
	if event is InputEventMouseMotion:
		var shape=_shape()
		hover_position=host.snap.point(event.position,target,shape.svg_id if shape else "") if host.snap.magnet.button_pressed else event.position
		if event.shift_pressed and shape and not shape.closed and extending:
			var source=_matrix(shape)*shape.curve.get_point_position(0 if at_start else shape.curve.point_count-1)
			hover_position=_angle45(source,event.position)
			host.snap.clear()
		update_overlays()
		if host.edit_screen.active:host.redraw_atelier()
		return false
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if finished_path and host.edit_screen.active and not draft and not event.shift_pressed and host.picking.created_frame_press(event,target):
				return true
			var s=_shape()
			if draft or (not event.shift_pressed and _owns_end(s)):
				step_back()
				return true
			if s and extending and not s.closed and s.curve.point_count>=2 and host.edit_screen.active:
				var i=0 if at_start else s.curve.point_count-1
				if event.position.distance_to(_matrix(s)*s.curve.get_point_position(i))<=10.0*Giz.scale_ui():
					end_menu.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))
					return true
			_cancel()
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event)
			elif draft:
				if kind=="close":
					_move(event.position,event.shift_pressed)
					if draft:_close()
				elif dismiss_on_click and event.position.distance_to(start)<HANDLE_DRAG_PX:
					_cancel()
					host.picking.deselect()
				elif kind == "pair" and event.position.distance_to(start) < HANDLE_DRAG_PX:
					_cancel()
				elif (event.position == start and kind not in ["append","prepend"]) or (_growing_end() and event.position.distance_to(start)<3.0):
					_corner_on_click()
				else:
					_move(event.position,event.shift_pressed)
					if draft and creation_kind=="line" and kind=="append" and index==0 and draft.curve.point_count==2:
						var id=draft.svg_id
						_commit(draft,L10n.t("Линия"))
						if _shape() and _shape().svg_id==id:
							# Keep the preset and its live paint. The next press must
							# start a fresh path even on the last snapped endpoint.
							active=""
							appended_ids.clear()
							extending=true
							at_start=false
							list.select(0)
							close_btn.disabled=true
							_message()
					elif draft:
						_commit(draft,L10n.t("Добавить точку") if kind in ["append","prepend"] else L10n.t("Изменить кривую"))
			return true
	return false

func _forward_canvas_draw_over_viewport(overlay: Control) -> void:
	canvas = overlay
	if not enabled.button_pressed or not is_instance_valid(target) or not target.is_visible_in_tree():
		return
	var s := draft if draft else _shape()
	if finished_path and not draft and host.edit_screen.active and host.picking.roots==[target] and host.picking.frame_allowed():
		host.frame.paint(overlay,target,true,host.picking.selection_color())
	if not s or not extending or s.closed:
		if hover_position.is_finite() and creation_kind=="":
			var choice=continue_near(hover_position)
			if choice:
				var candidate=choice[0]
				var endpoint=0 if choice[1] else candidate.curve.point_count-1
				Giz.ring(overlay,_matrix(candidate)*candidate.curve.get_point_position(endpoint),Giz.OK)
	if not s:return
	var m := _matrix(s)
	var items=Giz.Gesture.handles(s,m)
	var hit=Giz.nearest(items,overlay.get_local_mouse_position())
	var active=[index,1 if kind=="in" else 2 if kind=="out" else 0] if draft else []
	Giz.draw_curve(overlay,s,m,items,active,[],hit.slice(0,2),draft!=null,[],-1)
	if extending and not s.closed and s.curve.point_count>0:
		var c=s.curve
		var from=0 if at_start else c.point_count-1
		var to=c.point_count-1 if at_start else 0
		var close_pos=m*c.get_point_position(to)
		if c.point_count>1:Giz.ring(overlay,close_pos,Giz.OK)
		if not draft and hover_position.is_finite() and Rect2(Vector2.ZERO,overlay.size).has_point(hover_position):
			var a=m*c.get_point_position(from)
			var b=m*(c.get_point_position(from)+(c.get_point_in(from) if at_start else c.get_point_out(from)))
			var target_pos=hover_position
			if creation_kind!="line" and target_pos.distance_to(a)<8.0*Giz.scale_ui():
				Giz.ring(overlay,a,Giz.ACTIVE,7)
				return
			var z=target_pos
			if c.point_count>1 and target_pos.distance_to(close_pos)<10.0*Giz.scale_ui():
				target_pos=close_pos
				z=m*(c.get_point_position(to)+(c.get_point_out(to) if at_start else c.get_point_in(to)))
			if a.distance_squared_to(target_pos)>1.0:
				var samples=PackedVector2Array()
				for j in 33:samples.append(a.bezier_interpolate(b,z,target_pos,j/32.0))
				overlay.draw_polyline(samples,Color(CYAN,0.82),1.5,true)
