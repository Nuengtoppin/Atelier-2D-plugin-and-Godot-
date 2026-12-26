@tool
extends RefCounted
const L10n = preload("localization.gd")

# Canvas-first context bar. The full panel remains accessible; all operations
# use the same canonical Pen / Nodes tools, not a second editing state.
var host
var row=HFlowContainer.new()
var title=Label.new()
var path=OptionButton.new()
var new_path=Button.new()
var finish=Button.new()
var close_path=Button.new()
var tangents=OptionButton.new()
var remove=Button.new()
var sharp=Button.new()
var details=Button.new()
var hint=Label.new()
var alive=false
var path_source:OptionButton
var signature=[]

func setup(plugin):
	host=plugin
	var scale=EditorInterface.get_editor_scale()
	row.add_theme_constant_override("h_separation",5)
	row.add_theme_constant_override("v_separation",2)
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for c in [title,path,new_path,finish,close_path,tangents,remove,sharp,details,hint]:row.add_child(c)
	title.clip_text=true
	title.custom_minimum_size.x=96*scale
	title.tooltip_text=L10n.t("Действующий инструмент и вид выбранного пути")
	path.allow_reselect=true
	path.fit_to_longest_item=false
	path.custom_minimum_size.x=130*scale
	path.tooltip_text=L10n.t("Путь внутри выбранного рисунка")
	path.item_selected.connect(select_path)
	new_path.text=L10n.t("+ Путь")
	new_path.tooltip_text=L10n.t("Начать ещё одну кривую в этом же рисунке")
	new_path.pressed.connect(func():host.pen._new())
	finish.text=L10n.t("Готово")
	finish.tooltip_text=L10n.t("Enter — закончить линию или замкнуть форму")
	finish.pressed.connect(func():host.pen._finish())
	close_path.text=L10n.t("Замкнуть")
	close_path.tooltip_text=L10n.t("Соединить первую и последнюю точки")
	close_path.pressed.connect(func():host.pen._close())
	for i in host.nodes.tangents.item_count:tangents.add_item(host.nodes.tangents.get_item_text(i))
	tangents.tooltip_text=L10n.t("Правило движения ручек Безье")
	tangents.allow_reselect=true
	tangents.item_selected.connect(func(i):host.nodes.set_node_mode(i))
	remove.text=L10n.t("− Узел")
	remove.tooltip_text=L10n.t("Удалить выбранный опорный узел. Ctrl+Z отменяет.")
	remove.pressed.connect(func():host.nodes.erase_node())
	sharp.text=L10n.pair("Угол", "Corner")
	sharp.tooltip_text=L10n.t("Убрать две касательные в выбранном опорном узле")
	sharp.pressed.connect(func():host.nodes.sharpen())
	details.text=L10n.t("Подробнее")
	details.tooltip_text=L10n.t("Развернуть или свернуть полную панель пера и узлов")
	details.pressed.connect(host.workspace.toggle_drawing_details)
	for b in [new_path,finish,close_path,remove,sharp,details]:b.focus_mode=Control.FOCUS_NONE
	hint.clip_text=true
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.mouse_filter=Control.MOUSE_FILTER_PASS
	hint.custom_minimum_size.x=104*scale
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,row)
	alive=true
	row.hide()

func select_path(i):
	if not is_instance_valid(path_source) or i<0 or i>=path_source.item_count:return
	path_source.select(i)
	path_source.item_selected.emit(i)
	refresh()

func sync_path(source):
	if not is_instance_valid(source):return
	var items=[]
	for i in source.item_count:items.append([source.get_item_text(i),source.is_item_disabled(i)])
	if source!=path_source or signature!=items:
		path_source=source
		signature=items
		path.clear()
		for item in items:
			path.add_item(item[0])
			path.set_item_disabled(path.item_count-1,item[1])
	if source.selected>=0:path.select(source.selected)
	else:path.select(-1)
	path.disabled=source.disabled or source.item_count==0

func refresh():
	if not alive:return
	var pen=host.pen
	var nodes=host.nodes
	var w=host.workspace
	var editing_pen=pen.enabled.button_pressed and is_instance_valid(pen.target)
	var editing_nodes=nodes.toggle.button_pressed and is_instance_valid(nodes.art)
	var owner=nodes.art if editing_nodes else pen.target
	row.visible=w.enabled.button_pressed and host.menu.visible and not w.native_selection and not w.layers.protected(owner) and w.layers.pose_lock_reason().is_empty() and (editing_pen or editing_nodes)
	if not row.visible:return
	var expanded=w.pages.is_visible_in_tree() and w.pages.get_current_tab_control()==pen.panel
	var compact=not expanded
	var creation={"line":L10n.t("Линия"),"outline":L10n.t("Контур"),"form":L10n.t("Форма")}.get(pen.creation_kind,L10n.t("Перо"))
	title.text=L10n.t("Узлы") if editing_nodes else creation
	title.tooltip_text=title.text+" · "+str(owner.name)
	details.text=L10n.t("Свернуть") if expanded else L10n.t("Подробнее")
	path.visible=compact
	for c in [new_path,finish,close_path]:c.visible=compact and editing_pen
	for c in [tangents,remove,sharp]:c.visible=compact and editing_nodes
	hint.visible=compact
	if editing_nodes:
		sync_path(nodes.picker)
		tangents.select(nodes.tangents.selected)
		var anchor=not nodes.selection.is_empty() and nodes.selection[1]==nodes.Part.ANCHOR
		remove.disabled=not anchor
		sharp.disabled=not anchor
		hint.text=L10n.pair("Тяните узел или сегмент · ПКМ — операции","Drag node or segment · Right-click for actions")
		hint.tooltip_text=nodes.info.text+"\n"+nodes.info.tooltip_text
	elif editing_pen:
		sync_path(pen.list)
		# During a typed new layer, +Путь would split the unfinished contour.
		new_path.disabled=pen.creation_kind!=""
		close_path.disabled=pen.close_btn.disabled
		finish.disabled=pen._shape()==null
		hint.text=L10n.t("ЛКМ · Enter · Esc")
		hint.tooltip_text=pen.hint.text

func close():
	alive=false
	if is_instance_valid(row):
		host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,row)
		row.queue_free()
