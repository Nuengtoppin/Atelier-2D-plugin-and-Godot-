@tool
extends RefCounted

## Recover only exposed edges of a SvgFill winding union. Its input contours
## are individual stroke triangles. Drawing fringes on those triangles would
## darken translucent joins. Each output slab appends four vertices in the
## order top left, top right, bottom right, bottom left. Adjacent slabs can
## split a horizontal edge in different places, so sweep those edges by row.
const EPS=0.0001

static func edge(edges,first,last):
	if first==last:return
	if edges.has(last) and edges[last].erase(first):
		if edges[last].is_empty():edges.erase(last)
		return
	if not edges.has(first):edges[first]={}
	edges[first][last]=true

static func extract(mesh:Dictionary) -> Array:
	if mesh.has("union_outlines"):return mesh.union_outlines
	if mesh.is_empty() or mesh.indices.size()%6!=0:return []
	var points:PackedVector2Array=mesh.points
	var ids={}
	var rows={}
	var edges={}
	var start=points.size()-4*roundi(mesh.indices.size()/6.0)
	for i in range(start,points.size(),4):
		var face=[]
		for j in 4:
			var p=points[i+j].snapped(Vector2(EPS,EPS))
			if not ids.has(p):ids[p]=i+j
			face.append(ids[p])
			if not rows.has(p.y):rows[p.y]={}
			var events=rows[p.y]
			events[p.x]=events.get(p.x,0)+(1 if j in [0,2] else -1)
		edge(edges,face[1],face[2])
		edge(edges,face[3],face[0])
	for y in rows:
		var events=rows[y]
		var xs=events.keys()
		xs.sort()
		var count=0
		var prev=0
		for x in xs:
			var next=ids[Vector2(x,y)]
			if count>0:edge(edges,prev,next)
			elif count<0:edge(edges,next,prev)
			count+=events[x]
			prev=next
	var result=[]
	for first in edges.keys():
		while edges.has(first):
			var ring=PackedInt32Array([first])
			var index=first
			while edges.has(index):
				var outgoing=edges[index]
				var next=outgoing.keys()[0]
				outgoing.erase(next)
				if outgoing.is_empty():edges.erase(index)
				ring.append(next)
				if next==first:break
				index=next
			if ring.size()>=4 and ring[-1]==first:result.append(ring)
	return result
