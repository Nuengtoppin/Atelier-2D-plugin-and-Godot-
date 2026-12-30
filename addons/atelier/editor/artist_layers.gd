@tool
extends RefCounted
const L10n = preload("localization.gd")

const SceneLink=preload("scene_link.gd")
const Art=preload("../runtime/art.gd")
const Contour = preload("contour.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const Layer=preload("../runtime/layer.gd")
const VECTOR_TOOLS=["pencil","erase_path","scissors","pen","nodes","fill","fx","slide","joins","patch","seam","linewarp","linebone","physics","surface","keys","group_keys"]
var host
var files
var dock=EditorDock.new()
var box=VBoxContainer.new()
var list=Tree.new()
const Shared=preload("../runtime/shared_parameter.gd")
var relations=preload("figure_links.gd").new()
var links_menu=PopupMenu.new()
var link_owner
var layer_icons=preload("layer_icons.gd").new()
var context=PopupMenu.new()
var status=Label.new()
var note=Label.new()
var header=Label.new()
var add_menu=MenuButton.new()
var fit_button:Button
var opacity=preload("layer_opacity.gd").new()
var context_parent
var open_button:Button
var earlier:Button
var later:Button
var edit_button:Button
var fill_button:Button
var pick_button:Button
var help_button:MenuButton
var legacy_rows=[]
var style_bar:HBoxContainer
var edit_row:HBoxContainer
var edit_figure:=MenuButton.new()
var projected_root
var show_roots:=false
var figure_choices:=[]
var edit_new:Button
var edit_folder:Button
var edit_more:MenuButton
var edit_controls=false
var layer_filter=LineEdit.new()
var filter_collapsed={}
var filter_scope:Node
var focus_back=Button.new()
var scene
var items={}
var ink_rows=preload("ink_rows.gd").new()
var deformers = preload("deformer_rows.gd").new()
var rows=[]
var order=[]
var selected=[]
var reveal_target
var signature=[]
var commands=[]
var context_groups={}
var syncing=false
var queued=false
var pending_selection=false
var alive=false
var primitive_mode=""
var primitive_drawn=false
var primitive_drag=false
var primitive_start=Vector2.ZERO
var primitive_end=Vector2.ZERO
var primitive_scene
var primitive_parent
var primitive_parent_required=false
var implicit_parent=false
var primitive_append=false
var primitive_append_explicit=false
var primitive_target:Art
var samples=PackedVector2Array()
var ink_owner
var ink_color:Color
var ink_axis := Vector2.ZERO
var constrain_ink := false
var ink_width:float
var ink_frame:Transform2D

const RenamePlan=preload("layer_rename.gd")
const RENAME=901
const FRONT=902
const BACK=903
const GROUP_LAYERS=904
const UNGROUP_LAYERS=905
const DRAW_ORDER_GROUP=906
const ADD_FILE=907
const FIT_SELECTION=908
const REPLACE_IMAGE=909
const DUPLICATE_IMAGE=910
const DELETE_IMAGE=911
const ADD_REFERENCE=912
const FIT_REFERENCE=913
const MOVE_PARENT=914
const FOCUS_GROUP=915
const LOCK_LAYER=916
const FLIP_X=917
const FLIP_Y=918
const COPY_DRAWING=919
const COPY=920
const PASTE=921
var clipboard=preload("drawing_clipboard.gd").new()
var context_from_layers=false
const DrawOrderGroup=preload("draw_order_group.gd")
var rename_dialog=ConfirmationDialog.new()
var rename_field=LineEdit.new()
var rename_error=Label.new()
var rename_target
var rename_before
var rename_path=""

func setup_files():
	var row=toolbar_row()
	add_menu.text=L10n.pair("Добавить","Add")
	add_menu.icon=host.workspace.icon("Add")
	add_menu.tooltip_text=L10n.pair("Добавить файл или подложку","Add a file or reference")
	row.add_child(add_menu)
	var popup=add_menu.get_popup()
	add_file_commands(popup)
	popup.add_separator()
	popup.add_item(L10n.pair("Вписать выделение","Fit Selection"),FIT_SELECTION)
	popup.add_item(L10n.pair("Вписать подложку","Fit Reference"),FIT_REFERENCE)
	popup.id_pressed.connect(func(id):
		context_parent=null
		on_command(id))
	header.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.text=L10n.pair("Слои","Layers")
	header.clip_text=true
	header.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	header.resized.connect(func():
		if header.size.x>=132*EditorInterface.get_editor_scale():header.text=L10n.pair("Ближние сверху","Front layers first")
		else:header.text=L10n.pair("Слои","Layers"))
	header.tooltip_text=L10n.t("Слои Atelier · верхние ближе к зрителю")
	row.add_child(header)
	var fit_title=L10n.pair("Вписать выделение","Fit Selection")
	fit_button=button(row,fit_title,fit_title,on_command.bind(FIT_SELECTION))
	layer_icon(fit_button,"CenterView")

func add_file_commands(menu):
	menu.add_item(L10n.pair("Добавить файл…","Add File…"),ADD_FILE)
	menu.add_item(L10n.pair("Подложка…","Reference…"),ADD_REFERENCE)

func is_image(n):
	return is_instance_valid(n) and n is ImageLayer

func image_commands(menu,n):
	if not is_image(n):return
	menu.add_item(L10n.pair("Заменить изображение…","Replace Image…"),REPLACE_IMAGE)
	menu.add_item(L10n.pair("Дублировать изображение","Duplicate Image"),DUPLICATE_IMAGE)
	menu.add_item(L10n.pair("Удалить изображение","Delete Image"),DELETE_IMAGE)
	var reason=layer_problem(n)
	if reason!="":
		for id in [REPLACE_IMAGE,DUPLICATE_IMAGE,DELETE_IMAGE]:
			var index=menu.get_item_index(id)
			menu.set_item_disabled(index,true)
			menu.set_item_tooltip(index,reason)

func can_isolate(n):
	return edit_controls and is_instance_valid(n) and (is_folder(n) or (n is Art and not is_image(n))) and host.picking.allowed(n) and host.picking.inside(n) and not SceneLink.root(n,scene)

func add_layer_commands(menu):
	menu.add_item(L10n.pair("Переименовать…  F2","Rename…  F2"),RENAME)
	menu.add_item(L10n.pair("На передний план","Bring to front"),FRONT)
	menu.add_item(L10n.pair("На задний план","Send to back"),BACK)
	menu.add_item(L10n.pair("Сгруппировать  Ctrl+G","Group  Ctrl+G"),GROUP_LAYERS)
	menu.add_item(L10n.pair("Разгруппировать  Ctrl+Shift+G","Ungroup  Ctrl+Shift+G"),UNGROUP_LAYERS)
	menu.add_item(L10n.pair("Вынести из группы","Move to parent"),MOVE_PARENT)
	menu.add_item(L10n.pair("Изолировать","Isolate"),FOCUS_GROUP)
	var choice=EditorInterface.get_selection().get_selected_nodes()
	menu.set_item_disabled(menu.get_item_index(FOCUS_GROUP),choice.size()!=1 or not can_isolate(choice[0]))
	menu.add_check_item(L10n.pair("Папка как один слой","Folder as a single layer"),DRAW_ORDER_GROUP)
	var current=EditorInterface.get_selection().get_selected_nodes()
	var index=menu.get_item_index(DRAW_ORDER_GROUP)
	menu.set_item_checked(index,current.size()==1 and current[0].has_meta(DrawOrderGroup.KEY))
	menu.add_separator()

func setup_layer_commands():
	add_layer_commands(edit_more.get_popup())
	edit_more.get_popup().id_pressed.connect(on_command)
	edit_more.get_popup().about_to_popup.connect(refresh_order_group_menu)
	list.gui_input.connect(layer_key)
	list.item_activated.connect(activate_layer)
	list.set_drag_forwarding(drag_layer,can_drop_layer,drop_layer)
	rename_dialog.title=L10n.pair("Переименовать слой","Rename layer")
	rename_dialog.ok_button_text=L10n.pair("Переименовать","Rename")
	rename_dialog.dialog_hide_on_ok=false
	var body=VBoxContainer.new()
	rename_dialog.add_child(body)
	body.add_child(rename_field)
	body.add_child(rename_error)
	rename_field.custom_minimum_size.x=320*EditorInterface.get_editor_scale()
	rename_error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	rename_error.custom_minimum_size.y=48*EditorInterface.get_editor_scale()
	rename_dialog.confirmed.connect(confirm_name)
	rename_field.text_submitted.connect(func(_text):confirm_name())
	rename_dialog.visibility_changed.connect(func():
		if not rename_dialog.visible:
			rename_target=null
			rename_before=null
			rename_path="")
	box.add_child(rename_dialog)

func layer_key(e):
	if deformers.handle(self, e):
		list.accept_event()
		return
	# An already selected row can start a native multi-selection drag
	# instead of emitting button_clicked. Resolve the link before that drag.
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and list.get_button_id_at_position(e.position)==2:
		list.accept_event()
		var item=list.get_item_at_position(e.position)
		if item and (not focused_scope() or host.picking.inside(item.get_metadata(0))):show_links(item.get_metadata(0),e.position)
		return
	# Tree.item_mouse_selected is not emitted for every right click on a
	# previously selected row. Handle the hit and empty space identically.
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
		list.accept_event()
		if list.get_item_at_position(e.position):on_mouse(e.position,e.button_index)
		else:on_empty_mouse(e.position,e.button_index)
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE and focused_scope():
		list.accept_event()
		leave_focus()
		return
	if e is InputEventKey and (clipboard_key(e) or group_shortcut(e)):
		list.accept_event()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_F2 and not e.get_modifiers_mask():
		list.accept_event()
		begin_rename.call_deferred()

func clipboard_key(e)->bool:
	if not edit_controls or not e.pressed or e.echo or not e.is_command_or_control_pressed() or e.alt_pressed or e.shift_pressed:return false
	if e.keycode not in [KEY_C,KEY_V,KEY_D]:return false
	if not list.has_focus() and host.edit_screen.mode not in ["pick","frame","nodes","marquee","lasso"]:return false
	clipboard_action({KEY_C:COPY,KEY_V:PASTE,KEY_D:COPY_DRAWING}[e.keycode],list.has_focus())
	return true

func clipboard_action(id,from_layers=false):
	if not focus_guard() or not guard("library_insert"):return
	var source=layer_target()
	if not source and not EditorInterface.get_selection().get_selected_nodes().is_empty():
		status.text=L10n.pair("Выберите один слой или контур.","Select one layer or path.")
		return
	if id==COPY_DRAWING and source and source.has_meta("atelier_group"):
		host.workspace.library.duplicate_template()
		return
	var buffer=preload("drawing_clipboard.gd").new() if id==COPY_DRAWING else clipboard
	var problem=""
	if id!=PASTE:problem=buffer.capture(self,source,from_layers)
	if problem=="" and id!=COPY:problem=buffer.paste(self,source,id==COPY_DRAWING)
	if id==COPY_DRAWING:buffer.clear()
	status.text=problem if problem!="" else (L10n.pair("Скопировано","Copied") if id==COPY else L10n.pair("Копия создана","Copy created"))

func group_shortcut(e)->bool:
	if not e.pressed or e.echo or e.keycode!=KEY_G or not e.is_command_or_control_pressed() or e.alt_pressed:return false
	group_selection(e.shift_pressed)
	return true

func refresh_order_group_menu():
	var menu=edit_more.get_popup()
	var index=menu.get_item_index(DRAW_ORDER_GROUP)
	var current=EditorInterface.get_selection().get_selected_nodes()
	var folder=current[0] if current.size()==1 else null
	_rename_command(menu,folder)
	menu.set_item_disabled(index,not (folder is Layer and not folder is Art))
	menu.set_item_checked(index,is_instance_valid(folder) and folder.has_meta(DrawOrderGroup.KEY))
	menu.set_item_disabled(menu.get_item_index(FOCUS_GROUP),not can_isolate(folder))
	for id in [REPLACE_IMAGE,DUPLICATE_IMAGE,DELETE_IMAGE]:
		var row=menu.get_item_index(id)
		if row>=0:menu.remove_item(row)
	image_commands(menu,folder)

func toggle_draw_order_group():
	var folder=layer_target()
	var plan=DrawOrderGroup.plan(self,folder)
	if not plan.has("changes"):
		status.text=plan.get("why",L10n.pair("Выберите группу.","Select a group."))
		return false
	var h=host.get_undo_redo()
	h.create_action(L10n.pair("Папка как один слой","Folder as single layer"),UndoRedo.MERGE_DISABLE,scene)
	for n in plan.changes:
		h.add_do_property(n,"z_index",plan.changes[n])
		h.add_undo_property(n,"z_index",n.z_index)
	h.add_do_method(folder,"set_meta",DrawOrderGroup.KEY,plan.meta)
	h.add_undo_method(folder,"set_meta",DrawOrderGroup.KEY,folder.get_meta(DrawOrderGroup.KEY,null) if folder.has_meta(DrawOrderGroup.KEY) else null)
	h.commit_action()
	status.text=plan.notice
	refresh()
	if plan.meta!=null and items.has(folder):items[folder].collapsed=true
	return true

func move_to_parent():
	apply_selection()
	var picked=EditorInterface.get_selection().get_selected_nodes()
	if picked.is_empty():return false
	var folder=picked[0].get_parent()
	if not folder is Layer or folder is Art or picked.any(func(n):return not n is Layer or n.get_parent()!=folder):
		status.text=L10n.pair("Выберите слои одной вложенной папки.","Choose layers in one nested folder.")
		return false
	if focused_scope() and not host.picking.inside(folder.get_parent()):
		status.text=L10n.pair("Выйдите из фокуса перед переносом в родительскую папку.","Leave focus before moving into the parent folder.")
		return false
	return host.tree_tools.relocate_layers(Array(picked),folder.get_parent())

func group_selection(ungroup=false):
	apply_selection()
	var chosen=EditorInterface.get_selection().get_selected_nodes()
	if chosen.is_empty():return false
	return host.tree_tools.relocate_layers(Array(chosen),null,not ungroup,ungroup)

func activate_layer():
	if deformers.focused: return
	var row=list.get_selected()
	if row and list.get_selected_column()==0:
		var n=row.get_metadata(0)
		if ink_rows.selected(n,row):
			if edit_controls:ink_rows.activate(self,row,12)
			return
		if is_instance_valid(n) and SceneLink.root(n,scene):
			host.workspace.library.open_original(n.scene_file_path)
			return
		if not edit_controls and is_instance_valid(n) and is_folder(n):
			row.collapsed=not row.collapsed
			return
	activate_name()
func focused_scope():
	var scope=host.picking.scope
	return scope if edit_controls and host.picking.valid(scope) else null

func focus_guard()->bool:
	var why=pose_lock_reason()
	if why=="" and (host.rig.has_preview() or host.edit_screen.gesture_active()):
		why=L10n.pair("Завершите жест или предпросмотр.","Finish the gesture or preview first.")
	if why!="":status.text=why
	return why==""

func enter_focus(n):
	if not edit_controls or not focus_guard() or not host.picking.allowed(n) or not host.picking.inside(n) or SceneLink.root(n,scene):return
	apply_selection()
	host.picking.enter(n)
	schedule()

func leave_focus():
	if not focused_scope() or not focus_guard():return
	host.picking.leave()
	schedule()

func update_focus_bar(scope):
	focus_back.visible=scope!=null
	if not scope:return
	var names=PackedStringArray()
	var parents=host.picking.ancestry(scope)
	parents.reverse()
	for n in parents:names.append(str(n.name))
	names.append(str(scope.name))
	var path=" / ".join(names)
	focus_back.text="‹ "+path
	focus_back.tooltip_text=L10n.pair("Выйти на уровень выше · ","Leave focus · ")+path
	focus_back.accessibility_name=L10n.pair("Выйти из фокуса","Leave focus")
	focus_back.disabled=pose_lock_reason()!="" or host.rig.has_preview() or host.edit_screen.gesture_active()

func activate_name():
	if list.get_selected_column()==0:begin_rename.call_deferred()

func layer_target():
	apply_selection()
	if not alive:return null
	refresh()
	var sel=EditorInterface.get_selection().get_selected_nodes()
	return sel[0] if sel.size()==1 and items.has(sel[0]) else null

func whole_layer_reason()->String:
	if edit_controls and host.picking.path_intent():
		return L10n.pair("Выбран контур. Для операции со слоем явно выберите слой в дереве.","A path is selected. Select its layer in the tree for a layer operation.")
	return ""

func layer_problem(n):
	var scope_reason=whole_layer_reason()
	if scope_reason!="":return scope_reason
	var why=pose_lock_reason()
	if why!="":return why
	if host.rig.has_preview() or host.edit_screen.gesture_active():
		return L10n.pair("Завершите жест или предпросмотр.","Finish the gesture or preview first.")
	if not is_instance_valid(n) or not n is Layer or n.owner!=scene or n.scene_file_path!="" or protected(n,true):
		return L10n.pair("Выберите один видимый незаблокированный слой этой сцены.","Select one visible, unlocked local layer.")
	return ""

func _rename_path(n)->Dictionary:
	if not edit_controls or not is_instance_valid(n) or not n is Art or n.owner!=scene or protected(n) or n.scene_file_path!="":return {}
	if host.picking.path_targets.size()!=1 or n.symbol or n.svg_source or n.document.get("source","")!="":return {}
	var ref=host.picking.path_primary()
	if ref.is_empty() or ref.art!=n or n.document.get("bindings",{}).has(ref.id):return {}
	if ref.shape.line_style.get("preset") or not ref.shape.is_built_in():return {}
	if pose_lock_reason()!="" or host.rig.has_preview() or host.edit_screen.gesture_active():return {}
	return ref

func _rename_command(menu,n):
	var index=menu.get_item_index(RENAME)
	var path=edit_controls and host.picking.path_intent()
	menu.set_item_text(index,L10n.pair("Переименовать контур…  F2","Rename path…  F2") if path else L10n.pair("Переименовать…  F2","Rename…  F2"))
	menu.set_item_disabled(index,_rename_path(n).is_empty() if path else layer_problem(n)!="")

func begin_rename():
	if not alive or rename_dialog.visible:return
	var n=layer_target()
	rename_path=""
	if edit_controls and host.picking.path_intent():
		var ref=_rename_path(n)
		if ref.is_empty():
			status.text=L10n.pair("Выберите один видимый локальный контур без блокировки, импорта или связанного профиля.","Select one visible, unlocked local path without an import or linked profile.")
			return
		rename_path=ref.id
		rename_before=ref.shape
		rename_field.text=ink_rows.caption(ref.shape,ref.index)
		rename_dialog.title=L10n.pair("Переименовать контур","Rename path")
	else:
		status.text=layer_problem(n)
		if status.text!="":return
		rename_before=n.name
		rename_field.text=layer_caption(n)
		rename_dialog.title=L10n.pair("Переименовать слой","Rename layer") if n is Art else L10n.pair("Переименовать группу","Rename group")
	rename_target=n
	rename_error.text=""
	rename_dialog.popup_centered()
	focus_name.call_deferred()

func focus_name():
	if alive and rename_dialog.visible:
		rename_field.grab_focus()
		rename_field.select_all()

func confirm_name():
	if not alive or not rename_dialog.visible:return
	var n=layer_target()
	if rename_path!="":
		_confirm_path_name(n)
		return
	if not is_instance_valid(rename_target) or n!=rename_target or n.name!=rename_before:
		rename_error.text=L10n.pair("Выбор изменился. Отмените и откройте заново.","Selection changed. Cancel and reopen.")
		return
	if rename_field.text==layer_caption(n):
		rename_dialog.hide()
		return
	rename_error.text=layer_problem(n)
	var plan=RenamePlan.new()
	if rename_error.text=="":rename_error.text=plan.plan(scene,n,rename_field.text)
	if rename_error.text!="":
		focus_name.call_deferred()
		return
	rename_dialog.hide()
	plan.commit(host.get_undo_redo(),scene)
	host.sync()
	schedule()
	list.grab_focus.call_deferred()

func _confirm_path_name(n):
	var ref=_rename_path(n)
	if ref.is_empty() or n!=rename_target or ref.id!=rename_path or ref.shape!=rename_before:
		rename_error.text=L10n.pair("Контур или доступ изменился. Откройте диалог заново.","Path or access changed. Reopen the dialog.")
		return
	var label=rename_field.text.strip_edges()
	if label.is_empty() or label.contains("\n") or label.contains("\r") or label.contains("\t"):
		rename_error.text=L10n.pair("Введите имя в одну строку.","Enter a single-line name.")
		return
	if label!=ink_rows.caption(ref.shape,ref.index):
		# Copy only the material wrapper. Geometry, keys and all references
		# remain shared with the previous revision. Never edit a linked asset.
		var next=n.document.duplicate()
		next.shapes=n.document.shapes.duplicate()
		var changed=ref.shape.duplicate(false)
		changed.contour_name=label
		next.shapes[ref.index]=changed
		var history=host.get_undo_redo()
		history.create_action(rename_dialog.title,UndoRedo.MERGE_DISABLE,n)
		history.add_do_property(n,"document",next)
		history.add_undo_property(n,"document",n.document)
		history.commit_action()
	rename_dialog.hide()
	host.sync()
	schedule()
	list.grab_focus.call_deferred()

# The end commands change exactly one local Z. Never redistribute a tie
# band or move a child in the scene tree to make room.
func send_to_edge(direction):
	var n=layer_target()
	status.text=layer_problem(n)
	if status.text!="":return
	status.text=scope_problem()
	if status.text!="":return
	if not ordinary(n) or not n.z_as_relative or not order.has(n):
		status.text=L10n.pair("Нужен одиночный рисунок с относительным Z.","Choose a leaf drawing with relative Z.")
		return
	var visible=order.filter(func(a):return a.is_visible_in_tree())
	if visible.any(func(a):return depth(a,{})!=host.picking.depth(a)):
		status.text=L10n.pair("Проверьте пределы Z в родительских группах.","Check Z limits in parent groups.")
		return
	var edge=visible[0] if direction<0 else visible[-1]
	if n==edge:
		status.text=L10n.pair("Рисунок уже на границе.","Drawing is already at this end.")
		return
	var wanted=visible.duplicate()
	wanted.erase(n)
	wanted.insert(0 if direction<0 else wanted.size(),n)
	for extra in [0,-direction]:
		var z=n.z_index+depth(edge,{})-depth(n,{})+extra
		if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:continue
		var change={n:z}
		if depth(n,change)!=depth(edge,{})+extra:continue
		var result=visible.duplicate()
		result.sort_custom(func(a,b):return above(a,b,change))
		if result==wanted:
			apply_order({"changes":change})
			return
	status.text=L10n.pair("Достигнут предел Z. Измените Z группы вручную.","Z limit reached. Review the parent Z in Inspector.")

# Drag a visible selection block across siblings, not just one neighbor.
const LayerStack=preload("layer_stack.gd")

func drag_layer(pos):
	var item=list.get_item_at_position(pos)
	if deformers.owns(item): return null
	if not item or list.get_column_at_position(pos)!=0 or layer_filter.text!="":return null
	apply_selection()
	var n=item.get_metadata(0)
	if ink_rows.selected(n,item) or not item.is_selected(0) or layer_problem(n)!="":return null
	var picked=EditorInterface.get_selection().get_selected_nodes().filter(func(a):return items.has(a))
	if picked.is_empty() or n not in picked:return null
	for a in picked:
		if layer_problem(a)!="":return null
	var label=Label.new()
	label.text=str(n.name) if picked.size()==1 else L10n.pair("Слоёв: ","Layers: ")+str(picked.size())
	if n is Layer and n.get_parent()!=n.figure:
		label.text+=L10n.pair("  ·  на Figure или пустое место — в корень","  ·  drop on Figure or empty space for root")
	list.set_drag_preview(label)
	return {"atelier_layers":picked,"scene":scene}

func drop_plan(pos,data):
	if not data is Dictionary or not data.has("atelier_layers") or layer_filter.text!="":return {}
	if data.scene!=scene or scene!=EditorInterface.get_edited_scene_root():return {}
	var picked=data.atelier_layers
	if picked.is_empty():return {}
	for n in picked:
		if not is_instance_valid(n) or not items.has(n) or not items[n].is_selected(0) or layer_problem(n)!="":return {}
	var item=list.get_item_at_position(pos)
	if deformers.owns(item): return {}
	var root=picked[0].figure
	var nested=is_instance_valid(root) and not protected(root) and picked.all(func(n):return n.figure==root and n.get_parent()!=root)
	var focus=focused_scope()
	var to_root=reparent_drop(picked,root) if nested and not focus else {}
	if not item:
		if focus:return {"why":L10n.pair("Выйдите из фокуса для переноса в корень Figure.","Leave focus to move to the Figure root.")}
		return to_root if nested and Rect2(Vector2.ZERO,list.size).has_point(pos) else {}
	if not item.is_visible_in_tree():return {}
	var target=item.get_metadata(0)
	var section=list.get_drop_section_at_position(pos)
	if not is_instance_valid(target) or ink_rows.selected(target,item):return {}
	if focus and not host.picking.inside(target):return {"why":L10n.pair("Назначение за пределами фокуса.","Destination outside the focused group.")}
	if nested and not focus:
		if target==root or (section!=0 and target.get_parent()==root):return to_root
		if section>0 and target is Layer and target.figure==root and not item.get_next_visible():
			# Folding the last sibling must not change a reorder into reparenting.
			if target in picked or picked.any(func(n):return n.get_parent()!=target.get_parent()):return to_root
	if section==0:
		if not is_folder(target) or protected(target) or picked.any(func(n):return n==target or n.is_ancestor_of(target) or n.get_parent()==target):return {}
		var figure=target.figure if target is Layer else target
		if picked.any(func(n):return not n is Layer or n.figure!=figure):return {"why":L10n.pair("Перенос только внутри одной Figure.","Move within one Figure only.")}
		return reparent_drop(picked,target)
	return LayerStack.plan(self,picked,target,section>0)

func reparent_drop(picked,dest):
	# Preview only local constraints. The full transaction revalidates links,
	# inherited transforms and global visual ordering once, upon actual drop.
	var why=host.tree_tools.reparent_problem(picked,dest)
	return {"reparent":picked,"destination":dest} if why=="" else {"why":why}

func can_drop_layer(pos,data):
	if deformers.owns(list.get_item_at_position(pos)): return false
	if accepts_files(data):
		list.drop_mode_flags=Tree.DROP_MODE_ON_ITEM
		var parent=file_target(pos)
		if focused_scope() and (not is_instance_valid(parent) or not host.picking.inside(parent)):
			status.text=L10n.pair("Выберите папку внутри фокуса или выйдите из него.","Choose a folder inside focus or leave focus first.")
			return false
		if is_instance_valid(parent) and protected(parent):
			status.text=L10n.pair("Выберите открытую незаблокированную группу.","Choose a visible, unlocked group.")
			return false
		return true
	if not data is Dictionary or not data.has("atelier_layers"):return false
	list.drop_mode_flags=Tree.DROP_MODE_INBETWEEN|Tree.DROP_MODE_ON_ITEM
	var plan=drop_plan(pos,data)
	if plan.has("reparent"):
		status.text=L10n.pair("Перенести в ","Move into ")+str(plan.destination.name)+L10n.pair(" · связи и порядок проверяются при отпускании"," · links/order checked on drop")
	if not plan.has("changes") and not plan.has("reparent"):
		status.text=plan.get("why",L10n.pair("Перетащите между слоями или на папку.","Drop between layers or onto a folder."))
	return plan.has("changes") or plan.has("reparent")

func drop_layer(pos,data):
	if not alive:return
	if accepts_files(data):
		if can_drop_layer(pos,data):files.drop(PackedStringArray(data.files),file_target(pos))
		return
	var plan=drop_plan(pos,data)
	if plan.has("changes"):apply_order(plan)
	elif plan.has("reparent"):host.tree_tools.relocate_layers(plan.reparent,plan.destination)
	elif plan.has("why"):status.text=plan.why

func accepts_files(data):
	return alive and is_instance_valid(files) and data is Dictionary and data.get("type")=="files" and (data.get("files") is PackedStringArray or data.get("files") is Array) and not data.files.is_empty()

func file_target(pos):
	var item=list.get_item_at_position(pos)
	if not item:
		var scope=focused_scope()
		return scope if is_instance_valid(scope) and is_folder(scope) else null
	var n=item.get_metadata(0)
	if not is_instance_valid(n):return null
	return n if is_folder(n) else n.get_parent()

func toolbar(plugin):
	host=plugin
	open_button=host.button(L10n.t("Слои"),show)
	open_button.icon=host.workspace.icon("CanvasLayer")
	open_button.tooltip_text=L10n.t("Художественные слои Atelier · отдельно от дерева Godot")

func setup():
	dock.name="AtelierArtwork"
	dock.title=L10n.t("Слои Atelier")
	dock.dock_icon=host.workspace.icon("CanvasLayer")
	dock.default_slot=EditorDock.DOCK_SLOT_LEFT_UR
	host.workspace.wrap_dock(dock,box)
	setup_files()
	_setup_drawing_controls()
	_setup_layer_controls()
	_setup_layer_tree()
	_setup_context_menu()
	host.add_dock(dock)
	dock.visibility_changed.connect(schedule)
	host.get_undo_redo().history_changed.connect(schedule)
	alive=true
	schedule()
	if "--workshop" in OS.get_cmdline_user_args():open_workshop.call_deferred()

func _setup_drawing_controls():
	var bar=toolbar_row()
	legacy_rows.append(bar.get_parent())
	var add=button(bar,L10n.t("Перо"),L10n.pair("Новый рисунок · Enter — завершить, первый узел — замкнуть","New drawing · Enter to finish, first node to close"),func():host.workspace.run("new"))
	add.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	style_bar=toolbar_row()
	legacy_rows.append(style_bar.get_parent())
	var shapes=MenuButton.new()
	shapes.text=L10n.t("Фигуры")
	shapes.tooltip_text=L10n.t("Прямоугольник или эллипс · протяните рамку на холсте")
	shapes.get_popup().add_item(L10n.t("Прямоугольник"),0)
	shapes.get_popup().add_item(L10n.t("Эллипс"),1)
	shapes.get_popup().id_pressed.connect(func(id):run("rectangle" if id==0 else "ellipse"))
	style_bar.add_child(shapes)
	fill_button=button(style_bar,L10n.t("Заливка"),L10n.t("Включить / выключить заливку выбранного замкнутого контура, не меняя точки"),toggle_fill)
	fill_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	earlier=button(style_bar,"↑",L10n.t("Поднять перед соседним рисунком, не меняя родителя"),shift_layer.bind(-1))
	later=button(style_bar,"↓",L10n.t("Опустить за соседний рисунок, не меняя родителя"),shift_layer.bind(1))
	var direct=toolbar_row()
	legacy_rows.append(direct.get_parent())
	pick_button=button(direct,L10n.t("Выбор"),L10n.t("Щёлкайте по рисункам прямо в 2D; Shift добавляет"),run.bind("pick"))
	edit_button=button(direct,L10n.t("Узлы"),L10n.t("Править выбранный контур. Щелчок по другому рисунку переключает узлы."),run.bind("nodes"))
	help_button=MenuButton.new()
	help_button.text=L10n.t("Инструменты…")
	help_button.tooltip_text=L10n.t("Короткие маршруты действий для выбранного рисунка")
	direct.add_child(help_button)
	button(direct,"Warp",L10n.t("Общая сетка для выбранного рисунка или группы/групп"),run.bind("warp"))
	var actions=help_button.get_popup()
	for group in [
		[L10n.t("Кости / сетка"),"HelpBones",[[L10n.t("Создать цепь"),"chain"],[L10n.t("Тянуть сустав / конец"),"joint"],[L10n.t("Привязать рисунок"),"bind"],[L10n.t("Повернуть позу"),"pose"],[L10n.t("Сетка и веса"),"weights"]]],
		[L10n.t("Связи / маски"),"HelpLinks",[[L10n.t("Влияния / приоритеты"),"fx"],[L10n.t("Скользящий шов"),"slide"],[L10n.t("Стыки"),"joins"],[L10n.t("Автопатч"),"patch"]]],
		[L10n.t("Кисти температуры"),"HelpPaint",[[L10n.t("Шов"),"seam"],["Warp","linewarp"],[L10n.t("Кости"),"linebone"],[L10n.t("Физика"),"physics"]]],
		[L10n.t("Ключи / движение"),"HelpMotion",[[L10n.t("Ключи формы"),"keys"],[L10n.t("Групповой ключ"),"group_keys"],[L10n.t("Поле XY"),"xy"],[L10n.t("Моторчики"),"motors"]]]]:
		var popup=PopupMenu.new()
		popup.name=group[1]
		actions.add_child(popup)
		actions.add_submenu_item(group[0],group[1])
		for a in group[2]:
			popup.add_item(a[0])
			popup.set_item_metadata(popup.item_count-1,a[1])
		popup.index_pressed.connect(help_action.bind(popup))

func _scene_menu():
	var menu=edit_figure.get_popup()
	menu.clear()
	figure_choices.clear()
	for row in rows:
		var n=row[0]
		if is_instance_valid(n) and n.has_meta("atelier_group") and not SceneLink.root(n,scene):
			menu.add_item(L10n.pair("Выбрать корень · ","Select root · ")+str(n.name),10+figure_choices.size())
			menu.set_item_disabled(menu.item_count-1,focused_scope()!=null and not host.picking.inside(n))
			figure_choices.append(n)
	menu.add_check_item(L10n.pair("Показывать корень фигуры","Show figure root"),2)
	menu.set_item_checked(menu.item_count-1,show_roots)
	menu.add_separator()
	menu.add_item(L10n.pair("Добавить фигуру со скелетом","Add figure with skeleton"),1)
	menu.set_item_disabled(menu.item_count-1,focused_scope()!=null)

func _scene_choice(id):
	if scene!=EditorInterface.get_edited_scene_root() or not focus_guard():return
	if id==1:
		if not focused_scope():host.new_group()
	elif id==2:
		show_roots=not show_roots
		schedule()
	elif id>=10 and id-10<figure_choices.size():
		var n=figure_choices[id-10]
		if is_instance_valid(n) and n.is_inside_tree() and items.has(n) and (not focused_scope() or host.picking.inside(n)):
			host.picking.select_nodes([n])
			reveal(n)

func _setup_layer_controls():
	# Edit owns artist tools beside its canvas; the layer dock is for layer
	# creation/order/search and the same existing eye/lock/context operations.
	edit_row=toolbar_row()
	edit_new=button(edit_row,L10n.pair("+ Слой","+ Layer"),L10n.pair("Добавить слой и открыть Перо","Add a layer and open Pen"),func():host.edit_screen.choose("new"))
	edit_folder=button(edit_row,L10n.pair("Группа","Group"),L10n.pair("Создать группу для слоёв","Create a layer group"),func():host.edit_screen.choose("folder"))
	layer_icon(edit_folder,"Folder")
	edit_row.add_child(edit_figure)
	edit_figure.text=L10n.pair("Сцена ▾","Scene ▾")
	edit_figure.tooltip_text=L10n.pair("Выбрать корень, показать структуру или добавить отдельную фигуру","Select a root, show the hierarchy or add a separate figure")
	edit_figure.about_to_popup.connect(_scene_menu)
	edit_figure.get_popup().id_pressed.connect(_scene_choice)
	edit_more=MenuButton.new()
	edit_more.text="…"
	edit_more.accessibility_name=L10n.t("Дополнительные операции слоя")
	edit_more.tooltip_text=L10n.pair("Переименовать (F2) · на передний или задний план","Rename (F2) · bring to front or send to back")
	edit_row.add_child(edit_more)
	setup_layer_commands()
	edit_row.get_parent().hide()
	focus_back.clip_text=true
	focus_back.pressed.connect(leave_focus)
	box.add_child(focus_back)
	focus_back.hide()
	layer_filter.placeholder_text=L10n.t("Поиск слоя…")
	layer_filter.accessibility_name=L10n.t("Фильтр художественных слоёв")
	layer_filter.tooltip_text=L10n.t("Фильтр по именам, сохраняет текущее выделение и его родителей. Сцена и Z-порядок не меняются.")
	layer_filter.clear_button_enabled=true
	layer_filter.text_changed.connect(func(_value):apply_filter())
	box.add_child(layer_filter)
	layer_filter.hide()
	opacity.setup(self)
	box.add_child(opacity)

func _setup_layer_tree():
	list.columns=2
	list.set_column_expand(0,true)
	list.set_column_expand(1,false)
	list.set_column_custom_minimum_width(1,56)
	list.hide_root=true
	list.select_mode=Tree.SELECT_MULTI
	list.allow_rmb_select=true
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y=90
	box.add_child(list)
	list.add_child(links_menu)
	links_menu.index_pressed.connect(open_link)
	status.autowrap_mode=TextServer.AUTOWRAP_OFF
	status.clip_text=true
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	status.add_theme_color_override("font_color",Color("69dfc4"))
	box.add_child(status)
	note.autowrap_mode=TextServer.AUTOWRAP_OFF
	note.clip_text=true
	note.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(note)
	status.draw.connect(func():status.tooltip_text=status.text)
	note.draw.connect(func():note.tooltip_text=note.text)
	list.multi_selected.connect(on_multi)
	list.button_clicked.connect(on_layer_button)

func _setup_context_menu():
	context.id_pressed.connect(on_command)
	for key in ["ArtistCreate","ArtistRig","ArtistBrush","ArtistKeys"]:
		var sub=PopupMenu.new()
		sub.name=key
		context.add_child(sub)
		sub.id_pressed.connect(on_command)
		context_groups[key]=sub
	host.menu.add_child(context)

# Keep the layer Tree itself at the viewport width; overflow is confined to
# each command row. Focusing a Tree row must not pan the entire dock sideways.
func toolbar_row()->HBoxContainer:
	var scroll=ScrollContainer.new()
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	box.add_child(scroll)
	var row=HBoxContainer.new()
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	return row

func layer_icon(b:Button,key:String):
	b.accessibility_name=b.text
	b.accessibility_description=b.tooltip_text
	var base=EditorInterface.get_base_control()
	if base.has_theme_icon(key,"EditorIcons"):
		b.icon=base.get_theme_icon(key,"EditorIcons")
		b.text=""
	b.custom_minimum_size=Vector2(24,24)*EditorInterface.get_editor_scale()

func set_edit_controls(on:bool):
	if not alive:return
	for row in legacy_rows:row.visible=not on and host.legacy_canvas_enabled()
	if edit_controls==on:return
	edit_controls=on
	edit_row.get_parent().visible=on
	layer_filter.visible=on
	for b in [earlier,later]:
		b.reparent(edit_row if on else style_bar)
		if on:layer_icon(b,"MoveUp" if b==earlier else "MoveDown")
		else:
			b.icon=null
			b.text="↑" if b==earlier else "↓"
		b.accessibility_name=L10n.t("Поднять слой") if b==earlier else L10n.t("Опустить слой")
	if not on:
		layer_filter.text=""
		apply_filter()
	schedule()

# Search and focus project the existing TreeItem hierarchy. Keep global rows,
# ordering and relations intact; ancestors are breadcrumbs, never edit targets.
func apply_filter():
	if not alive:return
	var query=layer_filter.text.strip_edges().to_lower() if edit_controls else ""
	var scope=focused_scope()
	var changed=scope!=filter_scope
	var was_syncing=syncing
	syncing=true
	if changed:
		for n in filter_collapsed:
			if items.has(n):items[n].collapsed=filter_collapsed[n]
		filter_collapsed.clear()
		filter_scope=scope
	var active_filter=scope!=null or not query.is_empty()
	var matched={}
	var shown={}
	var expanded={}
	var selection=EditorInterface.get_selection().get_selected_nodes()
	if active_filter:
		for row in rows:
			var n=row[0]
			var parent=row[1]
			if not filter_collapsed.has(n):filter_collapsed[n]=items[n].collapsed
			if scope and not host.picking.inside(n):continue
			var child_match=not query.is_empty() and n is Art and ink_rows.matches(n,query)
			if child_match:expanded[n]=true
			matched[n]=query.is_empty() or child_match or items[n].get_text(0).to_lower().contains(query) or str(n.name).to_lower().contains(query) or matched.get(parent,false) or (not is_folder(n) and relations.matches(n,query))
			shown[n]=matched[n] or n in selection or n==scope
		for i in range(rows.size()-1,-1,-1):
			var n=rows[i][0]
			var parent=rows[i][1]
			if shown.get(n,false) and parent:
				shown[parent]=true
				if not query.is_empty() or (scope and not host.picking.inside(parent)):expanded[parent]=true
		if scope:expanded[scope]=true
	for n in items:
		var item=items[n]
		var ancestor=scope!=null and n!=scope and n.is_ancestor_of(scope)
		item.visible=not active_filter or shown.get(n,false)
		item.set_selectable(0,not ancestor)
		if ancestor and item.is_selected(0):item.deselect(0)
		var linked=SceneLink.root(n,scene)!=null
		for id in [0,1]:
			var index=item.get_button_by_id(1,id)
			if index>=0:item.set_button_disabled(1,index,linked or ancestor)
		var link_index=item.get_button_by_id(0,2)
		if link_index>=0:item.set_button_disabled(0,link_index,ancestor)
		if ancestor:item.set_custom_color(0,Color("8593a6"))
		if expanded.get(n,false):item.collapsed=false
		elif not active_filter or not query.is_empty() or changed:
			if filter_collapsed.has(n):item.collapsed=filter_collapsed[n]
	if not active_filter:filter_collapsed.clear()
	deformers.sync(self, query, scope)
	update_focus_bar(scope)
	syncing=was_syncing

func open_workshop():
	# The launcher runs asynchronously during editor layout restoration. Do
	# not steal a different scene or an author's active grouped transaction.
	var first_scene_id=0
	for i in 45:
		if not alive:return
		var current=EditorInterface.get_edited_scene_root()
		var current_id=current.get_instance_id() if is_instance_valid(current) else 0
		if first_scene_id!=0 and current_id!=first_scene_id:return
		if current_id!=0:first_scene_id=current_id
		await host.get_tree().process_frame
	if not alive or host.group_keys.active or host.workspace.key_held():return
	var current=EditorInterface.get_edited_scene_root()
	if first_scene_id!=0 and (not is_instance_valid(current) or current.get_instance_id()!=first_scene_id):return
	# Godot can detach a dock during loading/rebuilding layout. The launch
	# helper must not call make_visible on a detached node; manual show()
	# remains available via the normal Layers button and dock menu.
	if not is_instance_valid(dock) or not dock.is_inside_tree():return
	EditorInterface.set_main_screen_editor("2D")
	if not dock.is_inside_tree():return
	show()
	host.workspace.run("pick")

func button(parent,caption,tip,fn):
	var b=Button.new()
	b.text=caption
	b.tooltip_text=tip
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func show():
	host.workspace.enabled.button_pressed=true
	dock.make_visible()
	schedule()

func enabled_changed(on):
	open_button.visible=on
	if alive and not on:
		context.hide()
		dock.close()

func close():
	if is_instance_valid(ink_preview):ink_preview.free()
	clipboard.clear()
	opacity.cancel()
	files=null
	alive=false
	host.get_undo_redo().history_changed.disconnect(schedule)
	host.remove_dock(dock)
	dock.queue_free()
	context.queue_free()

func help_action(i,popup):
	if i>=0 and i<popup.item_count:run(str(popup.get_item_metadata(i)))

# Resolve the row after any pending rebuild. A regular refresh must respect
# manual folding and scrolling, even while the child remains selected.
func reveal(n):
	reveal_target=n
	schedule()

func schedule():
	if not alive or queued:return
	queued=true
	refresh.call_deferred()

func collect(n,parent_row):
	for child in n.get_children():
		if child.owner!=scene:continue
		if child is Art or (child is Layer and not child is Art) or (child is Node2D and child.has_meta("atelier_group")):
			rows.append([child,parent_row])
			if child is Art:order.append(child)
			if not SceneLink.root(child,scene):collect(child,child)
		else:collect(child,parent_row)

func depth(n,changed):
	var z=0
	while n is CanvasItem:
		z+=int(changed.get(n,n.z_index))
		if not n.z_as_relative or n.top_level:break
		n=n.get_parent()
	return clampi(z,RenderingServer.CANVAS_ITEM_Z_MIN,RenderingServer.CANVAS_ITEM_Z_MAX)

func above(a,b,changed):
	var az=depth(a,changed)
	var bz=depth(b,changed)
	return az>bz if az!=bz else a.is_greater_than(b)

func is_folder(n):
	return not n is Art and (n is Layer or n.has_meta("atelier_group"))

func refresh():
	queued=false
	if not alive:return
	var next=EditorInterface.get_edited_scene_root()
	var same=scene==next
	# A queued refresh must not replace a just-clicked row with the old
	# editor selection before the Tree's deferred multi_select runs.
	if pending_selection and same:
		schedule()
		return
	if not same:pending_selection=false
	scene=next
	if not same:
		filter_collapsed.clear()
		show_roots=false
		figure_choices.clear()
		filter_scope=null
		layer_filter.text=""
	var rank := _collect_layers()
	var requested := EditorInterface.get_selection().get_selected_nodes()
	syncing = true
	_rebuild_if_needed(rank, same)
	_sync_tree_selection(requested)
	_sync_layer_actions(requested)
	syncing = false

func _collect_layers() -> Dictionary:
	rows=[]
	order=[]
	if scene is Node2D:
		if scene is Art or is_folder(scene):
			rows.append([scene,null])
			if scene is Art:order.append(scene)
			collect(scene,scene)
		else:collect(scene,null)
	relations.collect(rows)
	LayerStack.sort_front_first(order, depth.bind({}))
	var rank={}
	for i in order.size():rank[order[i]]=i
	for i in range(rows.size()-1,-1,-1):
		var n=rows[i][0]
		var parent=rows[i][1]
		if parent:rank[parent]=mini(rank.get(n,99999),rank.get(parent,99999))
	return rank

func _projectable_root():
	if not edit_controls or show_roots or focused_scope() or host.edit_screen.category!="draw":return null
	var root=null
	for row in rows:
		var n=row[0]
		if row[1]==null:
			if root!=null or not n.has_meta("atelier_group"):return null
			root=n
		elif n.has_meta("atelier_group"):return null
	if not root or protected(root) or root in EditorInterface.get_selection().get_selected_nodes():return null
	return root

func _rebuild_if_needed(rank: Dictionary, same: bool):
	var identity=rows.map(func(row):
		var n=row[0]
		return [n,row[1],layer_caption(n),rank.get(n,99999),n.is_visible_in_tree(),n.visible,effective_locked(n),n.get_meta("_edit_lock_",false),depth(n,{}),n.has_meta(DrawOrderGroup.KEY),n.document.get("shapes",[]).map(func(s):return s.svg_id) if n is Art else []])
	var bindings: Array = deformers.describe(rows)
	identity.append(bindings)
	# Bind the one ordinary technical Figure to Tree's invisible root.
	# rows/order, ownership and all transactions still use the actual nodes.
	var root=_projectable_root()
	if not same or root!=projected_root or identity!=signature:
		projected_root=root
		var old={}
		if same:
			for n in items:
				if is_instance_valid(n) and (not n is Art or ink_rows.paths.has(n)):old[n]=filter_collapsed.get(n,items[n].collapsed)
		signature=identity
		rebuild(rank, old, bindings)

func _sync_tree_selection(requested: Array):
	for n in items:
		var item=items[n]
		var highlighted=edit_controls and host.picking.mode=="pick" and n in requested and n in host.picking.roots
		var tint=Color.WHITE
		if n is Art and item.get_metadata(1)!=null:
			layer_icons.update(item,n)
			ink_rows.update(self,n)
			tint=list.get_theme_color("font_color")
		item.set_icon_modulate(0,host.picking.selection_color() if highlighted else tint)
		item.set_custom_color(0,host.picking.selection_color() if highlighted else (Color("8593a6") if not n.is_visible_in_tree() else list.get_theme_color("font_color")))
		_sync_relation_button(n, item, highlighted)
		var path_owner=host.picking.has_selected_paths_for(n)
		if n in requested and not path_owner:
			if not item.is_selected(0):item.select(0)
		elif item.is_selected(0):item.deselect(0)
	selected=requested.filter(func(n):return items.has(n))
	apply_filter()
	if is_instance_valid(reveal_target) and reveal_target in selected and list.is_visible_in_tree():
		var row=items[reveal_target]
		var parent=row.get_parent()
		while parent and parent!=list.get_root():
			parent.collapsed=false
			parent=parent.get_parent()
		if not host.picking.has_selected_paths_for(reveal_target):list.set_selected(row,0)
		list.scroll_to_item(row)
	reveal_target=null

func _sync_relation_button(n: Node, item: TreeItem, highlighted: bool):
	var linked=relations.links.get(n,{})
	var idx=item.get_button_by_id(0,2)
	if linked.is_empty() or SceneLink.root(n,scene):
		if idx>=0:item.erase_button(0,idx)
	else:
		if idx<0:
			item.add_button(0,host.workspace.icon("Link"),2)
			idx=item.get_button_by_id(0,2)
		item.set_button_tooltip_text(0,idx," · ".join(linked.values()))
		var related=n in host.workspace.desk.browser.related
		item.set_button_color(0,idx,Color("69dfc4") if related else Color.WHITE)
		if related and not highlighted:item.set_custom_color(0,Color("69dfc4"))

func _sync_layer_actions(requested: Array):
	var first=selected[0] if selected.size()==1 else null
	var layer_scope=whole_layer_reason()
	opacity.sync(first if requested.size()==1 and layer_scope=="" else null)
	fit_button.disabled=selected.is_empty()
	edit_figure.disabled=host.rig.has_preview() or pose_lock_reason()!="" or host.edit_screen.gesture_active()
	var pause_hint=L10n.pair("Перо на паузе. Покажите слой.","Pen paused. Show the layer to resume.")
	if host.pen.enabled.button_pressed and is_instance_valid(first) and first==host.pen.target and not first.is_visible_in_tree():
		status.text=pause_hint
	elif status.text==pause_hint:status.text=""
	var before=stack_plan(first,-1)
	var after=stack_plan(first,1)
	var lock=pose_lock_reason()
	edit_button.disabled=not lock.is_empty() or is_image(first) or not (first is Art and host.picking.allowed(first))
	var shape=closed_shape(first)
	fill_button.disabled=not lock.is_empty() or not is_instance_valid(shape) or protected(first)
	fill_button.text=(L10n.t("Без заливки") if shape.fill.a>0 else L10n.t("Залить")) if is_instance_valid(shape) else L10n.t("Заливка")
	fill_button.tooltip_text=L10n.t("У замкнутого рисунка можно отдельно переключить заливку. Если кривых несколько, выберите нужную в «Узлах».") if fill_button.disabled else L10n.t("Переключить заливку, не меняя контур и связи.")
	var layer_lock=lock if lock!="" else layer_scope
	earlier.disabled=layer_lock!="" or not before.has("changes")
	later.disabled=layer_lock!="" or not after.has("changes")
	earlier.tooltip_text=layer_lock if layer_lock!="" else before.get("why",L10n.t("Поднять на один видимый уровень"))
	later.tooltip_text=layer_lock if layer_lock!="" else after.get("why",L10n.t("Опустить на один видимый уровень"))
	_sync_help(first, lock)

func _sync_help(first, lock: String):
	if not lock.is_empty():note.text=lock
	elif SceneLink.root(first,scene):note.text=L10n.t("Связанный экземпляр: откройте оригинал или сделайте независимым. Положение — в штатном Inspector Godot.")
	elif rows.is_empty():note.text=L10n.pair("Добавьте файл или рисунок.","Add a file or drawing.")
	elif host.rig.mode.selected==host.rig.JOINT:note.text=L10n.t("Суставы: тяните за круг в начале или конце звена. Последний конец обведён золотым. Меняется rest и длина, не поза.")
	elif host.rig.mode.selected==host.rig.POSE:note.text=L10n.t("Поза: потяните середину кости, чтобы повернуть её. Длину меняет инструмент «Суставы».")
	elif host.nodes.toggle.button_pressed:note.text=L10n.t("Узлы: тяните точки и ручки. Щёлкните на другом рисунке, чтобы переключиться; ПКМ точки — точные операции.")
	elif host.picking.mode=="pick":note.text=L10n.t("ЛКМ — рисунок; Shift — добавить/снять; Ctrl — снять; Alt — папка. Двойной щелчок — узлы, Alt+двойной — внутрь группы. Перетаскивание выделенного от 5 px — рамка.")
	elif host.picking.mode=="lasso":note.text=L10n.t("Лассо: обведите рисунки; Shift — добавить, Ctrl — снять, Esc отменить область. Действия… — команды выделения.")
	elif host.picking.mode=="marquee":note.text=L10n.t("Прямоугольник выбора: протяните рамку с любой точки; Shift — добавить, Ctrl — снять. Действия… — команды выделения.")
	elif host.move_tool.button_pressed:note.text=L10n.t("Рамка: перенос и ручки. Shift — пропорции / 15°, Ctrl — опора; Esc отменить. Alt+V — снова выбор.")
	else:note.text=L10n.t("Выбор или Узлы — прямо на холсте. Глаз и замок действуют на ветку. Стрелки — безопасный порядок рисунков и групп.")

func rebuild(rank, old, bindings):
	var folds: Dictionary = deformers.reset()
	list.clear()
	items.clear()
	ink_rows.reset()
	var root=list.create_item()
	var children={}
	for row in rows:
		if not children.has(row[1]):children[row[1]]=[]
		children[row[1]].append(row[0])
	build_group(null,root,children,rank,old)
	deformers.build(self, bindings, folds)

# Only freshly authored layers get a generated name and drawing depth.
# Never rename an existing branch or change a pasted layer's Z.
func insert_new(parent,n,title):
	if is_instance_valid(parent):
		var figure=parent.figure if parent is Layer else parent
		if is_instance_valid(figure):
			var stem=str(n.name)
			var used={}
			for child in figure.find_children(stem+"*","",true,false):used[str(child.name)]=true
			var i=2
			while used.has(str(n.name)):
				n.name=stem+str(i)
				i+=1
		var active=host.chosen
		# insert_layer places the new child after its sibling. Match its Z
		# so that this also means immediately above it after a reorder.
		if n is Art and ordinary(active) and active.get_parent()==parent and active.z_as_relative \
				and not protected(active) and not DrawOrderGroup.within(active):
			n.z_index=active.z_index
	var destination=host.insert_layer(parent,n,title)
	number_new(n,destination)
	return destination

# Only newly authored objects receive a localized display slot. Pair it
# with the original node name so explicit renames win, including on Undo.
const DISPLAY_SLOT=&"_atelier_layer_slot"

func number_new(n,parent):
	if not is_instance_valid(parent):return
	var used={}
	# Scene-wide labels keep library cards distinct after moving between folders.
	var root=EditorInterface.get_edited_scene_root()
	if not root or not root.is_ancestor_of(parent) and parent!=root:return
	for child in root.find_children("*","Node2D",true,false):
		if child!=n and child is Layer and child.owner==root:used[layer_caption(child)]=true
	var pattern=L10n.pair("Слой %d","Layer %d") if n is Art else L10n.pair("Группа %d","Group %d")
	var i=1
	while used.has(pattern%i):i+=1
	n.set_meta(DISPLAY_SLOT,[str(n.name),i])

# Leave Godot NodePaths (including saved animation tracks) untouched.
func layer_caption(n):
	var label=str(n.name)
	var slot=n.get_meta(DISPLAY_SLOT,[])
	if slot is Array and slot.size()==2 and slot[0]==label and slot[1] is int:
		return (L10n.pair("Слой %d","Layer %d") if n is Art else L10n.pair("Группа %d","Group %d"))%slot[1]
	if not n is Art or not label.begins_with("Ink") or is_image(n) or n.has_meta(DISPLAY_SLOT) or n.svg_source or n.document.get("source","")!="":return label
	var suffix=label.trim_prefix("Ink")
	if suffix!="" and (not suffix.is_valid_int() or int(suffix)<2 or str(int(suffix))!=suffix):return label
	if not n.document.get("shapes",[]).all(func(s):return s.svg_id.begins_with("pen-")):return label
	return L10n.pair("Слой %s","Layer %s")%("1" if suffix=="" else suffix)

func build_group(parent,tree_parent,children,rank,old):
	var branches=children.get(parent,[])
	branches.sort_custom(func(a,b):
		var x=rank.get(a,99999)
		var y=rank.get(b,99999)
		return a.is_greater_than(b) if x==y else x<y)
	for n in branches:
		var item=tree_parent if n==projected_root else list.create_item(tree_parent)
		item.set_metadata(0,n)
		var linked=SceneLink.root(n,scene)!=null
		item.set_text(0,(str(n.name) if linked else layer_caption(n))+(L10n.t(" · экземпляр") if linked else (L10n.pair(" · один слой"," · single layer") if n.has_meta(DrawOrderGroup.KEY) else "")))
		item.set_icon(0,host.workspace.icon("PackedScene" if linked else ("Curve2D" if n is Art else "Folder")))
		var tip=L10n.t("Рисунок · порядок ")+str(order.find(n)+1)+" · Z "+str(depth(n,{})) if n is Art else L10n.t("Группа рисунков (не меняет родителей Godot)")
		if linked:tip=L10n.t("Связанный экземпляр · ")+n.scene_file_path+L10n.t(" · правка внутри исходной сцены")
		if not n.is_visible_in_tree():tip+=L10n.t(" · скрыт")
		if effective_locked(n):tip+=L10n.t(" · защищён")
		if linked:tip+=L10n.pair(" · Двойной щелчок открывает оригинал"," · Double-click to open the original")
		else:
			if edit_controls and (not n is Art or not is_image(n)):
				tip+=L10n.pair(" · Двойной щелчок — имя · ПКМ — изоляция"," · Double-click to rename · Right-click to isolate")
			else:tip+=L10n.pair(" · F2 или двойной щелчок — переименовать"," · F2 or double-click to rename") if n is Art else L10n.pair(" · Двойной щелчок — раскрыть / свернуть; F2 — имя"," · Double-click to expand/collapse; F2 to rename")
		if n is Art and not linked:item.set_metadata(1,tip)
		else:item.set_tooltip_text(0,tip)
		item.set_selectable(1,false)
		item.add_button(1,host.workspace.icon("GuiVisibilityVisible" if n.visible else "GuiVisibilityHidden"),0,linked,L10n.t("Скрыть ветку") if n.visible else L10n.t("Показать ветку"))
		item.add_button(1,host.workspace.icon("Lock" if effective_locked(n) else "Unlock"),1,linked,L10n.t("Снять собственный замок") if n.get_meta("_edit_lock_",false) else L10n.t("Защитить ветку от правки"))
		if not n.is_visible_in_tree():item.set_button_color(1,0,Color("8593a6"))
		if effective_locked(n):item.set_button_color(1,1,Color("ffb64f"))
		item.collapsed=false if n==projected_root else old.get(n,false)
		if not n.is_visible_in_tree():item.set_custom_color(0,Color("8593a6"))
		items[n]=item
		if n is Art and not linked:ink_rows.add(self,n,item,not old.has(n))
		build_group(n,item,children,rank,old)

func effective_locked(n):
	while is_instance_valid(n):
		if n.get_meta("_edit_lock_",false):return true
		if n==scene:break
		n=n.get_parent()
	return false

func protected(n,descendants=false):
	return protection_source(n,descendants)!=null

func protection_source(n,descendants=false):
	if not is_instance_valid(n):return null
	if SceneLink.root(n,EditorInterface.get_edited_scene_root()) or effective_locked(n) or (n is CanvasItem and not n.is_visible_in_tree()):return n
	if descendants:
		for child in n.find_children("*","Node2D",true,false):
			if SceneLink.root(child,EditorInterface.get_edited_scene_root()) or ((child is Layer or child.has_meta("atelier_group") or child is Bone2D) and effective_locked(child)):return child
	return null

func closed_shape(n):
	if not is_instance_valid(n) or not n is Art or host.pen.style_owner()!=n or host.pen.editing_line_key():return null
	# Paint uses the same explicit visible contour, including a compound
	# owner, as the Pen swatches and Inspector. Do not select an arbitrary
	# closed path from a layer whose selected contour happens to be open.
	var shape=host.pen.style_target()
	return shape if shape and shape.closed and host.pen.paintable_shape(n,shape.svg_id)==shape else null

func toggle_fill():
	if not guard("fill"):return
	var n=host.chosen
	var shape=closed_shape(n)
	if not is_instance_valid(shape):
		status.text=L10n.t("Выберите замкнутый контур. Открытая линия не получает заливку.")
		return
	var next=preload("contour.gd").copy_shape(shape)
	if next.fill.a>0:
		next.set_meta("_atelier_fill_alpha",next.fill.a)
		next.fill.a=0
	else:next.fill.a=clampf(float(next.get_meta("_atelier_fill_alpha",1.0)),0.01,1.0)
	var err=preload("topology.gd").new().commit(host,n,next,L10n.t("Переключить заливку"))
	status.text=err if err!="" else L10n.t("Заливка изменена; контур, точки и связи не менялись.")
	schedule()

func show_links(n,at):
	if not is_instance_valid(n) or not items.has(n) or not relations.links.has(n):return
	link_owner=n
	links_menu.clear()
	for key in relations.links[n]:
		links_menu.add_item(relations.links[n][key])
		links_menu.set_item_metadata(links_menu.item_count-1,key)
	links_menu.popup(Rect2i(Vector2i(list.get_screen_position()+at),Vector2i.ZERO))

func open_link(index):
	if not is_instance_valid(link_owner) or not link_owner.is_inside_tree() or not items.has(link_owner) or index<0 or index>=links_menu.item_count:return
	var key=links_menu.get_item_metadata(index)
	if not relations.links.get(link_owner,{}).has(key):return
	if host.workspace.key_held() or host.keys.editing() or host.group_keys.active or pose_drag():return
	var browser=host.workspace.desk.browser
	if key is Bone2D:
		host.rig.inspect_bone(key)
		return
	host.picking.select_nodes([link_owner])
	if key is Shared:
		browser.inspect_source(key)
	elif key.begins_with("clip:"):browser.open_clip(key.trim_prefix("clip:"))
	else:
		# A folder can aggregate a tool belonging only to a descendant.
		if is_folder(link_owner):
			for art in order:
				if link_owner.is_ancestor_of(art) and relations.links.get(art,{}).has(key):
					host.picking.select_nodes([art])
					reveal(art)
					break
		host.workspace.run(key)

func on_layer_button(item,_column,id,mouse_button):
	if mouse_button!=MOUSE_BUTTON_LEFT:return
	if deformers.entries.has(item):
		deformers.request(self, deformers.entries[item], id)
		return
	var n=item.get_metadata(0)
	if not is_instance_valid(n) or not items.has(n) or SceneLink.root(n,scene):return
	if focused_scope() and not host.picking.inside(n):return
	if ink_rows.selected(n,item):
		ink_rows.activate.call_deferred(self,item,id)
		return
	if id==2:
		if not links_menu.visible:show_links(n,list.get_local_mouse_position())
		return
	var reason=pose_lock_reason()
	if not reason.is_empty():
		status.text=reason
		return
	if protected(n.get_parent()):
		status.text=L10n.t("Сначала снимите замок или откройте видимость родительской папки.")
		return
	var keep_pen=id==0 and host.edit_screen.active and host.pen.enabled.button_pressed and is_instance_valid(host.pen.target) and host.pen.target==host.chosen
	if keep_pen:
		if host.pen.draft:
			status.text=L10n.pair("Сначала завершите штрих.","Finish the stroke first.")
			return
	else:host.workspace.stop()
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Видимость слоя") if id==0 else L10n.t("Защита слоя"),UndoRedo.MERGE_DISABLE,scene)
	if id==0:
		h.add_do_property(n,"visible",not n.visible)
		h.add_undo_property(n,"visible",n.visible)
	else:
		var old=n.get_meta("_edit_lock_") if n.has_meta("_edit_lock_") else null
		h.add_do_method(n,"set_meta","_edit_lock_",null if old else true)
		h.add_undo_method(n,"set_meta","_edit_lock_",old)
	# Eye and lock change access without emitting selection_changed.
	# Re-read the current selection after the flag on commit, Undo and Redo.
	h.add_do_method(host,"sync")
	h.add_undo_method(host,"sync")
	h.commit_action()
	if keep_pen:
		host.pen.style_sync()
		status.text=""
	else:host.workspace.run("pick")
	schedule()

func on_multi(_item,_column,_on):
	if syncing or pending_selection:return
	pending_selection=true
	apply_selection.call_deferred()

func apply_selection():
	if not pending_selection:return
	pending_selection=false
	if not alive:return
	if host.edit_screen.active and host.rig.has_preview():
		status.text=L10n.pair("Сначала примените или сбросьте позу FK.","Apply or reset FK before changing selection.")
		schedule()
		return
	if pose_drag():
		status.text=L10n.t("Завершите или отмените правку ключа перед сменой выделения.")
		schedule()
		return
	var line=list.get_selected()
	if line and ink_rows.selected(line.get_metadata(0),line):
		var paths=ink_rows.selected_targets(self)
		if paths.size()==1 and line.is_selected(0):
			ink_rows.activate(self,line)
			schedule()
			return
		if not paths.is_empty():
			if pose_lock_reason()!="" or host.edit_screen.gesture_active():
				status.text=L10n.pair("Завершите жест или предпросмотр.","Finish the gesture or preview first.")
			else:host.picking.select_path_targets(paths)
			schedule()
			return
	var targets=[]
	for n in items:
		if is_instance_valid(n) and items[n].is_selected(0) and (not focused_scope() or host.picking.inside(n)):targets.append(n)
	host.picking.select_nodes(targets)
	schedule()

func on_mouse(_position,mouse_button):
	if mouse_button!=MOUSE_BUTTON_RIGHT:return
	var at=list.get_item_at_position(_position)
	if not at:return
	if pose_drag():
		status.text=L10n.t("Завершите или отмените правку ключа.")
		return
	var n=at.get_metadata(0)
	if not is_instance_valid(n) or (focused_scope() and not host.picking.inside(n)):return
	var sel=EditorInterface.get_selection().get_selected_nodes()
	# Right-click a member of the current selection without collapsing it.
	pending_selection=false
	if ink_rows.selected(n,at):
		if not host.picking.has_selected_path(n,at.get_metadata(1)):
			if not host.picking.select_path_targets([{"art":n,"id":at.get_metadata(1)}]):return
	elif n not in sel or host.picking.path_intent():host.picking.select_nodes([n])
	show_context([],Vector2.ZERO,false,true)
	context_parent=file_target(_position)

func on_empty_mouse(_position,mouse_button):
	if mouse_button!=MOUSE_BUTTON_RIGHT or not alive:return
	context.clear()
	commands.clear()
	context_parent=focused_scope() if is_instance_valid(focused_scope()) and is_folder(focused_scope()) else null
	add_file_commands(context)
	context.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))

