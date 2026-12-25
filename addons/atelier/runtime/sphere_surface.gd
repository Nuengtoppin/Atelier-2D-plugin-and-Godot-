@tool
extends Node2D
# A planar Art, in its parent's coordinates, projected onto the front hemisphere.
@export var source:Node2D
@export_range(1,2000,1) var radius:=180.0:
	set(v):
		radius=v
		queue_redraw()
@export var volume:=true:
	set(v):
		volume=v
		queue_redraw()
		if is_inside_tree(): get_parent().queue_redraw()
var previous:Transform2D
var last_document:int
var previous_source:Node2D

func _process(_delta):
	if not is_instance_valid(source):
		if previous_source!=null:
			previous_source=null
			queue_redraw()
		return
	var signature=hash(source.document)
	if previous_source!=source or previous!=source.transform or last_document!=signature:
		previous=source.transform
		previous_source=source
		last_document=signature
		queue_redraw()

func project(p:Vector2)->Vector2:
	if not volume:return p
	var r:=p.length()
	if r<0.00001:return p
	return p*(radius*sin(minf(1.0,r/radius)*PI*0.5)/r)

func unproject(p:Vector2)->Vector2:
	if not volume:return p
	var r:=p.length()
	if r<0.00001:return p
	return p*(radius*asin(minf(1.0,r/radius))*2.0/(PI*r))

func path(shape)->PackedVector2Array:
	var pts:PackedVector2Array=source.transform*shape.matrix*shape.curve.tessellate(6,2.0)
	if pts.size()<2:return pts
	if shape.closed and pts[0]!=pts[-1]:pts.append(pts[0])
	if not volume:return pts
	# Split even straight segments so that a straight side can wrap.
	var mapped:=PackedVector2Array()
	for i in pts.size()-1:
		var steps:=maxi(1,ceili(pts[i].distance_to(pts[i+1])/3.0))
		for j in steps:mapped.append(project(pts[i].lerp(pts[i+1],float(j)/steps)))
	mapped.append(project(pts[-1]))
	return mapped

func _draw():
	if not is_instance_valid(source) or not source.visible:return
	for shape in source.document.get("shapes",[]):
		var pts=path(shape)
		if pts.size()<2:continue
		if shape.fill.a>0:
			var poly=pts.duplicate()
			if poly[0]==poly[-1]:poly.resize(poly.size()-1)
			if poly.size()>2 and not Geometry2D.triangulate_polygon(poly).is_empty():
				draw_colored_polygon(poly,shape.fill)
				if volume:draw_polyline(pts,shape.fill,0.75,true)
		if shape.stroke.a>0 and shape.width>0:draw_polyline(pts,shape.stroke,shape.width,true)

