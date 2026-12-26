@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const EPS=0.00001
var error=""
var outlines=[]
var vertices=PackedVector2Array()
var rings=[]
var faces=PackedInt32Array()

func merge(poly):
	if poly.size()<3:return
	if Geometry2D.is_polygon_clockwise(poly):poly.reverse()
	var i=0
	while i<outlines.size():
		var joined=Geometry2D.merge_polygons(poly,outlines[i])
		if joined.size()==1:
			poly=joined[0]
			outlines.remove_at(i)
			i=0
		elif joined.any(func(loop):return Geometry2D.is_polygon_clockwise(loop)):
			error=L10n.t("В силуэте есть отверстие. Разделите рисунок на части.")
			return
		else:i+=1
	outlines.append(poly)

func collect(target):
	var nodes=target.find_children("*","Node2D",true,false)
	nodes.append(target)
	for n in nodes:
		if not n is Art or not n.is_visible_in_tree():continue
		if n.has_method("image_outline"):
			merge((target.global_transform.affine_inverse()*n.global_transform)*n.image_outline(true))
			continue
		for s in n.document.get("shapes",[]):
			if not s.curve:continue
			var xf=target.global_transform.affine_inverse()*n.global_transform*s.matrix
			var path=s.curve.tessellate(6,2.0)
			if path.size()<2:continue
			if path[0]==path[-1]:path.resize(path.size()-1)
			if (s.fill.a>0 or (s.closed and s.stroke.a>0 and s.width>0)) and path.size()>2:
				if s.stroke.a>0 and s.width>0:
					for poly in Geometry2D.offset_polygon(path,s.width*0.5,Geometry2D.JOIN_MITER):merge(xf*poly)
				else:merge(xf*path)
			elif s.stroke.a>0 and s.width>0:
				if s.closed:path.append(path[0])
				for poly in Geometry2D.offset_polyline(path,s.width*0.5,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND):
					if Geometry2D.is_polygon_clockwise(poly):error=L10n.t("Замкнутый штрих с отверстием. Выберите заливку или отдельную линию.")
					else:merge(xf*poly)

func simplify(p,tol):
	# Remove nearly straight samples while retaining corners on narrow strokes.
	var a=Array(p)
	var changed=true
	while changed and a.size()>3:
		changed=false
		for i in range(a.size()-1,-1,-1):
			if a.size()<=3:break
			var q=Geometry2D.get_closest_point_to_segment(a[i],a[i-1],a[(i+1)%a.size()])
			if q.distance_to(a[i])<tol:
				a.remove_at(i)
				changed=true
	return PackedVector2Array(a)

func build(target,step):
	collect(target)
	if error!="":return false
	if outlines.is_empty():
		error=L10n.t("Нет видимых заливок или штрихов.")
		return false
	for outline in outlines:
		var poly=simplify(outline,minf(step*0.035,0.65))
		var ring=PackedInt32Array()
		for i in poly.size():
			var a=poly[i-1]
			var b=poly[i]
			var count=maxi(1,roundi(a.distance_to(b)/step))
			for j in count:
				ring.append(vertices.size())
				vertices.append(a.lerp(b,float(j)/count))
		rings.append(ring)
		var box=Rect2(poly[0],Vector2.ZERO)
		for p in poly:box=box.expand(p)
		for y in ceili(box.size.y/step):
			for x in ceili(box.size.x/step):
				var p=box.position+Vector2(x+0.5+0.5*(y%2),y+0.5)*step
				if not Geometry2D.is_point_in_polygon(p,poly):continue
				var close=false
				for i in poly.size():
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i-1],poly[i]))<step*0.42:
						close=true
						break
				if not close:vertices.append(p)
	return triangulate()

func write(data):
	data.vertices=vertices
	data.rings=rings
	data.faces=faces

func read(data):
	vertices=data.vertices.duplicate()
	rings=data.rings.duplicate(true)

func area(a,b,c):
	return (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])

func put(i,a,b,c):
	faces[i]=a
	faces[i+1]=b
	faces[i+2]=c

func split(p):
	var cuts=[]
	for i in range(0,faces.size(),3):
		var a=faces[i]
		var b=faces[i+1]
		var c=faces[i+2]
		var u=area(a,b,p)
		var v=area(b,c,p)
		var w=area(c,a,p)
		if minf(u,minf(v,w)) < -EPS:continue
		if absf(u)<=EPS:cuts.append([i,a,b,c])
		elif absf(v)<=EPS:cuts.append([i,b,c,a])
		elif absf(w)<=EPS:cuts.append([i,c,a,b])
		else:
			put(i,a,b,p)
			faces.append_array([b,c,p,c,a,p])
			return true
	if cuts.size()!=2:return false
	for f in cuts:
		put(f[0],f[1],p,f[3])
		faces.append_array([p,f[2],f[3]])
	return true

func improve():
	# Flip only shared diagonals of convex pairs. The silhouette stays fixed.
	for iteration in 32:
		var edges={}
		var used={}
		for i in range(0,faces.size(),3):
			for j in 3:
				var a=faces[i+j]
				var b=faces[i+(j+1)%3]
				var c=faces[i+(j+2)%3]
				var opposite=edges.get(Vector2i(b,a))
				if opposite==null:
					edges[Vector2i(a,b)]=[i,c]
					continue
				var k=opposite[0]
				var d=opposite[1]
				if used.has(k) or area(c,d,b)<=EPS or area(d,c,a)<=EPS:continue
				var u=vertices[a]-vertices[d]
				var v=vertices[b]-vertices[d]
				var w=vertices[c]-vertices[d]
				var det=u.length_squared()*v.cross(w)+v.length_squared()*w.cross(u)+w.length_squared()*u.cross(v)
				if det<=maxf(EPS,0.000001*pow(maxf(u.length_squared(),maxf(v.length_squared(),w.length_squared())),2)):continue
				put(i,c,d,b)
				put(k,d,c,a)
				used[k]=true
				used[i]=true
				break
		if used.is_empty():break

func triangulate():
	error=L10n.t("Не удалось построить сетку. Проверьте пересечения и положение точек.")
	faces.clear()
	var fixed={}
	var segments=[]
	var polys=[]
	for ring in rings:
		if ring.size()<3:return false
		var poly=PackedVector2Array()
		for i in ring.size():
			var a=ring[i-1]
			var b=ring[i]
			for edge in segments:
				if a in edge or b in edge:continue
				if Geometry2D.segment_intersects_segment(vertices[a],vertices[b],vertices[edge[0]],vertices[edge[1]])!=null:return false
			segments.append([a,b])
			poly.append(vertices[b])
			fixed[b]=true
		for other in polys:
			if Geometry2D.is_point_in_polygon(poly[0],other) or Geometry2D.is_point_in_polygon(other[0],poly):return false
		polys.append(poly)
		var t=Geometry2D.triangulate_polygon(poly)
		if t.size()!=3*(poly.size()-2):return false
		for i in range(0,t.size(),3):
			var a=ring[t[i]]
			var b=ring[t[i+1]]
			var c=ring[t[i+2]]
			if area(a,b,c)<0:faces.append_array([b,a,c])
			else:faces.append_array([a,b,c])
	improve()
	for p in vertices.size():
		if not fixed.has(p) and not split(p):return false
	improve()
	for i in range(0,faces.size(),3):
		if area(faces[i],faces[i+1],faces[i+2])<=EPS:return false
	error=""
	return true

