@tool
extends RefCounted
const L10n = preload("localization.gd")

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
var bottom_view=ScrollContainer.new()
var enabled=Button.new()
var buttons={}
var scale=1.0
# Store the active tab per dock group. Godot owns placement, splitters,
# floating windows and closed docks, including in named editor layouts.
var edit_tabs={}
var native_tabs={}
var initial_tabs={}
# A suspended key bookmark, not a document or a runtime override.
var key_context={}
var returning=false
var return_button:Button
var leave_button:Button
var key_notice=""
var native_selection=false
var target_choice=OptionButton.new()
var selection_actions:Button
var draw_quick=preload("drawing_quick.gd").new()

func icon(key):
	var base=EditorInterface.get_base_control()
	return base.get_theme_icon(key,"EditorIcons") if base.has_theme_icon(key,"EditorIcons") else base.get_theme_icon("Edit","EditorIcons")

# Godot's dock tab container reserves minimum size even for inactive tabs.
# Give the plugin-owned content a scroll viewport instead of propagating its
# complete (possibly stale wrapped-label) minimum height to the editor shell.
func wrap_dock(dock:EditorDock,content:Control):
	var scroll=ScrollContainer.new()
	scroll.name="AtelierDockScroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=80*scale
	scroll.follow_focus=true
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	dock.add_child(scroll)
	scroll.add_child(content)
	return scroll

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
	create.text=L10n.t("Создать")
	create.icon=icon("Add")
	host.menu.add_child(create)
	var popup=create.get_popup()
	for s in [L10n.t("Группа со скелетом"),L10n.t("Папка"),L10n.t("Рисунок"),L10n.t("Импорт SVG…")]:popup.add_item(s)
	popup.add_separator()
	popup.add_item(L10n.t("Обновить SVG…"))
	popup.index_pressed.connect(func(i):run(["group","folder","new","svg","","import"][i]))
	var lib=host.button(L10n.t("Библиотека"),func():
		enabled.button_pressed=true
		library.dock.make_visible())
	lib.icon=icon("FileSystem")
	desk.toolbar(plugin)
	layers.toolbar(plugin)
	return_button=host.button(L10n.t("↶ К ключу"),resume_key)
	return_button.tooltip_text=L10n.t("Вернуться к запомненному рисунку, контуру и координате 1D")
	return_button.hide()
	leave_button=host.button(L10n.t("В основу"),release_key)
	leave_button.tooltip_text=L10n.t("Закончить режим ключа; основа не изменяется")
	leave_button.hide()
	host.move_tool=Button.new()
	host.move_tool.toggle_mode=true
	host.menu.add_child(host.move_tool)
	host.move_tool.hide()
	host.reset_button=host.button(L10n.t("В центр"),func():host.frame.reset(host,host.subject))
	host.reset_button.hide()
	host.label.clip_text=true
	host.label.custom_minimum_size.x=125*scale
	host.menu.add_child(host.label)
	target_choice.fit_to_longest_item=false
	target_choice.custom_minimum_size.x=96*scale
	for title in [L10n.t("Рисунок"),L10n.t("Кривая"),L10n.t("Заливка"),L10n.t("Штрих"),L10n.t("Папка")]:target_choice.add_item(title)
	target_choice.tooltip_text=L10n.t("Цель выбора (не инструмент). Кривая / заливка / штрих выбирают путь щелчком; область выбирает содержащие их рисунки. Alt+↑ — родитель.")
	target_choice.item_selected.connect(func(i):
		if host.group_keys.active:return
		host.picking.target_kind=i
		# Change the target without forcing a different selection gesture.
		run(host.picking.mode if host.picking.area_mode() else "pick"))
	host.menu.add_child(target_choice)
	selection_actions=host.button(L10n.t("Действия…"),layers.show_selection_context)
	selection_actions.tooltip_text=L10n.t("Команды текущего выделения: Warp, общая сетка, связи и температура. Не меняет выделение при открытии.")
	host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_SIDE_LEFT,side)
	side.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	side.custom_minimum_size.x=48*scale
	side.add_child(tools)
	tool("select","ToolSelect",L10n.t("Выбор Godot (нативные узлы, не векторная геометрия)"))
	tool("pick","ToolSelect",L10n.t("Выбор Atelier (Alt+V) · ЛКМ рисунок · Shift добавить/снять · Ctrl убрать · Alt папка · двойной щелчок — узлы · Alt+двойной — группа · тяга выделения от 5 px"))
	tool("lasso","Curve2D",L10n.t("Лассо (Alt+L) · обведите рисунки · Shift добавить · Ctrl убрать · остаётся активным"))
	tool("marquee","ToolSelect",L10n.t("Прямоугольник выбора (Alt+R) · обведите рисунки из любой точки · без изменения координат"))
	buttons.pick.icon=selection_icon('M10 19H3V3H19V10 M10 10L21 14L16 16L14 21Z')
	buttons.lasso.icon=selection_icon('M7 16C-2 12 4 3 13 3C25 3 24 16 11 16C4 16 4 12 8 12C13 12 15 21 6 21')
	buttons.marquee.icon=selection_icon('M3 8V3H8 M16 3H21V8 M21 16V21H16 M8 21H3V16 M10 3H14 M21 10V14 M10 21H14 M3 10V14')
	tool("frame","ToolMove",L10n.t("Рамка (Alt+G) · перенос, поворот, масштаб, опора · Alt+V вернуться к выбору"))
	tool("warp","Grid",L10n.t("Warp · общая решётка выделения"))
	buttons.warp.icon=selection_icon('M3 3H21V21H3Z M12 3L15 10L12 21 M3 12L15 10L21 12')
	tools.add_child(HSeparator.new())
	tool("new","Add",L10n.t("Новый рисунок"))
	tool("pen","Edit",L10n.t("Перо · рисовать в выбранном слое"))
	tool("nodes","Curve2D",L10n.t("Узлы контура (Alt+N) · можно щёлкнуть по другому рисунку"))
	tools.add_child(HSeparator.new())
	tool("chain","Bone2D",L10n.t("Создать цепочку костей"))
	tool("joint","Skeleton2D",L10n.t("Суставы и концы · тяните круглую ручку, включая конец последней кости"))
	tool("bind","LinkButton",L10n.t("Привязать рисунок"))
	tool("pose","ToolRotate",L10n.t("Изменить позу"))
	tool("bones","GuiVisibilityVisible",L10n.t("Показать или скрыть кости"))
	tools.add_child(HSeparator.new())
	tool("weights","MeshInstance2D",L10n.t("Сетка и веса"))
	tool("fx","Curve",L10n.t("Влияния · швы и температура"))
	tool("patch","CanvasModulate",L10n.t("Автопатч"))
	tool("keys","Animation",L10n.t("Дорожки и ключи"))
	tool("document","File",L10n.t("Документ · перенос и проверка связей"))
	pages.use_hidden_tabs_for_min_size=false
	pages.tabs_visible=false
	pages.size_flags_vertical=Control.SIZE_EXPAND_FILL
	desk.navigation(bottom)
	bottom.add_child(pages)
	# The native split still owns size/drag. A large timeline/tool page can
	# scroll within this plugin panel instead of consuming the canvas through
	# its minimum height (the same inactive-tab issue as the side docks).
	bottom_view.name="AtelierBottomScroll"
	bottom_view.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	bottom_view.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	bottom_view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bottom_view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	bottom_view.custom_minimum_size.y=100*scale
	bottom_view.follow_focus=true
	bottom.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bottom.size_flags_vertical=Control.SIZE_EXPAND_FILL
	bottom_view.add_child(bottom)
	host.add_control_to_bottom_panel(bottom_view,"Atelier")
	pages.tab_changed.connect(func(_i):
		if pages.is_visible_in_tree() and host.pen.panel!=pages.get_current_tab_control():host.stop_drawing()
		if is_instance_valid(host.rig) and host.rig.mode.item_count:refresh.call_deferred())
	library.setup(host,self)

