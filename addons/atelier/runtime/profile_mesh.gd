@tool
extends RefCounted

## Stroke tessellation for optional Ink profiles. Sample only the continuous
## visible spans. Each corner shares an inner vertex. End fades are vertex
## alpha, not texture alpha, so they also work with affine gradients.
const Profile=preload("ink_profile.gd")
const EPS=0.00001
const MAX_DASHES=8192

# A split records only the local IDs of the new flat tips. The other
# half can move, disappear or change material independently. Never keep a
# reference to another path, and never suppress AA on a free endpoint.
const CUT_TIPS = &"_atelier_cut_tips"

static func cut_caps(shapes: Array, index: int) -> Dictionary:
	var caps := {}
	for i in [index-1, index]:
		if i < 0 or i+1 >= shapes.size():
			continue
		var a = shapes[i]
		var b = shapes[i+1]
		if not _flat_tip(a, -1, "end") or not _flat_tip(b, 0, "start"):
			continue
		var last: int = a.curve.point_count - 1
		if a.matrix != b.matrix or a.stroke != b.stroke or a.curve.get_point_position(last) != b.curve.get_point_position(0):
			continue
		var u: Vector2 = -a.curve.get_point_in(last).normalized()
		var v: Vector2 = b.curve.get_point_out(0).normalized()
		if u.dot(v) < 0.999999 or not _tip_ink(a,last).is_equal_approx(_tip_ink(b,0)):
			continue
		caps["end" if i == index else "start"] = {"cut_axis": (u+v).normalized()}
	return caps

static func _flat_tip(s, index: int, side: String) -> bool:
	return (s.has_meta(CUT_TIPS) and not s.closed and s.ink_visible and s.curve and s.curve.point_count >= 2
		and s.point_ids.size() == s.curve.point_count and s.point_ids[index] in s.get_meta(CUT_TIPS)
		and not s.stroke_gradient and s.stroke.a > 0 and s.width > 0 and s.curve_smoothing.is_empty()
		and s.line_style.get(side,{}).is_empty() and s.line_style.get("dash",0.0) == 0.0)

static func _tip_ink(s, at: int) -> Vector3:
	var level := Profile.sample(Profile.prepare(s), at)
	var width: float = Profile.legacy_width(s, at)
	return Vector3(level.x*width, level.y*width, level.z)

class Sample:
	var center: Vector2
	var left: float
	var right: float
	var color: Color
	var join: String

	func _init(point: Vector2, width_left: float, width_right: float, tint: Color, corner: String):
		center = point
		left = width_left
		right = width_right
		color = tint
		join = corner

var points:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
var source
var style:Dictionary
var profile:Dictionary
var segments:int
var route:=PackedVector2Array()
var marks:=PackedFloat64Array()
var distances:=PackedFloat64Array()
var stops:Array=[]
var at_start:Dictionary
var at_end:Dictionary
var has_profile: bool
var start_length: float
var end_length: float
var fork_width: Dictionary
var offset:float
var total:float
var gap:float
var loop:bool
var overlap=false
var reflected=false
var contact := {}

