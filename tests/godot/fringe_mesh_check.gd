extends SceneTree

const Renderer = preload("res://addons/atelier/runtime/screen_renderer.gd")
const FILL = Color(0.75, 0.125, 0.5, 0.375)

func _initialize():
	var box := PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(8, 5), Vector2(0, 5)])
	var ring := Renderer.fringe_mesh(box, FILL)
	assert(ring.points.size() == 8 and ring.colors.size() == 8 and ring.indices.size() == 24)
	for i in box.size():
		var j := 2 * i
		var next := 2 * ((i + 1) % box.size())
		assert(ring.points[j] == box[i] and ring.colors[j] == FILL)
		assert(ring.colors[j + 1] == Color(FILL, 0.0))
		assert(ring.indices.slice(6 * i, 6 * (i + 1)) == PackedInt32Array([j, j + 1, next, next, j + 1, next + 1]))
	assert(ring.points[1].is_equal_approx(Vector2(-1, -1)))
	var closed := box.duplicate()
	closed.insert(1, Vector2(0.0001, 0.0001))
	closed.append(closed[0])
	assert(Renderer.fringe_mesh(closed, FILL) == ring)
	box.reverse()
	var reversed := Renderer.fringe_mesh(box, FILL)
	assert(reversed == Renderer.fringe_mesh(box, FILL, -1.0))
	for i in 4:
		assert(reversed.points[2 * i + 1] == ring.points[2 * (3 - i) + 1])
	print("PASS fringe closes the exterior in both directions and keeps translucent inner colors")

	var fold := PackedVector2Array([Vector2.ZERO, Vector2(5, 0), Vector2(5, 5), Vector2(4.9, 4), Vector2(0, 5)])
	var reentrant := Renderer.fringe_mesh(fold, FILL, 1.0, 3.0, true)
	var offset: Vector2 = reentrant.points[7] - fold[3]
	for i in [2, 4]:
		var edge := fold[i] - fold[3]
		assert(absf(offset.dot(edge.normalized())) <= edge.length() * 0.5 + 0.00001)
	var flat := PackedVector2Array([Vector2.ZERO, Vector2.ONE, Vector2(2, 2)])
	assert(Renderer.fringe_mesh(flat, FILL).is_empty())
	assert(Renderer.fringe_mesh(PackedVector2Array([Vector2.ZERO, Vector2.ZERO]), FILL).is_empty())
	print("PASS folded fringe limits short turns and rejects degenerate outlines")

	# An outline may be traced in either direction and can start on the
	# second or third vertex of a face. Other islands must remain separate.
	var island := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.UP])
	island.append_array(PackedVector2Array([Vector2(3, 0), Vector2(4, 0), Vector2(4, 1)]))
	var faces := PackedInt32Array([0, 1, 2, 3, 4, 5])
	var signs := Renderer._boundary_signs(island, faces, {2: true})
	assert(signs[Vector2i(2, 0)] == -1.0 and not signs.has(Vector2i(3, 4)))
	var mirrored := Renderer._boundary_signs(Transform2D.FLIP_X * island, faces, {1: true, 5: true})
	assert(mirrored[Vector2i(2, 0)] == 1.0 and mirrored[Vector2i(4, 5)] == -1.0)
	var strips := PackedInt32Array()
	strips.resize(42)
	Renderer._ring_indices(strips, 0, 3)
	Renderer._ring_indices(strips, 6, 4)
	assert(strips.slice(12, 18) == PackedInt32Array([4, 5, 0, 0, 5, 1]))
	assert(strips.slice(36, 42) == PackedInt32Array([12, 13, 6, 6, 13, 7]))
	print("PASS mirrored profile boundaries keep each dash ring independent")
	quit()
