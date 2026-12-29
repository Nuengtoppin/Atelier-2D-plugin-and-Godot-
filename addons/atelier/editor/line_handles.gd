@tool
extends RefCounted
## Pure projection of width, opacity and taper controls. Geometry comes from
## Art's posed contour. Neither material nor editor state is modified here.

const MIN_GRIP_PX := 12.0
const Profile = preload("../runtime/ink_profile.gd")
const Shape = preload("../runtime/shape.gd")

# Keep the existing dictionary layout for line-style tools and integrations.
static func project(shape: Shape, points: PackedVector2Array, marks: Array, xf: Transform2D, orientation: float, scale: float) -> Dictionary:
	if points.size() < 2 or points.size() != marks.size():
		return {}
	var guide := {
		"path": xf * points, "marks": marks, "local_path": points,
		"xf": xf, "orientation": orientation, "handles": []
	}
	for pin in Profile.pins(shape):
		var t := Profile.position(shape, pin)
		if t < 0:
			continue
		var handle := _handle(shape, guide, t, pin.left, pin.right, pin.alpha, scale, false)
		handle.id = pin.id
		guide.handles.append(handle)
	return guide

static func sample(shape: Shape, guide: Dictionary, t: float, widths: Vector3, scale: float) -> Dictionary:
	var handle := _handle(shape, guide, t, widths.x, widths.y, widths.z, scale, true)
	handle.t = t
	return handle

static func _handle(shape: Shape, guide: Dictionary, t: float, left: float, right: float, alpha: float, scale: float, clamp_sample: bool) -> Dictionary:
	var marks: Array = guide.marks
	var local: PackedVector2Array = guide.local_path
	var path: PackedVector2Array = guide.path
	var xf: Transform2D = guide.xf
	var j := clampi(marks.bsearch(t), 1, marks.size() - 1)
	var u: float = (t - marks[j - 1]) / maxf(0.00001, marks[j] - marks[j - 1])
	# Hover and end samples stop at the current material interval. Persisted
	# pins retain their original interpolation at trimmed/filleted boundaries.
	if clamp_sample:
		u = clampf(u, 0.0, 1.0)
	var center := path[j - 1].lerp(path[j], u)
	var normal: Vector2 = (local[j] - local[j - 1]).normalized().orthogonal() * guide.orientation
	var axis := xf.basis_xform(normal) * Profile.legacy_width(shape, t) * 0.5
	if axis.length_squared() < 0.000001:
		axis = Vector2.UP
	var direction := axis.normalized()
	return {
		"center": center, "axis": axis, "alpha": alpha,
		"l": center + direction * maxf(MIN_GRIP_PX * scale, axis.length() * left),
		"r": center - direction * maxf(MIN_GRIP_PX * scale, axis.length() * right),
		"a": center + (direction.orthogonal() + direction) * 20 * scale,
	}

static func nearest(handle: Dictionary, point: Vector2, radius: float) -> String:
	var part := ""
	var best := radius
	for key in ["l", "r", "center", "a"]:
		var distance := point.distance_to(handle[key])
		if distance < best:
			part = key
			best = distance
	return part

static func pick(guide: Dictionary, position: Vector2) -> Dictionary:
	var best := INF
	var found := {}
	var path: PackedVector2Array = guide.path
	for j in range(1, path.size()):
		var p := path[j - 1]
		var q := path[j]
		var at := Geometry2D.get_closest_point_to_segment(position, p, q)
		var distance := position.distance_to(at)
		if distance < best:
			best = distance
			var fraction := p.distance_to(at) / maxf(0.00001, p.distance_to(q))
			found = {"t": lerpf(guide.marks[j - 1], guide.marks[j], fraction), "distance": distance}
	return found

static func ends(shape: Shape, guide: Dictionary, scale: float) -> Array:
	if shape.closed:
		return []
	var lengths = Profile.lengths(shape)
	var total: float = lengths[-1]
	var result := []
	for side in ["start", "end"]:
		var style: Dictionary = shape.line_style.get(side, {})
		if style.get("cap", "butt") != "taper" and not style.get("alpha", false):
			continue
		var distance := clampf(style.get("length", 12.0), 0.01, total)
		var t = Profile.at_arc(lengths, distance if side == "start" else total - distance)
		var base := sample(shape, guide, t, Vector3.ONE, scale)
		var tip_t := 0.0 if side == "start" else float(shape.curve.point_count - 1)
		var tip := sample(shape, guide, tip_t, Vector3.ONE, scale)
		var width := float(style.get("tip", 0.0 if style.get("cap", "butt") == "taper" else 1.0))
		var reach := maxf(12 * scale, absf(width) * tip.axis.length())
		result.append({
			"side": side, "center": base.center, "tip": tip.center, "axis": tip.axis,
			"width_handle": tip.center + tip.axis.normalized() * reach,
		})
	return result

static func corner(shape: Shape, guide: Dictionary, index: int, scale: float) -> Dictionary:
	var count := shape.curve.point_count
	if index < 0 or index >= count or (not shape.closed and index in [0, count - 1]):
		return {}
	var center: Vector2 = sample(shape, guide, float(index), Vector3.ONE, scale).center
	var previous := float(index if index > 0 else count) - 0.02
	var a: Vector2 = sample(shape, guide, previous, Vector3.ONE, scale).center
	var b: Vector2 = sample(shape, guide, float(index) + 0.02, Vector3.ONE, scale).center
	var direction := ((a - center).normalized() + (b - center).normalized()).normalized()
	if direction.is_zero_approx():
		direction = (b - a).normalized().orthogonal()
	if direction.is_zero_approx():
		direction = Vector2.UP
	var xf: Transform2D = guide.xf
	var local := xf.affine_inverse().basis_xform(direction) if absf(xf.determinant()) > 0.000001 else direction
	var unit := 1.0 / maxf(0.0001, local.length())
	var radius := float(shape.line_style.get("corners", {}).get(shape.point_ids[index], {}).get("radius", 0.0))
	return {"center": center, "pos": center + direction * maxf(24 * scale, radius * unit), "dir": direction, "unit": unit}
