@tool
extends AcceptDialog
const L10n = preload("localization.gd")

const API=preload("../runtime/motion/actions.gd")
const Builder=preload("actor_builder.gd")
const Publisher=preload("publish_animations.gd")
const Channels=preload("../runtime/motion/channels.gd")
var ui
var bound
var bank=""
var existing=OptionButton.new()
var alias_box=LineEdit.new()
var fields=[]
var choices=VBoxContainer.new()
var feedback=Label.new()
var behavior_panel=preload("behavior_panel.gd").new()
var cursor=HSlider.new()
var meter=Label.new()
var destination=EditorFileDialog.new()
var publish_button=Button.new()
var publish_result=AcceptDialog.new()
var export_report=AcceptDialog.new()
var report_text=TextEdit.new()
var current_id=""
var rate=24.0

func line(parent):
	var row=HBoxContainer.new()
	parent.add_child(row)
	return row

func caption(parent,text):
	var l=Label.new()
	l.text=text
	parent.add_child(l)
	return l

func setup(panel):
	ui=panel
	panel.add_child(self)
	title=L10n.t("Действия для игры")
	get_ok_button().text=L10n.t("Готово")
	var v=VBoxContainer.new()
	v.add_theme_constant_override("separation",9)
	add_child(v)
	var row=line(v)
	ui.picker(row,existing,192)
	alias_box.placeholder_text=L10n.t("Имя для кода · bend")
	alias_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(alias_box)
	for names in [[L10n.t("Кадр от"),L10n.t("до")],[L10n.t("Значение от"),L10n.t("до")]]:
		row=line(v)
		for label in names:
			caption(row,label)
			var box=SpinBox.new()
			box.min_value=-1000000
			box.max_value=1000000
			box.step=1 if fields.size()<2 else 0.01
			box.custom_minimum_size.x=125
			row.add_child(box)
			fields.append(box)
	caption(v,L10n.t("Какие дорожки меняются вместе")).add_theme_color_override("font_color",Color("72dec9"))
	var scroll=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(470,164)
	scroll.add_child(choices)
	v.add_child(scroll)
	row=line(v)
	ui.button(row,L10n.t("Записать действие"),record)
	ui.button(row,L10n.t("Удалить привязку"),erase)
	caption(v,L10n.t("Проверка сохранённого действия"))
	row=line(v)
	cursor.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cursor.step=0.01
	row.add_child(cursor)
	meter.custom_minimum_size.x=70
	row.add_child(meter)
	ui.button(row,L10n.t("Пуск"),start.bind(false))
	ui.button(row,L10n.t("Цикл"),start.bind(true))
	ui.button(row,L10n.t("Отпустить"),release)
	publish_button.text=L10n.pair("Опубликовать Native clips","Publish Native clips")
	publish_button.tooltip_text=L10n.pair("Сохранить Figure и опубликовать общие параметры текущего клипа в единицах художника.","Save Figure and publish this clip’s shared parameters in artist units.")
	publish_button.pressed.connect(publish)
	row=line(v)
	row.add_child(publish_button)
	ui.button(row,L10n.pair("Отчёт перед экспортом…","Export report…"),show_report)
	ui.button(row,L10n.pair("Поведение…","Behaviors…"),behavior_panel.show_panel)
	behavior_panel.setup(self)
	export_report.title=L10n.pair("Отчёт об экспорте","Export report")
	add_child(export_report)
	report_text.editable=false
	report_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	report_text.custom_minimum_size=Vector2(500,300)*EditorInterface.get_editor_scale()
	export_report.add_child(report_text)
	publish_result.title=L10n.pair("Анимации Godot","Godot animations")
	panel.add_child(publish_result)
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	feedback.custom_minimum_size=Vector2(470,50)
	v.add_child(feedback)
	add_button(L10n.pair("Создать Live Actor…","Create Live Actor…"),true,"build")
	custom_action.connect(func(_a):request_build())
	existing.item_selected.connect(select_action)
	cursor.value_changed.connect(scrub)
	visibility_changed.connect(func():
		if not visible and is_instance_valid(bound):bound.stop())
	destination.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	destination.access=EditorFileDialog.ACCESS_RESOURCES
	destination.filters=PackedStringArray(["*.tscn ; Godot"])
	add_child(destination)
	destination.file_selected.connect(build)

func valid():
	return is_instance_valid(bound) and bound==ui.motor and bank==ui.selected and bound.clips.has(bank) and ui.is_visible_in_tree() and not ui.protect_clock()

func show_game():
	if not is_instance_valid(ui.motor) or not ui.motor.clips.has(ui.selected):
		ui.status.text=L10n.t("Сначала создайте клип и запишите ключи.")
		return
	ui.stop()
	bound=ui.motor
	bank=ui.selected
	title=L10n.t("Для игры   ·   ")+bank
	rebuild("")
	popup_centered()
	position.x=maxi(0,get_parent().get_viewport_rect().size.x-size.x-40)

