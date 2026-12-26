@tool
extends AcceptDialog
const L=preload("localization.gd")
var ui
var source
var figure
var search=LineEdit.new()
var clips=ItemList.new()
var name_field=LineEdit.new()
var duration=SpinBox.new()
var fps=SpinBox.new()
var hint=Label.new()
var confirm=ConfirmationDialog.new()
var buttons={}
var deleting=""
var uses={}

func setup(panel):
	ui=panel
	ui.add_child(self)
	exclusive=true
	get_ok_button().text=L.pair("Закрыть","Close")
	confirmed.connect(cancel_choice)
	canceled.connect(cancel_choice)
	var box=VBoxContainer.new()
	add_child(box)
	search.placeholder_text=L.pair("Фильтр по имени клипа","Filter clips")
	box.add_child(search)
	search.text_changed.connect(rebuild)
	clips.custom_minimum_size=Vector2(510,155)*EditorInterface.get_editor_scale()
	clips.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(clips)
	clips.item_selected.connect(select)
	clips.item_activated.connect(func(i):
		select(i)
		if not buttons.open.disabled:act("open"))
	var row=HBoxContainer.new()
	box.add_child(row)
	name_field.placeholder_text=L.pair("Новое имя клипа","New clip name")
	name_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(name_field)
	ui.spin(row,duration,L.pair("сек","sec"),0.01,3600,0.01,2)
	ui.spin(row,fps,"FPS",1,120,1,24)
	for group in [{"new":L.pair("Новый пустой клип","New empty clip"),"add":L.pair("Добавить в существующий","Add to existing"),"open":L.pair("Открыть использование","Open existing use")},{"copy":L.pair("Дубликат","Duplicate"),"rename":L.pair("Переименовать","Rename"),"resize":L.pair("Длина и FPS","Duration & FPS"),"delete":L.pair("Удалить…","Delete…")}]:
		row=HBoxContainer.new()
		box.add_child(row)
		for action in group:
			var b=Button.new()
			buttons[action]=b
			b.text=group[action]
			b.pressed.connect(act.bind(action))
			row.add_child(b)
	hint.clip_text=true
	hint.custom_minimum_size.y=46*EditorInterface.get_editor_scale()
	box.add_child(hint)
	add_child(confirm)
	confirm.confirmed.connect(remove)

func cancel_choice():
	if is_instance_valid(source) and ui.host.edit_screen.motion_visible():
		ui.host.edit_screen.leave_motion()

func open_library(control=null):
	if ui.protect_clock():return
	ui.stop()
	figure=ui.figure
	source=control
	title=L.pair("Клипы Figure","Figure clips")
	if source:
		title+="  ·  "+L.pair("Параметр","Parameter")+"  "+source.parameter_title
		ui.channels.select_parameter(source)
	buttons.add.visible=source!=null
	buttons.open.text=L.pair("Открыть использование","Open existing use") if source else L.pair("Открыть","Open")
	search.clear()
	name_field.clear()
	duration.value=2
	fps.value=24
	rebuild("")
	popup_centered()

func bank():
	return ui.motor.clips if is_instance_valid(ui.motor) else {}

func selected():
	var indices=clips.get_selected_items()
	return clips.get_item_metadata(indices[0]) if indices.size() else ""

func rebuild(filter):
	clips.clear()
	uses.clear()
	var preferred=0
	for id in bank():
		if filter!="" and id.findn(filter)<0:continue
		var clip=bank()[id]
		if is_instance_valid(source):
			var path=str(figure.get_path_to(source))
			var i=clip.get("channels",[]).find_custom(func(t):return t.kind=="parameter" and str(t.path)==path)
			if i>=0:uses[id]=i
		var idx=clips.add_item("%s    ·    %.2f s    ·    %.2f fps%s"%[id,clip.duration,clip.get("fps",24),"    ✓ "+source.parameter_title if uses.has(id) else ""])
		clips.set_item_metadata(idx,id)
		if id==ui.selected:preferred=idx
	if clips.item_count:clips.select(preferred)
	select(preferred)

