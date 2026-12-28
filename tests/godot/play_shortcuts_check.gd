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

static func run_scene(tree: SceneTree, code: Key, expected: String):
	assert(not EditorInterface.is_playing_scene())
	if FileAccess.file_exists(RECEIPT):
		assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(RECEIPT)) == OK)
	await press(tree, code)
	var limit := Time.get_ticks_msec() + 18000
	while Time.get_ticks_msec() < limit and not FileAccess.file_exists(RECEIPT):
		await tree.process_frame
	assert(EditorInterface.is_playing_scene() and FileAccess.file_exists(RECEIPT))
	var current := EditorInterface.get_playing_scene()
	var info = JSON.parse_string(FileAccess.get_file_as_string(RECEIPT))
	assert(info is Dictionary and info.path == expected and info.pid != OS.get_process_id(), str([current, info]))
	print("PASS ", OS.get_keycode_string(code), " launched ", current, " ", info)
	await press(tree, KEY_F8)
	limit = Time.get_ticks_msec() + 8000
	while EditorInterface.is_playing_scene() and Time.get_ticks_msec() < limit:
		await tree.process_frame
	assert(not EditorInterface.is_playing_scene())
	for i in 20:
		await tree.process_frame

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
		await run_scene(tree, KEY_F5, "res://examples/Mole/Playground.tscn")
		EditorInterface.set_main_screen_editor("2D")
		for i in 24:
			await tree.process_frame
		assert(not host.edit_screen.active)
	await run_scene(tree, KEY_F6, scene)
	print("PASS stopped child games with F8")
	tree.quit()
