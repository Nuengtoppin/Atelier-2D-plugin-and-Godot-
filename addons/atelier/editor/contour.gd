@tool
extends RefCounted

const Shape = preload("../runtime/shape.gd")

static func fresh(doc: Dictionary) -> Shape:
	var s := Shape.new()
	var id := 1
	var used := {}
	for item in doc.get("shapes",[]):
		used[item.svg_id] = true
	while used.has("pen-%d" % id) or doc.get("bindings",{}).has("pen-%d" % id) or doc.get("missing",[]).has("pen-%d" % id):
		id += 1
	s.svg_id = "pen-%d" % id
	s.layers = PackedStringArray(["Pen"])
	s.curve = Curve2D.new()
	return s

static func copy_shape(s: Shape) -> Shape:
	var result := s.duplicate() as Shape
	result.point_ids=s.point_ids.duplicate()
	result.curve = s.curve.duplicate() as Curve2D
	return result

static func replace(doc: Dictionary, s: Shape) -> Dictionary:
	var next := doc.duplicate()
	next.shapes = doc.get("shapes",[]).duplicate()
	if not next.has("source"):
		next.source = ""
	if not next.has("bindings"):
		next.bindings = {}
	if not next.has("missing"):
		next.missing = PackedStringArray()
	for i in next.shapes.size():
		if next.shapes[i].svg_id == s.svg_id:
			next.shapes[i] = s
			return next
	next.shapes.append(s)
	return next

static func joined(s: Shape) -> bool:
	var c := s.curve
	return s.closed and c.point_count > 1 and c.get_point_position(0) == c.get_point_position(c.point_count-1)

static func count(s: Shape) -> int:
	return s.curve.point_count - int(joined(s))

static func connect_ends(s: Shape) -> void:
	var c := s.curve
	if not joined(s):
		c.add_point(c.get_point_position(0), c.get_point_in(0))
		c.set_point_in(0,Vector2.ZERO)
	s.closed = true

static func incoming_index(s: Shape, i: int) -> int:
	return s.curve.point_count - 1 if i == 0 and joined(s) else i

static func handle(s: Shape, i: int, kind: String) -> Vector2:
	var c := s.curve
	var p := c.get_point_position(i)
	if kind == "in":
		return p + c.get_point_in(incoming_index(s,i))
	if kind == "out":
		return p + c.get_point_out(i)
	return p

static func change(s: Shape, i: int, kind: String, p: Vector2, paired: bool) -> void:
	var c := s.curve
	if kind == "anchor":
		if i == 0 and joined(s):
			c.set_point_position(c.point_count-1,p)
		c.set_point_position(i,p)
		return
	if s.closed and not joined(s) and (i == 0 or i == c.point_count-1):
		connect_ends(s)
	var v := p - c.get_point_position(i)
	if kind == "in":
		c.set_point_in(incoming_index(s,i),v)
		if paired:
			c.set_point_out(i,-v)
	else:
		c.set_point_out(i,v)
		if paired:
			c.set_point_in(incoming_index(s,i),-v)
