extends SceneTree

const Handles = preload("res://addons/atelier/editor/line_handles.gd")
const Profile = preload("res://addons/atelier/runtime/ink_profile.gd")
const Shape = preload("res://addons/atelier/runtime/shape.gd")

func _initialize():
	var shape := Shape.new()
	shape.curve = Curve2D.new()
	var path := PackedVector2Array([Vector2.ZERO, Vector2(100, 0), Vector2(100, 80)])
	for point in path:
		shape.curve.add_point(point)
	shape.closed = false
	shape.width = 10.0
	shape.ensure_ids()
	var pin := Profile.new_pin(shape, 0.25, Vector3(3.0, 0.25, 0.75))
	shape.line_style = {"profile": [pin], "end": {"cap": "taper", "length": 20.0, "tip": 0.25}}
	var original := shape.line_style.duplicate(true)
	var marks := [0.0, 1.0, 2.0]
	for orientation in [1.0, -1.0]:
		var xf := Transform2D(Vector2(-2, 0), Vector2(0.5, 3), Vector2(75, 35))
		var guide := Handles.project(shape, path, marks, xf, orientation, 1.0)
		var stored: Dictionary = guide.handles[0]
		var live := Handles.sample(shape, guide, 0.25, Vector3(3, 0.25, 0.75), 1.0)
		assert(stored.id == pin.id and live.t == 0.25)
		for key in ["center", "axis", "l", "r", "a", "alpha"]:
			assert(stored[key] == live[key])
		var normal := xf.basis_xform(Vector2.UP * orientation) * 5.0
		assert(stored.center == xf * Vector2(25, 0) and stored.axis == normal)
		assert(stored.l.is_equal_approx(stored.center + normal * 3.0))
		assert(stored.r.is_equal_approx(stored.center - normal.normalized() * 12.0))
		assert(Handles.nearest(stored, stored.a, 5.0) == "a")
		assert(is_equal_approx(Handles.pick(guide, stored.center).t, 0.25))
		var end: Dictionary = Handles.ends(shape, guide, 1.0)[0]
		assert(end.center.is_equal_approx(xf * Vector2(100, 60)) and end.tip == xf * path[-1])
		assert(Handles.corner(shape, guide, 0, 1.0).is_empty())
		assert(Handles.corner(shape, guide, 1, 1.0).center == xf * path[1])
	print("PASS line handles share a projection for reflected strokes, opacity, tapers and corners")

	# Existing pins may extend beyond the first fillet mark. Hover sampling
	# must stop at that mark without moving the saved pin or editing its ID.
	var trimmed := Handles.project(shape, path, [0.5, 1.0, 2.0], Transform2D.IDENTITY, 1.0, 1.0)
	assert(trimmed.handles[0].center == Vector2(-50, 0))
	assert(Handles.sample(shape, trimmed, 0.25, Vector3.ONE, 1.0).center == Vector2.ZERO)
	assert(shape.line_style == original and shape.point_ids.has(pin.anchor))
	assert(Handles.project(shape, path, [0.0], Transform2D.IDENTITY, 1.0, 1.0).is_empty())
	print("PASS trimmed intervals preserve stored positions and clamp hover samples independently")
	quit()
