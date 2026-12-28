@tool
extends RefCounted

## Author one scene using the visible controls and window-level events.
const Events = preload("window_gesture_check.gd")
const UI = preload("edit20_palette_check.gd")
const L10n = preload("res://addons/atelier/editor/localization.gd")
const Proof = preload("window_artist_data.gd")

static func click(at: Vector2, shift := false):
	Events.button(at, true, MOUSE_BUTTON_LEFT, 0, shift)
	Events.button(at, false, MOUSE_BUTTON_LEFT, 0, shift)

static func drag(at: Vector2, end: Vector2):
	Events.button(at, true)
	Events.motion(at, end)
	Events.button(end, false)

static func tool(h, id: String):
	var w = h.edit_screen
	var tree = h.get_tree()
	var button: Button = w.palette_buttons[id]
	var view = w.category
	await UI.click_button(tree, button, w.palette_scroll)
	assert(w.category == view and w.tool_palette.groups[button.family].face == button, id)
	assert(w.mode == id, str([id, w.mode, h.workspace.layers.status.text]))

static func action(tree, panel: Control, label: String):
	for node in panel.find_children("*", "Button", true, false):
		if node.text == label and node.is_visible_in_tree():
			await UI.click_button(tree, node)
			return
	assert(false, "Missing control " + label)

static func outline_box(h, art) -> Rect2:
	var s = art.document.shapes[0]
	var points: PackedVector2Array = h.canvas_for(art) * s.matrix * art.free_contour(s)
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	box.position += h.edit_screen.canvas.global_position
	return box

