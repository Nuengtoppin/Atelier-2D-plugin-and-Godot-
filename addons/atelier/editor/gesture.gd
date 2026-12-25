@tool
extends RefCounted

enum Part { ANCHOR, IN, OUT }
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
