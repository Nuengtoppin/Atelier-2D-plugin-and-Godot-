@tool
extends RefCounted

## A blank Workshop, routed menu/Window input and native history. No fixtures
## are written to the source checkout by the isolated runner.
const Events = preload("window_gesture_check.gd")
const UI = preload("edit20_palette_check.gd")
const Contour = preload("res://addons/atelier/editor/contour.gd")
const L = preload("res://addons/atelier/editor/localization.gd")
const Inspector = preload("edit21_inspector_check.gd")


static func tool(h, id: String):
	var w = h.edit_screen
	var preset: String = w.category
	var command = w.commands[id]
	await UI.click_button(h.get_tree(), command, w.palette_scroll)
	assert(w.category == preset, id)
	UI.check_face(command)


static func option(h, control: OptionButton, index: int, clip: Control = null):
	var tree = h.get_tree()
	await UI.click_button(tree, control, clip)
	await UI.select_item(tree, control.get_popup(), index)
	assert(control.selected == index, str([control, index, control.selected]))


static func click(p: Vector2, shift := false):
	Events.button(p, true, MOUSE_BUTTON_LEFT, 0, shift)
	Events.button(p, false, MOUSE_BUTTON_LEFT, 0, shift)


static func double_click(p: Vector2):
	var event := InputEventMouseButton.new()
	event.position = p
	event.global_position = p
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.double_click = true
	event.pressed = true
	Input.parse_input_event(event)
	Events.button(p, false)


static func drag(at: Vector2, to: Vector2):
	Events.button(at, true)
	Events.motion(at, to)
	Events.button(to, false)


static func point(h, art, path: int, index: int) -> Vector2:
	var s = art.document.shapes[path]
	return h.edit_screen.canvas.global_position + h.canvas_for(art) * s.matrix * s.curve.get_point_position(index)


static func paths(art) -> Array:
	return art.document.shapes.map(func(s): return [s.svg_id, s.point_ids.duplicate(), s.fill, s.stroke, s.width])


static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	Input.use_accumulated_input = false
	await UI.frames(tree, 50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 24)
	var root = EditorInterface.get_edited_scene_root()
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	assert(root.get_child_count() == 0 and root.scene_file_path == "res://Workshop.tscn")
	var art = await draw_layer(h, history)
	await paint_path(h, art, history)
	await inspect_paths(h, art, history)
	await inspect_influences(h, art, history)
	await edit_nodes(h, art, history)
	var first_paths := paths(art)
	var second = await use_presets(h, art, history)
	await stitch_paths(h, art, second, history)
	var track_id = await shape_key(h, second, history)
	await seam_and_key(h, art, second, history)
	await save_and_reload(h, art, second, history, track_id, first_paths)
	tree.quit()


