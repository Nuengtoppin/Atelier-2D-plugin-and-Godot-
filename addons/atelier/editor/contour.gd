@tool
extends RefCounted

const Shape = preload("../runtime/shape.gd")

# Shared authoring range. Imported strokes may have finer precision.
const STROKE_WIDTH_MAX := 1024.0
const STROKE_WIDTH_STEP := 0.01

# Cap and join choices are constant-width presentation, not a custom
# material profile. Reject every additional field (including a taper).
static func simple_stroke(s:Shape)->bool:
	if not s.width_profile.is_empty():return false
	for key in s.line_style:
		var value=s.line_style[key]
		if key=="join":
			if value not in ["round","miter","bevel"]:return false
		elif key in ["start","end"]:
			if not value is Dictionary or value.size()!=1 or value.get("cap") not in ["round","butt","square"]:return false
		else:return false
	return true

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

# Rectangles and four-cubic ellipses are authored in the press view.
# Tangents are vectors and therefore exclude the parent's translation.
static func primitive(rect: Rect2, inverse: Transform2D, ellipse: bool, doc: Dictionary = {}) -> Shape:
	var shape := fresh(doc)
	if ellipse:
		const KAPPA = 0.5522847498307936
		var center := rect.get_center()
		var radius := rect.size * 0.5
		for i in 4:
			var t := PI * 0.5 * i
			var point := center + Vector2(cos(t) * radius.x, sin(t) * radius.y)
			var tangent := Vector2(-sin(t) * radius.x, cos(t) * radius.y) * KAPPA
			shape.curve.add_point(inverse * point, inverse.basis_xform(-tangent), inverse.basis_xform(tangent))
	else:
		for point in [rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)]:
			shape.curve.add_point(inverse * point)
	connect_ends(shape)
	shape.ensure_ids()
	return shape

static func connect_ends(s: Shape) -> void:
	var c := s.curve
	if not joined(s) and c.point_count>1 and c.get_point_position(0)!=c.get_point_position(c.point_count-1):
		c.add_point(c.get_point_position(0), c.get_point_in(0))
		c.set_point_in(0,Vector2.ZERO)
	s.closed = true

# Pen and the endpoint-pair command must restore the same deferred fill.
static func restore_fill(s: Shape) -> void:
	if not s.has_meta("_atelier_pen_close"):return
	var style=s.get_meta("_atelier_pen_close")
	s.fill=style.fill
	if style.get("preview")==[s.stroke,s.width]:
		s.stroke=style.stroke
		s.width=style.width
	s.remove_meta("_atelier_pen_close")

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

# Explicit node types follow persistent point IDs. Untagged paths keep their
# authored handles and the original tool preference.
const MODES=&"_atelier_node_modes"
static func node_mode(s,i):
	if i>=s.point_ids.size():return -1
	return s.get_meta(MODES,{}).get(s.point_ids[i],-1)

static func set_mode(s,i,mode):
	var modes=s.get_meta(MODES,{}).duplicate()
	modes[s.point_ids[i]]=mode
	s.set_meta(MODES,modes)
	apply_handles(s,i,mode)

static func apply_handles(s,i,mode):
	if mode==0:return
	var n=count(s)
	if n<2:return
	var c=s.curve
	var at=c.get_point_position(i)
	var before=at-c.get_point_position(posmod(i-1,n)) if i>0 or s.closed else Vector2.ZERO
	var after=c.get_point_position((i+1)%n)-at if i<n-1 or s.closed else Vector2.ZERO
	var j=incoming_index(s,i)
	var a=c.get_point_in(j)
	var b=c.get_point_out(i)
	var direction=(before.normalized()+after.normalized()).normalized()
	if mode!=3:
		if not b.is_zero_approx():direction=b.normalized()
		elif not a.is_zero_approx():direction=-a.normalized()
	var left=before.length()/3 if mode==3 or a.is_zero_approx() else a.length()
	var right=after.length()/3 if mode==3 or b.is_zero_approx() else b.length()
	if mode==2:
		if not b.is_zero_approx() or (a.is_zero_approx() and i==0):left=right
		right=left
	if i>0 or s.closed:c.set_point_in(j,-direction*left)
	if i<n-1 or s.closed:c.set_point_out(i,direction*right)

static func update_auto(s):
	if not s.has_meta(MODES):return
	for i in count(s):
		if node_mode(s,i)==3:apply_handles(s,i,3)