func build(s,path,material,cut:Dictionary) -> Dictionary:
	if path.size()<2 or not s.curve or s.point_ids.size()!=s.curve.point_count:return {}
	source=s
	reflected=cut.get("reflected",false)
	style=s.line_style
	profile=Profile.prepare(s)
	segments=profile.source.size()-1
	if segments<1:return {}
	var with_marks=material!=null and path.size()==material.size()
	var cycle=0
	var distance=0.0
	for i in path.size():
		if not path[i].is_finite():return {}
		if not route.is_empty():
			var d=path[i].distance_to(route[-1])
			if d<EPS:continue
			distance+=d
		var m=float(material[i]) if with_marks else distance
		if with_marks and s.closed and marks.size() and m+cycle<marks[-1]-EPS:cycle+=segments
		marks.append(m+cycle)
		route.append(path[i])
		distances.append(distance)
	if route.size()<2:return {}
	if not with_marks:
		for i in marks.size():
			marks[i]=Profile.at_arc(profile.source,distances[i]/distance*profile.source[-1])
	loop=s.closed and route.size()>=4 and route[0].is_equal_approx(route[-1]) and not cut.has("start") and not cut.has("end")
	offset=cut.get("offset",0.0)
	total=cut.get("total",distance)
	gap=maxf(0,style.get("gap",0.0))
	var dash=maxf(0,style.get("dash",0.0))
	at_start=cut.get("start",{} if s.closed else style.get("start",{}))
	at_end=cut.get("end",{} if s.closed else style.get("end",{}))
	# Width and alpha both equal one past a transition's material span.
	start_length = 0.0 if at_start.is_empty() else maxf(EPS, at_start.get("length", 12.0))
	end_length = 0.0 if at_end.is_empty() else maxf(EPS, at_end.get("length", 12.0))
	fork_width = style.get("fork_width", {})
	has_profile = not style.get("profile", []).is_empty() or style.has("preset")
	# New samples are needed on straight segments too. Retain the exact source
	# knots, even when both geometric endpoints happen to have zero width.
	stops=Array(distances)
	_profile_stops()
	# Plain round caps have no transition. A redundant 12 px stop can fall
	# right next to a curve sample and fold the inside edge of a smooth arc.
	var plain := not cut.has("start") and not cut.has("end") and _plain_round_line()
	if not loop and not plain:
		if at_start and at_end and at_start.get("length",12.0)+at_end.get("length",12.0)>distance:
			# Short strokes with opposing fades can have zero width or zero
			# opacity at both ends. Retain the interior product of the ramps.
			for i in range(1,8):stops.append(distance*i/8.0)
		_end_stops(at_start,false,distance)
		_end_stops(at_end,true,distance)
		if cut.has("start") and not s.closed:_end_stops(style.get("start",{}),false,distance,-offset)
		if cut.has("end") and not s.closed:_end_stops(style.get("end",{}),true,distance,total-distance-offset)
	if not loop and fork_width:
		var reverse=bool(fork_width.get("reverse",false))
		_end_stops(fork_width,reverse,distance,total-distance-offset if reverse else -offset)
	stops.sort()
	if dash<=EPS or gap<=EPS:
		_strip(_slice(0.0,distance),loop,at_start,at_end)
	else:
		var step=dash+gap
		# Limit pathological densities across the full path, including hidden
		# portions. Never drop the far end of a long line or restart after a cut.
		var factor=maxf(1.0,total/(step*(MAX_DASHES-1)))
		step*=factor
		dash*=factor
		gap*=factor
		var start=-fposmod(offset+style.get("phase",0.0)*factor,step)
		var spans=[]
		for j in mini(MAX_DASHES,ceili((distance-start)/step)):
			var lo=start+j*step
			var hi=minf(lo+dash,distance)
			lo=maxf(0,lo)
			if hi-lo>EPS:spans.append(Vector2(lo,hi))
		if loop and spans.size()>0 and spans[0].x<=EPS and spans[-1].y>=distance-EPS:
			if spans.size()==1:
				_strip(_slice(0,distance),true,{},{})
				spans.clear()
			else:
				var portion=_slice(spans.pop_back().x,distance)
				portion.pop_back()
				portion.append_array(_slice(0,spans.pop_front().y))
				_strip(portion,false,{},{})
		for span in spans:
			_strip(_slice(span.x,span.y),false,at_start if span.x<=EPS else {},at_end if span.y>=distance-EPS else {})
	if indices.is_empty():return {}
	var ink={"points":points,"indices":indices,"colors":colors,"profile":true}
	# A turn that folds through its own width can cover the same pixel twice.
	# Union the positively oriented triangles only for this exceptional case.
	if overlap and indices.size()<=1536:return _union_fold(ink)
	if contact:ink.contact=contact
	return ink

func _plain_round_line() -> bool:
	const ROUND_CAP = {"cap":"round"}
	return (segments == 1 and not has_profile and not fork_width and source.width_profile.is_empty()
			and not source.stroke_gradient and style.get("dash", 0.0) <= EPS
			and at_start == ROUND_CAP and at_end == ROUND_CAP)

func _profile_stops():
	if not has_profile: return
	var xs=profile.distances
	for i in range(1,xs.size()):
		var subdivisions=8 if profile.smooth else 1
		for k in subdivisions+1:
			var d=lerpf(xs[i-1],xs[i],float(k)/subdivisions)
			if d<0 or d>profile.source[-1]:continue
			var t=Profile.at_arc(profile.source,d)
			for cycle in 2 if source.closed else 1:
				var m=t+cycle*segments
				if m<=marks[0]+EPS or m>=marks[-1]-EPS:continue
				var j=clampi(marks.bsearch(m),1,marks.size()-1)
				stops.append(lerpf(distances[j-1],distances[j],(m-marks[j-1])/maxf(EPS,marks[j]-marks[j-1])))

