@tool
extends RefCounted

const Profile=preload("variable_stroke.gd")
const HIDE=1
const KEEP=2

# The first entry keeps the original schema. Node references live in typed
# exported properties, never in the dictionary (PackedScene must remap them
# to the corresponding nodes of every new Figure instance).
static func entries(first:Dictionary,target,others:Array,shape=null)->Array:
	if first.is_empty():return []
	var root=first.duplicate()
	root.erase("additional")
	var out=[]
	if shape==null or first.get("source")==shape.svg_id:
		out.append({"rule":root,"mask":target})
	var extra=first.get("additional",[])
	for i in extra.size():
		if shape!=null and extra[i].get("source")!=shape.svg_id:continue
		out.append({"rule":extra[i],"mask":others[i] if i<others.size() else null})
	return out

static func properties(items:Array)->Dictionary:
	var first={}
	var target=null
	var refs:Array[Node2D]=[]
	for i in items.size():
		var entry=items[i]
		var rule=entry.rule.duplicate(true)
		rule.erase("additional")
		if not rule.has("id"):rule.id=Resource.generate_scene_unique_id()
		if not rule.has("order"):rule.order=i
		if i==0:
			first=rule
			target=entry.mask
		else:
			if not first.has("additional"):first.additional=[]
			first.additional.append(rule)
			refs.append(entry.mask)
	return {"patch_rule":first,"patch_mask":target,"patch_masks":refs}

static func applies(rule,shape)->bool:
	return rule.get("enabled",false) and rule.get("source")==shape.svg_id and shape.curve and rule.count==shape.curve.point_count and rule.closed==shape.closed and (not rule.spans.is_empty() or rule.get("band",false))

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

static func posed(art,s,marks:Array):
	var pts=art.contour(s,marks)
	var effective=art.styled_shape(s)
	if not effective.line_style.get("corners",{}).is_empty():
		pts=Profile.fillet(effective,pts,marks)
	return pts

static func mask_path(owner,shape,target,name):
	var empty=PackedVector2Array()
	if not is_instance_valid(target) or (target==owner and name==shape.svg_id) or not target.has_method("contour") or not target.is_inside_tree() or not target.is_visible_in_tree() or target.figure!=owner.figure:return empty
	var xf=owner.global_transform*shape.matrix
	if absf(xf.determinant())<0.000001:return empty
	for s in target.document.get("shapes",[]):
		if s.svg_id!=name or not s.ink_visible or not s.closed or s.fill.a<=0:continue
		if target.preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=target.preview_layer):continue
		target.refresh_values()
		var p=xf.affine_inverse()*target.global_transform*s.matrix*posed(target,s,[])
		if p.size()>1 and p[0]==p[-1]:p.resize(p.size()-1)
		if p.size()>=3 and not Geometry2D.triangulate_polygon(p).is_empty():return p
	return empty

# A one-axis broad phase over mask edges. Exact intersections and the
# original boundary-distance tolerance are still evaluated on candidates.
class EdgeBins:
	const N := 32
	var axis := 0
	var origin := 0.0
	var scale := 0.0
	var bins: Array[Array] = []
	var lows := PackedVector2Array()
	var highs := PackedVector2Array()

	func _init(mask):
		for k in N:
			bins.append([])
		if mask.is_empty():
			return
		var lo: Vector2 = mask[0]
		var hi := lo
		for p: Vector2 in mask:
			lo = lo.min(p)
			hi = hi.max(p)
		axis = 0 if hi.x - lo.x >= hi.y - lo.y else 1
		origin = lo[axis]
		scale = float(N) / maxf(0.000001, hi[axis] - origin)
		lows.resize(mask.size())
		highs.resize(mask.size())
		for j in mask.size():
			lows[j] = mask[j - 1].min(mask[j])
			highs[j] = mask[j - 1].max(mask[j])
			for k in range(index(lows[j]), index(highs[j]) + 1):
				bins[k].append(j)

	func index(p: Vector2) -> int:
		return clampi(floori((p[axis] - origin) * scale), 0, N - 1)

	func candidates(lo: Vector2, hi: Vector2) -> Array:
		var a := index(lo)
		var b := index(hi)
		if a == b:
			return bins[a]
		var seen := {}
		for k in range(a, b + 1):
			for j in bins[k]:
				seen[j] = true
		return seen.keys()

	func overlaps(j: int, lo: Vector2, hi: Vector2) -> bool:
		return lows[j].x <= hi.x and highs[j].x >= lo.x and lows[j].y <= hi.y and highs[j].y >= lo.y

	func strictly_inside(p: Vector2, mask) -> bool:
		if not Geometry2D.is_point_in_polygon(p, mask):
			return false
		var lo := p - Vector2(0.001, 0.001)
		var hi := p + Vector2(0.001, 0.001)
		for j: int in candidates(lo, hi):
			if not overlaps(j, lo, hi):
				continue
			var nearest := Geometry2D.get_closest_point_to_segment(p, mask[j - 1], mask[j])
			if nearest.distance_squared_to(p) < 0.000001:
				return false
		return true

# Create one plan per source shape and draw. All masks sample posed geometry,
# never another mask's output. This also makes A-masks-B and B-masks-A safe.
static func prepare(owner,shape):
	var plan=[]
	for entry in owner.active_patches(shape):
		var r=entry.rule
		var fixed=r.get("fixed",false)
		var poly=PackedVector2Array() if fixed else mask_path(owner,shape,entry.mask,r.mask)
		if not fixed and poly.size()<3:continue
		plan.append({"rule":r,"poly":poly,"edges":EdgeBins.new(poly) if not fixed and not r.spans.is_empty() else null})
	return plan

