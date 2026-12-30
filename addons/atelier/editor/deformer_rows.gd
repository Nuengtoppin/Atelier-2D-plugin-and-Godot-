@tool
extends RefCounted

# Project existing bindings into the Layers Tree. No drawing metadata, scene
# nodes, Z slots, or persistent identifiers belong to these rows.
const L = preload("localization.gd")
const Art = preload("../runtime/art.gd")
const Layer = preload("../runtime/layer.gd")
const INSPECT = 30
const OPEN = 31
const HANDLES = 32
const TITLES = {"warp": "Warp", "weights": "Mesh", "surface": "Surface"}

var entries := {}
var sections := {}
var highlighted := {}
var focused := false

static func _entry(index: Dictionary, mode: String, key, owner, figure) -> Dictionary:
	if not index[mode].has(key):
		index[mode][key] = {"mode": mode, "key": key, "owner": owner, "figure": figure, "members": []}
	var r: Dictionary = index[mode][key]
	if r.figure != figure: r.figure = null
	return r

# Keep the signature independent of brush motion, field samples and Warp.grid.
static func describe(rows: Array) -> Array:
	var index := {"warp": {}, "weights": {}, "surface": {}}
	for pair in rows:
		var n = pair[0]
		if n is Layer and n.field: _entry(index, "weights", n, n, n.figure)
		if not n is Art: continue
		if n.warp:
			_entry(index, "warp", n.warp, n.warp_space, n.figure).members.append(n)
		var skin = n.skin_owner()
		if skin: _entry(index, "weights", skin, skin, n.figure).members.append(n)
		if not n.relief.is_empty(): _entry(index, "surface", n, n, n.figure)
		var target = n.surface_target
		if target is Art and n.has_surface():
			_entry(index, "surface", target, target, n.figure).members.append(n)
	return index.warp.values() + index.weights.values() + index.surface.values()

func reset() -> Dictionary:
	var folds := {}
	for figure in sections:
		if is_instance_valid(sections[figure]): folds[figure] = sections[figure].collapsed
	sections.clear()
	entries.clear()
	return folds

func build(layers, bindings: Array, folds: Dictionary):
	if highlighted not in bindings:
		highlighted = {}
		focused = false
	for r in bindings:
		if not sections.has(r.figure):
			var parent = layers.items.get(r.figure, layers.list.get_root())
			var section: TreeItem = layers.list.create_item(parent, 0)
			section.set_text(0, L.pair("Деформеры", "Deformers"))
			section.set_custom_color(0, Color("69dfc4"))
			section.set_selectable(0, false)
			section.set_selectable(1, false)
			section.collapsed = folds.get(r.figure, false)
			sections[r.figure] = section
		var item: TreeItem = layers.list.create_item(sections[r.figure])
		entries[item] = r
		item.set_selectable(0, false)
		item.set_selectable(1, false)
		var owner_name = layers.layer_caption(r.owner) if is_instance_valid(r.owner) else "?"
		var names = r.members.map(func(n): return layers.layer_caption(n))
		var label := "%s · %d · %s" % [TITLES[r.mode], names.size(), owner_name]
		if names: label += " → " + ", ".join(names)
		item.set_text(0, label)
		item.add_button(1, layers.host.workspace.icon("GuiVisibilityVisible"), HANDLES)
		item.add_button(1, layers.host.workspace.icon("Edit"), OPEN)

static func _target(r: Dictionary):
	# Warp space can also contain completely unrelated siblings.
	return r.members[0] if r.mode == "warp" else r.owner

static func _active(h, r: Dictionary) -> bool:
	if not h.edit_screen.active or h.edit_screen.mode != r.mode: return false
	match r.mode:
		"warp": return h.warp_tool.active and h.warp_tool.warp == r.key
		"weights": return h.weights.target == r.owner
		"surface": return h.surface.leader == r.owner
	return false

# A child can be removed while the dock is hidden, before its deferred rebuild.
# Never hand a freed member to get_path_to(), or open the surviving subset.
static func _detached(r: Dictionary) -> bool:
	return not is_instance_valid(r.owner) or not r.owner.is_inside_tree() or r.members.any(
		func(n): return not is_instance_valid(n) or not n.is_inside_tree())

static func _reason(layers, r: Dictionary) -> String:
	if _detached(r):
		return L.pair("Опора недоступна.", "Owner unavailable.")
	if r.mode == "warp" and (r.key.grid.is_empty() or r.members.any(func(n): return n.warp_space != r.owner)):
		return L.pair("Проверьте общую опору Warp.", "Check the shared Warp space.")
	for n in r.members + [r.owner]:
		if layers.effective_locked(n):
			return layers.layer_caption(n) + L.pair(" · снимите замок со слоя или его группы.", " · unlock this layer or its group.")
		if not n.is_visible_in_tree():
			return layers.layer_caption(n) + L.pair(" · покажите слой и его группу.", " · show this layer and its group.")
		if layers.protected(n):
			return layers.layer_caption(n) + L.pair(" · откройте исходную сцену.", " · open the source scene.")
	return ""

