@tool
extends Node
## One picker and preflight for scene insertions, new tabs and portable projects.
## No provisional Figure or files are created while a dialog is open.
const L10n=preload("localization.gd")
const Adapter=preload("file_adapter.gd")
const Documents=preload("document_store.gd")
var output=preload("artwork_output.gd").new()
var svg_output=preload("svg_output.gd").new()
var file_menu:PopupMenu
var destination:=EditorFileDialog.new()
var opening:=""
var loading:=""
const Art=Adapter.Art
const Layer=Adapter.Layer
const BITMAP_FILTER="*.png,*.jpg,*.jpeg,*.svg ; PNG / JPEG / SVG"
const FORMATS="*.png,*.jpg,*.jpeg,*.svg,*.fla,*.xfl,DOMDocument.xml ; Atelier 2D"
const LIMIT=32
var host
var screen
var layers
var picker:EditorFileDialog
var question:=ConfirmationDialog.new()
var detail:=TextEdit.new()
var mode:=OptionButton.new()
var symbol:=OptionButton.new()
var markers:=CheckBox.new()
var resolution:=OptionButton.new()
var report:=AcceptDialog.new()
var report_text:=TextEdit.new()
var plans:=[]
var index:=0
var scene
var parent
var replacement
var create_figure:=false
var intent:="auto"
var world
var last_report:=""

func setup(edit):
	screen=edit
	host=edit.host
	layers=host.workspace.layers
	layers.files=self
	edit.reference.mount_footer(layers)
	edit.add_child(self)
	output.setup(self)
	svg_output.setup(self)
	add_child(destination)
	destination.access=EditorFileDialog.ACCESS_FILESYSTEM
	destination.file_mode=EditorFileDialog.FILE_MODE_OPEN_DIR
	destination.dir_selected.connect(save_document)
	destination.canceled.connect(cancel)
	picker=host.dialog
	picker.access=EditorFileDialog.ACCESS_FILESYSTEM
	picker.files_selected.connect(submit)
	picker.file_selected.connect(func(path):submit(PackedStringArray([path])))
	picker.canceled.connect(cancel)
	edit.add_child(question)
	question.dialog_hide_on_ok=false
	question.confirmed.connect(confirm)
	question.canceled.connect(cancel)
	var box:=VBoxContainer.new()
	question.add_child(box)
	for control in [detail,mode,symbol,markers,resolution]:box.add_child(control)
	markers.tooltip_text=L10n.pair("Сохранить служебные контуры скрытыми и добавить Marker2D для привязки костей. По умолчанию флажок выключен: исходные метки остаются видимыми.","Keep the original guide outlines hidden and add Marker2D bone snap targets. Off by default: keeps the original marks.")
	symbol.fit_to_longest_item=false
	symbol.get_popup().max_size.y=roundi(440*EditorInterface.get_editor_scale())
	question.ok_button_text=L10n.pair("Добавить","Add")
	detail.editable=false
	detail.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	detail.custom_minimum_size=Vector2(470,164)*EditorInterface.get_editor_scale()
	detail.size_flags_vertical=Control.SIZE_EXPAND_FILL
	mode.item_selected.connect(func(_i):update_resolution())
	for scale in [1,2,3,4,8]:
		resolution.add_item(L10n.pair("Разрешение SVG · %d×","SVG resolution · %d×")%scale,scale)
	report.title=L10n.pair("Отчёт о файле","File report")
	edit.add_child(report)
	report.add_child(report_text)
	report_text.editable=false
	report_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	report_text.custom_minimum_size=Vector2(510,230)*EditorInterface.get_editor_scale()
	edit.button(edit.svg_issue,L10n.pair("Отчёт","Report"),func():
		report_text.text=last_report
		report.popup_centered_clamped())
	edit.get_window().files_dropped.connect(external_drop)
	host.get_undo_redo().version_changed.connect(clear_report)
	if Documents.STARTUP in OS.get_cmdline_user_args():
		activate.call_deferred(str(ProjectSettings.get_setting("application/run/main_scene","")),"","")

