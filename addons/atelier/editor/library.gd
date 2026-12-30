@tool
extends RefCounted
const L10n = preload("localization.gd")

const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const Layer=preload("../runtime/layer.gd")
const Catalog=preload("animate/catalog.gd")
const LibraryImport=preload("library_import.gd")
var file_import=LibraryImport.new()
const Bank=preload("../runtime/motion/motor_bank.gd")
const CLIPS=4
const PRESETS=5
const ANIMATE=6
const BRUSH_KEY = "pencil_shelf_v1"
var brush_row := HBoxContainer.new()
var brushes := MenuButton.new()
var save_brush := Button.new()
var remove_brush := MenuButton.new()
var folder_source=-1
var folder_dirty=true
var target_label=Label.new()
var context=MenuButton.new()
var figure_cache={}
var catalog=Catalog.new()
var folders=OptionButton.new()
var insert_row=GridContainer.new()
var host
var dock=EditorDock.new()
var search=LineEdit.new()
var source=OptionButton.new()
# Keep source as the one catalog selector used by the existing import/drag routes.
# These visible controls only project that selection into the two artist families.
var source_filter=MenuButton.new()
var collection_buttons:Array[Button]=[]
var recent_sources:Array[int]=[1,CLIPS]
var source_filter_signature:Array=[]
var list=ItemList.new()
var info=Label.new()
var insert=Button.new()
var files=[]
var scene_files=[]
var open_scene_button=Button.new()
var insert_linked=Button.new()
var open_linked_button=Button.new()
var unique_button=Button.new()
var reveal_file=Button.new()
var save_template=Button.new()
var save_dialog=EditorFileDialog.new()
var save_subject:Node2D
var save_scene:Node
var pending=false
var generation=0
var fallback
var thumbnails={}
# Scene artwork only. Do not keep documents or source nodes alive via the cache.
const MAX_ICONS=96
var icon_cache={}
var icon_view:SubViewport
var icon_art
var icon_busy=false
var icon_timer=Timer.new()

var symbol_button=Button.new()
var detach=Button.new()
var copy_template=Button.new()
var drop=preload("canvas_drop.gd").new()
var explain=Label.new()

func setup(plugin,ui):
	host=plugin
	dock.name="AtelierLibrary"
	dock.title=L10n.t("Библиотека")
	dock.dock_icon=ui.icon("FileSystem")
	dock.default_slot=EditorDock.DOCK_SLOT_LEFT_BR
	var box=VBoxContainer.new()
	host.workspace.wrap_dock(dock,box)
	box.add_child(brush_row)
	brush_row.hide()
	refresh_brush_count()
	brushes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brushes.tooltip_text = L10n.pair("Выбрать кисть для следующего штриха", "Choose a brush for the next stroke")
	save_brush.text = "+"
	save_brush.tooltip_text = L10n.pair("Сохранить текущую кисть в этом проекте", "Save current brush in this project")
	remove_brush.text = "−"
	remove_brush.tooltip_text = L10n.pair("Выбрать кисть для удаления", "Choose a brush to remove")
	for b in [brushes, save_brush, remove_brush]:
		brush_row.add_child(b)
	save_brush.pressed.connect(store_brush)
	for b in [brushes, remove_brush]:
		b.about_to_popup.connect(brush_menu.bind(b))
		b.get_popup().id_pressed.connect(choose_brush.bind(b == remove_brush))
	var families=HBoxContainer.new()
	box.add_child(families)
	for label in [L10n.pair("Заготовки","Assets"),L10n.pair("Движения","Motion")]:
		var family=Button.new()
		family.text=label
		family.toggle_mode=true
		family.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		family.clip_text=true
		family.pressed.connect(select_collection.bind(collection_buttons.size()))
		collection_buttons.append(family)
		families.add_child(family)
	var row=HBoxContainer.new()
	box.add_child(row)
	source.add_item(L10n.pair("Файлы проекта","Project files"))
	source.add_item(L10n.t("Рисунки сцены"))
	source.add_item(L10n.t("Символы сцены"))
	source.add_item(L10n.pair("Фигуры и сцены","Figures and scenes"))
	source.add_item(L10n.pair("Анимации Figure","Figure animations"))
	source.add_item(L10n.pair("Пресеты движения","Motion presets"))
	source.select(1)
	source.fit_to_longest_item=false
	source.clip_text=true
	source.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	source.item_selected.connect(func(_i):search.clear();rebuild())
	row.add_child(source)
	source.hide()
	source_filter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	source_filter.clip_text=true
	source_filter.get_popup().id_pressed.connect(choose_source)
	source_filter.get_popup().popup_hide.connect(func():sync_source_filter.call_deferred())
	row.add_child(source_filter)
	context.icon=ui.icon("Tools")
	context.text="⋯"
	context.tooltip_text=L10n.pair("Действия с выделением на холсте","Canvas selection actions")
	context.about_to_popup.connect(selection_menu)
	context.get_popup().id_pressed.connect(selection_action)
	row.add_child(context)
	reveal_file.icon=ui.icon("FileSystem")
	reveal_file.tooltip_text=L10n.t("Показать выбранный файл в FileSystem Godot")
	reveal_file.pressed.connect(func():
		if list.is_anything_selected():
			var path=list.get_item_metadata(list.get_selected_items()[0])
			if path is String and FileAccess.file_exists(path):
				EditorInterface.get_file_system_dock().navigate_to_path(path))
	row.add_child(reveal_file)
	folders.fit_to_longest_item=false
	folders.clip_text=true
	folders.item_selected.connect(func(_i):rebuild())
	folders.hide()
	box.add_child(folders)
	file_import.setup(dock,box,ui.icon("Add"))
	file_import.files_added.connect(show_imported_files)
	search.placeholder_text=L10n.t("Поиск по имени или папке")
	search.clear_button_enabled=true
	search.right_icon=ui.icon("Search")
	search.text_changed.connect(func(_q):rebuild())
	box.add_child(search)
	explain.text=""
	explain.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	explain.tooltip_text=explain.text
	explain.custom_minimum_size.x=150*ui.scale
	explain.add_theme_color_override("font_color",Color("aebfd1"))
	box.add_child(explain)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y=95*ui.scale
	list.max_columns=0
	list.fixed_column_width=94*ui.scale
	list.fixed_icon_size=Vector2i(56,56)*ui.scale
	list.icon_mode=ItemList.ICON_MODE_TOP
	list.item_activated.connect(add_item)
	list.set_drag_forwarding(drag_data,Callable(),Callable())
	list.item_selected.connect(func(i):
		if source.selected in [CLIPS,PRESETS]:motion_selection=list.get_item_metadata(i).id
		update_state())
	box.add_child(list)
	info.clip_text=true
	box.add_child(info)
	target_label.clip_text=true
	box.add_child(target_label)
	insert.text=L10n.t("Добавить в сцену")
	insert.icon=ui.icon("Add")
	insert.pressed.connect(func():
		if list.is_anything_selected():apply_item(list.get_selected_items()[0]))
	box.add_child(insert_row)
	insert.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	insert_linked.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	insert_row.add_child(insert)
	open_scene_button.text=L10n.t("Открыть исходную сцену")
	open_scene_button.icon=ui.icon("PackedScene")
	open_scene_button.pressed.connect(open_selected)
	box.add_child(open_scene_button)
	insert_linked.text=L10n.t("Вставить связанный экземпляр")
	insert_linked.icon=ui.icon("Instance")
	insert_linked.tooltip_text=L10n.t("Нативный экземпляр .tscn; редактируйте исходник, а не его внутренние слои.")
	insert_linked.pressed.connect(func():
		if list.is_anything_selected():place(list.get_item_metadata(list.get_selected_items()[0]),true))
	insert_row.add_child(insert_linked)
	open_linked_button.text=L10n.t("Открыть оригинал экземпляра")
	open_linked_button.pressed.connect(open_linked)
	box.add_child(open_linked_button)
	unique_button.text=L10n.t("Сделать независимым")
	unique_button.tooltip_text=L10n.t("Отделить выбранный экземпляр от файла сцены, сохранить рисунок и риг.")
	unique_button.pressed.connect(make_unique)
	box.add_child(unique_button)
	var actions=HBoxContainer.new()
	box.add_child(actions)
	symbol_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	symbol_button.pressed.connect(symbol_action)
	actions.add_child(symbol_button)
	detach.text=L10n.t("Отвязать")
	detach.tooltip_text=L10n.t("Оставить геометрию, кости и локальные настройки")
	detach.pressed.connect(unlink)
	actions.add_child(detach)
	copy_template.text=L10n.t("Копировать шаблон (Figure)")
	copy_template.tooltip_text=L10n.t("Независимая копия всей Figure с её внутренним ригом, ключами, швами и SVG-источником")
	copy_template.pressed.connect(duplicate_template)
	box.add_child(copy_template)
	save_template.text=L10n.t("Сохранить Figure как шаблон…")
	save_template.tooltip_text=L10n.t("Новая самостоятельная сцена (.tscn), без изменения исходника")
	save_template.pressed.connect(begin_save)
	box.add_child(save_template)
	for button in [insert,insert_linked,open_scene_button,open_linked_button,unique_button]:
		button.clip_text=true
	save_dialog.access=EditorFileDialog.ACCESS_RESOURCES
	save_dialog.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	save_dialog.add_filter("*.tscn",L10n.t("Сцена Godot"))
	save_dialog.file_selected.connect(save_selected)
	dock.add_child(save_dialog)
	var canvas=EditorInterface.get_editor_viewport_2d().get_parent().get_parent()
	canvas.add_child(drop)
	drop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drop.library=self
	drop.hide()
	fallback=ui.icon("Curve2D")
	host.add_dock(dock)
	if DisplayServer.get_name()!="headless":
		icon_timer.wait_time=0.18
		icon_timer.timeout.connect(update_icons)
		dock.add_child(icon_timer)
		icon_timer.start()
	else:icon_timer.free()
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(scan)
	scan()
	
