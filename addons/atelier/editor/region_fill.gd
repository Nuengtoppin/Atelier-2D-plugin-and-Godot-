@tool
extends RefCounted

## Authoring-only fill boundary discovery. Inputs are complete vector paths
## whose anchors/handles are converted to ONE caller-chosen coordinate space.
## This does not read or mutate a document, its source paths, or their IDs.
## Default Bucket uses find_region. Shift+Bucket uses intersection_face.
## A v1 region is a simple endpoint-connected cycle; crossings, junctions,
## nested cycles and unresolved/oversized geometry are deliberately refused.
const MAX_PATHS := 128
const MAX_CUBICS := 256
const MAX_LEAVES := 1024
const MAX_DEPTH := 12
const FLATNESS := 0.01
# This is numerical endpoint tolerance, not a user-visible gap-closing radius.
const DEFAULT_ENDPOINT_EPSILON := 0.00001
const MAX_ENDPOINT_EPSILON := 0.001

## paths: Array[Dictionary], each {"curve": Curve2D, "transform": Transform2D}.
## Optional "closed": true supplies an existing closed path as a blocker;
## its implicit closing cubic is respected and it is never recreated.
## May include disconnected open paths: they do not supply a cycle; any
## crossing/touching the selected cycle makes the result ambiguous.
## Success: {"status": "ok", "curve": Curve2D, "path_indices": PackedInt32Array}.
## The returned curve is a new closed vector path with a duplicate final
## anchor (incoming handle on final anchor), suitable for Contour.fresh().
static func find_region(paths: Array, point: Vector2, endpoint_epsilon: float = DEFAULT_ENDPOINT_EPSILON) -> Dictionary:
	if not point.is_finite() or not is_finite(endpoint_epsilon) or endpoint_epsilon<0.0 or endpoint_epsilon>MAX_ENDPOINT_EPSILON:
		return {"status":"invalid_input"}
	if paths.is_empty():return {"status":"outside"}
	if paths.size()>MAX_PATHS:return {"status":"limit"}
	var nodes: Array[Vector2] = []
	var adjacency: Array = []
	var edges: Array = []
	var budget := [0]
	var cubic_count := 0
	for index in paths.size():
		var item = paths[index]
		if not item is Dictionary or not item.get("curve") is Curve2D:return {"status":"invalid_input"}
		var curve: Curve2D = item.curve
		var xf = item.get("transform",Transform2D.IDENTITY)
		if not xf is Transform2D or not xf.is_finite() or is_zero_approx(xf.determinant()) or curve.point_count<2:
			return {"status":"invalid_input"}
		var existing_closed: bool = bool(item.get("closed",false))
		var segment_count := curve.point_count-1
		if existing_closed and curve.get_point_position(0)!=curve.get_point_position(curve.point_count-1):segment_count+=1
		cubic_count += segment_count
		if cubic_count>MAX_CUBICS:return {"status":"limit"}
		var cubics: Array[PackedVector2Array] = []
		for i in segment_count:
			var j := (i+1)%curve.point_count
			var a := curve.get_point_position(i)
			var d := curve.get_point_position(j)
			var controls := PackedVector2Array([xf*a,xf*(a+curve.get_point_out(i)),xf*(d+curve.get_point_in(j)),xf*d])
			for p in controls:
				if not p.is_finite():return {"status":"invalid_input"}
			cubics.append(controls)
		var start := _endpoint(nodes,adjacency,cubics[0][0],endpoint_epsilon)
		var finish := _endpoint(nodes,adjacency,cubics[-1][3],endpoint_epsilon)
		if start<0 or finish<0:return {"status":"ambiguous"}
		# Only the COPY is snapped for numerical equality. Translate its
		# control point with the anchor to preserve the authored tangent.
		var first: PackedVector2Array = cubics[0]
		first[1] += nodes[start]-first[0]
		first[0] = nodes[start]
		cubics[0] = first
		var last: PackedVector2Array = cubics[-1]
		last[2] += nodes[finish]-last[3]
		last[3] = nodes[finish]
		cubics[-1] = last
		var leaves: Array = []
		for cubic in cubics:
			if not _flatten(cubic,0,leaves,budget):return {"status":"limit_or_ambiguous"}
		if leaves.is_empty():return {"status":"ambiguous"}
		edges.append({"start":start,"end":finish,"cubics":cubics,"leaves":leaves,"existing_closed":existing_closed})
		adjacency[start].append(index)
		adjacency[finish].append(index)

	# Connected components whose every endpoint has degree two are cycles.
	# Degree >2 requires a real face graph/junction treatment and is refused,
	# rather than picking an arbitrary continuation.
	var visited := {}
	var cycles: Array = []
	for index in edges.size():
		if visited.has(index):continue
		var component: Array[int] = [index]
		visited[index] = true
		var at := 0
		var closed := true
		while at<component.size():
			var edge = edges[component[at]]
			at += 1
			for endpoint in [edge.start,edge.end]:
				if adjacency[endpoint].size()!=2:closed=false
				for other in adjacency[endpoint]:
					if visited.has(other):continue
					visited[other]=true
					component.append(other)
		if not closed:continue
		var cycle := _cycle(edges,adjacency,component)
		if cycle.is_empty():return {"status":"ambiguous"}
		cycles.append(cycle)

	var containing: Array = []
	for cycle in cycles:
		for leaf in cycle.leaves:
			if _point_distance(point,leaf.controls[0],leaf.controls[3])<=leaf.error+endpoint_epsilon:
				return {"status":"boundary"}
		if Geometry2D.is_point_in_polygon(point,cycle.polygon):containing.append(cycle)
	if containing.is_empty():return {"status":"outside"}
	if containing.size()!=1:return {"status":"ambiguous"}
	var region = containing[0]
	if region.indices.size()==1 and edges[region.indices[0]].existing_closed:return {"status":"existing_closed"}
	# Avoid constructing the wrong fill for holes, even if click is in
	# the annulus. A nested boundary will need a compound path later.
	for cycle in cycles:
		if cycle==region:continue
		if Geometry2D.is_point_in_polygon(cycle.polygon[0],region.polygon):
			return {"status":"nested"}
	if Geometry2D.triangulate_polygon(region.polygon).is_empty():return {"status":"ambiguous"}
	var leaves: Array = region.leaves
	for i in leaves.size():
		for j in range(i+1,leaves.size()):
			if j==i+1:
				if not _safe_join(leaves[i],leaves[j]):return {"status":"ambiguous"}
			elif i==0 and j==leaves.size()-1:
				if not _safe_join(leaves[j],leaves[i]):return {"status":"ambiguous"}
			elif not _separate(leaves[i],leaves[j],endpoint_epsilon):
				return {"status":"ambiguous"}
	# A distinct line touching/intersecting a selected boundary would split
	# or change the region. Refuse rather than filling across a crossing.
	for i in edges.size():
		if i in region.indices:continue
		for other in edges[i].leaves:
			for leaf in leaves:
				if not _separate(leaf,other,endpoint_epsilon):return {"status":"ambiguous"}

	return {"status":"ok","curve":_face_curve(region.cubics),"path_indices":PackedInt32Array(region.indices)}

