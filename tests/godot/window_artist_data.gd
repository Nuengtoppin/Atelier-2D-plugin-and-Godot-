@tool
extends RefCounted

## Shared by two editor sessions and a runtime with no editor APIs.
const OUT = "res://tests/proof/WindowArtist.tscn"
const EXPECTED = "res://tests/proof/WindowArtist.bin"
const Art = preload("res://addons/atelier/runtime/art.gd")
const Controller = preload("res://addons/atelier/runtime/motion/controller.gd")

var ink: Art
var mesh: Art
var neighbor: Art
var thread: Art
var motion: Controller

static func record(root, layers: Array, snapshots: Array):
	var paths = layers.map(func(layer): return root.get_path_to(layer))
	var file := FileAccess.open(EXPECTED, FileAccess.WRITE)
	assert(file != null)
	file.store_var([paths, snapshots, layers[0].warp.grid.delta, layers[1].skin_data, layers[2].seam_rules, layers[3].patch_rule.spans])
	file.close()

static func check_points(a: PackedVector2Array, b: PackedVector2Array):
	assert(a.size() == b.size())
	for i in a.size():
		assert(a[i].distance_to(b[i]) < 0.001)

static func check_drawing(art: Art, expected: Array):
	assert(art.document.shapes.size() == expected.size())
	for index in expected.size():
		var shape = art.document.shapes[index]
		assert(shape.svg_id == expected[index][0] and shape.point_ids == expected[index][1])
		var points := PackedVector2Array()
		for i in shape.curve.point_count:
			points.append(shape.curve.get_point_position(i))
			points.append(shape.curve.get_point_in(i))
			points.append(shape.curve.get_point_out(i))
		check_points(points, expected[index][2])

func _init(root: Node):
	var file := FileAccess.open(EXPECTED, FileAccess.READ)
	assert(file != null)
	var saved = file.get_var()
	file.close()
	var paths = saved[0]
	var layers = paths.map(func(path): return root.get_node(path))
	for i in layers.size():
		check_drawing(layers[i], saved[1][i])
	ink = layers[0]
	mesh = layers[1]
	neighbor = layers[2]
	thread = layers[3]
	motion = ink.figure.get_node("AtelierMotion")
	assert(ink.driver and ink.driver.get_parent() is Bone2D and ink.figure.is_ancestor_of(ink.driver))
	assert(ink.has_warp() and ink.warp_space == ink and not ink.warp.grid.delta[4].is_zero_approx())
	check_points(ink.warp.grid.delta, saved[2])
	var rest: Dictionary = saved[3]
	check_points(mesh.field.rest, rest.vertices)
	assert(mesh.skin_data.faces == rest.faces and mesh.skin_data.order == rest.order)
	assert(mesh.skin_data.maps.size() == 2 and not mesh.field.missing)
	for id in rest.maps:
		var weights = mesh.skin_data.maps[id]
		assert(weights.size() == rest.vertices.size())
		for i in weights.size():
			assert(is_equal_approx(weights[i], rest.maps[id][i]))
	assert(neighbor.seam_guides[0] == mesh and neighbor.seam_rules == saved[4])
	assert(thread.patch_mask == mesh and thread.dynamic(thread.document.shapes[0]))
	assert(thread.patch_rule.spans.size() == saved[5].size())
	for i in saved[5].size():
		assert(thread.patch_rule.spans[i].is_equal_approx(saved[5][i]))
	assert(motion.auto_motors and motion.motors.size() == 1 and motion.motors.values()[0].kind == "warp")