# Compatibility for single-rule callers (old scenes and diagnostics).
static func cut(path,marks,spans,mask):
	var output=cut_many(path,marks,[{"rule":{"spans":spans},"poly":mask,"edges":EdgeBins.new(mask)}],Transform2D.IDENTITY,true)
	output.erase("styles")
	return output

static func boundaries(cuts, a: Vector2, b: Vector2, d: Vector2, u: float, v: float,
		lo: Vector2, hi: Vector2, entry):
	for span in entry.rule.spans:
		if span.x > u and span.x < v:
			cuts.append((span.x - u) / (v - u))
		if span.y > u and span.y < v:
			cuts.append((span.y - u) / (v - u))
	var edges: EdgeBins = entry.edges
	if not edges:
		return
	var mask = entry.poly
	for j: int in edges.candidates(lo, hi):
		if not edges.overlaps(j, lo, hi):
			continue
		var hit = Geometry2D.segment_intersects_segment(a, b, mask[j - 1], mask[j])
		if hit != null:
			cuts.append(clampf((hit - a).dot(d) / d.length_squared(), 0, 1))
		elif Geometry2D.get_closest_point_to_segment(mask[j], a, b).distance_squared_to(mask[j]) < 0.000001:
			cuts.append(clampf((mask[j] - a).dot(d) / d.length_squared(), 0, 1))

# Split only once, against *all* crossings and material boundaries. Hide is a
# union. Keep suppresses Hide on its own mask. The oldest rule owns a coincident
# visible endpoint; changing an unrelated brush stroke cannot reorder masks.
static func cut_many(path,marks,plan,metric:=Transform2D.IDENTITY,diagnostics=false):
	var runs=[]
	var run_marks=[]
	var styles=[]
	var pieces=[]
	var line=PackedVector2Array()
	var line_marks=[]
	var removed=0.0
	var style={}
	var distance=0.0
	var previous={}
	var initial={}
	var bounds=Rect2(path[0],Vector2.ZERO) if path.size() else Rect2()
	var all=plan if diagnostics else plan.filter(func(entry):return not entry.rule.spans.is_empty())
	if all.is_empty() or not marks or marks.size()!=path.size():
		return {"runs":runs,"run_marks":run_marks,"styles":styles,"pieces":pieces,"removed":removed}
	metric.origin=Vector2.ZERO
	for i in range(1,path.size()):
		var a: Vector2 = path[i - 1]
		var b: Vector2 = path[i]
		var d := b - a
		if d.length_squared() < 0.0000001:
			continue
		var u: float = marks[i - 1]
		var v: float = marks[i]
		var cuts := [0.0, 1.0]
		var lo := a.min(b) - Vector2(0.001, 0.001)
		var hi := a.max(b) + Vector2(0.001, 0.001)
		for entry in all:
			boundaries(cuts, a, b, d, u, v, lo, hi, entry)
		cuts.sort()
		var length := (metric * d).length()
		bounds=bounds.expand(b)
		for j in range(1,cuts.size()):
			var l=cuts[j-1]
			var r=cuts[j]
			if r-l<0.00000001:continue
			var mid=(l+r)*0.5
			var mode=0
			var hidden={}
			for entry in all:
				mode=mode_at(entry.rule.spans,lerpf(u,v,mid))
				if mode==HIDE and (entry.rule.get("fixed",false) or (entry.poly.size()>=3 and entry.edges.strictly_inside(a.lerp(b,mid),entry.poly))):
					hidden=entry.rule
					break
			var p := a.lerp(b, l)
			var q := a.lerp(b, r)
			if diagnostics:pieces.append([p,q,mode,not hidden.is_empty()])
			if not hidden.is_empty():
				if distance==0.0 and l==0.0:initial=hidden
				removed+=p.distance_to(q)
				if line.size()>1:
					style.end=hidden.get("end",{"cap":"butt"})
					runs.append(line)
					styles.append(style)
					run_marks.append(line_marks)
				line=PackedVector2Array()
				line_marks=[]
			else:
				if line.is_empty():
					style={"offset":distance+l*length}
					if previous:style.start=previous.get("start",{"cap":"butt"})
					line.append(p)
					line_marks.append(lerpf(u,v,l))
				line.append(q)
				line_marks.append(lerpf(u,v,r))
			previous=hidden
		distance+=length
	var closed=path.size()>1 and path[0]==path[-1]
	if line.size()>1:
		if runs.size() and line[-1].is_equal_approx(runs[0][0]) and closed and initial.is_empty():
			line.append_array(runs[0].slice(1))
			runs[0]=line
			run_marks[0]=line_marks+run_marks[0].slice(1)
			style.end=styles[0].end
			styles[0]=style
		else:
			if closed and initial:style.end=initial.get("end",{"cap":"butt"})
			runs.append(line)
			run_marks.append(line_marks)
			styles.append(style)
	elif closed and initial.is_empty() and previous and not styles.is_empty():
		styles[0].start=previous.get("start",{"cap":"butt"})
	for item in styles:
		item.total=distance
		item.bounds=bounds
	return {"runs":runs,"run_marks":run_marks,"styles":styles,"pieces":pieces,"removed":removed}
