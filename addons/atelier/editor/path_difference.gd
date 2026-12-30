@tool
extends RefCounted

## One simple filled contour and one closed cutter in the same local space.
## Polygon tests classify loops. All surviving edges are original Bézier spans.
const C = preload("contour.gd")
const R = preload("region_fill.gd")
const Giz = preload("gizmos.gd")
const L = preload("localization.gd")
const EPS = R.EPS


# Also used to certify nested XFL loops before sharing their paint. Refuse
# touching, self-crossing and unresolved boundaries within the Bucket budget.
static func loop(shape, budget: Array) -> Dictionary:
	if not shape.closed or not shape.curve or C.count(shape) > R.MAX_CUBICS or C.count(shape) < 1:
		return {}
	var nets := []
	var leaves := []
	var poly := PackedVector2Array()
	var bounds := Rect2(shape.curve.get_point_position(0), Vector2.ZERO)
	for i in C.count(shape):
		var net := PackedVector2Array(Giz.segment_controls(shape, Transform2D.IDENTITY, i))
		for p in net:
			if not p.is_finite() or p.length_squared() > 1e16:
				return {}
			bounds = bounds.expand(p)
		nets.append(net)
	# Scale classification tolerance with the contour. Each leaf retains
	# its actual error bound. True intersection roots use the original nets.
	var tolerance := maxf(R.FLATNESS, maxf(bounds.size.x, bounds.size.y) * 0.0001)
	for net in nets:
		if not R._flatten(net, 0, leaves, budget, tolerance):
			return {}
	if leaves.size() < 3:
		return {}
	for i in leaves.size():
		var leaf = leaves[i]
		if not R._safe_join(leaves[i-1], leaf):
			return {}
		poly.append(leaf.controls[0])
		leaf.box = Rect2(leaf.controls[0], Vector2.ZERO).expand(leaf.controls[3]).grow(leaf.error + EPS)
	if not _clear(leaves) or Geometry2D.triangulate_polygon(poly).is_empty():
		return {}
	return {"nets": nets, "leaves": leaves, "poly": poly, "bounds": bounds}


# Sweep conservative boxes before testing the much more expensive capsules.
# For two certified loops only pairs from opposite sides of split matter.
static func _clear(leaves: Array, split := 0) -> bool:
	var order := range(leaves.size())
	order.sort_custom(func(i,j):return leaves[i].box.position.x < leaves[j].box.position.x)
	for p in order.size():
		var i: int = order[p]
		var left: Rect2 = leaves[i].box
		for q in range(p+1, order.size()):
			var j: int = order[q]
			var right: Rect2 = leaves[j].box
			if right.position.x > left.end.x:
				break
			if split > 0:
				if (i < split) == (j < split):
					continue
			elif absi(i-j) == 1 or absi(i-j) == leaves.size()-1:
				continue
			if left.intersects(right, true) and not R._separate(leaves[i], leaves[j], EPS):
				return false
	return true


static func separate(a: Dictionary, b: Dictionary) -> bool:
	return not a.bounds.intersects(b.bounds, true) or _clear(a.leaves + b.leaves, a.leaves.size())


# Keep exact parameters for both outlines. A hit on a quadrant of an
# ellipse belongs to the two adjacent cubics but is only one crossing.
static func _hits(a: Array, b: Array) -> Array:
	var hits := []
	var work := [0]
	for i in a.size():
		var box := R._box(a[i], 0, 1)
		for j in b.size():
			# Bucket accepts a shared endpoint as an adjacency. Two different
			# contours meeting exactly at a knot are ambiguous for subtraction.
			if a[i][0] == b[j][0]:
				return []
			var pair := []
			if not R._crossings(box, R._box(b[j], 0, 1), pair, work):
				return []
			for h in pair:
				var t := fposmod(i + float(h[0]), a.size())
				var u := fposmod(j + float(h[1]), b.size())
				var same := false
				for prior in hits:
					if h[2].distance_to(prior.point) > EPS:
						continue
					if absf(wrapf(t-prior.t, -a.size()*0.5, a.size()*0.5)) > EPS or absf(wrapf(u-prior.u, -b.size()*0.5, b.size()*0.5)) > EPS:
						return []
					same = true
				if not same:
					hits.append({"t": t, "u": u, "point": h[2]})
					if hits.size() > 2:
						return []
	return hits


