@tool
extends RefCounted

const Art=preload("../runtime/art.gd")
const Library=preload("library.gd")
var host
var library=Library.new()
var desk=preload("design.gd").new()
var layers=preload("artist_layers.gd").new()
var side=ScrollContainer.new()
var tools=VBoxContainer.new()
var pages=TabContainer.new()
var bottom=VBoxContainer.new()
var enabled=Button.new()
var buttons={}
var scale=1.0
# A suspended key bookmark, not a document or a runtime override.
var key_context={}
var returning=false
var return_button:Button
var leave_button:Button
var key_notice=""
var native_selection=false
var target_choice=OptionButton.new()
var draw_quick=preload("drawing_quick.gd").new()

func icon(key):
	var base=EditorInterface.get_base_control()
	return base.get_theme_icon(key,"EditorIcons") if base.has_theme_icon(key,"EditorIcons") else base.get_theme_icon("Edit","EditorIcons")

func setup(plugin):
	host=plugin
	scale=EditorInterface.get_editor_scale()
	enabled.text="Atelier"
	enabled.icon=icon("Curve2D")
	enabled.toggle_mode=true
	enabled.button_pressed=true
	host.menu.add_child(enabled)
	enabled.toggled.connect(toggle)
	var create=MenuButton.new()
	create.text="Создать"
	create.icon=icon("Add")
	host.menu.add_child(create)
	var popup=create.get_popup()
	for s in ["Группа со скелетом","Папка","Рисунок","Импорт SVG…"]:popup.add_item(s)
	popup.add_separator()
	popup.add_item("Обновить SVG…")
	popup.index_pressed.connect(func(i):run(["group","folder","new","svg","","import"][i]))
	var lib=host.button("Библиотека",func():
		enabled.button_pressed=true
		library.dock.make_visible())
	lib.icon=icon("FileSystem")
	desk.toolbar(plugin)
	layers.toolbar(plugin)
	return_button=host.button("↶ К ключу",resume_key)
	return_button.tooltip_text="Вернуться к запомненному рисунку, контуру и координате 1D"
	return_button.hide()
	leave_button=host.button("В основу",release_key)
	leave_button.tooltip_text="Закончить режим ключа; основа не изменяется"
	leave_button.hide()
	host.move_tool=Button.new()
	host.move_tool.toggle_mode=true
	host.menu.add_child(host.move_tool)
	host.move_tool.hide()
	host.reset_button=host.button("В центр",func():host.frame.reset(host,host.subject))
	host.reset_button.hide()
	host.label.clip_text=true
	host.label.custom_minimum_size.x=125*scale
	host.menu.add_child(host.label)
	target_choice.fit_to_longest_item=false
	target_choice.custom_minimum_size.x=96*scale
	for title in ["Рисунок","Кривая","Заливка","Штрих","Папка"]:target_choice.add_item(title)
	target_choice.tooltip_text="Цель выбора Atelier. Кривая / заливка / штрих выбирают путь в рисунке, а не новый Node. Alt+↑ — родитель."
	target_choice.item_selected.connect(func(i):
		if host.group_keys.active:return
		host.picking.target_kind=i
		run("pick"))
	host.menu.add_child(target_choice)
	host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_SIDE_LEFT,side)
	side.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	side.custom_minimum_size.x=48*scale
	side.add_child(tools)
	tool("select","ToolSelect","Выбор Godot (нативные узлы, не векторная геометрия)")
	tool("pick","ToolSelect","Выбор Atelier (Alt+V) · ЛКМ рисунок · Shift добавить/снять · Ctrl убрать · Alt папка · двойной щелчок — узлы · Alt+двойной — группа · тяга выделения от 5 px")
	tool("lasso","Curve2D","Лассо (Alt+L) · обведите рисунки · Shift добавить · Ctrl убрать")
	buttons.pick.icon=selection_icon('M10 19H3V3H19V10 M10 10L21 14L16 16L14 21Z')
	buttons.lasso.icon=selection_icon('M7 16C-2 12 4 3 13 3C25 3 24 16 11 16C4 16 4 12 8 12C13 12 15 21 6 21')
	tool("frame","ToolMove","Рамка (Alt+G) · перенос, поворот, масштаб, опора · Alt+V вернуться к выбору")
	tool("warp","Grid","Warp · общая решётка выделения")
	buttons.warp.icon=selection_icon('M3 3H21V21H3Z M12 3L15 10L12 21 M3 12L15 10L21 12')
	tools.add_child(HSeparator.new())
	tool("new","Add","Новый рисунок")
	tool("pen","Edit","Перо · рисовать в выбранном слое")
	tool("nodes","Curve2D","Узлы контура (Alt+N) · можно щёлкнуть по другому рисунку")
	tools.add_child(HSeparator.new())
	tool("chain","Bone2D","Создать цепочку костей")
	tool("joint","Skeleton2D","Суставы и концы · тяните круглую ручку, включая конец последней кости")
	tool("bind","LinkButton","Привязать рисунок")
	tool("pose","ToolRotate","Изменить позу")
	tool("bones","GuiVisibilityVisible","Показать или скрыть кости")
	tools.add_child(HSeparator.new())
	tool("weights","MeshInstance2D","Сетка и веса")
	tool("fx","Curve","Влияния · швы и температура")
	tool("patch","CanvasModulate","Автопатч")
	tool("keys","Animation","Дорожки и ключи")
	tool("document","File","Документ · перенос и проверка связей")
	pages.use_hidden_tabs_for_min_size=false
	pages.tabs_visible=false
	pages.size_flags_vertical=Control.SIZE_EXPAND_FILL
	desk.navigation(bottom)
	bottom.add_child(pages)
	host.add_control_to_bottom_panel(bottom,"Atelier")
	pages.tab_changed.connect(func(_i):
		if pages.is_visible_in_tree() and host.pen.panel!=pages.get_current_tab_control():host.stop_drawing()
		if is_instance_valid(host.rig) and host.rig.mode.item_count:refresh.call_deferred())
	library.setup(host,self)

