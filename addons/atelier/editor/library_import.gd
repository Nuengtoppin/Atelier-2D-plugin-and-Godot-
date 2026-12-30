@tool
extends RefCounted
## Copy into the project explicitly. Native window drops also reach Godot
## and cannot be made safe by changing Atelier's scene insertion handler.
signal files_added

const L = preload("localization.gd")
const Adapter = preload("file_adapter.gd")
const Catalog = preload("animate/catalog.gd")
const EXTENSIONS = ["svg", "png", "jpg", "jpeg"]

var button := Button.new()
var picker := EditorFileDialog.new()
var destination := EditorFileDialog.new()
var report := AcceptDialog.new()
var pending := PackedStringArray()
var last_result := {}

func setup(dock: Node, box: Control, icon: Texture2D):
	button.text = L.pair("Добавить файлы в библиотеку…", "Add files to Library…")
	button.icon = icon
	button.clip_text = true
	button.tooltip_text = L.pair("Выберите SVG, PNG или JPEG и папку проекта. Занятые имена пропускаются. Перетаскивание из ОС может перезаписать файл. Отмена в сцене не меняет файлы.", "Choose SVG, PNG or JPEG files and a project folder. Existing names are skipped. Dropping from the OS can overwrite files. Scene Undo does not change files.")
	box.add_child(button)
	button.pressed.connect(begin)
	picker.access = EditorFileDialog.ACCESS_FILESYSTEM
	picker.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	picker.add_filter("*.svg,*.png,*.jpg,*.jpeg", "SVG / PNG / JPEG")
	picker.title = button.text
	picker.files_selected.connect(select_files)
	destination.access = EditorFileDialog.ACCESS_RESOURCES
	destination.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
	destination.title = L.pair("Папка проекта · совпадения пропускаются", "Project folder · skip existing names")
	destination.dir_selected.connect(commit)
	for window in [picker, destination]:
		dock.add_child(window)
		window.canceled.connect(cancel)
	dock.add_child(report)
	report.title = L.pair("Файлы проекта", "Project files")
	report.dialog_autowrap = true

func begin():
	pending.clear()
	picker.popup_file_dialog()

func cancel():
	pending.clear()

func select_files(paths: PackedStringArray):
	pending = paths.duplicate()
	if not pending.is_empty():
		destination.popup_file_dialog.call_deferred()

func commit(folder: String):
	if pending.is_empty():return
	var paths := pending
	pending = PackedStringArray()
	last_result = copy_files(paths, folder)
	var summary := L.pair("Добавлено: %d · Пропущено: %d · Ошибок: %d", "Added: %d · Skipped: %d · Errors: %d") % [last_result.added.size(), last_result.skipped.size(), last_result.errors.size()]
	var details: PackedStringArray = last_result.errors + last_result.skipped
	report.dialog_text = folder + "\n" + summary
	if details:
		report.dialog_text += "\n" + "\n".join(details.slice(0, 8))
		if details.size() > 8:report.dialog_text += "\n…"
	report.popup_centered_clamped.call_deferred(Vector2i(Vector2(520, 180) * EditorInterface.get_editor_scale()))
	if last_result.added:
		files_added.emit()
		var fs := EditorInterface.get_resource_filesystem()
		if fs.is_scanning():
			if not fs.filesystem_changed.is_connected(fs.scan):
				fs.filesystem_changed.connect(fs.scan, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		else:
			fs.scan()

# Only existing folders the Library can enumerate. Reject redirects before
# writing, including links into an external tree or into the editor cache.
static func valid_folder(folder: String) -> bool:
	if not folder.begins_with("res://") or folder.contains("\\"):return false
	var current := "res://"
	for part in folder.trim_prefix("res://").split("/", false):
		if part.begins_with(".") or part.to_lower() == "addons" or not part.is_valid_filename():return false
		var parent := DirAccess.open(current)
		if not parent or parent.is_link(part):return false
		current = current.path_join(part)
		if FileAccess.file_exists(current.path_join(".gdignore")):return false
		if part == Catalog.DIR and FileAccess.file_exists(current.path_join(Catalog.INDEX)):return false
	return DirAccess.dir_exists_absolute(current)

static func copy_files(paths: PackedStringArray, folder: String) -> Dictionary:
	var added := PackedStringArray()
	var skipped := PackedStringArray()
	var errors := PackedStringArray()
	var dir := DirAccess.open(folder) if valid_folder(folder) else null
	for path in paths:
		var name := path.get_file()
		var ext := name.get_extension().to_lower()
		if not dir:
			errors.append(L.pair("Выберите доступную папку проекта", "Choose an accessible project folder"))
			break
		if not path.is_absolute_path() or not name.is_valid_filename() or name.begins_with(".") or ext not in EXTENSIONS:
			errors.append(name + L.pair(" · формат не поддерживается", " · unsupported format"))
			continue
		if not FileAccess.file_exists(path) or Adapter.probe(path) != ("jpeg" if ext == "jpg" else ext):
			errors.append(name + L.pair(" · проверьте файл и расширение", " · check file and extension"))
			continue
		if ProjectSettings.localize_path(path.simplify_path()).begins_with("res://"):
			skipped.append(name + L.pair(" · уже в проекте", " · already in project"))
			continue
		# Re-check every name just before copying, including earlier files
		# from other source folders in this same selection.
		if dir.file_exists(name) or dir.dir_exists(name) or dir.is_link(name) or dir.file_exists(name + ".import"):
			skipped.append(name + L.pair(" · имя занято", " · name in use"))
			continue
		var target := folder.path_join(name)
		var err := DirAccess.copy_absolute(path, target)
		if err == OK:
			added.append(target)
		else:
			errors.append(name + " · " + error_string(err))
	return {"added":added, "skipped":skipped, "errors":errors}
