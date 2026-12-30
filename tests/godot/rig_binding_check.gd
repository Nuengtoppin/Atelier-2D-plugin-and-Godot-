@tool
extends RefCounted

# Run --editor res://Workshop.tscn -- --rig-workflow-check on a disposable
# project with tests enabled. Add --rig-f6 for an actual Play Current Scene.
const UI = preload("xy_pin_check.gd")
const Buttons = preload("edit20_palette_check.gd")
const History = preload("native_history_check_helper.gd")
const Play = preload("play_shortcuts_check.gd")
const L = preload("res://addons/atelier/editor/localization.gd")
const Observer = preload("rig_binding_runtime.gd")
const START = Vector2(185, 355)
const TOP = Vector2(475, 275)
const BOTTOM = Vector2(475, 445)
const JOINT = Vector2(350, 347)
const EXTERNAL_TIP = Vector2(440, 290)


static func at(h, point: Vector2) -> Vector2:
	var canvas = h.edit_screen.canvas
	var p = h.rig.canvas() * point
	assert(canvas.drawable_rect().has_point(p), str([point, p, canvas.drawable_rect()]))
	return canvas.global_position + p


static func select_part(h, art, shift := false):
	var point = preload("edit09_check.gd").find_hit(h, art)
	assert(h.edit_screen.canvas.drawable_rect().has_point(point))
	var tree = h.get_tree()
	for down in [true, false]:
		var e = InputEventMouseButton.new()
		e.position = h.edit_screen.canvas.global_position + point
		e.global_position = e.position
		e.shift_pressed = shift
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		tree.root.push_input(e, true)
	await UI.frames(tree, 4)
	assert(art in h.picking.roots, str([art, h.picking.roots]))


static func pick(h, control, index):
	await Buttons.click_button(h.get_tree(), control, h.edit_screen.toolbar_view.scroll)
	await Buttons.select_item(h.get_tree(), control.get_popup(), index)
	assert(control.selected == index, str([control.text, index, control.selected]))


static func tool(h, id):
	var w = h.edit_screen
	await Buttons.click_button(h.get_tree(), w.commands[id], w.palette_scroll)
	assert(w.mode == id or id == "branch", str([w.mode, id]))


static func shot(tree, tag):
	if DisplayServer.get_name() == "headless":
		return
	await UI.frames(tree, 6)
	var path = "res://tests/proof/Rig-%s-%s.png" % [TranslationServer.get_tool_locale(), tag]
	assert(tree.root.get_texture().get_image().save_png(path) == OK)
	print("SHOT ", path, " ", tree.root.size)


static func bone_row(item, bone):
	if item.get_metadata(0) is Bone2D and item.get_metadata(0) == bone:
		return item
	for child in item.get_children():
		var found = bone_row(child, bone)
		if found:
			return found
	return null