func clear_report():
	if last_report=="":return
	if layers.status.text==last_report.get_slice("\n",0):layers.status.text=""
	screen.svg_issue.hide()
	last_report=""

func cancel():
	opening=""
	plans.clear()
	index=0
	replacement=null
	parent=null
	scene=null
	world=null
	intent="auto"
	create_figure=false
	question.hide()
	question.ok_button_text=L10n.pair("Добавить","Add")

func message(summary:String,details:String="",failed:=false):
	last_report=summary+("\n"+details if details!="" else "")
	host.label.text=summary
	host.label.tooltip_text=details
	layers.status.text=summary
	layers.status.tooltip_text=details
	if screen.active:
		screen.svg_reason.text=summary.get_slice("\n",0).left(156)
		screen.svg_reason.tooltip_text=last_report
		screen.svg_reason.add_theme_color_override("font_color",Color("ffb58c" if failed else "a0d8c6"))
		screen.svg_issue.show()

func fail(reason:String,path:String="")->bool:
	var short=L10n.pair("Файл не открыт","File not opened") if opening!="" else L10n.pair("Файл не добавлен","File not added")
	if path!="":short+=" · "+path.get_file()
	message(short+" · "+reason.get_slice("\n",0),reason,true)
	cancel()
	return false

func _ready_for_import()->bool:
	if opening!="":
		return scene==EditorInterface.get_edited_scene_root() and can_switch()
	return is_instance_valid(scene) and EditorInterface.get_edited_scene_root()==scene and scene is Node2D and not screen.gesture_active() and not screen.motion_visible() and not host.rig.has_preview() and not host.group_keys.active and layers.pose_lock_reason().is_empty()

func _can_insert()->bool:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or layers.protected(parent):return false
	if parent!=scene and parent.owner!=scene:return false
	if create_figure:return parent==scene
	if parent is Art:return false
	if replacement!=null:
		return is_instance_valid(replacement) and replacement.get_parent()==parent and not layers.protected(replacement)
	return parent.has_meta("atelier_group") or (parent is Layer and is_instance_valid(parent.figure))

func begin(target=null,kind:="auto",replace=null,at=null)->bool:
	if busy():return false
	cancel()
	clear_report()
	scene=EditorInterface.get_edited_scene_root()
	screen.svg_issue.hide()
	if not _ready_for_import():return fail(L10n.pair("Откройте сцену Node2D и завершите правку позы или жест.","Open a Node2D scene and finish the current edit or pose."))
	intent=kind
	replacement=replace
	world=at
	if kind=="reference":
		if screen.reference.can_choose():return true
		return fail(L10n.pair("Откройте Edit и снимите замок подложки.","Open Edit and unlock the reference."))
	parent=target
	if parent==null:
		var selected=EditorInterface.get_selection().get_selected_nodes()
		for n in selected:
			if n is Layer or n.has_meta("atelier_group"):
				var dest=n.get_parent() if n is Art else n
				if parent!=null and parent!=dest:return fail(L10n.pair("Выберите одну группу назначения.","Choose one destination group."))
				parent=dest
		if parent==null:parent=host.rig.root if is_instance_valid(host.rig.root) else host.sole_figure(scene)
		if parent==null:
			if scene.has_meta("atelier_group"):parent=scene
			else:
				for n in scene.find_children("*","Node2D",true,false):
					if n.has_meta("atelier_group") and n.owner==scene:
						return fail(L10n.pair("Выберите открытую группу Figure.","Select an unlocked Figure."))
				create_figure=true
				parent=scene
	if not _can_insert():return fail(L10n.pair("Нужна видимая незаблокированная группа этой сцены.","Choose a visible, unlocked local group."))
	return true

func open(target=null):
	if begin(target):show_picker()

func busy()->bool:
	return loading!="" or destination.visible or question.visible or picker.visible or output.busy() or svg_output.busy()

func can_switch()->bool:
	return host.workspace.library.switch_reason()=="" and not screen.motion_visible() and not host.group_keys.active and not host.workspace.key_held() and not host.keys.editing()

