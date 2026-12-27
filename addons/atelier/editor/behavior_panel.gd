@tool
extends AcceptDialog
const L10n=preload("localization.gd")
const Preset=preload("../runtime/motion/behavior_preset.gd")
const Behavior=preload("../runtime/motion/behavior_layer.gd")
const Param=preload("../runtime/parameter.gd")

var game
var list=OptionButton.new()
var fields={}
var feedback=Label.new()
var divider=GridContainer.new()
var draft_index=-1
var preview_driver
var assets=EditorFileDialog.new()
var saving=false
var selected_curve=EditorResourcePicker.new()

func setup(parent):
	game=parent
	title=L10n.pair("Пресеты поведения","Behavior presets")
	parent.add_child(self)
	var content=VBoxContainer.new()
	add_child(content)
	var row=HBoxContainer.new()
	content.add_child(row)
	row.add_child(list)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.fit_to_longest_item=false
	list.custom_minimum_size.x=140
	list.item_selected.connect(select)
	button(row,"+",L10n.pair("Новый пресет","New preset"),select.bind(0))
	button(row,L10n.pair("Копия","Duplicate"),"",duplicate_draft)
	button(row,L10n.pair("Удалить","Remove"),"",remove)
	var scroll=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(490,370)*EditorInterface.get_editor_scale()
	content.add_child(scroll)
	scroll.add_child(divider)
	divider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	divider.columns=2
	field("id",L10n.pair("Имя для кода","Script ID"),LineEdit.new())
	var enabled=CheckBox.new()
	field("enabled",L10n.pair("Включён для Figure","Enabled for Figure"),enabled)
	options("target", L10n.pair("Цель","Target"), [L10n.pair("Действие","Action"),"1D","XY"])
	fields.target.item_selected.connect(func(_index):refresh_targets())
	field("target_id",L10n.pair("Действие или ось X","Action or X axis"),OptionButton.new())
	field("y_id","Y",OptionButton.new())
	options("trigger",L10n.pair("Запуск","Trigger"),[L10n.pair("Авто","Auto"),L10n.pair("Вручную","Manual"),L10n.pair("Событие","Event")])
	field("event",L10n.pair("Имя события","Event name"),LineEdit.new())
	options("playback",L10n.pair("Повтор","Playback"),[L10n.pair("Один раз","Once"),L10n.pair("Цикл","Cycle"),L10n.pair("Туда и обратно","Swing")])
	options("finish",L10n.pair("По завершении","On finish"),[L10n.pair("Отпустить","Release"),L10n.pair("Удержать","Hold")])
	scalar("duration",L10n.pair("Длительность, с","Duration, s"),0.01,3600,0.01)
	scalar("release_seconds",L10n.pair("Отпускание, с","Release, s"),0.0,10.0,0.01)
	fields.release_seconds.allow_greater=true
	fields.release_seconds.tooltip_text=L10n.pair("Плавный возврат непрерывных дорожек при завершении или паузе между циклами. При 0 возврат мгновенный.","Ease continuous tracks back on completion or between cycles. Set 0 for immediate release.")
	scalar("rate",L10n.pair("Скорость","Rate"),0.01,100,0.01)
	scalar("interval_min",L10n.pair("Пауза от, с","Interval min, s"),0,3600,0.01)
	scalar("interval_max",L10n.pair("Пауза до, с","Interval max, s"),0,3600,0.01)
	scalar("cooldown",L10n.pair("Задержка повторного запуска, с","Retrigger cooldown, s"),0,3600,0.01)
	scalar("seed",L10n.pair("Начальное число","Seed"),-2147483648,2147483647,1)
	for key in ["from_x","to_x","from_y","to_y"]:
		scalar(key,key.replace("from",L10n.pair("Начало","From")).replace("to",L10n.pair("Конец","To")).replace("_"," ").capitalize(),-100000,100000,0.001)
	options("transition",L10n.pair("Кривая","Curve"),["Linear","Ease","Pulse","Hold","Custom Curve"])
	selected_curve.base_type="Curve"
	field("curve",L10n.pair("Ресурс Curve","Curve resource"),selected_curve)
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	feedback.custom_minimum_size=Vector2(460,34)
	content.add_child(feedback)
	row=HBoxContainer.new()
	content.add_child(row)
	button(row,L10n.pair("Применить","Apply"),"",save)
	button(row,L10n.pair("Проба","Preview"),"",preview)
	button(row,L10n.pair("Стоп","Stop"),"",stop_preview)
	button(row,L10n.pair("Открыть .tres","Load .tres"),"",open_asset.bind(false))
	button(row,L10n.pair("Копия .tres","Save .tres copy"),"",open_asset.bind(true))
	add_child(assets)
	assets.access=EditorFileDialog.ACCESS_RESOURCES
	assets.filters=PackedStringArray(["*.tres ; Godot Resource"])
	assets.file_selected.connect(asset_chosen)
	visibility_changed.connect(func():
		if not visible:stop_preview())

