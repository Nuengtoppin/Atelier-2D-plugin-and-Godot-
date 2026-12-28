@tool
extends Control
const L10n = preload("localization.gd")
## Main Screen EditorPlugin workspace. Existing docks and history remain owned
## by Godot; Edit only replaces the central viewport and exposes tested tools.
const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const Canvas=preload("edit_canvas.gd")
const ClipController=preload("../runtime/motion/controller.gd")
var host
var canvas=Canvas.new()
var add_file=preload("add_file.gd").new()
var reference=preload("reference.gd").new()
var active=false
var mode="pick"
var modes={}
var draw_buttons={}
var targets=OptionButton.new()
var paths=OptionButton.new()
var tangent=OptionButton.new()
var view_label=Label.new()
var notice=Label.new()
var info=Label.new()
var snap_button:Button
var sharpen:Button
var fill_button:Button
var undo_button:Button
var redo_button:Button
var scene_history = preload("workspace_history.gd").new()
var current_scene:Node
var updating=false
var locked=false
var node_tools:HBoxContainer
var pose_mode=OptionButton.new()
var corrections=preload("pose_correction_bar.gd").new()
var pose_driver=OptionButton.new()
var pose_value=SpinBox.new()
var rest_controls=[]

var pen_tools=HBoxContainer.new()
var strip=preload("drawing_strip.gd").new()
var style_slot=VBoxContainer.new()
var brush_slot=VBoxContainer.new()
var document_button:Button
var bones_button:Button
var bones_visible=false
var pen_paths=OptionButton.new()
var pen_finish:Button
var pen_close:Button
var pen_new:Button
var pen_hint=Label.new()
var rig_tools=HBoxContainer.new()
var rig_bones=OptionButton.new()
var rig_branch=OptionButton.new()
var rig_layers=OptionButton.new()
var rig_x=SpinBox.new()
var rig_y=SpinBox.new()
var rig_angle=SpinBox.new()
var rig_numeric:Button
var rig_unlink:Button
var rig_delete:Button
var bone_dialog:=ConfirmationDialog.new()
var pending_bone:Bone2D
var rig_apply:Button
var rig_reset:Button
var rig_hint=Label.new()
var create_figure:Button
var actions_button:Button
var animate_dialog=preload("animate/dialog.gd").new()
var svg_button:Button
var svg_issue=HBoxContainer.new()
var svg_reason=Label.new()
var folder_button:Button
var source_button:Button
var end_key_button:Button
var resume_key_button:Button
var end_motion_button:Button
var motion_exiting=false
# Only the wrapper participates in the editor's outer layout. The internal
# vertical stack fits inside that allocation; horizontal overflow never
# turns the entire workspace into a minimum-size feedback loop.
var layout=VBoxContainer.new()
var toolbar_view = preload("workspace_toolbar.gd").new()
var pen_cancel: Button
var body=HBoxContainer.new()
var palette_scroll=ScrollContainer.new()
var palette_stack=VBoxContainer.new()
var exit_scroll:ScrollContainer
var category_scroll:ScrollContainer
var palette_buttons={}
var category="draw"
var category_buttons={}
var category_rows={}
var done_button:Button
var cancel_button:Button
var timeline_button: Button
var persistent_tools=GridContainer.new()
var family_tools=HBoxContainer.new()
var family_scroll:ScrollContainer
var bucket:Button
var dropper:Button
var magnifier:Button
var color_tools=preload("canvas_color_tools.gd").new()
var next_colors=preload("brush_defaults.gd").new()
var width_tool:Button
var command_menu=MenuButton.new()
var commands={}
const ALT_TOOLS={KEY_V:"pick",KEY_R:"marquee",KEY_L:"lasso",KEY_G:"frame"}
var hand_tool:Button
var measurements=ConfirmationDialog.new()
var fields=[]
var uniform=CheckBox.new()
var transform_button:Button
var transform_subject=[]
var measured=[]


var toolbar_rows=[]
var context_rows={}
var mode_caption=Label.new()
var last_mode=""
var view_state=preload("view_state.gd").new()
var initial_fit_pending=false
var initial_fit_queued=false
var last_view_anchor=null
var last_window=Vector2i.ZERO
var last_canvas=Vector2.ZERO
var resize_frame=-10
static var CATEGORIES={"draw":L10n.pair("Рисунок", "Draw"),"rig":L10n.t("Риг"),"deform":L10n.t("Деформация"),"motion":L10n.t("Движение")}
const MODE_CATEGORY={"nodes":"draw","pen":"draw","pencil":"draw","erase_path":"draw","line":"draw","outline":"draw","form":"draw","rectangle":"draw","ellipse":"draw","chain":"rig","joint":"rig","bind":"rig","pose":"rig","warp":"deform","weights":"deform","fx":"deform","joins":"deform","patch":"deform","surface":"deform","keys":"motion","group_keys":"motion","motors":"motion","clips":"motion","xy":"motion"}
const Palette = preload("tool_palette.gd")
const ICONS = Palette.ICONS
const TOOL_GLYPHS = Palette.TOOL_GLYPHS
const MOTION_MODES=["motors","clips","xy"]
const KEY_MODES=["keys","group_keys"]
const FX_MODES=["fx","joins","patch","surface"]
const RIG_MODES=["", "chain", "joint", "bind", "pose"]

func setup(plugin: EditorPlugin):
	host=plugin
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	clip_contents=true
	name="AtelierEdit"
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation",3)
	var header := HBoxContainer.new()
	var tabs := HBoxContainer.new()
	var files := MenuButton.new()
	_build_menu_bar(header, tabs, files)
	toolbar_view.setup(self)
	_build_view_tools(tabs)
	_build_file_commands(toolbar_view.panels, files)
	_build_workspace_commands(toolbar_view.shortcuts)
	_build_categories(header, tabs, toolbar_view.exits)
	_build_palette(toolbar_view.exits)
	_mount_canvas()
	_build_node_tools(host.nodes)
	_build_paint_tools()
	_build_pen_tools(host.pen)
	_build_rig_tools(host.rig)
	_build_status_bar()
	show_category("draw")
	update_view_label()
	hide()

func _build_menu_bar(header: HBoxContainer, tabs: HBoxContainer, files: MenuButton):
	layout.add_child(header)
	tabs.add_theme_constant_override("separation",4)
	category_scroll=scroll_wrap(tabs,header)
	category_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	toolbar_rows.append(category_scroll)
	files.text=L10n.pair("Файл","File")
	files.tooltip_text=L10n.pair("Открыть файл или проект · Добавить слой · Экспорт PNG / SVG","Open a file or project · Add a layer · Export PNG / SVG")
	add_icon(files,"Load")
	tabs.add_child(files)
	canvas.setup_view(tabs)
	command_menu.text=L10n.pair("Инструменты","Tools")
	add_icon(command_menu,"Tools",true)
	command_menu.tooltip_text=L10n.pair("Инструменты и сочетания клавиш","Tools and keyboard shortcuts")
	tabs.add_child(command_menu)
	command_menu.get_popup().about_to_popup.connect(build_command_menu)
	command_menu.get_popup().id_pressed.connect(func(i):
		var menu=command_menu.get_popup()
		var index=menu.get_item_index(i)
		if index>=0:invoke(menu.get_item_metadata(index)))
	tabs.add_child(VSeparator.new())

func _build_view_tools(header: HBoxContainer):
	family_scroll = category_scroll
	header.add_child(family_tools)
	var top: HBoxContainer = toolbar_view.select
	toolbar_view.fields.add_child(top)
	persistent_tools.columns=2
	for spec in [
		["pick",L10n.t("Выбор (Alt+V)")],
		["marquee",L10n.t("Рамка выбора (Alt+R)")],
		["lasso",L10n.t("Лассо (Alt+L)")],
		["frame",L10n.t("Трансформация (Alt+G)")],
	]:
		mode_button(persistent_tools,spec[0],spec[1],true)
	for t in [L10n.pair("Слой", "Layer"),L10n.t("Кривая"),L10n.t("Заливка"),L10n.t("Штрих"),L10n.t("Папка")]:targets.add_item(t)
	targets.fit_to_longest_item=false
	targets.allow_reselect = true
	targets.custom_minimum_size.x=96
	targets.item_selected.connect(func(i):
		if updating or locked or gesture_active():
			targets.select(host.picking.target_kind)
			return
		# Explicitly returning to layer depth is different from switching
		# tools or inspecting a different view. Keep the same owner roots.
		if i == 0:
			host.picking.clear_path_targets()
		host.picking.target_kind=i
		if mode=="nodes":choose("pick")
		refresh())
	hand_tool=button(persistent_tools,L10n.pair("Рука · Пробел или СКМ","Hand · Space or middle mouse"),toggle_hand)
	hand_tool.toggle_mode=true
	compact_button(hand_tool,"hand","ToolPan")
	top.add_child(targets)
	targets.tooltip_text = L10n.pair("Что выделять на холсте", "What to select on the canvas")
	transform_button=button(top,"X/Y…",measure_selection)
	transform_button.tooltip_text=L10n.pair("Положение опоры, ширина, высота и поворот","Pivot position, width, height and rotation")
	_build_measurements()
	view_label.tooltip_text = L10n.pair("Колесо — масштаб · Пробел + ЛКМ или СКМ — панорама", "Wheel to zoom · Space + drag or middle mouse to pan")
	var fit_tool=button(persistent_tools,L10n.pair("Вписать рисунок (F)","Fit art (F)"),func():
		if not gesture_active():canvas.fit())
	compact_button(fit_tool,"fit")
	fit_tool.hide() # Keep F and Tools > Fit Art, not a permanent palette button.

func _build_measurements():
	add_child(measurements)
	measurements.title=L10n.pair("Трансформация в сцене","Scene transform")
	var grid=GridContainer.new()
	grid.columns=2
	measurements.add_child(grid)
	for key in ["X","Y","W","H","°"]:
		var label=Label.new()
		label.text=key
		grid.add_child(label)
		var field=SpinBox.new()
		field.min_value=0.001 if key in ["W","H"] else -10000000
		field.max_value=10000000
		field.step=0.001
		field.custom_minimum_size.x=190*EditorInterface.get_editor_scale()
		grid.add_child(field)
		fields.append(field)
		if key in ["W","H"]:field.value_changed.connect(match_aspect.bind(fields.size()-1))
	grid.add_child(Control.new())
	uniform.text=L10n.pair("Сохранять пропорции","Lock proportions")
	grid.add_child(uniform)
	measurements.confirmed.connect(apply_measurements)

