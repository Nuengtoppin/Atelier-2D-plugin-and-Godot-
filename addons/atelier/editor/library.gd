@tool
extends RefCounted
const L10n = preload("localization.gd")

const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const Layer=preload("../runtime/layer.gd")
var host
var dock=EditorDock.new()
var search=LineEdit.new()
var source=OptionButton.new()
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
	var row=HBoxContainer.new()
	box.add_child(row)
	source.add_item(L10n.t("SVG проекта · редактируемые"))
	source.add_item(L10n.t("Рисунки сцены"))
	source.add_item(L10n.t("Символы сцены"))
	source.add_item(L10n.t("Сцены проекта · Figure"))
	source.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	source.item_selected.connect(func(_i):rebuild())
	row.add_child(source)
	var external=Button.new()
	external.icon=ui.icon("Folder")
	external.tooltip_text=L10n.t("Импортировать SVG с диска в редактируемые кривые Atelier")
	external.pressed.connect(ui.run.bind("svg"))
	row.add_child(external)
	reveal_file.icon=ui.icon("FileSystem")
	reveal_file.tooltip_text=L10n.t("Показать выбранный файл в FileSystem Godot")
	reveal_file.pressed.connect(func():
		if list.is_anything_selected():
			var path=list.get_item_metadata(list.get_selected_items()[0])
			if path is String and FileAccess.file_exists(path):
				EditorInterface.get_file_system_dock().navigate_to_path(path))
	row.add_child(reveal_file)
	search.placeholder_text=L10n.t("Поиск по имени или папке")
	search.clear_button_enabled=true
	search.right_icon=ui.icon("Search")
	search.text_changed.connect(func(_q):rebuild())
	box.add_child(search)
	explain.text=L10n.t("Файлы из FileSystem Godot · SVG здесь → кривые и папки Atelier. Обычный импорт Godot → Texture2D в 2D.")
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
	list.item_selected.connect(func(i):info.text=list.get_item_tooltip(i);update_state())
	box.add_child(list)
	info.clip_text=true
	box.add_child(info)
	insert.text=L10n.t("Добавить в сцену")
	insert.icon=ui.icon("Add")
	insert.pressed.connect(func():
		if list.is_anything_selected():place(list.get_item_metadata(list.get_selected_items()[0]),source.selected==2))
	box.add_child(insert)
	open_scene_button.text=L10n.t("Открыть исходную сцену")
	open_scene_button.icon=ui.icon("PackedScene")
	open_scene_button.pressed.connect(open_selected)
	box.add_child(open_scene_button)
	insert_linked.text=L10n.t("Вставить связанный экземпляр")
	insert_linked.icon=ui.icon("Instance")
	insert_linked.tooltip_text=L10n.t("Нативный экземпляр .tscn; редактируйте исходник, а не его внутренние слои.")
	insert_linked.pressed.connect(func():
		if list.is_anything_selected():place(list.get_item_metadata(list.get_selected_items()[0]),true))
	box.add_child(insert_linked)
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
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(scan)
	scan()
	
func scan():
	files.clear()
	scene_files.clear()
	collect(EditorInterface.get_resource_filesystem().get_filesystem())
	files.sort()
	scene_files.sort()
	rebuild()

func collect(dir):
	if not dir:return
	for i in dir.get_file_count():
		var path=dir.get_file_path(i)
		if path.get_extension().to_lower()=="svg":files.append(path)
		elif path.get_extension().to_lower() in ["tscn","scn"]:scene_files.append(path)
	for i in dir.get_subdir_count():
		var child=dir.get_subdir(i)
		if child.get_name()!="addons":collect(child)

