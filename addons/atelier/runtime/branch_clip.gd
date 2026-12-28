@tool
extends RefCounted

# Subtract the *local* stem silhouette from the branch stroke. Each triangle
# carries its own interpolated author colour and alpha. Only a branch rule
# that explicitly requests a clean contact uses this; legacy forks are intact.
const EPS=0.000001
const MAX_TESTS=24000

static func bounds(points:Array) -> Rect2:
	var box=Rect2(points[0],Vector2.ZERO)
	for i in range(1,points.size()):box=box.expand(points[i])
	return box

static func split(poly:Array,a:Vector2,b:Vector2,sign_side:float) -> Array:
	var inside=[]
	var outside=[]
	var edge=b-a
	for i in poly.size():
		var v=poly[i]
		var w=poly[(i+1)%poly.size()]
		var x=sign_side*edge.cross(v.p-a)
		var y=sign_side*edge.cross(w.p-a)
		if x>=-EPS:inside.append(v)
		else:outside.append(v)
		if (x>=-EPS)!=(y>=-EPS):
			var t=clampf(x/(x-y),0.0,1.0)
			var cut={"p":v.p.lerp(w.p,t),"color":v.color.lerp(w.color,t)}
			inside.append(cut)
			outside.append(cut)
	return [inside,outside]

static func subtract(poly:Array,tri:Array) -> Array:
	var orient=signf((tri[1]-tri[0]).cross(tri[2]-tri[0]))
	if orient==0:return [poly]
	var remain=poly
	var pieces=[]
	for i in 3:
		if remain.size()<3:break
		var parts=split(remain,tri[i],tri[(i+1)%3],orient)
		if parts[1].size()>=3:pieces.append(parts[1])
		remain=parts[0]
	return pieces

static func vertex(out:Dictionary,lookup:Dictionary,v:Dictionary) -> int:
	# Keep shared edges shared. Attribute quantization here is below one
	# screen pixel even at the editor's highest supported scale.
	var key=[v.p.snapped(Vector2(0.00001,0.00001)),v.color]
	if lookup.has(key):return lookup[key]
	var i=out.points.size()
	out.points.append(v.p)
	out.colors.append(v.color)
	lookup[key]=i
	return i

static func clip(ink:Dictionary,stem:Dictionary,xf:Transform2D,contact:Vector2,radius:float,away:=Vector2.ZERO) -> Dictionary:
	if ink.is_empty() or stem.is_empty():return ink
	var masks=[]
	var region=Rect2(contact-Vector2.ONE*radius,Vector2.ONE*2.0*radius)
	for j in range(0,stem.indices.size(),3):
		var tri=[]
		for k in 3:tri.append(xf*stem.points[stem.indices[j+k]])
		var box=bounds(tri)
		if box.intersects(region,true):masks.append({"tri":tri,"box":box})
	# A broad or square limb cap may extend beyond the opposite stem edge.
	# In a non-tangential contact, reject the cap's opposite half locally.
	# Retain deliberate crossings outside this local contact rectangle.
	if not away.is_zero_approx():
		var normal=away.normalized()
		var tangent=normal.orthogonal()
		var a=contact+tangent*radius
		var b=contact-tangent*radius
		var c=b-normal*radius
		var d=a-normal*radius
		for tri in [[a,b,c],[a,c,d]]:
			masks.append({"tri":tri,"box":bounds(tri)})
	if masks.is_empty():return ink
	if masks.size()*ink.indices.size()/3>MAX_TESTS:return {}
	var out={"points":PackedVector2Array(),"colors":PackedColorArray(),"indices":PackedInt32Array(),"profile":true}
	var lookup={}
	for i in range(0,ink.indices.size(),3):
		var original=[]
		var tri=[]
		for j in 3:
			var idx=ink.indices[i+j]
			tri.append(ink.points[idx])
			original.append({"p":ink.points[idx],"color":ink.colors[idx]})
		var box=bounds(tri)
		var pieces=[original]
		# Away from the contact, don't mask deliberate crossings or other ink.
		if box.intersects(region,true):
			for mask in masks:
				if not box.intersects(mask.box,true):continue
				var next=[]
				for poly in pieces:next.append_array(subtract(poly,mask.tri))
				pieces=next
				if pieces.is_empty():break
				if pieces.size()>256:return {}
		for poly in pieces:
			var first=vertex(out,lookup,poly[0])
			for j in range(1,poly.size()-1):
				var u=vertex(out,lookup,poly[j])
				var v=vertex(out,lookup,poly[j+1])
				var area=(out.points[u]-out.points[first]).cross(out.points[v]-out.points[first])
				if absf(area)>EPS:out.indices.append_array([first,u,v] if area<0 else [first,v,u])
	return out