# Editor-local per-project snapshots. Never attach a preset to a path or its history.
func brush_list() -> Array:
	return EditorInterface.get_editor_settings().get_project_metadata("atelier_pen", BRUSH_KEY, []).duplicate(true)

func refresh_brush_count():
	var count := brush_list().size()
	brushes.text = L10n.pair("Кисти", "Brushes") + " (%d)" % count
	remove_brush.disabled = count == 0

func brush_menu(button: MenuButton):
	var menu := button.get_popup()
	menu.clear()
	var saved := brush_list()
	if saved.is_empty():
		menu.add_item(L10n.pair("Сохраните кисть через +", "Use + to save a brush"))
		menu.set_item_disabled(0, true)
	for i in saved.size():
		var item: Dictionary = saved[i]
		var kind = L10n.pair("Заливка", "Fill") if item.fill else L10n.pair("Штрих", "Stroke")
		var fit = host.edit_screen.toolbar_view.ink_fit.get_item_text(item.options.preset)
		var label = "%s · %s px · %d%% · %s" % [kind, item.width, roundi(item.color.a * 100), fit]
		if not item.fill:
			var caps = L10n.pair("Плоские,Квадратные,Круглые", "Butt,Square,Round").split(",")
			var joins = L10n.pair("Острые,Со скосом,Скруглённые", "Miter,Bevel,Round").split(",")
			label += " · %s/%s" % [caps[host.line_style.CAPS.find(item.cap)], joins[host.line_style.JOINS.find(item.join)]]
			if item.options.pressure:label += L10n.pair(" · нажим", " · pressure")
		if item.options.preset == 1:
			label += " · %s%%" % item.options.amount
		var swatch := Image.create(18, 18, false, Image.FORMAT_RGBA8)
		swatch.fill(Color(item.color, 1.0))
		menu.add_icon_item(ImageTexture.create_from_image(swatch), label, i)
		menu.set_item_tooltip(i, "#" + item.color.to_html())

func brush_ready() -> bool:
	var w = host.edit_screen
	var layers = host.workspace.layers
	return w.active and w.mode == "pencil" and layers.primitive_mode == "pencil" and layers.pencil_options != null and not w.locked and not w.gesture_active() and w.color_tools.active == ""

func store_brush():
	if not brush_ready():return
	var pen = host.pen
	if pen.stroke.color.a <= 0 or pen.width.value <= 0:return
	var ink = host.workspace.layers.pencil_options
	var saved := brush_list()
	var item = {"color":pen.stroke.color, "width":pen.width.value, "cap":pen.brush_cap,
		"join":pen.brush_join, "fill":ink.draw_fill, "options":ink.snapshot()}
	if item not in saved:
		saved.append(item)
		EditorInterface.get_editor_settings().set_project_metadata("atelier_pen", BRUSH_KEY, saved)
		refresh_brush_count()
	host.edit_screen.canvas.grab_focus()

func choose_brush(index: int, remove: bool):
	if not brush_ready():return
	var saved := brush_list()
	if index < 0 or index >= saved.size():return
	if remove:
		saved.remove_at(index)
		EditorInterface.get_editor_settings().set_project_metadata("atelier_pen", BRUSH_KEY, saved)
		refresh_brush_count()
	else:
		var item: Dictionary = saved[index]
		var ink = host.workspace.layers.pencil_options
		ink.load_options(item.options)
		ink.draw_fill = item.fill
		var pen = host.pen
		pen.remember(1, item.color)
		pen.remember(2, item.width)
		pen.brush_cap = item.cap
		pen.brush_join = item.join
		pen.use_brush(true)
		host.edit_screen.refresh()
	host.edit_screen.canvas.grab_focus()

func collection_of(index:int)->int:
	return 1 if index in [CLIPS,PRESETS] else 0

func choose_source(index:int):
	if index<0 or index>=source.item_count:return
	if index==source.selected:
		sync_source_filter()
		return
	source.select(index)
	search.clear()
	rebuild()

func select_collection(group:int):
	if group<0 or group>=recent_sources.size():return
	var index=recent_sources[group]
	if index<0 or index>=source.item_count or collection_of(index)!=group:
		index=CLIPS if group==1 else 1
	choose_source(index)

func sync_source_filter():
	var index=source.selected
	if index<0 or index>=source.item_count:return
	var group=collection_of(index)
	recent_sources[group]=index
	for i in collection_buttons.size():
		collection_buttons[i].set_pressed_no_signal(i==group)
	source_filter.text=source.get_item_text(index)+" ▾"
	var popup=source_filter.get_popup()
	var options:Array=[]
	for i in source.item_count:
		if collection_of(i)==group:options.append([i,source.get_item_text(i)])
	var signature=[index,options]
	if signature==source_filter_signature:return
	# Refreshing a catalog while its menu is open must not replace the
	# keyboard/mouse target under the user. Close only if choices changed.
	if popup.visible:
		popup.hide()
		return
	source_filter_signature=signature
	popup.clear()
	for option in options:
		popup.add_radio_check_item(option[1],option[0])
		popup.set_item_checked(popup.item_count-1,option[0]==index)

func count_caption(empty_caption:String)->String:
	if list.item_count==0:return empty_caption
	return L10n.t("%d объектов")%list.item_count