func rebuild(id):
	var clip=bound.clips[bank]
	existing.clear()
	existing.add_item(L10n.t("+ Новое действие"))
	var idx=0
	for k in clip.get("actions",{}):
		existing.add_item(k)
		if k==id:idx=existing.item_count-1
	existing.select(idx)
	select_action(idx)

func select_action(i):
	if not valid():return
	bound.stop()
	var clip=bound.clips[bank]
	rate=clip.get("fps",24.0)
	current_id=existing.get_item_text(i) if i else ""
	alias_box.text=current_id
	alias_box.editable=i==0
	var p=clip.get("actions",{}).get(current_id,{})
	var last=maxi(1,floori(clip.duration*rate+0.00001)+1)
	for j in 2:
		fields[j].min_value=1
		fields[j].max_value=last
	fields[0].value=roundi(p.get("start",0)*rate)+1
	fields[1].value=roundi(p.get("end",(last-1)/rate)*rate)+1
	fields[2].value=p.get("lo",0)
	fields[3].value=p.get("hi",100)
	for c in choices.get_children():
		choices.remove_child(c)
		c.queue_free()
	var available=API.catalog(clip)
	for key in available:
		var b=CheckBox.new()
		b.text=available[key]
		b.set_meta("link",key)
		b.button_pressed=key in p.get("links",[])
		for other in clip.get("actions",{}):
			if other!=current_id and key in clip.actions[other].links:
				b.text+="   ·   "+other
				b.disabled=true
		choices.add_child(b)
	cursor.set_block_signals(true)
	cursor.min_value=fields[2].value
	cursor.max_value=fields[3].value
	cursor.value=cursor.min_value
	cursor.set_block_signals(false)
	cursor.editable=i!=0
	meter.text=str(cursor.value)
	feedback.text=L10n.t("Выберите дорожки. Ключи редактируются в клипе.") if not i else 'set_parameter("'+current_id+L10n.t('", значение)')
	if not available:feedback.text=L10n.t("Сначала добавьте ключи рисунка, кости, параметра или другого свойства.")
	var problems=API.validate(clip,clip.get("actions",{}))
	problems.append_array(API.check_targets(ui.figure,clip))
	if problems:feedback.text=problems[0]

func record():
	if not valid():return
	var id=alias_box.text.strip_edges()
	if not id.is_valid_identifier():
		feedback.text=L10n.t("Имя для кода, например bend или blink")
		return
	var data=bound.clips.duplicate(true)
	var clip=data[bank]
	if not clip.has("actions"):clip.actions={}
	if current_id=="" and clip.actions.has(id):
		feedback.text=L10n.t("Имя уже используется.")
		return
	var links=[]
	for c in choices.get_children():
		if c.button_pressed:links.append(c.get_meta("link"))
	clip.actions[id]={"start":(fields[0].value-1)/rate,"end":(fields[1].value-1)/rate,"lo":fields[2].value,"hi":fields[3].value,"links":links}
	var errors=API.validate(clip,clip.actions)
	errors.append_array(API.check_targets(ui.figure,clip))
	if errors:
		feedback.text=errors[0]
		return
	ui.commit(data,L10n.t("Игровое действие · ")+id)
	rebuild(id)

func erase():
	if not valid() or current_id=="":return
	var data=bound.clips.duplicate(true)
	data[bank].actions.erase(current_id)
	ui.commit(data,L10n.t("Убрать игровую привязку"))
	rebuild("")

func scrub(v):
	if not valid() or current_id=="" or not bound.open(bank):return
	bound.set_parameter(current_id,v)
	meter.text=str(snappedf(v,0.01))
	ui.host.redraw_atelier()

func start(loop):
	if valid() and current_id!="" and bound.open(bank):bound.play_action(current_id,1.0,loop)

func release():
	if valid():
		bound.release_parameter(current_id)
		feedback.text=L10n.t("Снова управляет клип.")
		ui.host.redraw_atelier()

func _process(_dt):
	if not visible:return
	if not valid():
		hide()
		return
	var v=bound.actions.value(current_id)
	if v!=null and not is_equal_approx(cursor.value,v):
		cursor.set_value_no_signal(v)
		meter.text=str(snappedf(v,0.01))
		ui.host.redraw_atelier()

