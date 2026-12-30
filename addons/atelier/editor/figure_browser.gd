@tool
extends VBoxContainer
const L=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const META=&"_atelier_parameter_layout"

var desk
var host
var root
var browser=Tree.new()
var figures=OptionButton.new()
var search=LineEdit.new()
var title=LineEdit.new()
var move=OptionButton.new()
var fold=Button.new()
var panel=VBoxContainer.new()
var details=Label.new()
var commands=HFlowContainer.new()
var marks=preload("parameter_slider.gd").new()
var state=Label.new()
var current=""
var signature=""
var entries={}
var ui={}
var top=[]
var building=false
var requested=""
var related=[]
var folders=[]
var selected_folder=""

func setup(d):
	desk=d
	host=d.host
	state.clip_text=true
	state.modulate=d.MINT
	d.box.add_child(state)
	d.box.move_child(state,d.info.get_index())
	fold.toggle_mode=true
	fold.clip_text=true
	fold.text=L.pair("Параметры и папки","Parameters and folders")
	fold.toggled.connect(func(on):
		panel.visible=on
		d.schedule())
	figures.fit_to_longest_item=false
	figures.clip_text=true
	figures.item_selected.connect(select_figure)
	add_child(figures)
	add_child(fold)
	add_child(panel)
	panel.hide()
	search.placeholder_text=L.pair("Имя, рисунок, клип…","Name, artwork, clip…")
	search.clear_button_enabled=true
	search.text_changed.connect(func(_s):d.schedule())
	panel.add_child(search)
	browser.hide_root=true
	browser.custom_minimum_size.y=175*d.scale
	browser.item_selected.connect(choose)
	browser.item_collapsed.connect(collapse)
	panel.add_child(browser)
	var row=HBoxContainer.new()
	panel.add_child(row)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.placeholder_text=L.pair("Название","Name")
	row.add_child(title)
	d.button(row,"+",L.pair("Создать папку с этим именем","Create folder with this name"),create_folder).icon=host.workspace.icon("Folder")
	d.button(row,"✓",L.pair("Переименовать выбранное","Rename selected"),rename_entry)
	title.text_submitted.connect(func(_s):rename_entry())
	row=HBoxContainer.new()
	panel.add_child(row)
	move.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	move.clip_text=true
	move.tooltip_text=L.pair("Перенести в папку","Move to folder")
	move.item_selected.connect(move_to)
	row.add_child(move)
	for dir in [-1,1]:
		d.button(row,"↑" if dir<0 else "↓",L.pair("Изменить порядок","Reorder"),shift.bind(dir))
	details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(details)
	marks.editable=false
	marks.focus_mode=Control.FOCUS_NONE
	panel.add_child(marks)
	panel.add_child(commands)
	host.get_undo_redo().history_changed.connect(d.schedule)

func select_figure(index:int):
	var target=figures.get_item_metadata(index)
	if locked() or not is_instance_valid(target) or not target.is_inside_tree():
		refresh_figures(desk.shared_current_figure())
		return
	host.picking.select_nodes([target])
	desk.schedule()

func refresh_figures(selected):
	var scene=EditorInterface.get_edited_scene_root()
	var roots:Array=[]
	if is_instance_valid(scene):
		roots.append(scene)
		roots.append_array(scene.find_children("*","Node2D",true,false))
		roots=roots.filter(func(node):return node.has_meta("atelier_group") and (node==scene or node.owner==scene))
	var labels=[]
	for figure in roots:
		labels.append(str(scene.get_path_to(figure)) if figure!=scene else str(figure.name))
	var signature=[roots,labels]
	if figures.get_meta("figure_rows",[])!=signature:
		figures.set_meta("figure_rows",signature)
		figures.clear()
		figures.add_item(L.pair("Выберите Figure","Choose a Figure"))
		figures.set_item_disabled(0,true)
		for index in roots.size():
			figures.add_item(labels[index])
			figures.set_item_metadata(index+1,roots[index])
	figures.select(roots.find(selected)+1)
	figures.visible=roots.size()>1 or (not roots.is_empty() and selected==null)
	figures.disabled=roots.is_empty() or locked()

func locked():
	return host.group_keys.active or host.workspace.key_held() or host.keys.editing() or host.edit_screen.motion_visible() or not desk.shared_drag.is_empty() or not desk.pairs.drag.is_empty()

func writable():
	return is_instance_valid(root) and root==desk.shared_current_figure() and not locked() and not host.workspace.layers.protected(root)

func data():
	return root.get_meta(META,{}) if is_instance_valid(root) else {}

func edit_layout():
	var layout=data().duplicate(true)
	if not layout.has("folders"):layout={"folders":{},"parent":{},"folded":[]}
	layout.order=top.duplicate()
	return layout

