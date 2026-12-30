@tool
extends "skin_field.gd"

# Topology and weights are in the selected artwork's local space.
# Each map is indexed by a persistent bone id, unique within a Figure.
const ID=&"atelier_bone_id"
const Param=preload("parameter.gd")
var transforms:Array=[]
var sources:Array=[]
var missing:=false
var folded:=PackedInt32Array()
var maps:Dictionary={}
var order:Array=[]
var dirty:=true
var safety:=1.0
var previous:Transform2D
var rings:Array=[]
var topology_signature:String=""
var adjacent:Array=[]
var edges:Array=[]
var cache={}
# Rest-space broad phase only. Triangle order and exact edge cuts matter for
# material indices shared by the brush, seam solver and runtime contours.
const ROWS=32
var face_rows=[]
var edge_rows=[]
var row_scale=0.0

# Optional persistent offsets in mesh-owner coordinates. They are applied to
# the blended bone pose, not to the bind topology or per-bone weights.
var pose_offsets=PackedVector2Array()
var pose_active:=false
const PoseTrack=preload("mesh_pose_track.gd")
var key_track:PoseTrack

# Along p(t) = start + t * delta, each signed double area is quadratic.
# Find the first unsafe interval, even when both endpoints look valid.
static func motion_limit(start: PackedVector2Array, delta: PackedVector2Array, faces: PackedInt32Array, margin := 0.015) -> Dictionary:
	var limit := 1.0
	var face := -1
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var x := start[b] - start[a]
		var y := start[c] - start[a]
		var dx := delta[b] - delta[a]
		var dy := delta[c] - delta[a]
		var area := x.cross(y)
		var gap := area - maxf(0.000004, area * margin)
		if gap <= 0.0:return {"amount":0.0, "face":i/3}
		var linear := dx.cross(y) + x.cross(dy)
		var quadratic := dx.cross(dy)
		var end := limit
		if quadratic > 0.0:
			if linear >= 0.0:continue
			end = minf(end, -linear / (2.0 * quadratic))
		if gap + end * (linear + quadratic * end) > 0.0:continue
		# Only bisect a face that can shorten the current safe prefix.
		var lo := 0.0
		for step in 24:
			var mid := (lo + end) * 0.5
			if gap + mid * (linear + quadratic * mid) > 0.0:lo = mid
			else:end = mid
		limit = lo
		face = i / 3
	return {"amount":limit, "face":face}

func row(y:float)->int:
	return clampi(floori((y-bounds.position.y)*row_scale),0,ROWS-1)

func index_rest():
	face_rows.clear()
	edge_rows.clear()
	if rings.is_empty():return
	row_scale=ROWS/maxf(bounds.size.y,0.000001)
	for i in ROWS:
		face_rows.append([])
		edge_rows.append([])
	# Include a margin for the barycentric hit tolerance.
	var pad=maxf(0.001,bounds.size.y*0.0001)
	for i in range(0,triangles.size(),3):
		var a:float=rest[triangles[i]].y
		var b:float=rest[triangles[i+1]].y
		var c:float=rest[triangles[i+2]].y
		for k in range(row(minf(a,minf(b,c))-pad),row(maxf(a,maxf(b,c))+pad)+1):face_rows[k].append(i)
	for edge in edges:
		var a:float=rest[edge.x].y
		var b:float=rest[edge.y].y
		for k in range(row(minf(a,b)-pad),row(maxf(a,b)+pad)+1):edge_rows[k].append(edge)


func set_pose_offsets(offsets)->bool:
	if not offsets is PackedVector2Array or (not offsets.is_empty() and offsets.size()!=rest.size()):return false
	for v in offsets:
		if not v.is_finite():return false
	pose_offsets=offsets.duplicate()
	if pose_offsets.is_empty():pose_offsets.resize(rest.size())
	pose_active=false
	for v in pose_offsets:
		if not v.is_zero_approx():pose_active=true
	dirty=true
	return true

func sculpt_delta(point:Vector2)->Vector2:
	if not pose_active or rings.is_empty() or not valid:return Vector2.ZERO
	var f=locate(point,rest)
	if f.is_empty():return Vector2.ZERO
	return (pose_offsets[f[0]]*f[3]+pose_offsets[f[1]]*f[4]+pose_offsets[f[2]]*f[5])*safety

static func rest_frame(bone:Bone2D,figure:Node2D)->Transform2D:
	var n:Node=bone
	var xf:=Transform2D.IDENTITY
	while n!=null and n!=figure:
		xf=(n.rest if n is Bone2D else n.transform)*xf
		n=n.get_parent()
	return xf