func start_document(portable:=false)->bool:
	if busy():return false
	cancel()
	clear_report()
	opening="project" if portable else "tab"
	scene=EditorInterface.get_edited_scene_root()
	if not can_switch():return fail(L10n.pair("Завершите текущую правку.","Finish the current edit first."))
	return true

func open_document(portable:=false):
	if start_document(portable):show_picker()

func save_document(folder:String="")->bool:
	if plans.size()!=1 or opening=="" or not _ready_for_import() or (opening=="project")!=(folder!=""):
		return fail(L10n.pair("Документ изменился. Откройте файл заново.","Document changed. Open the file again."))
	var plan=plans[0]
	var result=Documents.new().create(plan,folder)
	if result.has("error"):return fail(result.error,plan.path)
	var summary=plan.path.get_file()+" · "+describe(plan)
	var lines=PackedStringArray([result.path])
	lines.append_array(plan.warnings)
	cancel()
	if folder!="":
		var project=result.folder.path_join("project.godot")
		var pid=OS.create_process(OS.get_executable_path(),["--editor","--path",result.folder,"res://"+result.names[0],"--",Documents.STARTUP])
		var info=L10n.pair("Проект создан · ","Project created · ") if pid>0 else L10n.pair("Откройте в Godot · ","Open in Godot · ")
		message(info+project,summary+"\n"+"\n".join(lines),pid<=0)
		return true
	var fs=EditorInterface.get_resource_filesystem()
	for file in result.names:fs.update_file(result.folder.path_join(file))
	loading=result.path
	open_tab.call_deferred(result.path,summary,"\n".join(lines))
	return true

func open_tab(path:String,summary:String,details:String):
	EditorInterface.open_scene_from_path(path)
	activate(path,summary,details)

func activate(path:String,summary:String,details:String):
	# Wait for the requested native tab. Keep the scene that was active
	# during preflight, including its selection and undo history, untouched.
	if path.begins_with("uid://"):path=ResourceUID.get_id_path(ResourceUID.text_to_id(path))
	if path=="":return
	loading=path
	for _step in 300:
		await get_tree().process_frame
		var root=EditorInterface.get_edited_scene_root()
		if not is_instance_valid(root) or root.scene_file_path!=path or not root.is_inside_tree():continue
		EditorInterface.set_main_screen_editor("Edit")
		layers.show()
		host.workspace.run("pick")
		var selected=root
		for node in root.get_children():
			if node is Layer and not layers.protected(node):
				selected=node
				break
		# A Studio scene may wrap one local Figure in an ordinary Node2D.
		# Preserve explicit layer selection and never guess between Figures.
		if selected==root and not root.has_meta("atelier_group"):
			var figure=host.sole_figure(root)
			if figure:selected=figure
		host.focus(selected)
		EditorInterface.set_main_screen_editor("Edit")
		layers.refresh()
		if summary!="":message(summary,details)
		for _frame in 3:await get_tree().process_frame
		if root==EditorInterface.get_edited_scene_root() and screen.active:
			screen.canvas.fit()
			screen.canvas.grab_focus()
		loading=""
		return
	loading=""
	message(L10n.pair("Сцена сохранена. Откройте её в Godot.","Scene saved. Open it in Godot."),path,true)

func open_reference():
	if begin(null,"reference"):show_picker()

func open_image():
	if begin(null,"image"):show_picker()

func replace_image(node):
	if node is Adapter.ImageLayer and begin(node.get_parent(),"image",node):show_picker()