func current_tabs():
	var result={}
	for dock in [layers.dock,library.dock,desk.dock]:
		var tabs=dock.get_parent()
		if not tabs is TabContainer:continue
		var active=tabs.get_current_tab_control()
		if active is EditorDock:result[str(dock.name)]=str(active.name)
	return result

func switch_tabs(entering,restoring):
	if not enabled.button_pressed:return
	if not restoring:
		if entering:native_tabs=current_tabs()
		else:edit_tabs=current_tabs()
	var selected=edit_tabs if entering else native_tabs
	var restored=[]
	for dock in [layers.dock,library.dock,desk.dock]:
		var tabs=dock.get_parent()
		if not tabs is TabContainer or tabs in restored:continue
		var target=selected.get(str(dock.name),str(dock.name) if entering else "")
		# A moved or closed tab no longer belongs to this group. Never
		# reopen it, steal a floating window's focus or change dock slots.
		for i in tabs.get_tab_count():
			var tab=tabs.get_tab_control(i)
			if tab is EditorDock and str(tab.name)==target and not tabs.is_tab_hidden(i):
				restored.append(tabs)
				if tab!=tabs.get_current_tab_control():tab.make_visible()
				break

func selection_icon(path):
	var image=Image.new()
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24"><path d="%s" stroke="#52c2aa" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>'%path
	image.load_svg_from_string(svg,scale)
	return ImageTexture.create_from_image(image)

