@tool
extends RefCounted
# Surface coordinates and common triangle cuts from Templates/Release01.
var field=preload("skin_field.gd").new()
var z=PackedFloat32Array()
func split(path,marks)->Dictionary:
	var out:=PackedVector2Array()
	var ids:=[]
	var scale:Vector2=Vector2(field.cells)/field.bounds.size
	for i in range(1,path.size()):
		var a:Vector2=(path[i-1]-field.bounds.position)*scale
		var b:Vector2=(path[i]-field.bounds.position)*scale
		var cuts:=[0.0]
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			var u:float=a.dot(axis)
			var v:float=b.dot(axis)
			for k in range(floori(minf(u,v))+1,ceili(maxf(u,v))):
				cuts.append(inverse_lerp(u,v,k))
		cuts.sort()
		for t in cuts:
			var p=path[i-1].lerp(path[i],t)
			if not out.is_empty() and out[-1].distance_squared_to(p)<0.000001:continue
			out.append(p)
			ids.append(lerpf(marks[i-1],marks[i],t))
	out.append(path[-1])
	ids.append(marks[-1])
	return {"path":out,"marks":ids}

# Clip once in material space. Fill triangles and vector paths then share the same map.
func clip_fill(loop:PackedVector2Array)->Dictionary:
	var poly:=loop.duplicate()
	if poly[0]==poly[-1]: poly.resize(poly.size()-1)
	var points:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var box:=Rect2(poly[0],Vector2.ZERO)
	for p in poly: box=box.expand(p)
	for i in range(0,field.triangles.size(),3):
		var tri:=PackedVector2Array()
		for k in 3: tri.append(field.rest[field.triangles[i+k]])
		if not box.intersects(Rect2(tri[0],Vector2.ZERO).expand(tri[1]).expand(tri[2]),true): continue
		for part in Geometry2D.intersect_polygons(poly,tri):
			var ids:=Geometry2D.triangulate_polygon(part)
			if ids.is_empty():continue
			for j in ids: indices.append(points.size()+j)
			points.append_array(part)
	if indices.is_empty(): return {}
	return {"points":points,"indices":indices}

func positive()->bool:
	for point in field.posed:
		if not point.is_finite():return false
	for k in range(0,field.triangles.size(),3):
		var a=field.posed[field.triangles[k]]
		if (field.posed[field.triangles[k+1]]-a).cross(field.posed[field.triangles[k+2]]-a)<0.04:return false
	# Positive local areas do not exclude distant boundary crossings.
	var rim=PackedVector2Array()
	var stride=field.cells.x+1
	for x in field.cells.x:rim.append(field.posed[x])
	for y in field.cells.y:rim.append(field.posed[field.cells.x+y*stride])
	for x in field.cells.x:rim.append(field.posed[-1-x])
	for y in field.cells.y:rim.append(field.posed[(field.cells.y-y)*stride])
	return simple(rim)

static func simple(loop):
	var boxes:Array[Rect2]=[]
	for i in loop.size():
		var box=Rect2(loop[i-1],loop[i]-loop[i-1]).abs().grow(0.0001)
		for j in range(i-1):
			if j==0 and i==loop.size()-1: continue
			if box.intersects(boxes[j]) and Geometry2D.segment_intersects_segment(loop[i-1],loop[i],loop[j-1],loop[j])!=null:return false
		boxes.append(box)
	return true

func unmap(q:Vector2)->Vector2:
	for k in range(0,field.triangles.size(),3):
		var i=field.triangles[k]
		var j=field.triangles[k+1]
		var h=field.triangles[k+2]
		var a=field.posed[i]
		var b=field.posed[j]
		var c=field.posed[h]
		if not Geometry2D.point_is_inside_triangle(q,a,b,c):continue
		var w=Transform2D(b-a,c-a,a).affine_inverse()*q
		return field.rest[i]+w.x*(field.rest[j]-field.rest[i])+w.y*(field.rest[h]-field.rest[i])
	return Vector2.INF


func coordinates(poly:PackedVector2Array,q:Vector2) -> PackedFloat32Array:
	var w:=PackedFloat32Array()
	w.resize(poly.size())
	for i in poly.size():
		var a:=poly[i-1]-q
		var b:=poly[i]-q
		if b.length()<0.001:
			w.fill(0)
			w[i]=1
			return w
		var d:=Geometry2D.get_closest_point_to_segment(q,poly[i-1],poly[i])
		if d.distance_to(q)<0.001 and a!=b:
			w.fill(0)
			w[i]=a.length()/a.distance_to(b)
			w[i-1]=1-w[i]
			return w
		var t:=tan(0.5*a.angle_to(b))
		w[i-1]+=t
		w[i]+=t
	var total:=0.0
	for i in poly.size():
		w[i]/=poly[i].distance_to(q)
		total+=w[i]
	if absf(total)<0.000001: return PackedFloat32Array()
	for i in poly.size(): w[i]/=total
	return w