func _build_file_commands(row: HBoxContainer, files: MenuButton):
	row.add_child(VSeparator.new())
	var spacer=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	add_icon(button(row,L10n.t("Слои"),func():host.workspace.layers.show()),"CanvasLayer")
	add_icon(button(row,L10n.t("Библиотека"),func():host.workspace.library.dock.make_visible()),"FileSystem")
	folder_button=host.workspace.layers.edit_folder
	# Ordinary folders are layer operations; the canonical button lives in Layers.
	animate_dialog.setup(self)
	reference.setup(self)
	layout.add_child(svg_issue)
	svg_issue.add_child(svg_reason)
	svg_reason.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	svg_reason.clip_text=true
	svg_reason.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	svg_reason.add_theme_color_override("font_color",Color("ffb58c"))
	add_file.setup(self)
	var dismiss=button(svg_issue,"×",svg_issue.hide)
	dismiss.tooltip_text=L10n.pair("Закрыть сообщение","Dismiss message")
	dismiss.accessibility_name=dismiss.tooltip_text
	svg_issue.hide()
	var menu=files.get_popup()
	add_file.file_menu=menu
	menu.add_item(L10n.pair("Открыть файл…","Open File…"),5)
	menu.set_item_tooltip(0,L10n.pair("Новый документ Atelier в отдельной вкладке этой игры или проекта","New Atelier document in its own tab in this project"))
	menu.add_item(L10n.pair("Открыть как проект…","Open as Project…"),6)
	menu.set_item_tooltip(1,L10n.pair("Создать переносимый проект Godot с плагином и открыть в новом окне","Create a portable Godot project with Atelier and open it in a new window"))
	menu.add_separator()
	menu.add_item(L10n.pair("Добавить файл…","Add File…"),0)
	menu.add_item(L10n.pair("Слой изображения…","Image Layer…"),1)
	menu.add_item(L10n.t("Обновить SVG…"),2)
	menu.add_item(L10n.pair("Подложка PNG/JPEG/SVG…", "Reference PNG/JPEG/SVG…"),3)
	menu.set_item_tooltip(menu.get_item_index(3),L10n.pair("SVG как растровая подложка без редактируемых кривых. Серия кадров — PNG/JPEG.", "Rasterized SVG with no editable paths. Use PNG/JPEG for frame sequences."))
	menu.add_item(L10n.pair("Папка кадров подложки…", "Reference Folder…"),4)
	menu.add_separator()
	menu.add_item(L10n.pair("Экспорт PNG…","Export PNG…"),7)
	menu.add_item(L10n.pair("Экспорт SVG…","Export SVG…"),9)
	menu.add_item(L10n.pair("Свести в один слой · новая копия…","Flatten to One Layer · New Copy…"),8)
	svg_button=button(row,"SVG +",choose.bind("svg"))
	add_icon(svg_button,"Load",true)
	svg_button.tooltip_text=L10n.t("Импортировать редактируемый SVG в выбранную папку Figure. Обычная текстура — через штатный FileSystem Godot / 2D.")
	source_button=button(row,L10n.t("Обновить SVG…"),choose.bind("import"))
	add_icon(source_button,"Reload",true)
	source_button.tooltip_text=L10n.t("Просмотр исходника, безопасное сравнение, сопоставление точек и применение. Не перезаписывает исходный файл.")
	svg_button.hide()
	source_button.hide()
	menu.about_to_popup.connect(func():
		var busy=locked or gesture_active() or motion_visible() or host.rig.has_preview() or add_file.busy()
		for id in [0,1,5,6,7,8,9]:
			menu.set_item_disabled(menu.get_item_index(id),busy or (id in [0,1,7,8,9] and not current_scene is Node2D))
		menu.set_item_disabled(menu.get_item_index(2),source_button.disabled)
		for id in [3,4]:menu.set_item_disabled(menu.get_item_index(id),not reference.can_choose()))
	menu.id_pressed.connect(func(i):
		if i==0:add_file.open()
		elif i==1:add_file.open_image()
		elif i==2 and not source_button.disabled:choose("import")
		elif i==3:add_file.open_reference()
		elif i==4:reference.choose_folder()
		elif i in [5,6]:add_file.open_document(i==6)
		elif i==9:add_file.svg_output.choose()
		elif i in [7,8]:add_file.output.choose(i==8))

func _build_workspace_commands(row: HBoxContainer):
	row.add_child(VSeparator.new())
	add_icon(button(row,L10n.t("Инспектор"),func():
		if is_instance_valid(host.chosen):EditorInterface.inspect_object(host.chosen)),"Inspector",true)
	actions_button=button(row,L10n.t("Действия…"),func():host.workspace.layers.show_selection_context())
	add_icon(actions_button,"GuiTabMenuHl",true)
	document_button=button(row,L10n.t("Документ…"),choose.bind("document"))
	add_icon(document_button,"File",true)
	document_button.tooltip_text=L10n.t("Проверить связи и ID; безопасно перенести рисунок в папку.")
	add_icon(button(row,L10n.t("Воздействия"),func():host.effect_context.show()),"Curve2D",true)
	add_icon(button(row,L10n.t("Параметры"),func():host.workspace.desk.show_dock()),"AnimationTrackList")

func _build_categories(header: HBoxContainer, tabs: HBoxContainer, exits: HBoxContainer):
	# Palette navigation is view-only: opening a category never commits or
	# cancels a protected draft/preview and never changes the selected Art.
	for id in CATEGORIES:
		var tab=button(tabs,CATEGORIES[id],show_category.bind(id))
		tab.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
		tab.toggle_mode=true
		tab.custom_minimum_size=Vector2(0,34)*EditorInterface.get_editor_scale()
		tab.add_theme_color_override("font_pressed_color",Color("72ebd1"))
		var on=StyleBoxFlat.new()
		on.bg_color=Color("214655")
		on.border_color=Color("65d9c1")
		on.border_width_bottom=2
		on.set_corner_radius_all(3)
		tab.add_theme_stylebox_override("pressed",on)
		add_icon(tab,{"draw":"Curve2D","rig":"Bone2D","deform":"MeshInstance2D","motion":"AnimationPlayer"}[id])
		tab.tooltip_text = L10n.pair("Вид %s · сохраняет инструмент, выделение и жест", "View %s · keeps the tool, selection and gesture") % CATEGORIES[id]
		tab.set_meta("wide_icon",tab.icon)
		tabs.move_child(tab, category_buttons.size())
		category_buttons[id]=tab
	mode_caption.clip_text = true
	header.resized.connect(fit_header)
	tabs.add_spacer(false)
	_build_history(tabs)
	tabs.add_child(VSeparator.new())
	button(tabs,L10n.t("В 2D"),func():EditorInterface.set_main_screen_editor("2D"))
	exit_scroll.hide()

func _build_history(row: HBoxContainer):
	undo_button = button(row, L10n.pair("Отменить", "Undo"), scene_history.press.bind(self, false))
	redo_button = button(row, L10n.pair("Повторить", "Redo"), scene_history.press.bind(self, true))
	for pair in [[undo_button, "arrow-back-up"], [redo_button, "arrow-forward-up"]]:
		var b: Button = pair[0]
		b.icon = preload("tabler_icons.gd").icon(pair[1], 20, Color.WHITE, EditorInterface.get_editor_scale())
		if b.icon:
			b.text = ""
	scene_history.connect_buttons(self)

func _build_palette(exits: HBoxContainer):
	# One vertical mode palette beside the actual canvas. Reserved scrollbar
	# width prevents a view jump when switching between long and short lists.
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",4)
	layout.add_child(body)
	palette_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	palette_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_RESERVE
	palette_scroll.scroll_hint_mode=ScrollContainer.SCROLL_HINT_MODE_ALL
	palette_scroll.follow_focus=true
	palette_scroll.resized.connect(fit_common_tools)
	palette_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(palette_scroll)
	palette_stack.add_theme_constant_override("separation",4)
	palette_stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	palette_scroll.add_child(palette_stack)
	persistent_tools.add_theme_constant_override("h_separation",2)
	persistent_tools.add_theme_constant_override("v_separation",2)
	palette_stack.add_child(persistent_tools)
	palette("draw")
	for spec in [
		["nodes",L10n.pair("Кривая · точки и ручки (N)","Curve · nodes and handles (N)")],
		["pen",L10n.t("Перо")],
	]:
		mode_button(persistent_tools,spec[0],spec[1])
	for spec in [
		["pencil",L10n.pair("Карандаш · свободный штрих","Pencil · freehand stroke")],
		["erase_path",L10n.pair("Ластик · удалить выбранный контур целиком","Eraser · delete selected path")],
		["line",L10n.t("Линия +")],
		["outline",L10n.t("Контур +")],
		["form",L10n.t("Форма +")],
		["rectangle",L10n.t("Прямоугольник")],
		["ellipse",L10n.t("Эллипс")],
	]:
		draw_buttons[spec[0]]=button(persistent_tools,spec[1],choose.bind(spec[0]))
		# Presets remain callable from Layers and by legacy actions.
		if spec[0] in ["line","outline","form"]:draw_buttons[spec[0]].hide()
		else:
			draw_buttons[spec[0]].toggle_mode=spec[0]!="erase_path"
			compact_button(draw_buttons[spec[0]],spec[0])
	done_button=button(exits,L10n.pair("Готово","Done"),finish_context.bind(false))
	cancel_button=button(exits,L10n.pair("Отмена","Cancel"),finish_context.bind(true))
	done_button.tooltip_text=L10n.pair("Выйти из правки, сохранив эффект","Leave editing and keep the effect")
	cancel_button.tooltip_text=L10n.pair("Отменить текущий черновик и выйти","Cancel the current draft and exit")
	for id in ["pencil","erase_path","rectangle","ellipse"]:commands[id]=draw_buttons[id]
	_build_rig_palette()
	_build_motion_palette(exits)

func _build_rig_palette():
	var rig_bar=palette("rig")
	create_figure=button(rig_bar,L10n.t("Создать Figure со скелетом"),func():host.new_group();refresh();canvas.grab_focus())
	compact_button(create_figure,"create_figure","Skeleton2D")
	bones_button=button(rig_bar,L10n.t("Кости · видимость"),func():bones_visible=bones_button.button_pressed;canvas.queue_redraw();canvas.grab_focus())
	bones_button.toggle_mode=true
	bones_button.tooltip_text=L10n.t("Показать кости выбранной Figure при выделении/трансформации. Только вид Edit, без записи в сцену.")
	compact_button(bones_button,"bones","GuiVisibilityVisible")
	for spec in [
		["chain",L10n.t("Цепь костей")],
		["joint",L10n.t("Суставы · rest")],
		["bind",L10n.t("Привязка")],
		["pose",L10n.t("FK · поза")],
	]:
		mode_button(rig_bar,spec[0],spec[1])
	var deform_bar=palette("deform")
	for spec in [
		["warp",L10n.t("Warp · решётка")],
		["weights",L10n.t("Сетка / веса")],
		["fx",L10n.t("Связи / температура")],
		["joins",L10n.t("Стыки")],
		["patch",L10n.t("Автопатч")],
		["surface",L10n.t("Поверхность")],
	]:
		mode_button(deform_bar,spec[0],spec[1])