func rebuild():
	pending=false
	if not is_instance_valid(list):return
	var previous=list.get_item_metadata(list.get_selected_items()[0]) if list.is_anything_selected() else null
	generation+=1
	list.clear()
	var scene=EditorInterface.get_edited_scene_root()
	var items=files
	if source.selected==3:items=scene_files
	elif source.selected>0:
		items=[]
		if scene:
			for n in scene.find_children("*","Node2D",true,false):
				if n is Art and n.owner==scene and not SceneLink.root(n,scene) and (source.selected==1 or (n.symbol and n.symbol_master)):items.append(n)
	var keep={}
	for entry in items:
		var file=entry is String
		var path=entry if file else str(scene.get_path_to(entry))
		if not search.text.is_empty() and path.findn(search.text)<0:continue
		var image=fallback if source.selected!=3 else dock.get_theme_icon("PackedScene","EditorIcons")
		var i=list.add_item(path.get_file().get_basename() if file else str(entry.name),image)
		if entry is ImageLayer:
			if entry.source and entry.source.texture:list.set_item_icon(i,entry.source.texture)
		elif not file:
			var key=[]
			for shape in entry.document.shapes:key.append(shape.get_instance_id())
			if not thumbnails.has(key):thumbnails[key]=thumbnail(entry)
			keep[key]=thumbnails[key]
			list.set_item_icon(i,keep[key])
		list.set_item_tooltip(i,path)
		list.set_item_metadata(i,entry)
		if file and source.selected==0:EditorInterface.get_resource_previewer().queue_resource_preview(path,self,"preview",[generation,i])
		if is_same(entry,previous):list.select(i)
	thumbnails=keep
	if not list.is_anything_selected() and list.item_count:list.select(0)
	info.text=(L10n.t("%d объектов") % list.item_count) if list.item_count else (L10n.t("Нет совпадений") if search.text else L10n.t("Папка пуста"))
	insert.text=[L10n.t("Импортировать редактируемый SVG"),L10n.t("Копировать рисунок"),L10n.t("Создать экземпляр"),L10n.t("Вставить независимую Figure")][source.selected]
	insert.tooltip_text=L10n.t("Или перетащите из этой библиотеки на холст. ")+(L10n.t("Редактируемые кривые и исходная иерархия; не Texture2D") if source.selected==0 else (L10n.t("Общая геометрия, собственные привязки") if source.selected==2 else L10n.t("Независимая геометрия без привязок")))
	explain.text=L10n.t("Сцены из Godot · открыть исходник, вставить экземпляр со связью либо независимую Figure. Обычные сцены только открываются.") if source.selected==3 else L10n.t("Файлы из FileSystem Godot · SVG здесь → кривые и папки Atelier. Обычный импорт Godot → Texture2D в 2D.")
	explain.tooltip_text=explain.text
	update_state()

func thumbnail(art):
	var box=null
	var paths=""
	for s in art.document.shapes:
		if not s.curve or s.curve.point_count<2:continue
		var coords=PackedStringArray()
		for p in s.curve.get_baked_points():
			var q=s.matrix*p
			box=Rect2(q,Vector2.ZERO) if box==null else box.expand(q)
			coords.append("%f,%f"%[q.x,q.y])
		var d="M"+" L".join(coords)+(" Z" if s.closed else "")
		paths+='<path d="%s" fill="#%s" fill-opacity="%f" stroke="#%s" stroke-opacity="%f" stroke-width="%f"/>'%[d,s.fill.to_html(false),s.fill.a,s.stroke.to_html(false),s.stroke.a,s.width]
	if box==null:return fallback
	var edge=maxf(1, maxf(box.size.x,box.size.y)*1.2)
	var p=box.get_center()-Vector2.ONE*edge*0.5
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="%f %f %f %f">%s</svg>'%[p.x,p.y,edge,edge,paths]
	var img=Image.new()
	if img.load_svg_from_string(svg)!=OK:return fallback
	return ImageTexture.create_from_image(img)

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

func valid_resource(resource,link,scene):
	if resource is String:return FileAccess.file_exists(resource) and ((not link and resource.get_extension().to_lower()=="svg") or scene_files.has(resource))
	if not is_instance_valid(resource) or not resource is Art or resource.owner!=scene or not scene.is_ancestor_of(resource):return false
	if host.workspace.layers.protected(resource):return false
	if resource is ImageLayer:return not link and resource.source!=null and resource.source.texture!=null
	return not link or (resource.symbol!=null and resource.symbol_master)

func payload_for(index):
	var scene=EditorInterface.get_edited_scene_root()
	if index<0 or index>=list.item_count:return null
	var resource=list.get_item_metadata(index)
	if not (scene_insert_reason() if resource is String and scene_files.has(resource) else placement_reason()).is_empty():return null
	var link=source.selected==2
	if not valid_resource(resource,link,scene):return null
	return {"atelier_library":self,"item":resource,"link":link,"scene":scene,"destination":host.destination(),"figure":host.rig.root}

func accepts_drag(data):
	if not data is Dictionary or data.get("atelier_library")!=self:return false
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D or data.get("scene")!=scene:return false
	var resource=data.get("item")
	if not (scene_insert_reason() if resource is String and scene_files.has(resource) else placement_reason()).is_empty():return false
	if data.get("destination")!=host.destination() or data.get("figure")!=host.rig.root:return false
	if not data.get("link") is bool or not data.has("item"):return false
	if data.item is String and not files.has(data.item) and not scene_files.has(data.item):return false
	return valid_resource(data.item,data.link,scene)

func drop_at(data,world:Vector2):
	if not world.is_finite() or not accepts_drag(data):return false
	return place(data.item,data.link,world)

func update_state():
	var reason=placement_reason()
	var scene=EditorInterface.get_edited_scene_root()
	var selected=list.get_selected_items()
	var scene_reason=scene_insert_reason() if source.selected==3 else reason
	insert.disabled=not scene_reason.is_empty() or selected.is_empty() or not valid_resource(list.get_item_metadata(selected[0]),source.selected==2,scene)
	if not scene_reason.is_empty():insert.tooltip_text=scene_reason
	else:insert.tooltip_text=L10n.t("Вставить сохранённую Figure из .tscn в корень сцены. Изменения в открытом исходнике нужно сначала сохранить.") if source.selected==3 else L10n.t("Добавить из общей библиотеки или перетащить в холст Atelier.")
	reveal_file.visible=source.selected in [0,3]
	reveal_file.disabled=selected.is_empty()
	open_scene_button.visible=source.selected==3
	open_scene_button.disabled=selected.is_empty() or not scene_files.has(list.get_item_metadata(selected[0])) or not switch_reason().is_empty()
	var art=host.chosen
	insert_linked.visible=source.selected==3
	insert_linked.disabled=selected.is_empty() or not scene_reason.is_empty()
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