func badge_for(resource)->String:
	if resource==null:return ""
	match source.selected:
		CLIPS:return L10n.pair("Клип","Clip")
		PRESETS:return L10n.pair("Пресет","Preset")
		ANIMATE,2:return L10n.pair("Символ","Symbol")
		3:return L10n.pair("Сцена","Scene")
	if resource is String:return resource.get_extension().to_upper()
	if resource is ImageLayer:return L10n.pair("Изображение","Image")
	if resource is Art:return L10n.pair("Рисунок","Drawing")
	return ""

func disambiguate_titles(scene):
	# A unique name stays short; only collisions need their location.
	var names={}
	for i in list.item_count:
		var title=list.get_item_text(i)
		if not names.has(title):names[title]=[]
		names[title].append(i)
	for title in names:
		if names[title].size()<2:continue
		for i in names[title]:
			var resource=list.get_item_metadata(i)
			var path=""
			if source.selected==ANIMATE:path=catalog.entries[resource].name
			elif resource is String:path=resource.trim_prefix("res://")
			elif is_instance_valid(scene) and is_instance_valid(resource):path=str(scene.get_path_to(resource))
			if path!="":list.set_item_text(i,path)

func show_imported_files():
	if source.selected!=0:return
	search.clear()
	folders.select(0)

func scan():
	folder_dirty=true
	figure_cache.clear()
	files.clear()
	scene_files.clear()
	collect(EditorInterface.get_resource_filesystem().get_filesystem())
	files.sort()
	scene_files.sort()
	refresh_catalog(true)
	rebuild()

func refresh_catalog(rescan=false):
	var scene=EditorInterface.get_edited_scene_root()
	var previous=catalog.folder
	if not catalog.select_document(scene.scene_file_path if scene else "",rescan):return false
	folder_dirty=true
	if catalog.entries.is_empty():
		if source.item_count>ANIMATE:
			if source.selected==ANIMATE:
				source.select(1)
				search.clear()
			source.remove_item(ANIMATE)
		return true
	var first=source.item_count==ANIMATE
	if first:source.add_item("Animate")
	source.set_item_text(ANIMATE,"Animate · %d"%catalog.entries.size())
	if first or previous!=catalog.folder:
		source.select(ANIMATE)
		search.clear()
	return true

func collect(dir):
	if not dir:return
	for i in dir.get_file_count():
		var path=dir.get_file_path(i)
		if path.get_extension().to_lower() in LibraryImport.EXTENSIONS:files.append(path)
		elif path.get_extension().to_lower() in ["tscn","scn"]:scene_files.append(path)
	for i in dir.get_subdir_count():
		var child=dir.get_subdir(i)
		if child.get_name()==Catalog.DIR and FileAccess.file_exists(child.get_path().path_join(Catalog.INDEX)):continue
		if child.get_name()!="addons":collect(child)

func rebuild():
	pending=false
	if not is_instance_valid(host) or not is_instance_valid(list):return
	var previous=list.get_item_metadata(list.get_selected_items()[0]) if list.is_anything_selected() else null
	generation+=1
	list.clear()
	var scene=EditorInterface.get_edited_scene_root()
	var items=files
	var animate=source.selected==ANIMATE
	file_import.button.visible=source.selected==0
	setup_folders()
	folders.visible=animate or (source.selected in [0,3] and folders.item_count>1)
	folders.tooltip_text=str(folders.get_selected_metadata()) if folders.selected>0 else ""
	insert_row.columns=2 if animate else 1
	sync_source_filter()
	explain.visible=source.selected in [PRESETS,ANIMATE]
	symbol_button.get_parent().hide()
	copy_template.hide()
	save_template.hide()
	if source.selected in [CLIPS,PRESETS]:
		rebuild_motion()
		return
	if source.selected==ANIMATE:items=catalog.entries.keys()
	elif source.selected==3:items=scene_files
	elif source.selected>0:
		items=[]
		if scene:
			for n in scene.find_children("*","Node2D",true,false):
				if n is Art and n.owner==scene and not SceneLink.root(n,scene) and (source.selected==1 or (n.symbol and n.symbol_master)):items.append(n)
	for entry in items:
		var file=entry is String
		var path=entry if file else str(scene.get_path_to(entry))
		if source.selected==ANIMATE:
			path=catalog.entries[entry].name
			if folders.selected>0 and path.get_base_dir()!=folders.get_selected_metadata():continue
		if source.selected in [0,3] and folders.selected>0 and path.get_base_dir()!=folders.get_selected_metadata():continue
		var label=path.get_file().get_basename() if file else host.workspace.layers.layer_caption(entry)
		if not search.text.is_empty() and path.findn(search.text)<0 and label.findn(search.text)<0:continue
		var image=fallback if source.selected!=3 else dock.get_theme_icon("PackedScene","EditorIcons")
		if source.selected==ANIMATE:label=path.get_file()
		var i=list.add_item(label,image)
		if source.selected==ANIMATE:
			var row=catalog.entries[entry]
			var icon=catalog.icon(entry)
			if not icon:icon=dock.get_theme_icon("Marker2D" if row.get("anchor")==true else "PackedScene","EditorIcons")
			list.set_item_icon(i,icon)
			if row.get("art")==false:path+=" · "+("Marker2D" if row.get("anchor")==true else L10n.pair("без рисунка","no artwork"))
			elif not row.get("preview",""):path+=" · "+L10n.pair("нет видимой графики в первом кадре","no visible artwork on frame one")
		elif entry is ImageLayer:
			if entry.source and entry.source.texture:list.set_item_icon(i,entry.source.texture)
		list.set_item_tooltip(i,path)
		list.set_item_metadata(i,entry)
		if file and source.selected in [0,3] and DisplayServer.get_name()!="headless":EditorInterface.get_resource_previewer().queue_resource_preview(path,self,"preview",[generation,i])
		if is_same(entry,previous):list.select(i)
	disambiguate_titles(scene)
	thumbnails.clear()
	if DisplayServer.get_name()!="headless":update_icons.call_deferred()
	if not list.is_anything_selected() and list.item_count:list.select(0)
	info.text=count_caption(L10n.t("Нет совпадений") if search.text else L10n.t("Папка пуста"))
	explain.text=[
		L10n.pair("Исходники проекта. Вставка создаёт новый рисунок.","Project files. Inserting creates new artwork."),
		L10n.pair("Рисунки этой сцены. Копии можно править отдельно.","Scene artwork. Edit copies independently."),
		L10n.pair("Экземпляры разделяют форму оригинала.","Instances share the original shape."),
		L10n.pair("Откройте сцену или вставьте сохранённую Figure.","Open a scene or place a saved Figure."),
		"","",""][source.selected]
	insert.text=[L10n.pair("Вставить рисунок","Insert artwork"),L10n.t("Копировать рисунок"),L10n.t("Создать экземпляр"),L10n.t("Вставить независимую Figure"),"","",L10n.pair("Копия","Copy")][source.selected]
	insert_linked.text=L10n.pair("Экземпляр","Instance") if animate else L10n.t("Вставить связанный экземпляр")
	open_scene_button.text=L10n.pair("Открыть оригинал","Open original") if animate else L10n.t("Открыть исходную сцену")
	if source.selected==ANIMATE:explain.text=L10n.pair("Перетащите символ на холст для вставки связанного экземпляра. Двойной щелчок открывает оригинал.","Drag to place a linked instance. Double-click to edit the original.")
	source.tooltip_text=explain.text
	source_filter.tooltip_text=explain.text
	explain.tooltip_text=explain.text
	update_state()