func _build_motion_palette(exits: HBoxContainer):
	# Exit buttons must stay accessible even while browsing another tab.
	var key_bar=palette("motion")
	for spec in [
		["keys",L10n.t("Ключ формы")],
		["group_keys",L10n.t("Групповой ключ")],
	]:
		mode_button(key_bar, spec[0], spec[1])
	end_key_button=button(exits,L10n.t("В основу"),func():
		if host.group_keys.active:return
		host.workspace.release_key()
		host.workspace.run("pick")
		refresh())
	resume_key_button=button(exits,L10n.t("К ключу"),func():host.workspace.resume_key();refresh())
	for spec in [
		["motors",L10n.t("Моторчики")],
		["clips",L10n.t("Клипы времени")],
		["xy",L10n.t("Поле XY")],
	]:
		mode_button(key_bar, spec[0], spec[1])
	end_motion_button=button(exits,L10n.pair("Выйти из просмотра","Exit preview"),leave_motion)
	end_motion_button.tooltip_text=L10n.pair("Вернуть рисунок и закрыть режим движения. Esc на холсте.","Restore the drawing and leave motion editing. Esc on the canvas.")

func _mount_canvas():
	canvas.setup(host,self)
	canvas.custom_minimum_size=Vector2.ZERO
	body.add_child(canvas)
	# Godot enables _process on tree entry; the canvas must remain dormant
	# until either supported main-screen notification activates it.
	canvas.set_process(false)
	body.item_rect_changed.connect(canvas_resized)
	canvas.item_rect_changed.connect(canvas_resized)

func _build_node_tools(nodes):
	var tools=HBoxContainer.new()
	node_tools=tools
	context_row(tools)
	for caption in [L10n.t("Основа"),L10n.t("В позе · Основа"),L10n.t("В позе · Ключ"),nodes.pose.Correction.title()]:pose_mode.add_item(caption)
	pose_mode.fit_to_longest_item=false
	pose_mode.tooltip_text=L10n.t("Куда записать правку узлов и ручек Безье")
	pose_mode.item_selected.connect(func(i):
		nodes.cancel_drag()
		nodes.links.cancel()
		nodes.reset_detail()
		nodes.pose.mode=i
		nodes.pose.message=""
		refresh()
		host.redraw_atelier())
	tools.add_child(pose_mode)
	pose_driver.custom_minimum_size.x=152
	pose_driver.fit_to_longest_item=false
	pose_driver.item_selected.connect(func(i):
		nodes.cancel_drag()
		nodes.pose.token=pose_driver.get_item_metadata(i)
		nodes.pose.message=""
		refresh()
		host.redraw_atelier())
	tools.add_child(pose_driver)
	pose_value.update_on_text_changed=false
	pose_value.step=1
	pose_value.custom_minimum_size.x=104
	pose_value.value_changed.connect(func(v):
		if updating or not nodes.in_pose():return
		nodes.pose.set_value(nodes,v)
		refresh())
	tools.add_child(pose_value)
	paths.tooltip_text = L10n.pair("Выбранный контур", "Selected path")
	paths.fit_to_longest_item=false
	paths.custom_minimum_size.x=155
	paths.item_selected.connect(func(i):
		if updating or locked or i<0:return
		nodes.picker.select(i)
		nodes.picker.item_selected.emit(i)
		refresh())
	tools.add_child(paths)
	for i in nodes.tangents.item_count:tangent.add_item(nodes.tangents.get_item_text(i))
	tangent.allow_reselect=true
	tangent.item_selected.connect(func(i):nodes.set_node_mode(i))
	tools.add_child(tangent)
	var markers=OptionButton.new()
	for label in [L10n.t("Без меток"),L10n.t("Метки"),L10n.t("Проблемы")]:markers.add_item(label)
	markers.select(nodes.mark_filter)
	markers.item_selected.connect(func(i):
		nodes.mark_filter=i
		nodes.focus_link=[]
		host.redraw_atelier())
	toolbar_view.advanced.add_child(markers)
	var comparison=CheckButton.new()
	comparison.text=L10n.t("Итог")
	comparison.tooltip_text=L10n.t("Показать видимый результат деформации поверх редактируемой основы.")
	comparison.toggled.connect(func(on):
		nodes.comparison=on
		canvas.queue_redraw())
	toolbar_view.advanced.add_child(comparison)
	snap_button = host.snap.magnet
	sharpen = button(toolbar_view.advanced, L10n.t("Острый узел"), func(): nodes.sharpen(); refresh())
	rest_controls = [markers, comparison, sharpen]
	context_row(corrections)
	corrections.setup(self)

func _build_paint_tools():
	fill_button=button(persistent_tools,L10n.pair("Переключить заливку выделенного","Toggle selected fill"),func():host.workspace.layers.toggle_fill();refresh();canvas.grab_focus())
	fill_button.tooltip_text=L10n.pair("Переключить заливку выделенной фигуры сразу","Toggle the selected shape fill now")
	compact_button(fill_button,"fill")
	bucket=button(persistent_tools,L10n.pair("Залить внутри · щёлкните по фигуре","Fill inside · click a closed shape"),color_tools.toggle.bind(self,"bucket"))
	dropper=button(persistent_tools,L10n.pair("Пипетка · цвет рисунка или подложки","Eyedropper · sample artwork or reference"),color_tools.toggle.bind(self,"dropper"))
	magnifier=button(persistent_tools,L10n.pair("Масштаб · Shift для уменьшения","Zoom · Shift to zoom out"),color_tools.toggle.bind(self,"zoom"))
	for pair in [[bucket,"bucket"],[dropper,"dropper"],[magnifier,"zoom"]]:
		pair[0].toggle_mode=true
		compact_button(pair[0],pair[1])
	for id in ["bucket","dropper","hand","zoom","fit"]:commands[id]=palette_buttons[id]
	width_tool=button(persistent_tools,L10n.pair("Ширина и непрозрачность · на кривой","Width and opacity · on curve"),func():
		if mode=="nodes" and host.line_style.canvas_mode:
			host.line_style.close_canvas()
		else:
			if mode!="nodes":choose("nodes")
			if mode=="nodes":host.line_style.open_canvas()
		refresh()
		canvas.grab_focus())
	width_tool.toggle_mode=true
	compact_button(width_tool,"width")
	var order=["pick","frame","marquee","lasso","nodes","width","pen","pencil","erase_path","rectangle","ellipse","bucket","dropper","hand","zoom","fit","fill"]
	for i in order.size():persistent_tools.move_child(palette_buttons[order[i]],i)

func _build_pen_tools(pen):
	var view = toolbar_view
	view.fields.add_child(view.snap)
	view.fields.add_child(style_slot)
	context_row(pen_tools)
	pen_paths.custom_minimum_size.x=125
	pen_paths.tooltip_text=pen.list.tooltip_text
	pen_paths.allow_reselect=true
	pen_paths.fit_to_longest_item=false
	pen_tools.add_child(pen_paths)
	pen_paths.item_selected.connect(func(i):
		if not locked and not updating:pen._choose(i);refresh())
	pen_new=button(pen_tools,L10n.t("+ Путь"),func():pen._new();refresh())
	pen_close = button(pen_tools, L10n.t("Замкнуть"), func(): pen._close(); refresh())
	pen_tools.move_child(pen_close, 0)
	pen_finish = button(view.exits, L10n.t("Готово"), func(): pen._finish(); refresh())
	pen_cancel = button(view.exits, L10n.pair("Выйти", "Exit"), func():
		var escape := InputEventKey.new()
		escape.pressed = true
		escape.keycode = KEY_ESCAPE
		route(escape)
		canvas.grab_focus())
	strip.setup(self)
	for id in ["warp", "weights", "joins", "patch", "surface"]:
		view.section(id)
	view.fields.add_child(brush_slot)

func _build_rig_tools(rig):
	context_row(rig_tools)
	rig_branch.fit_to_longest_item=false
	rig_branch.custom_minimum_size.x=170
	rig_branch.tooltip_text=L10n.pair("Начать ветвь от выбранной кости", "Start a branch from a selected bone")
	rig_tools.add_child(rig_branch)
	rig_branch.item_selected.connect(func(i):
		if not locked and not updating:rig.choose_branch(i);refresh())
	rig_bones.fit_to_longest_item=false
	rig_bones.custom_minimum_size.x=125
	rig_tools.add_child(rig_bones)
	rig_bones.item_selected.connect(func(i):
		if updating or i<0 or i>=rig.numeric_bones.size():return
		rig.bone_choice.select(i)
		rig.bone_choice.item_selected.emit(i)
		refresh())
	rig_layers.fit_to_longest_item=false
	rig_layers.custom_minimum_size.x=155
	rig_tools.add_child(rig_layers)
	rig_layers.item_selected.connect(func(i):
		if updating or i<0 or i>=rig.targets.size():return
		rig.layer.select(i)
		rig.layer.item_selected.emit(i)
		refresh())
	for field in [rig_x,rig_y,rig_angle]:
		field.min_value=-360 if field==rig_angle else -100000
		field.max_value=360 if field==rig_angle else 100000
		field.step=0.1
		field.custom_minimum_size.x=88
		rig_tools.add_child(field)
	rig_x.prefix="X "
	rig_y.prefix="Y "
	rig_angle.prefix="° "
	rig_numeric=button(rig_tools,L10n.t("Задать"),func():
		if locked:return
		rig.coordinate_x.value=rig_x.value
		rig.coordinate_y.value=rig_y.value
		rig.angle.value=rig_angle.value
		rig.numeric_apply.pressed.emit()
		refresh())
	rig_unlink=button(rig_tools,L10n.t("Отвязать"),func():rig.unlink.pressed.emit();refresh())
	rig_delete=button(rig_tools,L10n.pair("Удалить кость","Delete bone"),request_bone_delete)
	rig_tools.add_child(bone_dialog)
	bone_dialog.title=rig_delete.text
	bone_dialog.get_ok_button().text=rig_delete.text
	bone_dialog.confirmed.connect(confirm_bone_delete)
	rig_apply=button(toolbar_view.exits,L10n.t("Применить FK"),func():rig.apply_preview();refresh())
	rig_reset=button(toolbar_view.exits,L10n.t("Сброс позы"),func():rig.cancel();refresh())
	rig_hint.clip_text=true
	rig_tools.hide()
	rig_hint.hide()

func _build_status_bar():
	var footer: HBoxContainer = toolbar_view.footer
	layout.add_child(footer)
	var swatches = scroll_wrap(strip, footer)
	toolbar_view.palette = swatches
	swatches.size_flags_stretch_ratio = 2
	swatches.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	mode_caption.add_theme_color_override("font_color", Color("77ddc6"))
	mode_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mode_caption.mouse_filter = Control.MOUSE_FILTER_PASS
	for label in [notice, info, pen_hint, rig_hint]:
		footer.add_child(label)
		label.clip_text = true
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.add_theme_color_override("font_color", Color("a7b9cc"))
	footer.add_child(view_label)
	timeline_button = button(footer, L10n.pair("Таймлайн", "Timeline"), show_timeline)
	timeline_button.toggle_mode = true
	_style_timeline_button()
	for shared in [host.pen.style_row,host.brush_quick.bar]:
		shared.visibility_changed.connect(schedule_layout)
		for child in shared.get_children():
			if child is Control:
				child.visibility_changed.connect(schedule_layout)
				child.minimum_size_changed.connect(schedule_layout)

