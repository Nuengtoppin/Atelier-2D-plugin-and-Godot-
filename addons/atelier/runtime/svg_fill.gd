@tool
extends RefCounted
## Tessellate all contours together. Each horizontal slab is divided again
## at edge crossings so the active edge order stays constant within a slab.
## A single triangle list avoids double blending where contours overlap.
const MAX_EDGES=16384
const MAX_VERTICES=131072
const MAX_ACTIVE=512

class Edge:
	var a:Vector2
	var b:Vector2
	var winding:int
	var slope:float
	var x:float
	func _init(p:Vector2,q:Vector2):
		winding=1 if p.y<q.y else -1
		a=p if winding==1 else q
		b=q if winding==1 else p
		slope=(b.x-a.x)/(b.y-a.y)
	func at(y:float)->float:
		return a.x+(y-a.y)*slope

# Some callers have a lower budget for per-vertex shading. Stop when
# exceeding their limit is certain, without returning partial geometry.
static func tessellate(paths:Array,even_odd:bool,vertex_limit:int=-1)->Dictionary:
	var edges:Array[Edge]=[]
	var levels={}
	var points=PackedVector2Array()
	var outlines=[]
	for path in paths:
		if path.size()<3:continue
		if points.size()+path.size()>MAX_EDGES:return {}
		if vertex_limit>=0 and points.size()+path.size()>vertex_limit:return {}
		var outline=PackedInt32Array()
		for i in path.size():
			var p:Vector2=path[i-1]
			var q:Vector2=path[i]
			if not p.is_finite() or not q.is_finite():return {}
			outline.append(points.size())
			points.append(q)
			if p.y==q.y:continue
			var edge=Edge.new(p,q)
			edges.append(edge)
			levels[p.y]=true
			levels[q.y]=true
		outline.append(outline[0])
		outlines.append(outline)
	var ys=levels.keys()
	ys.sort()
	edges.sort_custom(func(a,b):return a.a.y<b.a.y)
	var next=0
	var active:Array[Edge]=[]
	var indices=PackedInt32Array()
	var budget=2000000
	for i in range(1,ys.size()):
		var low:float=ys[i-1]
		var high:float=ys[i]
		for j in range(active.size()-1,-1,-1):
			if active[j].b.y<=low:active.remove_at(j)
		while next<edges.size() and edges[next].a.y<=low:
			active.append(edges[next])
			next+=1
		if active.size()>MAX_ACTIVE:return {}
		var cuts=[low,high]
		budget-=active.size()*active.size()
		if budget<0:return {}
		# Each edge has one fixed x at this slab's lower boundary.
		for edge in active:edge.x=edge.at(low)
		for j in active.size():
			var left:=active[j]
			for k in j:
				var right:=active[k]
				if left.slope==right.slope:continue
				var crossing:=low+(right.x-left.x)/(left.slope-right.slope)
				if crossing>low and crossing<high:cuts.append(crossing)
		budget-=cuts.size()*active.size()
		if budget<0:return {}
		cuts.sort()
		for j in range(1,cuts.size()):
			var y0:float=cuts[j-1]
			var y1:float=cuts[j]
			if y1-y0<=0.0000001:continue
			for edge in active:edge.x=edge.at((y0+y1)*0.5)
			active.sort_custom(func(a,b):return a.x<b.x)
			var winding=0
			var start:Edge
			for edge in active:
				if winding==0:start=edge
				winding=(1-winding) if even_odd else winding+edge.winding
				if winding!=0 or start.x==edge.x:continue
				var n=points.size()
				if n>=MAX_VERTICES or (vertex_limit>=0 and n+4>vertex_limit):return {}
				points.append(Vector2(start.at(y0),y0))
				points.append(Vector2(edge.at(y0),y0))
				points.append(Vector2(edge.at(y1),y1))
				points.append(Vector2(start.at(y1),y1))
				indices.append_array([n,n+1,n+2,n,n+2,n+3])
	if indices.is_empty():return {}
	return {"points":points,"indices":indices,"outlines":outlines}