func thumbnail_key(art):
	var revision=[art.preserve_stroke_width,art.edge_smoothing]
	for s in art.document.shapes:
		revision.append([s.svg_id,s.matrix,s.closed,s.fill,s.stroke,s.width,s.width_profile,s.line_style,s.contour_name,s.ink_visible,s.point_ids,s.curve_smoothing,s.compound_owner,s.compound_closed,s.even_odd,hash(s.png)])
		for paint in [s.fill_gradient,s.stroke_gradient]:
			revision.append(paint.signature() if paint else null)
		for curve in [s.curve]+Array(s.compound_curves):
			if curve:revision.append(curve.get("_data"))
	return Vector2i(art.get_instance_id() & 0x7fffffff,hash(revision))

func update_icons():
	if icon_busy or not is_instance_valid(host) or not is_instance_valid(list) or not list.is_visible_in_tree() or source.selected not in [1,2]:return
	var visible_rect=Rect2(Vector2.ZERO,list.size)
	for i in list.item_count:
		var entry=list.get_item_metadata(i)
		if typeof(entry)!=TYPE_OBJECT or not is_instance_valid(entry) or not entry is Art or entry is ImageLayer:continue
		var rect=list.get_item_rect(i)
		rect.position.y-=list.get_v_scroll_bar().value
		if not rect.intersects(visible_rect):
			if list.get_item_icon(i)!=fallback:list.set_item_icon(i,fallback)
			continue
		var key=thumbnail_key(entry)
		if icon_cache.has(key):
			if list.get_item_icon(i)!=icon_cache[key]:list.set_item_icon(i,icon_cache[key])
			continue
		var box=host.frame.geometry_bounds(entry,false,true)
		if box==null:continue
		# Serialize requests through one isolated, transparent 96px viewport.
		# A transient Art renders rest geometry using the same native draw path.
		if not is_instance_valid(icon_view):
			icon_view=SubViewport.new()
			icon_view.size=Vector2i(96,96)
			icon_view.transparent_bg=true
			icon_view.disable_3d=true
			icon_view.gui_disable_input=true
			icon_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
			dock.add_child(icon_view)
			icon_art=Art.new()
			icon_view.add_child(icon_art)
		var scale_factor=84.0/maxf(1.0,maxf(box.size.x,box.size.y))
		icon_view.canvas_transform=Transform2D(0,Vector2.ONE*scale_factor,0,Vector2(48,48)-box.get_center()*scale_factor)
		icon_art.preserve_stroke_width=entry.preserve_stroke_width
		icon_art.edge_smoothing=entry.edge_smoothing
		icon_art.document={"shapes":entry.document.shapes.map(func(s):return s.duplicate())}
		icon_view.render_target_update_mode=SubViewport.UPDATE_ONCE
		icon_busy=true
		RenderingServer.frame_post_draw.connect(icon_ready.bind(key,i,generation),CONNECT_ONE_SHOT)
		return

func icon_ready(key,index,version):
	icon_busy=false
	if not is_instance_valid(host) or not is_instance_valid(icon_view) or not is_instance_valid(list):return
	var img=icon_view.get_texture().get_image()
	icon_art.document={"shapes":[]}
	if not img or img.is_empty():return
	preload("artwork_output.gd").straight_alpha(img)
	if icon_cache.size()>=MAX_ICONS:icon_cache.erase(icon_cache.keys()[0])
	icon_cache[key]=ImageTexture.create_from_image(img)
	if generation==version and index<list.item_count:list.set_item_icon(index,icon_cache[key])
	update_icons.call_deferred()

func preview(path,texture,_small,data):
	if is_instance_valid(list) and texture and generation==data[0] and list.get_item_metadata(data[1])==path:
		list.set_item_icon(data[1],texture)

func placement_reason():
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D:return L10n.t("Откройте сцену Node2D.")
	if host.rig.has_preview():return L10n.t("Сначала примените или сбросьте FK.")
	var reason=host.workspace.layers.pose_lock_reason()
	if not reason.is_empty():return reason
	if host.edit_screen.active and host.edit_screen.gesture_active():return L10n.t("Завершите или отмените текущий жест.")
	for n in EditorInterface.get_selection().get_selected_nodes():
		if host.workspace.layers.protected(n):return L10n.t("Выбранный слой скрыт или защищён.")
	var destination=host.destination()
	if not is_instance_valid(destination):destination=scene
	if host.workspace.layers.protected(destination):return L10n.t("Папка скрыта или защищена.")
	if absf(destination.global_transform.determinant())<0.000001:return L10n.t("Папка имеет нулевой масштаб.")
	return ""

func scene_resource(resource):
	return resource is String and (catalog.entries.has(resource) or scene_files.has(resource))

func valid_resource(resource,link,scene):
	if resource is Dictionary:return false
	if resource is String:return FileAccess.file_exists(resource) and ((not link and resource.get_extension().to_lower() in ["svg","png","jpg","jpeg"]) or scene_resource(resource))
	if not is_instance_valid(resource) or not resource is Art or resource.owner!=scene or not scene.is_ancestor_of(resource):return false
	if host.workspace.layers.protected(resource):return false
	if resource is ImageLayer:return not link and resource.source!=null and resource.source.texture!=null
	return not link or (resource.symbol!=null and resource.symbol_master)

func payload_for(index):
	var scene=EditorInterface.get_edited_scene_root()
	if index<0 or index>=list.item_count:return null
	var resource=list.get_item_metadata(index)
	if not (scene_insert_reason(resource) if scene_resource(resource) else placement_reason()).is_empty():return null
	var link=source.selected in [2,ANIMATE]
	if not valid_resource(resource,link,scene):return null
	return {"atelier_library":self,"item":resource,"link":link,"scene":scene,"destination":host.destination(),"figure":host.rig.root}

func accepts_drag(data):
	if not data is Dictionary or data.get("atelier_library")!=self:return false
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D or data.get("scene")!=scene:return false
	var resource=data.get("item")
	if not (scene_insert_reason(resource) if scene_resource(resource) else placement_reason()).is_empty():return false
	if data.get("destination")!=host.destination() or data.get("figure")!=host.rig.root:return false
	if not data.get("link") is bool or not data.has("item"):return false
	if data.item is String and not files.has(data.item) and not scene_resource(data.item):return false
	return valid_resource(data.item,data.link,scene)

func drop_at(data,world:Vector2):
	if not world.is_finite() or not accepts_drag(data):return false
	return place(data.item,data.link,world)