# A native link may already carry scale, shear, a reflection or a pose
# offset. Editing the shared elbow must not replace either basis by a unit one.
static func check_native_joint(h, history):
	var w = h.edit_screen
	var rig = h.rig
	var clean = rig.snapshot()
	var parent = rig.bones()[0]
	var child = rig.bones()[1]
	var sibling = rig.bones()[2]
	var version = history.get_version()
	var target = JOINT + Vector2(18, -22)
	var tree = h.get_tree()
	# A degenerate child must block the whole edit before updating the parent.
	sibling.rest = Transform2D(Vector2.ZERO, Vector2.DOWN, sibling.position)
	UI.drag(tree, at(h, JOINT), at(h, target))
	assert(history.get_version() == version and rig.end(parent).distance_to(JOINT) < 0.01)
	sibling.rest = clean.bones[sibling][1]
	parent.transform = Transform2D(parent.rotation, Vector2(1.25, 0.75), 0.17, parent.position)
	parent.rest = parent.transform
	parent.set_length(parent.get_length() / 1.25)
	for link in [child, sibling]:
		link.position = Vector2(parent.get_length(), 0)
		link.rest = link.transform
	child.transform = Transform2D(child.rotation, Vector2(1.1, -0.8), -0.08, child.position)
	child.rest = Transform2D(child.rotation - 0.23, Vector2(0.85, -1.06), 0.11, child.position + Vector2(0, 2))
	var start = rig.snapshot()
	UI.drag(tree, at(h, JOINT), at(h, target))
	assert(rig.end(parent).distance_to(target) < 0.01)
	for link in [child, sibling]:
		assert(rig.root.to_local(link.global_position).distance_to(target) < 0.01)
		assert(rig.end(link).distance_to(start.bones[link][4]) < 0.01)
	for link in [parent, child, sibling]:
		var old = start.bones[link]
		var delta = Transform2D(link.rotation - old[0].get_rotation(), Vector2.ZERO)
		for pair in [[link.transform, old[0]], [link.rest, old[1]]]:
			assert(pair[0].x.distance_to(delta * pair[1].x) < 0.00001)
			assert(pair[0].y.distance_to(delta * pair[1].y) < 0.00001)
		assert((link.rest.origin - link.position).is_equal_approx(old[1].origin - old[0].origin))
	var edited = rig.snapshot()
	assert(History.native(w) and rig.snapshot() == start)
	assert(History.native(w, true) and rig.snapshot() == edited)
	assert(History.native(w) and history.get_version() == version)
	rig.restore(clean)
	print("PASS Rig native shared joint preserves scale, skew, reflection and pose offset with Undo/Redo")


static func check(h):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	var r = h.rig
	var scene = EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path == "res://Workshop.tscn" and scene.get_child_count() == 0)
	tree.root.size = Vector2i(1920, 1080)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 20)
	var history = h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	await Buttons.click_button(tree, w.draw_buttons.rectangle, w.palette_scroll)
	c.zoom = 1.0
	c.offset = Vector2(100, 85)
	var parts := []
	for x in [180, 385, 610]:
		UI.drag(tree, c.global_position + c.camera() * Vector2(x,205), c.global_position + c.camera() * Vector2(x+130,295))
		await UI.frames(tree, 4)
		await Buttons.click_button(tree, w.strip.colors[[11,7,13][parts.size()]], w.toolbar_view.palette)
		parts.append(h.chosen)
	var a = parts[0]
	var b = parts[1]
	var independent = parts[2]
	assert(a != b and b != independent)
	var ids = parts.map(func(n): return n.document.shapes[0].point_ids.duplicate())
	var base = parts.map(func(n): return n.global_transform)
	var figure = r.root
	await Buttons.click_button(tree, w.category_buttons.rig)
	await tool(h, "chain")
	var shared = Vector2(340,355)
	UI.drag(tree, at(h,START), at(h,shared))
	UI.click(tree, at(h,TOP))
	await Play.press(tree, KEY_ENTER)
	assert(r.bones().size() == 2 and r.anchor == null)
	var parent = r.bones()[0]
	var upper = r.bones()[1]
	await tool(h, "branch")
	await Buttons.select_item(tree, w.rig_branch.get_popup(), r.branch_bones.find(parent) + 1)
	UI.click(tree, at(h,BOTTOM))
	await Play.press(tree, KEY_ENTER)
	assert(r.bones().size() == 3 and r.anchor == null)
	var lower = r.bones()[2]
	assert(upper.get_parent() == parent and lower.get_parent() == parent)
	await tool(h, "joint")
	UI.drag(tree, at(h,shared), at(h,JOINT))
	assert(r.end(parent).distance_to(JOINT) < 0.01)
	for child in [upper, lower]:
		assert(figure.to_local(child.global_position).distance_to(JOINT) < 0.01)
	assert(r.end(upper).distance_to(TOP) < 0.01 and r.end(lower).distance_to(BOTTOM) < 0.01)
	assert(History.native(w) and r.end(parent).distance_to(shared) < 0.01)
	assert(History.native(w, true) and r.end(parent).distance_to(JOINT) < 0.01)
	await shot(tree, "joint")
	print("PASS Rig chain and branch from picker, shared joint, fixed tips and native Undo/Redo")
	check_native_joint(h, history)
	await direct_bind(h, parts, history)
	var native = await foreign_axis(h, b, history, upper)
	var retained = await weighted_bind(h, b, history, native)
	independent.set_meta("_edit_lock_", true)
	h.focus(figure)
	await UI.frames(tree, 6)
	if w.mode != "bind":
		await tool(h, "bind")
	var plan = r.binding_plan()
	assert(plan.total == 3 and plan.linked == 2 and plan.skipped == 1 and plan.by_bone[upper].size() == 2, plan.summary())
	assert(w.rig_hint.text.contains(L.pair("пропуск 1 · замок", "skipped 1 · locked")), w.rig_hint.text)
	await pick(h, w.rig_bones, r.numeric_bones.find(upper))
	assert(w.rig_unlink.text.ends_with("· 2"))
	await shot(tree, "mixed")
	await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	assert(a.driver == null and b.field.order.size() == 2 and not b.field.maps.has(upper.get_meta("atelier_bone_id")))
	assert(independent.global_transform == base[2] and not independent.driver)
	assert(History.native(w) and a.driver == upper and b.skin_data == retained)
	independent.remove_meta("_edit_lock_")
	independent.hide()
	assert(r.binding_plan().reasons.has(L.pair("скрыто", "hidden")))
	independent.show()
	h.sync()
	await UI.frames(tree, 5)
	print("PASS Rig mixed rigid and skin detach in one Undo, explicit skipped lock on independent C")
	await pose_and_save(h, parts, ids, base, history, retained)
	tree.quit()