func button(row,text,hint,callback):
	var control=Button.new()
	control.text=text
	control.tooltip_text=hint
	control.pressed.connect(callback)
	row.add_child(control)

func field(key,label,control):
	var caption=Label.new()
	caption.text=label
	divider.add_child(caption)
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	divider.add_child(control)
	fields[key]=control

func options(key,label,items):
	var picker=OptionButton.new()
	for item in items:picker.add_item(item)
	field(key,label,picker)

func scalar(key,label,lo,hi,step):
	var control=SpinBox.new()
	control.min_value=lo
	control.max_value=hi
	control.step=step
	field(key,label,control)

func show_panel():
	if not game.valid():return
	rebuild(-1)
	popup_centered_clamped()

func rebuild(index):
	list.clear()
	list.add_item(L10n.pair("+ Новый пресет","+ New preset"))
	for preset in game.bound.behavior_presets:
		list.add_item(preset.id if preset else "—")
	select(index+1)

func select(index):
	stop_preview()
	list.select(index)
	draft_index=index-1
	var preset=game.bound.behavior_presets[draft_index] if draft_index>=0 else null
	var spec=preset if preset else Preset.new()
	if not preset:
		spec.id=free_id("behavior")
		spec.enabled=false
	read(spec)
	feedback.text=""

func free_id(prefix: String) -> String:
	var taken=[]
	for item in game.bound.behavior_presets:
		if item:taken.append(item.id)
	var id=prefix
	var suffix=2
	while id in taken:
		id=prefix+"_"+str(suffix)
		suffix+=1
	return id

func read(spec):
	fields.id.text=spec.id
	fields.enabled.button_pressed=spec.enabled
	fields.target.select(spec.target)
	refresh_targets()
	select_id(fields.target_id,spec.target_id)
	select_id(fields.y_id,spec.y_id)
	fields.trigger.select(spec.trigger)
	fields.event.text=spec.event
	fields.playback.select(spec.playback)
	fields.finish.select(spec.finish)
	for key in ["duration","rate","cooldown","seed","release_seconds"]:
		fields[key].value=spec.get(key)
	fields.interval_min.value=spec.interval.x
	fields.interval_max.value=spec.interval.y
	fields.from_x.value=spec.from_value.x
	fields.from_y.value=spec.from_value.y
	fields.to_x.value=spec.to_value.x
	fields.to_y.value=spec.to_value.y
	fields.transition.select(["linear","ease","pulse","hold","custom"].find(spec.transition))
	selected_curve.edited_resource=spec.curve

func select_id(picker,id):
	for i in picker.item_count:
		if picker.get_item_metadata(i)==id:
			picker.select(i)
			return
	if not id.is_empty():
		picker.add_item(L10n.pair("Нет цели · ","Missing · ")+id)
		picker.set_item_metadata(picker.item_count-1,id)
		picker.select(picker.item_count-1)

func refresh_targets():
	if not game.valid():return
	var kind=fields.target.selected
	var sources=Param.source_map(game.ui.figure)
	for key in ["target_id","y_id"]:
		var picker=fields[key]
		picker.clear()
		picker.disabled=key=="y_id" and kind!=Preset.Target.XY
		var ids=game.bound.clips[game.bank].get("actions",{}).keys() if kind==Preset.Target.ACTION and key=="target_id" else sources.keys()
		ids.sort()
		for id in ids:
			var node=sources.get(id)
			if kind!=Preset.Target.ACTION or key=="y_id":
				if not node is Param.Shared:continue
				picker.add_item(node.parameter_title+" · "+id)
			else:
				picker.add_item(id)
			picker.set_item_metadata(picker.item_count-1,id)
	var normalized=kind==Preset.Target.ACTION
	var range_hint=L10n.pair("Доля диапазона действия, от 0 до 1.","Fraction of the Action range, from 0 to 1.") if normalized else L10n.pair("Значение в единицах параметра.","Value in parameter units.")
	for key in ["from_x","to_x"]:
		fields[key].tooltip_text=range_hint
	for key in ["from_y","to_y"]:
		fields[key].editable=kind==Preset.Target.XY

