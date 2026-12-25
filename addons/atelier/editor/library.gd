@tool
extends RefCounted

const Art=preload("../runtime/art.gd")
var host
var dock=EditorDock.new()
var search=LineEdit.new()
var source=OptionButton.new()
var list=ItemList.new()
var info=Label.new()
var insert=Button.new()
var files=[]
var pending=false
var generation=0
var fallback
var thumbnails={}
var symbol_button=Button.new()
var detach=Button.new()
var copy_template=Button.new()
var drop=preload("canvas_drop.gd").new()

func setup(plugin,ui):
	host=plugin
	dock.name="AtelierLibrary"
	dock.title="Библиотека"
	dock.dock_icon=ui.icon("FileSystem")
	dock.default_slot=EditorDock.DOCK_SLOT_LEFT_BR
	var box=VBoxContainer.new()
	dock.add_child(box)
	var row=HBoxContainer.new()
	box.add_child(row)
	source.add_item("SVG проекта")
	source.add_item("Рисунки сцены")
	source.add_item("Символы")
	source.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	source.item_selected.connect(func(_i):rebuild())
	row.add_child(source)
	var external=Button.new()
	external.icon=ui.icon("Folder")
	external.tooltip_text="Импортировать SVG с диска"
	external.pressed.connect(ui.run.bind("svg"))
	row.add_child(external)
	search.placeholder_text="Поиск по имени или папке"
	search.clear_button_enabled=true
	search.right_icon=ui.icon("Search")
	search.text_changed.connect(func(_q):rebuild())
	box.add_child(search)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y=95*ui.scale
	list.max_columns=0
	list.fixed_column_width=94*ui.scale
	list.fixed_icon_size=Vector2i(56,56)*ui.scale
	list.icon_mode=ItemList.ICON_MODE_TOP
	list.item_activated.connect(add_item)
	list.set_drag_forwarding(drag_data,Callable(),Callable())
	list.item_selected.connect(func(i):info.text=list.get_item_tooltip(i))
	box.add_child(list)
	info.clip_text=true
	box.add_child(info)
	insert.text="Добавить в сцену"
	insert.icon=ui.icon("Add")
	insert.pressed.connect(func():
		if list.is_anything_selected():add_item(list.get_selected_items()[0]))
	box.add_child(insert)
	var actions=HBoxContainer.new()
	box.add_child(actions)
	symbol_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	symbol_button.pressed.connect(symbol_action)
	actions.add_child(symbol_button)
	detach.text="Отвязать"
	detach.tooltip_text="Оставить геометрию, кости и локальные настройки"
	detach.pressed.connect(unlink)
	actions.add_child(detach)
	copy_template.text="Копировать шаблон (Figure)"
	copy_template.tooltip_text="Независимая копия всей Figure с её внутренним ригом, ключами, швами и SVG-источником"
	copy_template.pressed.connect(duplicate_template)
	box.add_child(copy_template)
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
	collect(EditorInterface.get_resource_filesystem().get_filesystem())
	files.sort()
	rebuild()

func collect(dir):
	if not dir:return
	for i in dir.get_file_count():
		var path=dir.get_file_path(i)
		if path.get_extension().to_lower()=="svg":files.append(path)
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
	if source.selected>0:
		items=[]
		if scene:
			for n in scene.find_children("*","Node2D",true,false):
				if n is Art and (source.selected==1 or (n.symbol and n.symbol_master)):items.append(n)
	var keep={}
	for entry in items:
		var file=entry is String
		var path=entry if file else str(scene.get_path_to(entry))
		if not search.text.is_empty() and path.findn(search.text)<0:continue
		var i=list.add_item(path.get_file().get_basename() if file else str(entry.name),fallback)
		if not file:
			var key=[]
			for shape in entry.document.shapes:key.append(shape.get_instance_id())
			if not thumbnails.has(key):thumbnails[key]=thumbnail(entry)
			keep[key]=thumbnails[key]
			list.set_item_icon(i,keep[key])
		list.set_item_tooltip(i,path)
		list.set_item_metadata(i,entry)
		if file:EditorInterface.get_resource_previewer().queue_resource_preview(path,self,"preview",[generation,i])
		if is_same(entry,previous):list.select(i)
	thumbnails=keep
	if not list.is_anything_selected() and list.item_count:list.select(0)
	info.text=("%d объектов" % list.item_count) if list.item_count else ("Нет совпадений" if search.text else "Папка пуста")
	insert.text=["Добавить в сцену","Копировать рисунок","Создать экземпляр"][source.selected]
	insert.tooltip_text="Перетащите на холст. "+("Общая геометрия, собственные привязки" if source.selected==2 else "Независимая геометрия без привязок")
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