static func _arc(nets: Array, lo: float, hi: float) -> Array:
	if hi <= lo:
		hi += nets.size()
	var result := []
	for i in range(floori(lo), ceili(hi)):
		var left := maxf(0, lo-i)
		var right := minf(1, hi-i)
		if right-left > 1e-8:
			result.append(R._portion(nets[i%nets.size()], left, right))
	return result


# The span with the longest chord is a stable witness away from a crossing.
static func _inside(arc: Array, poly: PackedVector2Array) -> bool:
	var point := Vector2.ZERO
	var best := -1.0
	for c in arc:
		var length: float = c[0].distance_squared_to(c[3])
		if length > best:
			best = length
			point = c[0].bezier_interpolate(c[1], c[2], c[3], 0.5)
	return Geometry2D.is_point_in_polygon(point, poly)


static func _notch(a: Dictionary, b: Dictionary, hits: Array) -> Curve2D:
	if hits.size() != 2:
		return null
	if _inside(_arc(a.nets, hits[0].t, hits[1].t), b.poly):
		hits.reverse()
	var outer := _arc(a.nets, hits[0].t, hits[1].t)
	var inner := _arc(b.nets, hits[1].u, hits[0].u)
	if not _inside(inner, a.poly):
		inner = _arc(b.nets, hits[0].u, hits[1].u)
		inner.reverse()
		inner = inner.map(R._reverse)
	if outer.is_empty() or inner.is_empty() or _inside(outer, b.poly) or not _inside(inner, a.poly):
		return null
	# Align the two independently rounded endpoints without changing any
	# tangent vector (including the zero handles of a straight side).
	for pair in [[outer, inner, hits[1].point], [inner, outer, hits[0].point]]:
		var end: PackedVector2Array = pair[0][-1]
		var start: PackedVector2Array = pair[1][0]
		end[2] += pair[2]-end[3]
		end[3] = pair[2]
		start[1] += pair[2]-start[0]
		start[0] = pair[2]
	return R._face_curve(outer + inner)


static func _edge_result(s, curve: Curve2D):
	var result = C.copy_shape(s)
	result.curve = curve
	# Retain IDs at surviving source knots. Both crossings and all points
	# on the cutter are new, including the duplicate closing handle slot.
	var ids := {}
	for i in C.count(s):
		ids[s.curve.get_point_position(i)] = s.point_ids[i]
	result.point_ids = PackedStringArray()
	for i in curve.point_count-1:
		var p := curve.get_point_position(i)
		result.point_ids.append(ids[p] if ids.has(p) else result.new_point_id())
	result.ensure_ids()
	if result.has_meta(C.MODES):
		var modes: Dictionary = result.get_meta(C.MODES).duplicate()
		for id in modes.keys():
			if not result.point_ids.has(id):
				modes.erase(id)
		result.set_meta(C.MODES, modes)
	return result


static func subtract(s, cutter):
	var budget := [0]
	var a := loop(s, budget)
	var b := loop(cutter, budget)
	if a.is_empty() or b.is_empty():
		return L.pair("Нужны простые замкнутые границы без пересечений.", "Use simple closed boundaries without self-intersections.")
	var difference := Geometry2D.clip_polygons(a.poly, b.poly)
	if difference.is_empty():
		return L.pair("Вырез скроет весь контур. Уменьшите его.", "This would remove the whole path. Use a smaller cutter.")
	if difference.size() == 2 and Geometry2D.is_polygon_clockwise(difference[0]) != Geometry2D.is_polygon_clockwise(difference[1]) and separate(a, b):
		cutter.matrix = s.matrix
		cutter.layers = s.layers.duplicate()
		cutter.fill = s.fill
		cutter.stroke = s.stroke
		cutter.width = s.width
		cutter.line_style = s.line_style.duplicate(true)
		return preload("line_compound.gd").compose_parts(s, cutter)
	if difference.size() == 1:
		if Geometry2D.intersect_polygons(a.poly, b.poly).is_empty():
			return L.pair("Вырез не задевает заливку.", "The cutter misses the fill.")
		var curve := _notch(a, b, _hits(a.nets, b.nets))
		if curve:
			var result = _edge_result(s, curve)
			if not loop(result, [0]).is_empty():
				return [result]
	return L.pair("Поместите вырез внутри заливки или пересеките край в двух местах.", "Place the cutter inside the fill or cross its edge twice.")
