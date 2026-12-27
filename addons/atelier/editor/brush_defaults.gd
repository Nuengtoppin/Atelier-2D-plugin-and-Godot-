@tool
extends HBoxContainer

const L10n=preload("localization.gd")
var host:EditorPlugin
var swatches:Array[ColorPickerButton]=[]

func setup(plugin):
	host=plugin
	var title=Label.new()
	title.text=L10n.pair("Новый","New")
	title.tooltip_text=L10n.pair("Цвет следующего рисунка, не выделенного контура","Color for new artwork, not selected path")
	add_child(title)
	for index in 2:
		var b=ColorPickerButton.new()
		b.text=L10n.pair("Заливка","Fill") if index==0 else L10n.pair("Линия","Stroke")
		b.tooltip_text=L10n.pair("Заливка следующего рисунка","Fill of the next drawing") if index==0 else L10n.pair("Обводка следующего рисунка","Stroke of the next drawing")
		b.accessibility_name=b.tooltip_text
		b.custom_minimum_size.x=58*EditorInterface.get_editor_scale()
		b.color=host.pen.brush[index]
		b.color_changed.connect(change.bind(index))
		swatches.append(b)
		add_child(b)

func change(color:Color,index:int):
	var pen=host.pen
	pen.remember(index,color)
	# Defaults only. Do not recolor the completed or currently extending path.
	# An empty Pen/primitive already takes its colors from the brush.
	if pen.creating() and pen.active=="" and pen.draft==null:
		pen.use_brush(true)
		pen.style_sync()

func sync(blocked:bool):
	for i in swatches.size():
		var b=swatches[i]
		b.disabled=blocked
		if not b.get_popup().visible:b.color=host.pen.brush[i]