static func direct_bind(h, parts, history):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	var r = h.rig
	var a = parts[0]
	var b = parts[1]
	var independent = parts[2]
	var figure = r.root
	var upper = r.bones()[1]
	var lower = r.bones()[2]
	await tool(h, "pick")
	UI.click(tree, at(h, Vector2(98,105)))
	await UI.frames(tree, 6)
	var sel = EditorInterface.get_selection()
	assert(sel.get_selected_nodes().is_empty(), str(sel.get_selected_nodes()))
	await tool(h, "bind")
	var version = history.get_version()
	var hit_a = JOINT.lerp(TOP, 0.55)
	var hit_b = JOINT.lerp(BOTTOM, 0.55)
	assert(r.layer.selected == -1 and w.rig_layers.selected == -1 and w.rig_unlink.disabled)
	UI.click(tree, at(h,hit_b))
	await UI.frames(tree, 5)
	assert(history.get_version() == version and parts.all(func(n): return n.driver == null))
	assert(w.rig_hint.visible and w.rig_hint.text.contains(L.pair("Выберите", "Choose")))
	await shot(tree, "no-target")
	await pick(h, w.rig_layers, r.targets.find(b))
	h.sync()
	await UI.frames(tree, 4)
	assert(w.rig_layers.text.strip_edges() == h.workspace.layers.layer_caption(b))
	assert(not w.cancel_button.visible and w.done_button.visible)
	assert(sel.get_selected_nodes().is_empty() and history.get_version() == version)
	UI.click(tree, at(h,hit_b))
	await UI.frames(tree, 5)
	assert(b.driver == lower and a.driver == null and independent.driver == null, str([r.hint.text,b.driver]))
	assert(History.native(w) and b.driver == null)
	assert(History.native(w, true) and b.driver == lower)
	await pick(h, w.rig_layers, r.targets.find(a))
	UI.click(tree, at(h,hit_a))
	await UI.frames(tree, 5)
	assert(a.driver == upper and b.driver == lower and independent.driver == null)
	print("PASS Rig empty Bind is inert, explicit target through popup, independent drawing and history")
	await tool(h, "pick")
	await select_part(h, a)
	await select_part(h, b, true)
	await select_part(h, independent, true)
	var selected = sel.get_selected_nodes()
	assert(selected.size() == 3)
	await tool(h, "bind")
	assert(w.rig_bones.is_visible_in_tree() and w.rig_bones.selected < 0 and w.rig_unlink.disabled)
	version = history.get_version()
	await pick(h, w.rig_bones, r.numeric_bones.find(lower))
	assert(sel.get_selected_nodes() == selected and history.get_version() == version and independent.driver == null)
	assert(not w.rig_unlink.disabled and w.rig_unlink.text.contains(str(lower.name)))
	await shot(tree, "detach-choice")
	await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	assert(a.driver == upper and b.driver == null and independent.driver == null)
	assert(w.rig_unlink.disabled and w.rig_hint.text.contains(L.pair("Отвязано", "Detached")), w.rig_hint.text)
	var detached_version = history.get_version()
	r.bind_layer(null) # stale/repeated press cannot fall back to the remaining bone
	assert(history.get_version() == detached_version and a.driver == upper)
	assert(History.native(w) and b.driver == lower and a.driver == upper)
	assert(History.native(w, true) and b.driver == null and a.driver == upper)
	print("PASS Rig Shift selection, choose B without binding free C, detach B only, repeat refused, Undo/Redo")
	await pick(h, w.rig_bones, r.numeric_bones.find(upper))
	await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	assert(parts.all(func(n): return n.driver == null))
	await tool(h, "pick")
	UI.click(tree, at(h, Vector2(98,105)))
	await UI.frames(tree, 4)
	await select_part(h, a)
	await select_part(h, b, true)
	var group_keys = preload("layer_stack_check.gd")
	await group_keys.key_group(tree, c)
	var inner = h.chosen
	assert(inner == a.get_parent() and inner == b.get_parent() and inner != figure)
	await group_keys.key_group(tree, c)
	var outer = h.chosen
	assert(outer == inner.get_parent() and independent.get_parent() == figure and outer != figure)
	await tool(h, "bind")
	UI.click(tree, at(h, hit_a))
	await UI.frames(tree, 5)
	assert(outer.driver == upper and a.driver == null and b.driver == null and independent.driver == null)
	assert(r.binding_plan().total == 2 and r.binding_plan().linked == 2)
	assert(w.rig_hint.text.contains(L.pair("назначений 1 · рисунков 2", "assignments 1 · drawings 2")), w.rig_hint.text)
	var context = h.effect_context
	context.show()
	await UI.frames(tree, 8)
	context.effects.sync(context)
	assert(context.effects.tree.is_visible_in_tree())
	var row = bone_row(context.effects.tree.get_root(), upper)
	assert(row and row.get_text(0).contains("1 → 2"), str(row))
	assert(row.get_tooltip_text(0).contains(L.pair("связей 1 · рисунков 2", "links 1 · drawings 2")), row.get_tooltip_text(0))
	await shot(tree, "folder")
	assert(History.native(w) and outer.driver == null)
	assert(History.native(w,true) and outer.driver == upper)
	await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	assert(not outer.driver)
	await tool(h, "pick")
	await select_part(h, a)
	await tool(h, "bind")
	UI.click(tree, at(h, hit_a))
	await UI.frames(tree, 5)
	assert(a.driver == upper and b.driver == null and independent.driver == null)
	print("PASS Rig nested Ctrl+G folders, Effects and Bind count one assignment and two drawings")


