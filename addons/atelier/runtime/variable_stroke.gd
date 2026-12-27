@tool
extends RefCounted

# Width percentage attached to the same material anchors as seams/keys.
# One strip per continuous visible run avoids alpha overdraw at joins.
static func width(s,t):
	var base=Profile.legacy_width(s,t)
	if s.line_style.get("profile",[]).is_empty() and not s.line_style.has("preset"):return base
	var level=Profile.sample(Profile.prepare(s),t)
	return base*(level.x+level.y)*0.5

const ProfileMesh=preload("profile_mesh.gd")
static func custom(s,run_style:Dictionary) -> bool:
	if not s.line_style.is_empty():return true
	# Ordinary open multi-node ink needs the same controlled join as styled
	# ink; delegating its solid body to CanvasItem.draw_polyline creates an
	# unrelated native miter cutoff. Keep two-point and closed legacy paths
	# on their established fast path.
	if not s.closed and s.curve and s.curve.point_count>=3 and s.point_ids.size()==s.curve.point_count:return true
	for side in ["start","end"]:
		var cap=run_style.get(side,{})
		if cap.get("cap","butt")!="butt" or cap.get("alpha",false) or cap.has("tip"):return true
	return false

static func mesh(s,path,marks,run_style:Dictionary={}):
	if custom(s,run_style):
		return ProfileMesh.new().build(s,path,marks,run_style)
	if path.size()<2 or path.size()!=marks.size() or s.point_ids.is_empty() or s.point_ids.size()!=s.curve.point_count:return {}
	var clean=PackedVector2Array([path[0]])
	var coords=[marks[0]]
	for i in range(1,path.size()):
		if clean[-1].distance_squared_to(path[i])<=0.00000001:continue
		clean.append(path[i])
		coords.append(marks[i])
	if clean.size()<2:return {}
	var left=PackedVector2Array()
	var right=PackedVector2Array()
	for i in clean.size():
		var a=(clean[i]-clean[maxi(i-1,0)]).normalized().orthogonal()
		var b=(clean[mini(i+1,clean.size()-1)]-clean[i]).normalized().orthogonal()
		if i==0:a=b
		if i==clean.size()-1:b=a
		var room=minf(clean[i].distance_to(clean[maxi(i-1,0)]),clean[i].distance_to(clean[mini(i+1,clean.size()-1)]))
		preload("screen_renderer.gd").append_join(left,right,clean[i],a,b,width(s,coords[i])*0.5,room)
	var verts=PackedVector2Array()
	var indices=PackedInt32Array()
	var colors=PackedColorArray()
	for i in left.size():
		verts.append(left[i])
		verts.append(right[i])
		colors.append(s.stroke)
		colors.append(s.stroke)
	for i in left.size()-1:
		var k=i*2
		for tri in [[k,k+1,k+2],[k+1,k+3,k+2]]:
			# A bevel shares the inner vertex, including its boundary index.
			for j in 3:
				var idx=tri[j]
				if idx>=2 and verts[idx]==verts[idx-2]:tri[j]=idx-2
			if absf((verts[tri[1]]-verts[tri[0]]).cross(verts[tri[2]]-verts[tri[0]]))>0.0000001:indices.append_array(tri)
	return {"points":verts,"colors":colors,"indices":indices}

const Profile=preload("ink_profile.gd")

static func fillet(s,path,marks):
	return Profile.fillet(s,path,marks)

static func representation(s,path,marks,run_style:Dictionary={}):
	if custom(s,run_style):
		var styled=mesh(s,path,marks,run_style)
		if styled.is_empty():return {"kind":"none"}
		return {"kind":"mesh","ink":styled}
	if s.closed or s.width_profile.is_empty() or marks==null or marks.size()!=path.size() or not s.curve or s.point_ids.size()!=s.curve.point_count:
		return {"kind":"line"}
	var ink=mesh(s,path,marks)
	if not ink.is_empty() and ink.indices.size()>=3:return {"kind":"mesh","ink":ink}
	for t in marks:
		if width(s,t)>=0.00001:return {"kind":"line"}
	return {"kind":"none"}

# Offset the posed centerline in world units. Return to material coordinates
# for gradient UVs, the native renderer, Edit, picking and transparent export.
static func scene_width(s,path,marks,world:Transform2D,run_style:Dictionary={}):
	world.origin=Vector2.ZERO
	if absf(world.determinant())<0.00000001:return {"kind":"none"}
	var points=world*path
	if world.determinant()<0 and custom(s,run_style):
		run_style=run_style.duplicate()
		run_style.reflected=true
	var result=representation(s,points,marks,run_style)
	if result.kind=="none":return result
	if result.kind=="line":
		var sides=preload("screen_renderer.gd").affine_stroke_sides(points,s.width)
		if sides.is_empty():return {"kind":"none"}
		var inv=world.affine_inverse()
		sides.left=inv*sides.left
		sides.right=inv*sides.right
		var ink=preload("screen_renderer.gd").strip_mesh(sides)
		var colors=PackedColorArray()
		colors.resize(ink.points.size())
		colors.fill(s.stroke)
		ink.colors=colors
		return {"kind":"mesh","ink":ink,"sides":sides,"orientation":signf(world.determinant())}
	result.ink.points=world.affine_inverse()*result.ink.points
	return result

static func draw(sink,s,path,marks):
	var r=representation(s,path,marks)
	if r.kind=="mesh":
		sink.shade_triangles(r.ink.indices,r.ink.points,r.ink.colors)
	return r.kind!="line"

# Boundary edges only, grouped into polylines. No tessellation or solver
# re-run in overlay paint; zero-area and internal strip triangles stay absent.
static func editor_ink(ink):
	if ink.has("outlines"):
		return {"points":ink.points,"indices":ink.indices,"outlines":ink.outlines}
	var counts={}
	for i in range(0,ink.indices.size(),3):
		for j in 3:
			var a=ink.indices[i+j]
			var b=ink.indices[i+(j+1)%3]
			var edge=Vector2i(mini(a,b),maxi(a,b))
			counts[edge]=counts.get(edge,0)+1
	var unused={}
	var adj={}
	for edge in counts:
		if counts[edge]!=1:continue
		unused[edge]=true
		if not adj.has(edge.x):adj[edge.x]=[]
		if not adj.has(edge.y):adj[edge.y]=[]
		adj[edge.x].append(edge.y)
		adj[edge.y].append(edge.x)
	var outlines=[]
	var starts=unused.keys()
	for edge in starts:
		if not unused.has(edge):continue
		var path=PackedInt32Array([edge.x,edge.y])
		unused.erase(edge)
		var cur=edge.y
		for _step in starts.size():
			var found=false
			for next in adj.get(cur,[]):
				var e=Vector2i(mini(cur,next),maxi(cur,next))
				if not unused.has(e):continue
				unused.erase(e)
				path.append(next)
				cur=next
				found=true
				break
			if not found or cur==path[0]:break
		outlines.append(path)
	return {"points":ink.points,"indices":ink.indices,"outlines":outlines}