func show_report():
	if not valid():
		return
	var fig=ui.figure
	var clip=bound.clips[bank]
	var native=Publisher.plan(fig,clip)
	var lines=PackedStringArray([
		bank+" · "+L10n.pair("%.2f с · %.2f кадр/с","%.2f s · %.2f fps")%[clip.duration,clip.get("fps",24.0)],
		L10n.pair("Источник Figure  ","Figure source  ")+fig.scene_file_path,
		"",
		"Native clips · AnimationPlayer / AnimationTree",
		L10n.pair("Значения в исходных единицах параметров. Нужен runtime Atelier.","Values use the parameter's units. Requires Atelier runtime."),
	])
	lines.append_array(native.included)
	if native.included.is_empty():
		lines.append(L10n.pair("Нет дорожек общих параметров с ключами.","No keyed SharedParameter tracks."))
	for reason in native.skipped:
		lines.append(L10n.pair("Пропуск · ","Skipped · ")+reason)
	for preset in bound.behavior_presets:
		if preset and preset.enabled:
			lines.append(L10n.pair("Пропуск пресета · ","Skipped preset · ")+preset.id)
	lines.append_array(native.errors)
	lines.append("")
	lines.append("Live Actor · "+L10n.pair("ссылка на сохранённую Figure","links to the saved Figure"))
	lines.append(L10n.pair("Нужен runtime Atelier. Диапазон действия задаётся отдельно от параметра.","Requires Atelier runtime. Action range and parameter range are independent."))
	var errors=API.validate(clip,clip.get("actions",{}))
	errors.append_array(API.check_targets(fig,clip))
	var preview=bound.Behavior.new()
	preview.configure(fig,bound.behavior_presets,clip.get("actions",{}),0,{})
	errors.append_array(preview.scheduler.errors)
	if clip.get("actions",{}).is_empty() and preview.scheduler.slots.is_empty():
		errors.append(L10n.pair("Для Live Actor запишите действие или включите пресет.","Record an action or enable a preset to build a Live Actor."))
	for preset in bound.behavior_presets:
		if preset:
			lines.append(L10n.pair("Пресет · ","Preset · ")+preset.id+" → "+preset.target_id+("" if preset.enabled else L10n.pair(" (выкл.)"," (disabled)")))
	for id in clip.get("actions",{}):
		var spec=clip.actions[id]
		lines.append("%s · %s … %s"%[id,spec.lo,spec.hi])
	for key in clip.get("tracks",{}):
		var track=clip.tracks[key]
		lines.append("%s · %s"%[track.get("label",key),track.get("source","time")])
	for row in clip.get("cels",[]):
		lines.append(str(row.get("label",""))+" · "+L10n.pair("кадры рисунка","drawing cels"))
	for channel in clip.get("channels",[]):
		var node=fig.get_node_or_null(channel.path)
		var name="%s · %s"%[channel.get("label",channel.path),channel.kind]
		if not is_instance_valid(node) or not Channels.compatible(node,channel.kind):
			name+=L10n.pair(" · пропуск, нет совместимой цели"," · skipped, missing compatible target")
		lines.append(name)
	lines.append_array(errors)
	report_text.text="\n".join(lines)
	export_report.popup_centered_clamped()

func publish():
	if not valid():return
	var root=EditorInterface.get_edited_scene_root()
	if root!=ui.figure or root.scene_file_path=="":
		feedback.text=L10n.t("Откройте сохранённую сцену, где Figure — корень.")
		return
	bound.stop()
	var id=bank
	if DisplayServer.get_name()=="headless":
		EditorInterface.save_scene_as(root.scene_file_path,false)
	elif EditorInterface.save_scene()!=OK:
		feedback.text=L10n.t("Сохраните изменения Ctrl+S и повторите.")
		return
	feedback.text=Publisher.publish(root,id,bound.clips[id])
	ui.status.text=feedback.text
	# Saving the scene can exit Motion and close this window.
	hide()
	publish_result.dialog_text=feedback.text
	publish_result.popup_centered()

func request_build():
	if not valid():return
	var root=EditorInterface.get_edited_scene_root()
	if root!=ui.figure or root.scene_file_path=="":
		feedback.text=L10n.t("Откройте сохранённую сцену, где Figure — корень.")
		return
	bound.stop()
	destination.current_path=root.scene_file_path.get_basename()+"Actor.tscn"
	destination.popup_centered_ratio(0.65)

func build(path):
	if not valid():return
	var root=EditorInterface.get_edited_scene_root()
	if root!=ui.figure:return
	bound.stop()
	var source=root.scene_file_path
	if not path.ends_with(".tscn"):path+=".tscn"
	var id=bank
	if FileAccess.file_exists(path):
		feedback.text=L10n.t("Выберите новое имя. Существующий файл сохранён.")
		return
	if DisplayServer.get_name()=="headless":
		# Dummy rendering has no scene-preview texture.
		EditorInterface.save_scene_as(source,false)
	elif EditorInterface.save_scene()!=OK:
		feedback.text=L10n.t("Сохраните изменения Ctrl+S и повторите.")
		return
	var why=Builder.build(source,id,path)
	feedback.text=why if why else L10n.t("Готово · ")+path
	ui.status.text=feedback.text
	if why=="":EditorInterface.get_resource_filesystem().update_file(path)