static func foreign_axis(h, b, history, upper):
	var tree = h.get_tree()
	var w = h.edit_screen
	var r = h.rig
	var scene = EditorInterface.get_edited_scene_root()
	var sel = EditorInterface.get_selection()
	# Simulate an imported native Bone2D. Only this foreign fixture bypasses
	# the palette, whose authored bones deliberately have bone_angle == 0.
	var native = Bone2D.new()
	native.name = "Native90"
	native.set_autocalculate_length_and_angle(false)
	native.set_bone_angle(PI / 2.0)
	native.set_length(100)
	native.rest = Transform2D(0, Vector2(440,190))
	native.transform = native.rest
	r.skeleton().add_child(native)
	native.owner = scene
	sel.clear()
	sel.add_node(native)
	h.sync()
	await UI.frames(tree, 6)
	assert(w.rig_layers.selected == -1 and w.rig_unlink.disabled)
	var native_rest = native.rest
	var native_at = Vector2(440,240)
	var version = history.get_version()
	UI.click(tree, at(h,native_at))
	assert(history.get_version() == version and b.driver == null)
	assert(r.end(native).distance_to(EXTERNAL_TIP) < 0.01)
	await pick(h, w.rig_layers, r.targets.find(b))
	UI.click(tree, at(h,native_at))
	assert(b.driver == native and History.native(w) and b.driver == null)
	assert(history.get_version() == version)
	await tool(h, "joint")
	UI.drag(tree, at(h,EXTERNAL_TIP), at(h,EXTERNAL_TIP+Vector2(35,18)))
	await UI.frames(tree, 4)
	assert(r.numeric_bone == native and w.rig_numeric.disabled and not w.rig_bones.disabled)
	assert(w.rig_hint.is_visible_in_tree() and w.rig_hint.text.contains("bone_angle"), w.rig_hint.text)
	assert(history.get_version() == version and native.rest == native_rest and native.transform == native_rest)
	assert(w.rig_x.value == 440 and w.rig_y.value == 290)
	assert(native.get_length() == 100 and is_equal_approx(native.get_bone_angle(), PI/2.0))
	await shot(tree, "native-guard")
	await pick(h, w.rig_bones, r.numeric_bones.find(upper))
	assert(not w.rig_numeric.disabled)
	# Imported axes can also be below an otherwise editable shared joint.
	var lower = r.bones()[2]
	var before = r.snapshot()
	lower.set_bone_angle(PI/2)
	UI.drag(tree, at(h, JOINT), at(h, JOINT + Vector2(20, 25)))
	assert(history.get_version() == version and w.rig_hint.text.contains(str(lower.name)))
	lower.set_bone_angle(0)
	assert(r.snapshot() == before)
	await tool(h, "chain")
	var branch = r.branch_bones.find(native) + 1
	assert(branch > 0 and w.rig_branch.is_item_disabled(branch))
	assert(w.rig_branch.get_item_tooltip(branch).contains("bone_angle"))
	native.set_bone_angle(0)
	r.refresh()
	w.refresh()
	assert(not w.rig_branch.is_item_disabled(branch))
	native.set_bone_angle(PI / 2.0)
	r.refresh()
	w.refresh()
	assert(w.rig_branch.is_item_disabled(branch))
	print("PASS Rig 90 degree native hit, empty context, guarded rest, other bone still editable")
	return native