func show_picker():
	picker.file_mode=EditorFileDialog.FILE_MODE_OPEN_FILE if replacement or opening!="" else EditorFileDialog.FILE_MODE_OPEN_FILES
	picker.title=L10n.pair("Добавить файл…","Add File…")
	picker.filters=PackedStringArray([FORMATS,BITMAP_FILTER,"*.fla,*.xfl,DOMDocument.xml ; Animate / XFL"]) if intent=="auto" else PackedStringArray([BITMAP_FILTER])
	if opening=="tab":picker.title=L10n.pair("Открыть файл · новый документ Atelier","Open File · New Atelier Document")
	elif opening=="project":picker.title=L10n.pair("Открыть как проект · выбрать исходный файл","Open as Project · Choose a Source File")
	elif intent=="reference":picker.title=L10n.pair("Подложка · файл или серия кадров","Reference · file or frame sequence")
	elif intent=="image":picker.title=L10n.pair("Заменить изображение" if replacement else "Слой изображения","Replace Image" if replacement else "Image Layer")
	if screen.active and host.picking.mode=="":host.picking.mode="pick"
	picker.popup_centered_ratio(0.7)

func drop(paths,target=null,at=null)->bool:
	if paths.size()==1 and target==null and not EditorInterface.get_edited_scene_root() is Node2D:
		return start_document() and submit(paths)
	if not begin(target,"auto",null,at):return false
	return submit(paths)

func external_drop(paths,window_point=null):
	if not screen.active or question.visible or picker.visible:return
	# Detached docks have their own viewport. Query each control directly
	# unless the sender already supplied a coordinate in the editor window.
	var pos=layers.list.get_local_mouse_position() if window_point==null else layers.list.get_global_transform_with_canvas().affine_inverse()*window_point
	if layers.list.is_visible_in_tree() and Rect2(Vector2.ZERO,layers.list.size).has_point(pos):
		drop(paths,layers.file_target(pos))
		return
	pos=screen.canvas.get_local_mouse_position() if window_point==null else screen.canvas.get_global_transform_with_canvas().affine_inverse()*window_point
	if Rect2(Vector2.ZERO,screen.canvas.size).has_point(pos):drop(paths,null,screen.canvas.camera().affine_inverse()*pos)

func submit(paths)->bool:
	if not _ready_for_import():return fail(L10n.pair("Сцена изменилась.","Scene has changed."))
	if paths.is_empty():cancel();return false
	if intent=="reference" and paths.size()>1:
		var before=screen.reference.snapshot()
		screen.reference.picking_for=screen.reference.scene_id
		var success=screen.reference.load_files(PackedStringArray(paths))
		if success:remember_reference(before)
		cancel()
		return success
	if paths.size()>LIMIT or ((opening!="" or replacement!=null) and paths.size()!=1):
		return fail(L10n.pair("До 32 файлов за раз. Для замены выберите один.","Up to 32 files per batch. Choose one to replace."))
	var decoded:=0
	var bytes:=0
	for path in paths:
		var file=FileAccess.open(path,FileAccess.READ)
		if not file:return fail(L10n.pair("Нет доступа к файлу.","Cannot access file."),path)
		bytes+=file.get_length()
		if bytes>128*1024*1024:return fail(L10n.pair("Пакет больше 128 МБ.","Batch exceeds 128 MB."),path)
		var plan=Adapter.prepare(path,intent)
		if plan.has("error"):return fail(plan.error,path)
		if plan.get("pixels",{}).has("image"):decoded+=plan.pixels.image.get_data_size()
		if decoded>192*1024*1024:return fail(L10n.pair("Слишком много пикселей. Разделите пакет.","Too many decoded pixels. Split this batch."))
		plans.append(plan)
	return advance()

func option(label:String,id:String):
	mode.add_item(label)
	mode.set_item_metadata(mode.item_count-1,id)

