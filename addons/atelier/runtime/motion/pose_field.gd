@tool
extends RefCounted

const XY=preload("xy_mesh.gd")

# Faces in the scene reference coordinates, never Dictionary iteration order.
static func mesh(track):
	var points=track.samples.keys()
	var f={"points":[],"faces":[],"manual":[],"axes":[-100.0,100.0,-100.0,100.0],"poses":[], "at":[0.0,0.0]}
	for p in points:
		f.points.append([p.x/100.0,p.y/100.0])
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

static func put(track,p,v):
	if track.samples.has(p):
		track.samples[p]=v
		return
	var f=mesh(track)
	XY.insert(f,p/100.0)
	track.samples[p]=v
	store_mesh(track,f,track.samples.keys())

static func erase(track,p):
	var f=mesh(track)
	XY.remove(f,track.samples.keys().find(p))
	track.samples.erase(p)
	store_mesh(track,f,track.samples.keys())

static func grid(track,v):
	var f={"diagonals":[true,false,false,true]}
	XY.initial_grid(f)
	var points=[]
	for i in 9:points.append(XY.point(f,i)*100)
	if track.samples.is_empty():
		for p in points:track.samples[p]=float(v)
		store_mesh(track,f,points)
	else:
		var old=mesh(track)
		for p in points:
			if track.samples.has(p):continue
			old.at=[p.x/100.0,p.y/100.0]
			var w=XY.weights(old)
			var sample=0.0
			for i in w:sample+=w[i]*old.poses[i]
			put(track,p,sample)

