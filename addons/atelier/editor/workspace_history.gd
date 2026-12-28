@tool
extends RefCounted

## Adapter for the two native Scene commands on the Edit toolbar.
## The per-scene UndoRedo is read-only here. Calling undo() on it would
## skip EditorUndoRedoManager's bookkeeping for the scene's saved version.
const L10n = preload("localization.gd")
const NAMES = ["Undo", "Redo"]

var menu: PopupMenu
var ids: Array[int] = [-1, -1]
var shortcuts: Array[String] = ["", ""]


func connect_buttons(screen):
	menu = _scene_menu(EditorInterface.get_base_control())
	if menu:
		for i in menu.item_count:
			var shortcut := menu.get_item_shortcut(i)
			if not shortcut:
				continue
			# Match Godot's shortcut resource, independent of the displayed
			# translation and the user's current keyboard bindings.
			var which := NAMES.find(shortcut.resource_name)
			if which >= 0:
				ids[which] = menu.get_item_id(i)
				shortcuts[which] = shortcut.get_as_text()
	var manager: EditorUndoRedoManager = screen.host.get_undo_redo()
	manager.history_changed.connect(screen.sync_history, CONNECT_DEFERRED)
	manager.version_changed.connect(screen.sync_history, CONNECT_DEFERRED)


func _scene_menu(node: Node) -> PopupMenu:
	if node is PopupMenu and node.name == &"Scene" and node.get_parent() is MenuBar:
		return node
	for child in node.get_children(true):
		var found := _scene_menu(child)
		if found:
			return found
	return null


func _available(which: int) -> bool:
	if not is_instance_valid(menu) or ids[which] < 0:
		return false
	var index := menu.get_item_index(ids[which])
	var shortcut := menu.get_item_shortcut(index) if index >= 0 else null
	return shortcut != null and shortcut.resource_name == NAMES[which]


func update(screen):
	var draft: bool = screen.transient_history()
	var undo: Button = screen.undo_button
	var redo: Button = screen.redo_button
	var manager: EditorUndoRedoManager = screen.host.get_undo_redo()
	var scene = screen.current_scene
	var history: UndoRedo
	if is_instance_valid(scene) and scene == EditorInterface.get_edited_scene_root():
		history = manager.get_history_undo_redo(manager.get_object_history_id(scene))
	undo.disabled = not draft and (not history or not history.has_undo() or not _available(0))
	redo.disabled = draft or not history or not history.has_redo() or not _available(1)
	for i in 2:
		var b: Button = redo if i else undo
		var hint := b.accessibility_name
		if not _available(i):
			hint = L10n.pair("История в меню Сцена", "Use the Scene menu for history")
		elif not shortcuts[i].is_empty():
			hint += "  ·  " + shortcuts[i]
		b.tooltip_text = hint
	if draft:
		undo.tooltip_text = L10n.pair("Отменить текущий черновик или просмотр", "Cancel draft or exit preview")
		redo.tooltip_text = L10n.pair("Сначала завершите правку", "Finish editing first")


func press(screen, redo: bool):
	if not screen.active or screen.current_scene != EditorInterface.get_edited_scene_root():
		return
	screen.canvas.grab_focus()
	if screen.transient_history():
		if not redo:
			screen.history(false)
		return
	update(screen)
	var control: Button = screen.redo_button if redo else screen.undo_button
	if not control.disabled and not screen.host.get_undo_redo().is_committing_action():
		menu.id_pressed.emit(ids[int(redo)])
		screen.refresh.call_deferred()
