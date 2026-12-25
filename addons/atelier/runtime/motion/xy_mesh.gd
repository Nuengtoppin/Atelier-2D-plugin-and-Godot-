@tool
extends RefCounted

# Geometry lives in normalized field coordinates. Axis labels are independent.
static func initial_grid(f: Dictionary):
	f.axes = [-1.0,1.0,-1.0,1.0]
	f.points = []
	f.faces = []
	f.manual = []
	for row in 3:
		for col in 3:
			f.points.append([float(col-1),float(row-1)])
	for i in 4:
		var a := i+i/2
		if f.diagonals[i]:
			f.faces.append_array([[a,a+1,a+4],[a,a+4,a+3]])
		else:
			f.faces.append_array([[a,a+1,a+3],[a+1,a+4,a+3]])
	f.erase("diagonals")

static func point(f: Dictionary,i: int) -> Vector2:
	return Vector2(f.points[i][0],f.points[i][1])

static func cursor(f: Dictionary) -> Vector2:
	return Vector2(f.at[0],f.at[1])

static func axis_value(f: Dictionary,q: Vector2,axis: int) -> float:
	var a := axis*2
	return lerpf(f.axes[a],f.axes[a+1],(q[axis]+1.0)*0.5)

static func normalize(f: Dictionary,x: float,y: float) -> Vector2:
	return Vector2(inverse_lerp(f.axes[0],f.axes[1],x)*2-1,inverse_lerp(f.axes[2],f.axes[3],y)*2-1)

static func valid_axes(bounds: Array) -> bool:
	if bounds.size()!=4:
		return false
	for x in bounds:
		if not x is float or not is_finite(x):
			return false
	for a in [0,2]:
		if bounds[a]>=bounds[a+1] or not is_finite(bounds[a+1]-bounds[a]):
			return false
	return true

static func find(f: Dictionary,q: Vector2) -> int:
	for i in f.points.size():
		if point(f,i)==q:
			return i
	return -1

static func edge(a: int,b: int) -> Vector2i:
	return Vector2i(mini(a,b),maxi(a,b))

static func edges(f: Dictionary) -> Dictionary:
	var result := {}
	for i in f.faces.size():
		var tri = f.faces[i]
		for j in 3:
			var e := edge(tri[j],tri[(j+1)%3])
			if not result.has(e):
				result[e] = []
			result[e].append(i)
	if f.faces.is_empty() and f.points.size()>1:
		var order := range(f.points.size())
		order.sort_custom(func(i,j): return point(f,i)<point(f,j))
		for j in range(1,order.size()):
			result[edge(order[j-1],order[j])] = []
	return result

static func weights(f: Dictionary) -> Dictionary:
	var q := cursor(f)
	var exact := find(f,q)
	if exact>=0:
		return {exact:1.0}
	if f.points.is_empty():
		return {}
	if f.points.size()==1:
		return {0:1.0}
	for tri in f.faces:
		var a := point(f,tri[0])
		var b := point(f,tri[1])
		var c := point(f,tri[2])
		var area := (b-a).cross(c-a)
		if area==0:
			continue
		var u := (b-q).cross(c-q)/area
		var v := (c-q).cross(a-q)/area
		var w := 1.0-u-v
		if minf(u,minf(v,w))>=-0.0000005:
			u = maxf(0,u)
			v = maxf(0,v)
			w = maxf(0,w)
			var total := u+v+w
			return {tri[0]:u/total,tri[1]:v/total,tri[2]:w/total}
	# Clamp to the nearest boundary, including the collinear case.
	var best := INF
	var result := {}
	var all := edges(f)
	for e in all:
		if all[e].size()>1:
			continue
		var a := point(f,e.x)
		var d := point(f,e.y)-a
		var t := clampf((q-a).dot(d)/d.length_squared(),0,1)
		var dist := q.distance_squared_to(a+t*d)
		if dist<best:
			result = {e.x:1.0-t,e.y:t}
			best = dist
	return result

static func crosses(f: Dictionary,ab: Vector2i,cd: Vector2i) -> bool:
	var a := point(f,ab.x)
	var b := point(f,ab.y)
	var c := point(f,cd.x)
	var d := point(f,cd.y)
	return (b-a).cross(c-a)*(b-a).cross(d-a)<0 and (d-c).cross(a-c)*(d-c).cross(b-c)<0

static func opposite(f: Dictionary,e: Vector2i,adjacent: Array) -> Vector2i:
	if adjacent.size()!=2:
		return Vector2i(-1,-1)
	var ends := []
	for idx in adjacent:
		for i in f.faces[idx]:
			if i!=e.x and i!=e.y:
				ends.append(i)
	return edge(ends[0],ends[1])

static func flip(f: Dictionary,e: Vector2i,adjacent: Array) -> Vector2i:
	var other := opposite(f,e,adjacent)
	if other.x<0 or not crosses(f,e,other):
		return Vector2i(-1,-1)
	f.faces[adjacent[0]] = [other.x,other.y,e.x]
	f.faces[adjacent[1]] = [other.x,other.y,e.y]
	return other