func canvas_input(e):
	if primitive_mode!="":return primitive_input(e)
	if host.picking.mode=="" or host.picking.dragging_frame or not host.picking.trace.is_empty() or not host.picking.pending_frame.is_empty():return false
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_RIGHT or not e.pressed or pose_drag():return false
	var pick=host.picking
	var overlap=host.picking.overlap_candidates(e.position,host.picking.target_kind,e.alt_pressed)
	if not e.alt_pressed and pick.frame_allowed() and (pick.roots.size()>1 or not pick.roots[0] is Art or overlap.is_empty()):
		var f=pick.active_frame()
		if f.contains(f.layout(pick.subject()),e.position):
			# Keep the frame selection and offer the rendered hits under it.
			show_context(overlap,e.position,e.alt_pressed)
			return true
	if overlap.is_empty():
		# After an area selection, RMB on a blank point opens commands
		# for the existing selection, rather than picking a different Art.
		if host.picking.area_mode() and not host.picking.scope:return show_selection_context()
		return false
	var n=overlap[0].node
	var sel=EditorInterface.get_selection().get_selected_nodes()
	if not sel.any(func(other):return other==n or other.is_ancestor_of(n)):
		host.picking.select_nodes([n])
	show_context(overlap,e.position,e.alt_pressed)
	return true