static func _endpoint(nodes: Array[Vector2], adjacency: Array, p: Vector2, epsilon: float) -> int:
	var matches: Array[int] = []
	for i in nodes.size():
		if nodes[i].distance_to(p)<=epsilon:matches.append(i)
	if matches.size()>1:return -1
	if matches.size()==1:return matches[0]
	nodes.append(p)
	adjacency.append([])
	return nodes.size()-1

static func _point_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

# A Bézier lies inside its control hull. If projection of each successive
# control onto the chord is monotone, the subcurve cannot loop back on
# itself. A flat leaf stays in the chord's error capsule. These bounds let
# us refuse near intersections instead of trusting a coarse display mesh.
static func _flatten(c: PackedVector2Array, depth: int, leaves: Array, budget: Array, tolerance := FLATNESS) -> bool:
	var a := c[0]
	var d := c[3]
	var chord := d-a
	var length_sq := chord.length_squared()
	var p := (c[1]-a).dot(chord)
	var q := (c[2]-a).dot(chord)
	var error := maxf(_point_distance(c[1],a,d),_point_distance(c[2],a,d))
	if length_sq>0.0 and p>=0.0 and q>=p and q<=length_sq and error<=tolerance:
		if budget[0]>=MAX_LEAVES:return false
		budget[0]+=1
		leaves.append({"controls":c,"error":error})
		return true
	if depth>=MAX_DEPTH:return false
	var ab := (a+c[1])*0.5
	var bc := (c[1]+c[2])*0.5
	var cd := (c[2]+d)*0.5
	var abc := (ab+bc)*0.5
	var bcd := (bc+cd)*0.5
	var mid := (abc+bcd)*0.5
	return _flatten(PackedVector2Array([a,ab,abc,mid]),depth+1,leaves,budget,tolerance) and _flatten(PackedVector2Array([mid,bcd,cd,d]),depth+1,leaves,budget,tolerance)