func update_state():
	insert.disabled=list.item_count==0 or not EditorInterface.get_edited_scene_root() is Node2D
	var art=host.chosen
	var ok=is_instance_valid(art) and art is Art and art.owner==EditorInterface.get_edited_scene_root()
	symbol_button.disabled=not ok
	symbol_button.text="Создать символ"
	symbol_button.tooltip_text="Выберите рисунок в дереве сцены"
	detach.visible=false
	copy_template.disabled=not (is_instance_valid(art) and art is Node2D and art.has_meta("atelier_group") and art.owner==EditorInterface.get_edited_scene_root() and not host.workspace.layers.protected(art,true))
	if ok:
		symbol_button.tooltip_text=str(art.name)
		if art.symbol:
			var master=art.original()
			symbol_button.text="В библиотеке" if art.symbol_master else ("К оригиналу" if master else "Стать оригиналом")
			detach.visible=true
			detach.tooltip_text="Отделить оригинал и назначить следующий экземпляр оригиналом" if art.symbol_master and art.symbol_members().size()>1 else "Оставить геометрию, кости и локальные настройки"

func sync():
	update_state()
	var reason=host.workspace.layers.pose_lock_reason()
	detach.disabled=not reason.is_empty()
	if not reason.is_empty():
		insert.disabled=true
		symbol_button.disabled=true
		symbol_button.tooltip_text=reason
		detach.tooltip_text=reason
		copy_template.disabled=true
	if source.selected>0 and not pending:
		pending=true
		rebuild.call_deferred()

func symbol_action():
	if not host.workspace.layers.guard("new"):return
	var art=host.chosen
	if not art is Art:return
	host.workspace.stop()
	var master=art.original()
	if not master:
		var h=host.get_undo_redo()
		h.create_action("Создать символ",UndoRedo.MERGE_DISABLE,art)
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
	if not host.workspace.layers.guard("new"):return
	var art=host.chosen
	if not art is Art or not art.symbol or not detach.visible:return
	host.workspace.stop()
	var h=host.get_undo_redo()
	h.create_action("Отвязать символ",UndoRedo.MERGE_DISABLE,art)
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
	if not host.workspace.layers.guard("new"):return false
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
		info.text="Родитель Figure должен быть Node2D."
		info.tooltip_text=info.text
		return false
	var world_bounds=host.frame.bounds(source,true)
	var gap=maxf(24,world_bounds.size.x*0.15) if world_bounds!=null else 24.0
	var offset=Vector2((world_bounds.size.x if world_bounds!=null else 180)+gap,0)
	if parent and absf(parent.global_transform.determinant())>0.000001:copy.position+=parent.global_transform.affine_inverse().basis_xform(offset)
	else:copy.position+=offset
	copy.name=source.name+"_Copy"
	host.add_tree(parent,copy,"Копировать независимый шаблон")
	host.focus(copy)
	host.workspace.run("pick")
	info.text="Независимый шаблон создан. Переносите SVG или правьте ключи в копии."
	info.tooltip_text=info.text
	return true


func drag_data(pos):
	if not host.workspace.layers.guard("new"):return null
	var i=list.get_item_at_position(pos,true)
	if i<0 or insert.disabled:return null
	var preview=Button.new()
	preview.text=list.get_item_text(i)
	preview.icon=list.get_item_icon(i)
	preview.add_theme_constant_override("icon_max_width",40)
	list.set_drag_preview(preview)
	return {"atelier_library":self,"item":list.get_item_metadata(i),"link":source.selected==2,"scene":EditorInterface.get_edited_scene_root()}

func add_item(i):
	if insert.disabled or i<0 or i>=list.item_count:return
	place(list.get_item_metadata(i),source.selected==2)

func place(resource,link,world=null):
	if not host.workspace.layers.guard("new"):return
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D:return
	if not resource is String and (not is_instance_valid(resource) or not scene.is_ancestor_of(resource)):return
	if link and (not resource.symbol or not resource.symbol_master or resource.owner!=scene):return
	host.workspace.enabled.button_pressed=true
	host.workspace.stop()
	if not is_instance_valid(host.rig.root):host.new_group()
	if resource is String:
		host.target=host.rig.root
		host.folder=host.destination()
		if not host.import_svg(resource):
			info.text=host.label.text
			info.tooltip_text=info.text
			return
		if host.label.tooltip_text!="":
			info.text=host.label.text
			info.tooltip_text=host.label.tooltip_text
	else:
		var copy=host.item(resource.name,null,true)
		if link:
			copy.symbol=resource.symbol
			copy.document={"shapes":resource.document.shapes.duplicate()}
		else:copy.document={"shapes":resource.document.get("shapes",[]).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)}
		copy.transform=host.destination().global_transform.affine_inverse()*resource.global_transform
		copy.position+=Vector2(16,16)
		host.add_tree(host.destination(),copy,"Создать экземпляр" if link else "Копировать рисунок")
		host.focus(copy)
	if world!=null:
		var node=host.chosen
		var bounds=host.frame.bounds(node)
		node.global_position+=world-(node.to_global(bounds.get_center()) if bounds!=null else node.global_position)
	# Keep the imported unit selected, but the next click must select the
	# visible drawing; the dedicated Frame tool remains an explicit choice.
	host.workspace.run("pick")

func close():
	drop.library=null
	drop.queue_free()
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(scan)
	host.remove_dock(dock)
	dock.queue_free()