func selection_icon(path):
	var image=Image.new()
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24"><path d="%s" stroke="#52c2aa" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>'%path
	image.load_svg_from_string(svg,scale)
	return ImageTexture.create_from_image(image)

func ready():
	desk.setup()
	layers.setup()
	for toggle_button in [host.nodes.toggle,host.pen.enabled,host.keys.edit,host.weights.paint,host.patch_tool.brush,host.influences.edit]:
		toggle_button.toggled.connect(func(_on):refresh.call_deferred())
	host.rig.mode.item_selected.connect(func(_i):refresh.call_deferred())
	for b in [host.influences.heat.button,host.surface.brush,host.weights.points.button]:
		b.toggled.connect(func(_on):refresh.call_deferred())
	host.nodes.picker.item_selected.connect(func(_i):
		layers.schedule()
		host.pen.style_sync())
	draw_quick.setup(host)
	pages.visibility_changed.connect(func():
		if pages.is_visible_in_tree():
			if host.picking.mode!="":host.picking.clear()
			if not enabled.button_pressed:enabled.button_pressed=true
		elif pages.get_current_tab_control()!=host.pen.panel:host.stop_drawing()
		refresh.call_deferred())

func tool(id,key,caption):
	var b=Button.new()
	b.icon=icon(key)
	b.tooltip_text=caption
	b.custom_minimum_size=Vector2(34,30)*scale
	b.focus_mode=Control.FOCUS_NONE
	b.flat=true
	b.toggle_mode=true
	b.pressed.connect(run.bind(id))
	tools.add_child(b)
	buttons[id]=b

func add_page(panel,title):
	panel.name=title
	pages.add_child(panel)

func show_page(panel):
	if not enabled.button_pressed:enabled.button_pressed=true
	var was_drawing=pages.is_visible_in_tree() and pages.get_current_tab_control()==host.pen.panel
	pages.current_tab=panel.get_index()
	# Drawing modes are canvas-first. Only an explicit Details click opens
	# the full pen panel; preserve it when switching Pen ↔ Nodes on that page.
	if panel==host.pen.panel:
		if pages.is_visible_in_tree() and not was_drawing:host.hide_bottom_panel()
	else:host.make_bottom_panel_item_visible(bottom)
	refresh()

func toggle_drawing_details():
	if not host.pen.enabled.button_pressed and not host.nodes.toggle.button_pressed:return
	if pages.is_visible_in_tree() and pages.get_current_tab_control()==host.pen.panel:host.hide_bottom_panel()
	else:
		pages.current_tab=host.pen.panel.get_index()
		host.make_bottom_panel_item_visible(bottom)
	refresh()

func key_held():
	return not key_context.is_empty()

