@tool
extends RefCounted
const Pointer = preload("xy_pin_check.gd")
const History = preload("native_history_check_helper.gd")

static func find(layers, mode: String, key):
	var found := []
	for item in layers.deformers.entries:
		var r = layers.deformers.entries[item]
		if r.mode == mode and r.key == key: found.append(item)
	assert(found.size() == 1, str([mode, key, found]))
	return found[0]

static func click(h, item, id := -1, twice := false):
	var tree = h.get_tree()
	var list = h.workspace.layers.list
	var parent = item.get_parent()
	while parent and parent != list.get_root():
		parent.collapsed = false
		parent = parent.get_parent()
	list.scroll_to_item(item)
	await Pointer.frames(tree, 3)
	var box = list.get_item_area_rect(item, 0) if id < 0 else list.get_item_area_rect(item, 1, item.get_button_by_id(1, id))
	var pos = box.get_center()
	assert(list.is_visible_in_tree() and box.has_area() and list.get_item_at_position(pos) == item)
	if id >= 0: assert(list.get_button_id_at_position(pos) == id)
	var at = list.get_global_transform_with_canvas() * pos
	# Native Tree buttons resolve the current pointer as well as the press.
	preload("window_gesture_check.gd").motion(at, at, 0)
	await Pointer.frames(tree, 3)
	assert(tree.root.gui_get_hovered_control() == list)
	Pointer.mouse(tree, at, true, MOUSE_BUTTON_LEFT, twice)
	await tree.process_frame
	Pointer.mouse(tree, at, false)
	await Pointer.frames(tree, 4)

static func open_owner(h, mode: String, owner, members, excluded, history):
	var layers = h.workspace.layers
	var version = history.get_version()
	layers.show()
	await Pointer.frames(h.get_tree(), 5)
	var row = find(layers, mode, owner)
	var r = layers.deformers.entries[row]
	assert(r.owner == owner and members.all(func(n): return n in r.members))
	assert(excluded.all(func(n): return n not in r.members))
	assert(not row.is_selectable(0) and row not in layers.items.values() and row not in layers.order)
	await click(h, row)
	assert(h.chosen == owner and h.edit_screen.mode == "pick")
	row = find(layers, mode, owner)
	var pos = layers.list.get_item_area_rect(row, 0).get_center()
	assert(layers.list.get_item_at_position(pos) == row and layers.drag_layer(pos) == null)
	assert(not layers.can_drop_layer(pos, {"atelier_layers": [owner], "scene": layers.scene}))
	await click(h, row, layers.deformers.OPEN)
	assert(h.edit_screen.mode == mode and h.chosen == owner and history.get_version() == version)
	assert((h.weights.target if mode == "weights" else h.surface.leader) == owner)
	for visible in [false, true]:
		await click(h, find(layers, mode, owner), layers.deformers.HANDLES)
		assert(h.effect_context.overlay_visible() == visible and history.get_version() == version)
		assert(layers.deformers.entries[find(layers, mode, owner)] == r)
	h.edit_screen.choose("pick")
	await Pointer.frames(h.get_tree(), 3)
	print("PASS Deformer row opens existing ", mode, " owner without changing assignments")

static func warp_row(h, a, b, c, history):
	var layers = h.workspace.layers
	var tree = h.get_tree()
	var w = h.edit_screen
	var warp = a.warp
	var initial = warp.grid.duplicate(true)
	var version = history.get_version()
	layers.show()
	await Pointer.frames(tree, 5)
	var order = layers.order.duplicate()
	var z = order.map(func(n): return n.z_index)
	var row = find(layers, "warp", warp)
	var r = layers.deformers.entries[row]
	assert(r.owner == a.warp_space and r.members.size() == 2 and a in r.members and b in r.members)
	assert(c not in r.members and not row.is_selectable(0) and row.get_metadata(0) == null)
	assert(row not in layers.items.values() and row not in layers.order)
	assert(layers.layer_caption(a) in row.get_text(0) and layers.layer_caption(b) in row.get_text(0))
	await click(h, row)
	assert(h.chosen in [a, b] and w.mode == "pick")
	assert(layers.items[a].get_custom_color(0) == layers.items[b].get_custom_color(0))
	assert(layers.items[c].get_custom_color(0) != layers.items[a].get_custom_color(0))
	for code in [KEY_F2, KEY_DELETE]:
		preload("window_gesture_check.gd").key(code)
		await Pointer.frames(tree, 3)
		assert(not layers.rename_dialog.visible and history.get_version() == version and layers.order == order)
	row = find(layers, "warp", warp)
	var pos = layers.list.get_item_area_rect(row, 0).get_center()
	assert(layers.drag_layer(pos) == null)
	assert(not layers.can_drop_layer(pos, {"atelier_layers": [h.chosen], "scene": layers.scene}))
	await click(h, row, -1, true)
	assert(w.mode == "warp" and h.warp_tool.warp == warp and h.warp_tool.members.size() == 2)
	await click(h, find(layers, "warp", warp), layers.deformers.HANDLES)
	assert(not h.effect_context.overlay_visible() and a.warp == warp and b.warp == warp)
	var p = w.canvas.global_position + h.warp_tool.points()[4]
	Pointer.drag(tree, p, p + Vector2(17, -6))
	assert(warp.grid == initial and history.get_version() == version)
	await click(h, find(layers, "warp", warp), layers.deformers.HANDLES)
	assert(h.effect_context.overlay_visible() and history.get_version() == version)
	w.choose("pick")
	await Pointer.frames(tree, 3)
	await click(h, layers.items[b], 1)
	assert(layers.effective_locked(b))
	await click(h, find(layers, "warp", warp), layers.deformers.OPEN)
	assert(w.mode == "pick" and layers.layer_caption(b) in layers.status.text)
	assert(history.get_version() == version + 1 and warp.grid == initial)
	assert(History.native(w))
	await Pointer.frames(tree, 4)
	assert(not layers.effective_locked(b) and layers.order == order and order.map(func(n): return n.z_index) == z)
	assert(history.get_version() == version and not c.warp)
	print("PASS Warp row A+B, C excluded, no sorting, exact entry, handles, B lock and native Undo")