func _end_stops(end:Dictionary,reverse:bool,distance:float,shift:=0.0):
	if end.is_empty():return
	var length=maxf(EPS,end.get("length",12.0))
	var steps=1 if end.get("curve","linear")=="linear" else 10
	for i in range(1,steps+1):
		var d=length*i/steps
		var x=distance-d+shift if reverse else d+shift
		if x>EPS and x<distance-EPS:stops.append(x)

func _sample(d: float) -> Sample:
	var idx := clampi(distances.bsearch(d), 1, distances.size() - 1)
	var u := clampf((d - distances[idx - 1]) / (distances[idx] - distances[idx - 1]), 0, 1)
	var p := route[idx - 1].lerp(route[idx], u)
	var t := lerpf(marks[idx - 1], marks[idx], u)
	if source.closed:
		t = fposmod(t, segments)
	var level: Vector3 = Profile.sample(profile, t) if has_profile else Profile.DEFAULT
	if reflected:
		level = Vector3(level.y, level.x, level.z)

	var fade := Vector2.ONE
	if not loop:
		if d < start_length:
			fade = Profile.transition(at_start, d)
		if distances[-1] - d < end_length:
			fade *= Profile.transition(at_end, distances[-1] - d)
		if not source.closed:
			if offset > EPS:
				fade *= Profile.transition(style.get("start", {}), d + offset)
			if total > offset + distances[-1] + EPS:
				fade *= Profile.transition(style.get("end", {}), total - offset - d)
		if fork_width:
			var from_root := total - offset - d if fork_width.get("reverse", false) else offset + d
			fade.x *= Profile.transition(fork_width, from_root).x
	var width: float = source.width if source.width_profile.is_empty() else Profile.legacy_width(source, t)
	var radius := width * 0.5 * fade.x
	var tint: Color = source.stroke
	tint.a *= clampf(fade.y * level.z, 0, 1)
	var join := "miter"
	if absf(t - roundf(t)) < EPS and roundi(t) < source.point_ids.size():
		var corner: Dictionary = style.get("corners", {}).get(source.point_ids[roundi(t)], {})
		join = corner.get("join", style.get("join", "miter"))
	return Sample.new(p, level.x * radius, level.y * radius, tint, join)

func _slice(lo: float, hi: float) -> Array[Sample]:
	var result: Array[Sample] = [_sample(lo)]
	var last=lo
	for i in range(stops.bsearch(lo),stops.size()):
		var d=stops[i]
		if d>=hi-EPS:break
		if d>last+EPS:
			result.append(_sample(d))
			last=d
	result.append(_sample(hi))
	return result

func _vertex(pos:Vector2,c:Color) -> int:
	points.append(pos)
	colors.append(c)
	return points.size()-1

func _triangle(a: int, b: int, c: int, check_fold := false):
	if a == b or a == c or b == c:
		return
	var area := (points[b] - points[a]).cross(points[c] - points[a])
	if absf(area) < 0.0000001:
		return
	if check_fold and area > EPS:
		overlap = true
	indices.append(a)
	indices.append(b if area < 0 else c)
	indices.append(c if area < 0 else b)

func _pair(left:Vector2,right:Vector2,c:Color) -> Vector2i:
	var a=_vertex(left,c)
	var b=a if left.is_equal_approx(right) else _vertex(right,c)
	return Vector2i(a,b)

func _connect(before: Vector2i, after: Vector2i):
	_triangle(before.x, before.y, after.x, true)
	_triangle(before.y, after.y, after.x, true)

