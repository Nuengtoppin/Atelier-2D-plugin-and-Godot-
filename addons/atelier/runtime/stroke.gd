@tool
extends RefCounted

# Intervals are (start, length) in percent of the closed path.
static func contains(arc: Vector2, percent: float) -> bool:
	return fposmod(percent - arc.x, 100.0) < clampf(arc.y, 0, 100)

static func inside(p: Vector2, mask: PackedVector2Array) -> bool:
	if not Geometry2D.is_point_in_polygon(p, mask):
		return false
	for i in mask.size():
		if Geometry2D.get_closest_point_to_segment(p, mask[i-1], mask[i]).distance_squared_to(p) < 0.000001:
			return false
	return true

static func split(path: PackedVector2Array, mask: PackedVector2Array, arc: Vector2, keep: Array[Vector2]) -> Dictionary:
	var total := 0.0
	for i in path.size():
		total += path[i-1].distance_to(path[i])
	var marks := PackedFloat64Array()
	for span in [arc] + keep:
		for x in [span.x, span.x + span.y]:
			marks.append(fposmod(x, 100.0) * total / 100.0)
	var offset := 0.0
	var result := {"visible": [], "hidden": [], "protected": [], "selected": [], "length": total, "removed": 0.0}
	for i in path.size():
		var a := path[i]
		var b := path[(i+1) % path.size()]
		var length := a.distance_to(b)
		if length == 0:
			continue
		var cuts := PackedFloat64Array([0, 1])
		for mark in marks:
			if mark > offset and mark < offset + length:
				cuts.append((mark - offset) / length)
		for j in mask.size():
			var hit = Geometry2D.segment_intersects_segment(a, b, mask[j-1], mask[j])
			if hit != null:
				cuts.append(clampf(a.distance_to(hit) / length, 0, 1))
			elif Geometry2D.get_closest_point_to_segment(mask[j], a, b).distance_squared_to(mask[j]) < 0.000001:
				cuts.append(clampf(a.distance_to(mask[j]) / length, 0, 1))
		cuts.sort()
		for k in range(1, cuts.size()):
			var u := cuts[k-1]
			var v := cuts[k]
			if v <= u:
				continue
			var mid := (u+v)*0.5
			var percent := (offset + mid*length)*100/total
			var selected := contains(arc, percent)
			var protected := false
			for span in keep:
				if contains(span, percent):
					protected = true
			var hide := selected and not protected and inside(a.lerp(b, mid), mask)
			var pair := PackedVector2Array([a.lerp(b,u), a.lerp(b,v)])
			result["hidden" if hide else "visible"].append(pair)
			if selected:
				result["protected" if protected else "selected"].append(pair)
			if hide:
				result.removed += (v-u)*length
		offset += length
	return result