# Insert an edge by retriangulating the strip of intersected faces.
static func connect_pair(f: Dictionary,wanted: Vector2i) -> bool:
	var all := edges(f)
	if all.has(wanted):
		return true
	var a := point(f,wanted.x)
	var direction := point(f,wanted.y)-a
	if direction==Vector2.ZERO:
		return false
	for i in f.points.size():
		var v := point(f,i)-a
		if i!=wanted.x and i!=wanted.y and direction.cross(v)==0 and v.dot(direction)>0 and v.dot(direction)<direction.length_squared():
			return false
	var strip := {}
	for e in all:
		if crosses(f,wanted,e):
			for idx in all[e]:
				strip[idx] = true
	if strip.is_empty():
		return false
	var border := {}
	for e in all:
		var count := 0
		for idx in all[e]:
			if strip.has(idx):
				count += 1
		if count==1:
			for i in [e.x,e.y]:
				if not border.has(i):
					border[i] = []
				border[i].append(e.y if i==e.x else e.x)
	if not border.has(wanted.x) or not border.has(wanted.y):
		return false
	var replacement := []
	for first in border[wanted.x]:
		var chain := [wanted.x,first]
		while chain.back()!=wanted.y:
			var adj = border[chain.back()]
			if adj.size()!=2 or chain.size()>border.size():
				return false
			chain.append(adj[1] if adj[0]==chain[-2] else adj[0])
		var poly := PackedVector2Array()
		for i in chain:
			poly.append(point(f,i))
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			return false
		for j in range(0,tris.size(),3):
			replacement.append([chain[tris[j]],chain[tris[j+1]],chain[tris[j+2]]])
	if replacement.size()!=strip.size():
		return false
	for idx in strip:
		f.faces[idx] = replacement.pop_back()
	return true

static func pin(f: Dictionary,e: Vector2i):
	f.manual = f.manual.filter(func(pair): return not crosses(f,e,edge(pair[0],pair[1])))
	if not f.manual.has([e.x,e.y]):
		f.manual.append([e.x,e.y])

static func insert(f: Dictionary,q: Vector2) -> int:
	# Subdivide the containing triangle (both neighbours for an edge).
	# This preserves the pre-existing interpolant across the rest of the field.
	var idx: int = f.points.size()
	f.points.append([q.x,q.y])
	var updated := []
	var changed := false
	var split := Vector2i(-1,-1)
	for tri in f.faces:
		var a := point(f,tri[0])
		var b := point(f,tri[1])
		var c := point(f,tri[2])
		var signum := signf((b-a).cross(c-a))
		var children := []
		var inside := true
		var boundary := Vector2i(-1,-1)
		for j in 3:
			var u: int = tri[j]
			var v: int = tri[(j+1)%3]
			var side := (point(f,v)-point(f,u)).cross(q-point(f,u))*signum
			if side<0:
				inside = false
				break
			if side==0:
				boundary = edge(u,v)
			else:
				children.append([u,v,idx])
		if inside:
			updated.append_array(children)
			changed = true
			if boundary.x>=0:
				split = boundary
		else:
			updated.append(tri)
	if not changed:
		return rebuild(f)
	f.faces = updated
	if split.x>=0 and f.manual.has([split.x,split.y]):
		f.manual.erase([split.x,split.y])
		f.manual.append_array([[split.x,idx],[split.y,idx]])
	return 0

static func rebuild(f: Dictionary) -> int:
	var packed := PackedVector2Array()
	for i in f.points.size():
		packed.append(point(f,i))
	var tris := Geometry2D.triangulate_delaunay(packed) if packed.size()>=3 else PackedInt32Array()
	f.faces = []
	for j in range(0,tris.size(),3):
		f.faces.append([tris[j],tris[j+1],tris[j+2]])
	var keep := []
	for pair in f.manual:
		var e := edge(pair[0],pair[1])
		var valid := true
		for prev in keep:
			if crosses(f,e,edge(prev[0],prev[1])):
				valid = false
				break
		if valid and connect_pair(f,e):
			keep.append(pair)
	var lost: int = f.manual.size()-keep.size()
	f.manual = keep
	return lost

static func remove(f: Dictionary,i: int):
	f.points.remove_at(i)
	f.poses.remove_at(i)
	f.manual = f.manual.filter(func(pair): return not pair.has(i))
	for pair in f.manual:
		for j in 2:
			if pair[j]>i:
				pair[j] -= 1
	rebuild(f)

static func valid(f: Dictionary) -> bool:
	if not f.has("points"):
		if f.poses.size()!=9 or not f.get("diagonals") is Array or f.diagonals.size()!=4:
			return false
		for d in f.diagonals:
			if not d is bool:
				return false
		initial_grid(f)
	if not f.points is Array or f.poses.size()!=f.points.size() or not f.get("axes") is Array or not valid_axes(f.axes):
		return false
	var seen := {}
	for pair in f.points:
		if not pair is Array or pair.size()!=2:
			return false
		for n in pair:
			if not n is float or not is_finite(n) or absf(n)>1:
				return false
		var p := Vector2(pair[0],pair[1])
		if seen.has(p):
			return false
		seen[p] = true
	for name in ["faces","manual"]:
		if not f.get(name) is Array:
			return false
		for row in f[name]:
			if not row is Array or row.size()!=(3 if name=="faces" else 2):
				return false
			for i in row.size():
				var n = row[i]
				if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or n!=int(n) or n<0 or n>=f.points.size():
					return false
				row[i] = int(n)
			if row[0]==row[1] or (row.size()==3 and row[2] in [row[0],row[1]]):
				return false
	for row in f.faces:
		if (point(f,row[1])-point(f,row[0])).cross(point(f,row[2])-point(f,row[0]))==0:
			return false
	return true


