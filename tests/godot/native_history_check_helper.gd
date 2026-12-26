@tool
extends RefCounted
## QA adapter: execute the real Godot Scene menu command, not the underlying
## UndoRedo object (which bypasses the manager's unsaved-state bookkeeping).
static func run(screen, redo:=false):
	if screen.history(redo):return true
	return native(screen,redo)

static func native(screen, redo:=false)->bool:
	var manager=screen.host.get_undo_redo()
	var scene=EditorInterface.get_edited_scene_root()
	var undo=manager.get_history_undo_redo(manager.get_object_history_id(scene))
	var previous=undo.get_version()
	var menu=find_scene_menu(EditorInterface.get_base_control())
	assert(menu!=null, "Native Scene history menu not found")
	if menu==null:return false
	var label="Redo" if redo else "Undo"
	var key=InputEventKey.new()
	key.keycode=KEY_Z
	key.ctrl_pressed=true
	key.shift_pressed=redo
	key.pressed=true
	for i in menu.item_count:
		var shortcut=menu.get_item_shortcut(i)
		if menu.get_item_text(i)==label or (shortcut!=null and shortcut.matches_event(key)):
			menu.id_pressed.emit(menu.get_item_id(i))
			return undo.get_version()!=previous
	assert(false, "Native history item missing: "+label)
	return false

static func find_scene_menu(node:Node)->PopupMenu:
	if node is PopupMenu and node.name=="Scene" and node.get_parent() is MenuBar:return node
	for child in node.get_children(true):
		var found=find_scene_menu(child)
		if found!=null:return found
	return null
