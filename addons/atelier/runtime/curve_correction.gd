@tool
extends RefCounted

# C1 reconstruction within selected material segments. IDs and sample marks are unchanged.
static func sample(path, marks, t):
	var lo=0
	var hi=marks.size()-1
	while hi-lo>1:
		var mid=(lo+hi)>>1
		if marks[mid]<=t:lo=mid
		else:hi=mid
	return path[lo].lerp(path[hi],clampf(inverse_lerp(marks[lo],marks[hi],t),0,1))

# Compare tangent jumps at equal material spacing, not uneven triangle cuts.
static func roughness(path,marks,j):
	var peak=0.0
	var energy=0.0
	var previous=sample(path,marks,float(j))
	var direction=Vector2.ZERO
	for i in range(1,65):
		var q=sample(path,marks,j+i/64.0)
		var d=(q-previous).normalized()
		if not direction.is_zero_approx() and not d.is_zero_approx():
			var turn=absf(direction.angle_to(d))
			peak=maxf(turn,peak)
			energy+=turn*turn
		direction=d
		previous=q
	return Vector2(peak,energy)

static func knots(path,marks,j,count):
	var points=PackedVector2Array()
	var tangents=PackedVector2Array()
	for i in range(count+1):points.append(sample(path,marks,j+float(i)/count))
	for i in range(count+1):
		var left=points[maxi(i-1,0)]
		var right=points[mini(i+1,count)]
		var t=(right-left)*0.5
		if i==0:
			t=(sample(path,marks,j+0.01)-points[0])/(count*0.01)
		elif i==count:
			t=(points[-1]-sample(path,marks,j+0.99))/(count*0.01)
		var limit=minf(points[i].distance_to(left),points[i].distance_to(right))*2
		if i==0:limit=points[0].distance_to(points[1])*2
		elif i==count:limit=points[-1].distance_to(points[-2])*2
		tangents.append(t.limit_length(limit))
	return {"p":points,"v":tangents,"n":count}

static func eval(k,u):
	var x=clampf(u,0,1)*k.n
	var i=mini(floori(x),k.n-1)
	var t=x-i
	return k.p[i].bezier_interpolate(k.p[i]+k.v[i]/3.0,k.p[i+1]-k.v[i+1]/3.0,k.p[i+1],t)

static func apply(s,path,marks):
	if s.curve_smoothing.is_empty() or path.size()!=marks.size() or path.size()<3:return path
	var strengths={}
	for token in s.curve_smoothing:
		var i=s.point_ids.find(token)
		var rule=s.curve_smoothing[token]
		if i<0 or not rule is Dictionary:continue
		var j=(i+1)%s.point_ids.size()
		if s.point_ids[j]==rule.get("end",""):strengths[i]=clampf(rule.get("gain",0.0),0,1)
	if strengths.is_empty():return path
	for i in range(1,marks.size()):
		if marks[i]<=marks[i-1]:return path
	var out=path.duplicate()
	for seg in strengths:
		var gain=float(strengths[seg])
		if gain<=0 or seg<marks[0] or seg+1>marks[-1]:continue
		var before=roughness(path,marks,seg)
		var k=knots(path,marks,seg,8)
		var candidate=out.duplicate()
		for i in range(1,path.size()-1):
			var t=float(marks[i])
			if t<=seg+0.00001 or t>=seg+1-0.00001:continue
			candidate[i]=path[i].lerp(eval(k,t-seg),gain)
		var after=roughness(candidate,marks,seg)
		# Continuous fade: do not switch between unrelated fits from frame to frame.
		var improvement=1.0-after.x/maxf(0.000001,before.x)
		var energy_improvement=1.0-after.y/maxf(0.000001,before.y)
		var blend=smoothstep(deg_to_rad(0.25),deg_to_rad(1.0),before.x)*smoothstep(0.0,0.1,improvement)*smoothstep(-0.02,0.05,energy_improvement)
		if blend>0:
			for i in range(1,path.size()-1):
				if marks[i]>seg+0.00001 and marks[i]<seg+1-0.00001:out[i]=path[i].lerp(candidate[i],blend)
	if s.closed:
		if out[0]!=out[-1]:return path
		var flat=out.slice(0,-1)
		if Geometry2D.triangulate_polygon(flat).is_empty() or Geometry2D.is_polygon_clockwise(flat)!=Geometry2D.is_polygon_clockwise(path.slice(0,-1)):return path
	return out