func pose_drag():
	return is_instance_valid(host.keys.art) and (host.keys.moving>=0 or not host.keys.art.preview_key.is_empty())

func inspect_key():
	var w=host.workspace
	if not w.key_held():return
	var a=w.key_context.art
	if not is_instance_valid(a):return
	var s=a.document.get("shapes",[]).filter(func(x):return x.svg_id==w.key_context.shape)
	if s.is_empty():return
	a.refresh_values()
	var info=Art.FX.solve(a,s[0],0)
	var trace=[]
	for row in info.trace:trace.append(str(row[0])+": "+(L10n.t("уступил") if row[2] else str(row[1].snapped(Vector2(0.1,0.1)))))
	status.text=L10n.t("Влияния · только чтение · опорная точка 0 (до последующих деформеров)\n")+("\n".join(trace) if not trace.is_empty() else L10n.t("Нет записанных воздействий."))

func pose_lock_reason():
	if host.group_keys.active:return host.group_keys.lock_reason()
	if host.workspace.key_held():
		return host.workspace.key_description()+L10n.t("\n↶ К ключу — продолжить. В основу — закончить режим.")
	if pose_drag() or host.keys.editing():
		return L10n.t("Правится ключ формы. Завершите жест и отключите «Править форму», чтобы изменить основу.")
	if host.motors.is_visible_in_tree() and is_instance_valid(host.motors.preview):
		return L10n.t("Идёт просмотр моторчиков. Выйдите из просмотра перед правкой основы.")
	if host.clips.is_visible_in_tree() and is_instance_valid(host.clips.motor) and is_instance_valid(host.clips.motor.player):
		return L10n.t("Открыт просмотр клипа / XY. Вернитесь к основе перед правкой рисунка.")
	return ""

