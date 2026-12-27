@tool
extends RefCounted

const L=preload("localization.gd")
const Preset=preload("../runtime/soft_preset.gd")
const KEY=&"_atelier_soft_presets"
const MENU=100
var dialog=AcceptDialog.new()
var name_box=LineEdit.new()
var save=Button.new()
var list=OptionButton.new()
var copy=Button.new()
var link=Button.new()
var detach=Button.new()
var update=Button.new()
var users=Label.new()
var settings=Label.new()
var message=Label.new()
var target
var path_id=""
var library=[]

func setup(ui,button):
	var popup=button.get_popup()
	popup.add_separator()
	popup.add_item(L.pair("Материалы фигуры…","Figure materials…"),MENU)
	button.add_child(dialog)
	dialog.title=L.pair("Мягкий контур · материалы фигуры","Soft path · Figure materials")
	dialog.exclusive=true
	dialog.wrap_controls=false
	dialog.ok_button_text=L.pair("Готово","Done")
	var box=VBoxContainer.new()
	box.size=Vector2(550,250)*EditorInterface.get_editor_scale()
	box.add_theme_constant_override("separation",10)
	dialog.add_child(box)
	var row=HBoxContainer.new()
	box.add_child(row)
	name_box.placeholder_text=L.pair("Имя материала","Material name")
	name_box.max_length=60
	name_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(name_box)
	save.text=L.pair("Сохранить текущий","Save current")
	row.add_child(save)
	save.pressed.connect(save_current.bind(ui))
	list.fit_to_longest_item=false
	box.add_child(list)
	list.item_selected.connect(func(_i):describe(ui))
	box.add_child(settings)
	row=HFlowContainer.new()
	box.add_child(row)
	copy.text=L.pair("Копия","Apply copy")
	link.text=L.pair("Связать","Link")
	detach.text=L.pair("Отвязать","Detach")
	update.text=L.pair("Заменить текущим","Replace with current")
	copy.tooltip_text=L.pair("Независимые значения на этом контуре.","Independent values on this path.")
	link.tooltip_text=L.pair("Сохранить связь с общим материалом.","Keep a link to this shared material.")
	update.tooltip_text=L.pair("Обновить материал и все связанные с ним контуры одной командой.","Update the preset and every linked path in one undoable step.")
	for control in [copy,link,detach,update]:row.add_child(control)
	copy.pressed.connect(assign.bind(ui,"copy"))
	link.pressed.connect(assign.bind(ui,"link"))
	detach.pressed.connect(assign.bind(ui,"detach"))
	update.pressed.connect(replace.bind(ui))
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=72
	box.add_child(scroll)
	users.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	users.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(users)
	message.custom_minimum_size.x=495*EditorInterface.get_editor_scale()
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(message)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:target=null)

func current():
	return target.soft_settings.get(path_id,{})

func valid(ui):
	return is_instance_valid(target) and ui.writable() and ui.art==target and ui.shape.svg_id==path_id and not ui.soft.active.disabled and is_instance_valid(target.figure)

func open(ui):
	if not ui.writable() or ui.soft.active.disabled:return
	target=ui.art
	path_id=ui.shape.svg_id
	name_box.clear()
	var preset=current().get("preset")
	refresh(ui,preset.id if preset else "")
	dialog.popup_centered(Vector2i(Vector2(580,335)*EditorInterface.get_editor_scale()))

func refresh(ui,id):
	if not valid(ui):return
	library=target.figure.get_meta(KEY,[])
	list.clear()
	for i in library.size():
		var entry=library[i]
		list.add_item(entry.title)
		if entry.id==id:list.select(i)
	describe(ui)

func choice():
	return library[list.selected] if list.selected>=0 and list.selected<library.size() else null

func paths(preset):
	var result=[]
	for n in target.figure.find_children("*","Node2D",true,false):
		if not n.has_method("body_for") or n.figure!=target.figure:continue
		for shape in n.document.get("shapes",[]):
			var linked=n.soft_settings.get(shape.svg_id,{}).get("preset")
			if linked and linked.id==preset.id:result.append([n,shape])
	return result