func select(_i):
	var id=selected()
	var clip=bank().get(id,{})
	if clip:
		duration.value=clip.duration
		fps.value=clip.get("fps",24)
	for key in buttons:
		buttons[key].disabled=key!="new" and (id=="" or (clip.has("cels") and key!="open"))
	if source:
		buttons.open.disabled=not uses.has(id)
		buttons.add.disabled=buttons.add.disabled or uses.has(id)
	hint.text=L.pair("Имя для нового клипа, копии или переименования.\nПустое поле создаёт уникальное имя.","Enter a name for a new clip, copy or rename.\nLeave blank for an automatic name.")
	if source:hint.text=L.pair("✓ отмечает клипы, где этот параметр уже используется.\nНовый клип начнётся без ключей.","✓ marks clips already using this parameter.\nA new clip starts without keys.")

func valid():
	return ui.figure==figure and not ui.protect_clock() and (source==null or (is_instance_valid(source) and figure.is_ancestor_of(source)))

func act(action):
	if not valid() or buttons[action].disabled:return
	var id=selected()
	if action!="new" and not bank().has(id):return
	if action=="delete":
		deleting=id
		var refs=[]
		if ui.motor.autoplay==id:refs.append("Autoplay")
		for cfg in ui.motor.motors.values():
			if cfg.get("clip","")==id:refs.append(cfg.get("label",cfg.kind))
		refs.append_array(bank()[id].get("actions",{}).keys())
		confirm.dialog_text=L.pair("Удалить клип и его связи?","Delete clip and its links?")+"\n"+id+"  ·  "+", ".join(refs)+"\n"+L.pair("Проверьте ссылки из других сцен и скриптов.","Check references in other scenes and scripts.")
		confirm.popup_centered()
		return
	if action in ["open","add"]:
		finish(id,action=="open")
		return
	if action=="resize":
		ui.selected=id
		ui.sync()
		ui.length.value=duration.value
		ui.fps.value=fps.value
		var requested=[ui.length.value,ui.fps.value]
		ui.resize_clip()
		var message=ui.status.text
		rebuild(search.text)
		hint.text=L.pair("Настройки сохранены.","Settings saved.") if requested==[bank()[id].duration,bank()[id].get("fps",0)] else message
		return
	var next=name_field.text.strip_edges()
	if next=="" and action!="rename":
		var prefix=id+" "+L.pair("копия","copy") if action=="copy" else L.pair("Клип","Clip")
		next=prefix
		var n=2
		while bank().has(next):
			next=prefix+" "+str(n)
			n+=1
	if next=="" or bank().has(next):
		hint.text=L.pair("Введите свободное имя клипа.","Enter an unused clip name.")
		return
	var data=bank().duplicate(true)
	var previous=""
	if action=="new":
		data[next]={"duration":duration.value,"fps":fps.value,"frames":maxi(1,ceili(duration.value*fps.value-0.00001)),"tracks":{}}
	elif action=="copy":
		data[next]=data[id].duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	else:
		if preload("publish_animations.gd").published(figure,id):
			hint.text=L.pair("Имя используется в AnimationLibrary.\nСоздайте копию и опубликуйте её отдельно.","AnimationLibrary references this name.\nDuplicate and publish the copy separately.")
			return
		if data[id].get("actions",{}):
			hint.text=L.pair("Имя используется Actor. Создайте копию.","Actor may reference this name. Make a copy.")
			return
		data[next]=data[id]
		data.erase(id)
		previous=id
	ui.commit(data,buttons[action].text,null,"",next,previous)
	if bank().has(next):finish(next,false)

func finish(id,existing):
	hide()
	ui.selected=id
	ui.seconds.set_value_no_signal(0)
	ui.sync()
	if is_instance_valid(source):
		ui.channels.select_parameter(source)
		if ui.strip.current!="channel":ui.strip.toggle("channel")
		if existing and uses.has(id):ui.channels.pick(uses[id],0.0)
		else:ui.status.text=source.parameter_title+"  ·  "+L.pair("Задайте значение и нажмите «+ В кадр».","Set a value and add a key to the frame.")
	ui.update_sheet()

func remove():
	if not valid() or not bank().has(deleting):return
	var data=bank().duplicate(true)
	data.erase(deleting)
	ui.commit(data,buttons.delete.text,null,"","",deleting)
	rebuild(search.text)
