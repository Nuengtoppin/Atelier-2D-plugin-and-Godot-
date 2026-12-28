@tool
extends RefCounted

## Use the native layer Tree, the Motion group and the actual HSlider. A
## cancelled drag can still receive a final motion and release from Godot.
const Events = preload("window_gesture_check.gd")
const UI = preload("edit20_palette_check.gd")
const Layers = preload("layer_stack_check.gd")

static func begin(tree, slider: HSlider) -> Vector2:
	assert(slider.is_visible_in_tree() and slider.editable)
	var p := slider.get_global_rect().get_center()
	Events.button(p, true)
	await UI.frames(tree, 3)
	var at := p + Vector2(32, 0)
	Events.motion(p, at)
	await UI.frames(tree, 3)
	return at

static func release(tree, at: Vector2):
	var next := at + Vector2(13, 0)
	Events.motion(at, next)
	Events.button(next, false)
	await UI.frames(tree, 6)

static func check_shared(tree, desk, history: UndoRedo):
	assert(desk.shared_widgets.size() == 1)
	var source = desk.shared_widgets.keys()[0]
	var slider: HSlider = desk.shared_widgets[source][1]
	var original: float = source.value
	var version := history.get_version()
	var action := history.get_current_action()
	var at := await begin(tree, slider)
	assert(desk.shared_drag.source == source and not is_equal_approx(source.value, original))
	Events.key(KEY_ESCAPE)
	await UI.frames(tree, 3)
	assert(desk.shared_drag.is_empty() and is_equal_approx(source.value, original))
	await release(tree, at)
	assert(is_equal_approx(source.value, original) and is_equal_approx(slider.value, original))
	assert(history.get_version() == version and history.get_current_action() == action)
	print("PASS cancelling a shared slider restores both the dock and the Figure source")
	at = await begin(tree, slider)
	await release(tree, at)
	var posed: float = source.value
	assert(not is_equal_approx(posed, original) and history.get_current_action() == action + 1)
	Events.key(KEY_Z, true)
	await UI.frames(tree, 6)
	assert(history.get_current_action() == action and is_equal_approx(source.value, original))
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 6)
	assert(history.get_current_action() == action + 1 and is_equal_approx(source.value, posed))
	print("PASS shared parameter commit changes one native history action")

static func check_save(tree, history: UndoRedo, keys, desk, track, slider: HSlider):
	var original: float = desk.raw(track)
	var version := history.get_version()
	var action := history.get_current_action()
	var at := await begin(tree, slider)
	assert(keys.scrub and not is_equal_approx(desk.raw(track), original))
	var target: Node = keys.scrub_node
	var prop: String = keys.scrub_prop
	var raw: float = keys.initial
	var path := EditorInterface.get_edited_scene_root().get_path_to(target)
	var filename := "res://tests/proof/Window%s.tscn" % ("Manual" if track.manual else "Bone")
	EditorInterface.save_scene_as(filename, false)
	await UI.frames(tree, 5)
	await release(tree, at)
	assert(not keys.scrub and desk.drag.is_empty() and is_equal_approx(desk.raw(track), original))
	var scene: PackedScene = ResourceLoader.load(filename, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
	var reopened := scene.instantiate()
	assert(is_equal_approx(reopened.get_node(path).get(prop), raw))
	reopened.free()

	at = await begin(tree, slider)
	var external: float = -17.0 if track.manual else deg_to_rad(-17.0)
	target.set(prop, external)
	await release(tree, at)
	assert(not keys.scrub and desk.drag.is_empty() and is_equal_approx(target.get(prop), external))
	assert(history.get_version() == version and history.get_current_action() == action)
	target.set(prop, raw)
	keys.refresh()
	await UI.frames(tree, 6)
	print("PASS saving cancels the slider, and a later external edit wins over pending motion")

static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	Input.use_accumulated_input = false
	await UI.frames(tree, 48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 24)
	var root = EditorInterface.get_edited_scene_root()
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var desk = h.workspace.desk
	var w = h.edit_screen
	var shared: bool = root.scene_file_path.ends_with("ParameterStudio.tscn")
	var path := "Figure/tie/Tie/Blade/Light"
	if not shared:
		path = "Figure/Flower/Petal" if root.scene_file_path.ends_with("Petals.tscn") else "Figure/Bend/Ribbon"
	var art = root.get_node(path)
	await Layers.click_row(tree, h.workspace.layers, art)
	await UI.frames(tree, 8)
	assert(h.chosen == art)
	var before := history.get_version()
	var preset = w.category
	var tool = w.mode
	var parameters: Button = w.palette_buttons["parameters"]
	await UI.click_button(tree, parameters, w.palette_scroll)
	await UI.frames(tree, 20)
	assert(w.tool_palette.groups.motion.preferred == parameters)
	assert(desk.dock.is_visible_in_tree() and h.chosen == art)
	assert(w.category == preset and w.mode == tool and history.get_version() == before)
	if shared:
		await check_shared(tree, desk, history)
		tree.quit()
		return
	assert(not desk.visible_tracks.is_empty())
	var track = desk.visible_tracks[0]
	assert(track.node == art)
	var slider: HSlider = desk.widgets[track.key][1]
	var original: float = desk.raw(track)
	var saved := Events.snapshot(art)
	var action := history.get_current_action()
	var version := history.get_version()
	for interrupt in ["escape", "undo", "redo", "focus"]:
		var at := await begin(tree, slider)
		assert(h.keys.scrub and desk.drag == track.key and not is_equal_approx(desk.raw(track), original))
		assert(h.keys.scrub_node == (track.node if track.manual else h.keys.bone))
		match interrupt:
			"escape": Events.key(KEY_ESCAPE)
			"undo": Events.key(KEY_Z, true)
			"redo": Events.key(KEY_Z, true, true)
			"focus": slider.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		await UI.frames(tree, 3)
		assert(not h.keys.scrub and desk.drag.is_empty() and is_equal_approx(desk.raw(track), original), interrupt)
		await release(tree, at)
		assert(is_equal_approx(desk.raw(track), original) and is_equal_approx(slider.value, original))
		assert(history.get_version() == version and history.get_current_action() == action)
		assert(Events.snapshot(art) == saved)
	print("PASS Window parameter Escape, Undo, Redo and focus loss restore the source and reject late events")
	await check_save(tree, history, h.keys, desk, track, slider)
	var at := await begin(tree, slider)
	await release(tree, at)
	var posed: float = desk.raw(track)
	assert(not h.keys.scrub and desk.drag.is_empty() and not is_equal_approx(posed, original))
	assert(history.get_current_action() == action + 1 and Events.snapshot(art) == saved)
	Events.key(KEY_Z, true)
	await UI.frames(tree, 6)
	assert(history.get_current_action() == action and is_equal_approx(desk.raw(track), original))
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 6)
	assert(history.get_current_action() == action + 1 and is_equal_approx(desk.raw(track), posed))
	print("PASS native parameter slider commits one pose and restores it with Undo and Redo")
	tree.quit()