static func _reverse(c: PackedVector2Array) -> PackedVector2Array:
	return PackedVector2Array([c[3],c[2],c[1],c[0]])

static func _cycle(edges: Array, adjacency: Array, component: Array[int]) -> Dictionary:
	var indices: Array[int] = []
	var cubics: Array[PackedVector2Array] = []
	var leaves: Array = []
	var x := component[0]
	var node: int = edges[x].start
	var entry := node
	while x not in indices:
		indices.append(x)
		var edge = edges[x]
		var forward: bool = node==edge.start
		if forward:
			cubics.append_array(edge.cubics)
			leaves.append_array(edge.leaves)
			node=edge.end
		else:
			if node!=edge.end:return {}
			for i in range(edge.cubics.size()-1,-1,-1):cubics.append(_reverse(edge.cubics[i]))
			for i in range(edge.leaves.size()-1,-1,-1):
				var leaf = edge.leaves[i]
				leaves.append({"controls":_reverse(leaf.controls),"error":leaf.error})
			node=edge.start
		if node==entry:break
		var links: Array = adjacency[node]
		x=links[1] if links[0]==x else links[0]
	if node!=entry or indices.size()!=component.size() or leaves.size()<3:return {}
	var polygon := PackedVector2Array()
	for leaf in leaves:polygon.append(leaf.controls[0])
	return {"indices":indices,"cubics":cubics,"leaves":leaves,"polygon":polygon}

# Adjacent pieces are allowed to share their exact endpoint, but their
# control hulls must be separated by a line through it, not overlap on
# the same side. This rejects cusps/retracing instead of guessing.
static func _safe_join(left: Dictionary, right: Dictionary) -> bool:
	var a: PackedVector2Array=left.controls
	var b: PackedVector2Array=right.controls
	var joint := a[3]
	if joint!=b[0]:return false
	var axis := ((b[3]-joint).normalized()-(a[0]-joint).normalized()).normalized()
	if axis==Vector2.ZERO:return false
	for i in range(3):
		var v := a[i]-joint
		if v!=Vector2.ZERO and v.dot(axis)>=-0.0000001*v.length():return false
	for i in range(1,4):
		var v := b[i]-joint
		if v!=Vector2.ZERO and v.dot(axis)<=0.0000001*v.length():return false
	return true

static func _separate(left: Dictionary, right: Dictionary, epsilon: float) -> bool:
	var a: Vector2=left.controls[0]
	var b: Vector2=left.controls[3]
	var c: Vector2=right.controls[0]
	var d: Vector2=right.controls[3]
	var margin: float=left.error+right.error+epsilon
	# Cheap conservative bounding test for faraway paths.
	if maxf(a.x,b.x)+margin<minf(c.x,d.x) or maxf(c.x,d.x)+margin<minf(a.x,b.x):return true
	if maxf(a.y,b.y)+margin<minf(c.y,d.y) or maxf(c.y,d.y)+margin<minf(a.y,b.y):return true
	if Geometry2D.segment_intersects_segment(a,b,c,d)!=null:return false
	var distance := minf(minf(_point_distance(a,c,d),_point_distance(b,c,d)),minf(_point_distance(c,a,b),_point_distance(d,a,b)))
	return distance>margin

# Shift+Bucket only. Work in layer coordinates. The graph owns cuts, never
# the document. Double scalar evaluation keeps Newton steps independent of
# the precision of Vector2 at the layer's origin.
const Gizmos=preload("gizmos.gd")
const EPS=DEFAULT_ENDPOINT_EPSILON
const MAX_BOXES=32768
const MAX_NODES=512

