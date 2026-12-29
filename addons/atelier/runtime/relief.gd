@tool
extends "relief_geometry.gd"
const L10n = preload("localization.gd")

const Heat=preload("line_heat.gd")
var signature=null
var binding=null
var warning=""
var gain=1.0
var links=[]
var profile=PackedFloat32Array()
var center=Vector2.ZERO
var light=PackedFloat32Array()
var tiles={}
var tiles_id=null
var preparing=false
var stamp=0

# The original rest cage stays fixed across Bézier edits. Each sample has
# a coordinate on the current contour (segment + fraction of rest arc).
# Older scenes used four samples per segment and no explicit coordinates.
static func valid_marks(data,count):
	if not data.get("controls") is PackedVector2Array:return false
	var positions=data.get("control_marks")
	if positions==null:return data.controls.size()==count*4
	if not positions is PackedFloat64Array or positions.size()!=data.controls.size() or positions.is_empty():return false
	var previous=-1.0
	for t in positions:
		if not is_finite(t) or t<0.0 or t>=count or t<=previous:return false
		previous=t
	return true

static func controls(path,marks,count,positions=null):
	var out=PackedVector2Array()
	var k=1
	if path.size()<4 or path.size()!=marks.size():return out
	for i in (count*4 if positions==null else positions.size()):
		var t=i/4.0 if positions==null else positions[i]
		while k+1<marks.size() and marks[k]<t:k+=1
		out.append(path[k-1].lerp(path[k],(t-marks[k-1])/maxf(0.000001,marks[k]-marks[k-1])))
	return out

static func create(leader,s):
	var marks=[]
	var path=s.matrix*leader.contour(s,marks)
	if not s.closed or path.size()<4 or path[0]!=path[-1] or Geometry2D.triangulate_polygon(path.slice(0,-1)).is_empty():return {}
	return {"shape":s.svg_id,"ids":s.point_ids.duplicate(),"loop":path,"controls":controls(path,marks,Heat.count(s)),
		"height":0.0,"view":0.0,"enabled":true,"stamps":PackedVector4Array(),"light":true,"resolution":20}

func bind(data):
	var loop=data.loop
	var box=Rect2(loop[0],Vector2.ZERO)
	for p in loop:box=box.expand(p)
	center=box.get_center()
	var extent=minf(box.size.x,box.size.y)
	if extent<0.01:return false
	var res=int(data.resolution)
	field.setup(box.grow(extent*0.06),Vector2i(res,res))
	links.clear()
	profile.resize(field.rest.size())
	z.resize(profile.size())
	light.resize(profile.size())
	for i in field.rest.size():
		var p=field.rest[i]
		var d=INF
		for j in range(1,loop.size()):
			d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,loop[j-1],loop[j])))
		var inside=Geometry2D.is_point_in_polygon(p,loop)
		var u=clampf(d/(extent*0.5),0,1) if inside else 0.0
		profile[i]=sin(PI*0.5*u)
		links.append(coordinates(data.controls,p))
	tiles_id=null
	return true

