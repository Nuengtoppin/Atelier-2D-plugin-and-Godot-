@tool
extends RefCounted

# A Coons patch with four cubic boundaries. Slots 0,3,6,9 are corner
# translations, each adjacent slot is a tangent delta relative to its corner.
# Zero offsets reproduce the base field exactly at any field resolution.
const KEY="bezier_v1"

static func offsets(g:Dictionary)->PackedVector2Array:
	if g.has(KEY):return g[KEY].duplicate()
	var out:=PackedVector2Array()
	out.resize(12)
	return out

static func valid(g:Dictionary)->bool:
	if not g.has(KEY):return true
	var d=g[KEY]
	if not g.get("smooth",false) or g.get("pins",[]) or not d is PackedVector2Array or d.size()!=12:return false
	for v in d:
		if not v.is_finite():return false
	return true

static func controls(g:Dictionary)->PackedVector2Array:
	var d:=offsets(g)
	var raw:=d.duplicate()
	var box:Rect2=g.box
	var corners:=[box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]
	for j in 4:
		var i:=j*3
		var a:Vector2=corners[j]
		var b:Vector2=corners[(j+1)%4]
		d[i+1]+=a.lerp(b,1.0/3.0)+d[i]
		d[i+2]+=a.lerp(b,2.0/3.0)+raw[(i+3)%12]
		d[i]+=a
	return d

static func add_patch(delta:PackedVector2Array,d:PackedVector2Array,count:int):
	var top:=PackedVector2Array()
	var bottom:=PackedVector2Array()
	for x in count+1:
		var u:=float(x)/count
		top.append(d[0].bezier_interpolate(d[0]+d[1],d[3]+d[2],d[3],u))
		bottom.append(d[9].bezier_interpolate(d[9]+d[8],d[6]+d[7],d[6],u))
	for y in count+1:
		var v:=float(y)/count
		var left:=d[0].bezier_interpolate(d[0]+d[11],d[9]+d[10],d[9],v)-d[0].lerp(d[9],v)
		var right:=d[3].bezier_interpolate(d[3]+d[4],d[6]+d[5],d[6],v)-d[3].lerp(d[6],v)
		for x in count+1:
			delta[y*(count+1)+x]+=top[x].lerp(bottom[x],v)+left.lerp(right,float(x)/count)
