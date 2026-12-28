extends SceneTree

## Exercise the shipped resources before any editor suite generates assets.
## No editor classes, save calls or scene-tree side effects are required.

const Art = preload("res://addons/atelier/runtime/art.gd")
const Shape = preload("res://addons/atelier/runtime/shape.gd")
var shapes := 0
var anchors := 0
var stored_ids := 0
var paths: Array[String] = ["res://Workshop.tscn"]
var saved: Dictionary[Shape, PackedStringArray] = {}

func collect(directory: String):
	for file in DirAccess.get_files_at(directory):
		if file.get_extension() in ["tscn", "tres"]:
			paths.append(directory.path_join(file))
	for folder in DirAccess.get_directories_at(directory):
		collect(directory.path_join(folder))

func remember_saved_ids(scene: PackedScene):
	var state := scene.get_state()
	for i in state.get_node_count():
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i, j) != &"document":
				continue
			var document = state.get_node_property_value(i, j)
			if not document is Dictionary:
				continue
			for shape in document.get("shapes", []):
				if shape is Shape and not saved.has(shape):
					saved[shape] = shape.point_ids.duplicate()
					stored_ids += shape.point_ids.size()

func inspect_node(node: Node, result: Array):
	result.append([node.name, node.get_class()])
	if node is Art:
		for shape in node.document.get("shapes", []):
			assert(shape is Shape)
			shapes += 1
			var points := PackedVector2Array()
			if shape.curve:
				var count: int = shape.curve.point_count
				assert(shape.point_ids.size() >= count)
				for i in count:
					assert(not shape.point_ids[i].is_empty())
					points.append(shape.curve.get_point_position(i))
					points.append(shape.curve.get_point_in(i))
					points.append(shape.curve.get_point_out(i))
				anchors += count
			var ids: PackedStringArray = saved.get(shape, PackedStringArray())
			for i in ids.size():
				assert(shape.point_ids[i] == ids[i])
			# Legacy shapes can acquire new point IDs in memory. Compare only
			# IDs present in the file when printing cross-revision diagnostics.
			result.append([shape.svg_id, ids, points, shape.closed, shape.matrix, shape.fill, shape.stroke, shape.width])
	for child in node.get_children():
		inspect_node(child, result)

func _initialize():
	collect("res://examples")
	collect("res://addons/atelier/runtime")
	collect("res://tests/imported")
	for name in ["Combined_PairedContact", "Combined_SharedCage", "TieIntegrated_Run_6820727", "TieIntegrated_Run_6987185"]:
		paths.append("res://tests/proof/" + name + ".tscn")
	paths.sort()
	var scenes: Array[PackedScene] = []
	var resources := 0
	for path in paths:
		var asset = load(path)
		assert(asset and asset.resource_path == path, path)
		if asset is PackedScene:
			assert(asset.can_instantiate(), path)
			remember_saved_ids(asset)
			scenes.append(asset)
		else:
			assert(path.ends_with(".tres"), path)
			if asset is Curve:
				assert(asset.point_count >= 2 and is_finite(asset.sample(0.5)))
			elif path.begins_with("res://examples/Mole/Behaviors/"):
				assert(asset.get_script() != null and not asset.id.is_empty(), path)
			resources += 1
	print("PASS loaded ", scenes.size(), " scenes and ", resources, " native resources without an editor")
	for scene in scenes:
		var instance := scene.instantiate()
		assert(instance != null, scene.resource_path)
		var data := []
		inspect_node(instance, data)
		if "--asset-digests" in OS.get_cmdline_user_args():
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(var_to_bytes(data))
			print("ASSET ", scene.resource_path, " ", digest.finish().hex_encode())
		instance.free()
	assert(scenes.size() >= 47 and resources >= 5 and stored_ids > 0 and anchors > 0)
	print("PASS instantiated artwork with ", shapes, " shapes, ", anchors, " anchors and ", stored_ids, " authored IDs")
	saved.clear()
	quit()