func sync():
	update_state()
	if source.selected in [1,2] and not pending:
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
	host.workspace.run("pick")
	info.text=L10n.t("Независимый шаблон создан. Переносите SVG или правьте ключи в копии.")
	info.tooltip_text=info.text
	return true


func drag_data(pos):
	var i=list.get_item_at_position(pos,true)
	var data=payload_for(i)
	if data==null:return null
	if not (data.item is String and scene_files.has(data.item)) and not host.workspace.layers.guard("library_insert"):return null
	var preview=Button.new()
	preview.text=list.get_item_text(i)
	preview.icon=list.get_item_icon(i)
	preview.add_theme_constant_override("icon_max_width",40)
	list.set_drag_preview(preview)
	return data

func add_item(i):
	if source.selected==3:
		if i>=0 and i<list.item_count:open_original(list.get_item_metadata(i))
		return
	if insert.disabled or i<0 or i>=list.item_count:return
	place(list.get_item_metadata(i),source.selected==2)

func place(resource,link,world=null):
	var scene_file=resource is String and scene_files.has(resource)
	if scene_file:
		var reason=scene_insert_reason()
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
		host.target=host.rig.root
		host.folder=host.destination()
		if not host.import_svg(resource,world):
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
	# Keep the imported unit selected, but the next click must select the
	# visible drawing; the dedicated Frame tool remains an explicit choice.
	host.workspace.run("pick")
	return true

func close():
	drop.library=null
	drop.queue_free()
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(scan)
	host.remove_dock(dock)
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
	if not path is String or not scene_files.has(path) or not FileAccess.file_exists(path):return false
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

func scene_insert_reason()->String:
	var scene=EditorInterface.get_edited_scene_root()
	var reason=switch_reason()
	if reason!="":return reason
	if not scene is Node2D or scene.scene_file_path=="" or scene.has_meta("atelier_group"):
		return L10n.t("Откройте сохранённую сцену Node2D вне Figure для вставки.")
	if host.workspace.layers.protected(scene):return L10n.t("Корень сцены защищён или скрыт.")
	if absf(scene.global_transform.determinant())<0.000001:return L10n.t("Корень имеет нулевой масштаб.")
	return ""

func insert_scene(path:String,world=null,linked=false)->bool:
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D or scene.scene_file_path=="" or scene.has_meta("atelier_group"):
		notice(L10n.t("Откройте сохранённую сцену Node2D вне Figure для вставки."))
		return false
	if path==scene.scene_file_path:
		notice(L10n.t("Нельзя вставить редактируемую сцену в саму себя."))
		return false
	var packed=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		notice(L10n.t("Не удалось открыть PackedScene."))
		return false
	var state=packed.get_state()
	for i in state.get_node_count():
		if state.get_node_instance(i):
			notice(L10n.t("Вложенные или наследованные сцены не поддерживаются в шаблоне Figure."))
			return false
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
	var clone=copier.make(candidate,candidate,true)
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
		host.workspace.run("pick")
		notice(L10n.t("Связанный экземпляр. Для правки откройте оригинал."))
		return true
	candidate.free()
	host.add_tree(scene,clone,L10n.t("Вставить независимую Figure"),world)
	host.focus(clone)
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
	for i in state.get_node_count():
		var p=str(state.get_node_path(i)).trim_prefix("./")
		if p.begins_with(prefix+"/"):return L10n.t("Есть переопределения внутренних узлов. Откройте оригинал.")
		if p==prefix:
			for j in state.get_node_property_count(i):
				var key=str(state.get_node_property_name(i,j))
				if key not in ["position","rotation","scale","skew","transform","visible","z_index","z_as_relative","modulate","self_modulate","metadata/atelier_group"]:
					return L10n.t("Неподдерживаемое переопределение корня. Откройте оригинал.")
	return ""

func make_unique()->bool:
	var scene=EditorInterface.get_edited_scene_root()
	var linked=SceneLink.root(host.chosen,scene)
	if not linked or linked!=host.chosen or linked.get_parent()!=scene or not switch_reason().is_empty():return false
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
	var clone=copier.make(linked,linked,true)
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
	host.workspace.run("pick")
	notice(L10n.t("Figure теперь независимая. Исходная сцена не меняется."))
	return true

func replace_instance(scene,from,to,index,linked):
	if from.get_parent()!=scene:return
	scene.remove_child(from)
	scene.add_child(to,true)
	if linked:to.owner=scene
	else:host.own(to,scene)
	scene.move_child(to,index)
	host.focus.call_deferred(to)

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