static func _jet(c:PackedVector2Array,t:float)->Array:
	var s:=1.0-t
	var result:=[]
	for k in 2:
		var a:=c[0][k]
		var b:=c[1][k]
		var d:=c[2][k]
		var e:=c[3][k]
		if c[0]==c[1] and c[2]==c[3]:
			# A straight edge can use arc fraction, preserving zero handles.
			result.append(lerpf(a,e,t))
			result.append(e-a)
		else:
			result.append(s*s*s*a+3.0*s*t*(s*b+t*d)+t*t*t*e)
			result.append(3.0*(s*s*(b-a)+2.0*s*t*(d-b)+t*t*(e-d)))
	return result

static func _box(c:PackedVector2Array,l:float,r:float)->Dictionary:
	var a:=_jet(c,l)
	var b:=_jet(c,r)
	var h:=(r-l)/3.0
	var lo:=[]
	var hi:=[]
	for k in [0,2]:
		var p:float=a[k]+a[k+1]*h
		var q:float=b[k]-b[k+1]*h
		lo.append(minf(minf(a[k],b[k]),minf(p,q)))
		hi.append(maxf(maxf(a[k],b[k]),maxf(p,q)))
	var d:=Vector2(a[1],a[3])
	var e:=Vector2(b[1],b[3])
	var mid:=Vector2((b[0]-a[0])/h,(b[2]-a[2])/h)-d-e
	return {"c":c,"l":l,"r":r,"lo":lo,"hi":hi,"size":maxf(hi[0]-lo[0],hi[1]-lo[1]),
		"dirs":[d.normalized(),mid.normalized(),e.normalized()]}

# The derivative is a convex combination of the three difference vectors.
# A consistent strict cross sign for both nets excludes a second root:
# two intersections would give parallel secants. Ignore zero differences.
static func _transverse(a,b)->bool:
	var sign_cross:=0.0
	for d in a.dirs:
		if d==Vector2.ZERO:continue
		for e in b.dirs:
			if e==Vector2.ZERO:continue
			var det:float=d.cross(e)
			if absf(det)<0.002 or det*sign_cross<0.0:return false
			sign_cross=det
	return sign_cross!=0.0

static func _root(a,b)->Array:
	var t:float=(a.l+a.r)*0.5
	var u:float=(b.l+b.r)*0.5
	for iteration in 14:
		var p:=_jet(a.c,t)
		var q:=_jet(b.c,u)
		var x:float=q[0]-p[0]
		var y:float=q[2]-p[2]
		var det:float=p[1]*q[3]-p[3]*q[1]
		if not is_finite(det) or absf(det)<1e-12:return []
		if maxf(absf(x),absf(y))<1e-10:
			return [t,u,Vector2(p[0],p[2])]
		t+=(x*q[3]-y*q[1])/det
		u+=(x*p[3]-y*p[1])/det
		if not is_finite(t) or not is_finite(u):return []
		t=clampf(t,a.l,a.r)
		u=clampf(u,b.l,b.r)
	return []

# A true root can lie just beyond a subdivision boundary (e.g. under
# affine roundoff). Only accept the wider interval if uniqueness still
# holds on its entirety. Duplicate hits are reconciled by both parameters.
static func _padded(box)->Dictionary:
	var pad:float=(box.r-box.l)*0.125
	return _box(box.c,maxf(0,box.l-pad),minf(1,box.r+pad))

