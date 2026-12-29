@tool
extends RefCounted

# Regular triangular mesh. All samples, including brush stamps, are in bind space.
var bounds:Rect2
var cells:Vector2i
var rest=PackedVector2Array()
var posed=PackedVector2Array()
var heat=PackedFloat32Array()
var weights=PackedFloat32Array()
var triangles=PackedInt32Array()
var valid:=true

func setup(area:Rect2,size:Vector2i):
	bounds=area
	cells=size
	rest.clear()
	triangles.clear()
	for y in cells.y+1:
		for x in cells.x+1:
			var i=rest.size()
			rest.append(area.position+area.size*Vector2(x,y)/Vector2(cells))
			if x<cells.x and y<cells.y:
				var k=i+cells.x+1
				triangles.append_array([i,i+1,k,k,i+1,k+1])
	posed=rest.duplicate()
	heat.resize(rest.size())
	weights.resize(rest.size())

func paint(stamps:PackedVector4Array):
	for i in rest.size():
		var v:=0.0
		for mark in stamps:
			var d=rest[i].distance_to(Vector2(mark.x,mark.y))
			if d<mark.z:v=clampf(v+mark.w*(1.0-smoothstep(0,mark.z,d)),0,1)
		heat[i]=v

func solve(a:Transform2D,b:Transform2D,pivot:Vector2,reach:float,key:float):
	valid=true
	for i in rest.size():
		var p=rest[i]
		var y=p.y-pivot.y
		var w=smoothstep(-reach,reach,y)
		weights[i]=w
		var q=(a*p).lerp(b*p,w)
		var influence=1.0-smoothstep(0,reach*1.6,absf(y))
		posed[i]=q+a.x*key*influence*heat[i]
	for i in range(0,triangles.size(),3):
		var v=posed[triangles[i]]
		if (posed[triangles[i+1]]-v).cross(posed[triangles[i+2]]-v)<=0.001:
			valid=false
			break

func map(p:Vector2)->Vector2:
	if not bounds.has_point(p):return p
	return _interpolate(p)

# Surface decals can straddle the rest rectangle. Preserve displacement at
# all four edges while the existing skin map stays identity outside.
func map_extended(p:Vector2)->Vector2:
	var q:=p.clamp(bounds.position,bounds.end)
	return _interpolate(q)+(p-q)

func _interpolate(p:Vector2)->Vector2:
	var cell=(p-bounds.position)/bounds.size*Vector2(cells)
	var ij=Vector2i(cell).min(cells-Vector2i.ONE)
	var u=cell-Vector2(ij)
	var i=ij.x+ij.y*(cells.x+1)
	var j=i+cells.x+1
	if u.x+u.y<=1.0:
		return posed[i]*(1-u.x-u.y)+posed[i+1]*u.x+posed[j]*u.y
	return posed[j+1]*(u.x+u.y-1)+posed[i+1]*(1-u.y)+posed[j]*(1-u.x)

func line(points:PackedVector2Array)->PackedVector2Array:
	var mapped=PackedVector2Array()
	for i in points.size()-1:
		var steps=maxi(1,ceili(points[i].distance_to(points[i+1])/3.0))
		for k in steps:mapped.append(map(points[i].lerp(points[i+1],float(k)/steps)))
	if not points.is_empty():mapped.append(map(points[-1]))
	return mapped

