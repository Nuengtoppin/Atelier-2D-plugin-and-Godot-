@tool
extends RefCounted

const UI = preload("edit20_palette_check.gd")
const L = preload("res://addons/atelier/editor/localization.gd")


static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1280, 720)
	await UI.frames(tree, 45)
	var root = EditorInterface.get_edited_scene_root()
	var stem = root.get_node("daisy/Daisy/Stalk")
	var baseline = stem.skin_data.duplicate(true)
	var manager = h.get_undo_redo()
	var history = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var version = history.get_version()
	var a = h.weights
	var handles = a.cage_pose.handles
	var native := {}
	for item in [a.exact.mode, handles.level, handles.radius, handles.strength, handles.falloff]:
		native[item] = [item.get_parent(), item.get_index(), item.custom_minimum_size]
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 22)
	var w = h.edit_screen
	var bar = w.toolbar_view
	h.focus(stem)
	await UI.frames(tree)
	await UI.click_button(tree, w.category_buttons.draw, w.category_scroll)
	await UI.click_button(tree, w.commands.weights, w.palette_scroll)
	assert(a.target == stem and stem.field and a.channel.item_count >= 2)
	var modes = [a.paint, a.points.button, a.cage_pose.button, a.exact.mode]
	for tool in [a.paint, a.cage_pose.button, a.points.button, a.paint, a.exact.mode]:
		await UI.click_button(tree, tool, bar.scroll)
		assert(w.mode == "weights" and w.category == "draw" and w.commands.weights.button_pressed)
		assert(modes.filter(func(b): return b.button_pressed) == [tool])
		assert(h.brush_quick.bar.is_visible_in_tree() == (tool == a.paint))
		assert(not a.radius.is_visible_in_tree() and not a.power.is_visible_in_tree())
		assert(handles.level.is_visible_in_tree() == (tool == a.cage_pose.button))
		assert(a.exact.panel.is_visible_in_tree() == (tool == a.exact.mode))
		assert(not h.workspace.bottom_view.get_h_scroll_bar().visible)
		var expected := L.t("Веса")
		if tool == a.cage_pose.button:
			expected = L.pair("Поза", "Pose")
			await UI.click_button(tree, handles.level, bar.scroll)
			await UI.select_item(tree, handles.level.get_popup(), handles.FRAME)
			assert(handles.level.selected == handles.FRAME and not handles.radius.editable)
		elif tool == a.points.button:
			expected = L.pair("Основа", "Base")
		elif tool == a.paint:
			assert(h.brush_quick.radius_source == a.radius and h.brush_quick.power_source == a.power)
			# A fresh manual mesh is unavailable on an already weighted layer.
			await UI.click_button(tree, a.draft_button, h.workspace.bottom_view)
			assert(not a.draft_button.button_pressed and a.paint.button_pressed and a.hint.text != "")
		assert(bar.target.text == expected, str([tool.text, bar.target.text]))
		assert(stem.skin_data == baseline and history.get_version() == version)
	print("PASS Mesh keeps a single active modifier and correct write target across brush, pose, rest and numeric weights")
	await UI.click_button(tree, w.done_button, w.exit_scroll)
	await UI.frames(tree)
	assert(w.mode == "pick" and not a.editing() and stem.skin_data == baseline)
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree, 15)
	for item in native:
		assert([item.get_parent(), item.get_index(), item.custom_minimum_size] == native[item])
	assert(a.radius.visible and a.power.visible and a.pose_button.visible)
	assert(history.get_version() == version and not w.active)
	print("PASS Mesh returns the original controls to the native panel without a scene edit")
	tree.quit()