func _strip(row: Array[Sample], closed: bool, start: Dictionary, end: Dictionary):
	if closed:row.pop_back()
	var n=row.size()
	if n<2:return
	var rows=[]
	var welds=[]
	for i in n:
		var v: Sample = row[i]
		var incoming:Vector2=v.center-row[posmod(i-1,n)].center
		var outgoing:Vector2=row[(i+1)%n].center-v.center
		var pair:Array
		if not closed and (i==0 or i==n-1):
			var dir=outgoing.normalized() if i==0 else incoming.normalized()
			var cap=start if i==0 else end
			var edge=_cap(v,dir,cap,i==0)
			pair=[edge,edge]
		else:
			var room=minf(incoming.length(),outgoing.length())
			var turn=incoming.angle_to(outgoing)
			var side=1 if turn>0 else 0
			var reach=(v.right if side==1 else v.left)*tan(absf(turn)*0.5)
			if absf(turn)<PI-0.05 and reach>room:
				var covered=_inside_samples(row,i,reach,closed)
				if not covered.is_empty():
					room=reach
					welds.append([i,side,covered])
			pair=_corner(v,incoming,outgoing,room)
		rows.append(pair)
	# Straight spans can contain many width/opacity samples. At a corner
	# several inner samples can project behind the inside intersection.
	# Weld only that edge, leaving the opposite width and color samples intact.
	for weld in welds:
		var side=weld[1]
		var idx=rows[weld[0]][0][side]
		for i in weld[2]:
			rows[i][0][side]=idx
			rows[i][1][side]=idx
	for i in range(0 if closed else 1,n):
		_connect(rows[i-1][1],rows[i][0])

func _inside_samples(row: Array[Sample], index: int, reach: float, closed: bool) -> Array:
	var result=[]
	for direction in [-1,1]:
		var origin=row[index].center
		var axis=(row[posmod(index+direction,row.size())].center-origin).normalized()
		for step in range(1,row.size()):
			var idx=index+direction*step
			if not closed and (idx<0 or idx>=row.size()):return []
			idx=posmod(idx,row.size())
			var delta=row[idx].center-origin
			if absf(delta.cross(axis))>0.0005 or delta.dot(axis)<0:return []
			if delta.length()>=reach:break
			result.append(idx)
	return result

func _corner(v: Sample, incoming: Vector2, outgoing: Vector2, room: float) -> Array:
	var a=incoming.normalized().orthogonal()
	var b=outgoing.normalized().orthogonal()
	var bisector=(a+b).normalized()
	var cosine=clampf(bisector.dot(b),0.0,1.0)
	var limit=clampf(style.get("limit",3.0),1,20)
	var turn=a.angle_to(b)
	var inward=v.right if turn>0 else v.left
	var reach=inward*tan(absf(turn)*0.5)
	# A hard miter/bevel switch changes the silhouette by a whole wedge at
	# one angle or adjacent-length threshold. Collapse the bevel into a miter
	# continuously within a narrow band, preserving the original miter limit.
	var miter_weight=0.0
	if v.join=="miter":
		var threshold=1.0/limit
		var angle_weight=smoothstep(threshold,minf(1.0,threshold+0.08),cosine) if threshold<0.99999 else 0.0
		var room_weight=1.0 if reach<=EPS else smoothstep(1.0,1.15,room/reach)
		miter_weight=angle_weight*room_weight
	if cosine>0.99999 or miter_weight>=0.99999:
		var normal=bisector/maxf(cosine,EPS)
		var m=_pair(v.center+normal*v.left,v.center-normal*v.right,v.color)
		return [m,m]
	var sign_side=1.0 if turn>0 else -1.0
	var outer=v.left if turn>0 else v.right
	var apex=v.center+bisector*sign_side*minf(outer/maxf(cosine,EPS),outer*limit)
	var anchor=v.center-bisector*sign_side*minf(inward/maxf(EPS,cosine),sqrt(inward*inward+room*room))
	if reach>room+EPS or cosine<EPS:overlap=true
	var common=_vertex(anchor,v.color)
	var steps=1
	if v.join=="round":steps=clampi(ceili(absf(turn)*sqrt(maxf(2,outer)*2)),4,100)
	var first:Vector2i
	var previous:Vector2i
	for j in steps+1:
		var pos=(v.center+a.rotated(turn*float(j)/steps)*sign_side*outer).lerp(apex,miter_weight)
		var tip=_vertex(pos,v.color)
		var pair=Vector2i(tip,common) if turn>0 else Vector2i(common,tip)
		if j==0:first=pair
		else:_connect(previous,pair)
		previous=pair
	return [first,previous]