func fit_header():
	if not is_instance_valid(undo_button) or not is_instance_valid(end_motion_button):return
	# Size to the currently visible exits, not the longest possible combination.
	var scale=EditorInterface.get_editor_scale()
	var width=category_scroll.get_parent().size.x/scale
	var compact=width<900
	for tab in category_buttons.values():
		tab.icon=tab.get_meta("wide_icon") if width>=700 else null
	end_motion_button.text=L10n.pair("Выйти","Exit") if compact else L10n.pair("Выйти из просмотра","Exit preview")
	exit_scroll.custom_minimum_size.x = minf(toolbar_view.exits.get_combined_minimum_size().x, maxf(0, width - 58) * scale)
	toolbar_view.fit()

func scroll_wrap(content:Control,parent:Control)->ScrollContainer:
	var scroll=ScrollContainer.new()
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	parent.add_child(scroll)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll

func palette(id:String)->HBoxContainer:
	var row=HBoxContainer.new()
	row.add_theme_constant_override("separation",2)
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	family_tools.add_child(row)
	category_rows[id]=row
	return row

func context_row(row:HBoxContainer):
	row.add_theme_constant_override("separation",4)
	# Keep the row's wrapper local. Some controls (e.g. the gradient)
	# hide their own parent when no compatible path is selected.
	var holder := HBoxContainer.new()
	toolbar_view.fields.add_child(holder)
	holder.add_child(row)
	context_rows[row] = toolbar_view.scroll

func request_bone_delete():
	var rig=host.rig
	if locked or mode!="joint" or not is_instance_valid(rig.numeric_bone):return
	pending_bone=rig.numeric_bone
	var reason=rig.delete_blocker(pending_bone)
	bone_dialog.get_ok_button().disabled=reason!=""
	bone_dialog.dialog_text=reason if reason!="" else L10n.pair("Удалить кость %s? Можно отменить.","Delete bone %s? You can undo this.")%rig.root.get_path_to(pending_bone)
	bone_dialog.popup_centered()

func confirm_bone_delete():
	refresh()
	if not active or locked or mode!="joint" or pending_bone!=host.rig.numeric_bone:return
	var reason=host.rig.delete_leaf(pending_bone)
	refresh()
	if reason!="":rig_hint.text=reason

func measure_selection():
	var pick=host.picking
	if gesture_active() or locked or not pick.frame_allowed():return
	var frame=pick.active_frame()
	var n=pick.subject()
	var box=frame.bounds(n)
	if not box:return
	var xf=Transform2D.IDENTITY if pick.roots.size()>1 else n.global_transform
	var p=frame.pivot(n,box)
	var point=xf*p
	transform_subject=pick.roots.duplicate()
	measured=[point.x,point.y,xf.x.length()*box.size.x,xf.y.length()*box.size.y,rad_to_deg(xf.get_rotation())]
	for i in fields.size():fields[i].set_value_no_signal(measured[i])
	measurements.popup_centered()

func match_aspect(value,i):
	if not uniform.button_pressed or measured.is_empty() or measured[i]<=0:return
	var other=5-i
	fields[other].set_value_no_signal(measured[other]*value/measured[i])

func apply_measurements():
	var pick=host.picking
	if gesture_active() or locked or pick.roots!=transform_subject or not pick.frame_allowed():return
	var frame=pick.active_frame()
	var n=pick.subject()
	var box=frame.bounds(n)
	if not box:return
	var multiple=pick.roots.size()>1
	var xf=Transform2D.IDENTITY if multiple else n.global_transform
	if absf(xf.determinant())<0.000001:return
	var values=[]
	for i in fields.size():
		values.append(measured[i] if absf(fields[i].value-measured[i])<0.00051 else fields[i].value)
	if values==measured:return
	var scale_by=Vector2(values[2]/measured[2],values[3]/measured[3])
	var next=Transform2D(deg_to_rad(values[4]-measured[4]),Vector2.ZERO)*xf.scaled_local(scale_by)
	next.origin=Vector2(values[0],values[1])-next.basis_xform(frame.pivot(n,box))
	if absf(next.determinant())<0.00001:return
	if multiple:frame.numeric(host,next)
	else:host.change(n,"transform",n.transform,frame.parent_world(n).affine_inverse()*next,L10n.pair("Трансформация","Transform"))
	host.rig.solve()
	host.redraw_atelier()

func finish_context(discard:bool):
	if host.effect_context.has_method("finish_context"):
		if not host.effect_context.finish_context(discard):return
	else:
		if not discard and (host.rig.has_preview() or gesture_active() or (mode=="joins" and host.joins.preview)):return
		if discard:
			cancel_gestures(false)
			host.rig.cancel(true)
			if mode=="joins":host.joins.cancel_preview()
		choose("pick")
	canvas.grab_focus()

func show_timeline():
	if not active:
		return
	if host.clips.is_visible_in_tree():
		leave_motion()
	elif not locked and not gesture_active() and not host.rig.has_preview() and not motion_protected("clips"):
		host.clips.open_timeline()
	refresh()

func _style_timeline_button():
	var accent = Color("77ddc6") if category == "motion" else get_theme_color("font_color", "Button")
	timeline_button.add_theme_color_override("font_color", accent)

func _sync_timeline(state: ToolAvailability):
	var opened: bool = host.clips.is_visible_in_tree()
	timeline_button.set_pressed_no_signal(opened)
	timeline_button.disabled = not opened and (locked or state.gesture or state.preview or motion_protected("clips", state))
	if opened:
		timeline_button.tooltip_text = L10n.pair("Закрыть таймлайн и вернуть исходную позу", "Close the timeline and restore the source pose")
	elif state.gesture or state.preview or locked:
		timeline_button.tooltip_text = L10n.pair("Завершите правку или выйдите из просмотра", "Finish editing or exit preview first")
	elif timeline_button.disabled:
		timeline_button.tooltip_text = L10n.pair("Выберите доступную Figure", "Select an unlocked Figure")
	else:
		timeline_button.tooltip_text = L10n.pair("Открыть клипы и предпросмотр", "Open clips and preview")

# A preset changes presentation only. Never call refresh(), which resolves
# pending editor transitions, or enter/exit a tool from this signal.
func show_category(id: String, update := true):
	if not category_buttons.has(id):
		return
	category = id
	for key in category_buttons:
		category_rows[key].visible = key == id
		category_buttons[key].set_pressed_no_signal(key == id)
	_style_timeline_button()
	if update and active:
		canvas.queue_redraw()

func fit_common_tools():
	Palette.fit(persistent_tools, palette_scroll)

func compact_button(b: Button, id: String, native_icon = ""):
	var warp_icon: Texture2D = host.workspace.buttons.warp.icon if id == "warp" else null
	Palette.compact(b, id, b.get_parent() == persistent_tools, native_icon, warp_icon)
	palette_buttons[id] = b

func reveal_mode(expected:String):
	if active and mode==expected and category==MODE_CATEGORY.get(expected,"") and modes.has(expected):
		var scroll=palette_scroll if persistent_tools.is_ancestor_of(modes[expected]) else family_scroll
		scroll.ensure_control_visible(modes[expected])

func add_icon(b: Button, key: String, compact = false):
	Palette.add_icon(b, key, compact)

func mode_button(row,id:String,label:String,compact=false):
	var b=button(row,label,choose.bind(id))
	b.toggle_mode=true
	modes[id]=b
	commands[id]=b
	b.accessibility_name=label
	if row==persistent_tools or row.get_parent()==family_tools:compact_button(b,id)
	elif compact and host.workspace.buttons.has(id) and host.workspace.buttons[id].icon!=null:
		b.icon=host.workspace.buttons[id].icon
		b.text=""
	else:add_icon(b,ICONS.get(id,""),compact)
	return b

func schedule_layout():
	if active:sync_context_rows.call_deferred()

func sync_context_rows():
	if not active:return
	for row in context_rows:
		row.get_parent().visible = row.visible
	brush_slot.visible = host.brush_quick.bar.visible
	# Keep each shared native HFlowContainer on one line inside the single
	# horizontal scroller without changing its layout in the 2D editor.
	for pair in [[style_slot, host.pen.style_row], [brush_slot, host.brush_quick.bar]]:
		var slot: VBoxContainer = pair[0]
		var row: HFlowContainer = pair[1]
		var width := 0.0
		var count := 0
		if slot.visible and row.get_parent() == slot and row.visible:
			for child in row.get_children():
				if child is Control and child.visible and not child.is_set_as_top_level():
					width += child.get_combined_minimum_size().x
					count += 1
			width += maxi(0, count - 1) * row.get_theme_constant("h_separation")
		slot.custom_minimum_size.x = ceilf(width)

func canvas_resized():
	if not active:return
	var current=canvas.size
	# A window resize reflows the swatches and scrollbars over multiple
	# container passes. Preserve the center of the actual drawing area.
	# For tool-only changes keep artwork fixed under the cursor instead.
	var window=get_window().size
	if window!=last_window:
		last_window=window
		resize_frame=Engine.get_process_frames()
	var anchor=-canvas.get_global_transform_with_canvas().origin
	if initial_fit_pending:
		if not initial_fit_queued and is_instance_valid(current_scene) and current_scene is Node2D and current_scene.is_inside_tree() and current.x>=120 and current.y>=120:
			initial_fit_queued=true
			# Nested containers can still reflow during this deferred pass.
			get_tree().process_frame.connect(fit_initial,CONNECT_ONE_SHOT)
	elif last_view_anchor!=null and not gesture_active():
		var delta=(current-last_canvas)*0.5 if Engine.get_process_frames()-resize_frame<=3 else anchor-last_view_anchor
		if not delta.is_zero_approx():
			canvas.offset+=delta
			canvas.queue_redraw()
	last_canvas=current
	last_view_anchor=anchor

# Keep a read-only snapshot of the actual native viewport the user last saw.
# Godot's internal zoom and view_offset are intentionally never modified.
func capture_native_view(overlay):
	if active or not is_instance_valid(overlay) or not overlay.is_visible_in_tree():return
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene is Node2D:return
	var native=EditorInterface.get_editor_viewport_2d()
	if not is_instance_valid(native):return
	# Native pan and zoom can be consumed before EditorPlugin forwarding.
	# Observe the canvas signal without accepting input or changing focus.
	if not overlay.gui_input.is_connected(observe_native_navigation):
		overlay.gui_input.connect(observe_native_navigation)
	view_state.remember_native(scene,native.global_canvas_transform,overlay.size)