func command(title,id,why="",menu:PopupMenu=null):
	if host.edit_screen.active and not host.edit_screen.supports(id):why=L10n.t("Пока в обычном 2D.")
	if id in VECTOR_TOOLS and EditorInterface.get_selection().get_selected_nodes().any(is_image):why=image_warning()
	var index=commands.size()
	commands.append(id)
	var destination=menu if menu!=null else context
	destination.add_item(title,1000+index)
	if not why.is_empty():
		destination.set_item_disabled(destination.item_count-1,true)
		destination.set_item_tooltip(destination.item_count-1,why)

func context_group(title,key):
	var sub=context_groups[key]
	sub.clear()
	context.add_submenu_item(title,key)
	return sub

func add_clipboard_commands(menu,one):
	if edit_controls and one:
		menu.add_item(L10n.pair("Копировать  Ctrl+C","Copy  Ctrl+C"),COPY)
		menu.add_item(L10n.pair("Вставить  Ctrl+V","Paste  Ctrl+V"),PASTE)
		menu.set_item_disabled(menu.get_item_index(PASTE),not clipboard.branch and not clipboard.path)
		if not is_image(one):menu.add_item(L10n.pair("Дублировать  Ctrl+D","Duplicate  Ctrl+D"),COPY_DRAWING)

