extends SceneTree
const C = preload("res://addons/atelier/editor/contour.gd")
const Ops = preload("res://addons/atelier/editor/path_ops.gd")
const T = preload("res://addons/atelier/editor/topology.gd")
const P = preload("res://addons/atelier/runtime/ink_profile.gd")

var peak := 0.0
var samples := 0


func _initialize():
	# Reference cubic cut by Inkscape 1.4.4's Cut Path at x=130.
	var s := C.fresh({})
	s.curve.add_point(Vector2(10,90), Vector2.ZERO, Vector2(80,-100))
	s.curve.add_point(Vector2(250,90), Vector2(-80,100))
	s.ensure_ids()
	s.width = 11.0
	s.stroke = Color(0.2,0.53,0.6,0.58)
	s.width_profile = {s.point_ids[0]: 75.0, s.point_ids[1]: 155.0}
	for smooth in [true, false]:
		s.line_style = {"profile": [P.new_pin(s,0.2,Vector3(0.2,1.5,0.37)), P.new_pin(s,0.72,Vector3(1.8,0.4,0.81))],
			"smooth": smooth, "join":"round", "start":{"cap":"round"}, "end":{"cap":"square"}}
		var untouched = s.line_style.duplicate(true)
		for t in [0.08, 0.32, 0.5, 0.86]:
			var parts = verify(s, t)
			for part in parts:
				verify(part, 0.38)
				verify(Ops.flip(part), 0.63)
			if t == 0.5:
				var left = parts[0].curve
				var right = parts[1].curve
				assert(left.get_point_position(1) == Vector2(130,90) and right.get_point_position(0) == Vector2(130,90))
				assert(left.get_point_out(0)==Vector2(40,-50) and left.get_point_in(1)==Vector2(-40,-25))
				assert(right.get_point_out(0)==Vector2(40,25) and right.get_point_in(1)==Vector2(-40,50))
		assert(s.line_style == untouched)
	print("PASS Inkscape cubic controls, repeat cuts, reversed profiles, legacy widths, ", samples, " samples, max profile error ",peak)
	quit()


func verify(s, t: float) -> Array:
	var op = T.new()
	var divided = op.subdivide(s,0,t)
	assert(not divided is String)
	assert(T.MaterialEdit.rest(op,s,divided)=="")
	var parts = [Ops.piece(divided,0,1), Ops.piece(divided,1,2,"other",true)]
	var profile = P.prepare(s)
	for side in 2:
		var part = parts[side]
		var paint = P.prepare(part)
		var cap := "start" if side == 0 else "end"
		assert(part.line_style.get(cap) == s.line_style.get(cap))
		for j in 101:
			var u := j/100.0
			var k := lerpf(0.0, t, u) if side == 0 else lerpf(t, 1.0, u)
			var m := lerpf(0.0, op.fraction, u) if side == 0 else lerpf(op.fraction, 1.0, u)
			assert(s.curve.sample(0,k).distance_to(part.curve.sample(0,u)) < 0.001)
			assert(absf(P.legacy_width(s,m) - P.legacy_width(part,u)) < 0.0001)
			var error := P.sample(profile,m).distance_to(P.sample(paint,u))
			assert(error < 0.0001, str([t, side, u, error]))
			peak = maxf(peak,error)
			samples += 1
	return parts
