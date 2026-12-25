@tool
extends RefCounted

# Offsets live in folder space. A local knot can be inserted without changing the map.
static func grid(rect:Rect2,n:=3)->Dictionary:
	var u:=PackedFloat32Array()
	for i in n: u.append(float(i)/(n-1))
	var d:=PackedVector2Array()
	d.resize(n*n)
	return {"box":rect,"x":u,"y":u.duplicate(),"delta":d}

static func cell(axis:PackedFloat32Array,v:float)->int:
	return clampi(axis.bsearch(v)-1,0,axis.size()-2)

static func rest(g:Dictionary,i:int)->Vector2:
	return g.box.position+g.box.size*Vector2(g.x[i%g.x.size()],g.y[i/g.x.size()])

static func sample(g:Dictionary,p:Vector2)->Vector2:
	var uv:Vector2=(p-g.box.position)/g.box.size
	var c:=cell(g.x,uv.x)
	var r:=cell(g.y,uv.y)
	var x:=clampf(inverse_lerp(g.x[c],g.x[c+1],uv.x),0,1)
	var y:=clampf(inverse_lerp(g.y[r],g.y[r+1],uv.y),0,1)
	var i:int=r*g.x.size()+c
	var j:int=i+g.x.size()
	return g.delta[i].lerp(g.delta[i+1],x).lerp(g.delta[j].lerp(g.delta[j+1],x),y)

static func resample(g:Dictionary,x:PackedFloat32Array,y:PackedFloat32Array)->Dictionary:
	var next={"box":g.box,"x":x,"y":y,"delta":PackedVector2Array()}
	for i in x.size()*y.size(): next.delta.append(sample(g,rest(next,i)))
	return next

static func density(g:Dictionary,n:int)->Dictionary:
	var a=grid(g.box,n)
	return resample(g,a.x,a.y)

static func insert(g:Dictionary,p:Vector2,vertical:bool)->Dictionary:
	var next=g.duplicate(true)
	var axis="x" if vertical else "y"
	var v:Vector2=(p-g.box.position)/g.box.size
	var t:=v.x if vertical else v.y
	if next[axis].size()>=9 or t<=0 or t>=1: return g
	for q in next[axis]:
		if absf(q-t)<0.04:return g
	next[axis].insert(next[axis].bsearch(t),t)
	return resample(g,next.x,next.y)

# Positive Jacobian at all four corners is sufficient inside a bilinear cell.
static func failure(g:Dictionary)->int:
	var pos:=PackedVector2Array()
	var n:int=g.x.size()
	var h:int=g.y.size()
	for i in n*h: pos.append(rest(g,i)+g.delta[i])
	for r in h-1:
		for c in n-1:
			var a:int=r*n+c
			var ids=[a,a+1,a+n+1,a+n]
			for k in 4:
				var p=pos[ids[k]]
				if (pos[ids[(k+1)%4]]-p).cross(pos[ids[k-1]]-p)<1.0: return a
	var rim=[]
	for i in n: rim.append(i)
	for r in range(1,h): rim.append(r*n+n-1)
	for c in range(n-2,-1,-1): rim.append((h-1)*n+c)
	for r in range(h-2,0,-1): rim.append(r*n)
	for i in rim.size():
		for j in range(i+2,rim.size()):
			if i==0 and j==rim.size()-1: continue
			if Geometry2D.segment_intersects_segment(pos[rim[i-1]],pos[rim[i]],pos[rim[j-1]],pos[rim[j]])!=null:return rim[i]
	return -1