func show_selection_context():
	if not alive or host.workspace.native_selection or host.group_keys.active or pose_drag() or not host.picking.mode in ["pick","lasso","marquee"] or host.picking.dragging_frame or not host.picking.trace.is_empty() or not host.picking.pending_frame.is_empty():return false
	if host.picking.roots.is_empty() or not host.picking.roots.all(func(n):return host.picking.allowed(n)):return false
	show_context()
	return true

func show_context(overlap=[],overlap_pos=Vector2.ZERO,overlap_alt=false,from_layers=false):
	context_from_layers=from_layers
	context_parent=null
	var selection=EditorInterface.get_selection().get_selected_nodes()
	var one=selection[0] if selection.size()==1 else null
	var art=one if one is Art else null
	var usable=is_instance_valid(art) and host.picking.allowed(art)
	var closed=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.closed)
	var filled=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.closed and s.fill.a>0)
	var has_curve=usable and art.document.get("shapes",[]).any(func(s):return s.curve and s.curve.point_count>1)
	var lock=pose_lock_reason()
	var one_reason=L10n.t("Выберите один видимый, незаблокированный рисунок.")
	var need_curve=one_reason if not usable else L10n.t("Сначала нарисуйте или импортируйте кривую.")
	context.clear()
	commands.clear()
	context.add_separator(L10n.t("Выбор · ")+(str(one.name) if one else str(selection.size())))
	host.picking.add_overlap_menu(context,overlap,overlap_pos,overlap_alt)
	if SceneLink.root(one,scene):
		command(L10n.t("Открыть исходную сцену"),"linked_open")
		command(L10n.t("Сделать независимым"),"linked_unique")
		context.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))
		return
	if from_layers:add_clipboard_commands(context,one)
	if from_layers:
		add_file_commands(context)
		context.add_item(L10n.pair("Вписать выделение","Fit Selection"),FIT_SELECTION)
		image_commands(context,one)
		context.add_separator()
		add_layer_commands(context)
		_rename_command(context,one)
		if one and items.has(one) and not host.picking.path_intent():
			context.add_item(L10n.pair("Разблокировать","Unlock") if one.get_meta("_edit_lock_",false) else L10n.pair("Заблокировать","Lock"),LOCK_LAYER)
			context.set_item_disabled(context.get_item_index(LOCK_LAYER),protected(one.get_parent()) or lock!="")
	if host.picking.frame_allowed() and not host.edit_screen.gesture_active():
		context.add_item(L10n.pair("Отразить по X","Flip X"),FLIP_X)
		context.add_item(L10n.pair("Отразить по Y","Flip Y"),FLIP_Y)
		if selection.size()>1 and not from_layers:
			context.add_item(L10n.pair("Сгруппировать","Group"),GROUP_LAYERS)
	var ancestors=host.picking.ancestry(one)
	if not ancestors.is_empty():
		command(L10n.t("Родитель: ")+str(ancestors[0].name),"parent")
		if ancestors.size()>1:command(L10n.t("Верхняя группа: ")+str(ancestors[-1].name),"outer")
	command(L10n.t("Править узлы"),"nodes",lock if not lock.is_empty() else ("" if has_curve else need_curve))
	var create=context_group(L10n.t("Создать / оформление"),"ArtistCreate")
	command(L10n.t("Перо"),"pen",lock if not lock.is_empty() else ("" if usable else one_reason),create)
	command(L10n.t("Новая линия · открытая"),"line",lock,create)
	if edit_controls:
		command(L10n.pair("Новый замкнутый контур","New closed path"),host.pen.closed_preset(),lock,create)
		command(L10n.pair("Фигура · прямоугольник или эллипс","Shape · rectangle or ellipse"),host.edit_screen.tool_palette.groups.shapes.preferred.id,lock,create)
	else:
		command(L10n.t("Новый контур · замкнутый без заливки"),"outline",lock,create)
		command(L10n.t("Новая фигура · заливка"),"form",lock,create)
		command(L10n.t("Прямоугольник"),"rectangle",lock,create)
		command(L10n.t("Эллипс"),"ellipse",lock,create)
	command(L10n.t("Переключить заливку"),"fill",lock if not lock.is_empty() else ("" if is_instance_valid(closed_shape(art)) and usable else L10n.t("Выберите замкнутый контур.")),create)
	if not from_layers and edit_controls and one:
		create.add_separator()
		add_clipboard_commands(create,one)
	command(L10n.t("Воздействия… · назначения и порядок"), "effects_context")
	command(L10n.t("Назначить / открыть общий Warp"),"warp",lock if not lock.is_empty() else ("" if not host.warp_tool.drawings().is_empty() else L10n.t("Выберите рисунки с кривыми или их папку.")))
	var rig_menu=context_group(L10n.t("Сетка / связи / поверхность"),"ArtistRig")
	command(L10n.t("Общая сетка по силуэту (треугольники)"),"weights",lock if not lock.is_empty() else ("" if (selection.size()==1 or host.weights.selection_owner()!=null) else L10n.t("Выберите одну группу или все её видимые части.")),rig_menu)
	command(L10n.t("Скользящий шов…"),"slide",lock if not lock.is_empty() else ("" if has_curve else need_curve),rig_menu)
	command(L10n.t("Связать участки (Стыки)…"),"joins",lock if not lock.is_empty() else ("" if closed else L10n.t("Выберите замкнутый контур.")),rig_menu)
	command(L10n.t("Поверхность рисунка…"),"surface",lock if not lock.is_empty() else ("" if filled else L10n.t("Нужна замкнутая заливка.")),rig_menu)
	command(L10n.t("Автопатч… · маска штриха"),"patch",lock if not lock.is_empty() else ("" if has_curve else need_curve),rig_menu)
	var brushes=context_group(L10n.t("Кисти температуры"),"ArtistBrush")
	command(L10n.t("Температура шва…"),"seam",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	command(L10n.t("Температура Warp…"),"linewarp",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	command(L10n.t("Температура весов костей…"),"linebone",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	command(L10n.t("Температура физики…"),"physics",lock if not lock.is_empty() else ("" if has_curve else need_curve),brushes)
	var keys_menu=context_group(L10n.t("Ключи формы / группы"),"ArtistKeys")
	if host.workspace.key_held():command(L10n.t("Вернуться к удержанному ключу"),"keys","",keys_menu)
	else:command(L10n.t("Ключи формы"),"keys","" if has_curve else need_curve,keys_menu)
	command(L10n.t("Групповой ключ…"),"group_keys",lock,keys_menu)
	context.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))

func on_command(id):
	if id in [ADD_FILE,ADD_REFERENCE,FIT_SELECTION,FIT_REFERENCE,REPLACE_IMAGE,DUPLICATE_IMAGE,DELETE_IMAGE]:
		if not alive or not is_instance_valid(files):return
		apply_selection()
		match id:
			ADD_FILE:files.open(context_parent)
			ADD_REFERENCE:files.open_reference()
			FIT_SELECTION:files.fit_selection()
			FIT_REFERENCE:files.fit_reference()
			_:image_action(id)
		return
	if id==DRAW_ORDER_GROUP:toggle_draw_order_group();return
	if id==MOVE_PARENT:move_to_parent();return
	if id in [FLIP_X,FLIP_Y]:
		host.picking.flip(id==FLIP_X)
		return
	if id in [COPY_DRAWING,COPY,PASTE]:
		clipboard_action(id,context_from_layers)
		return
	if id==LOCK_LAYER:
		var target=layer_target()
		if target and not host.picking.path_intent():on_layer_button(items[target],1,1,MOUSE_BUTTON_LEFT)
		return
	if id==FOCUS_GROUP:
		var n=layer_target()
		if can_isolate(n):enter_focus(n)
		return
	if id==GROUP_LAYERS:group_selection();return
	if id==UNGROUP_LAYERS:group_selection(true);return
	if id==RENAME:begin_rename.call_deferred();return
	if id in [FRONT,BACK]:send_to_edge(-1 if id==FRONT else 1);return
	if id>=1000 and id-1000<commands.size():run(commands[id-1000])

func image_action(id):
	var n=layer_target()
	if not is_image(n):return
	status.text=layer_problem(n)
	if status.text!="":return
	if id==REPLACE_IMAGE:
		files.replace_image(n)
		return
	var refs=preload("layer_tree_transaction.gd").new()
	if n.get_child_count()!=0 or DrawOrderGroup.within(n) or refs.animation_boundary(n):
		status.text=L10n.pair("Нужно отдельное изображение вне анимации и режима одного слоя.","Select a standalone image outside an animation or single-layer group.")
		return
	var parent=n.get_parent()
	if id==DUPLICATE_IMAGE:
		var copy=n.duplicate(Node.DUPLICATE_SCRIPTS|Node.DUPLICATE_GROUPS)
		copy.document={"shapes":[],"item_id":Resource.generate_scene_unique_id()}
		if n.source:copy.source=n.source.duplicate(false)
		for key in [Art.JOIN_ID,preload("../runtime/motion/controller.gd").UID]:
			if copy.has_meta(key):copy.remove_meta(key)
		var history=host.get_undo_redo()
		history.create_action(L10n.pair("Дублировать изображение","Duplicate Image"),UndoRedo.MERGE_DISABLE,scene)
		history.add_do_method(host,"attach",parent,copy,scene)
		history.add_do_method(parent,"move_child",copy,n.get_index()+1)
		history.add_do_reference(copy)
		history.add_undo_method(parent,"remove_child",copy)
		history.commit_action()
		host.focus(copy)
		return
	# Reuse the same reference audit as Ungroup before detaching a layer.
	refs.scene=scene
	refs.removed=n
	refs.moved=[n]
	refs.original_parents[n]=parent
	if not refs.capture_refs():
		status.text=L10n.pair("Есть ссылки на изображение. Сначала переназначьте их.","Other nodes reference this image. Reassign them first.")
		return
	var h=host.get_undo_redo()
	h.create_action(L10n.pair("Удалить изображение","Delete Image"),UndoRedo.MERGE_DISABLE,scene)
	h.add_do_method(parent,"remove_child",n)
	h.add_undo_method(host,"attach",parent,n,scene)
	h.add_undo_method(parent,"move_child",n,n.get_index())
	h.add_undo_reference(n)
	h.commit_action()
	host.focus(parent)

func image_warning():
	return L10n.pair("Для этого инструмента нужен векторный контур. Для изображения доступны рамка, кости и сетка.","This tool needs a vector path. Images support the frame, bones and mesh.")

# Group creation and grouped keys share pose protection. A single-key
# edit still checks layer locks while working away from the neutral pose.
const BASE_AND_LAYER_TOOLS = [
	"pencil", "erase_path", "scissors", "rectangle", "ellipse", "line", "outline", "form", "fill", "new",
	"folder", "svg", "warp", "pen", "nodes", "joins", "surface", "import", "patch", "weights",
	"mesh", "fx", "slide", "seam", "linewarp", "linebone", "physics", "chain", "joint", "bind",
	"pose", "frame", "document", "clips", "motors", "xy",
]

func guard(id):
	if not alive:return true
	if id in VECTOR_TOOLS and EditorInterface.get_selection().get_selected_nodes().any(is_image):
		status.text=image_warning()
		return false
	if SceneLink.selected(EditorInterface.get_edited_scene_root()) and id not in ["pick","select","marquee","lasso","parent","outer"]:
		status.text=L10n.t("Связанный экземпляр: откройте исходную сцену или сделайте независимым.")
		return false
	if host.edit_screen.active and host.rig.has_preview():
		status.text=L10n.t("Сначала примените или сбросьте предпросмотр позы FK.")
		return false
	if host.edit_screen.active and id in ["svg","import","library_insert"] and host.edit_screen.gesture_active():
		status.text=L10n.t("Сначала завершите или отмените текущий жест.")
		return false
	if host.edit_screen.active and not host.edit_screen.supports(id):
		status.text=L10n.t("Этот инструмент пока работает в 2D. Переключитесь на 2D.")
		return false
	# Asset insertion is the existing New guard, but does not start Pen.
	if id=="library_insert":id="new"
	if host.group_keys.active:
		if id=="group_keys":return true
		status.text=host.group_keys.lock_reason()
		return false
	var reason=pose_lock_reason()
	if not reason.is_empty() and (id in BASE_AND_LAYER_TOOLS or id in ["group", "group_keys"]):
		status.text=reason
		host.label.text=L10n.t("  Правка основы заблокирована")
		return false
	if id in BASE_AND_LAYER_TOOLS or id == "keys":
		if id=="clips" and is_instance_valid(host.rig.root) and host.rig.root.has_meta("animate_stage"):
			return not protected(host.rig.root)
		var collective=id in ["warp","frame","chain","joint","pose","weights","mesh","import","document","clips","motors","xy"]
		for n in EditorInterface.get_selection().get_selected_nodes():
			if protected(n,collective):
				status.text=L10n.t("Слой скрыт или защищён. Откройте видимость / снимите замок, чтобы редактировать.")
				return false
		if id in ["chain","joint","pose","clips","motors","xy"] and protected(host.rig.root,true):
			status.text=L10n.t("В этой фигуре есть защищённые слои. Снимите замок для общей правки.")
			return false
	return true

func run(id):
	if not alive or id=="unavailable":return
	if id=="linked_open":host.workspace.library.open_linked();return
	if id=="linked_unique":host.workspace.library.make_unique();return
	if id in ["parent","outer"]:
		host.picking.parent_choice(id=="outer")
		return
	if id=="effects_context":
		host.effect_context.show()
		return
	if not guard(id):return
	status.text=""
	if id in ["pencil","rectangle","ellipse"]:
		begin_primitive(id)
		return
	if id=="fill":
		toggle_fill()
		return
	if id in ["line","outline","form"]:
		var pen=host.pen
		host.workspace.run("new")
		if pen.enabled.button_pressed:pen.begin_creation(id)
		return
	host.workspace.desk.activate(id)

const FreehandOptions=preload("freehand_options.gd")
var pencil_options

# Creating another path and creating another independent layer are separate
# destinations of the same tools. Keep their old defaults (Pencil appends to
# a selected Art, primitives create independent layers) and make the choice
# explicit; never infer or broaden an armed target on release.
func primitive_candidate()->Art:
	var nodes=EditorInterface.get_selection().get_selected_nodes()
	if nodes.size()!=1 or not nodes[0] is Art:return null
	var n:Art=nodes[0]
	if is_image(n) or n.symbol or protected(n) or not host.picking.allowed(n) or not host.picking.inside(n):return null
	return n

func primitive_new_parent():
	return host.destination()

func capture_primitive_parent():
	implicit_parent=false
	primitive_parent=primitive_new_parent()
	primitive_parent_required=is_instance_valid(primitive_parent)

func primitive_target_reason()->String:
	if EditorInterface.get_selection().get_selected_nodes().size()>1:return L10n.pair("Выберите один слой или группу.","Select one layer or group.")
	if primitive_append:
		if not is_instance_valid(primitive_target) or primitive_candidate()!=primitive_target:
			return L10n.pair("Целевой слой изменился. Выберите его заново.","The target layer changed. Choose it again.")
	elif primitive_parent_required:
		if not is_instance_valid(primitive_parent) or not primitive_parent.is_inside_tree() or protected(primitive_parent) or not host.picking.inside(primitive_parent):
			return L10n.pair("Целевая группа недоступна. Выберите её заново.","The target group is unavailable. Choose it again.")
	elif is_instance_valid(host.picking.scope):
		return L10n.pair("Выйдите из локального контура для создания слоя.","Leave the local contour to create a layer.")
	return ""

func set_primitive_append(on:bool)->bool:
	if primitive_mode=="" or primitive_drag or host.edit_screen.gesture_active():return false
	var candidate=primitive_candidate()
	if on and not candidate:
		status.text=L10n.pair("Для добавления контура выберите один независимый векторный слой.","Select one independent vector layer to append a path.")
		return false
	primitive_append=on
	primitive_append_explicit=true
	primitive_target=candidate if on else null
	capture_primitive_parent()
	primitive_drawn=false
	host.picking.clear_path_targets()
	host.pen.style_signature=[]
	host.pen.style_sync()
	host.update_overlays()
	return true

func begin_primitive(id):
	if not guard(id):return
	host.workspace.run("pick")
	primitive_mode=id
	primitive_drawn=false
	primitive_scene=EditorInterface.get_edited_scene_root()
	primitive_append=id=="pencil" and host.chosen is Art
	primitive_append_explicit=false
	primitive_target=primitive_candidate() if primitive_append else null
	capture_primitive_parent()
	host.picking.clear_path_targets()
	host.pen.style_sync()
	if id=="pencil":
		if not pencil_options:pencil_options=FreehandOptions.new()
		status.text=L10n.pair("Рисуйте ЛКМ · Shift — по горизонтали или вертикали · ПКМ — настройки · Esc отменяет","Draw with LMB · Shift for horizontal or vertical · Right-click for options · Esc cancels")
		return
	set_shape_variant(id)

func set_shape_variant(id: String):
	primitive_mode=id
	status.text=(L10n.t("Прямоугольник") if id=="rectangle" else L10n.t("Эллипс"))+L10n.pair(" · протяните рамку · Shift — равные стороны · Esc — отменить"," · Drag a box · Shift for equal sides · Esc to cancel")
	host.update_overlays()

func cancel_primitive():
	erase_source=null
	samples.clear()
	ink_owner=null
	host.snap.clear()
	primitive_mode=""
	primitive_drawn=false
	primitive_drag=false
	primitive_scene=null
	primitive_parent=null
	primitive_parent_required=false
	implicit_parent=false
	primitive_append=false
	primitive_append_explicit=false
	primitive_target=null
	if alive:host.update_overlays()

func primitive_corner(e):
	if not e.shift_pressed:return host.snap.point(e.position)
	host.snap.clear()
	var delta:Vector2=e.position-primitive_start
	var side=maxf(absf(delta.x),absf(delta.y))
	return primitive_start+Vector2(-side if delta.x<0 else side,-side if delta.y<0 else side)

func primitive_input(e):
	if EditorInterface.get_edited_scene_root()!=primitive_scene or not guard(primitive_mode):
		cancel_primitive()
		return false
	if primitive_mode=="erase_path":return erase_input(e)
	# Undo of the very first drawing also removes its implicit Figure.
	# Re-arm only a blank canvas, never redirect an explicit layer or folder.
	if implicit_parent and not primitive_drag and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		if primitive_scene.get_child_count()==0 and (not is_instance_valid(primitive_parent) or not primitive_parent.is_inside_tree()) and EditorInterface.get_selection().get_selected_nodes().is_empty():
			primitive_parent=null
			primitive_parent_required=false
			implicit_parent=false
			primitive_drawn=false
			host.pen.style_sync()
	var pick=host.picking
	if primitive_drawn and not primitive_drag and primitive_mode in ["rectangle","ellipse"]:
		if pick.dragging_frame:return pick.explicit_frame(e)
		if e is InputEventMouseButton and pick.created_frame_press(e):return true
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		var clear_frame=primitive_drawn and not primitive_drag and primitive_mode in ["rectangle","ellipse"]
		cancel_primitive()
		if clear_frame:
			if host.edit_screen.active:host.picking.deselect()
			else:
				host.workspace.run("pick")
				host.picking.select_nodes([])
			status.text=""
			return true
		status.text=L10n.t("Создание фигуры отменено.")
		return true
	var problem=primitive_target_reason()
	if problem!="":
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
			cancel_primitive()
			return true
		if primitive_drag:
			primitive_drag=false
			samples.clear()
			ink_owner=null
			host.snap.clear()
			host.update_overlays()
		status.text=problem
		return e is InputEventMouse
	if primitive_mode=="pencil" and not primitive_drag and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
		pencil_options.open(box)
		return true
	if primitive_mode=="pencil" and (e is InputEventMouseMotion or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT)):
		return pencil_input(e)
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			cancel_primitive()
			status.text=L10n.t("Создание фигуры отменено.")
			return true
		if e.button_index!=MOUSE_BUTTON_LEFT:return false
		if e.pressed:
			primitive_drag=true
			primitive_start=host.snap.point(e.position)
			primitive_end=primitive_start
		elif primitive_drag:
			primitive_end=primitive_corner(e)
			var rect=Rect2(primitive_start,primitive_end-primitive_start).abs()
			var mode=primitive_mode
			primitive_drag=false
			host.snap.clear()
			if rect.size.x>=4 and rect.size.y>=4:
				create_primitive(mode,rect)
			elif primitive_drawn and rect.size.length()<4 and host.picking.detail(e.position).is_empty():
				cancel_primitive()
				if host.edit_screen.active:host.picking.deselect()
				else:
					host.workspace.run("pick")
					host.picking.select_nodes([])
				status.text=""
			else:status.text=L10n.pair("Слишком маленькая рамка. Протяните снова.", "Too small. Drag again.")
		host.update_overlays()
		return true
	if e is InputEventMouseMotion and primitive_drag:
		primitive_end=primitive_corner(e)
		host.update_overlays()
		return true
	return false