# Observe only actual native canvas navigation, never handle or consume it.
func observe_native_navigation(event: InputEvent):
	if active:
		return
	if event is InputEventMouseButton:
		if not event.pressed or event.button_index not in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
		]:
			return
	elif event is InputEventMouseMotion:
		var middle := bool(event.button_mask & MOUSE_BUTTON_MASK_MIDDLE)
		var space_pan := bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT) and Input.is_key_pressed(KEY_SPACE)
		if event.relative.is_zero_approx() or not (middle or space_pan):
			return
	elif event is InputEventKey:
		if not event.pressed or event.echo or event.keycode != KEY_F or event.is_command_or_control_pressed():
			return
	else:
		return
	var scene := EditorInterface.get_edited_scene_root()
	if scene is Node2D:
		view_state.note_navigation(scene)

func remember_edit_view():
	if initial_fit_pending or not is_instance_valid(current_scene) or canvas.size.x<120 or canvas.size.y<120:return
	var center=(canvas.drawable_rect().get_center()-canvas.offset)/maxf(canvas.zoom,0.001)
	view_state.remember_edit(current_scene,canvas.zoom,center)

# The first fit is valid only when both the reopened scene and the bounded
# canvas are ready. Keep the pending flag through earlier zero-size layouts.
func fit_initial():
	initial_fit_queued=false
	if not active or not initial_fit_pending or not is_instance_valid(current_scene) or not current_scene is Node2D or not current_scene.is_inside_tree():return
	if canvas.size.x<120 or canvas.size.y<120:return
	initial_fit_pending=false
	var saved=view_state.resolve(current_scene)
	if not saved.is_empty():
		canvas.zoom=saved.zoom
		canvas.offset=canvas.drawable_rect().get_center()-saved.center*saved.zoom
		update_view_label()
		canvas.queue_redraw()
		return
	# Leave room for the first track in an animated scene. Only the initial
	# framing may do this. Opening a tool never changes the artist's zoom.
	var reserve=0.0
	if not host.workspace.bottom_view.is_visible_in_tree():
		for node in current_scene.find_children("*","Node",true,false):
			if node is ClipController and node.clips:
				reserve=minf(canvas.size.y*0.26,190*EditorInterface.get_editor_scale())
				break
	canvas.fit(reserve)

func button(parent,text,callback)->Button:
	var b=Button.new()
	b.text=text
	b.tooltip_text=text
	b.accessibility_name=text
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func update_view_label():view_label.text="%d%%"%roundi(canvas.zoom*100.0)

func toggle_hand():
	if hand_tool.button_pressed:color_tools.clear(self)
	refresh()
	canvas.mouse_default_cursor_shape=Control.CURSOR_DRAG if hand_tool.button_pressed else Control.CURSOR_ARROW
	canvas.grab_focus()

func unavailable(id):
	if not commands.has(id):return ""
	var scope: String = host.workspace.path_scope_reason(id)
	if not scope.is_empty():return scope
	if not commands[id].disabled:return ""
	if host.rig.has_preview():return L10n.pair("Примените или сбросьте FK","Apply or reset FK")
	if locked:return notice.text
	if SceneLink.selected(current_scene):return L10n.pair("Откройте оригинал связанного экземпляра","Open the linked original")
	if is_instance_valid(host.chosen) and host.workspace.layers.protected(host.chosen):return L10n.pair("Проверьте замок и видимость слоя и папок","Check layer and parent locks and visibility")
	if id in RIG_MODES:return L10n.pair("Выберите Figure со скелетом","Select a Figure with a skeleton")
	if id in MOTION_MODES:return L10n.pair("Выберите доступную Figure","Select an unlocked Figure")
	if id=="erase_path":
		if gesture_active():return L10n.pair("Завершите текущий жест","Finish the current gesture")
		return host.workspace.layers.erase_reason()
	if id=="pencil" and host.chosen is Art and host.chosen.symbol:return L10n.pair("Выберите независимый рисунок","Select an independent drawing")
	if id == "frame" and host.picking.path_intent():
		return L10n.pair("Выберите слой целиком для трансформации", "Select the whole layer to transform it")
	if id=="frame":return L10n.pair("Выделите доступный рисунок или папку","Select unlocked artwork or a folder")
	return L10n.pair("Выберите редактируемый векторный рисунок","Select editable vector artwork")

func build_command_menu():
	refresh()
	var menu=command_menu.get_popup()
	menu.clear()
	for group in ["","draw","rig","deform","motion"]:
		menu.add_separator(CATEGORIES.get(group,L10n.pair("Выбор","Selection")))
		for id in commands:
			if MODE_CATEGORY.get(id,"")!=group:continue
			var control=commands[id]
			var caption=control.accessibility_name
			var reason=unavailable(id)
			if reason!="":caption+="  ·  "+reason
			if control.icon:menu.add_icon_item(control.icon,caption)
			else:menu.add_item(caption)
			var index=menu.item_count-1
			menu.set_item_metadata(index,id)
			menu.set_item_disabled(index,control.disabled)

func invoke(id):
	if not commands.has(id):return false
	var reason=unavailable(id)
	if reason!="":
		host.workspace.layers.status.text=reason
		return false
	if id in ["bucket","dropper","hand","zoom","fit"]:
		var b=commands[id]
		if b.toggle_mode:b.set_pressed_no_signal(not b.button_pressed)
		b.pressed.emit()
	else:choose(id)
	return true

func supports(id):
	return id in ["pick","marquee","lasso","frame","nodes","fill","parent","outer","effects_context","group","folder","svg","import","document","library_insert","linked_open","linked_unique","pen","new","line","outline","form","pencil","erase_path","rectangle","ellipse","chain","joint","bind","pose","warp","weights","mesh","fx","slide","joins","patch","seam","linewarp","linebone","physics","surface","keys","group_keys","motors","clips","xy"]

func set_active(on):
	if on==active:return
	if not on:
		remember_edit_view()
		cancel_gestures(true)
		host.warp_tool.stop()
		host.weights.stop()
		host.influences.stop()
		host.patch_tool.stop()
		host.surface.brush.button_pressed=false
		host.surface.cancel()
		host.joins.pick.button_pressed=false
		if host.group_keys.active:host.group_keys.stop(L10n.t("Переход к 2D · незаписанные правки отменены."))
		host.workspace.release_key()
		if mode in ["warp","weights"]+FX_MODES+KEY_MODES+MOTION_MODES:host.hide_bottom_panel()
		host.pen.enabled.button_pressed=false
		host.workspace.layers.cancel_primitive()
		toolbar_view.leave()
		if host.pen.style_row.get_parent()==style_slot:
			style_slot.remove_child(host.pen.style_row)
			host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,host.pen.style_row)
		if host.brush_quick.bar.get_parent()==brush_slot:
			brush_slot.remove_child(host.brush_quick.bar)
			host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,host.brush_quick.bar)
		canvas.set_active(false)
		initial_fit_pending=false
		last_view_anchor=null
		active=false
		host.context_inspector.schedule()
		host.workspace.layers.set_edit_controls(false)
		if host.legacy_canvas_enabled():
			if host.picking.mode=="frame":host.workspace.run("pick")
		else:
			host.workspace.stop()
			host.picking.outside()
			host.workspace.native_selection=true
			if host.workspace.pages.is_visible_in_tree():host.hide_bottom_panel()
			host.workspace.refresh()
			host.update_overlays()
		host.brush_quick.refresh()
		host.effect_context.schedule()
		hide()
		return
	active=true
	host.workspace.layers.set_edit_controls(true)
	initial_fit_pending=true
	last_view_anchor=null
	if host.pen.style_row.get_parent()!=style_slot:
		host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,host.pen.style_row)
		style_slot.add_child(host.pen.style_row)
	if host.brush_quick.bar.get_parent()!=brush_slot:
		host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,host.brush_quick.bar)
		brush_slot.add_child(host.brush_quick.bar)
	toolbar_view.enter()
	show()
	canvas.set_active(true)
	host.sync()
	sync_scene(EditorInterface.get_edited_scene_root())
	if not locked:choose("pick")
	canvas_resized()

func show_svg_error(path,reason):
	svg_reason.text=L10n.pair("SVG не импортирован · ","SVG import failed · ")+path.get_file()+" · "+reason
	if reason.ends_with(L10n.t("Составной контур после Z")) or reason.ends_with(L10n.t("Составной контур или отверстие")):
		svg_reason.text+=L10n.pair(". Разделите подконтуры в копии SVG или откройте как подложку.",". Split the subpaths in a copy or use File → Reference.")
	svg_issue.show()

func sync_scene(scene):
	if not active:return
	if current_scene!=scene:
		remember_edit_view()
		svg_issue.hide()
		current_scene=scene
		initial_fit_pending=true
		mode="pick"
		canvas.sync_scene(scene)
		reference.sync_scene(scene)
		canvas_resized()
		if not host.group_keys.active and not host.workspace.key_held() and scene is Node2D and not host.keys.editing():host.picking.mode="pick"
	refresh()

func motion_visible():
	return host.motors.is_visible_in_tree() or host.clips.is_visible_in_tree()

func motion_protected(id = "", state: ToolAvailability = null):
	if is_instance_valid(host.rig.root) and host.rig.root.has_meta("animate_stage") and (id=="clips" or (id=="" and host.clips.is_visible_in_tree())):
		return host.workspace.layers.protected(host.rig.root)
	if state:
		return state.rig_locked
	return not is_instance_valid(host.rig.root) or host.workspace.layers.protected(host.rig.root, true)

func leave_motion():
	if motion_exiting or not motion_visible():return
	motion_exiting=true
	if host.clips.has_method("suspend_timeline"):host.clips.suspend_timeline()
	host.workspace.desk.pairs.cancel()
	host.workspace.desk.stop_xy()
	host.clips.pad.drag=""
	host.clips.pad.selected=-1
	host.clips.lane.cancel()
	host.motors.graph.hide()
	host.motors.stop()
	host.clips.stop()
	# Visibility alone is not a mode switch. A dock can stay visible or
	# reopen with its last tab, which would put the editor back in Motion.
	host.hide_bottom_panel()
	host.workspace.pages.current_tab=host.pen.panel.get_index()
	mode="pick"
	host.picking.mode="pick"
	motion_exiting=false
	host.workspace.desk.schedule()
	refresh()
	host.redraw_atelier()

# Editors own their drafts. These queries are read-only so a tab change,
# Undo, and the save hook all see the same pending transaction.
func gesture_active() -> bool:
	return _drawing_gesture() or _rig_gesture() or _motion_gesture()

func _drawing_gesture() -> bool:
	var layers = host.workspace.layers
	var nodes = host.nodes
	return (layers.primitive_drag or not layers.opacity.drag.is_empty()
		or host.pen.draft != null or not strip.drag.is_empty()
		or nodes.drag != null or not nodes.links.pending.is_empty()
		or host.line_style.drag != null or host.picking.gesture_active())