func ready():
	desk.setup()
	layers.setup()
	# Also provide a way back for projects last saved in Edit by an
	# older Atelier version, before it stored separate tab selections.
	initial_tabs=current_tabs()
	layers.set_edit_controls(false)
	host.menu.visible=host.legacy_canvas_enabled()
	side.visible=host.legacy_canvas_enabled()
	# Each editor can clear its sibling toggles without emitting a signal.
	# Read the final owner after the clicked control has finished its callback.
	var weights = host.weights
	for button in [host.nodes.toggle, host.pen.enabled, host.keys.edit, host.patch_tool.brush,
			host.influences.edit, host.influences.heat.button, host.surface.brush,
			weights.points.button, weights.paint, weights.cage_pose.button, weights.exact.mode, weights.draft_button]:
		button.toggled.connect(func(_on): refresh.call_deferred())
	host.rig.mode.item_selected.connect(func(_i):refresh.call_deferred())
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
	if host.edit_screen.active and host.edit_screen.toolbar_view.show_page(panel):
		refresh()
		return
	var was_drawing=pages.is_visible_in_tree() and pages.get_current_tab_control()==host.pen.panel
	pages.current_tab=panel.get_index()
	if panel!=host.clips:
		var wanted=225.0 if panel in [host.influences.panel,host.joins,host.patch_tool.panel,host.weights.panel,host.group_keys.panel] else (150.0 if panel==host.warp_tool.panel else 100.0)
		bottom_view.custom_minimum_size.y=minf(host.get_viewport().get_visible_rect().size.y*0.32,wanted*scale)
		bottom_view.scroll_horizontal=0
		bottom_view.scroll_vertical=0
	# Drawing modes are canvas-first. Only an explicit Details click opens
	# the full pen panel; preserve it when switching Pen ↔ Nodes on that page.
	if panel==host.pen.panel:
		if pages.is_visible_in_tree() and not was_drawing:host.hide_bottom_panel()
	else:host.make_bottom_panel_item_visible(bottom_view)
	refresh()

func toggle_drawing_details():
	if not host.pen.enabled.button_pressed and not host.nodes.toggle.button_pressed:return
	if pages.is_visible_in_tree() and pages.get_current_tab_control()==host.pen.panel:host.hide_bottom_panel()
	else:
		pages.current_tab=host.pen.panel.get_index()
		host.make_bottom_panel_item_visible(bottom_view)
	refresh()

func key_held():
	return not key_context.is_empty()

func capture_key():
	if returning or key_held():return
	var k=host.keys
	if not k.edit.button_pressed or not k.bound():return
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene.is_ancestor_of(k.art):return
	if host.edit_screen.active:k.cancel_scrub()
	else:k.finish_scrub()
	key_context={"scene":EditorInterface.get_edited_scene_root(),"figure":k.art.figure,
		"art":k.art,"shape":k.shape.svg_id,"count":k.shape.curve.point_count,
		"token":k.id,"coordinate":k.current(),"auto":k.auto.button_pressed}
	k.cancel()
	key_notice=""

func validate_key(scene,figure=null):
	if returning or not key_held():return
	var a=key_context.art
	if not is_instance_valid(a) or not a.is_inside_tree() or scene!=key_context.scene or (figure!=null and figure!=key_context.figure):
		clear_key(L10n.t("Режим ключа закрыт: сменился рисунок/фигура/сцена."))
		return
	if not a.parameters.has(key_context.token) or not a.document.get("shapes",[]).any(func(s):return s.svg_id==key_context.shape and s.curve and s.curve.point_count==key_context.count):
		clear_key(L10n.t("Режим ключа закрыт: исходная дорожка или топология изменились."))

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
	clear_key("" if found else L10n.t("Не удалось восстановить ключ: проверьте дорожку."))
	refresh()

func key_description():
	if not key_held():return ""
	var k=key_context
	if not is_instance_valid(k.art):return L10n.t("Исходный рисунок недоступен.")
	return L10n.t("Ключ приостановлен · %s / %s · %s · %s%s\nПоложение не является отдельным несохраняемым предпросмотром.") % [k.art.name,k.shape,k.art.parameters.get(k.token,{}).get("title",k.token),str(k.coordinate),"%" if k.token==Art.Param.MANUAL else "°"]

func stop(keep: Control = null):
	if host.edit_screen.active:
		host.edit_screen.toolbar_view.close_pages(keep)
	desk.pairs.cancel()
	desk.stop_xy()
	if host.group_keys.active:host.group_keys.stop(L10n.t("Групповая правка прервана; незаписанный черновик отменён."))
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

