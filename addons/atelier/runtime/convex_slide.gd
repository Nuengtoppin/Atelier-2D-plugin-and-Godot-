@tool
extends RefCounted

# A translation d overlaps the interiors iff d lies inside A + (-B).
# For convex polygons the pairwise differences generate that entire set.
static func route(a: PackedVector2Array, b: PackedVector2Array) -> Dictionary:
	if not convex(a) or not convex(b):
		return {}
	var cloud := PackedVector2Array()
	for p in a:
		for q in b:
			cloud.append(p-q)
	var hull := Geometry2D.convex_hull(cloud)
	hull.resize(hull.size()-1)
	var left := 0
	var right := 0
	for i in hull.size():
		if hull[i].x < hull[left].x or (hull[i].x == hull[left].x and hull[i].y < hull[left].y):
			left = i
		if hull[i].x > hull[right].x or (hull[i].x == hull[right].x and hull[i].y < hull[right].y):
			right = i
	var step := 1 if Geometry2D.is_polygon_clockwise(hull) == Geometry2D.is_polygon_clockwise(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])) else -1
	var points := PackedVector2Array([hull[left]])
	var lengths := PackedFloat64Array([0])
	var i := left
	while i != right:
		i = posmod(i+step,hull.size())
		lengths.append(lengths[-1]+points[-1].distance_to(hull[i]))
		points.append(hull[i])
	return {"points":points, "lengths":lengths, "total":lengths[-1]}

static func convex(points: PackedVector2Array) -> bool:
	if points.size()<3 or Geometry2D.triangulate_polygon(points).is_empty():
		return false
	var sign_value := 0
	for i in points.size():
		var edge := points[i]-points[i-1]
		if edge.length_squared()<0.000001 or not points[i].is_finite():
			return false
		for p in points:
			var cross := edge.cross(p-points[i-1])
			if absf(cross)<0.0001:
				continue
			if sign_value and signi(sign_value)!=signf(cross):
				return false
			sign_value = int(signf(cross))
	return sign_value != 0

static func sample(track: Dictionary, travel: float, anchor: float, pull: float, lift: float) -> Dictionary:
	if track.is_empty():
		return {}
	var weight := clampf(pull,0,1)
	var t := lerpf(clampf(travel,0,1),clampf(anchor,0,1),weight)
	var distance := t*float(track.total)
	var lengths: PackedFloat64Array = track.lengths
	var points: PackedVector2Array = track.points
	for i in range(1,points.size()):
		if distance <= lengths[i]:
			var u := inverse_lerp(lengths[i-1],lengths[i],distance)
			var boundary := points[i-1].lerp(points[i],u)
			var offset := boundary + Vector2.UP * maxf(0,lift) * (1-weight)
			return {"offset":offset,"boundary":boundary,"fraction":t,"segment":i-1,"u":u}
	return {}

# Independent polygon distance, including vertex-to-edge contacts in either direction.
static func closest(a: PackedVector2Array,b: PackedVector2Array) -> Dictionary:
	var best := INF
	var pair := PackedVector2Array()
	for reverse in [false,true]:
		var source := b if reverse else a
		var target := a if reverse else b
		for p in source:
			for i in target.size():
				var q := Geometry2D.get_closest_point_to_segment(p,target[i-1],target[i])
				if p.distance_to(q)<best:
					best = p.distance_to(q)
					pair = PackedVector2Array([q,p] if reverse else [p,q])
	return {"gap":best,"pair":pair}
