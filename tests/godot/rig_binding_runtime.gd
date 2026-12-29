@tool
extends Node

## Test-only child added to the disposable rig scene. At runtime verify
## the serialized pose and a round trip to rest before acknowledging F6.
const RECEIPT = "res://.godot/atelier_play_result.json"
@export_storage var drawings: Array
@export_storage var sources: Array
@export_storage var ids: Array
@export_storage var channels: Array
@export_storage var weights: Dictionary
@export_storage var neutral: Array
@export_storage var posed: Array


static func geometry(parts: Array) -> Array:
	var result := []
	for art in parts:
		var path = art.document.shapes[0]
		var world = art.global_transform * path.matrix
		result.append(world * art.anchors(path))
		result.append(world * art.contour(path))
	return result


func matches(reference: Array) -> bool:
	var parts := drawings.map(func(path): return get_parent().get_node(path))
	var bones := sources.map(func(path): return get_parent().get_node(path))
	if parts[0].driver != bones[1] or parts[1].driver or parts[2].driver or parts[2].field:
		return false
	if not parts[1].field or parts[1].field.missing or parts[1].field.order != channels:
		return false
	for id in channels:
		var actual = parts[1].field.maps.get(id, [])
		if actual.size() != weights[id].size():
			return false
		for i in actual.size():
			if not is_finite(actual[i]) or absf(actual[i] - weights[id][i]) > 0.00001:
				return false
	if bones[1].get_parent() != bones[0] or bones[2].get_parent() != bones[0]:
		return false
	if not is_equal_approx(bones[3].get_bone_angle(), PI/2) or bones[3].get_length() != 100:
		return false
	if parts.map(func(n): return n.document.shapes[0].point_ids) != ids:
		return false
	var now = geometry(parts)
	for i in now.size():
		if now[i].size() != reference[i].size():
			return false
		for j in now[i].size():
			if not now[i][j].is_finite() or now[i][j].distance_to(reference[i][j]) > 0.03:
				return false
	return true


func _ready():
	if Engine.is_editor_hint():
		return
	var tree = get_tree()
	for i in 10: await tree.process_frame
	assert(matches(posed))
	var root_bone = get_parent().get_node(sources[0])
	var angle = root_bone.rotation
	assert(absf(rad_to_deg(angle_difference(root_bone.rest.get_rotation(), angle)) - 38) < 0.01)
	root_bone.rotation = root_bone.rest.get_rotation()
	for i in 8: await tree.process_frame
	assert(matches(neutral))
	root_bone.rotation = angle
	for i in 8: await tree.process_frame
	assert(matches(posed))
	var path = tree.current_scene.scene_file_path
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image = tree.root.get_texture().get_image()
		assert(not image.is_empty() and image.save_png(path.get_basename() + ".png") == OK)
	print("PASS Rig runtime 38 -> 0 -> 38, rigid A, weighted B, free C, IDs, anchors and contours within 0.03")
	var file = FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify({"path":path,"pid":OS.get_process_id(),"rig":true}))
	file.close()