static func _crossings(a,b,hits:Array,work:Array,depth:=0)->bool:
	work[0]+=1
	if work[0]>MAX_BOXES:return false
	for k in 2:
		if a.hi[k]+EPS<b.lo[k] or b.hi[k]+EPS<a.lo[k]:return true
	# Adjacent authored segments may continue smoothly across a shared
	# endpoint. Prove their local hulls meet only at that point.
	for i in [0,3]:
		if (i==0 and a.l!=0.0) or (i==3 and a.r!=1.0):continue
		for j in [0,3]:
			if (j==0 and b.l!=0.0) or (j==3 and b.r!=1.0) or a.c[i]!=b.c[j]:continue
			var left:=_portion(a.c,a.l,a.r)
			var right:=_portion(b.c,b.l,b.r)
			if i==0:left=_reverse(left)
			if j==3:right=_reverse(right)
			if _safe_join({"controls":left},{"controls":right}):return true
	if _transverse(a,b):
		var hit:=_root(a,b)
		if hit.is_empty() and depth>0:
			var wide_a:=_padded(a)
			var wide_b:=_padded(b)
			if _transverse(wide_a,wide_b):hit=_root(wide_a,wide_b)
		if not hit.is_empty():
			hits.append(hit)
			return true
	if depth>=36 or maxf(a.size,b.size)<EPS:return false
	if a.size>=b.size:
		var m:float=(a.l+a.r)*0.5
		return _crossings(_box(a.c,a.l,m),b,hits,work,depth+1) and _crossings(_box(a.c,m,a.r),b,hits,work,depth+1)
	var mid:float=(b.l+b.r)*0.5
	return _crossings(a,_box(b.c,b.l,mid),hits,work,depth+1) and _crossings(a,_box(b.c,mid,b.r),hits,work,depth+1)

static func _cut(c:PackedVector2Array,t:float)->Array:
	var a:=c[0].lerp(c[1],t)
	var b:=c[1].lerp(c[2],t)
	var d:=c[2].lerp(c[3],t)
	var e:=a.lerp(b,t)
	var f:=b.lerp(d,t)
	var g:=e.lerp(f,t)
	return [PackedVector2Array([c[0],a,e,g]),PackedVector2Array([g,f,d,c[3]])]

static func _portion(c:PackedVector2Array,l:float,r:float)->PackedVector2Array:
	if c[0]==c[1] and c[2]==c[3]:
		var a:=c[0].lerp(c[3],l)
		# lerp at 1 can lose an ulp across the origin. A surviving knot
		# must still match the start of the next span exactly.
		var b:=c[3] if r==1.0 else c[0].lerp(c[3],r)
		return PackedVector2Array([a,a,b,b])
	var left:PackedVector2Array=c if r==1.0 else _cut(c,r)[0]
	return left if l==0.0 else _cut(left,l/r)[1]

static func _direction(c:PackedVector2Array)->Vector2:
	for i in range(1,4):
		if c[i]!=c[0]:return (c[i]-c[0]).normalized()
	return Vector2.ZERO

static func _face_curve(cubics:Array)->Curve2D:
	var output:=Curve2D.new()
	for i in cubics.size():
		var c:PackedVector2Array=cubics[i]
		output.add_point(c[0],Vector2.ZERO if i==0 else cubics[i-1][2]-c[0],c[1]-c[0])
	output.add_point(cubics[-1][3],cubics[-1][2]-cubics[-1][3])
	return output

static func _insert_cut(line,k:int,t:float)->bool:
	if line.cuts.has(k):return absf(line.cuts[k]-t)<1e-9
	if t<=0.0 or t>=1.0:return false
	line.cuts[k]=t
	return true

static func _half_edge(edges:Array,stars:Array,u:int,v:int,id:int,c:PackedVector2Array,poly:PackedVector2Array):
	stars[u].append(edges.size())
	edges.append({"u":u,"v":v,"id":id,"c":c,"poly":poly,"dir":_direction(c)})

# Existing painted faces must still follow this graph or be entirely clear
# of its selected component. A moved fill must not become a hidden overlap.
static func _paint_clear(painted:Array,edges:Array,polygon:PackedVector2Array)->bool:
	for prior in painted:
		if not Geometry2D.intersect_polygons(polygon,prior.poly).is_empty():return false
		var bounds:=Rect2(polygon[0],Vector2.ZERO)
		for p in polygon:bounds=bounds.expand(p)
		if not bounds.grow(FLATNESS).intersects(prior.bounds.grow(FLATNESS)):continue
		for c in prior.cubics:
			var matched:=false
			for e in edges:
				if c==e.c:
					matched=true
					break
			if not matched:return false
	return true

