@tool
extends RefCounted

const Shape = preload("../runtime/shape.gd")
# Adapted from AtelierLabs/Vector/Release01 sync.gd.



static func signature(s: Shape) -> Dictionary:
	var geometry := [s.closed]
	if s.curve:
		for i in s.curve.point_count:
			geometry.append_array([s.curve.get_point_position(i),s.curve.get_point_in(i),s.curve.get_point_out(i)])
	else:
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(s.png)
		geometry.append(digest.finish().hex_encode())
	var extra=[]
	for curve in s.compound_curves:
		var path=[]
		for i in curve.point_count:path.append_array([curve.get_point_position(i),curve.get_point_in(i),curve.get_point_out(i)])
		extra.append(path)
	return {"geometry":geometry,"matrix":s.matrix,"fill":s.fill,"stroke":s.stroke,"width":s.width,"layers":s.layers,
		"fill_gradient":s.fill_gradient.signature() if s.fill_gradient else [],
		"stroke_gradient":s.stroke_gradient.signature() if s.stroke_gradient else [],
		"compound_curves":extra,"compound_closed":Array(s.compound_closed),"even_odd":s.even_odd,"line_style":s.line_style.duplicate(true)}

static func equal(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_ARRAY:
			if a.size() != b.size():
				return false
			for i in a.size():
				if not equal(a[i],b[i]):
					return false
			return true
		TYPE_DICTIONARY:
			if a.size() != b.size():
				return false
			for key in a:
				if not b.has(key) or not equal(a[key],b[key]):
					return false
			return true
		TYPE_TRANSFORM2D,TYPE_VECTOR2,TYPE_COLOR:
			return a.is_equal_approx(b)
		TYPE_FLOAT:
			return is_equal_approx(a,b)
	return a == b