# Scope belongs to selection, never to the button that happens to invoke it.
# The shared whole-Art tools cannot silently expand a contour selection.
# Existing Effects cards may explicitly enter their already assigned cage.
func path_scope_reason(id,existing_warp=false)->String:
	if not host.edit_screen.active or not host.picking.path_intent():return ""
	if id == "keys" and not key_held():
		if host.pen.selected_path_count() != 1:
			return L10n.pair("Для ключа формы выберите один контур.", "Select one path for a shape key.")
		if not host.chosen is Art or host.picking.path_primary().get("art") != host.chosen:
			return L10n.pair("Выберите контур заново.", "Reselect the path.")
	if id not in ["warp","weights","bind"]:return ""
	if id=="warp" and existing_warp:
		var members=host.warp_tool.drawings()
		if not members.is_empty():
			var cage=members[0].warp
			var anchor=members[0].warp_space
			if cage and is_instance_valid(anchor) and anchor.is_inside_tree() and members.all(func(a):return a.warp==cage and a.warp_space==anchor):
				return ""
	return L10n.pair("Этот инструмент действует на целые слои. Выберите слой или группу, а не отдельный контур.","This tool affects whole layers. Select a layer or group, not an individual path.")

func run(id,existing_warp=false):
	var scope_reason=path_scope_reason(id,existing_warp)
	if scope_reason!="":
		layers.status.text=scope_reason
		return
	# A deliberate navigation from a motion panel is a return to the
	# undriven source before opening the next existing panel.
	if host.edit_screen.active and host.edit_screen.motion_visible() and id in ["motors","clips","keys","pick","select","marquee","lasso"]:
		if (id=="motors" and host.motors.is_visible_in_tree()) or (id=="clips" and host.clips.is_visible_in_tree()):return
		host.edit_screen.leave_motion()
	if host.group_keys.active:
		if id=="group_keys":host.group_keys.open()
		else:layers.status.text=host.group_keys.lock_reason()
		return
	if id=="group_keys" and (key_held() or host.keys.editing()):
		layers.status.text=L10n.t("Сначала завершите индивидуальную правку ключа.")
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
	if id in ["pick","select","lasso","marquee"]:
		capture_key()
		if key_held() and id=="select":id="pick"
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D:return
	# Late scene loading must not clear a selection mode chosen by the user.
	if host.picking.canvas_scene!=scene:host.sync()
	enabled.button_pressed=true
	native_selection=id=="select"
	stop()
	match id:
		"select":
			host.picking.clear_path_targets()
			host.picking.outside()
			if pages.is_visible_in_tree():host.hide_bottom_panel()
		"pick","lasso","marquee","scissors":
			host.picking.mode=id
			if id=="scissors":layers.status.text=host.picking.scissors.hint(host)
			if pages.is_visible_in_tree():host.hide_bottom_panel()
			# All selection gestures require a native forwarding anchor when
			# Godot's tree selection is empty. Do not silently switch to Pick.
			if EditorInterface.get_selection().get_selected_nodes().is_empty():host.bootstrap_scene_selection.call_deferred(scene,id)
			# An explicit Atelier tool switch from an unrelated native node
			# may use the neutral anchor instead; never disturb valid Art roots.
			elif host.picking.area_mode() and host.picking.roots.is_empty():host.bootstrap_area_selection(scene)
		"group":host.new_group()
		"folder":host.new_folder()
		"warp":host.warp_tool.open()
		"svg":host.choose()
		"new":host.draw_new()
		"frame":
			if host.edit_screen.active:
				host.picking.mode="frame"
				if pages.is_visible_in_tree():host.hide_bottom_panel()
			elif host.picking.roots.size()>1:host.picking.mode="pick"
			else:
				host.move_tool.button_pressed=true
				host.moving()
		"nodes","pen":
			show_page(host.pen.panel)
			if id=="nodes":host.nodes.toggle.button_pressed=true
			else:host.pen.enabled.button_pressed=true
		"bones":host.toggle_gizmos()
		"chain","joint","bind","pose":
			# Edit derives its canvas tool from the visible bottom page. An
			# old FX page would otherwise keep consuming the next Rig click.
			if host.edit_screen.active and pages.is_visible_in_tree():host.hide_bottom_panel()
			host.rig.select(["select","chain","joint","bind","pose"].find(id))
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
	selection_actions.visible=side.visible
	selection_actions.disabled=host.group_keys.active or native_selection or host.picking.roots.is_empty() or not host.picking.mode in ["pick","lasso","marquee"]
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
		current={L10n.t("Веса"):"weights",L10n.t("Влияния"):"fx",L10n.t("Автопатч"):"patch",L10n.t("Ключи"):"keys",L10n.t("Документ"):"document"}.get(pages.get_current_tab_control().name,"select")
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
	if host.edit_screen.active:host.edit_screen.refresh()

func close():
	draw_quick.close()
	layers.close()
	desk.close()
	library.close()
	host.remove_control_from_bottom_panel(bottom_view)
	bottom_view.queue_free()
	host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_SIDE_LEFT,side)
	side.queue_free()
