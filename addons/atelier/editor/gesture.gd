@tool
extends RefCounted

enum Part { ANCHOR, IN, OUT, SEGMENT }
enum Tangents { FREE, ALIGNED, MIRROR }

var original: Dictionary
var preview: Dictionary
var source: Curve2D
var curve: Curve2D
var point: int
var part: int
var mode: int
var inverse: Transform2D
var offset: Vector2
var seam: bool
var changed := false

static func joined(shape) -> bool:
	var c: Curve2D = shape.curve
	return shape.closed and c.point_count>2 and c.get_point_position(0)==c.get_point_position(c.point_count-1)

static func handles(shape, transform: Transform2D) -> Array:
	var result := []
	var c: Curve2D = shape.curve
	var last := c.point_count-1
	var duplicate_end := joined(shape)
	for i in c.point_count:
		var p := c.get_point_position(i)
		var anchor := transform*p
		if not (duplicate_end and i==last):
			result.append([i,Part.ANCHOR,anchor,anchor])
		if i>0 and c.get_point_in(i)!=Vector2.ZERO:
			result.append([i,Part.IN,transform*(p+c.get_point_in(i)),anchor])
		if i<last and c.get_point_out(i)!=Vector2.ZERO:
			result.append([i,Part.OUT,transform*(p+c.get_point_out(i)),anchor])
	return result

func begin(document: Dictionary, index: int, transform: Transform2D, hit: Array, mouse: Vector2, tangent_mode: int):
	original = document
	var shape = document.shapes[index]
	source = shape.curve
	preview = original.duplicate()
	preview.shapes = original.shapes.duplicate()
	var copy = shape.duplicate()
	curve = source.duplicate()
	copy.curve = curve
	preview.shapes[index] = copy
	seam = joined(shape)
	point = hit[0]
	part = hit[1]
	mode = tangent_mode
	inverse = transform.affine_inverse()
	offset = hit[2]-mouse

func owns(document: Dictionary) -> bool:
	# A press and a segment below the movement threshold show the original.
	# Once moved, only our own draft can be written back on release.
	return is_same(document, preview) or (not changed and is_same(document, original))

func move(mouse: Vector2):
	var p := inverse*(mouse+offset)
	var base := source.get_point_position(point)
	var last := source.point_count-1
	var is_joint := seam and point in [0,last]
	if part==Part.ANCHOR:
		changed = not base.is_equal_approx(p)
		curve.set_point_position(point,p)
		if is_joint:
			curve.set_point_position(last,p)
			curve.set_point_position(0,p)
		return
	var incoming := part==Part.IN
	var v := p-base
	var old := source.get_point_in(point) if incoming else source.get_point_out(point)
	changed = not old.is_equal_approx(v)
	if incoming:
		curve.set_point_in(point,v)
	else:
		curve.set_point_out(point,v)
	if mode==Tangents.FREE or (not is_joint and point in [0,last]):
		return
	var other := (0 if incoming else last) if is_joint else point
	var previous := source.get_point_out(other) if incoming else source.get_point_in(other)
	var opposite := -v
	if mode==Tangents.ALIGNED:
		opposite = -v.normalized()*previous.length() if v.length_squared()>0 else previous
	if incoming:
		curve.set_point_out(other,opposite)
	else:
		curve.set_point_in(other,opposite)

# Drag a point on the cubic, distributing the displacement between its
# controls by least squares. Endpoints, material samples and IDs stay fixed.
var grab:Vector2
var parameter:float

func begin_segment(document,index,xf,edge,mouse,samples):
	begin(document,index,xf,[edge,Part.SEGMENT,mouse],mouse,0)
	grab=mouse
	var best=INF
	for k in range(1,samples.size()):
		var a=samples[k-1]
		var b=samples[k]
		var p=Geometry2D.get_closest_point_to_segment(mouse,a,b)
		if p.distance_squared_to(mouse)<best:
			best=p.distance_squared_to(mouse)
			var u=a.distance_to(p)/maxf(0.00001,a.distance_to(b))
			parameter=(k-1+u)/(samples.size()-1)
	parameter=clampf(parameter,0.05,0.95)

func bend(mouse,index):
	var s=preview.shapes[index]
	var next=(point+1)%curve.point_count
	changed=grab.distance_to(mouse)>2.0
	var delta=inverse.basis_xform(mouse-grab) if changed else Vector2.ZERO
	var t=parameter
	var a=3*t*(1-t)*(1-t)
	var b=3*t*t*(1-t)
	var weight=a*a+b*b
	curve.set_point_out(point,source.get_point_out(point)+delta*(a/weight))
	curve.set_point_in(next,source.get_point_in(next)+delta*(b/weight))
	var contour=preload("contour.gd")
	for i in [point,next]:
		var id=i%contour.count(s)
		var mode=contour.node_mode(s,id)
		if mode<=0:continue
		var j=contour.incoming_index(s,id)
		var outgoing=i==point
		var handle=curve.get_point_out(id) if outgoing else curve.get_point_in(j)
		var other=source.get_point_in(j) if outgoing else source.get_point_out(id)
		var opposite=-handle if mode==2 else -handle.normalized()*other.length()
		if outgoing:curve.set_point_in(j,opposite)
		else:curve.set_point_out(id,opposite)
		if mode==3 and changed:contour.set_mode(s,id,1)
