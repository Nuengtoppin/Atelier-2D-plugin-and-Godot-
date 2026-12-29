@tool
extends RefCounted

## One short-lived, read-only projection of the explicit Bind scope. The menu,
## counters and Undo action use the same owners. Never promote a selected
## child to its skin owner or a parent with a rigid assignment.
const Art = preload("../runtime/art.gd")
const Layer = preload("../runtime/layer.gd")
const Param = preload("../runtime/parameter.gd")
const Weights = preload("vertex_weights.gd")
const L = preload("localization.gd")

var title: String
var total := 0
var linked := 0
var weighted := 0
var skipped := 0
var reasons := {}
var attach := []
var by_bone := {}
var coverage := {}
var _rig
var _bones: Array
var _sources = null
var _single


func _init(rig, selected: Array):
	_rig = rig
	_bones = rig.bones()
	title = L.pair("Выбор", "Selection")
	if selected.size() == 1 and is_instance_valid(selected[0]):
		title = rig.host.workspace.layers.layer_caption(selected[0])
		if selected[0] is Art or not rig.host.edit_screen.active:
			_single = selected[0]
	var included := {}
	for node in selected:
		if _in_scope(node):
			included[node] = true
		else:
			_skip(1, L.pair("вне группы", "out of scope"))
	for node in included:
		var parent = node.get_parent()
		while parent and not included.has(parent):
			parent = parent.get_parent()
		if not parent:
			_collect(node)


func _in_scope(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and (node == _rig.root or (
			_rig.targets.has(node) and node.figure == _rig.root and _rig.root.is_ancestor_of(node)))


func _skip(count: int, why: String):
	skipped += count
	reasons[why] = reasons.get(why, 0) + count


func _record(node, bone):
	if not by_bone.has(bone):
		by_bone[bone] = []
	by_bone[bone].append(node)


func _mesh(node, count: int):
	weighted += count
	var data = node.skin_data
	var field = node.field
	if field.maps.is_empty():
		_skip(count, L.pair("сетка без костей", "mesh without bones"))
		return
	if not data.get("protected_weights", {}).is_empty():
		_skip(count, L.pair("защита весов", "protected weights"))
		return
	if _sources == null:
		_sources = Param.source_map(_rig.root)
	var valid := []
	for id in field.order:
		var bone = _sources.get(str(id))
		if (not _bones.has(bone) or valid.has(bone) or not field.maps.has(id)
				or field.maps[id].size() != field.rest.size()):
			_skip(count, L.pair("проверьте ID костей и веса", "check bone IDs and weights"))
			return
		valid.append(bone)
	if valid.size() != field.maps.size():
		_skip(count, L.pair("проверьте каналы весов", "check weight channels"))
		return
	linked += count
	for bone in valid:
		_record(node, bone)


func _collect(node):
	var layers = _rig.host.workspace.layers
	var descendants = node.find_children("*", "Node2D", true, false).filter(
			func(c): return c is Layer and c.figure == _rig.root and c.has_meta("artwork"))
	var split = node == _rig.root or descendants.any(
			func(c): return is_instance_valid(c.driver) or c.field != null or layers.protected(c))
	if node == _rig.root or (split and not is_instance_valid(node.driver)
			and not node.skin_owner() and not node.upstream() and not layers.protected(node)):
		# Keep a clean folder as one rigid unit; split only around existing
		# assignments or protected subtrees. Count each drawing once.
		for child in descendants:
			var parent = child.get_parent()
			while parent != node and not parent is Layer:
				parent = parent.get_parent()
			if parent == node:
				_collect(child)
		if node is Art:
			total += 1
			_skip(1, L.pair("связанные потомки", "linked children"))
		return
	var count: int = descendants.filter(func(c): return c is Art).size() + int(node is Art)
	total += count
	if count == 0:
		return
	coverage[node] = count
	if not node.is_visible_in_tree():
		_skip(count, L.pair("скрыто", "hidden"))
	elif layers.effective_locked(node):
		_skip(count, L.pair("замок", "locked"))
	elif layers.protected(node, true) or descendants.any(func(c): return layers.protected(c)):
		_skip(count, L.pair("защищено", "protected"))
	elif split:
		_skip(count, L.pair("вложенные назначения", "nested assignments"))
	elif node.field != null and not is_instance_valid(node.driver):
		_mesh(node, count)
	elif node.skin_owner() != null or (node.upstream() and _single != node):
		_skip(count, L.pair("выберите папку со связью", "select the bound owner"))
	elif is_instance_valid(node.driver):
		if not _bones.has(node.driver):
			_skip(count, L.pair("чужой скелет", "other skeleton"))
			return
		linked += count
		_record(node, node.driver)
		# Only an explicitly targeted single drawing can replace its driver.
		if _single == node:
			attach.append(node)
	else:
		attach.append(node)


func affected(owners: Array) -> int:
	var count := 0
	for owner in owners:
		count += coverage[owner]
	return count


func summary() -> String:
	var direct := 0
	for owners in by_bone.values():
		direct += owners.size()
	var result = L.pair("Связей %d · рисунков %d/%d", "Links %d · drawings %d/%d") % [direct, linked, total]
	if skipped:
		result += L.pair(" · пропуск %d", " · skipped %d") % skipped + skip_reasons()
	return result


func skip_reasons() -> String:
	var result := ""
	for why in reasons:
		result += " · " + why
		if reasons.size() > 1:
			result += " × %d" % reasons[why]
	return result


## Remove a channel in place on a deep copy, preserving the authored mesh,
## ordered bone IDs, pose offsets and all unrelated maps. The last channel
## leaves an ordinary unweighted mesh. Never regenerate weights by distance.
static func without_channel(node, bone) -> Dictionary:
	var id = bone.get_meta(Param.ID, "")
	var data = node.skin_data.duplicate(true)
	var maps: Dictionary = data.maps
	if maps.size() > 1:
		for i in node.field.rest.size():
			Weights.normalize(maps, id, i, 0.0)
	maps.erase(id)
	if data.has("order"):
		data.order.erase(id)
	return data