# Detached preview shares the final Art pipeline, including one coverage
# mesh for pressure and translucent joins. Never append preview resources
# to a user's scene or document.
var ink_preview:Art
var preview_samples:=-1

func _preview_ink(overlay,frame,shape):
	if not is_instance_valid(ink_preview):ink_preview=Art.new()
	if shape:ink_preview.document={"shapes":[shape]}
	var sink=preload("../runtime/screen_renderer.gd").new(overlay,frame,Color.WHITE,ink_preview.smoothing_enabled())
	ink_preview.render_to(sink)
	overlay.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_primitive(overlay):
	if primitive_mode=="erase_path":
		draw_eraser(overlay)
		return true
	# An idle brush must not paint selection outlines over the just-finished ink.
	if not primitive_drag and primitive_mode=="pencil" and pencil_options and pencil_options.draw_fill:return true
	if not primitive_drag or primitive_mode=="":return false
	var view=overlay.gesture_view() if overlay.has_method("gesture_view") else Transform2D.IDENTITY
	if primitive_mode=="pencil":
		if samples.size() == 1 and not pencil_options.draw_fill:
			overlay.draw_set_transform_matrix(view * ink_frame)
			overlay.draw_circle(ink_frame.affine_inverse() * samples[0], ink_width * 0.5, ink_color, true, -1.0, true)
			overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
			return true
		if samples.size()>512 and not pencil_options.draw_fill:
			# Bound fit work during long gestures. The full fit and pressure
			# profile are still committed once on release.
			overlay.draw_set_transform_matrix(view*ink_frame)
			overlay.draw_polyline(ink_frame.affine_inverse()*samples,ink_color,ink_width,true)
			overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
			return true
		var draft=null
		if preview_samples!=samples.size():
			draft=_pencil_shape({})
			if not draft:
				status.text=L10n.pair("Кисть: упростите штрих или измените ширину.","Brush: simplify the path or change the width.")
				return true
			preview_samples=samples.size()
		_preview_ink(overlay,view*ink_frame,draft)
		return true
	var rect=Rect2(primitive_start,primitive_end-primitive_start).abs()
	var space=primitive_target if primitive_append else (primitive_parent if is_instance_valid(primitive_parent) else primitive_scene)
	if not is_instance_valid(space) or rect.size.x<4 or rect.size.y<4:return true
	var frame=host.canvas_for(space)
	if is_zero_approx(frame.determinant()):return true
	var shape=Contour.primitive(rect,frame.affine_inverse(),primitive_mode=="ellipse")
	host.pen.apply_creation_style(shape,primitive_drawn)
	shape.line_style=host.pen.new_stroke_style(true)
	_preview_ink(overlay,view*frame,shape)
	return true