static func draw_layer(h, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	await UI.click_button(tree, h.workspace.layers.edit_new)
	var art = h.chosen
	assert(w.active and art.document.shapes.is_empty())
	var origin: Vector2 = c.global_position + Vector2(148, 106)
	var figure = art.figure
	var children: int = figure.get_child_count()
	for id in ["pen", "outline", "form"]:
		var version: int = history.get_version()
		await tool(h, "pen" if id == "pen" else "form")
		assert(w.mode == "pen" and h.pen.target == art)
		if id == "pen":
			assert(h.pen.creation_kind == "")
		else:
			assert(h.pen.creation_kind in ["outline","form"] and w.commands.form.button_pressed)
			assert(h.pen.fill_switch.is_visible_in_tree() and not h.pen.fill_switch.disabled)
			if h.pen.fill_switch.button_pressed != (id == "form"):
				await UI.click_button(tree, h.pen.fill_switch, w.toolbar_view.scroll)
			assert(h.pen.fill_switch.button_pressed == (id == "form"))
		assert(figure.get_child_count() == children and history.get_version() == version)
		var start := origin + Vector2(0, 154 * art.document.shapes.size())
		for delta in [Vector2.ZERO, Vector2(164, 0), Vector2(284, 65), Vector2(62, 92)]:
			click(start + delta)
		await UI.frames(tree, 4)
		await UI.click_button(tree, w.pen_finish, w.exit_scroll)
		if id=="pen":await tool(h,"pick")
		assert(w.mode == "pick" and h.chosen == art)
		var s = art.document.shapes.back()
		assert(Contour.count(s) == 4 and s.closed == (id != "pen"))
		assert((s.fill.a > 0) == (id == "form"))
	assert(art.document.shapes.size() == 3 and figure.get_child_count() == children)
	var original := paths(art)
	assert(original[0][0] != original[1][0] and original[1][0] != original[2][0])
	print("PASS one closed-path command draws Outline and Shape with the fill switch, one layer and no Undo on entry")
	return art


static func paint_path(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var original := paths(art)
	await option(h, w.targets, 1, w.toolbar_view.scroll)
	click(point(h, art, 2, 1))
	await UI.frames(tree, 8)
	assert(h.picking.path_primary().id == original[2][0] and h.pen.style_target() == art.document.shapes[2])
	var defaults = h.pen.brush.duplicate(true)
	var action: int = history.get_current_action()
	await option(h, w.strip.channel, 0, w.toolbar_view.palette)
	await UI.click_button(tree, w.strip.colors[5], w.toolbar_view.palette)
	assert(art.document.shapes[2].fill == Color("ce3548") and history.get_current_action() == action + 1)
	await tool(h, "stroke")
	assert(w.strip.channel.selected == 1)
	await UI.click_button(tree, w.strip.colors[13], w.toolbar_view.palette)
	assert(art.document.shapes[2].stroke == Color("3478df") and history.get_current_action() == action + 2)
	assert(h.pen.brush == defaults and paths(art).slice(0, 2) == original.slice(0, 2))
	assert(paths(art)[2].slice(0, 2) == original[2].slice(0, 2))
	var recolored := paths(art)
	await tool(h, "gradient")
	await UI.select_item(tree, w.strip.kind.get_popup(), 1)
	assert(art.document.shapes[2].stroke_gradient and history.get_current_action() == action + 3)
	await UI.click_button(tree, w.undo_button, w.category_scroll)
	assert(not art.document.shapes[2].stroke_gradient and paths(art) == recolored)
	await UI.click_button(tree, w.undo_button, w.category_scroll)
	await UI.click_button(tree, w.undo_button, w.category_scroll)
	assert(history.get_current_action() == action and paths(art) == original)
	await UI.click_button(tree, w.redo_button, w.category_scroll)
	await UI.click_button(tree, w.redo_button, w.category_scroll)
	assert(paths(art) == recolored and history.get_current_action() == action + 2)
	print("PASS selected Fill, Stroke and Gradient update only the addressed path, defaults and other IDs exact after Undo and Redo")


static func show_inspector(h):
	var dock: Node = EditorInterface.get_inspector()
	while dock and not dock is EditorDock:
		dock = dock.get_parent()
	assert(dock is EditorDock)
	dock.make_visible()
	await UI.frames(h.get_tree(), 15)
	assert(EditorInterface.get_inspector().is_visible_in_tree())


static func check_summary(w, text: String):
	assert(not w.style_slot.visible and w.toolbar_view.target.text.ends_with(" 2"))
	assert(text.count(L.pair("различается", "varies")) == 2, text)
	assert(text.contains(L.pair("Базовая толщина", "Base width") + " · 4.0 px"), text)


static func inspect_paths(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var version := history.get_version()
	var original := paths(art)
	click(point(h, art, 0, 1))
	await UI.frames(tree, 6)
	click(point(h, art, 2, 1), true)
	await show_inspector(h)
	var panel = Inspector.panel(h, art)
	assert(panel and panel.style_apply.disabled and not panel.style_box.visible)
	assert(h.picking.selected_paths().map(func(row): return row.id) == [original[0][0], original[2][0]])
	check_summary(w, panel.note.text)
	var alpha = h.workspace.layers.opacity
	assert(alpha.empty.is_visible_in_tree() and not alpha.number.is_visible_in_tree())
	assert(not alpha.slider.is_visible_in_tree() and not alpha.empty.tooltip_text.is_empty())
	assert(w.commands.keys.disabled and not w.unavailable("keys").is_empty())
	h.workspace.run("keys")
	assert(w.mode == "pick" and h.picking.selected_paths().size() == 2 and not h.keys.panel.is_visible_in_tree())
	click(point(h, art, 2, 1))
	await UI.frames(tree, 10)
	panel = Inspector.panel(h, art)
	assert(panel and not panel.style_apply.disabled and panel.style_box.visible)
	assert(panel.stroke.color == original[2][3] and h.pen.stroke.color == panel.stroke.color)
	assert(w.style_slot.visible and history.get_version() == version and paths(art) == original)
	print("PASS Shift-selected paths show common and mixed paint in the native Inspector, single-path fields return without an edit")
	await tool(h, "keys")
	var key = h.keys
	assert(w.mode == "keys" and key.track.selected == 2 and key.shape == art.document.shapes[2])
	assert(key.track.is_visible_in_tree() and w.toolbar_view.scroll.is_ancestor_of(key.track))
	assert(not h.workspace.desk.topic.get_parent().is_visible_in_tree() and w.end_key_button.is_visible_in_tree())
	await option(h, key.track, 1, w.toolbar_view.scroll)
	assert(key.shape == art.document.shapes[1] and h.picking.path_primary().id == original[1][0])
	await UI.click_button(tree, w.end_key_button, w.exit_scroll)
	assert(h.picking.path_primary().id == original[1][0] and w.mode == "pick")
	assert(history.get_version() == version and not w.exit_scroll.visible)
	print("PASS shape key rejects multiple paths, opens the selected third path, keeps explicit second track through exit without Undo")


static func inspect_influences(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var f = h.influences
	var desk = h.workspace.desk
	var scroll = w.toolbar_view.scroll
	var data := Events.snapshot(art)
	var version := history.get_version()
	click(point(h, art, 2, 1), true)
	await UI.frames(tree, 8)
	assert(h.picking.selected_paths().size() == 2)
	await tool(h, "fx")
	assert(f.shape == null and f.shapes.selected == -1 and f.edit.disabled and not f.shapes.text.is_empty())
	assert(f.row.disabled and f.earlier.disabled and f.later.disabled and f.apply_button.disabled)
	await option(h, f.shapes, 2, scroll)
	assert(f.shape == art.document.shapes[2] and h.picking.path_primary().shape == f.shape)
	assert(h.picking.selected_paths().size() == 1 and f.editing())
	var controls := {"soft": f.soft.active, "heat": f.heat.target, "slide": f.guide, "fx": f.row}
	for id in controls:
		await tool(h, id)
		assert(w.mode == "fx" and w.commands[id].is_visible_in_tree() and w.commands[id].button_pressed)
		assert(f.shape == art.document.shapes[2] and h.nodes.active == 2 and f.editing())
		assert(not desk.part[desk.fx_mode].is_visible_in_tree())
		assert(f.hint.get_parent() == w.toolbar_view.footer and f.hint.is_visible_in_tree())
		assert(not w.notice.is_visible_in_tree() and scroll.is_ancestor_of(controls[id]))
		for key in controls:
			assert(controls[key].is_visible_in_tree() == (key == id))
		if id == "heat":
			await UI.click_button(tree, f.heat.button, scroll)
			assert(h.brush_quick.bar.is_visible_in_tree() and not f.heat.radius.is_visible_in_tree())
			assert(h.brush_quick.radius_source == f.heat.radius)
	await option(h, f.shapes, 1, scroll)
	await UI.click_button(tree, w.done_button, w.exit_scroll)
	assert(h.picking.path_primary().shape == art.document.shapes[1] and h.nodes.active == 1)
	assert(w.mode == "pick" and Events.snapshot(art) == data and history.get_version() == version)
	print("PASS Soft, Heat and sliding seam share one path selection and context row, no implicit effect or Undo")


static func shot(tree, name: String):
	if DisplayServer.get_name() != "headless":
		var path := "user://draw_" + TranslationServer.get_tool_locale() + "_" + name + ".png"
		assert(tree.root.get_texture().get_image().save_png(path) == OK)
		print("SHOT ", ProjectSettings.globalize_path(path))


static func verify_first_split(before, after, u: float, xf: Transform2D):
	assert(before.svg_id == after.svg_id and before.point_ids.size()+1 == after.point_ids.size())
	assert(before.point_ids[0] == after.point_ids[0] and before.point_ids.slice(1) == after.point_ids.slice(2))
	var error := 0.0
	for i in 129:
		var t := i/128.0
		var left: Vector2 = before.curve.sample(0,t*u) - after.curve.sample(0,t)
		var right: Vector2 = before.curve.sample(0,u+(1.0-u)*t) - after.curve.sample(1,t)
		error = maxf(error, maxf(xf.basis_xform(left).length(),xf.basis_xform(right).length()))
	assert(error < 0.005, str([u, xf, error]))
	print("SPLIT ", u, " max screen error ", error)


static func node_modifier(h, id: int):
	var tree = h.get_tree()
	var w = h.edit_screen
	var button = w.toolbar_view.modifiers
	var actions = w.tool_palette.actions
	# The Pen last authored path 3. A history or geometry refresh in Nodes
	# must keep path 1's own paint, including while the tip editor is open.
	var path = h.nodes.art.document.shapes[h.nodes.active]
	var pen = h.pen
	assert(pen.style_target() == path)
	assert(pen.fill.color == path.fill and pen.stroke.color == path.stroke and is_equal_approx(pen.width.value, path.width),
		str([id, pen.active, path.svg_id, pen.fill.color, path.fill, pen.stroke.color, path.stroke, pen.width.value, path.width]))
	await UI.click_button(tree, button, w.toolbar_view.scroll)
	var menu = button.get_popup()
	assert(menu.visible and menu.get_item_index(id) >= 0)
	if id == actions.SHARP:
		assert(menu.is_item_disabled(menu.get_item_index(actions.FADE)))
		shot(tree, "node")
	if id == actions.FADE:
		assert(not menu.is_item_disabled(menu.get_item_index(id)))
		shot(tree, "tip-alpha")
	if id == actions.TAPER:
		assert(menu.is_item_disabled(menu.get_item_index(actions.SMOOTH)))
	await UI.select_item(tree, menu, menu.get_item_index(id))


static func node_handles(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var actions = w.tool_palette.actions
	var before = Events.snapshot(art)
	var tokens = art.document.shapes[0].point_ids.duplicate()
	var action = history.get_current_action()
	for control in [w.toolbar_view.modifiers, w.tangent, h.line_style.width_button, h.line_style.button]:
		assert(control.is_visible_in_tree() and w.toolbar_view.scroll.get_global_rect().encloses(control.get_global_rect()),str(control))
	await node_modifier(h, actions.SHARP)
	var s = art.document.shapes[0]
	assert(s.point_ids == tokens and s.curve.get_point_in(1) == Vector2.ZERO and s.curve.get_point_out(1) == Vector2.ZERO)
	assert(Contour.node_mode(s, 1) == 0 and history.get_current_action() == action+1)
	await node_modifier(h, actions.SMOOTH)
	s = art.document.shapes[0]
	assert(s.point_ids == tokens and s.curve.get_point_in(1) != Vector2.ZERO and s.curve.get_point_out(1) != Vector2.ZERO)
	assert(Contour.node_mode(s, 1) == 1 and history.get_current_action() == action+2)
	for i in 2:
		Events.key(KEY_Z, true)
		await UI.frames(tree, 6)
	assert(history.get_current_action() == action and Events.snapshot(art) == before)
	assert(art.document.shapes[0].point_ids == tokens and Contour.node_mode(art.document.shapes[0], 1) == 2)
	await node_modifier(h, actions.EDGES)
	assert(h.line_style.panel.is_visible_in_tree() and h.line_style.section.selected == 1)
	await UI.click_button(tree, h.line_style.button, w.toolbar_view.scroll)
	assert(not h.line_style.panel.visible and history.get_current_action() == action)
	print("PASS node menu creates or clears Bézier handles, keeps IDs, native Undo and selected stroke edges panel")


static func edit_nodes(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	var original := paths(art)
	click(point(h, art, 0, 1))
	await UI.frames(tree, 8)
	assert(h.picking.path_primary().id == original[0][0])
	await tool(h, "nodes")
	assert(h.nodes.active == 0 and h.nodes.art == art)
	var mid := point(h, art, 0, 0).lerp(point(h, art, 0, 1), 0.5)
	var bent := mid + Vector2(0, 40)
	var action := history.get_current_action()
	drag(mid, bent)
	await UI.frames(tree, 5)
	var first = art.document.shapes[0]
	assert((c.global_position + h.nodes.matrix() * first.curve.sample(0, 0.5)).distance_to(bent) < 0.1)
	assert(history.get_current_action() == action + 1 and first.point_ids == original[0][1])
	double_click(bent)
	await UI.frames(tree, 6)
	var split = art.document.shapes[0]
	assert(split.curve.point_count == 5 and history.get_current_action() == action + 2)
	verify_first_split(first, split, 0.5, h.nodes.matrix())
	for token in original[0][1]:
		assert(split.point_ids.has(token))
	var new_token: String = split.point_ids[1]
	assert(not original[0][1].has(new_token))
	click(point(h, art, 0, 1))
	await UI.frames(tree, 6)
	await option(h, w.tangent, 2, w.toolbar_view.scroll)
	assert(Contour.node_mode(art.document.shapes[0], 1) == 2 and history.get_current_action() == action + 3)
	assert(art.document.shapes[0].point_ids == split.point_ids)
	print("PASS real segment bend, double-click insert and symmetric tangent retain all original anchor identities")
	await node_handles(h, art, history)

	var paint := paths(art)
	var brush_before = h.pen.brush.duplicate(true)
	var field: Rect2 = h.pen.width.get_global_rect()
	assert(h.pen.width.editable and w.toolbar_view.scroll.get_global_rect().encloses(field), str(field))
	click(Vector2(field.end.x - 7, field.position.y + field.size.y * 0.25))
	await UI.frames(tree, 6)
	var changed := paths(art)
	assert(changed[0][4] > paint[0][4] and history.get_current_action() == action + 4, str(changed))
	assert(changed[0].slice(0, 4) == paint[0].slice(0, 4) and changed.slice(1) == paint.slice(1))
	assert(h.pen.brush == brush_before)
	await UI.click_button(tree, w.undo_button, w.category_scroll)
	assert(paths(art) == paint and history.get_current_action() == action + 3)
	print("PASS width spinner after a split keeps the active path paint, sibling paths and next stroke defaults")

	var before_tip = Events.snapshot(art)
	var style_before = art.document.shapes[0].line_style.duplicate(true)
	var line = h.line_style
	for side in ["end", "start"]:
		var index: int = art.document.shapes[0].curve.point_count - 1 if side == "end" else 0
		click(point(h, art, 0, index))
		await UI.frames(tree, 5)
		await node_modifier(h, w.tool_palette.actions.FADE)
		var wanted = style_before.duplicate(true)
		wanted[side].alpha = true
		wanted.version = art.document.shapes[0].INK_VERSION
		assert(art.document.shapes[0].line_style == wanted and Events.snapshot(art) == before_tip)
		assert(line.panel.is_visible_in_tree() and line.section.selected == 1)
		assert(line.fields.side.selected == int(side == "end") and line.fields.fade.button_pressed)
		assert(history.get_current_action() == action + 4)
		await UI.click_button(tree, line.button, w.toolbar_view.scroll)
		Events.key(KEY_Z, true)
		await UI.frames(tree, 6)
		assert(art.document.shapes[0].line_style == style_before and history.get_current_action() == action + 3)
	print("PASS Fade tip at each end affects only that end through Line & shape, no geometry changes, native Undo")
	await node_modifier(h, w.tool_palette.actions.TAPER)
	assert(w.commands.nodes.is_visible_in_tree() and w.commands.nodes.button_pressed)
	var tip = art.document.shapes[0]
	assert(tip.width_profile[tip.point_ids[0]] == 0 and history.get_current_action() == action + 4)
	assert(Events.snapshot(art) == before_tip)
	# At 720p Godot can clamp a tall menu over its own arrow. Releasing
	# the opening click must not run Stitches, the first available item.
	var window_size = tree.root.size
	tree.root.size = Vector2i(1280, 720)
	await UI.frames(tree, 20)
	var version := history.get_version()
	var preset: String = w.category
	await tool(h, "join")
	var pending = h.nodes.pending_join.duplicate()
	assert(not pending.is_empty() and w.gesture_active() and w.transient_history())
	assert(w.timeline_button.disabled and not w.undo_button.disabled)
	var caption: String = h.nodes.info.text
	await UI.click_button(tree, w.category_buttons.motion, w.category_scroll)
	for button in [w.tool_palette.groups.motion.arrow, w.tool_palette.groups.connections.arrow, w.toolbar_view.more]:
		await UI.click_button(tree, button, w.palette_scroll if button is MenuButton else null)
		var popup = button.get_popup() if button is MenuButton else w.toolbar_view.popup
		assert(popup.visible and h.nodes.pending_join == pending and w.mode == "nodes")
		await UI.menu_key(tree, KEY_ESCAPE)
		await UI.frames(tree, 6)
		assert(not popup.visible and h.nodes.pending_join == pending and w.gesture_active())
		assert(c.has_focus() and h.nodes.info.text == caption and history.get_version() == version)
	await UI.click_button(tree, w.category_buttons[preset], w.category_scroll)
	for cancel_key in [KEY_ESCAPE, KEY_Z]:
		if cancel_key == KEY_Z:
			await tool(h, "join")
		assert(w.gesture_active() and h.nodes.pending_join == pending)
		Events.key(cancel_key, cancel_key == KEY_Z)
		await UI.frames(tree, 5)
		assert(h.nodes.pending_join.is_empty() and not w.transient_history() and h.nodes.info.text != caption)
		assert(Events.snapshot(art) == before_tip and history.get_version() == version)
		assert(history.get_current_action() == action + 4)
	tree.root.size = window_size
	await UI.frames(tree, 20)
	print("PASS taper keeps tangents, menus and presets preserve an armed join, Escape or Ctrl+Z cancels without scene Undo")

	await tool(h, "magnet")
	assert(h.snap.magnet.button_pressed and w.snap_button == h.snap.magnet)
	var destination := point(h, art, 1, 0)
	var from := point(h, art, 0, 0)
	var close := destination + Vector2(-4, -3)
	Events.button(from, true)
	Events.motion(from, close)
	assert(h.snap.marker.is_finite())
	Events.button(close, false)
	await UI.frames(tree, 6)
	assert(point(h, art, 0, 0).distance_to(destination) < 0.1)
	assert(history.get_current_action() == action + 5 and art.seam_rules.is_empty())
	Events.key(KEY_Z, true)
	await UI.frames(tree, 6)
	assert(Events.snapshot(art) == before_tip and history.get_current_action() == action + 4)
	Events.key(KEY_Z, true, true)
	await UI.frames(tree, 6)
	assert(point(h, art, 0, 0).distance_to(destination) < 0.1)
	Events.key(KEY_Z, true)
	await UI.frames(tree, 6)
	await UI.click_button(tree, w.snap_button, w.toolbar_view.scroll)
	assert(not h.snap.magnet.button_pressed and Events.snapshot(art) == before_tip)
	print("PASS magnet snaps across contours without a seam, one Undo restores all points and handles, Redo exact")


static func shape_controls(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var scroll = w.toolbar_view.scroll
	var pen = h.pen
	var chooser = w.toolbar_view.shape_kind
	var stamp = history.get_version()
	var original = paths(art)
	assert(w.mode == "rectangle" and chooser.is_visible_in_tree())
	assert(w.tool_palette.groups.shapes.get_children().filter(func(item): return item.visible) == [w.commands.rectangle])
	await option(h, pen.primitive_destination, 1, scroll)
	pen.width.value = 1.25
	var color: Color = pen.stroke.color
	color.a = 0.83
	pen.stroke.color = color
	pen.stroke.color_changed.emit(color)
	for toggle in [pen.fill_switch, pen.stroke_switch]:
		if toggle.button_pressed: await UI.click_button(tree, toggle, scroll)
	await tool(h, "ellipse")
	assert(chooser.is_visible_in_tree() and chooser.text == L.t("Эллипс") and w.mode == "ellipse")
	assert(not pen.stroke_switch.button_pressed and not pen.fill_switch.button_pressed)
	assert(pen.primitive_destination.selected == 1 and h.workspace.layers.primitive_target == art)
	for toggle in [pen.fill_switch, pen.stroke_switch]:
		await UI.click_button(tree, toggle, scroll)
	assert(pen.stroke.color.is_equal_approx(color) and pen.width.value == 1.25)
	await tool(h, "rectangle")
	assert(pen.primitive_destination.selected == 1 and h.workspace.layers.primitive_target == art)
	assert(pen.stroke.color.is_equal_approx(color) and pen.width.value == 1.25 and pen.fill_switch.button_pressed)
	await option(h, pen.primitive_destination, 0, scroll)
	assert(h.chosen == art and paths(art) == original and history.get_version() == stamp)
	await UI.frames(tree, 5)
	for control in [chooser, pen.primitive_destination, pen.fill_switch, pen.fill, pen.stroke_switch, pen.stroke, pen.width]:
		assert(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),str([control,control.get_global_rect(),scroll.get_global_rect()]))
	shot(tree, "shape")
	print("PASS Shape toolbar preserves explicit layer, alpha 83%, stroke 1.25 px and both switches without touching existing artwork")


static func use_presets(h, art, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	await tool(h, "pick")
	await option(h, w.targets, 0, w.toolbar_view.scroll)
	assert(not h.picking.path_intent() and h.picking.roots == [art])
	await tool(h, "rectangle")
	await shape_controls(h, art, history)
	var base: Vector2 = c.global_position + Vector2(600, 222)
	drag(base, base + Vector2(148, 105))
	await UI.frames(tree, 8)
	var second = h.chosen
	assert(second != art and second.figure == art.figure and not h.picking.path_intent())
	assert(is_equal_approx(second.document.shapes[0].stroke.a,0.83) and second.document.shapes[0].width == 1.25)
	# Match the first layer for the Inspector's common-width oracle.
	var tokens = second.document.shapes[0].point_ids.duplicate()
	h.pen.width.value = 4.0
	await UI.frames(tree, 5)
	assert(second.document.shapes[0].point_ids == tokens and second.document.shapes[0].width == 4.0)
	await tool(h, "pick")
	click(point(h, art, 2, 1))
	await UI.frames(tree, 5)
	click(point(h, second, 0, 0).lerp(point(h, second, 0, 2), 0.5), true)
	await UI.frames(tree, 5)
	var roots: Array = h.picking.roots.duplicate()
	assert(roots.size() == 2 and roots.has(art) and roots.has(second), str(roots))
	await show_inspector(h)
	var note: Label = h.context_inspector.summary.get_ref()
	assert(note.is_visible_in_tree() and note.text.contains(L.pair("Видимые контуры", "Visible paths") + " · 4"))
	check_summary(w, note.text)
	print("PASS native multi-layer Inspector summarizes the selected layers without borrowing the last active swatch")
	var shape_data := paths(art)
	var view: Transform2D = c.get_global_transform_with_canvas() * c.camera()
	var action := history.get_current_action()
	for preset in ["rig", "deform", "draw", "motion", "draw"]:
		await UI.click_button(tree, w.category_buttons[preset], w.category_scroll)
		assert(w.category == preset and h.picking.roots == roots and w.mode == "pick" and not w.motion_visible())
		assert(history.get_current_action() == action and paths(art) == shape_data)
		assert((c.get_global_transform_with_canvas() * c.camera()).is_equal_approx(view))
	print("PASS two independent selected layers keep their order, camera, tool and Undo through all presets")
	click(point(h, second, 0, 0).lerp(point(h, second, 0, 2), 0.5))
	await UI.frames(tree, 6)
	assert(h.chosen == second and h.picking.roots == [second])
	var alpha = h.workspace.layers.opacity
	assert(not alpha.empty.is_visible_in_tree() and alpha.number.is_visible_in_tree())
	assert(is_equal_approx(alpha.number.value, second.modulate.a * 100.0))
	await tool(h, "chain")
	var show_bones = w.bones_visible
	for enabled in [not show_bones, show_bones]:
		await tool(h, "bones")
		assert(w.bones_visible == enabled and w.mode == "chain")
		assert(w.commands.chain.is_visible_in_tree() and w.commands.chain.button_pressed)
	var pivot := base + Vector2(-30, 60)
	drag(pivot, pivot + Vector2(130, 12))
	Events.key(KEY_ENTER)
	await UI.frames(tree, 8)
	assert(h.rig.bones().size() == 1 and h.chosen == second)
	await UI.click_button(tree, w.done_button, w.exit_scroll)
	for preset in ["draw", "rig", "deform", "motion"]:
		await UI.click_button(tree, w.category_buttons[preset], w.category_scroll)
		for id in ["chain", "weights", "joins", "warp"]:
			var prior = history.get_current_action()
			var previous_cage = second.warp
			await tool(h, id)
			assert(w.mode == id and h.chosen == second and h.picking.roots == [second], str([preset,id,h.chosen,h.picking.roots,w.mode]))
			assert(w.category == preset and not w.motion_visible() and w.exit_scroll.visible)
			var active = w.commands.values().filter(func(b): return b.toggle_mode and b.id != "bones" and b.button_pressed)
			assert(active.size() == 1 and active[0] == w.commands[id], str([preset, id, active]))
			assert(w.commands[id].is_visible_in_tree() and w.done_button.is_visible_in_tree() and w.cancel_button.is_visible_in_tree())
			for key in w.toolbar_view.sections:
				assert(w.toolbar_view.sections[key].is_visible_in_tree() == (key == id))
			if id == "warp":
				assert(h.warp_tool.active and second.warp and second in h.warp_tool.members)
				assert(art.warp == null and w.toolbar_view.target.tooltip_text.contains(str(second.name)))
			elif id == "weights":
				assert(h.weights.target == second and h.weights.points.button.is_visible_in_tree())
			elif id == "joins":
				assert(h.joins.art == second and h.joins.edge_pick.is_visible_in_tree())
			if id != "warp" or previous_cage:
				assert(history.get_current_action() == prior and second.warp == previous_cage)
			await UI.click_button(tree, w.done_button, w.exit_scroll)
			assert(w.mode == "pick" and w.category == preset and h.chosen == second)
		print("PASS direct chain, mesh, seam and Warp with one active command and no preset switch from ", preset)
	return second


static func stitch_paths(h, art, second, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var j = h.joins
	var version := history.get_version()
	var base := Events.snapshot(art)
	var guide := Events.snapshot(second)
	await option(h, w.targets, 1, w.toolbar_view.scroll)
	click(point(h, art, 0, 1))
	await UI.frames(tree, 8)
	assert(h.picking.path_primary().shape == art.document.shapes[0])
	# Explicit open A must never fall back to another closed contour.
	assert(w.commands.stitch_points.disabled and w.commands.stitch_edges.disabled)
	assert(w.commands.stitch_fork.disabled and not w.unavailable("stitch_fork").is_empty())
	click(point(h, art, 2, 1))
	await UI.frames(tree, 8)
	assert(h.picking.path_primary().shape == art.document.shapes[2])
	await tool(h, "stitch_points")
	assert(not j.guides.text.is_empty() and j.status.get_parent() == w.toolbar_view.footer)
	assert(j.status.is_visible_in_tree() and not w.notice.is_visible_in_tree())
	var popup: PopupMenu = j.guides.get_popup()
	assert(popup.visible and j.pair(0)[1] == art.document.shapes[2])
	await UI.menu_key(tree, KEY_ESCAPE)
	await UI.frames(tree, 8)
	assert(not popup.visible and j.guides.selected == -1 and not j.pick.button_pressed)
	# A later, ordinary change of guide must not finish the cancelled command.
	await option(h, j.guides, 0, w.toolbar_view.scroll)
	assert(not j.pick.button_pressed and not w.gesture_active())
	await UI.click_button(tree, w.cancel_button, w.exit_scroll)
	assert(w.mode == "pick" and h.picking.path_primary().shape == art.document.shapes[2])
	await tool(h, "stitch_points")
	await UI.select_item(tree, popup, 0)
	assert(j.pick.button_pressed and j.pair(1)[0] == second and j.cursor == 0)
	assert(w.commands.stitch_points.is_visible_in_tree() and w.commands.stitch_points.button_pressed)
	for pos in [point(h, art, 2, 0), point(h, art, 2, 1), point(h, second, 0, 0), point(h, second, 0, 1)]:
		click(pos)
		await UI.frames(tree, 2)
	assert(j.preview_ready() and j.draft().rules[0].source == art.document.shapes[2].svg_id, j.status.text)
	await UI.click_button(tree, w.category_buttons.rig, w.category_scroll)
	assert(j.preview_ready() and w.mode == "joins" and w.timeline_button.disabled)
	w.canvas.grab_focus()
	Events.key(KEY_Z, true)
	await UI.frames(tree, 8)
	assert(not j.preview and not w.transient_history() and art.seam_rules.is_empty())
	assert(history.get_version() == version and not second.has_meta(j.Art.JOIN_ID))
	await tool(h, "stitch_edges")
	assert(j.edge_pick.button_pressed and not j.pick.button_pressed)
	Events.key(KEY_ESCAPE)
	await UI.frames(tree, 5)
	assert(not j.edge_pick.button_pressed and not j.preview and history.get_version() == version)
	assert(Events.snapshot(art) == base and Events.snapshot(second) == guide)
	await UI.click_button(tree, w.cancel_button, w.exit_scroll)
	await option(h, w.targets, 0, w.toolbar_view.scroll)
	click(point(h, second, 0, 0).lerp(point(h, second, 0, 2), 0.5))
	await UI.frames(tree, 6)
	assert(h.chosen == second and not h.picking.path_intent())
	print("PASS four-point stitch keeps the chosen source, guide dismissal, draft Undo and edge Esc leave both layers intact")


static func shape_key(h, second, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	await tool(h, "keys")
	var key = h.keys
	assert(key.ready() and key.art == second and key.track.item_count == 1)
	await option(h, key.source, key.source.item_count - 1, w.toolbar_view.scroll)
	assert(key.id == "@manual" and not key.bound())
	var assign: Button
	for control in key.panel.find_children("*", "Button", true, false) + w.toolbar_view.row.find_children("*", "Button", true, false):
		if control.text == preload("res://addons/atelier/editor/localization.gd").t("Назначить") and control.is_visible_in_tree():
			assign = control
			break
	assert(assign)
	await UI.click_button(tree, assign)
	assert(key.editing() and w.locked and w.end_key_button.is_visible_in_tree())
	await UI.click_button(tree, key.quick[0], h.workspace.bottom_view)
	assert(key.current() == 45)
	var at: Vector2 = c.global_position + key.xf() * second.anchors(key.shape)[1]
	var before_key = Events.snapshot(second)
	var action := history.get_current_action()
	drag(at, at + Vector2(22, -9))
	await UI.frames(tree, 8)
	assert(key.keys().has(45) and action + 1 == history.get_current_action(), str([at,key.hint.text,key.keys(),key.shape.svg_id]))
	assert(Events.snapshot(second) == before_key)
	var track_id = key.shape.svg_id
	await UI.click_button(tree, w.category_buttons.draw, w.category_scroll)
	assert(w.mode == "keys" and key.editing() and key.keys().has(45) and key.current() == 45)
	await UI.click_button(tree, w.end_key_button, w.exit_scroll)
	await UI.frames(tree, 6)
	assert(w.mode == "pick" and not w.locked and second.parameters["@manual"].tracks[track_id].has(45))
	print("PASS explicit manual shape key at 45, passive preset and pinned exit leave the base points unchanged")
	return track_id


static func seam_and_key(h, art, second, history: UndoRedo):
	var tree = h.get_tree()
	var w = h.edit_screen
	var f = h.influences
	var scroll = w.toolbar_view.scroll
	var base := Events.snapshot(second)
	var manual = second.parameters["@manual"].tracks.duplicate(true)
	var effects = second.effects.duplicate(true)
	var action := history.get_current_action()
	await tool(h, "slide")
	assert(f.editing() and f.art == second and f.guide.get_item_metadata(0)[0] == art)
	await option(h, f.guide, 0, scroll)
	await option(h, f.mode, 1, scroll)
	click(w.canvas.global_position + f.anchor_pixels()[1])
	await UI.frames(tree, 6)
	assert(f.index == 1 and history.get_current_action() == action)
	await UI.click_button(tree, f.assign_button, scroll)
	assert(second.slide_guide == art and second.effects.slide.index == 1)
	assert(f.apply_button.is_visible_in_tree() and not f.assign_button.is_visible_in_tree())
	await tool(h, "fx")
	await option(h, f.row, 0, scroll)
	assert(f.token == "@manual" and f.row.item_count == 2)
	await tool(h, "slide")
	assert(f.token == f.FX.SEAM and f.apply_button.is_visible_in_tree(), f.token)
	assert(history.get_current_action() == action + 1 and second.parameters["@manual"].tracks == manual)
	await UI.click_button(tree, w.undo_button, w.category_scroll)
	assert(f.assign_button.is_visible_in_tree() and not f.apply_button.is_visible_in_tree())
	await UI.click_button(tree, w.done_button, w.exit_scroll)
	assert(history.get_current_action() == action and second.slide_guide == null and second.effects == effects)
	assert(Events.snapshot(second) == base and second.parameters["@manual"].tracks == manual)
	print("PASS Sliding seam selects its own settings after a manual key row, Undo removes only the link")


static func save_and_reload(h, art, second, history: UndoRedo, track_id: String, shape_data: Array):
	var tree = h.get_tree()
	var w = h.edit_screen
	var root = EditorInterface.get_edited_scene_root()
	var out := "res://tests/proof/WorkspaceActions.tscn"
	EditorInterface.save_scene_as(out, false)
	await UI.frames(tree, 10)
	assert(root.scene_file_path == out and EditorInterface.get_unsaved_scenes().is_empty())
	var saved_version := history.get_version()
	await tool(h, "nodes")
	var selected = point(h, second, 0, 0)
	var base_source = Events.snapshot(second)
	drag(selected, selected + Vector2(11, 12))
	await UI.frames(tree, 6)
	# After Save As, 4.7 may still report the original tab name until Ctrl+S.
	var dirty := EditorInterface.get_unsaved_scenes()
	assert(Events.snapshot(second) != base_source and history.get_version() != saved_version)
	assert(dirty.size() == 1 and dirty[0] in [out, "res://Workshop.tscn"])
	var final_source = Events.snapshot(second)
	if DisplayServer.get_name() == "headless":
		EditorInterface.save_scene_as(out, false)
	else:
		Events.key(KEY_S, true)
	await UI.frames(tree, 30)
	assert(root.scene_file_path == out and EditorInterface.get_unsaved_scenes().is_empty())
	var saved = ResourceLoader.load(out, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored = saved.get_node(root.get_path_to(second))
	var stored_paths = saved.get_node(root.get_path_to(art))
	assert(stored.parameters["@manual"].tracks[track_id].has(45) and stored.warp)
	assert(Events.snapshot(stored) == final_source and paths(stored_paths) == shape_data)
	assert(Events.snapshot(stored_paths) == Events.snapshot(art))
	saved.free()
	var key_name := "save_scene_as" if DisplayServer.get_name() == "headless" else "Ctrl+S"
	print("PASS %s writes current geometry, two layers, color, stable IDs, Warp and manual key, loaded without cache" % key_name)
