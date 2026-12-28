extends SceneTree

const Warp = preload("res://addons/atelier/runtime/warp.gd")
const Cage = preload("res://addons/atelier/runtime/cage.gd")

func compare(warp: Warp, path: PackedVector2Array, xf: Transform2D, gain: float):
	# A non-null empty mark list keeps the uncached implementation, without
	# adding material samples or a mask. Require bit-exact point equality.
	var expected = warp.deform(path, [], xf, {}, gain)
	assert(warp.deform(path, null, xf, {}, gain) == expected)
	assert(warp.deform(path, null, xf, {}, gain) == expected)

func _initialize():
	var warp = Warp.new()
	var grid = Cage.grid(Rect2(10, -20, 200, 190))
	grid.smooth = true
	grid.delta[4] = Vector2(18, 7)
	warp.grid = grid
	assert(warp.active and not warp.limited)
	var first = PackedVector2Array([Vector2(-1, 0), Vector2(110, 75), Vector2(240, 150)])
	var second = PackedVector2Array([Vector2(12, 0), Vector2(127, 89), Vector2(34, 128), Vector2(12, 0)])
	var mirrored = Transform2D(0.13, Vector2(-1.3, 0.9), 0.07, Vector2(190, 0))
	for gain in [1.0, 0.0, 0.35, 1.15]:
		compare(warp, first, Transform2D.IDENTITY, gain)
		compare(warp, second, mirrored, gain)
	assert(warp._subdivisions.size() == 2)
	var changed = grid.duplicate(true)
	changed.delta[4] = Vector2(-12, 21)
	warp.grid = changed
	compare(warp, first, Transform2D.IDENTITY, 0.7)
	compare(warp, second, mirrored, 0.9)
	assert(warp._subdivisions.size() == 2)
	var before = warp._stored_points
	var marks = [0.0, 1.0, 2.0]
	var line = warp.deform(first, marks, Transform2D.IDENTITY)
	assert(line.size() == marks.size() and marks.front() == 0.0 and marks.back() == 2.0)
	assert(warp._stored_points == before)
	print("PASS shared smooth Warp keeps both paths, live gains, pose and marks")

	changed = changed.duplicate(true)
	changed.box = Rect2(-20, 20, 235, 185)
	warp.grid = changed
	compare(warp, first, Transform2D.IDENTITY, 1.0)
	assert(warp._subdivisions.size() == 1)
	for i in Warp.MAX_SPLITS + 10:
		first[1] += Vector2(0.125, -0.07)
		compare(warp, first, Transform2D.IDENTITY, 0.75)
		assert(warp._subdivisions.size() <= Warp.MAX_SPLITS)
		assert(warp._stored_points <= Warp.MAX_SPLIT_POINTS)
	compare(warp, second, mirrored, 1.0)
	var other = Warp.new()
	other.grid = grid
	compare(other, second, mirrored, 1.0)
	assert(other._subdivisions.size() == 1 and warp._subdivisions.size() == Warp.MAX_SPLITS)
	assert(warp.duplicate()._subdivisions.is_empty())
	# A short input can still cross hundreds of field edges per segment.
	var zigzag := PackedVector2Array()
	for i in 270:
		zigzag.append(Vector2(-30, 0) if i % 2 == 0 else Vector2(220, 220))
	var expected = warp.deform(zigzag, [], Transform2D.IDENTITY)
	assert(warp.deform(zigzag, null, Transform2D.IDENTITY) == expected)
	assert(warp.split.is_empty() and warp._stored_points <= Warp.MAX_SPLIT_POINTS)
	print("PASS Warp invalidation, bounded storage and independent instances")
	quit()
