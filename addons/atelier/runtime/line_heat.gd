@tool
extends RefCounted

# A material coordinate is a source segment number plus its undeformed arc fraction.
# Endpoints are shared. Only a closed curve wraps around.
static func count(s):
	var c=s.curve
	return c.point_count-1+int(s.closed and c.get_point_position(0)!=c.get_point_position(c.point_count-1))

# Legacy line_maps remains the seam profile. Unsplitted 0.20 scenes use it
# for softness too, until the first independent stroke.
static func storage(channel):
	return {"seam":"line_maps","physics":"line_physics","warp":"line_warp","bones":"line_bones"}[channel]

static func get_map(art,s,channel="seam"):
	var preview=art.line_preview
	var m=art.effects.get(storage(channel),{}).get(s.svg_id,{})
	if channel=="physics" and m.is_empty() and not art.effects.get("line_split",{}).has(s.svg_id):
		m=art.effects.get("line_maps",{}).get(s.svg_id,{})
	if preview.get("shape")==s.svg_id and preview.get("channel","seam")==channel:m=preview
	if m.is_empty() or m.closed!=s.closed or m.count!=s.curve.point_count or m.starts.size()!=count(s)+1:return {}
	return m

static func create(s,rule):
	var c=s.curve
	var n=count(s)
	var knots=PackedFloat32Array()
	var arc=PackedFloat32Array()
	var length=0.0
	var starts=PackedInt32Array()
	var values=PackedFloat32Array()
	var bound=rule.get("source")==s.svg_id and rule.count==c.point_count
	for j in n:
		var k=(j+1)%c.point_count
		var seg=Curve2D.new()
		seg.add_point(c.get_point_position(j),Vector2.ZERO,c.get_point_out(j))
		seg.add_point(c.get_point_position(k),c.get_point_in(k))
		var span=seg.get_baked_length()
		var steps=clampi(ceili(span/3.0),4,512)
		starts.append(knots.size())
		for i in steps:
			knots.append(j+float(i)/steps)
			arc.append(length+span*i/steps)
		length+=span
	starts.append(knots.size())
	knots.append(n)
	arc.append(length)
	for t in knots:
		var w=0.0
		if bound:
			var i=floori(t)
			var a=absf(i-rule.index)
			var b=absf(i+1-rule.index)
			if s.closed:
				a=minf(a,n-a)
				b=minf(b,n-b)
			w=1.0-lerpf(smoothstep(0,rule.radius+1,a),smoothstep(0,rule.radius+1,b),t-i)
		values.append(w)
	return {"shape":s.svg_id,"count":c.point_count,"closed":s.closed,"knots":knots,"arc":arc,"starts":starts,"weights":values,"pins":{}}

static func distance(m,i,j):
	var d=absf(m.arc[i]-m.arc[j])
	return minf(d,m.arc[-1]-d) if m.closed else d

# A single path value overrides the brush until the artist switches back.
# Keep the original samples in place, including the closed path's last knot.
static func value(m,i,at):
	var w=m.path_value if m.get("whole_path",false) else m.weights[i]
	if at>=0:
		var d=distance(m,i,at)
		if d<0.00001:return 1.0
		w=lerpf(1,w,smoothstep(0,minf(18,m.arc[-1]*0.1),d))
	for pin in m.pins:
		if at>=0 and distance(m,pin,at)<0.00001:continue
		var reach=m.pins[pin]
		if at>=0:reach=minf(reach,distance(m,pin,at))
		w*=smoothstep(0,reach,distance(m,i,pin))
	return w

# Intervals are always material coordinates, even after mesh cuts.
static func _sample_position(starts, t: float) -> float:
	var n: int = starts.size() - 1
	t = clampf(t, 0, n)
	var j := mini(floori(t), n - 1)
	var pos := lerpf(starts[j], starts[j + 1], t - j)
	var nearest := roundf(pos)
	return nearest if absf(pos - nearest) < 0.0001 else pos

static func _interpolate(samples, pos: float) -> float:
	var i := mini(floori(pos), samples.size() - 2)
	return lerpf(samples[i], samples[i + 1], pos - i)

static func weight(m, t, anchor = -1):
	var plain: bool = anchor < 0 and m.pins.is_empty()
	if plain and m.get("whole_path", false):
		return m.path_value
	var pos := _sample_position(m.starts, t)
	if plain:
		return _interpolate(m.weights, pos)
	var i := mini(floori(pos), m.weights.size() - 2)
	var at = -1 if anchor < 0 else m.starts[anchor]
	return lerpf(value(m, i, at), value(m, i + 1, at), pos - i)

# Every knot is present in the expanded path. Resolve each knot's falloff
# once, even when many mesh cuts lie between it and the next knot.
static func _apply_shift(out, marks, m, shift: Vector2, anchor: int, gates):
	var at: int = -1 if anchor < 0 else m.starts[anchor]
	var weights := PackedFloat64Array()
	weights.resize(m.weights.size())
	for i in weights.size():
		weights[i] = value(m, i, at)
	var starts = m.starts
	for i in marks.size():
		var u: float = marks[i]
		var j := mini(floori(u), starts.size() - 2)
		var gate := lerpf(gates[j], gates[(j + 1) % gates.size()], u - j)
		out[i] += shift * _interpolate(weights, _sample_position(starts, u)) * gate

# Preserve all mesh cuts and add the heat samples between them, even on a straight line.
static func expand(path, coords, m, shift, anchor, gates):
	var out := PackedVector2Array()
	var marks := []
	var knots = m.knots
	var next := 0
	for i in path.size():
		var right: float = coords[i]
		var left: float = coords[i - 1] if i else right
		while next < knots.size() and knots[next] < right - 0.00001:
			var u: float = knots[next]
			next += 1
			if u <= left + 0.00001:
				continue
			marks.append(u)
			out.append(path[i - 1].lerp(path[i], (u - left) / (right - left)))
		out.append(path[i])
		marks.append(right)
	if shift != Vector2.ZERO:
		_apply_shift(out, marks, m, shift, anchor, gates)
	return {"path": out, "marks": marks}