# A single hole is unambiguous only when the complete graph consists of
# two separate simple cycles. Keep ordinary Bucket and general nesting
# conservative. Both source boundaries participate in selection and z-order.
static func _ring(faces:Array,point:Vector2)->Dictionary:
	var refused:={"status":"nested"}
	if faces.size()!=2:return refused
	var outer=faces[0]
	var inner=faces[1]
	if inner.area>outer.area:
		outer=faces[1]
		inner=faces[0]
	if not Geometry2D.is_point_in_polygon(point,outer.poly) or Geometry2D.is_point_in_polygon(point,inner.poly):return refused
	if not Geometry2D.is_point_in_polygon(inner.poly[0],outer.poly):return refused
	var outer_leaves:=[]
	var inner_leaves:=[]
	var budget:=[0]
	for c in outer.cubics:
		if not _flatten(c,0,outer_leaves,budget):return refused
	for c in inner.cubics:
		if not _flatten(c,0,inner_leaves,budget):return refused
	for a in outer_leaves:
		for b in inner_leaves:
			if not _separate(a,b,EPS):return refused
	var ids:PackedInt32Array=outer.ids.duplicate()
	for i in inner.ids:
		if not ids.has(i):ids.append(i)
	return {"status":"ok","curve":_face_curve(outer.cubics),"hole":_face_curve(inner.cubics),"path_indices":ids}

