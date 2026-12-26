@tool
extends ConfirmationDialog
const L10n=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")

var manager
var figure
var title_edit=LineEdit.new()
var source_mode=OptionButton.new()
var bounds=GridContainer.new()
var ranges=[]
var existing=GridContainer.new()
var choices=[]
var controls=[]
var assign=CheckBox.new()
var selection=[]
var error=Label.new()

func setup(owner_ui):
	manager=owner_ui
	var sc=EditorInterface.get_editor_scale()
	title=L10n.pair("Параметр XY","XY parameter")
	ok_button_text=L10n.pair("Создать XY","Create XY")
	dialog_hide_on_ok=false
	var body=VBoxContainer.new()
	body.add_theme_constant_override("separation",roundi(8*sc))
	body.custom_minimum_size.x=398*sc
	add_child(body)
	title_edit.placeholder_text=L10n.pair("Название, например «Взгляд»","Name, e.g. Gaze")
	body.add_child(title_edit)
	source_mode.add_item(L10n.pair("Создать две оси","Create two axes"))
	source_mode.add_item(L10n.pair("Объединить два ползунка","Pair two existing sliders"))
	source_mode.item_selected.connect(switch_mode)
	body.add_child(source_mode)
	body.add_child(bounds)
	bounds.columns=4
	for caption in ["",L10n.pair("Мин.","Min"),L10n.pair("Нейтраль","Rest"),L10n.pair("Макс.","Max")]:
		cell(bounds,caption)
	body.add_child(existing)
	existing.columns=2
	for axis in ["X","Y"]:
		cell(bounds,axis)
		for j in 3:
			var field=SpinBox.new()
			field.min_value=-100000
			field.max_value=100000
			field.step=0.001
			field.custom_minimum_size.x=116*sc
			field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			bounds.add_child(field)
			ranges.append(field)
		cell(existing,axis)
		var choice=OptionButton.new()
		choice.fit_to_longest_item=false
		choice.clip_text=true
		choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		existing.add_child(choice)
		choices.append(choice)
	body.add_child(assign)
	error.custom_minimum_size.x=380*sc
	error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	error.add_theme_color_override("font_color",Color("ffb28d"))
	body.add_child(error)
	confirmed.connect(create)
	title_edit.text_submitted.connect(func(_value):create())

func cell(grid,caption):
	var label=Label.new()
	label.text=caption
	grid.add_child(label)

func open(root,first=null):
	figure=root
	selection=EditorInterface.get_selection().get_selected_nodes()
	controls=manager.available(root)
	for choice in choices:
		choice.clear()
		for n in controls:
			choice.add_item(n.parameter_title+"   ["+str(n.domain[0])+" … "+str(n.domain[2])+"]")
			choice.set_item_tooltip(choice.item_count-1,str(root.get_path_to(n)))
	if controls.size()>=2:
		var x=maxi(controls.find(first),0)
		choices[0].select(x)
		choices[1].select(1 if x==0 else 0)
	for i in 6:ranges[i].value=Param.Shared.DEFAULT[i%3]
	title_edit.clear()
	var count=manager.art_selection(selection,root).size()
	assign.text=L10n.pair("Назначить выбранным рисункам (%d)","Assign to selected drawings (%d)")%count
	assign.disabled=count==0
	assign.button_pressed=count>0
	source_mode.select(1 if is_instance_valid(first) else 0)
	switch_mode(source_mode.selected)
	reset_size()
	popup_centered()
	title_edit.grab_focus()

func switch_mode(i):
	bounds.visible=i==0
	assign.visible=i==0
	existing.visible=i==1
	get_ok_button().disabled=i==1 and controls.size()<2
	error.text=L10n.pair("Нужны два свободных ползунка этой фигуры.","This figure needs two unpaired sliders.") if get_ok_button().disabled else ""
	error.visible=error.text!=""
	reset_size.call_deferred()

func create():
	var sources=[]
	if source_mode.selected==1:
		for choice in choices:
			if choice.selected<0:return
			sources.append(controls[choice.selected])
	var users=selection if sources.is_empty() and assign.button_pressed else []
	var problem=manager.create(figure,title_edit.text.strip_edges(),sources,ranges.map(func(f):return f.value),users)
	if problem=="":
		hide()
		return
	error.text=problem
	error.show()
	reset_size.call_deferred()
