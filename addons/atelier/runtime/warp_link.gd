@tool
extends RefCounted

# Keep the constraint at its authored stage. Convert just its world-space
# target into the source's pre-Warp space, never move a finished contour.
const Heat=preload("line_heat.gd")
const EPS=0.001
var warp
var frame:=Transform2D.IDENTITY
var inverse:=Transform2D.IDENTITY
var gain:=1.0

static func active(a):
	return a.warp and a.warp.active

func prepare(a,s)->bool:
	if s==null or a.has_surface() or a.seam_preview or a.seam_rules.any(func(r):return r.get("enabled",false) and r.get("source")==s.svg_id):return false
	if not active(a):return true
	if not a.has_warp() or a.warp.limited or not a.warp.grid.get("smooth",false) or Heat.get_map(a,s,"warp"):return false
	frame=a.warp_space.global_transform*a.warp.basis
	gain=a.parameter_value("warp",100.0)*0.01
	if not frame.is_finite() or absf(frame.determinant())<0.000001 or not is_finite(gain):return false
	inverse=frame.affine_inverse()
	warp=a.warp
	return true

func forward(p:Vector2)->Vector2:
	if not warp or gain==0:return p
	var q:=inverse*p
	return frame*q.lerp(warp.map(q),gain)

# Bounded Newton steps in the local piecewise affine chart. A world-space
# residual check is required even outside the grid (rim continuation).
func preimage(target:Vector2,seed:Vector2)->Vector2:
	if not warp or gain==0:return target
	var point:=inverse*seed
	var goal:=inverse*target
	var extent:Vector2=warp.field.bounds.size/Vector2(warp.field.cells)
	var h:=minf(extent.x,extent.y)*0.02
	if h<0.00001:return Vector2.INF
	for attempt in 10:
		var mapped:=point.lerp(warp.map(point),gain)
		var x:=point+Vector2(h,0)
		var y:=point+Vector2(0,h)
		var dx:=(x.lerp(warp.map(x),gain)-mapped)/h
		var dy:=(y.lerp(warp.map(y),gain)-mapped)/h
		var jac:=Transform2D(dx,dy,Vector2.ZERO)
		if not jac.is_finite() or jac.determinant()<0.0001:return Vector2.INF
		var world:=frame*point
		if forward(world).distance_to(target)<=EPS:return world
		point+=jac.affine_inverse().basis_xform(goal-mapped)
		if not point.is_finite():break
	return Vector2.INF

# Reuse Warp's actual material edge cuts. The optional scalar samples
# preserve Travel's original arc-length coordinate for cursor picking.
func display(path:PackedVector2Array,marks=null)->PackedVector2Array:
	if not warp:return path
	return warp.deform(path,marks,inverse,{},gain)

func track(path:PackedVector2Array)->Dictionary:
	var marks=[0.0]
	for i in range(1,path.size()):marks.append(marks[-1]+path[i-1].distance_to(path[i]))
	var total=maxf(marks[-1],0.000001)
	for i in marks.size():marks[i]/=total
	return {"points":display(path,marks),"marks":marks}

static func pick(path,marks,pos):
	var best=INF
	var result={}
	for i in range(1,path.size()):
		var a=path[i-1]
		var b=path[i]
		var q=Geometry2D.get_closest_point_to_segment(pos,a,b)
		var d=q.distance_squared_to(pos)
		if d<best:
			best=d
			var t=q.distance_to(a)/maxf(a.distance_to(b),0.000001)
			result={"point":q,"fraction":lerpf(marks[i-1],marks[i],t)}
	return result
