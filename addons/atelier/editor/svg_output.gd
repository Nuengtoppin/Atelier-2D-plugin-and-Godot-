@tool
extends Node

const L=preload("localization.gd")
const Writer=preload("svg_writer.gd")
const Art=preload("../runtime/art.gd")
var files
var confirm=ConfirmationDialog.new()
var selection=CheckBox.new()
var outlines=CheckBox.new()
var summary=TextEdit.new()
var picker=EditorFileDialog.new()
var document
var chosen
var plan={}
var writer

func setup(owner):
	files=owner
	files.add_child(self)
	add_child(confirm)
	add_child(picker)
	confirm.title=L.pair("Экспорт SVG","Export SVG")
	confirm.ok_button_text=L.pair("Сохранить копию…","Save a copy…")
	var body=VBoxContainer.new()
	confirm.add_child(body)
	selection.text=L.pair("Только выбранный слой","Selected layer only")
	outlines.text=L.pair("Переменные штрихи в контуры · только в копии","Variable strokes to outlines · copy only")
	body.add_child(selection)
	body.add_child(outlines)
	body.add_child(summary)
	summary.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	summary.editable=false
	summary.custom_minimum_size=Vector2(470,164)*EditorInterface.get_editor_scale()
	summary.size_flags_vertical=Control.SIZE_EXPAND_FILL
	selection.toggled.connect(func(_value):preview())
	outlines.toggled.connect(func(_value):preview())
	confirm.confirmed.connect(approved)
	confirm.canceled.connect(clear)
	picker.access=EditorFileDialog.ACCESS_FILESYSTEM
	picker.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	picker.filters=PackedStringArray(["*.svg ; SVG"])
	picker.title=L.pair("Новый файл SVG","New SVG file")
	picker.file_selected.connect(save)
	picker.canceled.connect(clear)

func clear():
	writer=null
	plan={}
	document=null
	chosen=null

func busy():
	return confirm.visible or picker.visible

func choose():
	if files.busy() or not files.can_switch() or files.screen.gesture_active():return
	document=EditorInterface.get_edited_scene_root()
	if not document is Node2D or document!=files.screen.canvas.scene:return
	chosen=files.host.chosen if files.host.chosen is Art else null
	selection.disabled=not is_instance_valid(chosen)
	selection.set_pressed_no_signal(false)
	outlines.set_pressed_no_signal(false)
	preview()
	confirm.popup_centered_clamped()

func preview():
	writer=Writer.new()
	plan=writer.compose(files.screen.canvas,chosen if selection.button_pressed else null,outlines.button_pressed)
	confirm.get_ok_button().disabled=plan.has("error")
	if plan.has("error"):
		summary.text=plan.error
		files.message(L.pair("Нельзя экспортировать SVG","SVG cannot be exported"),summary.text,true)
		return
	summary.text=plan.summary+"\n"+L.pair("Видимые авторские кривые, без подложки. Слои станут группами SVG. Цвета RGB округляются до 8 бит. После импорта начало координат совпадёт с углом страницы.","Visible authoring curves without reference artwork. Layers become SVG groups. RGB is rounded to 8 bits. Reimport places the page corner at the origin.")
	if outlines.button_pressed:
		summary.text+="\n"+L.pair("Силуэт заменяет ось и профиль штриха только в файле SVG.","In SVG only, the outline replaces the centerline and width profile.")
	if plan.details!="":summary.text+="\n"+plan.details

func approved():
	if plan.has("error") or not is_instance_valid(document) or document!=EditorInterface.get_edited_scene_root():
		clear()
		return
	var title=document.scene_file_path.get_file().get_basename()
	picker.current_file=(title if title!="" else "Artwork")+"-Ink.svg"
	picker.popup_centered_ratio(0.7)

func save(path):
	var reason=""
	if not is_instance_valid(document) or document!=EditorInterface.get_edited_scene_root() or not files.can_switch() or files.screen.gesture_active() or (selection.button_pressed and not is_instance_valid(chosen)):
		reason=L.pair("Сцена изменилась. Повторите экспорт.","Scene changed. Export again.")
	else:
		var latest=Writer.new()
		var current=latest.compose(files.screen.canvas,chosen if selection.button_pressed else null,outlines.button_pressed)
		if current.get("xml","")!=plan.get("xml","") or current.has("error"):
			reason=L.pair("Рисунок изменился. Повторите экспорт.","Artwork changed. Export again.")
		else:reason=latest.write(current,path)
	if reason!="":files.message(L.pair("SVG не сохранён","SVG was not saved"),reason,true)
	else:files.message(L.pair("SVG проверен и сохранён · ","SVG verified and saved · ")+path.get_file(),summary.text)
	clear()