func update_state():
	var reason=placement_reason()
	var scene=EditorInterface.get_edited_scene_root()
	var selected=list.get_selected_items()
	var resource=list.get_item_metadata(selected[0]) if not selected.is_empty() else null
	var motion=source.selected in [CLIPS,PRESETS]
	var scene_reason=scene_insert_reason(resource) if source.selected in [3,ANIMATE] else reason
	insert.disabled=not scene_reason.is_empty() or selected.is_empty() or not valid_resource(list.get_item_metadata(selected[0]),source.selected==2,scene)
	if not scene_reason.is_empty():insert.tooltip_text=scene_reason
	else:insert.tooltip_text=L10n.t("Вставить сохранённую Figure из .tscn в корень сцены. Изменения в открытом исходнике нужно сначала сохранить.") if source.selected==3 else L10n.t("Добавить из общей библиотеки или перетащить в холст Atelier.")
	if source.selected==ANIMATE and scene_reason=="":insert.tooltip_text=L10n.pair("Копия с редактируемыми слоями без связи с оригиналом","Editable layers independent of the original")
	reveal_file.visible=source.selected in [0,3,ANIMATE]
	reveal_file.disabled=selected.is_empty()
	open_scene_button.visible=source.selected in [3,ANIMATE]
	open_scene_button.disabled=not scene_resource(resource) or not switch_reason().is_empty()
	var art=host.chosen
	insert_linked.visible=source.selected in [3,ANIMATE]
	insert_linked.disabled=selected.is_empty() or not scene_reason.is_empty()
	insert.visible=not selected.is_empty()
	if selected.size():
		# The thumbnail already displays its title. Retain the full source path
		# or motion detail in the tooltip, not a second visible path label.
		var badge=badge_for(resource)
		info.text=count_caption("") if badge=="" else badge+" · "+count_caption("")
		info.tooltip_text=list.get_item_tooltip(selected[0])
	else:info.tooltip_text=info.text
	if source.selected==3 and selected.size():
		insert.visible=is_figure_file(resource)
		insert_linked.visible=insert.visible
	if source.selected==0 and selected.size():
		insert.text=L10n.pair("Вставить как кривые","Insert as curves") if resource.get_extension().to_lower()=="svg" else L10n.pair("Вставить изображение","Insert image")
	var dest=scene if source.selected in [3,ANIMATE] else host.destination()
	target_label.visible=insert.visible and not motion
	target_label.text=L10n.pair("Куда · ","Into · ")+(str(dest.name) if is_instance_valid(dest) else L10n.pair("Новая Figure","New Figure"))
	if motion:
		insert.disabled=selected.is_empty() or switch_reason()!=""
		insert.tooltip_text=explain.text
		if source.selected==PRESETS:
			var m=host.motors
			insert.disabled=selected.is_empty() or not m.is_visible_in_tree() or m.picked<0 or not is_instance_valid(m.preview)
			if not insert.disabled:insert.tooltip_text=m.entries[m.picked].label
	var linked=SceneLink.root(art,scene)
	open_linked_button.visible=linked!=null
	unique_button.visible=linked!=null
	open_linked_button.disabled=linked==null or not switch_reason().is_empty()
	unique_button.disabled=linked==null or not switch_reason().is_empty()
	save_template.disabled=not save_reason(art,scene).is_empty()
	var ok=is_instance_valid(art) and art is Art and not art is ImageLayer and art.owner==EditorInterface.get_edited_scene_root()
	symbol_button.disabled=not ok
	symbol_button.text=L10n.t("Создать символ")
	symbol_button.tooltip_text=L10n.t("Выберите рисунок в дереве сцены")
	detach.visible=false
	copy_template.disabled=not (is_instance_valid(art) and art is Node2D and art.has_meta("atelier_group") and art.owner==EditorInterface.get_edited_scene_root() and not host.workspace.layers.protected(art,true))
	if ok:
		symbol_button.tooltip_text=str(art.name)
		if art.symbol:
			var master=art.original()
			symbol_button.text=L10n.t("В библиотеке") if art.symbol_master else (L10n.t("К оригиналу") if master else L10n.t("Стать оригиналом"))
			detach.visible=true
			detach.tooltip_text=L10n.t("Отделить оригинал и назначить следующий экземпляр оригиналом") if art.symbol_master and art.symbol_members().size()>1 else L10n.t("Оставить геометрию, кости и локальные настройки")
	detach.disabled=not reason.is_empty()
	if not reason.is_empty():
		symbol_button.disabled=true
		copy_template.disabled=true
		symbol_button.tooltip_text=reason
		detach.tooltip_text=reason

	context.visible=not (symbol_button.disabled and copy_template.disabled and save_template.disabled)
	context.tooltip_text=L10n.pair("Выделение · ","Selection · ")+str(art.name) if context.visible else ""

func sync():
	if not is_instance_valid(host):return
	if refresh_catalog():
		rebuild()
		return
	update_state()
	if source.selected in [1,2,CLIPS] and not pending:
		pending=true
		rebuild.call_deferred()

func symbol_action():
	if not host.workspace.layers.guard("new") or not placement_reason().is_empty():return
	var art=host.chosen
	if not art is Art or art is ImageLayer:return
	host.workspace.stop()
	var master=art.original()
	if not master:
		var h=host.get_undo_redo()
		h.create_action(L10n.t("Создать символ"),UndoRedo.MERGE_DISABLE,art)
		if not art.symbol:
			var token=Resource.new()
			token.resource_local_to_scene=true
			h.add_do_property(art,"symbol",token)
			h.add_undo_property(art,"symbol",null)
		h.add_do_property(art,"symbol_master",true)
		h.add_undo_property(art,"symbol_master",false)
		h.commit_action()
		master=art
	source.select(2)
	search.clear()
	rebuild()
	for i in list.item_count:
		if list.get_item_metadata(i)==master:
			list.select(i)
			list.ensure_current_is_visible()
	if master!=art:
		host.focus(master)
		host.workspace.run("nodes")

func unlink():
	if not host.workspace.layers.guard("new") or not placement_reason().is_empty():return
	var art=host.chosen
	if not art is Art or not art.symbol or not detach.visible:return
	host.workspace.stop()
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Отвязать символ"),UndoRedo.MERGE_DISABLE,art)
	if art.symbol_master:
		var others=art.symbol_members().filter(func(n):return n!=art)
		if not others.is_empty() and not others.any(func(n):return n.symbol_master):
			h.add_do_property(others[0],"symbol_master",true)
			h.add_undo_property(others[0],"symbol_master",false)
	var doc=art.document.duplicate()
	doc.shapes=art.document.shapes.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	for prop in ["symbol","symbol_master","document"]:
		h.add_undo_property(art,prop,art.get(prop))
	h.add_do_property(art,"symbol",null)
	h.add_do_property(art,"symbol_master",false)
	h.add_do_property(art,"document",doc)
	h.commit_action()


func duplicate_template():
	if not host.workspace.layers.guard("new") or not placement_reason().is_empty():return false
	var source=host.chosen
	var scene=EditorInterface.get_edited_scene_root()
	if not source is Node2D or not source.has_meta("atelier_group") or source.owner!=scene or host.workspace.layers.protected(source,true):return false
	# Stop editing a tool before copying serialized data. The normal guard
	# rejects active held/draft key edits rather than silently dropping them.
	host.workspace.stop()
	var copier=preload("template_copy.gd").new()
	var copy=copier.make(source,scene)
	if not copy:
		info.text=copier.error
		info.tooltip_text=copier.error
		return false
	var parent=source.get_parent() as Node2D
	if parent==null:
		copy.free()
		info.text=L10n.t("Родитель Figure должен быть Node2D.")
		info.tooltip_text=info.text
		return false
	var world_bounds=host.frame.bounds(source,true)
	var gap=maxf(24,world_bounds.size.x*0.15) if world_bounds!=null else 24.0
	var offset=Vector2((world_bounds.size.x if world_bounds!=null else 180)+gap,0)
	if parent and absf(parent.global_transform.determinant())>0.000001:copy.position+=parent.global_transform.affine_inverse().basis_xform(offset)
	else:copy.position+=offset
	copy.name=source.name+"_Copy"
	host.add_tree(parent,copy,L10n.t("Копировать независимый шаблон"))
	host.focus(copy)
	host.workspace.layers.reveal(copy)
	host.workspace.run("pick")
	info.text=L10n.t("Независимый шаблон создан. Переносите SVG или правьте ключи в копии.")
	info.tooltip_text=info.text
	return true


