@tool
extends RefCounted
## Bounded display-only adaptive subdivision. The control hull must be within
## a quarter viewport pixel of the chord. Never change stored point IDs.
const MAX_DEPTH=12
const PIXEL_ERROR=0.25
static func segment(a:Vector2,b:Vector2,c:Vector2,d:Vector2,xf:Transform2D)->PackedVector2Array:
	var out:=PackedVector2Array([a])
	_split(a,b,c,d,xf,0,out)
	return out
static func _split(a:Vector2,b:Vector2,c:Vector2,d:Vector2,xf:Transform2D,depth:int,out:PackedVector2Array):
	# Remove translation before flatness comparison, for numerical stability.
	var p:=xf.basis_xform(b-a)
	var q:=xf.basis_xform(c-a)
	var end:=xf.basis_xform(d-a)
	var e:=maxf(p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,Vector2.ZERO,end)),q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q,Vector2.ZERO,end)))
	if e<=PIXEL_ERROR*PIXEL_ERROR or depth>=MAX_DEPTH:
		out.append(d)
		return
	var ab:Vector2=(a+b)*0.5
	var bc:Vector2=(b+c)*0.5
	var cd:Vector2=(c+d)*0.5
	var abc:Vector2=(ab+bc)*0.5
	var bcd:Vector2=(bc+cd)*0.5
	var mid:Vector2=(abc+bcd)*0.5
	_split(a,ab,abc,mid,xf,depth+1,out)
	_split(mid,bcd,cd,d,xf,depth+1,out)
static func metric(xf:Transform2D)->Vector3:
	# A retained canvas draw command moves/rotates with its node. Only a
	# change to scale/shear alters the coverage width or the flatness bound.
	return Vector3(xf.x.length_squared(),xf.y.length_squared(),xf.x.dot(xf.y))