func describe(ui):
	if not valid(ui):return
	var entry=choice()
	var attached=current().get("preset")
	for c in [list,link,copy,update]:c.disabled=entry==null
	detach.disabled=not attached
	message.text=L.pair("Температура, жёсткие участки и крепления остаются у каждого контура.","Temperature, rigid spans and pins stay local to each path.")
	if attached:message.text=L.pair("Связано с «","Linked to “")+attached.title+L.pair("». Чтобы править отдельно, отвяжите контур.","”. Detach to edit this path independently.")
	if not entry:
		settings.text=""
		users.text=L.pair("У фигуры пока нет материалов.","No materials saved on this Figure yet.")
		return
	var cfg=entry.settings
	settings.text=L.pair("Упругость %.1f%%   Затухание %.1f   Тяжесть %.1f   Площадь %.1f%%","Elastic %.1f%%   Damping %.1f   Gravity %.1f   Area %.1f%%")%[100*cfg.elastic,cfg.damping,cfg.gravity,100*cfg.area]
	var names=PackedStringArray()
	for pair in paths(entry):
		var s=pair[1]
		names.append(str(target.figure.get_path_to(pair[0]))+" / "+(s.contour_name if s.contour_name!="" else s.svg_id))
	users.text=L.pair("Связанные контуры · ","Linked paths · ")+str(names.size())+"\n"+"\n".join(names)

func material(ui,title,id):
	var asset=Preset.new()
	asset.id=id
	asset.title=title
	asset.resource_name=title
	asset.settings={"elastic":ui.soft.elastic.value*0.01,"damping":ui.soft.damping.value,"gravity":ui.soft.gravity.value,"area":ui.soft.area.value*0.01}
	return asset

func save_current(ui):
	if not valid(ui):return
	var title=name_box.text.strip_edges()
	if not title or library.any(func(p):return p.title.nocasecmp_to(title)==0):
		message.text=L.pair("Введите свободное имя материала.","Choose an unused material name.")
		return
	var asset=material(ui,title,Resource.generate_scene_unique_id())
	store(ui,asset,library+[asset],{})
	name_box.clear()

# Keep a resolved copy for older readers. Replacing a shared material
# replaces every linked settings record and the resource in one transaction.
func replace(ui):
	if not valid(ui) or not choice():return
	var old=choice()
	var asset=material(ui,old.title,old.id)
	if asset.settings==old.settings:return
	var next=library.duplicate()
	next[list.selected]=asset
	var changed={}
	for pair in paths(old):
		var n=pair[0]
		if ui.host.workspace.layers.protected(n) or n.owner!=EditorInterface.get_edited_scene_root():
			message.text=L.pair("Один из связанных контуров заблокирован. Изменений нет.","A linked path is locked. No changes were made.")
			return
		if not changed.has(n):changed[n]=n.soft_settings.duplicate(true)
		var data=changed[n][pair[1].svg_id]
		data.merge(asset.settings,true)
		data.preset=asset
	store(ui,asset,next,changed)

func store(ui,asset,next,changed):
	var figure=target.figure
	var history=ui.host.get_undo_redo()
	history.create_action(L.pair("Материалы фигуры","Figure materials"),UndoRedo.MERGE_DISABLE,figure)
	history.add_do_method(figure,"set_meta",KEY,next)
	history.add_undo_method(figure,"set_meta",KEY,library if figure.has_meta(KEY) else null)
	for art in changed:
		history.add_do_property(art,"soft_settings",changed[art])
		history.add_undo_property(art,"soft_settings",art.soft_settings)
	history.commit_action()
	ui.soft.refresh(ui)
	refresh(ui,asset.id)

func assign(ui,action):
	if not valid(ui):return
	var data=target.soft_settings.duplicate(true)
	var cfg=data.get(path_id,{})
	cfg.erase("preset")
	var item=choice()
	if action!="detach":
		if not item:return
		cfg.merge(item.settings,true)
		cfg.enabled=true
		if action=="link":cfg.preset=item
	data[path_id]=cfg
	if data!=target.soft_settings:
		ui.soft.release()
		ui.host.change(target,"soft_settings",target.soft_settings,data,L.pair("Материал мягкого контура","Soft material"))
	ui.soft.refresh(ui)
	describe(ui)