static func manual_outline(h, rect, start: Vector2, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var bar = w.toolbar_view
	var weights = h.weights
	var version := history.get_version()
	var before := history.get_current_action()
	var source = Events.snapshot(rect)
	for command in ["escape", "undo", "done"]:
		await UI.click_button(tree, bar.more)
		await UI.click_button(tree, weights.draft_button, bar.page_details[weights.panel])
		assert(not bar.popup.visible and w.canvas.has_focus() and weights.draft_button.button_pressed)
		click(start)
		click(start + Vector2(170, 0))
		await UI.frames(tree, 5)
		assert(w.gesture_active() and weights.draft.size() == 2)
		var boundary = weights.draft.duplicate()
		var view := "draw" if w.category == "motion" else "motion"
		await UI.click_button(tree, w.category_buttons[view], w.category_scroll)
		assert(w.category == view and w.mode == "weights" and weights.target == rect and weights.draft == boundary)
		if command == "done":
			var help = weights.hint.text
			await UI.click_button(tree, w.done_button, w.exit_scroll)
			assert(w.gesture_active() and weights.draft == boundary and weights.hint.text != help)
			assert(history.get_version() == version and not rect.field)
		click(start + Vector2(170, 140))
		assert(weights.draft.size() == 3)
		if command == "done":
			click(start + Vector2(0, 140))
			var outline = weights.draft.duplicate()
			await UI.click_button(tree, w.done_button, w.exit_scroll)
			assert(w.mode == "pick" and rect.field and outline.size() == 4 and rect.field.rest == outline)
			assert(history.get_current_action() == before + 1 and not w.gesture_active())
			Events.key(KEY_Z, true)
			await UI.frames(tree, 8)
			assert(history.get_current_action() == before and not rect.field and rect.skin_data.is_empty())
			await tool(h, "weights")
		else:
			Events.key(KEY_Z if command == "undo" else KEY_ESCAPE, command == "undo")
			await UI.frames(tree, 5)
		assert(not w.gesture_active() and weights.draft.is_empty() and not weights.draft_button.button_pressed)
		assert(history.get_version() == version and not rect.field and rect.skin_data.is_empty())
		assert(Events.snapshot(rect) == source and w.mode == "weights")
	print("PASS Manual Mesh keeps the draft across views, Esc and Ctrl+Z cancel only the outline")
	print("PASS Done keeps an incomplete outline editable, commits four vertices once and allows exact Undo")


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
	var w = h.edit_screen
	var c = w.canvas
	if root.scene_file_path == Proof.OUT:
		var reopened := Proof.new(root)
		assert(w.active and c.rendered_ids.has(reopened.ink.get_instance_id()))
		assert(c.rendered_ids.has(reopened.mesh.get_instance_id()) and reopened.ink.driven.is_empty())
		print("PASS reopened all four drawings in Edit with source IDs, both tangents, bone, weights, effects and motor")
		tree.quit()
		return
	assert(root.get_child_count() == 0 and root.scene_file_path == "res://Workshop.tscn")
	EditorInterface.save_scene_as(Proof.OUT, false)
	await UI.frames(tree, 8)
	assert(root.scene_file_path == Proof.OUT)
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))

	await UI.click_button(tree, h.workspace.layers.edit_new)
	if w.mode != "pen":
		await tool(h, "pen")
	var art = h.chosen
	var origin = c.global_position + Vector2(260, 205)
	for delta in [Vector2.ZERO, Vector2(150, 45), Vector2(290, 0), Vector2(325, 142)]:
		var at = origin + delta
		drag(at, at + Vector2(24, 15))
	Events.key(KEY_ENTER)
	await UI.frames(tree, 5)
	var drawing = Events.snapshot(art)
	assert(drawing.size() == 1 and drawing[0][1].size() == 4)
	print("PASS Window artist starts from an empty scene and inks a new four-anchor layer")

	await tool(h, "chain")
	var p0 = origin + Vector2(0, 140)
	var p1 = p0 + Vector2(115, 0)
	var p2 = p1 + Vector2(105, -25)
	drag(p0, p1)
	click(p2)
	Events.key(KEY_ENTER)
	await UI.frames(tree, 4)
	assert(h.rig.bones().size() == 2)
	var tip = h.rig.bones()[1]
	await tool(h, "pick")
	var first = art.document.shapes[0]
	var hit = c.global_position + h.canvas_for(art) * first.curve.get_point_position(0)
	click(hit)
	await UI.frames(tree, 4)
	assert(h.chosen == art and h.picking.roots == [art])
	await tool(h, "bind")
	click(p1.lerp(p2, 0.5))
	await UI.frames(tree, 5)
	assert(art.driver == tip and Events.snapshot(art) == drawing)
	print("PASS Window chain and direct rigid binding leave the authored handles untouched")

	await tool(h, "warp")
	var warp = h.warp_tool
	assert(warp.active and art.warp and art.driver == tip)
	var original = art.warp.grid.duplicate(true)
	var before = history.get_current_action()
	var at = c.global_position + warp.points()[4]
	var release = at + Vector2(20, -14)
	Events.button(at, true)
	assert(warp.index == 4)
	Events.motion(at, release)
	Events.wheel(c, release, MOUSE_BUTTON_WHEEL_UP)
	Events.wheel(c, release, MOUSE_BUTTON_WHEEL_DOWN)
	Events.button(release, false)
	await UI.frames(tree, 6)
	var edited = art.warp.grid.duplicate(true)
	assert(original != edited and history.get_current_action() == before + 1 and art.driver == tip)
	Events.key(KEY_Z, true)
	await UI.frames(tree, 5)
	assert(art.warp.grid == original and history.get_current_action() == before)
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 6)
	assert(art.warp.grid == edited and Events.snapshot(art) == drawing)
	print("PASS Window Warp with held zoom, Undo and Redo keeps rigid binding and the source curve")

	await tool(h, "rectangle")
	var start = c.global_position + Vector2(680, 180)
	drag(start, start + Vector2(170, 140))
	await UI.frames(tree, 6)
	var rect = h.chosen
	assert(rect != art and rect.document.shapes[0].closed and art.driver == tip)
	var source = Events.snapshot(rect)
	# A new independent drawing is selected as a layer, ready for Mesh.
	assert(not h.picking.path_intent() and h.picking.roots == [rect])
	await tool(h, "weights")
	var weights = h.weights
	assert(weights.target == rect and weights.panel.is_visible_in_tree())
	await manual_outline(h, rect, start, history)
	await UI.more_action(tree, w, weights.panel, L10n.pair("4 угла", "4 corners"))
	assert(rect.field and rect.field.rest.size() == 4 and rect.field.maps.size() == 2, weights.hint.text)
	var skin = rect.skin_data.duplicate(true)
	await UI.click_button(tree, weights.points.button)
	assert(weights.points.button.button_pressed)
	at = c.global_position + weights.xf() * rect.field.posed[0]
	before = history.get_current_action()
	drag(at, at + Vector2(9, -6))
	await UI.frames(tree, 6)
	assert(rect.skin_data != skin and history.get_current_action() == before + 1 and Events.snapshot(rect) == source)
	var changed = rect.skin_data.duplicate(true)
	Events.key(KEY_Z, true)
	await UI.frames(tree, 6)
	assert(rect.skin_data == skin)
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 6)
	assert(rect.skin_data == changed)
	print("PASS Window builds a two-bone mesh and edits a rest handle with one Undo and Redo")
	await tool(h, "rectangle")
	var first_box := outline_box(h, rect)
	var near := Vector2(first_box.end.x + 25, first_box.position.y)
	drag(near, near + first_box.size)
	await UI.frames(tree, 6)
	var neighbor = h.chosen
	assert(neighbor != rect and neighbor.document.shapes[0].closed)
	await tool(h, "joins")
	var joins = h.joins
	var plain = neighbor.contour(neighbor.document.shapes[0])
	var right_box := outline_box(h, neighbor)
	first_box = outline_box(h, rect)
	var right := Vector2(right_box.position.x, right_box.get_center().y)
	var left := Vector2(first_box.end.x, first_box.get_center().y)
	before = history.get_current_action()
	for cancel in [true, false]:
		await UI.click_button(tree, joins.edge_pick)
		assert(w.commands.stitch_edges.button_pressed and w.commands.stitch_edges.is_visible_in_tree())
		assert(not w.commands.joins.button_pressed)
		click(right)
		click(left)
		assert(joins.preview_ready() and joins.pair(1)[0] == rect, joins.status.text)
		if cancel:
			Events.key(KEY_ESCAPE)
			await UI.frames(tree, 6)
			assert(neighbor.seam_rules.is_empty() and history.get_current_action() == before and not joins.preview)
		else:
			await action(tree, joins, L10n.t("Сохранить стык"))
	assert(neighbor.seam_rules.size() == 1 and neighbor.seam_guides[0] == rect, joins.status.text)
	assert(neighbor.contour(neighbor.document.shapes[0]) != plain and history.get_current_action() == before + 1)
	print("PASS Window edge pick cancels without a command and commits a live seam on the second try")

	await tool(h, "pick")
	await UI.click_button(tree, h.workspace.layers.edit_new)
	if w.mode != "pen":
		await tool(h, "pen")
	var thread = h.chosen
	first_box = outline_box(h, rect)
	var center := first_box.get_center()
	for x in [-152, -48, 48, 152]:
		click(center + Vector2(x, 0))
	Events.key(KEY_ENTER)
	await UI.frames(tree, 6)
	assert(thread != neighbor and thread.document.shapes.size() == 1)
	var path = thread.document.shapes[0]
	await tool(h, "patch")
	var patch = h.patch_tool
	assert(patch.ink == thread)
	await UI.click_button(tree, patch.pick_mask)
	click(outline_box(h, rect).get_center() + Vector2(0, -30))
	await UI.frames(tree, 4)
	assert(patch.valid(), patch.hint.text)
	await UI.click_button(tree, patch.brush)
	center = outline_box(h, rect).get_center()
	drag(center - Vector2(40, 0), center + Vector2(40, 0))
	await UI.frames(tree, 4)
	assert(thread.patch_mask == rect and not thread.patch_rule.spans.is_empty(), patch.hint.text)
	print("PASS Window AutoPatch picks a mask and paints the overlapping stroke")
	await preload("workspace_actions_check.gd").tool(h, "soft")
	assert(w.mode == "fx" and h.workspace.desk.fx_mode == 3)
	assert(not h.workspace.desk.part[3].is_visible_in_tree())
	var soft = h.influences.soft
	await UI.click_button(tree, soft.active)
	assert(thread.dynamic(path) and soft.grab.button_pressed)
	var body = thread.body_for(path)
	var free = body.mobility.find(Array(body.mobility).max())
	at = c.global_position + h.canvas_for(thread) * path.matrix * body.p[free]
	Events.button(at, true)
	assert(body.held >= 0)
	Events.motion(at, at + Vector2(11, 24))
	await UI.frames(tree, 6)
	Events.button(at + Vector2(11, 24), false)
	assert(body.held == -1)
	print("PASS Window Soft path is enabled and released on the masked stroke")
	await tool(h, "pick")
	await tool(h, "motors")
	var motors = h.motors
	assert(motors.is_visible_in_tree() and motors.picked >= 0)
	var entry = motors.entries[motors.picked]
	assert(entry.kind == "warp" and entry.node == art, str([entry.kind, entry.node]))
	for item in [motors.names, motors.assign_button, motors.all_auto]:
		assert(h.workspace.bottom_view.get_global_rect().encloses(item.get_global_rect()), str(item))
	await UI.click_button(tree, motors.assign_button)
	assert(motors.owner_motor and motors.owner_motor.motors.size() == 1)
	await UI.click_button(tree, motors.all_auto)
	assert(motors.owner_motor.auto_motors and art.driver == tip and rect.skin_data == changed)
	await UI.click_button(tree, w.end_motion_button)
	assert(Events.snapshot(art) == drawing and Events.snapshot(rect) == source)
	print("PASS Window Motion assigns an automatic Warp motor without changing the source or mesh")
	Proof.record(root, [art, rect, neighbor, thread], [drawing, source, Events.snapshot(neighbor), Events.snapshot(thread)])
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		# The dummy renderer has no texture for Godot's scene thumbnail.
		EditorInterface.save_scene_as(Proof.OUT, false)
	else:
		Events.key(KEY_S, true)
	await UI.frames(tree, 20)
	var readback = ResourceLoader.load(Proof.OUT, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert(readback and readback.get_state().get_node_count() > 5)
	print("PASS Window %s writes the edited scene" % ("save_scene_as" if headless else "Ctrl+S"))
	tree.quit()