func commit(layout):
	if not writable():return
	var h=host.get_undo_redo()
	h.create_action(L.pair("Папки параметров","Parameter folders"),UndoRedo.MERGE_DISABLE,root)
	h.add_do_method(root,"set_meta",META,layout)
	h.add_undo_method(root,"set_meta",META,root.get_meta(META) if root.has_meta(META) else null)
	h.add_do_method(desk,"schedule")
	h.add_undo_method(desk,"schedule")
	h.commit_action()

func create_folder():
	if not writable() or title.text.strip_edges()=="":return
	var layout=edit_layout()
	var id="folder:"+Resource.generate_scene_unique_id()
	layout.folders[id]=title.text.strip_edges()
	layout.order.append(id)
	selected_folder=id
	current=""
	title.clear()
	commit(layout)

func rename_entry():
	var text=title.text.strip_edges()
	if not writable() or text=="":return
	var layout=edit_layout()
	if layout.folders.has(selected_folder):
		layout.folders[selected_folder]=text
		commit(layout)
	elif entries.has(current):
		var n=entries[current]
		if n is Param.Shared and desk.shared_ok(n):
			host.change(n,"parameter_title",n.parameter_title,text,L.pair("Имя параметра","Parameter name"))
			desk.schedule()
	title.clear()

func move_to(index):
	if not writable() or not entries.has(current) or index<0 or index>=folders.size():return
	var layout=edit_layout()
	var folder=folders[index]
	layout.parent[current]=folder
	layout.folded.erase(folder)
	layout.order.erase(current)
	layout.order.append(current)
	commit(layout)

func shift(dir):
	if not writable():return
	var id=selected_folder if selected_folder!="" else current
	if not top.has(id):return
	var layout=edit_layout()
	var siblings=top.filter(func(key):return layout.parent.get(key,"")==layout.parent.get(id,""))
	var pos=siblings.find(id)+dir
	if pos<0 or pos>=siblings.size():return
	var target=top.find(siblings[pos])
	layout.order.erase(id)
	layout.order.insert(target,id)
	commit(layout)

func collapse(item):
	if building or not writable():return
	var id=item.get_metadata(0)
	if not data().get("folders",{}).has(id):return
	var layout=edit_layout()
	if item.collapsed:layout.folded.append(id)
	else:layout.folded.erase(id)
	commit(layout)

func line(parent,caption,id="",color=Color.WHITE):
	var item=browser.create_item(parent)
	item.set_text(0,caption)
	item.set_tooltip_text(0,caption)
	item.set_custom_color(0,color)
	item.set_metadata(0,id)
	item.set_selectable(0,id is Node or id!="")
	return item

func inspect_source(n):
	if not is_instance_valid(n):return
	var figure=Param.source_figure(n)
	if figure!=desk.shared_current_figure():return
	current=str(n.get_meta(Param.ID))
	selected_folder=""
	requested=current
	search.clear()
	fold.button_pressed=true
	desk.dock.make_visible()
	desk.schedule()

func choose():
	if building or not browser.get_selected():return
	var id=browser.get_selected().get_metadata(0)
	if id is Node:
		if not locked() and is_instance_valid(id) and id.is_inside_tree():
			if id is Bone2D:host.rig.inspect_bone(id)
			else:
				host.focus(id)
				host.workspace.layers.show()
				host.workspace.layers.reveal(id)
		return
	if id.begins_with("clip:"):
		open_clip(id.trim_prefix("clip:"))
		return
	selected_folder=id if data().get("folders",{}).has(id) else ""
	current=id if entries.has(id) else ""
	title.clear()
	desk.schedule()

func open_clip(name):
	if host.group_keys.active or host.keys.editing() or host.workspace.key_held():return
	var c=host.clips
	host.workspace.run("clips")
	if not c.is_visible_in_tree():return
	c.sync()
	for i in c.list.item_count:
		if c.list.get_item_text(i)==name:
			c.list.select(i)
			c.list.item_selected.emit(i)
			return

