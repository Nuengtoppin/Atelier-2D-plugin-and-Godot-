@tool
extends RefCounted

# A Coons patch with four cubic boundaries. Slots 0,3,6,9 are corner
# translations, each adjacent slot is a tangent delta relative to its corner.
# Zero offsets reproduce the base field exactly at any field resolution.
const KEY="bezier_v1"
const NET="bezier_net_v1"

static func offsets(g:Dictionary)->PackedVector2Array:
	if g.has(KEY):return g[KEY].duplicate()
	var out:=PackedVector2Array()
	out.resize(12)
	return out

static func valid(g:Dictionary)->bool:
	if g.has(NET):
		if not g.has(KEY) or not g[NET] is PackedVector2Array or g[NET].size() not in [33,64]:return false
		for v in g[NET]:
			if not v.is_finite():return false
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

# Each lattice edge owns two relative tangents. Adjacent patches read
# the same edge in the same direction. Rows precede columns.
static func net_size(n:int)->int:
	return (n+1)*(n+1)+4*n*(n+1)

static func divisions(g:Dictionary)->int:
	if not g.has(NET) or not g[NET] is PackedVector2Array:return 1
	return 2 if g[NET].size()==33 else 3

static func edge_index(n:int,line:int,segment:int,vertical:bool)->int:
	return (n+1)*(n+1)+2*((n*(n+1) if vertical else 0)+line*n+segment)

static func owners(n:int)->PackedInt32Array:
	var result:=PackedInt32Array()
	for i in (n+1)*(n+1):result.append(i)
	for vertical in [false,true]:
		for line in n+1:
			for seg in n:
				var a:int=line+seg*(n+1) if vertical else seg+line*(n+1)
				result.append(a)
				result.append(a+(n+1 if vertical else 1))
	return result

static func net_controls(g:Dictionary,n:int)->PackedVector2Array:
	var d:PackedVector2Array=g.get(NET,PackedVector2Array()).duplicate()
	d.resize(net_size(n))
	var box:Rect2=g.box
	for i in (n+1)*(n+1):
		d[i]+=box.position+box.size*(Vector2(i%(n+1),i/(n+1))*64.0/n).round()/64.0
	var parent:=owners(n)
	for k in range((n+1)*(n+1),d.size(),2):
		var span:=box.size*(Vector2.RIGHT if parent[k+1]==parent[k]+1 else Vector2.DOWN)/(3*n)
		d[k]+=d[parent[k]]+span
		d[k+1]+=d[parent[k+1]]-span
	return d

static func add_net(delta:PackedVector2Array,d:PackedVector2Array,count:int,n:int):
	for row in n:
		var y0:=roundi(float(row)*count/n)
		var y1:=roundi(float(row+1)*count/n)
		for col in n:
			var x0:=roundi(float(col)*count/n)
			var x1:=roundi(float(col+1)*count/n)
			var i:int=row*(n+1)+col
			var a:=d[i]
			var b:=d[i+1]
			var c:=d[i+n+1]
			var f:=d[i+n+2]
			var t:=edge_index(n,row,col,false)
			var h:=edge_index(n,row+1,col,false)
			var l:=edge_index(n,col,row,true)
			var r:=edge_index(n,col+1,row,true)
			var top:=PackedVector2Array()
			var bottom:=PackedVector2Array()
			for x in range(x0,x1+1):
				var u:=float(x-x0)/(x1-x0)
				top.append(a.bezier_interpolate(a+d[t],b+d[t+1],b,u))
				bottom.append(c.bezier_interpolate(c+d[h],f+d[h+1],f,u))
			for y in range(y0,y1+int(row==n-1)):
				var v:=float(y-y0)/(y1-y0)
				var left:=a.bezier_interpolate(a+d[l],c+d[l+1],c,v)-a.lerp(c,v)
				var right:=b.bezier_interpolate(b+d[r],f+d[r+1],f,v)-b.lerp(f,v)
				for x in range(x0,x1+int(col==n-1)):
					var u:=float(x-x0)/(x1-x0)
					delta[y*(count+1)+x]+=top[x-x0].lerp(bottom[x-x0],v)+left.lerp(right,u)