func _rig_gesture() -> bool:
	var weights = host.weights
	var warp = host.warp_tool
	var fx = host.influences
	var joins = host.joins
	return (host.rig.moving != null or host.rig.anchor != null
		or warp.index >= 0 or warp.handles.boxing
		or weights.cage_pose.active() or weights.cage_pose.handles.boxing
		or weights.exact.start != null or weights.points.drag >= 0 or not weights.before.is_empty()
		or fx.scrub or fx.dragging or not fx.heat.drag.is_empty() or is_instance_valid(fx.soft.held_art)
		or not host.patch_tool.drag.is_empty() or not host.surface.drag.is_empty()
		or host.surface.pick_decal.button_pressed
		or joins.pick.button_pressed or joins.edge_pick.button_pressed or joins.branch_pick.button_pressed
		or (is_instance_valid(joins.art) and not joins.art.branch_preview.is_empty()))

func _motion_gesture() -> bool:
	var clips = host.clips
	var keys = host.keys
	var group = host.group_keys
	return (host.workspace.desk.gesture_active()
		or (motion_visible() and (clips.pad.drag != "" or not clips.lane.drag.is_empty()))
		or not group.drag.is_empty() or group.scrubbing or keys.moving >= 0 or keys.scrub)

func cancel_gestures(reset_pose := false, keep_motion := false):
	canvas.reset_pointer()
	color_tools.clear(self)
	reference.cancel_sample()
	if not is_instance_valid(host):
		return
	host.line_style.cancel()
	host.workspace.layers.opacity.cancel()
	_cancel_motion_gestures(reset_pose, keep_motion)
	_cancel_deformation(reset_pose)
	strip.cancel()
	if host.rig.mode.selected != host.rig.OFF or host.rig.has_preview():
		host.rig.cancel(reset_pose)
	host.pen._cancel()
	if reset_pose or host.workspace.layers.primitive_drag:
		host.workspace.layers.cancel_primitive()
	host.nodes.cancel_drag()
	host.nodes.links.cancel()
	host.picking.cancel_interaction()
	host.snap.clear()
	canvas.queue_redraw()

func _cancel_motion_gestures(reset_pose: bool, keep_motion: bool):
	var desk = host.workspace.desk
	desk.pin_layout.cancel()
	if motion_visible():
		host.clips.pad.drag = ""
		host.clips.pad.selected = -1
		host.clips.lane.cancel()
		if reset_pose and not keep_motion:
			leave_motion()
	var group = host.group_keys
	if group.active:
		group.cancel_drag()
		if reset_pose:
			group.cancel_scrub()
			if group.pending():
				group.discard()
				group.notice = L10n.t("Незаписанный черновик отменён при переходе или сохранении.")
		group.refresh()
	if host.keys.moving >= 0:
		host.keys.cancel()
	if reset_pose:
		host.keys.cancel_scrub()
		desk.stop_xy()
		desk.pairs.cancel()
		desk.cancel_shared_drag()

func _cancel_deformation(reset_pose: bool):
	var weights = host.weights
	var fx = host.influences
	host.warp_tool.cancel()
	weights.cage_pose.stop(weights)
	weights.exact.start = null
	weights.points.cancel()
	weights.cancel()
	fx.cancel_scrub()
	fx.soft.release()
	fx.dragging = false
	fx.heat.cancel(fx)
	host.patch_tool.cancel()
	host.surface.cancel()
	if reset_pose:
		host.joins.pick.button_pressed = false
		host.joins.cancel_branch()
		host.joins.clear_edges()

func choose(id):
	if not active or not is_instance_valid(current_scene) or not supports(id):return
	# A rejected whole-layer command must leave the current draft and all
	# selected contours intact, even when called by a shortcut or a card.
	var scope: String = host.workspace.path_scope_reason(id)
	if not scope.is_empty():
		host.workspace.layers.status.text = scope
		notice.text = scope
		notice.tooltip_text = scope
		return
	if hand_tool.button_pressed:
		hand_tool.set_pressed_no_signal(false)
		toggle_hand()
	if host.rig.has_preview():return
	if id in MOTION_MODES and motion_visible():
		if motion_protected(id):leave_motion();refresh();return
		leave_motion()
		refresh()
	if locked:return
	if host.line_style.canvas_mode:host.line_style.close_canvas()
	if id in ["svg","import"] and gesture_active():return
	color_tools.clear(self)
	if id=="frame" and not host.picking.frame_allowed():return
	if is_instance_valid(host.chosen) and host.chosen.has_meta("atelier_image") and id in ["nodes","pen","keys","fill"]+FX_MODES:
		host.workspace.layers.status.text=host.workspace.layers.image_warning()
		return
	if id=="erase_path":
		if not gesture_active():host.workspace.layers.erase_path()
		refresh()
		return
	if id=="pen" and not host.chosen is Art:
		if host.rig.has_preview() or not host.workspace.layers.guard("new"):return
		cancel_gestures(true)
		host.workspace.run("new")
		refresh()
		canvas.grab_focus()
		return
	if id in ["nodes","pen"] and (not host.chosen is Art or not host.picking.allowed(host.chosen)):
		refresh()
		return
	cancel_gestures(true)
	if id in ["line","outline","form","pencil","rectangle","ellipse"]:host.workspace.layers.run(id)
	elif id in ["slide","seam","linewarp","linebone","physics","fx","xy"]:host.workspace.desk.activate(id)
	else:host.workspace.run(id)
	if id in RIG_MODES and host.rig.mode.selected==RIG_MODES.find(id):mode=id
	elif id=="nodes" and host.nodes.toggle.button_pressed:mode=id
	elif host.pen.enabled.button_pressed:mode="pen"
	elif host.workspace.layers.primitive_mode!="":mode=host.workspace.layers.primitive_mode
	elif id in ["pick","lasso","marquee","frame"] and host.picking.mode==id:mode=id
	refresh()
	canvas.grab_focus()

# Only temporary gestures belong to Atelier. Committed operations must be
# dispatched by Godot's editor shortcut, not the underlying UndoRedo object:
# the latter bypasses the EditorUndoRedoManager's saved-version state.
func transient_history():
	var g=host.group_keys
	return motion_visible() or (g.active and (g.pending() or not g.drag.is_empty() or g.scrubbing)) or (host.keys.editing() and (host.keys.moving>=0 or host.keys.scrub)) or host.rig.has_preview() or gesture_active()

func history(redo)->bool:
	if not active or not is_instance_valid(current_scene) or current_scene!=EditorInterface.get_edited_scene_root():return true
	if motion_visible():
		leave_motion()
		refresh()
		return true
	var g=host.group_keys
	var in_key=host.keys.editing()
	if locked and not g.active and not in_key:return true
	if g.active and (g.pending() or not g.drag.is_empty() or g.scrubbing):
		if redo:
			g.fail(L10n.t("Сначала запишите или отмените черновик."))
			return true
		canvas.reset_pointer()
		if not g.drag.is_empty():g.cancel_drag()
		elif g.scrubbing:g.cancel_scrub()
		else:g.discard()
		g.refresh()
		return true
	if in_key and (host.keys.moving>=0 or host.keys.scrub):
		canvas.reset_pointer()
		host.keys.cancel()
		host.keys.cancel_scrub()
		refresh()
		return true
	if host.rig.has_preview() or gesture_active():
		cancel_gestures(true)
		refresh()
		return true
	# Not consumed: focused keyboard input reaches native editor shortcuts.
	return false

# Derived once per refresh. Never keep permissions across selection, mode or
# document changes, even when the visible tool happens to stay the same.
class ToolAvailability:
	var rigged: bool
	var rig_locked: bool
	var preview: bool
	var linked: bool
	var gesture: bool
	var protected_layer: bool
	var can_edit: bool

func refresh():
	if not active or updating:
		return
	host.context_inspector.schedule()
	updating = true
	_resolve_mode()
	var state := _availability(host.rig)
	_sync_modes(state)
	_sync_commands(state)
	_sync_node_controls(host.nodes, state)
	sync_history()
	refresh_rig(host.rig, state.rigged, state)
	_sync_pose_controls(host.nodes)
	_sync_paint_controls(host.pen, state)
	_sync_feedback(state)
	host.brush_quick.refresh()
	host.line_keys.refresh()
	host.line_style.refresh()
	toolbar_view.sync()
	sync_context_rows()
	updating = false
	canvas.queue_redraw()

func _availability(rig) -> ToolAvailability:
	var state := ToolAvailability.new()
	var layers = host.workspace.layers
	var chosen = host.chosen
	state.preview = rig.has_preview()
	state.gesture = gesture_active()
	state.linked = SceneLink.selected(EditorInterface.get_edited_scene_root())
	state.rigged = (is_instance_valid(rig.root) and rig.root.is_inside_tree()
		and rig.root.is_visible_in_tree() and is_instance_valid(rig.skeleton()))
	state.rig_locked = not is_instance_valid(rig.root) or layers.protected(rig.root, true)
	state.protected_layer = is_instance_valid(chosen) and layers.protected(chosen)
	state.can_edit = not locked and chosen is Art and not chosen.has_meta("atelier_image") and host.picking.allowed(chosen)
	return state

func _sync_modes(state: ToolAvailability):
	var chosen = host.chosen
	var preview := state.preview
	var layers = host.workspace.layers
	for id in modes:
		var control: Button = modes[id]
		control.set_pressed_no_signal(mode == id)
		var unavailable_now := bool(locked)
		if id in ["nodes", "pen"]:
			unavailable_now = unavailable_now or not chosen is Art or not host.picking.allowed(chosen)
		elif id in RIG_MODES:
			unavailable_now = unavailable_now or not state.rigged or (id != "bind" and state.rig_locked)
		control.disabled = preview or unavailable_now
	if not chosen is Art:
		modes.pen.disabled = locked or preview or state.protected_layer
	modes.frame.disabled = locked or preview or not host.picking.frame_allowed()
	transform_button.disabled = modes.frame.disabled or mode not in ["pick", "frame"]
	document_button.disabled = locked or preview or not state.rigged
	bones_button.disabled = not state.rigged
	bones_button.set_pressed_no_signal(bones_visible)
	modes.warp.disabled = locked or preview or host.warp_tool.drawings().is_empty()
	modes.weights.disabled = locked or preview or (not chosen is Layer and host.weights.selection_owner() == null)
	for id in ["warp", "weights", "bind"]:
		if not host.workspace.path_scope_reason(id).is_empty():
			modes[id].disabled = true
	for id in FX_MODES:
		var subject = host.influences.target_art() if id == "fx" else chosen
		var protected_art = state.protected_layer if subject == chosen else layers.protected(subject)
		modes[id].disabled = locked or preview or not subject is Art or protected_art or subject.has_meta("atelier_image")
	modes.keys.disabled = locked or preview or not chosen is Art or state.protected_layer
	modes.group_keys.disabled = locked or preview or host.picking.roots.is_empty()
	if is_instance_valid(chosen) and chosen.has_meta("atelier_image"):
		for id in ["pen", "nodes", "keys"] + FX_MODES:
			modes[id].disabled = true
	for id in MOTION_MODES:
		modes[id].disabled = (locked and not motion_visible()) or preview or motion_protected(id, state)
	if state.linked:
		for id in modes:
			if id not in ["pick", "lasso", "marquee"]:
				modes[id].disabled = true
		document_button.disabled = true

