@tool
extends RefCounted

## Authoring-only fill boundary discovery. Inputs are complete vector paths
## whose anchors/handles are converted to ONE caller-chosen coordinate space.
## This does not read or mutate a document, its source paths, or their IDs.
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

	var output := Curve2D.new()
	for i in region.cubics.size():
		var cubic: PackedVector2Array = region.cubics[i]
		var incoming := Vector2.ZERO
		if i>0:incoming=region.cubics[i-1][2]-cubic[0]
		output.add_point(cubic[0],incoming,cubic[1]-cubic[0])
	var final: PackedVector2Array = region.cubics[-1]
	output.add_point(final[3],final[2]-final[3])
	return {"status":"ok","curve":output,"path_indices":PackedInt32Array(region.indices)}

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
static func _flatten(c: PackedVector2Array, depth: int, leaves: Array, budget: Array) -> bool:
	var a := c[0]
	var d := c[3]
	var chord := d-a
	var length_sq := chord.length_squared()
	var p := (c[1]-a).dot(chord)
	var q := (c[2]-a).dot(chord)
	var error := maxf(_point_distance(c[1],a,d),_point_distance(c[2],a,d))
	if length_sq>0.0 and p>=0.0 and q>=p and q<=length_sq and error<=FLATNESS:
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
	return _flatten(PackedVector2Array([a,ab,abc,mid]),depth+1,leaves,budget) and _flatten(PackedVector2Array([mid,bcd,cd,d]),depth+1,leaves,budget)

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

# Explicit Shift+Bucket. Build a temporary planar graph of straight open
# strokes only. No authoring vertices, path IDs or bindings are split.
static func straight_face(paths: Array, point: Vector2) -> Dictionary:
	if not point.is_finite() or paths.size()>MAX_PATHS:return {"status":"limit"}
	var nodes: Array[Vector2]=[]
	var stars: Array=[]
	var lines: Array=[]
	var painted: Array=[]
	var eps := DEFAULT_ENDPOINT_EPSILON
	for index in paths.size():
		var item=paths[index]
		var c: Curve2D=item.curve
		var xf: Transform2D=item.get("transform",Transform2D.IDENTITY)
		if not xf.is_finite() or is_zero_approx(xf.determinant()) or c.point_count<2:return {"status":"invalid_input"}
		if c.point_count>MAX_PATHS+1:return {"status":"limit"}
		var poly:=PackedVector2Array()
		for i in c.point_count:
			if c.get_point_in(i)!=Vector2.ZERO or c.get_point_out(i)!=Vector2.ZERO:return {"status":"unsupported"}
			var q:=xf*c.get_point_position(i)
			if not q.is_finite():return {"status":"invalid_input"}
			poly.append(q)
		if item.get("closed",false):
			if not item.get("fill_only",false):return {"status":"unsupported"}
			if Geometry2D.is_point_in_polygon(point,poly):return {"status":"existing_closed"}
			painted.append(poly)
			continue
		for i in range(1,poly.size()):
			if lines.size()>=MAX_PATHS:return {"status":"limit"}
			var a:=poly[i-1]
			var b:=poly[i]
			if a.distance_to(b)<=eps:return {"status":"ambiguous"}
			if _point_distance(point,a,b)<=eps:return {"status":"boundary"}
			var u:=_endpoint(nodes,stars,a,eps)
			var v:=_endpoint(nodes,stars,b,eps)
			if u<0 or v<0 or u==v:return {"status":"ambiguous"}
			lines.append({"a":a,"b":b,"id":index,"cuts":[u,v]})
	for i in lines.size():
		var line=lines[i]
		for j in i:
			var other=lines[j]
			var d: Vector2=line.b-line.a
			var e: Vector2=other.b-other.a
			if absf(d.normalized().cross(e.normalized()))<0.00001:
				# Collinear overlap and near-parallel crossings have no
				# reliable angular order. Permit a single shared endpoint.
				if Geometry2D.segment_intersects_segment(line.a,line.b,other.a,other.b)!=null:return {"status":"ambiguous"}
				for pair in [[line,other],[other,line]]:
					for p in [pair[0].a,pair[0].b]:
						if p!=pair[1].a and p!=pair[1].b and _point_distance(p,pair[1].a,pair[1].b)<=eps:return {"status":"ambiguous"}
				continue
			var hit=Geometry2D.segment_intersects_segment(line.a,line.b,other.a,other.b)
			if hit==null:continue
			# Snap an exact shared endpoint by identity before relying on
			# floating point line intersection at high scene coordinates.
			for end in [line.a,line.b]:
				if end==other.a or end==other.b:hit=end
			var k:=_endpoint(nodes,stars,hit,eps)
			if k<0:return {"status":"ambiguous"}
			if nodes.size()>512:return {"status":"limit"}
			if not line.cuts.has(k):line.cuts.append(k)
			if not other.cuts.has(k):other.cuts.append(k)
	var owner: Dictionary={}
	for line in lines:
		var origin:Vector2=line.a
		line.cuts.sort_custom(func(i,j):return origin.distance_squared_to(nodes[i])<origin.distance_squared_to(nodes[j]))
		for i in range(1,line.cuts.size()):
			var u:int=line.cuts[i-1]
			var v:int=line.cuts[i]
			if stars[u].has(v):return {"status":"ambiguous"}
			stars[u].append(v)
			stars[v].append(u)
			owner[Vector2i(u,v)]=line.id
			owner[Vector2i(v,u)]=line.id
	for i in nodes.size():
		var center:=nodes[i]
		stars[i].sort_custom(func(a,b):return (nodes[a]-center).angle()<(nodes[b]-center).angle())
	var seen: Dictionary={}
	var selected: Array=[]
	for start in owner:
		if seen.has(start):continue
		var edge:Vector2i=start
		var polygon:=PackedVector2Array()
		var ids:=PackedInt32Array()
		var area:=0.0
		var vertices: Dictionary={}
		var simple:=true
		while not seen.has(edge):
			seen[edge]=true
			if vertices.has(edge.x):simple=false
			vertices[edge.x]=true
			polygon.append(nodes[edge.x])
			area+=(nodes[edge.x]-point).cross(nodes[edge.y]-point)
			if not ids.has(owner[edge]):ids.append(owner[edge])
			var outgoing: Array=stars[edge.y]
			edge=Vector2i(edge.y,outgoing[outgoing.find(edge.x)-1])
		if edge!=start:return {"status":"ambiguous"}
		if area<=eps or polygon.size()<3 or not Geometry2D.is_point_in_polygon(point,polygon):continue
		if not simple or Geometry2D.triangulate_polygon(polygon).is_empty():return {"status":"ambiguous"}
		for i in nodes.size():
			if not vertices.has(i) and Geometry2D.is_point_in_polygon(nodes[i],polygon):return {"status":"nested"}
		for prior in painted:
			var overlap=Geometry2D.intersect_polygons(polygon,prior)
			if not overlap.is_empty():return {"status":"ambiguous"}
		selected.append([polygon,ids])
	if selected.is_empty():return {"status":"outside"}
	if selected.size()!=1:return {"status":"ambiguous"}
	var curve:=Curve2D.new()
	for p in selected[0][0]:curve.add_point(p)
	curve.add_point(selected[0][0][0])
	return {"status":"ok","curve":curve,"path_indices":selected[0][1]}
