@tool
extends RefCounted

const MANUAL="@manual"
const ID=&"atelier_bone_id"
const Shared=preload("shared_parameter.gd")

static func figure_for(node):
	var owner=node if is_instance_valid(node) else null
	while is_instance_valid(owner) and not owner.has_meta("atelier_group"):owner=owner.get_parent()
	return owner

static func source_figure(source):
	return figure_for(source.get_parent()) if is_instance_valid(source) else null

static func selection_figure(nodes):
	var found=null
	for n in nodes:
		var g=figure_for(n)
		if not is_instance_valid(g) or (found!=null and found!=g):return null
		found=g
	return found

# Resolve the exact owner and reject ambiguous IDs every time. Never preserve
# a formerly valid cached source after external scene edits or duplicate IDs.
static func source_map(figure:Node)->Dictionary:
	var found={}
	if not is_instance_valid(figure):return found
	for candidate in figure.find_children("*","",true,false):
		if not (candidate is Bone2D or candidate is Shared) or source_figure(candidate)!=figure:continue
		var token=str(candidate.get_meta(ID,""))
		if token=="":continue
		found[token]=null if found.has(token) else candidate
	return found

static func find_source(figure:Node,id:String):
	return source_map(figure).get(id)

static func source_value(source)->float:
	if source is Bone2D:return angle(source)
	if source is Shared:return source.key_position()
	return 0.0

# Like vector keys, signed branches share an implicit neutral at zero.
# The base belongs to the property, not the shared driver.
static func scalar(keys:Dictionary,x:float,base:float)->float:
	if is_zero_approx(x):return base
	var near:float=0.0
	var far:float=0.0
	for k in keys:
		if not (k is int or k is float) or k*x<=0:continue
		if absf(k)<=absf(x) and absf(k)>absf(near):near=k
		if absf(k)>absf(x) and (far==0 or absf(k)<absf(far)):far=k
	var v=base if near==0 else float(keys.get(int(near),keys.get(near,base)))
	return v if far==0 else lerpf(v,float(keys.get(int(far),keys.get(far,base))),(x-near)/(far-near))

static func angle(b:Bone2D)->float:
	var deg=rad_to_deg(angle_difference(b.rest.get_rotation(),b.rotation))
	return 180.0 if absf(deg+180.0)<0.0001 else snappedf(deg,0.001)

# Zero is an implicit neutral key. Positive and negative branches are independent.
static func sample(keys:Dictionary,x:float,count:int,hold=false)->PackedVector2Array:
	var result=PackedVector2Array()
	result.resize(count)
	if x==0:return result
	var near=0
	var far=0
	for k in keys:
		if k*x<=0 or keys[k].size()!=count:continue
		if absf(k)<=absf(x) and absf(k)>absf(near):near=k
		if absf(k)>absf(x) and (far==0 or absf(k)<absf(far)):far=k
	if near!=0:result=keys[near].duplicate()
	if hold:return result
	if far!=0:
		var t=(x-near)/(far-near)
		for j in count:result[j]=result[j].lerp(keys[far][j],t)
	return result

const XY=preload("motion/xy_mesh.gd")

# A corner is an additive correction to X, evaluated by the existing XY mesh.
# Normalize each signed branch separately so an off-center neutral stays at 0.
static func fraction(axis):
	var d=axis.domain
	if axis.value==d[1]:return 0.0
	return (axis.value-d[1])/absf((d[0] if axis.value<d[1] else d[2])-d[1])

static func shape_sample(art,s,id):
	var data=art.parameters[id]
	var result=sample(data.tracks.get(s.svg_id,{}),art.values.get(id,0.0),s.curve.point_count,data.get("hold",false))
	var corrections=data.get("xy_corners",{}).get(s.svg_id,{})
	if not corrections:return result
	var x=art.sources.get(id)
	if not x is Shared:return result
	for other in corrections:
		var y=art.sources.get(other)
		if not y is Shared or not art.parameters.has(other):continue
		var field={"diagonals":[true,false,false,true],"at":[fraction(x),fraction(y)]}
		XY.initial_grid(field)
		var weights=XY.weights(field)
		for corner in corrections[other]:
			var weight=weights.get(corner,0.0)
			if weight<=0:continue
			var by_id=corrections[other][corner]
			for i in s.point_ids.size():
				if by_id.has(s.point_ids[i]):result[i]+=by_id[s.point_ids[i]]*weight
	return result

# Work on the already skinned polyline, leaving its bends and the source curve intact.
static func displace(points:PackedVector2Array,a:Vector2,b:Vector2):
	var length=0.0
	for i in range(1,points.size()):length+=points[i-1].distance_to(points[i])
	var d=0.0
	var prev=points[0]
	for i in points.size():
		d+=prev.distance_to(points[i])
		prev=points[i]
		var t=d/length if length>0.000001 else float(i)/maxi(1,points.size()-1)
		points[i]+=a.lerp(b,t)
	return points