func drag_data(pos):
	var i=list.get_item_at_position(pos,true)
	var data=payload_for(i)
	if data==null:return null
	if not scene_resource(data.item) and not host.workspace.layers.guard("library_insert"):return null
	var preview=Button.new()
	preview.text=list.get_item_text(i)
	preview.icon=list.get_item_icon(i)
	preview.add_theme_constant_override("icon_max_width",40)
	list.set_drag_preview(preview)
	return data

func add_item(i):
	if source.selected in [3,ANIMATE]:
		if i>=0 and i<list.item_count:open_original(list.get_item_metadata(i))
		return
	if insert.disabled or i<0 or i>=list.item_count:return
	apply_item(i)

func place(resource,link,world=null):
	var scene_file=scene_resource(resource)
	if scene_file:
		var reason=scene_insert_reason(resource)
		if not reason.is_empty():notice(reason);return false
	elif not host.workspace.layers.guard("library_insert") or not placement_reason().is_empty():return false
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D or not valid_resource(resource,link,scene):return false
	if world!=null and (not world is Vector2 or not world.is_finite()):return false
	host.workspace.enabled.button_pressed=true
	host.workspace.stop()
	if scene_file:return insert_scene(resource,world,link)
	if not resource is String and not is_instance_valid(host.rig.root):host.new_group()
	if resource is String:
		if not host.edit_screen.add_file.drop(PackedStringArray([resource]),host.destination(),world):
			info.text=host.label.text
			info.tooltip_text=info.text
			return false
		if host.label.tooltip_text!="":
			info.text=host.label.text
			info.tooltip_text=host.label.tooltip_text
	else:
		var copy
		if resource is ImageLayer:
			copy=ImageLayer.new()
			copy.name=resource.name
			copy.source=resource.source.duplicate(false)
		else:copy=host.item(resource.name,null,true)
		if link:
			copy.symbol=resource.symbol
			copy.document={"shapes":resource.document.shapes.duplicate()}
		elif not resource is ImageLayer:
			copy.document={"shapes":resource.document.get("shapes",[]).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)}
		copy.modulate=resource.modulate
		copy.self_modulate=resource.self_modulate
		copy.transform=host.destination().global_transform.affine_inverse()*resource.global_transform
		copy.position+=Vector2(16,16)
		host.add_tree(host.destination(),copy,L10n.t("Создать экземпляр") if link else L10n.t("Копировать рисунок"),world)
		host.focus(copy)
	if is_instance_valid(host.chosen):host.workspace.layers.reveal(host.chosen)
	# Keep the imported unit selected, but the next click must select the
	# visible drawing; the dedicated Frame tool remains an explicit choice.
	host.workspace.run("pick")
	return true

func close():
	drop.library=null
	drop.queue_free()
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(scan)
	host.remove_dock(dock)
	host=null
	generation+=1
	dock.queue_free()


func notice(message:String):
	info.text=message
	info.tooltip_text=message

func switch_reason()->String:
	if host.rig.has_preview():return L10n.t("Сначала примените или сбросьте FK.")
	var reason=host.workspace.layers.pose_lock_reason()
	if not reason.is_empty():return reason
	if host.edit_screen.active and host.edit_screen.gesture_active():return L10n.t("Завершите или отмените текущий жест.")
	return ""

func open_selected():
	if list.is_anything_selected():open_original(list.get_item_metadata(list.get_selected_items()[0]))

func open_original(path)->bool:
	if not scene_resource(path) or not FileAccess.file_exists(path):return false
	var reason=switch_reason()
	if reason!="":
		notice(reason)
		return false
	var scene=EditorInterface.get_edited_scene_root()
	if scene and scene.scene_file_path=="":
		notice(L10n.t("Сначала сохраните текущую сцену Godot."))
		return false
	host.workspace.stop()
	EditorInterface.open_scene_from_path(path)
	return true

func save_reason(subject,scene)->String:
	var reason=switch_reason()
	if reason!="":return reason
	if not is_instance_valid(subject) or not subject is Node2D or not subject.has_meta("atelier_group") or not is_instance_valid(scene) or (subject!=scene and subject.owner!=scene):
		return L10n.t("Выберите целую Figure.")
	if scene.scene_file_path=="":
		return L10n.t("Сначала сохраните текущую сцену Godot.")
	if host.workspace.layers.protected(subject,true):return L10n.t("Выбранная Figure или её слой защищены.")
	return ""

func begin_save():
	var reason=save_reason(host.chosen,EditorInterface.get_edited_scene_root())
	if reason!="":
		notice(reason)
		return
	save_subject=host.chosen
	save_scene=EditorInterface.get_edited_scene_root()
	save_dialog.current_file=str(save_subject.name)+".tscn"
	save_dialog.popup_centered_ratio(0.65)

func save_selected(path:String)->bool:
	var subject=save_subject
	var scene=save_scene
	save_subject=null
	save_scene=null
	if scene!=EditorInterface.get_edited_scene_root() or subject!=host.chosen:return false
	var reason=save_reason(subject,scene)
	if reason!="":
		notice(reason)
		return false
	if not path.begins_with("res://") or path.simplify_path()!=path or path.get_extension().to_lower()!="tscn" or FileAccess.file_exists(path) or ResourceLoader.exists(path) or path in EditorInterface.get_open_scenes():
		notice(L10n.t("Выберите новый файл .tscn в проекте. Существующие сцены не заменяются."))
		return false
	host.workspace.stop()
	var copier=preload("template_copy.gd").new()
	var clone=copier.make(subject,scene,true)
	if not clone:
		notice(copier.error)
		return false
	for child in clone.find_children("*","",true,false):child.owner=clone
	var packed=PackedScene.new()
	var result=packed.pack(clone)
	if result==OK:result=ResourceSaver.save(packed,path)
	clone.free()
	if result!=OK:
		notice(L10n.t("Не удалось сохранить шаблон: ")+error_string(result))
		return false
	EditorInterface.get_resource_filesystem().update_file(path)
	scan()
	notice(L10n.t("Шаблон сохранён: ")+path)
	return true

func scene_insert_reason(path=null)->String:
	var scene=EditorInterface.get_edited_scene_root()
	var reason=switch_reason()
	if reason!="":return reason
	if not scene is Node2D or scene.scene_file_path=="" or (scene.has_meta("atelier_group") and not catalog.entries.has(path)):
		return L10n.t("Откройте сохранённую сцену Node2D вне Figure для вставки.")
	if path==scene.scene_file_path:return L10n.t("Нельзя вставить редактируемую сцену в саму себя.")
	if host.workspace.layers.protected(scene):return L10n.t("Корень сцены защищён или скрыт.")
	if absf(scene.global_transform.determinant())<0.000001:return L10n.t("Корень имеет нулевой масштаб.")
	return ""

# Permit only native dependencies from the same Animate library. The normal
# standalone Figure check remains strict. Never link an ancestor into itself.
func dependency_reason(packed:PackedScene,library:Dictionary,prevent:String,seen:Dictionary)->String:
	if seen.has(packed):return ""
	seen[packed]=true
	var state=packed.get_state()
	for i in state.get_node_count():
		var child=state.get_node_instance(i)
		if not child:continue
		if not library.has(child.resource_path):
			return L10n.t("Вложенные или наследованные сцены не поддерживаются в шаблоне Figure.")
		if child.resource_path==prevent:
			return L10n.pair("Этот символ уже содержит редактируемую сцену.","This symbol already contains the scene being edited.")
		var reason=dependency_reason(child,library,prevent,seen)
		if reason!="":return reason
	return ""