func prepare(leader):
	if preparing:return false
	var data=leader.relief_preview if leader.relief_preview else leader.relief
	if data.is_empty() or not data.enabled:return false
	var s=null
	for item in leader.document.get("shapes",[]):
		if item.svg_id==data.shape:s=item
	if not s or not s.curve or s.point_ids!=data.get("ids") or not s.closed:
		warning=L10n.t("Изменены опоры. Перепривяжите поверхность.")
		return false
	preparing=true
	leader.refresh_values()
	var marks=[]
	var path=s.matrix*leader.contour(s,marks)
	preparing=false
	var pitch=clampf(leader.parameter_value("pitch",data.get("pitch",0.0)),-100.0,100.0)*0.01
	var key=hash([data,path,marks,leader.parameter_value("view",data.view),pitch])
	if key==signature:return true
	if not valid_marks(data,Heat.count(s)):
		warning=L10n.t("Изменены опоры. Перепривяжите поверхность.")
		return false
	var rest_key=hash([data.loop,data.controls,data.resolution])
	if binding!=rest_key:
		if not bind(data):return false
		binding=rest_key
	var moved=controls(path,marks,Heat.count(s),data.get("control_marks"))
	if moved.size()!=data.controls.size():return false
	var shifts=PackedVector2Array()
	for i in moved.size():shifts.append(moved[i]-data.controls[i])
	var delta=PackedVector2Array()
	var extent=minf(field.bounds.size.x,field.bounds.size.y)
	var height=data.height*0.01
	var view=leader.parameter_value("view",data.view)*0.01
	# Preserve the original horizontal projection, including the legacy lift.
	field.paint(data.stamps)
	for i in field.rest.size():
		var p=field.rest[i]
		var move=Vector2.ZERO
		for j in links[i].size():move+=shifts[j]*links[i][j]
		z[i]=extent*0.26*height*profile[i]*(0.7+0.65*field.heat[i])
		var dome=(p-center)*(1.55/extent)
		delta.append(move+z[i]*(dome+Vector2(view,0.22*absf(view)+pitch)))
	gain=1.0
	warning=""
	for attempt in 14:
		for i in field.rest.size():field.posed[i]=field.rest[i]+delta[i]*gain
		if positive():break
		gain*=0.72
		if attempt==13:
			field.posed=field.rest.duplicate()
			gain=0
	if gain<1:warning=L10n.t("Защита от переворота ячеек · %d%%")%roundi(gain*100)
	var stride=field.cells.x+1
	var step=field.bounds.size/Vector2(field.cells)
	for i in z.size():
		var dx=(z[mini(i+1,z.size()-1)]-z[maxi(0,i-1)])/(step.x*2)
		var dy=(z[mini(i+stride,z.size()-1)]-z[maxi(0,i-stride)])/(step.y*2)
		var n=Vector3(-dx*gain,-dy*gain,1).normalized()
		var lamp=Vector3(-0.74,-0.56,0.65).normalized()
		light[i]=clampf(1+(n.dot(lamp)-lamp.z)*0.68,0.45,1.3)
	stamp+=1
	signature=key
	return true

func map(p:Vector2)->Vector2:
	return field.map_extended(p)

func offset_for(art)->Vector2:
	return Vector2(art.parameter_value("offset_x",art.surface_x),art.parameter_value("offset_y",art.surface_y))*field.bounds.size*0.003

func project(leader,art,s,path,marks):
	if not prepare(leader) or path.size()<2:return path
	if absf(leader.global_transform.determinant())<0.000001:return path
	var xf=leader.global_transform.affine_inverse()*art.global_transform*s.matrix
	if absf(xf.determinant())<0.000001:return path
	var shift=offset_for(art)
	# Ink authored on the surface already lives in leader-local material space.
	# Existing planar decals retain their relative placement.
	var flat=s.matrix*path if art.document.get("surface_local",false) else xf*path
	for i in flat.size():flat[i]+=shift
	var dense=split(flat,marks)
	for i in dense.path.size():dense.path[i]=map(dense.path[i])
	marks.assign(dense.marks)
	return xf.affine_inverse()*dense.path

func shade(art,s,polygon,sink):
	var data=art.relief_preview if art.relief_preview else art.relief
	if data.is_empty() or not data.enabled or not data.light or data.height==0 or data.shape!=s.svg_id:return false
	if not prepare(art) or absf(s.matrix.determinant())<0.000001:return false
	var loop=s.matrix*polygon
	for p in loop:
		if not field.bounds.has_point(p):return false
	var key=hash(loop)
	if key!=tiles_id:
		tiles=clip_fill(loop)
		tiles_id=key
	if tiles.is_empty():return false
	var colors=PackedColorArray()
	var stride=field.cells.x+1
	for p in tiles.points:
		var pos=(p-field.bounds.position)/field.bounds.size*Vector2(field.cells)
		var ij=Vector2i(pos).clamp(Vector2i.ZERO,field.cells-Vector2i.ONE)
		var u=pos-Vector2(ij)
		var a=ij.y*stride+ij.x
		var f=lerpf(lerpf(light[a],light[a+1],u.x),lerpf(light[a+stride],light[a+stride+1],u.x),u.y)
		colors.append(s.fill*Color(f,f,f,1))
	sink.shade_triangles(tiles.indices,s.matrix.affine_inverse()*tiles.points,colors)
	return true