func configure(data:Dictionary):
	if data.has("vertices"):
		bounds=data.bounds
		cells=data.cells
		rest=data.vertices
		posed=rest.duplicate()
		triangles=data.faces
		rings=data.rings
	else:setup(data.bounds,data.cells)
	var fingerprint=HashingContext.new()
	fingerprint.start(HashingContext.HASH_SHA256)
	fingerprint.update(var_to_bytes([rest,triangles,rings]))
	topology_signature=fingerprint.finish().hex_encode()
	set_pose_offsets(PackedVector2Array())
	if not rings.is_empty():set_pose_offsets(data.get("pose_offsets",PackedVector2Array()))
	key_track=null
	if data.has("pose_keys") and not rings.is_empty():
		key_track=PoseTrack.new(data.pose_keys,topology_signature,pose_offsets)
	adjacent.clear()
	edges.clear()
	cache.clear()
	for i in rest.size():adjacent.append([])
	for i in range(0,triangles.size(),3):
		for j in 3:
			var a=triangles[i+j]
			var b=triangles[i+(j+1)%3]
			if b in adjacent[a]:continue
			adjacent[a].append(b)
			adjacent[b].append(a)
			edges.append(Vector2i(a,b))
	index_rest()
	maps=data.maps
	# Text scenes sort dictionary keys. Keep the same accumulation order
	# and the same first bone for fold protection after a save/load.
	order=data.get("order",maps.keys())
	transforms.clear()
	sources.clear()
	dirty=true

func update(layer,force=false)->bool:
	var figure=layer.figure
	if not is_instance_valid(figure):return false
	var xf:Transform2D=layer.frame(layer)
	if absf(xf.determinant())<0.000001:return false
	var changed:bool=force or dirty or previous!=xf
	previous=xf
	# Validate against the same unique source scope as parameter tracks. A warm
	# cached Bone2D can become invalid without changing transform or being freed
	# (duplicate ID, renamed ID, or moved under a nested Figure).
	var key_changed:=false
	if key_track or not order.is_empty():
		var table=Param.source_map(figure)
		if key_track:key_changed=key_track.resolve(table)
		var resolved=[]
		for id in order:
			var candidate=table.get(str(id))
			resolved.append(candidate if candidate is Bone2D else null)
		if sources!=resolved:
			changed=true
			sources=resolved
			transforms.resize(sources.size())
	var was_missing=missing
	missing=false
	var inv=xf.affine_inverse()
	for j in sources.size():
		var b=sources[j]
		var current:=Transform2D.IDENTITY
		if not is_instance_valid(b):
			missing=true
		else:
			var base=rest_frame(b,figure)
			var pose:Transform2D=layer.frame(b)
			if not pose.is_equal_approx(base) and absf(base.determinant())>0.000001:
				current=inv*pose*base.affine_inverse()*xf
		if transforms[j]!=current:
			changed=true
			transforms[j]=current
	if not changed and not key_changed and missing==was_missing:return false
	dirty=false
	folded.clear()
	var channels=[]
	for id in order:channels.append(maps[id])
	var neutral=transforms.all(func(t):return t==Transform2D.IDENTITY)
	var keyed:=key_track!=null and not key_track.preview
	var offsets:PackedVector2Array=key_track.base if keyed else pose_offsets
	for i in rest.size():
		if neutral:
			posed[i]=rest[i]+offsets[i] if keyed or pose_active else rest[i]
			continue
		var point:=Vector2.ZERO
		for j in channels.size():
			point+=(transforms[j]*rest[i])*channels[j][i]
		posed[i]=point+offsets[i] if keyed or pose_active else point
	if keyed:key_track.apply(self,changed)
	for i in range(0,triangles.size(),3):
		var a=posed[triangles[i]]
		if (posed[triangles[i+1]]-a).cross(posed[triangles[i+2]]-a)<=0.000001:
			folded.append(i)
	valid=folded.is_empty()
	safety=1.0
	if not valid:
		var raw=posed.duplicate()
		var anchor:Transform2D=transforms[0] if not transforms.is_empty() else Transform2D.IDENTITY
		while safety>0.001:
			safety*=0.8
			for i in posed.size():posed[i]=(anchor*rest[i]).lerp(raw[i],safety)
			var ok=true
			for i in range(0,triangles.size(),3):
				var a=posed[triangles[i]]
				if (posed[triangles[i+1]]-a).cross(posed[triangles[i+2]]-a)<=0.000001:
					ok=false
					break
			if ok:
				valid=true
				break
	return true