func _cap(v: Sample, direction: Vector2, end: Dictionary, at_front: bool) -> Vector2i:
	var cap=end.get("cap","butt")
	if end.has("cut_axis"):direction=end.cut_axis
	var normal=direction.orthogonal()
	var radius=(v.left+v.right)*0.5
	var extension=radius
	if style.get("dash",0.0)>0 and gap>0:extension=minf(radius,gap*0.5)
	var bias=direction*(-1.0 if at_front else 1.0)*extension
	var p=v.center+bias if cap=="square" else v.center
	var pair=_pair(p+normal*v.left,p-normal*v.right,v.color)
	if end.has("cut_axis") and pair.x!=pair.y:
		contact[pair.x]=pair.y
		contact[pair.y]=pair.x
	if cap!="round" or radius<=EPS:return pair
	var center=v.center+normal*(v.left-v.right)*0.5
	var steps=clampi(ceili(PI*sqrt(maxf(2,radius)*2)),8,100)
	steps+=steps%2
	var prev=pair.x
	for i in range(1,steps+1):
		var angle=PI*i/steps
		var next=pair.y if i==steps else _vertex(center+normal*radius*cos(angle)+bias*sin(angle),v.color)
		_triangle(pair.x,prev,next)
		prev=next
	return pair

# Identical posed contours can reach the same tessellation limit in one
# frame. Keep just the last rejected input, never ink, colors or actors.
static var _rejected_frame: int = -1
static var _rejected_points := PackedVector2Array()
static var _rejected_indices := PackedInt32Array()
static var _rejected_compact := false

func _winding_paths() -> Array:
	# Opposite edges cancel in the nonzero winding sum. Preserve repeated
	# edges with the same direction along an inverted piece of the strip.
	var edges := {}
	for i in range(0, indices.size(), 3):
		for j in 3:
			var a := indices[i + j]
			var b := indices[i + (j + 1) % 3]
			if edges.has(b) and edges[b].has(a):
				edges[b].erase(a)
			else:
				if not edges.has(a): edges[a] = []
				edges[a].append(b)
	# Every remaining vertex has equal in- and out-degree.
	var paths := []
	for start in edges:
		while not edges[start].is_empty():
			var path := PackedVector2Array()
			var index = start
			while true:
				path.append(points[index])
				index = edges[index].pop_back()
				if index == start: break
			paths.append(path)
	return paths

func _union_fold(ink:Dictionary) -> Dictionary:
	var base: Color = source.stroke
	var flat := colors.count(base) == colors.size()
	var compact := flat and _plain_round_line()
	var frame=-1
	if not Engine.is_editor_hint() and OS.get_thread_caller_id()==OS.get_main_thread_id() and points.size()<=4096:
		frame=Engine.get_process_frames()
		if frame==_rejected_frame and compact==_rejected_compact and indices==_rejected_indices and points==_rejected_points:
			return ink
	# Positive winding union, retaining exact per-vertex fade by barycentric
	# interpolation. Keep this rare fallback bounded on extremely dense paths.
	var paths = _winding_paths() if compact else []
	if not compact:
		for i in range(0,indices.size(),3):
			paths.append(PackedVector2Array([points[indices[i]],points[indices[i+1]],points[indices[i+2]]]))
	# Keep the original triangle budget even when internal edges cancel.
	var limit := floori(240000.0 / (indices.size() / 3.0))
	var merged=preload("svg_fill.gd").tessellate(paths,false,limit)
	if merged.is_empty():
		if frame>=0:
			_rejected_frame=frame
			_rejected_compact=compact
			_rejected_points=points.duplicate()
			_rejected_indices=indices.duplicate()
		return ink
	var result=PackedColorArray()
	for p in merged.points:
		var c=base
		if not flat:
			c.a=0.0
			for i in paths.size():
				var tri=paths[i]
				var area=(tri[1]-tri[0]).cross(tri[2]-tri[0])
				var a=(tri[1]-p).cross(tri[2]-p)/area
				var b=(tri[2]-p).cross(tri[0]-p)/area
				var w=Vector3(a,b,1.0-a-b)
				if minf(w.x,minf(w.y,w.z))>=-0.0001:
					c.a=maxf(c.a,colors[indices[3*i]].a*w.x+colors[indices[3*i+1]].a*w.y+colors[indices[3*i+2]].a*w.z)
		result.append(c)
	merged.colors=result
	merged.profile=true
	merged.folded=true
	merged.outlines=preload("stroke_union.gd").extract(merged)
	merged.coverage_sign=-1.0 if reflected else 1.0
	return merged