func advance()->bool:
	while index<plans.size() and not plans[index].choice:index+=1
	if index==plans.size():return commit()
	var plan=plans[index]
	question.title=plan.path.get_file()
	if opening!="":question.ok_button_text=L10n.pair("Выбрать папку…","Choose Folder…") if opening=="project" else L10n.pair("Открыть","Open")
	var lines=plan.warnings.duplicate()
	lines.insert(0,destination_summary())
	mode.clear()
	symbol.clear()
	symbol.visible=plan.mode=="animate" and not plan.get("symbols",{}).is_empty()
	mode.visible=not symbol.visible
	if plan.mode=="animate":
		lines.insert(0,plan.summary)
		lines.insert(1,L10n.pair("Контуры, символы и выдержанные кадры. ActionScript, звук и полная интерполяция Animate недоступны.","Supported vectors, symbols and held frames. ActionScript, audio and full Animate tweening are unavailable."))
		if opening!="" and not plan.library.is_empty():
			lines.insert(1,L10n.pair("Выберите начальную композицию. Все символы сохранятся в Библиотека → Animate.","Choose the initial composition. All symbols will be available in Library → Animate."))
		option(L10n.pair("Поддержанные слои и кадры Animate","Supported Animate layers and frames"),"animate")
		if plan.has_stage:
			symbol.add_item(L10n.pair("Основные сцены Animate","Animate stages"))
			symbol.set_item_metadata(0,"")
		for id in plan.symbols:
			symbol.add_item(id)
			symbol.set_item_metadata(symbol.item_count-1,id)
		symbol.select(0)
	if not plan.get("doc",{}).is_empty():
		lines.append(describe(plan))
		option(L10n.pair("Редактируемые контуры с указанными потерями","Editable artwork with listed omissions") if plan.doc.partial else L10n.pair("Редактируемые контуры","Editable artwork"),"vector")
		if not plan.doc.anchors.is_empty():
			markers.text=L10n.pair("Метки в Marker2D · %d · скрыть контуры","Guide marks as Marker2D · %d · hide outlines")%plan.doc.anchors.size()
			markers.button_pressed=false
			lines.insert(0,markers.tooltip_text)
	if plan.get("pixels",{}).has("image"):
		var data=plan.pixels
		lines.append_array(data.warnings)
		lines.append(L10n.pair("Размер рисунка %s · начало %s","Drawing size %s · origin %s")%[data.size,data.get("origin",Vector2.ZERO)])
		if intent!="reference":option(L10n.pair("Весь рисунок · слой изображения","Full drawing · Image layer"),"image")
		if opening=="" and intent!="image" and plans.size()==1 and screen.reference.can_choose():
			option(L10n.pair("Подложка · только в редакторе","Reference · editor only"),"reference")
	if mode.item_count==0:return fail("\n".join(lines),plan.path)
	detail.text="\n".join(lines)
	mode.select(0)
	resolution.select(0)
	update_resolution()
	question.popup_centered_clamped()
	return true

func update_resolution():
	if mode.selected<0:return
	markers.visible=mode.get_selected_metadata()=="vector" and not plans[index].doc.anchors.is_empty()
	resolution.visible=mode.get_selected_metadata() in ["image","reference"]
	if not resolution.visible:return
	var size:Vector2=plans[index].pixels.size
	for i in resolution.item_count:
		var pixels=(size*resolution.get_item_id(i)).ceil()
		resolution.set_item_disabled(i,pixels.x>Adapter.SvgRaster.MAX_SIDE or pixels.y>Adapter.SvgRaster.MAX_SIDE or pixels.x*pixels.y>Adapter.SvgRaster.MAX_PIXELS)
		resolution.set_item_text(i,L10n.pair("Разрешение","Resolution")+" · %d×   %d × %d px"%[resolution.get_item_id(i),pixels.x,pixels.y])

func confirm():
	if index>=plans.size() or mode.selected<0:return
	var plan=plans[index]
	plan.mode=mode.get_selected_metadata()
	if plan.mode=="vector":
		plan.doc.use_markers=markers.visible and markers.button_pressed
		if plan.doc.use_markers:plan.warnings.append(markers.text)
	if plan.mode=="animate" and not Adapter.choose_symbol(plan,symbol.get_selected_metadata()):
		detail.text=L10n.pair("Нет видимых контуров. Выберите другой символ.","No visible paths. Choose a different symbol.")
		return
	if plan.mode in ["image","reference"]:
		var scale=float(resolution.get_selected_id())
		if scale!=1:
			var data=Adapter.SvgRaster.rasterize(plan.path,scale)
			if data.has("error"):detail.text=data.error;return
			var total=data.image.get_data_size()
			for other in plans:
				if not is_same(other,plan) and other.get("pixels",{}).has("image"):total+=other.pixels.image.get_data_size()
			if total>192*1024*1024:
				detail.text=L10n.pair("Слишком много пикселей. Уменьшите разрешение или разделите пакет.","Reduce resolution or split the batch.")
				return
			plan.pixels=data
			plan.scale=scale
		plan.warnings=plan.pixels.warnings
	else:plan.erase("pixels")
	question.hide()
	index+=1
	advance()

