@tool
extends RefCounted

const XY=preload("xy_mesh.gd")

const DEFAULT_AXES=[-100.0,100.0,-100.0,100.0]

# All XY tracks in one clip listen to the same pair of inputs.
static func bounds(clip):
	var axes=clip.get("axes",[])
	if axes is Array and XY.valid_axes(axes):return axes
	# Older scenes allowed numeric keys outside the original +/-100 pad.
	var result=DEFAULT_AXES.duplicate()
	for t in clip.get("tracks",{}).values():
		if t.source!="xy":continue
		for p in t.samples:
			result[0]=minf(result[0],p.x)
			result[1]=maxf(result[1],p.x)
			result[2]=minf(result[2],p.y)
			result[3]=maxf(result[3],p.y)
	return result

static func clamp_point(axes,p):
	return p.clamp(Vector2(axes[0],axes[2]),Vector2(axes[1],axes[3]))

static func to_units(f,q):
	return Vector2(XY.axis_value(f,q,0),XY.axis_value(f,q,1))

static func position(f,p):
	var q=XY.normalize(f,p.x,p.y)
	f.at=[q.x,q.y]

# Faces in the scene reference coordinates, never Dictionary iteration order.
static func mesh(track,axes=DEFAULT_AXES):
	var points=track.samples.keys()
	var f={"points":[],"faces":[],"manual":[],"axes":axes,"poses":[], "at":[0.0,0.0]}
	for p in points:
		var q=XY.normalize(f,p.x,p.y)
		f.points.append([q.x,q.y])
		f.poses.append(track.samples[p])
	for pair in track.get("links",[]):
		var a=points.find(pair[0])
		var b=points.find(pair[1])
		if a>=0 and b>=0:f.manual.append([mini(a,b),maxi(a,b)])
	if track.has("triangles"):
		for tri in track.triangles:
			var face=[points.find(tri[0]),points.find(tri[1]),points.find(tri[2])]
			if not face.has(-1):f.faces.append(face)
	else:XY.rebuild(f)
	return f

static func store_mesh(track,f,points):
	track.triangles=[]
	track.links=[]
	for tri in f.faces:track.triangles.append([points[tri[0]],points[tri[1]],points[tri[2]]])
	for pair in f.manual:track.links.append([points[pair[0]],points[pair[1]]])

static func put(track,p,v,axes=DEFAULT_AXES):
	if track.samples.has(p):
		track.samples[p]=v
		return
	var f=mesh(track,axes)
	XY.insert(f,XY.normalize(f,p.x,p.y))
	track.samples[p]=v
	store_mesh(track,f,track.samples.keys())

static func erase(track,p,axes=DEFAULT_AXES):
	var f=mesh(track,axes)
	XY.remove(f,track.samples.keys().find(p))
	track.samples.erase(p)
	store_mesh(track,f,track.samples.keys())

static func grid(track,v,axes=DEFAULT_AXES):
	var f={"diagonals":[true,false,false,true]}
	XY.initial_grid(f)
	var points=[]
	f.axes=axes
	for i in 9:
		var q=XY.point(f,i)
		var p=to_units(f,q)
		# Use the actual zero when it is internal, never duplicate an edge.
		if q.x==0 and axes[0]<0 and axes[1]>0:p.x=0
		if q.y==0 and axes[2]<0 and axes[3]>0:p.y=0
		points.append(p)
	if track.samples.is_empty():
		for p in points:track.samples[p]=float(v)
		store_mesh(track,f,points)
	else:
		var old=mesh(track,axes)
		for p in points:
			if track.samples.has(p):continue
			position(old,p)
			var w=XY.weights(old)
			var sample=0.0
			for i in w:sample+=w[i]*old.poses[i]
			put(track,p,sample,axes)