# Mirror an existing picker without rebuilding its popup or firing its
# selection signal when the item list has not changed.
static func _sync_choices(target: OptionButton, source: OptionButton, tooltips := false):
	if target.item_count != source.item_count:
		target.clear()
		for i in source.item_count:
			target.add_item(source.get_item_text(i))
	for i in source.item_count:
		if target.get_item_text(i) != source.get_item_text(i):
			target.set_item_text(i, source.get_item_text(i))
		if tooltips and target.get_item_tooltip(i) != source.get_item_tooltip(i):
			target.set_item_tooltip(i, source.get_item_tooltip(i))
	if target.selected != source.selected:
		target.select(source.selected)

func _resolve_mode():
	if motion_visible() and motion_protected():leave_motion()
	locked=motion_visible() or host.group_keys.active or host.workspace.key_held() or host.keys.editing() or not host.workspace.layers.pose_lock_reason().is_empty()
	if host.group_keys.active or host.group_keys.panel.is_visible_in_tree():mode="group_keys"
	elif host.keys.panel.is_visible_in_tree() or host.workspace.key_held():mode="keys"
	elif host.motors.is_visible_in_tree():mode="motors"
	elif host.clips.is_visible_in_tree():mode="xy" if host.clips.source.selected==1 else "clips"
	elif host.warp_tool.active:mode="warp"
	elif host.influences.panel.is_visible_in_tree():mode="fx"
	elif host.joins.is_visible_in_tree():mode="joins"
	elif host.patch_tool.panel.is_visible_in_tree():mode="patch"
	elif host.surface.is_visible_in_tree():mode="surface"
	elif host.weights.panel.is_visible_in_tree() and host.rig.mode.selected==host.rig.OFF:mode="weights"
	elif host.rig.mode.selected>0:mode=RIG_MODES[host.rig.mode.selected]
	elif host.nodes.toggle.button_pressed:mode="nodes"
	elif host.pen.enabled.button_pressed:mode="pen"
	elif host.workspace.layers.primitive_mode!="":mode=host.workspace.layers.primitive_mode
	elif host.picking.mode in ["pick","marquee","lasso","frame"]:mode=host.picking.mode
	elif mode in RIG_MODES or mode in ["frame","pen","pencil","rectangle","ellipse","warp","weights"]+FX_MODES+KEY_MODES+MOTION_MODES:
		mode="pick"
		host.picking.mode="pick"
	if mode=="nodes" and (not host.chosen is Art or not host.nodes.toggle.button_pressed):mode="pick"
	if mode!=last_mode:
		last_mode=mode
		toolbar_view.scroll.scroll_horizontal = 0
		reveal_mode.call_deferred(mode)
	for id in ["pencil","rectangle","ellipse"]:draw_buttons[id].set_pressed_no_signal(mode==id)
	var tool=modes.get(mode,draw_buttons.get(mode))
	mode_caption.text=(tool.accessibility_name if tool and tool.accessibility_name!="" else mode)
	mode_caption.tooltip_text=mode_caption.text
	mode_caption.text = mode_caption.text.get_slice(" · ", 0).get_slice(" (", 0)

func _sync_commands(state: ToolAvailability):
	var preview := state.preview
	_sync_timeline(state)
	end_motion_button.visible=motion_visible()
	end_key_button.visible=host.keys.editing() or host.workspace.key_held()
	resume_key_button.visible=host.workspace.key_held()
	done_button.visible=MODE_CATEGORY.get(mode,"") in ["rig","deform"]
	cancel_button.visible=done_button.visible
	exit_scroll.visible = mode == "pen" or host.group_keys.active or done_button.visible or end_motion_button.visible or end_key_button.visible or resume_key_button.visible
	actions_button.disabled=locked or preview or host.picking.roots.is_empty() or mode not in ["pick","marquee","lasso"]
	create_figure.disabled=locked or preview
	var library_reason=host.workspace.library.placement_reason()
	svg_button.disabled=locked or preview or not library_reason.is_empty()
	folder_button.disabled=svg_button.disabled
	host.workspace.layers.edit_new.disabled=locked or preview or state.protected_layer
	var source=host.reimporter.source_for(host.chosen)
	source_button.disabled=locked or preview or state.gesture or not is_instance_valid(source) or host.workspace.layers.protected(source,true)
	source_button.tooltip_text=(L10n.t("Обновить источник · ")+str(source.svg_source.file)) if is_instance_valid(source) else L10n.t("Выберите импортированный рисунок или его папку. Для обычной Texture2D нет исходных кривых.")
	for id in draw_buttons:draw_buttons[id].disabled=locked or preview or state.protected_layer
	targets.select(host.picking.target_kind)
	targets.disabled=locked or mode=="frame" or mode in RIG_MODES or mode in ["warp","weights"]+FX_MODES+KEY_MODES+MOTION_MODES

func _sync_node_controls(node, state: ToolAvailability):
	_sync_choices(paths, node.picker)
	paths.disabled=not state.can_edit or mode!="nodes"
	tangent.select(node.tangents.selected)
	tangent.disabled=paths.disabled
	snap_button.disabled = not state.can_edit or mode not in ["nodes", "pen"]
	sharpen.disabled=paths.disabled or node.selection.is_empty()
	var closed=host.workspace.layers.closed_shape(host.chosen) if state.can_edit else null
	fill_button.disabled=closed==null
	if closed:
		fill_button.tooltip_text=L10n.pair("Убрать заливку выделенной фигуры","Remove fill from selected shape") if closed.fill.a>0 else L10n.pair("Включить заливку выделенной фигуры","Enable fill of selected shape")
	else:fill_button.tooltip_text=L10n.pair("Выберите замкнутую фигуру","Select a closed shape")
	fill_button.accessibility_description=fill_button.tooltip_text
	width_tool.disabled=not state.can_edit
	width_tool.set_pressed_no_signal(mode=="nodes" and host.line_style.canvas_mode)
	next_colors.visible = mode in ["pick", "marquee", "lasso", "frame", "nodes", "pen", "pencil", "rectangle", "ellipse"]
	next_colors.sync(locked or state.preview)

func sync_history():
	if active and is_instance_valid(undo_button):
		scene_history.update(self)
		fit_header()

func _sync_pose_controls(node):
	pen_tools.visible=mode=="pen"
	node_tools.visible=mode=="nodes"
	pose_mode.disabled=paths.disabled or node.drag!=null
	pose_mode.select(node.pose.mode)
	pose_mode.custom_minimum_size.x=(223 if node.pose.mode==node.pose.CORRECTION else 156)*EditorInterface.get_editor_scale()
	var posing=node.in_pose() and node_tools.visible
	for ctrl in rest_controls:ctrl.visible=not posing
	pose_driver.visible=posing
	pose_value.visible=posing
	if posing:
		var a=node.art
		var editor=node.pose
		var path=a.document.shapes[node.active] if node.active>=0 and node.active<a.document.get("shapes",[]).size() else null
		var drivers=editor.drivers(a,path)
		pose_value.tooltip_text=""
		pose_driver.clear()
		for token in drivers:
			pose_driver.add_item(editor.source_name(a,token))
			pose_driver.set_item_metadata(pose_driver.item_count-1,token)
		pose_driver.select(drivers.find(editor.token))
		var src=editor.Param.find_source(a.figure,editor.token) if editor.token!="@manual" else null
		if src is Art.Param.Shared:
			preload("parameter_slider.gd").limits(pose_value,src.domain[0],src.domain[2],src.increment())
			pose_value.suffix=src.unit()
			pose_value.set_value_no_signal(src.value)
		else:
			var limit=180 if src is Bone2D else 100
			if src is Bone2D and editor.mode==editor.CORRECTION and path:
				var ticks=a.parameters[editor.token].tracks[path.svg_id].keys()
				ticks.append(0)
				var low=ticks.min()
				var high=ticks.max()
				var now=editor.value(a,editor.token)
				# Keep a pre-existing out-of-range pose visible until the artist
				# brings it back. Do not silently clamp the actual bone on entry.
				preload("parameter_slider.gd").limits(pose_value,minf(low,now),maxf(high,now),0.1)
				pose_value.tooltip_text=L10n.pair("Ключи этого контура · %s° … %s° от исходного угла","Keys on this path · %s° … %s° from rest")%[low,high]
			else:preload("parameter_slider.gd").limits(pose_value,-limit,limit,1)
			pose_value.suffix="°" if src is Bone2D else "%"
			pose_value.set_value_no_signal(editor.value(a,editor.token))
		pose_driver.disabled=pose_mode.disabled or drivers.is_empty()
		pose_value.editable=not pose_driver.disabled
		pose_driver.visible=not drivers.is_empty()
		pose_value.visible=pose_driver.visible
		paths.disabled=pose_mode.disabled
		tangent.disabled=paths.disabled
	corrections.sync()

func _sync_paint_controls(pen, state: ToolAvailability):
	var drawing: bool = mode in ["nodes", "pen", "pencil", "rectangle", "ellipse"]
	var selection: bool = mode in ["pick", "frame", "marquee", "lasso"]
	var show_style: bool = color_tools.active == "bucket" or drawing or (selection and (host.chosen is Art or host.picking.roots.size() > 1))
	var editing: bool = not (host.nodes.in_pose() and node_tools.visible) and not locked
	style_slot.visible = editing and show_style
	strip.visible = true
	if style_slot.visible or strip.visible:
		pen.style_sync()
	strip.sync()
	if not pen_tools.visible:
		return
	_sync_choices(pen_paths, pen.list)
	pen_paths.disabled = not state.can_edit
	pen_close.disabled = not state.can_edit or pen.close_btn.disabled
	pen_new.disabled = not state.can_edit
	pen_finish.disabled = not state.can_edit or not pen._shape()
	pen_hint.text = pen.hint.text
	pen_hint.tooltip_text = pen_hint.text

