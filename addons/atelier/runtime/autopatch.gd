@tool
extends RefCounted

const Stroke=preload("stroke.gd")
const HIDE=1
const KEEP=2

# Non-overlapping spans on source segments. The last brush stroke wins.
static func paint(spans,lo,hi,mode):
	if hi<=lo:return spans
	var next=[]
	for s in spans:
		if s.y<=lo or s.x>=hi:next.append(s)
		else:
			if s.x<lo:next.append(Vector3(s.x,lo,s.z))
			if s.y>hi:next.append(Vector3(hi,s.y,s.z))
	if mode:next.append(Vector3(lo,hi,mode))
	next.sort_custom(func(a,b):return a.x<b.x)
	var out=[]
	for s in next:
		if s.y-s.x<0.000001:continue
		if out.size() and out[-1].z==s.z and s.x-out[-1].y<0.000001:
			out[-1]=Vector3(out[-1].x,s.y,s.z)
		else:out.append(s)
	return out

static func mode_at(spans,x):
	for s in spans:
		if x>=s.x and x<s.y:return int(s.z)
	return 0

static func mask_path(owner,shape,target,name):
	var empty=PackedVector2Array()
	if not is_instance_valid(target) or target==owner or not target.has_method("contour") or not target.is_inside_tree() or not target.is_visible_in_tree() or target.figure!=owner.figure:return empty
	var xf=owner.global_transform*shape.matrix
	if absf(xf.determinant())<0.000001:return empty
	for s in target.document.get("shapes",[]):
		if s.svg_id!=name or not s.closed or s.fill.a<=0:continue
		if target.preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=target.preview_layer):continue
		target.refresh_values()
		var p=xf.affine_inverse()*target.global_transform*s.matrix*target.contour(s)
		if p.size()>1 and p[0]==p[-1]:p.resize(p.size()-1)
		if p.size()>=3 and not Geometry2D.triangulate_polygon(p).is_empty():return p
	return empty

# Keep continuous runs so the renderer preserves stroke joins.
class EdgeBins:
	# A one-axis broad phase over mask edges. Exact intersections and the
	# original boundary-distance tolerance are still evaluated on candidates.
	const N=32
	var axis=0
	var origin=0.0
	var scale=0.0
	var bins=[]
	var lows=PackedVector2Array()
	var highs=PackedVector2Array()
	func _init(mask):
		for k in N:bins.append([])
		if mask.is_empty():return
		var lo=mask[0]
		var hi=lo
		for p in mask:
			lo=lo.min(p)
			hi=hi.max(p)
		axis=0 if hi.x-lo.x>=hi.y-lo.y else 1
		origin=lo[axis]
		scale=float(N)/maxf(0.000001,hi[axis]-origin)
		lows.resize(mask.size())
		highs.resize(mask.size())
		for j in mask.size():
			lows[j]=mask[j-1].min(mask[j])
			highs[j]=mask[j-1].max(mask[j])
			for k in range(index(lows[j]),index(highs[j])+1):bins[k].append(j)
	func index(p):return clampi(floori((p[axis]-origin)*scale),0,N-1)
	func candidates(lo,hi):
		var a=index(lo)
		var b=index(hi)
		if a==b:return bins[a]
		var seen={}
		for k in range(a,b+1):
			for j in bins[k]:seen[j]=true
		return seen.keys()
	func overlaps(j,lo,hi):
		return not (lows[j].x>hi.x or highs[j].x<lo.x or lows[j].y>hi.y or highs[j].y<lo.y)
	func strictly_inside(p,mask):
		if not Geometry2D.is_point_in_polygon(p,mask):return false
		var lo=p-Vector2(0.001,0.001)
		var hi=p+Vector2(0.001,0.001)
		for j in candidates(lo,hi):
			if overlaps(j,lo,hi) and Geometry2D.get_closest_point_to_segment(p,mask[j-1],mask[j]).distance_squared_to(p)<0.000001:return false
		return true

static func cut(path,marks,spans,mask):
	var runs=[]
	var run_marks=[]
	var pieces=[]
	var line=PackedVector2Array()
	var line_marks=[]
	var removed=0.0
	var edges=EdgeBins.new(mask)
	for i in range(1,path.size()):
		var a=path[i-1]
		var b=path[i]
		var d=b-a
		if d.length_squared()<0.0000001:continue
		var u=marks[i-1]
		var v=marks[i]
		var cuts=[0.0,1.0]
		for span in spans:
			for x in [span.x,span.y]:
				if x>u and x<v:cuts.append((x-u)/(v-u))
		var lo=a.min(b)-Vector2(0.001,0.001)
		var hi=a.max(b)+Vector2(0.001,0.001)
		for j in edges.candidates(lo,hi):
			if not edges.overlaps(j,lo,hi):continue
			var hit=Geometry2D.segment_intersects_segment(a,b,mask[j-1],mask[j])
			if hit!=null:cuts.append(clampf((hit-a).dot(d)/d.length_squared(),0,1))
			elif Geometry2D.get_closest_point_to_segment(mask[j],a,b).distance_squared_to(mask[j])<0.000001:
				cuts.append(clampf((mask[j]-a).dot(d)/d.length_squared(),0,1))
		cuts.sort()
		for j in range(1,cuts.size()):
			var l=cuts[j-1]
			var r=cuts[j]
			if r-l<0.00000001:continue
			var mid=(l+r)*0.5
			var mode=mode_at(spans,lerpf(u,v,mid))
			var hide=mode==HIDE and mask.size()>=3 and edges.strictly_inside(a.lerp(b,mid),mask)
			var p=a.lerp(b,l)
			var q=a.lerp(b,r)
			pieces.append([p,q,mode,hide])
			if hide:
				removed+=p.distance_to(q)
				if line.size()>1:
					runs.append(line)
					run_marks.append(line_marks)
				line=PackedVector2Array()
				line_marks=[]
			else:
				if line.is_empty():
					line.append(p)
					line_marks.append(lerpf(u,v,l))
				line.append(q)
				line_marks.append(lerpf(u,v,r))
	if line.size()>1:
		if runs.size() and line[-1].is_equal_approx(runs[0][0]) and path[0]==path[-1]:
			line.append_array(runs[0].slice(1))
			runs[0]=line
			run_marks[0]=line_marks+run_marks[0].slice(1)
		else:
			runs.append(line)
			run_marks.append(line_marks)
	return {"runs":runs,"run_marks":run_marks,"pieces":pieces,"removed":removed}

