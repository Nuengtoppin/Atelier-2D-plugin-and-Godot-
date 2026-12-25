@tool
extends RefCounted

# One positional projection from immutable snapshots. No time, velocity, XPBD.
static func solve(path,marks,source,source_weight,target_weights,count,strength):
	var out={"source_shift":Vector2.ZERO,"target_shift":{},"contact":false,"blocked":false,"point":source,"support":[]}
	if path.size()<4 or marks.size()!=path.size() or count<3:return {}
	if Geometry2D.is_point_in_polygon(source,path.slice(0,-1)):return out
	var best=INF
	var closest=Vector2.ZERO
	var mark=0.0
	for i in range(1,path.size()):
		var q=Geometry2D.get_closest_point_to_segment(source,path[i-1],path[i])
		var d=q.distance_squared_to(source)
		if d<best:
			best=d
			closest=q
			var length=path[i-1].distance_to(path[i])
			if length<0.000001:return {}
			mark=lerpf(marks[i-1],marks[i],path[i-1].distance_to(q)/length)
	if not is_finite(best) or not is_finite(mark):return {}
	out.point=closest
	var correction=closest-source
	if correction.is_zero_approx():return out
	out.contact=true
	var a=posmod(floori(mark),count)
	var b=(a+1)%count
	var t=clampf(mark-floorf(mark),0.0,1.0)
	var u=1.0-t
	var wa=clampf(float(source_weight),0.0,1.0)
	var wb=clampf(float(target_weights[a]),0.0,1.0)
	var wc=clampf(float(target_weights[b]),0.0,1.0)
	var denom=wa+wb*u*u+wc*t*t
	out.support=[a,b,t]
	if denom<0.000001:
		out.blocked=true
		return out
	var step=correction*(clampf(strength,0.0,1.0)/denom)
	out.source_shift=step*wa
	if u>0.000001 and wb>0.0:out.target_shift[a]=-step*(wb*u)
	if t>0.000001 and wc>0.0:out.target_shift[b]=-step*(wc*t)
	return out