static func weighted_bind(h, b, history, native):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	var r = h.rig
	var parent = r.bones()[0]
	var upper = r.bones()[1]
	var lower = r.bones()[2]
	var hit_a = JOINT.lerp(TOP, 0.55)
	await tool(h, "pick")
	await select_part(h, b)
	await tool(h, "weights")
	var weights = h.weights
	assert(weights.target == b)
	await Buttons.more_action(tree, w, weights.panel, L.t("Автовеса"))
	await UI.frames(tree, 5)
	assert(b.field and b.field.maps.size() == 4, weights.hint.text)
	var native_id = native.get_meta("atelier_bone_id")
	var lower_id = lower.get_meta("atelier_bone_id")
	var original: Dictionary
	var marker := -1
	for i in b.field.rest.size():
		var q = b.frame(b) * b.field.rest[i]
		if q.distance_to(Vector2(440,295)) < 8.0:
			marker = i
			break
	assert(marker >= 0)
	print("RIG native channel near tip ", b.field.maps[native_id][marker])
	var q = b.frame(b) * b.field.rest[marker]
	var box = h.frame.geometry_bounds(b, false, true)
	var softness = maxf(box.size.x, box.size.y) * 0.08 * sqrt(absf(b.frame(b).determinant()))
	var total := 0.0
	var native_influence := 0.0
	for segment in [[START,JOINT], [JOINT,TOP], [JOINT,BOTTOM], [Vector2(440,190),EXTERNAL_TIP]]:
		var nearest = Geometry2D.get_closest_point_to_segment(q, segment[0], segment[1])
		native_influence = 1.0 / (1.0 + q.distance_squared_to(nearest) / (softness*softness))
		total += native_influence
	assert(absf(b.field.maps[native_id][marker] - native_influence/total) < 0.0001)
	await shot(tree, "weights")
	var exact = weights.exact
	await Buttons.click_button(tree, exact.mode, w.toolbar_view.scroll)
	var vertex = c.global_position + weights.xf() * b.field.posed[marker]
	assert(c.drawable_rect().has_point(vertex - c.global_position))
	UI.click(tree, vertex)
	await UI.frames(tree, 3)
	assert(exact.selected.has(marker))
	var channel = range(weights.channel.item_count).filter(func(i): return weights.channel.get_item_metadata(i) == lower_id)
	await pick(h, weights.channel, channel[0])
	exact.amount.value = 100
	await Buttons.click_button(tree, exact.set_button, w.toolbar_view.scroll)
	assert(b.field.maps[lower_id][marker] == 1.0)
	original = b.skin_data.duplicate(true)
	await Buttons.click_button(tree, exact.pin_button, w.toolbar_view.scroll)
	assert(b.skin_data.has("protected_weights"))
	await tool(h, "bind")
	var version = history.get_version()
	assert(w.rig_unlink.disabled and w.rig_hint.text.contains(L.pair("защита весов", "protected weights")), w.rig_hint.text)
	UI.click(tree, at(h, hit_a))
	assert(history.get_version() == version and b.driver == null)
	assert(History.native(w) and b.skin_data == original)
	await UI.frames(tree, 5)
	version = history.get_version()
	var choice_before = w.rig_bones.selected
	assert(r.binding_plan().attach.is_empty() and w.rig_unlink.disabled)
	# Clicking a bone still requests a rigid attachment, even in a mesh
	# scope with several detachable channels. It must not arm a detach or
	# change the exact normalized maps, and it must explain the refusal.
	UI.click(tree, at(h, hit_a))
	assert(w.rig_hint.text == L.t("Сначала снимите сетку в панели «Веса»"),w.rig_hint.text)
	assert(w.rig_bones.selected == choice_before and w.rig_unlink.disabled)
	assert(history.get_version() == version and not b.driver and b.skin_data == original)
	await pick(h, w.rig_bones, r.numeric_bones.find(lower))
	await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	var expected = original.order.duplicate()
	expected.erase(lower_id)
	assert(b.field.order == expected and not b.field.maps.has(lower_id))
	assert(b.skin_data.vertices == original.vertices and b.skin_data.faces == original.faces)
	for i in b.field.rest.size():
		var sum := 0.0
		for id in expected:
			var value = b.field.maps[id][i]
			sum += value
			var rest = 1.0 - original.maps[lower_id][i]
			var want = original.maps[id][i] / rest if rest > 0.00001 else 1.0 / expected.size()
			assert(absf(value - want) < 0.0001)
		assert(absf(sum - 1.0) < 0.00001)
	var retained = b.skin_data.duplicate(true)
	assert(History.native(w) and b.skin_data == original)
	assert(History.native(w,true) and b.skin_data == retained)
	for source in [native, parent, upper]:
		await pick(h, w.rig_bones, r.numeric_bones.find(source))
		await Buttons.click_button(tree, w.rig_unlink, w.toolbar_view.scroll)
	assert(b.field and b.field.maps.is_empty() and b.field.order.is_empty() and b.skin_data.vertices == original.vertices)
	for i in 3:
		assert(History.native(w))
	assert(b.skin_data == retained)
	print("PASS Rig protected weights, detach exactly one channel, normalized survivors, mesh and Undo/Redo")
	return retained


