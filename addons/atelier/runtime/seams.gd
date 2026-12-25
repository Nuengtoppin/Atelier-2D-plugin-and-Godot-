@tool
extends RefCounted

const FX = preload("effects.gd")
const EdgeBins=preload("autopatch.gd").EdgeBins
const EPS = 0.000001

# Inputs are posed polylines in one frame. Marks retain Art's original
# segment + fraction; newly inserted samples do not renumber the drawing.
static func lengths(path):
	var d = [0.0]
	for i in range(1,path.size()):
		var step = path[i-1].distance_to(path[i])
		if step < EPS or not is_finite(step): return []
		d.append(d[-1]+step)
	if d.size()<2: return []
	var total = d[-1]
	for i in d.size(): d[i] /= total
	return d

static func sample(seq, knots, t):
	# Arc-length knots are monotonic. Find the same first matching
	# interval as the original linear scan without rescanning the path.
	var lo=1
	var hi=knots.size()
	while lo<hi:
		var mid=(lo+hi)>>1
		if t<=knots[mid]:hi=mid
		else:lo=mid+1
	if lo>=knots.size():return seq[-1]
	if t==knots[lo]:return seq[lo]
	return lerp(seq[lo-1],seq[lo],inverse_lerp(knots[lo-1],knots[lo],t))

static func match_arc(source, marks, guide):
	var a = lengths(source)
	var b = lengths(guide)
	if a.is_empty() or b.is_empty(): return {}
	var knots = b.duplicate()
	for t in a:
		if not knots.has(t): knots.append(t)
	knots.sort()
	var shared = PackedVector2Array()
	var material = []
	for t in knots:
		var q = sample(guide,b,t)
		if not shared.is_empty() and q == shared[-1]: continue
		shared.append(q)
		material.append(sample(marks,a,t))
	return {"path":shared,"marks":material}

static func valid_loop(p):
	if p.size()<4 or p[0]!=p[-1]: return false
	var flat = p.slice(0,-1)
	if Geometry2D.triangulate_polygon(flat).is_empty(): return false
	var edges=EdgeBins.new(p)
	for i in flat.size():
		var a = p[i]
		var b = p[i+1]
		if a.distance_to(b)<EPS: return false
		# Only examine later nonadjacent edges whose conservative bounds
		# can intersect or approach the original EPS distance threshold.
		var lo=a.min(b)-Vector2(EPS,EPS)
		var hi=a.max(b)+Vector2(EPS,EPS)
		for edge in edges.candidates(lo,hi):
			var j=edge-1
			if j<i+2 or (i==0 and j==flat.size()-1) or not edges.overlaps(edge,lo,hi): continue
			if Geometry2D.segment_intersects_segment(a,b,p[j],p[j+1])!=null: return false
			for v in [p[j],p[j+1]]:
				if Geometry2D.get_closest_point_to_segment(v,a,b).distance_to(v)<EPS: return false
	return true

static func solve(path, marks, rules, guides):
	var fallback = {"path":path,"marks":marks,"shared":{},"errors":[]}
	if path.size()!=marks.size() or not valid_loop(path):
		fallback.errors.append("invalid source")
		return fallback
	for i in range(1,marks.size()):
		if marks[i]<=marks[i-1]:
			fallback.errors.append("unordered marks")
			return fallback
	var ordered = rules.duplicate()
	ordered.sort_custom(func(a,b):
		if a.priority!=b.priority: return a.priority>b.priority
		return a.id<b.id)
	var accepted = {}
	var taken = {}
	var shared = {}
	var errors = []
	for r in ordered:
		if not r.get("enabled",true): continue
		var guide = guides.get(r.guide,PackedVector2Array()).duplicate()
		var lo = marks.find_custom(func(m): return absf(m-r.start)<EPS)
		var hi = marks.find_custom(func(m): return absf(m-r.end)<EPS)
		if lo<0 or hi<lo or lengths(guide).is_empty() or shared.has(r.id):
			errors.append(str(r.id)+" invalid binding")
			continue
		if r.get("reverse",false): guide.reverse()
		var overlaps = false
		for i in range(lo,hi+1):
			if taken.has(i%(path.size()-1)): overlaps = true
		if overlaps:
			errors.append(str(r.id)+" conflict")
			continue
		var part
		if lo==hi:
			var q = FX.project(guide,path[lo],clampf(r.travel,0,1)).point
			part = {"path":PackedVector2Array([q]),"marks":[marks[lo]]}
		else:
			part = match_arc(path.slice(lo,hi+1),marks.slice(lo,hi+1),guide)
		if part.is_empty():
			errors.append(str(r.id)+" degenerate")
			continue
		for i in range(lo,hi+1): taken[i%(path.size()-1)] = true
		accepted[lo] = {"part":part,"end":hi}
		shared[r.id] = part.path
	var points = PackedVector2Array()
	var material = []
	var index = 0
	while index<path.size():
		if accepted.has(index):
			var job = accepted[index]
			points.append_array(job.part.path)
			material.append_array(job.part.marks)
			index = job.end+1
		else:
			points.append(path[index])
			material.append(marks[index])
			index += 1
	if accepted.has(0): points[-1] = points[0]
	else: points[0] = points[-1]
	if not valid_loop(points) or Geometry2D.is_polygon_clockwise(path)!=Geometry2D.is_polygon_clockwise(points):
		fallback.errors.append("invalid result")
		return fallback
	return {"path":points,"marks":material,"shared":shared,"errors":errors}

# Destructive changes to the source fill are never needed. Reject holes
# explicitly since Art draws each simple polygon independently.
static func clip_band(band, mask):
	var out = Geometry2D.clip_polygons(band,mask)
	for p in out:
		if Geometry2D.is_polygon_clockwise(p) or Geometry2D.triangulate_polygon(p).is_empty():
			return {"pieces":[band],"error":"hole or invalid clip"}
	return {"pieces":out,"error":""}