static func intersection_face(paths:Array,point:Vector2,allow_hole:=false)->Dictionary:
	if not point.is_finite():return {"status":"invalid_input"}
	if paths.size()>MAX_PATHS:return {"status":"limit"}
	var nodes:Array[Vector2]=[]
	var stars:Array=[]
	var lines:Array=[]
	var painted:Array=[]
	var budget:=[0]
	var ambiguous:={"status":"ambiguous"}
	var invalid:={"status":"invalid_input"}
	var limit:={"status":"limit"}
	var count:=0
	for index in paths.size():
		var item=paths[index]
		if not item is Dictionary or not item.get("curve") is Curve2D:return invalid
		var c:Curve2D=item.curve
		var xf=item.get("transform",Transform2D.IDENTITY)
		if not xf is Transform2D or not xf.is_finite() or not is_finite(xf.determinant()) or is_zero_approx(xf.determinant()) or c.point_count<2:return invalid
		var closed:bool=item.get("closed",false)
		if closed and not item.get("fill_only",false):return {"status":"unsupported"}
		var n:=c.point_count-1
		if closed and c.get_point_position(0)!=c.get_point_position(n):n+=1
		count+=n
		if count>MAX_CUBICS:return limit
		var poly:=PackedVector2Array()
		var cubics:=[]
		var bounds:=Rect2(xf*c.get_point_position(0),Vector2.ZERO)
		for i in n:
			var j:=(i+1)%c.point_count
			var a:=c.get_point_position(i)
			var b:=c.get_point_position(j)
			var net:=PackedVector2Array([xf*a,xf*(a+c.get_point_out(i)),xf*(b+c.get_point_in(j)),xf*b])
			for p in net:
				if not p.is_finite() or p.length_squared()>1e16:return invalid
				bounds=bounds.expand(p)
			if net[0].distance_to(net[3])<=EPS:return ambiguous
			var chord:=net[3]-net[0]
			var monotone:=true
			for k in 3:
				if (net[k+1]-net[k]).dot(chord)<0.0:monotone=false
			var leaves:=[]
			if not _flatten(net,0,leaves,budget):return limit
			for l in leaves.size():
				var leaf=leaves[l]
				if _point_distance(point,leaf.controls[0],leaf.controls[3])<=leaf.error+EPS:
					if Gizmos.nearest_cubic(Array(net),point).distance_to(point)<=EPS:return {"status":"boundary"}
					return ambiguous
				# A single cubic must not loop back through itself.
				if l>0 and not _safe_join(leaves[l-1],leaf):return ambiguous
				if not monotone:
					for m in range(l-1):
						if not _separate(leaves[m],leaf,EPS):return ambiguous
				poly.append(leaf.controls[0])
			if closed:
				cubics.append(net)
				continue
			if lines.size()>=MAX_PATHS:return limit
			var u:=_endpoint(nodes,stars,net[0],EPS)
			var v:=_endpoint(nodes,stars,net[3],EPS)
			if u<0 or v<0 or u==v:return ambiguous
			lines.append({"box":_box(net,0.0,1.0),"id":index,"cuts":{u:0.0,v:1.0}})
		if closed:
			if poly.size()<3 or Geometry2D.triangulate_polygon(poly).is_empty():return ambiguous
			if Geometry2D.is_point_in_polygon(point,poly):return {"status":"existing_closed"}
			painted.append({"poly":poly,"cubics":cubics,"bounds":bounds})
	var work:=[0]
	for i in lines.size():
		var line=lines[i]
		for j in i:
			var other=lines[j]
			var hits:=[]
			if not _crossings(line.box,other.box,hits,work):return limit if work[0]>MAX_BOXES else ambiguous
			for hit in hits:
				var k:=_endpoint(nodes,stars,hit[2],EPS)
				if nodes.size()>MAX_NODES:return limit
				if k<0 or not _insert_cut(line,k,hit[0]) or not _insert_cut(other,k,hit[1]):return ambiguous

	# Half-edge identity, not just endpoint pairs: two arcs of a lens have
	# the same endpoints. Twins are consecutive and differ in their low bit.
	var edges:=[]
	budget[0]=0
	for line in lines:
		var order:Array=line.cuts.keys()
		order.sort_custom(func(i,j):return line.cuts[i]<line.cuts[j])
		for i in range(1,order.size()):
			var u:int=order[i-1]
			var v:int=order[i]
			var c:=_portion(line.box.c,line.cuts[u],line.cuts[v])
			c[1]+=nodes[u]-c[0]
			c[2]+=nodes[v]-c[3]
			c[0]=nodes[u]
			c[3]=nodes[v]
			var leaves:=[]
			if not _flatten(c,0,leaves,budget):return limit
			var poly:=PackedVector2Array()
			for leaf in leaves:poly.append(leaf.controls[0])
			poly.append(c[3])
			_half_edge(edges,stars,u,v,line.id,c,poly)
			var back:=poly.duplicate()
			back.reverse()
			_half_edge(edges,stars,v,u,line.id,_reverse(c),back)
	for star in stars:
		star.sort_custom(func(i,j):return edges[i].dir.angle()<edges[j].dir.angle())
		for i in star.size():
			if star.size()>1 and edges[star[i]].dir.distance_to(edges[star[i-1]].dir)<0.002:return ambiguous
	var seen:={}
	var selected:=[]
	var ring_candidate:=allow_hole and painted.is_empty() and stars.all(func(star):return star.size()==2)
	var faces:=[]
	var nested:=false
	for start in edges.size():
		if seen.has(start):continue
		var key:int=start
		var polygon:=PackedVector2Array()
		var ids:=PackedInt32Array()
		var cubics:=[]
		var area:=0.0
		var vertices:Dictionary={}
		var simple:=true
		while not seen.has(key):
			seen[key]=true
			var edge=edges[key]
			if vertices.has(edge.u):simple=false
			vertices[edge.u]=true
			cubics.append(edge.c)
			for j in range(1,edge.poly.size()):
				polygon.append(edge.poly[j-1])
				area+=(edge.poly[j-1]-point).cross(edge.poly[j]-point)
			if not ids.has(edge.id):ids.append(edge.id)
			var outgoing:Array=stars[edge.v]
			key=outgoing[outgoing.find(key^1)-1]
		if key!=start:return ambiguous
		if area<=EPS or polygon.size()<3:continue
		var contains:=Geometry2D.is_point_in_polygon(point,polygon)
		if not contains and not ring_candidate:continue
		if not simple or Geometry2D.triangulate_polygon(polygon).is_empty():return ambiguous
		if ring_candidate:faces.append({"cubics":cubics,"ids":ids,"area":area,"poly":polygon})
		if not contains:continue
		for i in nodes.size():
			if not vertices.has(i) and Geometry2D.is_point_in_polygon(nodes[i],polygon):
				if not ring_candidate:return {"status":"nested"}
				nested=true
		if not _paint_clear(painted,edges,polygon):return ambiguous
		selected.append({"status":"ok","curve":_face_curve(cubics),"path_indices":ids})
	if nested and faces.size()==2 and faces[0].cubics.size()+faces[1].cubics.size()==lines.size():
		return _ring(faces,point)
	if nested:return {"status":"nested"}
	if selected.is_empty():return {"status":"outside"}
	return selected[0] if selected.size()==1 else ambiguous