func remember_reference(old):
	var history=host.get_undo_redo()
	var ref=screen.reference
	history.create_action(L10n.pair("Подложка","Reference"),UndoRedo.MERGE_DISABLE,scene)
	history.add_do_method(ref,"restore_snapshot",ref.snapshot())
	history.add_undo_method(ref,"restore_snapshot",old)
	history.commit_action(false)

func commit()->bool:
	if not _ready_for_import():return fail(L10n.pair("Сцена изменилась.","Scene has changed."))
	if opening=="tab":return save_document()
	if opening=="project":
		destination.title=L10n.pair("Выберите папку для нового проекта · ","Choose a parent folder for a new project · ")+Documents.name_for(plans[0].path)
		var dir:=ProjectSettings.globalize_path(str(plans[0].path)).get_base_dir()
		if not Documents.project_parent_ok(dir):
			dir=ProjectSettings.globalize_path("res://project.godot").get_base_dir().get_base_dir()
		if Documents.project_parent_ok(dir):destination.current_dir=dir
		destination.popup_centered_ratio(0.7)
		return true
	if plans.size()==1 and plans[0].mode=="reference":
		var plan=plans[0]
		var data=plan.pixels
		var ref=screen.reference
		var old=ref.snapshot()
		if not ref.install(plan.path,data.image,data.size,plan.get("scale",1.0),data.warnings,data.get("origin",Vector2.ZERO)):
			return fail(L10n.pair("Подложка заблокирована.","Reference locked."))
		remember_reference(old)
		var lines=PackedStringArray([L10n.pair("Размер %s · начало %s · только редактор","Size %s · origin %s · editor only")%[data.size,data.get("origin",Vector2.ZERO)]])
		lines.append_array(data.warnings)
		message(L10n.pair("Подложка · ","Reference · ")+plan.path.get_file(),"\n".join(lines))
		cancel()
		return true
	if not _can_insert():return fail(L10n.pair("Цель больше недоступна.","Destination no longer available."))
	var nodes:=[]
	var lines:=PackedStringArray()
	for plan in plans:
		var built=Adapter.build(plan)
		if built.is_empty():
			for n in nodes:n.free()
			return fail(L10n.pair("Не удалось собрать слой.","Could not build layer."),plan.path)
		nodes.append_array(built)
		lines.append(plan.path.get_file()+" · "+describe(plan))
		lines.append_array(plan.warnings)
	var counts:=[0,0,0]
	for root in nodes:
		for n in [root]+root.find_children("*","Node2D",true,false):
			if n is Art:
				counts[0]+=1
				counts[1]+=n.document.get("shapes",[]).size()
			elif n is Layer or n.has_meta("atelier_group"):counts[2]+=1
	if replacement!=null:
		var temp=nodes[0]
		host.change(replacement,"source",replacement.source,temp.source,L10n.pair("Заменить изображение","Replace Image"))
		temp.free()
		host.focus(replacement)
	else:
		insert(nodes)
	var dest=scene.scene_file_path if scene.scene_file_path!="" else L10n.pair("несохранённая сцена","unsaved scene")
	lines.append(L10n.pair("Ресурсы встроены в сцену · ","Embedded in scene · ")+dest)
	message(L10n.pair("Слоёв %d · контуров %d · групп %d","%d layers · %d shapes · %d groups")%counts,"\n".join(lines))
	cancel()
	return true