# Lock the first deliberate movement in press coordinates. Keep the same
# axis through mouse-up even when Shift comes up a little earlier.
func _ink_position(e) -> Vector2:
	constrain_ink = constrain_ink or e.shift_pressed
	if not constrain_ink:
		return e.position
	var delta: Vector2 = e.position - samples[-1]
	if ink_axis == Vector2.ZERO:
		if delta.length_squared() < 9.0 and e is InputEventMouseMotion:
			return samples[-1]
		ink_axis = Vector2.RIGHT if absf(delta.x) >= absf(delta.y) else Vector2.DOWN
	return samples[-1] + ink_axis * delta.dot(ink_axis)

func pencil_input(e):
	if e is InputEventMouseButton and e.pressed:
		var problem=primitive_target_reason()
		if problem!="":
			status.text=problem
			return true
		ink_owner=primitive_target if primitive_append else null
		var base=ink_owner if ink_owner else (primitive_parent if primitive_parent else primitive_scene)
		if not is_instance_valid(base) or not base is Node2D:return true
		ink_frame=host.canvas_for(base)
		ink_color=host.pen.stroke.color
		ink_width=host.pen.width.value
		if ink_color.a==0 or ink_width<=0 or is_zero_approx(ink_frame.determinant()):
			status.text=L10n.pair("Проверьте цвет, толщину штриха и масштаб","Check stroke color, width and scale")
			return true
		if not pencil_options:pencil_options=FreehandOptions.new()
		preview_samples=-1
		ink_axis = Vector2.ZERO
		constrain_ink = e.shift_pressed
		pencil_options.begin_pressure()
		samples=PackedVector2Array([e.position])
		primitive_drag=true
		return true
	if not primitive_drag:return false
	var point := _ink_position(e)
	var distance: float = samples[-1].distance_squared_to(point)
	if e is InputEventMouseMotion:
		if distance >= 1.0:
			samples.append(point)
			pencil_options.record_pressure(e.pressure)
		return true
	primitive_drag = false
	if distance > 0 and (samples.size() > 1 or distance >= 1.0):
		samples.append(point)
	if samples.size() > 1 or pencil_options.draw_fill:
		finish_pencil()
	samples.clear()
	ink_owner=null
	return true

func simplify_ink() -> PackedVector2Array:
	if not pencil_options:
		pencil_options = FreehandOptions.new()
	return pencil_options.simplify(samples)

func _pencil_shape(doc):
	if pencil_options.draw_fill and samples.size()>2048:return null
	if pencil_options.draw_fill and samples.size() == 1:
		# A tap uses the same local nib, owner and single transaction as a sweep.
		var center: Vector2 = ink_frame.affine_inverse() * samples[0]
		if not center.is_finite() or not is_finite(ink_width) or ink_width < 0.25 or ink_width > 1024:
			return null
		var diameter := Vector2.ONE * ink_width
		var dot := Contour.primitive(Rect2(center - diameter * 0.5, diameter), Transform2D.IDENTITY, true, doc)
		dot.fill = ink_color
		dot.stroke = Color.TRANSPARENT
		dot.width = 0
		return dot
	var shape=Contour.fresh(doc)
	shape.line_style=host.pen.new_stroke_style()
	shape.fill=Color.TRANSPARENT
	shape.stroke=ink_color
	shape.width=ink_width
	var inverse=ink_frame.affine_inverse()
	var points=simplify_ink()
	if points.size()==2 and points[0]==points[1]:return null
	pencil_options.build(shape.curve,points,inverse)
	if pencil_options.draw_fill:return pencil_options.footprint(shape,ink_frame)
	shape.ensure_ids()
	pencil_options.apply_pressure(shape,samples,inverse)
	return shape

func finish_pencil():
	var problem=primitive_target_reason()
	if problem!="" or (primitive_append and ink_owner!=primitive_target):
		status.text=problem if problem!="" else L10n.pair("Целевой слой изменился.","The target layer changed.")
		return
	var shape=_pencil_shape(ink_owner.document if ink_owner else {})
	if not shape:
		if pencil_options.draw_fill:status.text=L10n.pair("Кисть: упростите штрих или измените ширину.","Brush: simplify the path or change the width.")
		return
	var title=L10n.pair("Кисть · заливка","Brush fill") if pencil_options.draw_fill else L10n.pair("Нарисовать штрих","Draw stroke")
	var appended=ink_owner!=null
	if ink_owner:
		var error=preload("topology.gd").new().commit(host,ink_owner,shape,title)
		if error!="":
			status.text=error
			return
	else:
		ink_owner=host.item("Ink",null,true)
		ink_owner.document=Contour.replace({},shape)
		_insert_drawing(ink_owner, title)
		if not primitive_append_explicit:
			primitive_append=true
			primitive_target=ink_owner
	_select_created_path(ink_owner,shape,appended,true)
	status.text=title+" · "+shape.svg_id

const EraseOps=preload("path_ops.gd")
var erase_radius:=16.0
var erase_cursor:=Vector2.INF
var erase_source
var erase_world:Transform2D
var erase_section_warning := ""

func erase_section_reason() -> String:
	var reason: String = erase_reason()
	if not reason.is_empty():
		return reason
	return EraseOps.gap_reason(host, host.pen.style_owner(), erase_target())

func sync_erase_access(force := false):
	var reason := erase_section_reason()
	if force or reason != erase_section_warning:
		erase_section_warning = reason
		if not reason.is_empty():
			erase_cursor = Vector2.INF
		status.text = reason if not reason.is_empty() else L10n.pair(
			"ЛКМ — участок выбранной линии. Esc — отмена.", "Drag across the selected centerline. Esc cancels.")

func begin_eraser():
	var s=erase_target()
	var owner=host.pen.style_owner()
	var why=erase_reason()
	if why=="":why=EraseOps.blocker(owner,s)
	if why!="":
		status.text=why
		return
	host.edit_screen._leave_for_tool()
	host.workspace.run("pick")
	primitive_mode="erase_path"
	primitive_drawn=true # Existing ink, never a new Pen draft.
	primitive_scene=scene
	host.pen.path_owner=owner
	host.pen.path_id=s.svg_id
	erase_cursor=Vector2.INF
	sync_erase_access(true)
	host.edit_screen.canvas.grab_focus()