func make_preset():
	var spec=Preset.new()
	spec.id=fields.id.text.strip_edges()
	spec.enabled=fields.enabled.button_pressed
	spec.target=fields.target.selected
	spec.target_id=str(fields.target_id.get_selected_metadata()) if fields.target_id.selected>=0 else ""
	spec.y_id=str(fields.y_id.get_selected_metadata()) if fields.y_id.selected>=0 else ""
	spec.trigger=fields.trigger.selected
	spec.event=fields.event.text.strip_edges()
	spec.playback=fields.playback.selected
	spec.finish=fields.finish.selected
	for key in ["duration","rate","cooldown","release_seconds"]:
		spec.set(key,fields[key].value)
	spec.seed=int(fields.seed.value)
	spec.interval=Vector2(fields.interval_min.value,fields.interval_max.value)
	spec.from_value=Vector2(fields.from_x.value,fields.from_y.value)
	spec.to_value=Vector2(fields.to_x.value,fields.to_y.value)
	spec.transition=["linear","ease","pulse","hold","custom"][maxi(0,fields.transition.selected)]
	spec.curve=selected_curve.edited_resource as Curve
	return spec

func duplicate_draft():
	if not game.valid():return
	var spec=make_preset()
	select(0)
	spec.id=free_id(spec.id if spec.id.is_valid_identifier() else "behavior")
	spec.enabled=false
	read(spec)

func valid_presets(presets: Array) -> bool:
	var ids={}
	for spec in presets:
		if not spec or not spec.valid_settings() or ids.has(spec.id):
			feedback.text=L10n.pair("Проверьте имя, цель и настройки каждого пресета.","Check the ID, target and settings of each preset.")
			return false
		ids[spec.id]=true
	var check=Behavior.new()
	check.configure(game.ui.figure,presets,game.bound.clips[game.bank].get("actions",{}),0,{})
	if check.scheduler.errors.is_empty():return true
	feedback.text="\n".join(check.scheduler.errors)
	return false

func save():
	if not game.valid():return
	stop_preview()
	var spec=make_preset()
	var presets=game.bound.behavior_presets.duplicate()
	var index=draft_index if draft_index>=0 else presets.size()
	if draft_index>=0:presets[index]=spec
	else:presets.append(spec)
	if not valid_presets(presets):return
	game.ui.host.change(game.bound,"behavior_presets",game.bound.behavior_presets,presets,L10n.pair("Пресет поведения","Behavior preset"))
	rebuild(index)

func remove():
	if not game.valid() or draft_index<0:return
	stop_preview()
	var presets=game.bound.behavior_presets.duplicate()
	presets.remove_at(draft_index)
	game.ui.host.change(game.bound,"behavior_presets",game.bound.behavior_presets,presets,L10n.pair("Удалить пресет","Remove behavior preset"))
	rebuild(-1)

func preview():
	if not game.valid():return
	stop_preview()
	var spec=make_preset()
	spec.enabled=true
	if not valid_presets([spec]) or not game.bound.open(game.bank):return
	preview_driver=game.bound
	preview_driver.configure_behaviors([spec])
	preview_driver.play_behavior(spec.id)
	feedback.text=L10n.pair("Проба выбранного пресета. Стоп вернёт основу.","Previewing the selected preset. Stop restores the base pose.")
	game.ui.host.redraw_atelier()

func _process(_dt):
	if not visible or not is_instance_valid(preview_driver):return
	game.ui.host.redraw_atelier()

func stop_preview():
	if is_instance_valid(preview_driver):
		preview_driver.stop()
		game.ui.host.redraw_atelier()
	preview_driver=null

func open_asset(save_file: bool):
	if not game.valid():return
	saving=save_file
	assets.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE if save_file else EditorFileDialog.FILE_MODE_OPEN_FILE
	assets.popup_centered_ratio(0.65)

func asset_chosen(path: String):
	if not game.valid():return
	if saving:
		var spec=make_preset()
		if not valid_presets([spec]):return
		if ResourceSaver.save(spec,path)==OK:
			EditorInterface.get_resource_filesystem().update_file(path)
		else:
			feedback.text=L10n.pair("Не удалось сохранить ресурс.","Could not save resource.")
		return
	var spec=ResourceLoader.load(path)
	if not spec is Preset:
		feedback.text=L10n.pair("Нужен BehaviorPreset.","Choose a BehaviorPreset.")
		return
	select(0)
	var copy=spec.duplicate()
	copy.id=free_id(spec.id)
	copy.enabled=false
	read(copy)