func driver_caption(node):
	var preview=host.motors.preview
	if is_instance_valid(preview) and preview.shared_motor_nodes.has(node):
		var key=preview.shared_motor_nodes[node].key
		if preview.motor_values.has(key):
			return L.pair("Мотор · ","Motor · ")+str(preview.active_motors.get(key,{}).get("label",node.parameter_title))
	var clips=host.clips
	if clips.parameter_preview.has(node):
		return L.pair("Просмотр XY","XY preview")
	var driver=clips.game.behavior_panel.preview_driver
	if not is_instance_valid(driver):driver=clips.motor
	if is_instance_valid(driver) and driver.is_inside_tree() and driver.get_parent().is_ancestor_of(node):
		var owner=driver.parameter_owner(str(node.get_meta(Param.ID,"")))
		match owner.get_slice(":",0):
			"clip":return L.pair("Клип · ","Clip · ")+owner.substr(owner.find(":")+1)
			"behavior":return L.pair("Поведение · ","Behavior · ")+owner.substr(owner.find(":")+1)
			"action":return L.pair("Действие · ","Action · ")+owner.substr(owner.find(":")+1)
			"motor":return L.pair("Мотор","Motor")
	if host.group_keys.active and host.group_keys.bone==node:
		return L.pair("Правка ключевой формы","Keyform editing")
	return L.pair("Вручную","Manual")

func update_state():
	var editing=host.group_keys.active or host.workspace.key_held() or host.keys.editing()
	state.text=L.pair("Правка ключа","Edit key") if editing else (L.pair("Просмотр клипа","Clip preview")+" · "+host.clips.selected if host.edit_screen.motion_visible() else L.pair("Основа","Base"))
	state.tooltip_text=state.text

func refresh():
	update_state()
	var next=desk.shared_current_figure()
	refresh_figures(next)
	if next!=root or (not is_instance_valid(root) and related):
		root=next
		signature=""
		current=requested
		selected_folder=""
		title.clear()
		search.clear()
		related=[]
	if not is_instance_valid(root):
		fold.disabled=true
		panel.hide()
		return
	fold.disabled=false
	panel.visible=fold.button_pressed
	var selected=EditorInterface.get_selection().get_selected_nodes()
	var links=host.workspace.layers.relations
	var filtered=desk.scope.button_pressed
	var query=search.text.strip_edges().to_lower() if panel.visible else ""
	var layout=data()
	var users={}
	var visible_ids={}
	var names={}
	entries={}
	var sources=Param.source_map(root)
	for id in sources:
		var n=sources[id]
		if not n is Param.Shared:continue
		entries[id]=n
		users[id]=desk.shared_targets(n,true)
		var folder=layout.get("parent",{}).get(id,"")
		var text=[n.parameter_title,layout.get("folders",{}).get(folder,""),id]
		for pair in desk.pairs.items.values():
			if n in pair.axes:text.append(pair.title)
		for a in users[id]:text.append(str(a.name))
		text.append_array(links.clips.get(n,[]))
		var matched=users[id].any(func(a):return selected.any(func(s):return a==s or s.is_ancestor_of(a))) or n in selected
		if (not filtered or matched) and (query=="" or " ".join(text).to_lower().contains(query)):visible_ids[id]=true
		names[id]=n.parameter_title
		if desk.shared_widgets.has(n):
			var button=desk.shared_widgets[n][0]
			button.get_parent().visible=visible_ids.has(id)
			button.modulate=desk.MINT if matched or id==current else Color.WHITE
	var count=0
	for pair in desk.pairs.items:
		var w=desk.pairs.widgets.get(pair)
		if not w:continue
		var shown=desk.pairs.items[pair].axes.any(func(n):return visible_ids.has(str(n.get_meta(Param.ID))))
		if shown:count+=1
		w.pin.get_parent().visible=shown
		w.pad.get_parent().visible=shown
	desk.pairs.box.visible=count>0
	if not panel.visible:
		if related:
			related=[]
			host.workspace.layers.schedule()
		return
	if current!="" and not visible_ids.has(current):
		current=""
	var focused=users.get(current,[])
	if selected.size()==1 and selected[0] is Bone2D:
		focused=host.workspace.layers.order.filter(func(a):return links.links.get(a,{}).has(selected[0]))
	if related!=focused:
		related=focused
		host.workspace.layers.schedule()
	var sig=str([root,layout,names,users,links.clips,selected,visible_ids,current,selected_folder,locked(),host.workspace.layers.order])
	if sig!=signature or requested!="":
		signature=sig
		rebuild(layout,users,visible_ids,links)
		if requested!="":
			var scroll=get_parent().get_parent()
			if scroll is ScrollContainer:scroll.set_deferred("scroll_vertical",0)
		requested=""
	marks.visible=entries.has(current)
	if entries.has(current):
		var n=entries[current]
		marks.configure(n)
		marks.set_marks(desk.shared_marks(n),n.domain[1])
		marks.set_value_no_signal(n.value)
		marks.tooltip_text=desk.scale_tip(n)
		var pair_name=""
		for pair in desk.pairs.items.values():
			if n in pair.axes:pair_name=" · "+pair.title+" XY"
		details.text=n.parameter_title+" · 1D"+pair_name+"\nMin / "+L.pair("Нейтраль","Neutral")+" / Max   %s / %s / %s"%n.domain+"\n"+L.pair("Сейчас ","Now ")+n.caption()+"   ◆ "+str(marks.marks)
		details.text+="\n"+driver_caption(n)
	else:details.text=layout.get("folders",{}).get(selected_folder,"")