func sync(layers, query: String, scope):
	var h = layers.host
	var shown := {}
	for item in entries:
		var r: Dictionary = entries[item]
		if _detached(r):
			item.visible = false
			continue
		var targets = r.members if r.mode == "warp" else r.members + [r.owner]
		var paths = r.members.map(func(n): return str(layers.scene.get_path_to(n)))
		var owner_path := str(layers.scene.get_path_to(r.owner)) if is_instance_valid(r.owner) and r.owner.is_inside_tree() else "?"
		var title: String = L.pair("Опора · ", "Owner · ") + owner_path + "\n" + "\n".join(paths)
		var section: TreeItem = sections[r.figure]
		item.visible = (not scope or targets.all(func(n): return is_instance_valid(n) and h.picking.inside(n))) and (
			query.is_empty() or (section.get_text(0) + " " + item.get_text(0) + " " + title).to_lower().contains(query))
		if not item.visible: continue
		shown[section] = true
		if not query.is_empty():
			var parent := section
			while parent and parent != layers.list.get_root():
				parent.visible = true
				parent.collapsed = false
				parent = parent.get_parent()
		var why := _reason(layers, r)
		var active := _active(h, r)
		var lit: bool = active or (r == highlighted and h.chosen == _target(r))
		var eye: bool = active and h.effect_context.overlay_visible()
		var ws = h.workspace
		var hint := L.pair("Щелчок — Inspector · двойной — править", "Click to inspect · double-click to edit")
		item.set_tooltip_text(0, (why if why else hint) + "\n" + title)
		item.set_custom_color(0, Color("ffb64f") if why else (Color("69dfc4") if lit else layers.list.get_theme_color("font_color")))
		item.set_button(1, 0, ws.icon("GuiVisibilityVisible" if eye else "GuiVisibilityHidden"))
		item.set_button_disabled(1, 0, not active or not why.is_empty())
		var eye_tip := L.pair("Сначала откройте этот инструмент", "Open this tool first")
		item.set_button_tooltip_text(1, 0, h.effect_context.effects.overlay.tooltip_text if active else eye_tip)
		item.set_button(1, 1, ws.icon("Lock" if why else "Edit"))
		item.set_button_tooltip_text(1, 1, why if why else L.pair("Править", "Edit") + " " + TITLES[r.mode])
		if lit and not why:
			for n in targets:
				if layers.items.has(n): layers.items[n].set_custom_color(0, Color("69dfc4"))
	for section in sections.values(): section.visible = shown.has(section)

func owns(item) -> bool:
	return item != null and (entries.has(item) or item in sections.values())

func handle(layers, event) -> bool:
	var tree = layers.list
	if focused and event is InputEventKey and event.pressed:
		if event.is_command_or_control_pressed() and event.keycode in [KEY_X, KEY_C, KEY_V, KEY_D, KEY_G]: return true
		if event.keycode in [KEY_F2, KEY_DELETE, KEY_BACKSPACE]: return true
		if event.keycode in [KEY_UP, KEY_DOWN, KEY_HOME, KEY_END]:
			focused = false
			highlighted = {}
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			if highlighted: request(layers, highlighted, OPEN)
			return true
	if not event is InputEventMouseButton or not event.pressed or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	var item = tree.get_item_at_position(event.position)
	focused = owns(item)
	highlighted = entries.get(item, {})
	if not focused: return false
	if event.button_index == MOUSE_BUTTON_RIGHT: return true
	if not highlighted or tree.get_button_id_at_position(event.position) >= 0: return false
	request(layers, highlighted, OPEN if event.double_click else INSPECT)
	return true

func request(layers, r: Dictionary, action: int, from_inspector := false):
	# Rebuild first, outside Tree's input callback. Undo / scene changes can
	# invalidate an old row before dispatch. Never call Warp.open on a free Art.
	layers.pending_selection = false
	layers.schedule()
	_dispatch.call_deferred(layers, r, action, from_inspector)

func _dispatch(layers, r: Dictionary, action: int, from_inspector: bool):
	if not layers.alive or layers.scene != EditorInterface.get_edited_scene_root() or r not in entries.values(): return
	var h = layers.host
	var w = h.edit_screen
	var why := _reason(layers, r)
	if not why: why = layers.pose_lock_reason()
	if not why and (h.rig.has_preview() or (w.active and (w.locked or w.transient_history()))):
		why = L.pair("Сначала завершите жест или предпросмотр.", "Finish the gesture or preview first.")
	if why:
		layers.status.text = why
		return
	if action == HANDLES:
		if _active(h, r):
			h.effect_context.effects.overlay.button_pressed = not h.effect_context.overlay_visible()
		return
	var target = _target(r)
	if not h.picking.allowed(target) or not h.picking.inside(target): return
	if not r.members.all(func(n): return h.picking.inside(n)): return
	if action == OPEN:
		var reason: String = h.workspace.path_scope_reason(r.mode, r.mode == "warp")
		if reason:
			layers.status.text = reason
			return
	if w.active and w.mode == r.mode and not _active(h, r):
		h.effect_context.effects.overlay.button_pressed = true
	# Inspecting a shared Warp must not collapse an existing group or
	# contour selection to the first member. Keep the Layers guards above.
	var selected: Array = h.warp_tool.drawings() if from_inspector and w.active and r.mode == "warp" else []
	var keep_scope := not selected.is_empty() and selected.all(func(a): return a in r.members and a.warp == r.key)
	if not keep_scope: h.picking.select_nodes([target])
	highlighted = r
	layers.schedule()
	if action != OPEN or (not keep_scope and h.chosen != target) or not layers.guard(r.mode): return
	if r.mode == "warp" and not keep_scope and (target.warp != r.key or h.warp_tool.drawings() != [target]): return
	h.effect_context.effects.overlay.button_pressed = true
	h.workspace.run(r.mode, r.mode == "warp")
	if r.mode == "surface" and h.surface.leader != target and h.surface.is_visible_in_tree():
		var choices = h.surface.leaders
		for i in choices.item_count:
			if choices.get_item_metadata(i)[0] == target:
				choices.select(i)
				h.surface.select_leader(i)
				break