func capture_key():
	if returning or key_held():return
	var k=host.keys
	if not k.edit.button_pressed or not k.bound():return
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene.is_ancestor_of(k.art):return
	k.finish_scrub()
	key_context={"scene":EditorInterface.get_edited_scene_root(),"figure":k.art.figure,
		"art":k.art,"shape":k.shape.svg_id,"count":k.shape.curve.point_count,
		"token":k.id,"coordinate":k.current(),"auto":k.auto.button_pressed}
	k.cancel()
	key_notice=""

func validate_key(scene,figure=null):
	if returning or not key_held():return
	var a=key_context.art
	if not is_instance_valid(a) or not a.is_inside_tree() or scene!=key_context.scene or (figure!=null and figure!=key_context.figure):
		clear_key("Режим ключа закрыт: сменился рисунок/фигура/сцена.")
		return
	if not a.parameters.has(key_context.token) or not a.document.get("shapes",[]).any(func(s):return s.svg_id==key_context.shape and s.curve and s.curve.point_count==key_context.count):
		clear_key("Режим ключа закрыт: исходная дорожка или топология изменились.")

func clear_key(message=""):
	key_context={}
	key_notice=message
	if is_instance_valid(return_button):
		return_button.hide()
		leave_button.hide()
	if not message.is_empty() and layers.alive:
		layers.status.text=message
	if layers.alive:layers.schedule()
	desk.schedule()

func release_key():
	host.keys.stop()
	clear_key()
	refresh()

func resume_key():
	if returning or not key_held():return
	validate_key(EditorInterface.get_edited_scene_root())
	if not key_held():return
	var entry=key_context.duplicate()
	returning=true
	stop()
	host.focus(entry.art)
	show_page(host.keys.panel)
	var k=host.keys
	k.sync()
	var found=false
	for i in k.source.item_count:
		var token=k.list[i].get_meta(Art.Param.ID,"") if i<k.list.size() else Art.Param.MANUAL
		if token!=entry.token:continue
		k.source.select(i)
		for j in k.track.item_count:
			if k.track.get_item_metadata(j).svg_id!=entry.shape:continue
			k.track.select(j)
			k.choose()
			found=k.bound() and k.id==entry.token and k.shape.svg_id==entry.shape
			break
		break
	if found:
		k.auto.button_pressed=entry.auto
		if not is_equal_approx(k.current(),entry.coordinate):k.set_angle(entry.coordinate)
		k.edit.button_pressed=true
	returning=false
	clear_key("" if found else "Не удалось восстановить ключ: проверьте дорожку.")
	refresh()

func key_description():
	if not key_held():return ""
	var k=key_context
	if not is_instance_valid(k.art):return "Исходный рисунок недоступен."
	return "Ключ приостановлен · %s / %s · %s · %s%s\nПоложение не является отдельным несохраняемым предпросмотром." % [k.art.name,k.shape,k.art.parameters.get(k.token,{}).get("title",k.token),str(k.coordinate),"%" if k.token==Art.Param.MANUAL else "°"]

func stop():
	if host.group_keys.active:host.group_keys.stop("Групповая правка прервана; незаписанный черновик отменён.")
	host.snap.clear()
	layers.cancel_primitive()
	host.warp_tool.stop()
	host.picking.clear()
	host.influences.stop()
	host.patch_tool.stop()
	host.keys.stop()
	host.weights.stop()
	host.stop_move()
	host.stop_drawing()
	host.rig.select(host.rig.OFF)
	host.update_overlays()