func rebuild(layout,users,visible_ids,links):
	building=true
	browser.clear()
	ui.clear()
	var base=browser.create_item()
	var artwork=line(base,L.pair("Рисунки","Artwork"),"",desk.MINT)
	for a in host.workspace.layers.order:
		if is_instance_valid(a) and a.figure==root and (not current or a in related):line(artwork,str(a.name),a)
	artwork.collapsed=true
	var rig=line(base,"Rig","",desk.MINT)
	for bone in root.find_children("*","Bone2D",true,false):
		if Param.source_figure(bone)!=root:continue
		var branch=line(rig,str(bone.name),bone)
		for a in host.workspace.layers.order:
			if is_instance_valid(a) and links.links.get(a,{}).has(bone):line(branch,str(a.name),a)
		for name in links.clips.get(bone,[]):line(branch,"▶ "+name,"clip:"+name)
		branch.collapsed=true
	rig.collapsed=true
	var section=line(base,L.pair("Параметры","Parameters"),"",desk.MINT)
	var names=layout.get("folders",{})
	top=[]
	for id in layout.get("order",[])+entries.keys()+names.keys():
		if (entries.has(id) or names.has(id)) and not top.has(id):top.append(id)
	folders=[""]
	move.clear()
	move.add_item(L.pair("Без папки","No folder"))
	for id in top:
		if names.has(id):
			folders.append(id)
			move.add_item(names[id])
	move.disabled=not entries.has(current) or not writable()
	move.select(maxi(0,folders.find(layout.get("parent",{}).get(current,""))))
	for id in top:
		if names.has(id):
			var folder=line(section,names[id],id)
			folder.set_icon(0,host.workspace.icon("Folder"))
			ui[id]=folder
			for key in top:
				if layout.get("parent",{}).get(key,"")==id and visible_ids.has(key):parameter_row(folder,key,users,links)
			folder.collapsed=id in layout.folded and search.text=="" and layout.parent.get(requested,"")!=id
		elif visible_ids.has(id) and not names.has(layout.get("parent",{}).get(id,"")):parameter_row(section,id,users,links)
	var clips=line(base,L.pair("Клипы","Clips"),"",desk.MINT)
	var motor=desk.xy_controller(root)
	if motor:
		for name in motor.clips:
			if not entries.has(current) or name in links.clips.get(entries[current],[]):line(clips,name,"clip:"+name)
	var picked=ui.get(selected_folder if selected_folder!="" else current)
	if picked:
		picked.select(0)
		if picked.is_visible_in_tree():browser.scroll_to_item(picked)
	for child in commands.get_children():
		commands.remove_child(child)
		child.queue_free()
	if entries.has(current):
		var n=entries[current]
		var edit=desk.button(commands,L.pair("Ключи","Keys"),desk.scale_tip(n),desk.shared_edit.bind(n))
		edit.disabled=not desk.shared_ok(n,true)
		var pick=desk.button(commands,L.pair("Рисунки","Artwork"),str(users[current].size()),desk.shared_command.bind(2,n))
		pick.disabled=locked() or not users[current] or not desk.shared_ok(n)
		var filter=desk.button(commands,"",L.pair("Искать в слоях","Search in Layers"),filter_layers.bind(n))
		filter.icon=host.workspace.icon("Search")
		filter.disabled=not host.edit_screen.active
		var animate=desk.button(commands,L.pair("Клип","Clip"),"",desk.shared_command.bind(3,n))
		animate.disabled=not desk.shared_ok(n,true)
		var pin=desk.button(commands,"",L.pair("Закрепить / снять","Pin / unpin"),desk.toggle_pin.bind(n))
		pin.icon=host.workspace.icon("Pin")
	building=false

func filter_layers(n):
	if not is_instance_valid(n):return
	var layers=host.workspace.layers
	layers.show()
	layers.layer_filter.text=n.parameter_title
	layers.apply_filter()

func parameter_row(parent,id,users,links):
	var n=entries[id]
	var selected=EditorInterface.get_selection().get_selected_nodes()
	var linked=users[id].any(func(a):return selected.any(func(s):return a==s or s.is_ancestor_of(a)))
	var item=line(parent,n.parameter_title+"  ("+str(users[id].size())+")",id,desk.MINT if linked else Color.WHITE)
	ui[id]=item
	for a in users[id]:line(item,str(a.name),a)
	for name in links.clips.get(n,[]):line(item,"▶ "+name,"clip:"+name)
	item.collapsed=id!=current