static func pose_and_save(h, parts, ids, base, history, retained):
	var tree = h.get_tree()
	var w = h.edit_screen
	var c = w.canvas
	var r = h.rig
	var scene = EditorInterface.get_edited_scene_root()
	var a = parts[0]
	var independent = parts[2]
	var parent = r.bones()[0]
	var observer = Observer.new()
	observer.name = "RigCheck"
	observer.drawings = parts.map(func(n): return scene.get_path_to(n))
	observer.sources = r.bones().map(func(n): return scene.get_path_to(n))
	observer.channels = retained.order.duplicate()
	observer.weights = retained.maps.duplicate(true)
	observer.ids = ids
	observer.neutral = Observer.geometry(parts)
	scene.add_child(observer)
	observer.owner = scene
	await tool(h, "pose")
	var hold = START.lerp(JOINT, 0.55)
	var turn = START + (hold - START).rotated(deg_to_rad(38))
	var rest = parent.rest
	var version = history.get_version()
	for key in [KEY_ENTER, KEY_ESCAPE]:
		UI.drag(tree, at(h,hold), at(h,turn))
		await UI.frames(tree, 4)
		assert(r.has_preview() and w.notice.text.contains("Enter") and w.rig_apply.is_visible_in_tree(), w.notice.text)
		assert(not a.global_transform.is_equal_approx(base[0]) and independent.global_transform == base[2])
		await Play.press(tree, key)
		await UI.frames(tree,3)
		assert(not r.has_preview() and history.get_version() == version and observer.matches(observer.neutral))
	UI.drag(tree, at(h,hold), at(h,turn))
	await UI.frames(tree, 4)
	assert(absf(rad_to_deg(angle_difference(rest.get_rotation(),parent.rotation)) - 38) < 0.01)
	assert(r.has_preview() and parent.rest == rest and w.modes.bind.disabled and history.get_version() == version)
	await shot(tree, "preview")
	await Buttons.click_button(tree, w.rig_apply, w.exit_scroll)
	assert(not r.has_preview() and parent.rest == rest and history.get_version() != version)
	observer.posed = Observer.geometry(parts)
	assert(observer.posed[0] != observer.neutral[0] and observer.posed[2] != observer.neutral[2])
	assert(observer.posed[4] == observer.neutral[4] and independent.global_transform == base[2])
	assert(History.native(w) and history.get_version() == version and observer.matches(observer.neutral))
	assert(History.native(w,true) and observer.matches(observer.posed))
	print("PASS Rig Enter/Esc drop FK preview, 38 degree Apply is one Undo and rest is unchanged")
	version = history.get_version()
	var temp = START + (turn - START).rotated(deg_to_rad(9))
	UI.drag(tree, at(h,turn), at(h,temp))
	assert(r.has_preview())
	var path = "res://tests/proof/RigBinding_%s_%d.tscn" % [TranslationServer.get_tool_locale(), Time.get_ticks_usec()]
	EditorInterface.save_scene_as(path, false)
	await UI.frames(tree, 15)
	assert(not r.has_preview() and history.get_version() == version and observer.matches(observer.posed))
	EditorInterface.reload_scene_from_path(path)
	await UI.frames(tree, 30)
	var reopened = EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path == path)
	var proof = reopened.get_node("RigCheck")
	assert(proof.matches(proof.posed))
	assert(reopened.get_node(proof.sources[0]).rest.is_equal_approx(rest))
	print("PASS Rig save drops transient FK, reopen keeps applied pose, driver, mesh order, IDs and C. ",path)
	if "--rig-f6" in OS.get_cmdline_user_args():
		c.grab_focus()
		assert(await Play.run_scene(tree, KEY_F6, path))
		var result = JSON.parse_string(FileAccess.get_file_as_string(Observer.RECEIPT))
		assert(result is Dictionary and result.get("rig", false), str(result))