func run(id):
	if host.group_keys.active:
		if id=="group_keys":host.group_keys.open()
		else:layers.status.text=host.group_keys.lock_reason()
		return
	if id=="group_keys" and (key_held() or host.keys.editing()):
		layers.status.text="Сначала завершите индивидуальную правку ключа."
		return
	if id=="keys" and key_held() and not returning:
		resume_key()
		return
	if id=="fx" and (host.keys.editing() or key_held()):
		capture_key()
		stop()
		if pages.is_visible_in_tree():host.hide_bottom_panel()
		layers.show()
		layers.inspect_key()
		refresh()
		return
	if not layers.guard(id):return
	if id=="weights" and not host.weights.prepare_selection():return
	if id in ["pick","select","lasso"]:
		capture_key()
		if key_held() and id=="select":id="pick"
	if not EditorInterface.get_edited_scene_root() is Node2D:return
	enabled.button_pressed=true
	native_selection=id=="select"
	stop()
	match id:
		"select":
			host.picking.outside()
			if pages.is_visible_in_tree():host.hide_bottom_panel()
		"pick","lasso":
			host.picking.mode=id
			if pages.is_visible_in_tree():host.hide_bottom_panel()
			if id=="pick" and EditorInterface.get_selection().get_selected_nodes().is_empty():host.bootstrap_scene_selection.call_deferred(EditorInterface.get_edited_scene_root())
		"group":host.new_group()
		"folder":host.new_folder()
		"warp":host.warp_tool.open()
		"svg":host.choose()
		"new":host.draw_new()
		"frame":
			if host.picking.roots.size()>1:host.picking.mode="pick"
			else:
				host.move_tool.button_pressed=true
				host.moving()
		"nodes","pen":
			show_page(host.pen.panel)
			if id=="nodes":host.nodes.toggle.button_pressed=true
			else:host.pen.enabled.button_pressed=true
		"bones":host.toggle_gizmos()
		"chain","joint","bind","pose":host.rig.select(["select","chain","joint","bind","pose"].find(id))
		"weights":show_page(host.weights.panel)
		"fx":show_page(host.influences.panel)
		"joins":show_page(host.joins)
		"surface":show_page(host.surface)
		"patch":show_page(host.patch_tool.panel)
		"keys":show_page(host.keys.panel)
		"group_keys":host.group_keys.open()
		"clips":show_page(host.clips)
		"motors":show_page(host.motors)
		"import":
			show_page(host.reimporter.panel)
			host.reimporter.refresh()
		"document":show_page(host.tree_tools.panel)
	refresh()

func toggle(on):
	desk.enabled_changed(on)
	layers.enabled_changed(on)
	for c in host.menu.get_children():
		if c is MenuButton or c==host.label:c.visible=on
	if not on:
		clear_key()
		host.picking.outside()
		stop()
		if pages.is_visible_in_tree():host.hide_bottom_panel()
		library.dock.close()
	else:library.dock.make_visible()
	refresh()

func refresh():
	if not is_instance_valid(side) or side.is_queued_for_deletion():return
	host.nodes.watch_history(EditorInterface.get_edited_scene_root())
	host.nodes.sync_document()
	side.visible=enabled.button_pressed and host.menu.visible
	target_choice.visible=side.visible
	target_choice.disabled=host.group_keys.active
	target_choice.select(host.picking.target_kind)
	return_button.visible=side.visible and key_held()
	leave_button.visible=side.visible and (key_held() or host.keys.editing())
	var rigged=is_instance_valid(host.rig.root)
	host.rig.bar.visible=side.visible and rigged and host.rig.mode.selected>0
	for id in ["chain","joint","bind","pose","bones","frame","weights","fx","patch","keys","document"]:
		buttons[id].disabled=not rigged
	if host.picking.roots.size()>1:buttons.frame.disabled=false
	if host.weights.selection_owner()!=null:buttons.weights.disabled=false
	buttons.warp.disabled=host.picking.roots.is_empty()
	for id in ["pen","nodes"]:buttons[id].disabled=not host.chosen is Art or layers.protected(host.chosen)
	host.pen.hint.visible=not host.nodes.toggle.button_pressed
	var current=["select","chain","joint","bind","pose"][maxi(0,host.rig.mode.selected)]
	if current=="select" and not native_selection:current="pick"
	if host.warp_tool.active:current="warp"
	elif host.picking.mode!="":current=host.picking.mode
	elif host.move_tool.button_pressed:current="frame"
	elif host.nodes.toggle.button_pressed:current="nodes"
	elif host.pen.enabled.button_pressed:current="pen"
	elif pages.is_visible_in_tree() and current in ["select","pick"]:
		current={"Веса":"weights","Влияния":"fx","Автопатч":"patch","Ключи":"keys","Документ":"document"}.get(pages.get_current_tab_control().name,"select")
	for id in buttons:
		buttons[id].set_pressed_no_signal(current==id)
		buttons[id].flat=current!=id
	library.sync()
	host.pen.style_sync()
	host.brush_quick.refresh()
	draw_quick.refresh()
	desk.schedule()
	layers.schedule()
	host.effect_context.schedule()

func close():
	draw_quick.close()
	layers.close()
	desk.close()
	library.close()
	host.remove_control_from_bottom_panel(bottom)
	bottom.queue_free()
	host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_SIDE_LEFT,side)
	side.queue_free()