func destination_summary()->String:
	if opening=="tab":
		return L10n.pair("Назначение · новый документ Atelier","Destination · new Atelier document")
	if opening=="project":
		return L10n.pair("Назначение · отдельный проект Godot","Destination · separate Godot project")
	if intent=="reference":
		return L10n.pair("Назначение · подложка редактора","Destination · editor reference")
	if create_figure:
		return L10n.pair("Назначение · новая Figure в текущей сцене","Destination · new Figure in this scene")
	if is_instance_valid(parent):
		return L10n.pair("Назначение · ","Destination · ")+str(scene.get_path_to(parent))
	return ""

func describe(plan:Dictionary)->String:
	if plan.mode=="animate":return plan.summary+(" · "+plan.symbol if plan.get("symbol","")!="" else "")
	if plan.mode=="image":
		var data=plan.pixels
		return L10n.pair("Изображение · %d × %d px · размер на холсте %s","Image · %d × %d px · canvas size %s")%[data.image.get_width(),data.image.get_height(),data.size]
	var gradients=0
	for shape in plan.doc.shapes:
		if shape.fill_gradient or shape.stroke_gradient:gradients+=1
	var result=L10n.pair("Редактируемый SVG · фигур %d · с градиентом %d","Editable SVG · %d shapes · %d with gradients")%[plan.doc.shapes.size(),gradients]
	var page=plan.doc.get("page_size",Vector2.ZERO)
	if page!=Vector2.ZERO:
		result+="\n"+L10n.pair("Кадр %s · начало (0, 0) в координатах импорта","Viewport %s · origin (0, 0) in import coordinates")%page
	return result

func insert(nodes:Array):
	var previous=EditorInterface.get_selection().get_selected_nodes()
	var history=host.get_undo_redo()
	var target=parent
	var wrap=create_figure and nodes.any(func(n):return not n.has_meta("atelier_group"))
	history.create_action(L10n.pair("Добавить файл","Add File"),UndoRedo.MERGE_DISABLE,scene)
	if wrap:
		target=Node2D.new()
		target.name="Figure"
		target.set_meta("atelier_group",true)
		var skeleton:=Skeleton2D.new()
		skeleton.name="Skeleton2D"
		target.add_child(skeleton)
		history.add_do_method(host,"attach",scene,target,scene)
		history.add_do_reference(target)
	for n in nodes:
		if world is Vector2:history.add_do_method(host,"attach_at_world",target,n,scene,world)
		else:history.add_do_method(host,"attach",target,n,scene)
		history.add_do_reference(n)
		history.add_undo_method(target,"remove_child",n)
	if wrap:history.add_undo_method(scene,"remove_child",target)
	history.add_do_method(self,"select_import",scene,nodes)
	history.add_undo_method(self,"select_import",scene,previous)
	history.commit_action()
	if screen.active and world==null:fit_inserted(scene,nodes)

func fit_inserted(root,nodes:Array):
	# The report, Inspector and Reference footer all change the available
	# canvas. Wait for the containers to settle before centering the drawing.
	await get_tree().process_frame
	await get_tree().process_frame
	if root!=EditorInterface.get_edited_scene_root() or not screen.active:return
	var current=EditorInterface.get_selection().get_selected_nodes()
	if current.size()==nodes.size() and nodes.all(func(n):return current.has(n)):fit_selection()

func select_import(root,nodes):
	if root!=EditorInterface.get_edited_scene_root():return
	host.rig.select(host.rig.OFF)
	host.picking.select_nodes(nodes.filter(func(n):return is_instance_valid(n) and n.is_inside_tree()))
	if nodes.size()==1 and is_instance_valid(nodes[0]):layers.reveal(nodes[0])
	host.workspace.run("pick")
	host.redraw_atelier()

func fit_reference():
	if screen.active:screen.reference.fit_reference()

func fit_selection():
	if not screen.active or screen.gesture_active():return
	var bounds=null
	for n in EditorInterface.get_selection().get_selected_nodes():
		if not n is Node2D:continue
		var box=host.frame.bounds(n,true)
		if box!=null:bounds=box if bounds==null else bounds.merge(box)
	if bounds!=null:screen.canvas.fit_rect(bounds)
