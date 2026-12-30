extends SceneTree

const Cut = preload("res://addons/atelier/editor/path_difference.gd")
const Contour = preload("res://addons/atelier/editor/contour.gd")
const Art = preload("res://addons/atelier/runtime/art.gd")


func _initialize():
	var source := Contour.primitive(Rect2(10, 10, 240, 160), Transform2D.IDENTITY, false)
	source.fill = Color(0.2, 0.52, 0.6, 0.58)
	source.stroke = Color(0.32, 0.18, 0.46, 0.62)
	source.width = 6
	source.line_style = {"join": "round"}
	var ids = source.point_ids.duplicate()
	for ellipse in [false, true]:
		var cutter := Contour.primitive(Rect2(90, 50, 80, 80), Transform2D.IDENTITY, ellipse, {"shapes": [source]})
		var ring = Cut.subtract(source, cutter)
		assert(ring is Array and ring.size() == 2, str(ring))
		assert(ring[0].point_ids == ids and ring[0].svg_id == source.svg_id and ring[0].even_odd)
		assert(ring[1].compound_owner == source.svg_id and ring[1].svg_id != source.svg_id and ring[1].point_ids.size() == 5)
		var art := Art.new()
		art.document = {"shapes": ring}
		assert(covers(art, Vector2(46, 76)) and not covers(art, Vector2(130, 90)))
		assert(covers(art, Vector2(96, 57)) == ellipse)
		assert(ring[0].fill == source.fill and ring[0].stroke == source.stroke and ring[0].width == source.width)
		art.free()
		# The disk centred on the right edge hits two quadrant endpoints.
		var rim := Contour.primitive(Rect2(210, 50, 80, 80), Transform2D.IDENTITY, ellipse)
		var notch = Cut.subtract(source, rim)
		assert(notch is Array and notch.size() == 1, str(notch))
		var result = notch[0]
		assert(result.closed and result.compound_owner.is_empty() and result.fill == source.fill and result.line_style == source.line_style)
		assert(result.point_ids.size() == result.curve.point_count and Array(ids.slice(0,4)).all(func(id):return result.point_ids.has(id)))
		var poly = result.curve.tessellate(6, 1)
		assert(not Geometry2D.is_point_in_polygon(Vector2(233, 91), poly))
		assert(Geometry2D.is_point_in_polygon(Vector2(213, 55), poly) == ellipse)
		assert(Contour.count(result) == (7 if ellipse else 8))
		print("PASS closed ", "circle" if ellipse else "rectangle", " hole and edge cut retain alpha, IDs, cubic controls and coverage")
	for rect in [Rect2(-20,-20,400,240), Rect2(300,60,40,40), Rect2(90,0,60,190), Rect2(250,40,70,60)]:
		assert(Cut.subtract(source, Contour.primitive(rect, Transform2D.IDENTITY, false)) is String)
	assert(source.point_ids == ids and source.compound_owner.is_empty() and not source.even_odd)
	print("PASS covering, missed, bisecting and tangent cutters leave source untouched")
	var affine := Transform2D(0.54, Vector2(-1.5,0.7), 0.1, Vector2(41,-29))
	for reverse in [false, true]:
		var oval = Contour.primitive(Rect2(10,10,240,160), affine, true)
		if reverse:
			oval = preload("res://addons/atelier/editor/path_ops.gd").flip(oval)
		var trim = Cut.subtract(oval, Contour.primitive(Rect2(201,40,76,77), affine, true))
		assert(trim is Array and trim.size()==1, str(trim))
		var outline = trim[0].curve.tessellate(7, 1)
		assert(Geometry2D.is_point_in_polygon(affine*Vector2(120,90), outline))
		assert(not Geometry2D.is_point_in_polygon(affine*Vector2(224,90), outline))
	print("PASS cubic/cubic notch on reflected and reversed oval")
	var huge = Contour.primitive(Rect2(0,0,8192,8192), Transform2D.IDENTITY, true)
	var inner = Contour.primitive(Rect2(2048,2048,4096,4096), Transform2D.IDENTITY, true, {"shapes":[huge]})
	assert(Cut.subtract(huge,inner).size()==2)
	var origin = Contour.primitive(Rect2(-135,-70,270,140), Transform2D.IDENTITY, false)
	var half = Vector2(25.50033,48.44863)
	var corner = Vector2(134.8133,25.52209)-half
	var clipped = Cut.subtract(origin,Contour.primitive(Rect2(corner,2*half),Transform2D.IDENTITY,false))
	assert(clipped is Array and clipped[0].curve.point_count==7)
	assert(not Geometry2D.is_point_in_polygon(Vector2(126,8),clipped[0].curve.tessellate()))
	var crossed = Contour.copy_shape(source)
	crossed.curve.set_point_position(1,Vector2(250,170))
	crossed.curve.set_point_position(2,Vector2(250,10))
	assert(Cut.subtract(crossed,inner) is String)
	print("PASS large circle, precise fractional corner across zero and self-crossing refusal")
	quit()


static func covers(art, p: Vector2) -> bool:
	var owner = art.document.shapes[0]
	var ink = art.compound_ink(owner, art.contour(owner), art.subpaths(owner))
	for i in range(0, ink.indices.size(), 3):
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array([ink.points[ink.indices[i]], ink.points[ink.indices[i+1]], ink.points[ink.indices[i+2]]])):
			return true
	return false