func erase_input(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if not primitive_drag:cancel_primitive()
		else:end_erase()
		status.text=""
		return true
	if e is InputEventMouseMotion:
		if not primitive_drag and not erase_section_warning.is_empty():
			return true
		erase_cursor=e.position
		if primitive_drag and samples[-1].distance_squared_to(e.position)>=0.25:
			if samples.size()>=1023:
				end_erase()
				status.text=L10n.pair("Сократите жест ластика.","Shorten the eraser gesture.")
			else:samples.append(e.position)
		host.update_overlays()
		return true
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return false
	# Revalidate at both ends of a gesture, even if the toolbar is stale.
	sync_erase_access()
	if not erase_section_warning.is_empty():
		if primitive_drag:end_erase()
		status.text = erase_section_warning
		return true
	erase_cursor=e.position
	var art=host.pen.style_owner()
	var s=erase_target()
	if e.pressed:
		ink_owner=art
		erase_source=s
		status.text=L10n.pair("Отпустите для разреза · Esc — отмена","Release to cut · Esc cancels")
		erase_world=art.global_transform*s.matrix
		ink_frame=host.canvas_for(art)*s.matrix
		samples=PackedVector2Array([e.position])
		primitive_drag=true
		host.update_overlays()
	elif primitive_drag:
		if ink_owner!=art or s!=erase_source or erase_world!=art.global_transform*s.matrix:
			status.text=L10n.pair("Изменился выбранный контур.","Selected path changed.")
		else:
			if samples[-1]!=e.position:samples.append(e.position)
			var result=EraseOps.sweep_erase(host,art,s,ink_frame,samples,erase_radius)
			status.text=result if result!="" else L10n.pair("Участок стёрт","Section erased")
		end_erase()
	return true

func end_erase():
	primitive_drag=false
	samples.clear()
	ink_owner=null
	erase_source=null
	host.update_overlays()

func draw_eraser(overlay):
	if not erase_cursor.is_finite():return
	var view=overlay.gesture_view() if overlay.has_method("gesture_view") else Transform2D.IDENTITY
	var radius=erase_radius*view.x.length()
	if samples.size()>1:overlay.draw_polyline(view*samples,Color(0.9,0.35,0.2,0.25),2*radius,true)
	overlay.draw_arc(view*erase_cursor,radius,0,TAU,64,Color.WHITE,3,true)
	overlay.draw_arc(view*erase_cursor,radius,0,TAU,64,Color.BLACK,1,true)

func erase_target():
	var art=host.pen.style_owner()
	if not is_instance_valid(art) or host.pen.selected_path_count()>1:return null
	if host.pen.selected_path_count()==1:
		var ref=host.picking.path_primary()
		if ref.get("art")!=art:return null
		return ref.get("shape")
	if primitive_mode=="pencil" and art==host.pen.path_owner:
		return host.pen.paintable_shape(art,host.pen.path_id)
	return host.pen.style_target()

func erase_reason():
	var art=host.pen.style_owner()
	var shape=erase_target()
	if not is_instance_valid(scene) or scene!=EditorInterface.get_edited_scene_root() or not shape or not shape.curve or not shape.png.is_empty():return L10n.pair("Выберите один векторный контур","Select one vector path")
	if protected(art) or SceneLink.root(art,scene) or art.symbol or shape.compound_owner!="" or shape.compound_curves or art.document.get("source","")!="" or art.svg_source:
		return L10n.pair("Защищённый, составной или связанный контур","Locked, compound or linked path")
	if "branch_rules" in art and art.branch_rules.any(func(r):return shape.svg_id in [r.stem,r.limb]):
		return L10n.pair("Сначала отсоедините ветвь от ствола.","Detach the branch from the stem first.")
	if art.parameters or art.pose_corrections or art.effects or art.soft_settings or art.seam_rules or art.patch_rule or art.relief or art.skin_data or art.driver or art.warp or art.warp_space or art.document.get("bindings",{}) or art.slide_guide or art.patch_mask or art.surface_target:
		return L10n.pair("Сначала снимите привязки рисунка","Remove drawing bindings first")
	return ""

func whole_erase_reason() -> String:
	var error: String = erase_reason()
	if not error.is_empty():return error
	var art = host.pen.style_owner()
	error = EraseOps.blocker(art, erase_target())
	if not error.is_empty():return error
	for node in scene.find_children("*","Node2D",true,false):
		if node is Art and (node.slide_guide==art or node.patch_mask==art or art in node.patch_masks or node.surface_target==art or art in node.seam_guides):
			return L10n.pair("Рисунок служит опорой","Another drawing uses this guide")
	return ""

func erase_path():
	if primitive_drag or not guard("erase_path"):return
	status.text = whole_erase_reason()
	if status.text != "":return
	var art=host.pen.style_owner()
	var shape=erase_target()
	# Keep the drawing layer, including when its last contour is erased.
	var next=art.document.duplicate()
	next.shapes=art.document.shapes.duplicate()
	next.shapes.erase(shape)
	var h=host.get_undo_redo()
	h.create_action(L10n.pair("Удалить контур","Erase path"),UndoRedo.MERGE_DISABLE,art)
	h.add_do_property(art,"document",next)
	h.add_undo_property(art,"document",art.document)
	h.commit_action()
	host.pen.path_id=""
	host.pen.style_sync()
	host.redraw_atelier()

# A first drawing and its implicit Figure must undo and redo together.
# The same insertion path owns a finished stroke and a closed primitive.
func _insert_drawing(art: Art, title: String):
	if not primitive_parent_required and primitive_scene.get_child_count()==0:
		implicit_parent=true
	primitive_parent = insert_new(primitive_parent, art, title)
	primitive_parent_required=is_instance_valid(primitive_parent)
	host.focus(art)

func _select_created_path(art:Art,shape,explicit:bool,remember=false):
	# A fresh independent layer is selected as a layer, so its single
	# contour may be skinned/warped as a whole. Appending a path explicitly
	# selects the newly created contour within the existing layer.
	if not explicit:host.picking.clear_path_targets()
	host.pen.path_owner=art
	host.pen.path_id=shape.svg_id if explicit or remember else ""
	if explicit:host.picking.select_path_targets([{"art":art,"id":shape.svg_id}])

func create_primitive(mode: String, rect: Rect2):
	if not guard(mode) or not is_instance_valid(primitive_scene) or primitive_scene != EditorInterface.get_edited_scene_root():
		return
	var problem=primitive_target_reason()
	if problem!="":
		status.text=problem
		return
	var space = primitive_target if primitive_append else (primitive_parent if is_instance_valid(primitive_parent) else primitive_scene)
	if not space is Node2D or not space.is_inside_tree() or protected(space):
		return
	var xf: Transform2D = host.canvas_for(space)
	if absf(xf.determinant()) < 0.000001:
		status.text = L10n.t("Нулевой масштаб группы.")
		return

	var shape := Contour.primitive(rect, xf.affine_inverse(), mode == "ellipse", primitive_target.document if primitive_append else {})
	# The first primitive uses the visible fields. Further drags use the
	# brush defaults because the fields now belong to the selected drawing.
	var pen = host.pen
	pen.apply_creation_style(shape,primitive_drawn)
	shape.line_style=pen.new_stroke_style(true)
	var art:Art
	if primitive_append:
		art=primitive_target
		var error=preload("topology.gd").new().commit(host,art,shape,L10n.pair("Добавить векторный контур","Append vector path"))
		if error!="":
			status.text=error
			return
	else:
		art = host.item("Rectangle" if mode == "rectangle" else "Ellipse", null, true)
		art.document = Contour.replace({}, shape)
		_insert_drawing(art, L10n.t("Создать векторную фигуру"))
	primitive_drawn = true
	_select_created_path(art,shape,primitive_append)
	pen.style_sync()
	status.text = L10n.pair("Фигура создана. Протяните следующую, Esc — завершить.", "Shape created. Drag another, Esc to finish.")

func ordinary(n):
	if not is_instance_valid(n) or not n is Art or n.get_child_count()>0:return false
	var p=n
	while p:
		if p is CanvasLayer or p is SubViewport:return false
		if p is CanvasItem:
			if p.y_sort_enabled or p.show_behind_parent or p.top_level or p.clip_children!=CanvasItem.CLIP_CHILDREN_DISABLED:return false
		if p==scene:return true
		p=p.get_parent()
	return false

# The prototype only promises sorting in a plain Atelier canvas. Native
# drawables, mixed CanvasLayers and instanced/custom nodes may render in
# the same band; conservatively refuse instead of moving past them.
func scope_problem():
	if not is_instance_valid(scene):return L10n.t("Нет открытой сцены.")
	var all=[scene]+scene.find_children("*","",true,false)
	for n in all:
		if SceneLink.root(n,scene):return L10n.t("В сцене есть связанные экземпляры: художественный порядок правьте внутри исходной сцены.")
		if n is CanvasLayer or n is SubViewport:
			return L10n.t("Смешанные CanvasLayer/SubViewport: порядок этой сцены не перенастраивается.")
		if not n is CanvasItem:continue
		if n.y_sort_enabled or n.show_behind_parent or n.top_level or n.clip_children!=CanvasItem.CLIP_CHILDREN_DISABLED:
			return L10n.t("Особый порядок, Y Sort или маска Godot: перестановка недоступна.")
		var script=n.get_script()
		if script==Art or is_image(n):continue
		if script==Layer:continue
		if script==null and n.get_class() in ["Node2D","Bone2D","Skeleton2D"]:continue
		return L10n.t("В сцене есть чужой объект рисования Godot («%s»). Его порядок может измениться; Z не трогаем.")%str(n.name)
	return ""

func plan_matches(expected,changed):
	var preview=order.duplicate()
	preview.sort_custom(func(a,b):return above(a,b,changed))
	return preview==expected

func descendants(n):
	return order.filter(func(a):return a==n or n.is_ancestor_of(a))

func group_plan(n,direction):
	var problem=scope_problem()
	if not problem.is_empty():return {"why":problem}
	if protected(n,true) or not n.z_as_relative:return {"why":L10n.t("Группа защищена или находится в особом порядке.")}
	var block=descendants(n)
	if block.is_empty():return {"why":L10n.t("В группе пока нет рисунков.")}
	var first=order.find(block[0])
	var last=order.find(block[-1])
	if last-first+1!=block.size():return {"why":L10n.t("Группа перемежается с другими рисунками по Z.")}
	var index=first-1 if direction<0 else last+1
	if index<0 or index>=order.size():return {"why":L10n.t("Группа уже на границе.")}
	var adjacent=order[index]
	while is_instance_valid(adjacent) and adjacent.get_parent()!=n.get_parent():
		adjacent=adjacent.get_parent()
	if not is_instance_valid(adjacent) or adjacent==n or not (adjacent is Art or is_folder(adjacent)):return {"why":L10n.t("Сосед не в той же папке. Родителей не меняем.")}
	if protected(adjacent,true) or not adjacent.z_as_relative:return {"why":L10n.t("Соседняя ветка защищена / скрыта.")}
	var other=descendants(adjacent)
	if other.is_empty():return {"why":L10n.t("Соседняя группа пуста.")}
	var start=order.find(other[0])
	var finish=order.find(other[-1])
	if finish-start+1!=other.size() or (direction<0 and finish!=first-1) or (direction>0 and start!=last+1):
		return {"why":L10n.t("Группы перемежаются по Z. Не меняем чужой порядок.")}
	for a in block+other:
		if not ordinary(a) or protected(a) or not a.z_as_relative:return {"why":L10n.t("В ветке есть нестандартный / защищённый рисунок.")}
	var wanted=order.duplicate()
	var lo=mini(first,start)
	var arranged=block+other if direction<0 else other+block
	for i in arranged.size():wanted[lo+i]=arranged[i]
	# Try moving one branch as a whole; preserve every leaf z and parent.
	var delta=depth(other[0],{})-depth(block[-1],{})+1 if direction<0 else depth(other[-1],{})-depth(block[0],{})-1
	var candidates=[{n:n.z_index+delta},{adjacent:adjacent.z_index-delta},{n:adjacent.z_index,adjacent:n.z_index}]
	for changes in candidates:
		var safe=true
		for branch in changes:
			var shift=int(changes[branch])-branch.z_index
			if changes[branch]<RenderingServer.CANVAS_ITEM_Z_MIN or changes[branch]>RenderingServer.CANVAS_ITEM_Z_MAX:safe=false
			for a in descendants(branch):
				if depth(a,changes)!=depth(a,{})+shift:safe=false
		if safe and plan_matches(wanted,changes):return {"changes":changes}
	# A run of equally stacked flat sibling branches may have no spare Z
	# between the two middle groups. Renumber this tie-only band, keeping
	# the exact order of every non-swapped branch.
	var tie=depth(block[0],{})
	var hi=lo+arranged.size()-1
	if arranged.all(func(a):return depth(a,{})==tie):
		while lo>0 and depth(order[lo-1],{})==tie:lo-=1
		while hi+1<order.size() and depth(order[hi+1],{})==tie:hi+=1
		var branches=[]
		for i in range(lo,hi+1):
			var branch=wanted[i]
			while is_instance_valid(branch) and branch.get_parent()!=n.get_parent():branch=branch.get_parent()
			if not is_instance_valid(branch) or not (branch is Art or is_folder(branch)) or protected(branch,true) or not branch.z_as_relative:
				return {"why":L10n.t("В том же Z есть другая или защищённая ветка.")}
			if not branches.has(branch):branches.append(branch)
		for branch in branches:
			if not descendants(branch).all(func(a):return depth(a,{})==tie and ordinary(a) and not protected(a) and a.z_as_relative):
				return {"why":L10n.t("Другие ветки перемежаются по Z.")}
		for offset in branches.size():
			var changes={}
			for j in branches.size():
				var branch=branches[j]
				var z=branch.z_index+offset-j
				if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:break
				changes[branch]=z
			if changes.size()==branches.size() and plan_matches(wanted,changes):return {"changes":changes}
	return {"why":L10n.t("Нет безопасного Z для перестановки этих групп без изменения других рисунков.")}

func stack_plan(n,direction):
	if not is_instance_valid(n):return {"why":L10n.t("Выберите один рисунок или группу.")}
	if is_folder(n):return group_plan(n,direction)
	if not n is Art:return {"why":L10n.t("Выберите один рисунок или группу.")}
	var problem=scope_problem()
	if not problem.is_empty():return {"why":problem}
	if not ordinary(n) or not host.picking.allowed(n) or not n.z_as_relative:
		return {"why":L10n.t("Только простые видимые рисунки без Y Sort, отдельного CanvasLayer или маски Godot.")}
	var i=order.find(n)
	if i<0 or i+direction<0 or i+direction>=order.size():return {"why":L10n.t("Рисунок уже на границе видимого порядка.")}
	var adjacent=order[i+direction]
	if adjacent.get_parent()!=n.get_parent() or not ordinary(adjacent) or not host.picking.allowed(adjacent) or not adjacent.z_as_relative:
		return {"why":L10n.t("Сосед не в той же папке или использует особый порядок. Родителя не переносим.")}
	var wanted=order.duplicate()
	wanted[i]=adjacent
	wanted[i+direction]=n
	if n.z_index!=adjacent.z_index:
		var swap={n:adjacent.z_index,adjacent:n.z_index}
		if plan_matches(wanted,swap):return {"changes":swap}
		return {"why":L10n.t("Обмен изменил бы порядок других рисунков.")}
	var depth0=depth(n,{})
	var lo=mini(i,i+direction)
	var hi=maxi(i,i+direction)
	while lo>0 and depth(order[lo-1],{})==depth0:lo-=1
	while hi+1<order.size() and depth(order[hi+1],{})==depth0:hi+=1
	for j in range(lo,hi+1):
		var part=order[j]
		if part.get_parent()!=n.get_parent() or not ordinary(part) or not host.picking.allowed(part) or not part.z_as_relative:
			return {"why":L10n.t("На том же Z есть рисунки в другой ветке. Не меняем их порядок скрыто.")}
	for offset in range(hi-lo+1):
		var change={}
		for j in range(lo,hi+1):
			var z=n.z_index+offset+lo-j
			if z<RenderingServer.CANVAS_ITEM_Z_MIN or z>RenderingServer.CANVAS_ITEM_Z_MAX:break
			change[wanted[j]]=z
		if change.size()==hi-lo+1 and plan_matches(wanted,change):return {"changes":change}
	return {"why":L10n.pair("Нет свободного Z между соседями. ПКМ → На передний или задний план.","No free Z between neighbors. Right-click → Bring to front or Send to back.")}

func shift_layer(direction):
	var sel=EditorInterface.get_selection().get_selected_nodes()
	var lock=pose_lock_reason()
	if not lock.is_empty():
		status.text=lock
		return
	var plan=stack_plan(sel[0] if sel.size()==1 else null,direction)
	if not plan.has("changes"):
		status.text=plan.get("why",L10n.t("Нельзя изменить порядок."))
		return
	apply_order(plan)

func apply_order(plan):
	var active_groups=[]
	for n in plan.changes:
		for folder in DrawOrderGroup.affected_groups(n):
			if folder not in active_groups:active_groups.append(folder)
	if active_groups.size()>1:
		status.text=L10n.pair("Переставляйте активные группы по одной.","Reorder active draw-order groups one at a time.")
		return
	var updated={}
	if active_groups.size()==1:
		updated=DrawOrderGroup.track_order(active_groups[0],plan.changes)
		if updated.is_empty():
			status.text=L10n.pair("Прежний Z изменён извне. Сначала восстановите его.","Saved Z changed externally. Restore it first.")
			return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Художественный порядок Atelier"),UndoRedo.MERGE_DISABLE,scene)
	for n in plan.changes:
		if n.z_index==plan.changes[n]:continue
		h.add_do_property(n,"z_index",plan.changes[n])
		h.add_undo_property(n,"z_index",n.z_index)
	if not updated.is_empty():
		var f=active_groups[0]
		h.add_do_method(f,"set_meta",DrawOrderGroup.KEY,updated)
		h.add_undo_method(f,"set_meta",DrawOrderGroup.KEY,f.get_meta(DrawOrderGroup.KEY))
	h.commit_action()
	status.text=L10n.t("Порядок изменён. Родители, кости и контуры остались прежними.")
	schedule()
