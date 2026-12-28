@tool
extends RefCounted

const RECEIPT = "res://.godot/atelier_play_result.json"

static func press(tree: SceneTree, code: Key):
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		tree.root.push_input(key, true)
		await tree.process_frame

static func run_scene(tree: SceneTree, code: Key, expected: String) -> bool:
	if EditorInterface.is_playing_scene():
		return false
	if FileAccess.file_exists(RECEIPT) and DirAccess.remove_absolute(ProjectSettings.globalize_path(RECEIPT)) != OK:
		return false
	await press(tree, code)
	var limit := Time.get_ticks_msec() + 18000
	while Time.get_ticks_msec() < limit and not FileAccess.file_exists(RECEIPT):
		await tree.process_frame
	var launched := EditorInterface.is_playing_scene()
	var current := EditorInterface.get_playing_scene() if launched else ""
	var info = JSON.parse_string(FileAccess.get_file_as_string(RECEIPT)) if FileAccess.file_exists(RECEIPT) else null
	# Stop the child even if it failed before writing a receipt. A failed
	# assertion in this coroutine must never produce a successful F8 report.
	if launched:
		await press(tree, KEY_F8)
	limit = Time.get_ticks_msec() + 8000
	while EditorInterface.is_playing_scene() and Time.get_ticks_msec() < limit:
		await tree.process_frame
	var stopped := not EditorInterface.is_playing_scene()
	for i in 20:
		await tree.process_frame
	if not launched or not stopped or not info is Dictionary or info.get("path") != expected or info.get("pid", OS.get_process_id()) == OS.get_process_id():
		print("FAIL ", OS.get_keycode_string(code), " expected ", expected, " actual ", current, " receipt ", info, " stopped ", stopped)
		return false
	print("PASS ", OS.get_keycode_string(code), " launched ", current, " ", info)
	return true


static func check(host):
	var tree: SceneTree = host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	for i in 48:
		await tree.process_frame
	var scene := EditorInterface.get_edited_scene_root().scene_file_path
	assert(DisplayServer.get_name() != "headless")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 24:
		await tree.process_frame
	assert(host.edit_screen.active)
	host.edit_screen.canvas.grab_focus()
	if scene == "res://examples/Willow/Studio.tscn":
		if not await run_scene(tree, KEY_F5, "res://examples/Mole/Playground.tscn"):
			tree.quit(1)
			return
		EditorInterface.set_main_screen_editor("2D")
		for i in 24:
			await tree.process_frame
		assert(not host.edit_screen.active)
	if not await run_scene(tree, KEY_F6, scene):
		tree.quit(1)
		return
	print("PASS stopped child games with F8")
	tree.quit()