# Split every segment exactly at crossed grid edges, including each diagonal.
func deform(path:PackedVector2Array,indices=null)->PackedVector2Array:
	if not valid or (not pose_active and transforms.all(func(t):return t==Transform2D.IDENTITY)):return path
	if not rings.is_empty():return warp(path,indices)
	var out:=PackedVector2Array()
	var step:=Vector2(cells)/bounds.size
	for i in path.size()-1:
		var a=(path[i]-bounds.position)*step
		var b=(path[i+1]-bounds.position)*step
		var cuts:Array[float]=[0.0]
		for k in 3:
			var x:float=a[k] if k<2 else a.x+a.y
			var y:float=b[k] if k<2 else b.x+b.y
			var maximum:int=cells[k] if k<2 else cells.x+cells.y
			for edge in range(maxi(0,floori(minf(x,y))+1),mini(maximum+1,ceili(maxf(x,y)))):
				cuts.append((edge-x)/(y-x))
		cuts.sort()
		var last:=-1.0
		for t in cuts:
			if t-last>0.00001:
				out.append(map(path[i].lerp(path[i+1],t)))
				if indices!=null:indices.append(i+t)
				last=t
	if path.size():
		out.append(map(path[-1]))
		if indices!=null:indices.append(path.size()-1)
	return out

func sampled(channel:PackedFloat32Array,p:Vector2)->float:
	if not rings.is_empty():
		var f=locate(p,rest)
		return channel[f[0]]*f[3]+channel[f[1]]*f[4]+channel[f[2]]*f[5]
	var f=((p-bounds.position)/bounds.size*Vector2(cells)).clamp(Vector2.ZERO,Vector2(cells))
	var ij=Vector2i(f).min(cells-Vector2i.ONE)
	var u=f-Vector2(ij)
	var i=ij.x+ij.y*(cells.x+1)
	var j=i+cells.x+1
	if u.x+u.y<=1.0:return channel[i]*(1-u.x-u.y)+channel[i+1]*u.x+channel[j]*u.y
	return channel[j+1]*(u.x+u.y-1)+channel[i+1]*(1-u.y)+channel[j]*(1-u.x)

func locate(p:Vector2,points:PackedVector2Array,nearest=true):
	var candidates=face_rows[row(p.y)] if not face_rows.is_empty() and is_same(points,rest) else range(0,triangles.size(),3)
	for i in candidates:
		var a=triangles[i]
		var b=triangles[i+1]
		var c=triangles[i+2]
		var x=points[b]-points[a]
		var y=points[c]-points[a]
		var z=p-points[a]
		var det=x.cross(y)
		if det<=0.000001:continue
		var u=z.cross(y)/det
		var v=x.cross(z)/det
		if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
			return [a,b,c,1.0-u-v,u,v]
	if not nearest:return []
	var best=INF
	var result=[]
	for ring in rings:
		for i in ring.size():
			var a=ring[i-1]
			var b=ring[i]
			var q=Geometry2D.get_closest_point_to_segment(p,points[a],points[b])
			if q.distance_squared_to(p)<best:
				best=q.distance_squared_to(p)
				var t=q.distance_to(points[a])/maxf(0.000001,points[a].distance_to(points[b]))
				result=[a,b,b,1.0-t,t,0.0]
	return result

func project(p,f):
	return p+(posed[f[0]]-rest[f[0]])*f[3]+(posed[f[1]]-rest[f[1]])*f[4]+(posed[f[2]]-rest[f[2]])*f[5]

func map(p:Vector2)->Vector2:
	if rings.is_empty():return super.map(p)
	return project(p,locate(p,rest))

func warp(path,indices=null):
	if not cache.has(path):
		if cache.size()>=256:cache.clear()
		var bindings=[]
		for i in path.size()-1:
			var a=path[i]
			var b=path[i+1]
			var axis=b-a
			if axis.length_squared()<0.0000001:continue
			var cuts=[0.0]
			var line=row(a.y)
			var candidates=edge_rows[line] if not edge_rows.is_empty() and line==row(b.y) else edges
			for e in candidates:
				var q=Geometry2D.segment_intersects_segment(a,b,rest[e.x],rest[e.y])
				if q!=null:
					var t=axis.dot(q-a)/axis.length_squared()
					if t>0.00001 and t<0.99999:cuts.append(t)
			cuts.sort()
			var last=-1.0
			for t in cuts:
				if t-last<0.00001:continue
				var p=a.lerp(b,t)
				bindings.append([p,locate(p,rest),i+t])
				last=t
		if path.size():bindings.append([path[-1],locate(path[-1],rest),path.size()-1])
		cache[path]=bindings
	var out=PackedVector2Array()
	for f in cache[path]:
		out.append(project(f[0],f[1]))
		if indices!=null:indices.append(f[2])
	return out