func insert_scene(path:String,world=null,linked=false)->bool:
	var scene=EditorInterface.get_edited_scene_root()
	var reason=scene_insert_reason(path)
	if reason!="":
		notice(reason)
		return false
	if world==null and catalog.entries.has(path) and host.edit_screen.active:
		var canvas=host.edit_screen.canvas
		world=canvas.camera().affine_inverse()*(canvas.size*0.5)
	var packed=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		notice(L10n.t("Не удалось открыть PackedScene."))
		return false
	var members=catalog.entries if catalog.entries.has(path) else {}
	reason=dependency_reason(packed,members,scene.scene_file_path if linked else "",{})
	if reason!="":
		notice(reason)
		return false
	var state=packed.get_state()
	var figure=false
	if state.get_node_count()>0:
		for i in state.get_node_property_count(0):
			if state.get_node_property_name(0,i)==&"metadata/atelier_group":figure=state.get_node_property_value(0,i)==true
	if not figure:
		notice(L10n.t("Для вставки нужна самостоятельная сцена Figure. Обычную сцену можно открыть."))
		return false
	var candidate=packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE if linked else PackedScene.GEN_EDIT_STATE_DISABLED)
	if not candidate is Node2D or not candidate.has_meta("atelier_group"):
		if candidate:candidate.free()
		notice(L10n.t("Для вставки нужна самостоятельная сцена Figure. Обычную сцену можно открыть."))
		return false
	var copier=preload("template_copy.gd").new()
	var clone=copier.make(candidate,candidate,true,members)
	if not clone:
		candidate.free()
		notice(copier.error)
		return false
	if linked:
		clone.free() # validation only; the true instance keeps its PackedScene identity.
		if candidate.scene_file_path!=path:
			candidate.free()
			notice(L10n.t("Godot не сохранил путь экземпляра. Вставка отменена."))
			return false
		add_linked(scene,candidate,world)
		host.focus(candidate)
		host.workspace.layers.reveal(candidate)
		host.workspace.run("pick")
		if catalog.entries.has(path) and not catalog.entries[path].get("preview",""):
			notice(str(candidate.name)+" · "+("Marker2D" if candidate is Marker2D else L10n.pair("нет видимой графики в первом кадре","no visible artwork on frame one")))
		else:notice(L10n.t("Связанный экземпляр. Для правки откройте оригинал."))
		return true
	candidate.free()
	host.add_tree(scene,clone,L10n.t("Вставить независимую Figure"),world)
	host.focus(clone)
	host.workspace.layers.reveal(clone)
	host.workspace.run("pick")
	notice(L10n.t("Вставлена независимая Figure. Исходная сцена не меняется."))
	return true

func add_linked(scene,instance,world):
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Вставить связанный экземпляр"),UndoRedo.MERGE_DISABLE,scene)
	h.add_do_method(self,"attach_linked",scene,instance,world)
	h.add_do_reference(instance)
	h.add_undo_method(scene,"remove_child",instance)
	h.commit_action()

func attach_linked(scene,instance,world):
	scene.add_child(instance,true)
	instance.owner=scene
	if world is Vector2:
		for layer in instance.find_children("*","Node2D",true,false):
			if layer is Layer:layer.update_skin(true)
			if layer is Art:layer.refresh_values()
		var bounds=host.frame.bounds(instance)
		var center=instance.to_global(bounds.get_center()) if bounds!=null else instance.global_position
		instance.global_position+=world-center

func open_linked():
	var linked=SceneLink.root(host.chosen,EditorInterface.get_edited_scene_root())
	if linked:return open_original(linked.scene_file_path)
	return false

# Reject any stored internal child overrides, not just the editable-children
# toggle. Root-only transforms/visibility/ordering remain ordinary overrides.
func override_reason(scene,linked)->String:
	if scene.is_editable_instance(linked):return L10n.t("Сначала отключите Editable Children. Экземпляр с ручными переопределениями не преобразуется.")
	var packed=PackedScene.new()
	if packed.pack(scene)!=OK:return L10n.t("Не удалось проверить переопределения сцены.")
	var state=packed.get_state()
	var prefix=str(scene.get_path_to(linked))
	# Removing a node owned by the inherited base only changes the editor
	# tree until reload. Detach it in the composition which owns the slot.
	var base=state.get_base_scene_state()
	while base:
		for i in base.get_node_count():
			if str(base.get_node_path(i)).trim_prefix("./")==prefix:
				return L10n.pair("Унаследованный экземпляр. Откройте содержащий его символ в библиотеке и отделите экземпляр там.","Inherited instance. Open its containing symbol in the library and detach the instance there.")
		base=base.get_base_scene_state()
	for i in state.get_node_count():
		var p=str(state.get_node_path(i)).trim_prefix("./")
		if p.begins_with(prefix+"/"):return L10n.t("Есть переопределения внутренних узлов. Откройте оригинал.")
		if p==prefix:
			for j in state.get_node_property_count(i):
				var key=str(state.get_node_property_name(i,j))
				if catalog.entries.has(linked.scene_file_path) and key in ["metadata/animate_slot","metadata/animate_play"]:continue
				if key not in ["position","rotation","scale","skew","transform","visible","z_index","z_as_relative","modulate","self_modulate","metadata/atelier_group"]:
					return L10n.t("Неподдерживаемое переопределение корня. Откройте оригинал.")
	return ""

func make_unique()->bool:
	var scene=EditorInterface.get_edited_scene_root()
	var linked=SceneLink.root(host.chosen,scene)
	if not linked or linked!=host.chosen or not switch_reason().is_empty():return false
	var members=catalog.entries if catalog.entries.has(linked.scene_file_path) else {}
	if linked.get_parent()!=scene and members.is_empty():return false
	if scene.scene_file_path=="" or not FileAccess.file_exists(linked.scene_file_path):
		notice(L10n.t("Сначала сохраните сцену и убедитесь, что исходник существует."))
		return false
	var reason=override_reason(scene,linked)
	if reason=="" and inbound_reference(scene,linked):reason=L10n.t("Есть внешняя ссылка на узел экземпляра. Сначала переназначьте её.")
	if reason!="":
		notice(reason)
		return false
	host.workspace.stop()
	var copier=preload("template_copy.gd").new()
	var clone=copier.make(linked,linked,true,members)
	if not clone:
		notice(copier.error)
		return false
	var index=linked.get_index()
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Сделать Figure независимой"),UndoRedo.MERGE_DISABLE,scene)
	h.add_do_method(self,"replace_instance",scene,linked,clone,index,false)
	h.add_do_reference(clone)
	h.add_undo_method(self,"replace_instance",scene,clone,linked,index,true)
	h.add_undo_reference(linked)
	h.commit_action()
	host.focus(clone)
	host.workspace.layers.reveal(clone)
	host.workspace.run("pick")
	notice(L10n.t("Figure теперь независимая. Исходная сцена не меняется."))
	return true

func replace_instance(scene,from,to,index,linked):
	var parent=from.get_parent()
	if not parent or (parent!=scene and parent.owner!=scene):return
	parent.remove_child(from)
	parent.add_child(to,true)
	if linked:to.owner=scene
	else:host.own(to,scene)
	parent.move_child(to,index)
	focus_replacement.call_deferred(scene,to)

func focus_replacement(scene,node):
	if not is_instance_valid(node) or not node.is_inside_tree() or scene!=EditorInterface.get_edited_scene_root():return
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.is_empty() or selected.has(node):host.focus(node)

