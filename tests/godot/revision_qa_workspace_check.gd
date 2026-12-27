@tool
extends RefCounted

const InputDriver = preload("xy_pin_check.gd")
const History = preload("native_history_check_helper.gd")

static func check(host):
	var tree = host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	EditorInterface.set_main_screen_editor("Edit")
	await InputDriver.frames(tree, 45)
	var root = EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path == "res://Workshop.tscn" and host.edit_screen.active)

	var edit = host.edit_screen
	var canvas = edit.canvas
	edit.show_category("draw")
	edit.choose("rectangle")
	var start = canvas.global_position + Vector2(150, 135)
	var finish = start + Vector2(100, 85)
	InputDriver.drag(tree, start, finish)
	await InputDriver.frames(tree)
	var artwork = host.chosen
	assert(is_instance_valid(artwork) and artwork in host.picking.artwork())
	assert(artwork.document.shapes.size() == 1)
	var document = artwork.document
	var point_ids = document.shapes[0].point_ids.duplicate()
	var camera = canvas.camera()
	# Tool rows can move the canvas origin. Keep artwork fixed in viewport pixels.
	var viewport_camera = canvas.get_global_transform_with_canvas() * camera
	var history = host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	var committed = history.get_version()

	host.picking.select_nodes([artwork])
	for category in ["rig", "deform", "motion", "draw"]:
		edit.show_category(category)
		await InputDriver.frames(tree)
		assert(EditorInterface.get_selection().get_selected_nodes() == [artwork])
		assert(host.chosen == artwork)
		assert((canvas.get_global_transform_with_canvas() * canvas.camera()).is_equal_approx(viewport_camera), category)
		assert(artwork.document == document and history.get_version() == committed)
	assert(canvas.camera().is_equal_approx(camera))
	print("PASS Revision workspace keeps selected art, viewport transform and history across category changes")

	edit.choose("rectangle")
	var next = start + Vector2(180, 0)
	InputDriver.mouse(tree, next, true)
	var movement = InputEventMouseMotion.new()
	movement.position = next + Vector2(95, 70)
	movement.global_position = movement.position
	movement.relative = Vector2(95, 70)
	movement.button_mask = MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(movement, true)
	assert(edit.gesture_active())
	edit.cancel_gestures(false)
	InputDriver.mouse(tree, movement.position, false)
	await InputDriver.frames(tree)
	assert(not edit.gesture_active())
	assert(host.picking.artwork() == [artwork])
	assert(artwork.document == document and history.get_version() == committed)
	assert(canvas.camera().is_equal_approx(camera))
	print("PASS Revision cancellation drops live drawing and leaves selection camera and history intact")

	assert(History.native(edit))
	await InputDriver.frames(tree)
	assert(not artwork.is_inside_tree() and host.picking.artwork().is_empty())
	assert(History.native(edit, true))
	await InputDriver.frames(tree)
	assert(artwork.is_inside_tree() and host.picking.artwork() == [artwork])
	assert(artwork.document.shapes[0].point_ids == point_ids)
	print("PASS Revision native Undo and Redo restore exactly one drawing with stable point IDs")
	tree.quit()
