@tool
extends EditorFileDialog
const L10n = preload("../localization.gd")
const Importer=preload("import_document.gd")
var screen
var report=ConfirmationDialog.new()
var output=""

func setup(w):
	screen=w
	title=L10n.t("Открыть Animate · FLA или XFL")
	file_mode=EditorFileDialog.FILE_MODE_OPEN_FILE
	access=EditorFileDialog.ACCESS_FILESYSTEM
	filters=PackedStringArray(["*.fla,*.xfl,DOMDocument.xml ; Animate / XFL"])
	w.add_child(self)
	w.add_child(report)
	file_selected.connect(convert)
	report.confirmed.connect(open_result)

func choose():
	if screen.gesture_active() or screen.motion_visible():return
	popup_centered_ratio(0.7)

func convert(path):
	var folder="res://Animate/"+path.get_file().get_basename().validate_filename().left(54)
	var base=folder
	var i=1
	while DirAccess.dir_exists_absolute(folder):
		i+=1
		folder=base+"_"+str(i)
	var job=Importer.new()
	output=job.convert(path,folder)
	report.title=L10n.t("Импорт Animate")
	report.get_ok_button().text=L10n.t("Открыть сцену") if output!="" else L10n.t("Закрыть")
	var lines=job.src.errors.duplicate()
	if output!="":
		lines.append(L10n.t("Сцен — %d   ·   Символов — %d   ·   %.2f кадр/с")%[job.scenes.size(),job.library.size(),job.fps])
		lines.append(L10n.t("Папка проекта: ")+folder)
		lines.append(L10n.t("Векторные контуры и кадры. Проверьте маски, эффекты и интервалы Tween."))
		EditorInterface.get_resource_filesystem().scan()
	lines.append_array(job.src.warnings.slice(0,8))
	report.dialog_text="\n".join(lines)
	report.popup_centered()

func open_result():
	if output=="":return
	screen.host.workspace.stop()
	EditorInterface.open_scene_from_path(output)