# A direct Node reference would keep pointing at the removed instance after
# replacement. Paths remain valid because names and parent are preserved.
func points_inside(value,linked,seen:Dictionary,depth=0)->bool:
	if value is Node:return value==linked or linked.is_ancestor_of(value)
	if value is Callable:return value.is_valid() and value.get_object() is Node and points_inside(value.get_object(),linked,seen,depth+1)
	if depth>32:return true # refuse ambiguous recursive storage rather than silently lose a reference
	if value is Resource:
		if value is Script or seen.has(value):return false
		seen[value]=true
		for p in value.get_property_list():
			var usage=int(p.usage)
			if usage&PROPERTY_USAGE_STORAGE and str(p.name)!="script" and points_inside(value.get(p.name),linked,seen,depth+1):return true
	elif value is Array:
		for item in value:
			if points_inside(item,linked,seen,depth+1):return true
	elif value is Dictionary:
		for key in value:
			if points_inside(key,linked,seen,depth+1) or points_inside(value[key],linked,seen,depth+1):return true
	return false

func inbound_reference(scene,linked)->bool:
	var seen={}
	for n in [scene]+scene.find_children("*","",true,false):
		if n==linked or linked.is_ancestor_of(n):continue
		for p in n.get_property_list():
			if int(p.usage)&PROPERTY_USAGE_STORAGE and str(p.name) not in ["owner","script"] and points_inside(n.get(p.name),linked,seen):return true
		for key in n.get_meta_list():
			if points_inside(n.get_meta(key),linked,seen):return true
		for signal_info in n.get_signal_list():
			for connection in n.get_signal_connection_list(signal_info.name):
				if int(connection.flags)&Object.CONNECT_PERSIST and points_inside(connection.callable,linked,seen):return true
	return false

func setup_folders():
	if folder_source==source.selected and not folder_dirty:return
	var current=folders.get_selected_metadata() if folder_source==source.selected and folders.selected>0 else null
	folder_dirty=false
	folder_source=source.selected
	folders.clear()
	folders.add_item(L10n.pair("Все папки","All folders"))
	if folder_source not in [0,3,ANIMATE]:return
	var paths=files if folder_source==0 else scene_files
	if folder_source==ANIMATE:paths=catalog.entries.values().map(func(row):return row.name)
	var seen={}
	for path in paths:
		var folder=path.get_base_dir()
		if seen.has(folder):continue
		seen[folder]=true
		var label=folder.trim_prefix("res://")
		var i=folders.item_count
		folders.add_item(label if label!="" else L10n.pair("Корень","Root"))
		folders.get_popup().set_item_tooltip(i,folder)
		folders.set_item_metadata(i,folder)
		if current==folder:folders.select(i)

func selection_menu():
	var popup=context.get_popup()
	popup.clear()
	update_state()
	var art=host.chosen
	context.set_meta("subject",art)
	if not is_instance_valid(art):return
	for i in 4:
		var b=[symbol_button,detach,copy_template,save_template][i]
		if b.disabled or (b==detach and not detach.visible):continue
		popup.add_item(b.text,i)
		popup.set_item_tooltip(popup.item_count-1,b.tooltip_text)

func selection_action(id):
	if context.get_meta("subject",null)!=host.chosen:return
	update_state()
	var b=[symbol_button,detach,copy_template,save_template][id]
	if not b.disabled:b.pressed.emit()

func clip_controller():
	var figure=host.rig.root
	return figure.get_node_or_null("AtelierMotion") if is_instance_valid(figure) else null

func motion_icon(key,channel=null,duration=1.0):
	var limits=channel["keys"].values() if channel else []
	var lo=limits.min() if channel else 0.0
	var hi=limits.max() if channel else 1.0
	var coords=PackedStringArray()
	for i in 49:
		var y
		if channel:
			var value=preload("../runtime/motion/channels.gd").sample(channel,duration*i/48.0)
			if value==null:continue
			y=inverse_lerp(lo,hi,value) if hi!=lo else 0.5
		else:y=Bank.sample({"curve":key,"low":0.0,"high":1.0},i/48.0)
		coords.append("%d,%f"%[8+i,55-y*46])
	if coords.size()<2:return dock.get_theme_icon("Animation","EditorIcons")
	var img=Image.new()
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><polyline points="%s" fill="none" stroke="#42beab" stroke-width="3"/></svg>'%" ".join(coords)
	if img.load_svg_from_string(svg)!=OK:return fallback
	return ImageTexture.create_from_image(img)

func rebuild_motion():
	var controller=clip_controller()
	var presets=source.selected==PRESETS
	var keep={}
	var entries=Bank.CURVES if presets else (controller.clips if controller else {})
	for id in entries:
		if presets and id=="custom":continue
		var label=entries[id] if presets else id
		if search.text!="" and label.findn(search.text)<0:continue
		var icon=dock.get_theme_icon("Animation","EditorIcons")
		var detail=label
		if presets:
			if not thumbnails.has(id):thumbnails[id]=motion_icon(id)
			icon=thumbnails[id]
			keep[id]=icon
		else:
			var c=entries[id]
			detail+=" · %.2f s"%c.duration
			if c.has("fps"):detail+=" · %d fps"%c.fps
			for channel in c.get("channels",[]):
				if channel.kind!="parameter" or channel["keys"].is_empty():continue
				var key=[id,c.duration,hash(channel)]
				if not thumbnails.has(key):thumbnails[key]=motion_icon(id,channel,c.duration)
				icon=thumbnails[key]
				keep[key]=icon
				detail+=" · "+channel.label
				break
		var i=list.add_item(label,icon)
		list.set_item_metadata(i,{"id":id,"controller":controller})
		list.set_item_tooltip(i,detail)
		if id==motion_selection:list.select(i)
	thumbnails=keep
	if not list.is_anything_selected() and list.item_count:list.select(0)
	info.text=count_caption(L10n.t("Нет совпадений") if search.text else (L10n.pair("Нет пресетов","No presets") if presets else L10n.pair("Нет клипов Figure","No Figure clips")))
	insert.text=L10n.pair("Примерить","Preview") if presets else L10n.pair("Открыть на шкале","Open on timeline")
	explain.text=L10n.pair("Выберите дорожку в «Моторчиках». Для сохранения нажмите «Назначить».","Choose a track in Motors. Use Assign to keep the change.") if presets else L10n.pair("Клипы выбранной Figure хранятся в её сцене.","Clips belong to the selected Figure in this scene.")
	source.tooltip_text=explain.text
	source_filter.tooltip_text=explain.text
	explain.tooltip_text=explain.text
	update_state()

var motion_selection=""

func apply_item(i):
	if i<0 or i>=list.item_count:return
	var item=list.get_item_metadata(i)
	if source.selected==CLIPS:
		var controller=clip_controller()
		if not controller or controller!=item.controller or not controller.clips.has(item.id) or switch_reason()!="":return
		host.workspace.desk.activate("clips")
		if host.clips.motor!=controller or not host.clips.is_visible_in_tree():return
		host.clips.stop()
		host.clips.selected=item.id
		host.clips.sync()
		host.clips.seek(0)
	elif source.selected==PRESETS:
		var m=host.motors
		if not m.is_visible_in_tree() or m.picked<0 or not is_instance_valid(m.preview):return
		m.curve.select(Bank.CURVES.keys().find(item.id))
		m.command("play",m.picked)
	else:place(item,source.selected==2)

# Inspect only the selected scene. Never instantiate a project file for a preview.
func is_figure_file(path):
	if figure_cache.has(path):return figure_cache[path]
	figure_cache[path]=false
	var packed=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed:
		var state=packed.get_state()
		if state.get_node_count():
			for i in state.get_node_property_count(0):
				if state.get_node_property_name(0,i)==&"metadata/atelier_group":
					figure_cache[path]=state.get_node_property_value(0,i)==true
	return figure_cache[path]