func _status_text(state: ToolAvailability) -> String:
	if state.linked:
		return L10n.t("Связанный экземпляр · откройте оригинал или сделайте независимым (ПКМ / Библиотека)")
	if locked:
		if host.motors.is_visible_in_tree():
			return L10n.pair("Выйдите из просмотра моторчиков, чтобы изменить рисунок.", "Exit motor preview to edit the artwork.")
		if motion_visible():
			return L10n.pair("Стоп оставляет клип открытым. Выйти — к рисунку.", "Stop keeps the clip open. Exit to edit artwork.")
		if host.group_keys.active:
			return L10n.t("Групповой ключ: запишите или отмените черновик; затем Завершить.")
		if host.keys.editing():
			return L10n.t("Ключ формы: правьте ненулевую позу; В основу завершает режим.")
		return L10n.t("Ключ удержан или открыт предпросмотр. Здесь только просмотр.")
	if state.preview:
		return L10n.pair("FK · примените или сбросьте позу. При смене экрана, сцены или сохранении поза сбрасывается.", "FK · Apply or Reset before switching tools. Changing screen, scene or saving resets the preview.")
	return L10n.pair("Масштаб · колесо    Панорама · Пробел + ЛКМ или СКМ", "Zoom · wheel    Pan · Space + drag or MMB")

func _sync_feedback(state: ToolAvailability):
	if mode == "nodes":
		var title = str(host.chosen.name) + " · " if is_instance_valid(host.chosen) else ""
		info.text = title + host.nodes.info.text
	else:
		info.text = L10n.t("%d объектов · колесо масштаб · СКМ панорама") % host.picking.roots.size()
	notice.text = _status_text(state)
	notice.tooltip_text = notice.text
	if state.linked:
		create_figure.disabled = true
		for id in draw_buttons:
			draw_buttons[id].disabled = true
	draw_buttons.erase_path.disabled = state.linked or locked or state.preview or state.gesture or host.workspace.layers.erase_reason() != ""
	if host.chosen is Art and (host.chosen.symbol != null or host.chosen.has_meta("atelier_image")):
		draw_buttons.pencil.disabled = true
	color_tools.sync(self, state.preview, locked)
	for id in commands:
		var b=commands[id]
		var why=unavailable(id)
		b.tooltip_text=b.accessibility_name+("\n"+why if why!="" else "")
		if id=="erase_path" and not b.disabled:
			b.tooltip_text+=" · "+host.workspace.layers.erase_target().svg_id
	rig_hint.tooltip_text=rig_hint.text

func _sync_rig_coordinates(rig):
	rig_x.set_value_no_signal(rig.coordinate_x.value)
	rig_y.set_value_no_signal(rig.coordinate_y.value)
	rig_angle.set_value_no_signal(rig.angle.value)

func refresh_rig(rig, rigged, state: ToolAvailability = null):
	var enabled=mode in RIG_MODES and rigged
	rig_tools.visible=enabled
	rig_hint.visible=enabled
	node_tools.visible=not enabled
	if not enabled:return
	var numeric_mode=mode in ["joint","pose"]
	var binding=mode=="bind"
	rig_branch.visible=mode=="chain"
	var rig_locked = state.rig_locked if state else host.workspace.layers.protected(rig.root, true)
	_sync_choices(rig_branch, rig.branch_choice, true)
	rig_branch.disabled = locked or rig_locked
	rig_bones.visible=numeric_mode
	rig_layers.visible=binding
	rig_x.visible=mode=="joint"
	rig_y.visible=rig_x.visible
	rig_angle.visible=mode=="pose"
	rig_numeric.visible=numeric_mode
	rig_unlink.visible=binding
	rig_delete.visible=mode=="joint"
	rig_delete.disabled=locked or not is_instance_valid(rig.numeric_bone) or rig.moving!=null
	rig_apply.visible=mode=="pose"
	rig_reset.visible=mode=="pose"
	rig_numeric.text=L10n.t("Задать конец · rest") if mode=="joint" else L10n.t("Предпросмотр угла FK")
	_sync_choices(rig_bones, rig.bone_choice)
	var multi = rig.uses_multi_binding()
	if binding and multi:
		if rig_layers.item_count != 1 or rig_layers.get_item_text(0) != rig.binding_caption:
			rig_layers.clear()
			rig_layers.add_item(rig.binding_caption)
	else:
		_sync_choices(rig_layers, rig.layer, true)
	_sync_rig_coordinates(rig)
	var numeric_allowed=not locked and not rig.numeric_apply.disabled
	rig_bones.disabled=not numeric_allowed
	rig_x.editable=numeric_allowed
	rig_y.editable=numeric_allowed
	rig_angle.editable=numeric_allowed
	rig_numeric.disabled=not numeric_allowed
	rig_layers.disabled = locked or rig_layers.item_count == 0 or multi
	rig_unlink.disabled=locked or rig.unlink.disabled
	if binding and not multi:
		var members=rig.binding_nodes()
		if members.is_empty() or host.workspace.layers.protected(members[0],true):rig_unlink.disabled=true
	rig_apply.disabled=locked or not rig.has_preview() or rig.moving!=null or rig_locked
	rig_reset.disabled=not rig.has_preview()
	rig_hint.text=rig.hint.text if mode!="pose" else L10n.t("FK · тяните середину кости или задайте угол относительно rest. Применить FK — одна запись Undo; Сброс — без записи.")

func preview_blocked_for_magnet():
	return not host.workspace.layers.pose_lock_reason().is_empty() or host.rig.has_preview()

# Canvas owns navigation and supplies coordinates in the tool's press view.
# The first active owner decides whether the event is consumed. In particular
# native shortcuts must survive a tool that has nothing to do with that key.
func route(event: InputEvent) -> bool:
	if not active or not is_instance_valid(current_scene):
		return false
	if strip.input(event) or _route_sampling(event):
		return true

	var key_down: bool = event is InputEventKey and event.pressed and not event.echo
	if key_down and event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		return transient_history() and history(event.keycode == KEY_Y or event.shift_pressed)
	if host.group_keys.active or host.keys.editing():
		var editor = host.group_keys if host.group_keys.active else host.keys
		return _sync_after_input(editor.input(event))
	if motion_visible():
		return _route_motion(event, key_down)
	if locked:
		return false
	if key_down and _tool_shortcut(event):
		return true

	var motion := event is InputEventMouseMotion
	if motion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT and _cancel_lost_press():
		refresh()
		return true
	if mode in KEY_MODES:
		return false
	if mode in FX_MODES or mode in ["warp", "weights"]:
		return _route_deformation(event, motion)
	if host.workspace.layers.primitive_mode != "":
		return _sync_after_input(host.workspace.layers.primitive_input(event), not motion)
	if mode == "pen" and host.pen.enabled.button_pressed:
		return _sync_after_input(host.pen._forward_canvas_gui_input(event), not motion)
	if mode in RIG_MODES and host.rig.mode.selected > 0:
		return _route_rig(event, motion)
	if mode == "nodes" and host.nodes.toggle.button_pressed:
		return _route_nodes(event, motion)
	if mode != "frame" and host.workspace.layers.canvas_input(event):
		refresh()
		return true
	if not host.picking.handle(event):
		return false
	# Selection traces can repaint their own overlay without touching Art.
	if not canvas.redraw_area_trace(event):
		refresh()
	return true

func _sync_after_input(consumed: bool, update_panels := true) -> bool:
	if consumed and update_panels:
		refresh()
	return consumed

func _route_sampling(event: InputEvent) -> bool:
	var desk = host.workspace.desk
	var escape: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
	if escape and desk.pin_layout.moving != "":
		desk.pin_layout.cancel()
		return true
	if escape and not desk.pairs.drag.is_empty():
		desk.pairs.cancel()
		return true
	if not motion_visible() and is_instance_valid(desk.xy_preview):
		if escape:
			desk.stop_xy()
			return true
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			desk.stop_xy()
	return reference.sample_input(event) or color_tools.input(self, event)

func _route_motion(event: InputEvent, key_down: bool) -> bool:
	if key_down and event.keycode == KEY_ESCAPE:
		leave_motion()
		return true
	var pad = host.clips.pad
	if pad.drag != "" and event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pad.drag = ""
		pad.selected = -1
		refresh()
		return true
	return _sync_after_input(pad.input(event))

func _tool_shortcut(event: InputEventKey) -> bool:
	if canvas.has_focus() and not gesture_active():
		if mode in ["pick", "marquee", "lasso"] and host.workspace.layers.group_shortcut(event):
			refresh()
			return true
		# Alt+N belongs to Godot's Animation dock.
		if event.get_modifiers_mask() == 0 and (event.keycode == KEY_N or event.physical_keycode == KEY_N):
			choose("nodes")
			return true
	if not event.alt_pressed or event.is_command_or_control_pressed() or event.shift_pressed:
		return false
	if ALT_TOOLS.has(event.keycode):
		invoke(ALT_TOOLS[event.keycode])
		return true
	if event.keycode == KEY_M and mode in ["nodes", "pen"] and not preview_blocked_for_magnet():
		host.snap.magnet.button_pressed = not host.snap.magnet.button_pressed
	elif event.keycode == KEY_UP:
		host.picking.parent_choice()
	else:
		return false
	refresh()
	return true

func _cancel_lost_press() -> bool:
	# Other editors (e.g. Warp and brush weights) also run outside Edit and
	# already own their lost-release checks. Only unwind the current tool.
	if host.workspace.layers.primitive_drag:
		host.workspace.layers.cancel_primitive()
	elif mode == "pen" and host.pen.draft:
		host.pen._cancel()
	elif mode in RIG_MODES and host.rig.moving != null:
		host.rig.cancel(false)
		host.rig.refresh_numeric()
	elif mode == "nodes" and host.nodes.drag != null:
		host.nodes.cancel_drag()
	else:
		return false
	return true

func _route_deformation(event: InputEvent, motion: bool) -> bool:
	# Block fallthrough to selection when the current panel is unavailable.
	var tool
	var update_panels := not motion
	match mode:
		"warp":
			tool = host.warp_tool
			if not tool.active:
				return false
		"fx", "patch":
			tool = host.influences if mode == "fx" else host.patch_tool
			if not tool.panel.is_visible_in_tree() or not tool.editing():
				return false
		"joins", "surface":
			tool = host.joins if mode == "joins" else host.surface
			if not tool.is_visible_in_tree():
				return false
			update_panels = update_panels or mode == "surface"
		"weights":
			tool = host.weights
			if not tool.panel.is_visible_in_tree() or not tool.editing():
				return false
			update_panels = update_panels or not tool.cage_pose.button.button_pressed
		_:
			return false
	return _sync_after_input(tool.input(event), update_panels)

func _route_rig(event: InputEvent, motion: bool) -> bool:
	var rig = host.rig
	if not rig.input(event):
		return false
	if not motion:
		refresh()
	elif rig.moving != null:
		rig.refresh_numeric_values()
		_sync_rig_coordinates(rig)
	return true

func _route_nodes(event: InputEvent, motion: bool) -> bool:
	if host.line_style.input(event):
		return true
	if not host.line_style.canvas_mode and host.nodes._forward_canvas_gui_input(event):
		if not motion:
			refresh()
		return true
	return _sync_after_input(host.picking.passive(event, true))
