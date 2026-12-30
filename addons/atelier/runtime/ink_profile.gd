@tool
extends RefCounted

## Authoring coordinates are an anchor ID and a fraction of that segment's
## undeformed length. Screen tessellation, pose and masks never become IDs.
const Preset=preload("ink_preset.gd")
const Heat = preload("line_heat.gd")
const EPS = 0.00001
const DEFAULT = Vector3.ONE # left half, right half, opacity

static func segment_length(a:Vector2,b:Vector2,out:Vector2,inc:Vector2) -> float:
	if out==Vector2.ZERO and inc==Vector2.ZERO:return a.distance_to(b)
	# Deliberately keep the original default Curve2D bake interval. Source
	# curve bake settings never participated in this material-space length.
	var segment=Curve2D.new()
	segment.add_point(a,Vector2.ZERO,out)
	segment.add_point(b,inc)
	return segment.get_baked_length()

static func lengths(s) -> PackedFloat64Array:
	var c:Curve2D=s.curve
	var count=Heat.count(s)
	var rebuild=s._ink_arc_segments.size()!=count or s._ink_arc_prefix.size()!=count+1
	if rebuild:
		s._ink_arc_controls.resize(count*4)
		s._ink_arc_segments.resize(count)
		s._ink_arc_prefix.resize(count+1)
	var controls:PackedVector2Array=s._ink_arc_controls
	var segments:PackedFloat64Array=s._ink_arc_segments
	var first_dirty=count if not rebuild else 0
	for i in count:
		var j=(i+1)%c.point_count
		var a=c.get_point_position(i)
		var b=c.get_point_position(j)
		var out=c.get_point_out(i)
		var inc=c.get_point_in(j)
		var k=i*4
		if not rebuild and controls[k]==a and controls[k+1]==b and controls[k+2]==out and controls[k+3]==inc:continue
		controls[k]=a
		controls[k+1]=b
		controls[k+2]=out
		controls[k+3]=inc
		segments[i]=maxf(EPS,segment_length(a,b,out,inc))
		first_dirty=mini(first_dirty,i)
	if rebuild or first_dirty<count:
		s._ink_arc_controls=controls
		s._ink_arc_segments=segments
		var prefix:PackedFloat64Array=s._ink_arc_prefix
		prefix[0]=0.0
		for i in range(first_dirty,count):prefix[i+1]=prefix[i]+segments[i]
		s._ink_arc_prefix=prefix
	# Packed arrays can be mutated by callers; the cached prefix is private.
	return s._ink_arc_prefix.duplicate()

static func arc(marks:PackedFloat64Array,t:float) -> float:
	var i:=clampi(floori(t),0,marks.size()-2)
	return lerpf(marks[i],marks[i+1],clampf(t-i,0,1))

static func at_arc(marks:PackedFloat64Array,d:float) -> float:
	var i:=clampi(marks.bsearch(d)-1,0,marks.size()-2)
	return i+clampf((d-marks[i])/maxf(EPS,marks[i+1]-marks[i]),0,1)

static func position(s,pin:Dictionary) -> float:
	var i=s.point_ids.find(pin.get("anchor",""))
	if i<0:return -1.0
	return i+clampf(pin.get("u",0.0),0.0,1.0)

static func place(s,pin:Dictionary,t:float):
	var idx=clampi(floori(t),0,Heat.count(s)-1)
	pin.anchor=s.point_ids[idx]
	pin.u=clampf(t-idx,0,1)

static func new_pin(s,t:float,value:Vector3=DEFAULT) -> Dictionary:
	var pin={"id":Resource.generate_scene_unique_id(),"left":value.x,"right":value.y,"alpha":value.z}
	place(s,pin,t)
	return pin

static func legacy_width(s,t:float) -> float:
	if s.width_profile.is_empty() or s.point_ids.is_empty():return s.width
	var count=Heat.count(s)
	var i=clampi(floori(t),0,count-1)
	var j=(i+1)%count if s.closed else i+1
	var a=clampf(float(s.width_profile.get(s.point_ids[i],100.0)),0,200)
	var b=clampf(float(s.width_profile.get(s.point_ids[j],100.0)),0,200)
	return s.width*lerpf(a,b,clampf(t-i,0,1))*0.01

static func pins(s,lengths_map=null):
	var preset=s.line_style.get("preset")
	if not preset is Preset:return s.line_style.get("profile",[])
	return apply_preset(s,preset,lengths_map)

static func apply_preset(s,preset,lengths_map=null):
	if lengths_map==null:lengths_map=lengths(s)
	var mapped=[]
	for template in preset.points:
		var pin=template.duplicate()
		place(s,pin,at_arc(lengths_map,lengths_map[-1]*pin.position))
		pin.erase("position")
		mapped.append(pin)
	return mapped

static func preset_from(s,title:String):
	var preset=Preset.new()
	preset.id=Resource.generate_scene_unique_id()
	preset.title=title
	preset.resource_name=title
	preset.smooth=s.line_style.preset.smooth if s.line_style.has("preset") else s.line_style.get("smooth",true)
	var distances=lengths(s)
	for pin in pins(s,distances):
		var normalized=pin.duplicate()
		normalized.position=arc(distances,position(s,pin))/distances[-1]
		normalized.erase("anchor")
		normalized.erase("u")
		preset.points.append(normalized)
	return preset

# A profile curve is in material length, with a periodic extension on closed
# paths so a split cannot introduce a discontinuity at the first anchor.
static func prepare(s) -> Dictionary:
	var lengths_map=lengths(s)
	var total=lengths_map[-1]
	var controls={}
	var start_u:=0.0
	var end_u:=1.0
	for pin in pins(s,lengths_map):
		var t=position(s,pin)
		if t<0.0:continue
		var d=arc(lengths_map,t)
		if s.closed and d>=total-EPS:d=0.0
		if not s.closed and pin.has("smooth_at"):
			if d==0.0:start_u=clampf(pin.smooth_at,0,1)
			elif d==total:end_u=clampf(pin.smooth_at,0,1)
		controls[d]=Vector3(clampf(pin.get("left",1.0),0,64),clampf(pin.get("right",1.0),0,64),clampf(pin.get("alpha",1.0),0,1))
	if not s.closed:
		if not controls.has(0.0):controls[0.0]=DEFAULT
		if not controls.has(total):controls[total]=DEFAULT
	elif controls.is_empty():controls[0.0]=DEFAULT
	elif controls.size()==1:controls[fposmod(controls.keys()[0]+total*0.5,total)]=DEFAULT
	var distances=controls.keys()
	distances.sort()
	if s.closed:
		var first=distances[0]
		var last=distances[-1]
		controls[last-total]=controls[last]
		controls[first+total]=controls[first]
		distances.push_front(last-total)
		distances.append(first+total)
	var resource=s.line_style.get("preset")
	return {"source":lengths_map,"distances":distances,"controls":controls,"start_u":start_u,"end_u":end_u,
		"smooth":resource.smooth if resource is Preset else s.line_style.get("smooth",true)}

# Splitting an eased span must not restart smoothstep at the new endpoint.
# Keep the original interpolation parameter only on the two new edge pins.
static func cut_pin(s,endpoint:float,profile:Dictionary,t:float)->Dictionary:
	var pin=new_pin(s,endpoint,sample(profile,t))
	if not profile.smooth:return pin
	var d=arc(profile.source,t)
	var xs=profile.distances
	var i=clampi(xs.bsearch(d)-1,0,xs.size()-2)
	if d<=xs[i]+EPS or d>=xs[i+1]-EPS:return pin
	var lo:float=profile.start_u if i==0 else 0.0
	var hi:float=profile.end_u if i==xs.size()-2 else 1.0
	pin.smooth_at=lerpf(lo,hi,(d-xs[i])/(xs[i+1]-xs[i]))
	return pin

static func sample(profile:Dictionary,t:float) -> Vector3:
	var d=arc(profile.source,t)
	var xs=profile.distances
	var i=clampi(xs.bsearch(d)-1,0,xs.size()-2)
	var u=clampf((d-xs[i])/maxf(EPS,xs[i+1]-xs[i]),0,1)
	if profile.smooth:
		var lo:float=profile.start_u if i==0 else 0.0
		var hi:float=profile.end_u if i==xs.size()-2 else 1.0
		if (lo==0.0 and hi==1.0) or hi<=lo:
			u=smoothstep(0.0,1.0,u)
		else:
			var a:=smoothstep(0.0,1.0,lo)
			var b:=smoothstep(0.0,1.0,hi)
			if b>a:u=(smoothstep(0.0,1.0,lerpf(lo,hi,u))-a)/(b-a)
	return profile.controls[xs[i]].lerp(profile.controls[xs[i+1]],u)

static func transition(end:Dictionary,dist:float) -> Vector2:
	if end.is_empty():return Vector2.ONE
	var tapered=end.get("cap","butt")=="taper"
	var start_width=clampf(end.get("tip",0.0 if tapered else 1.0),0,64)
	var u=clampf(dist/maxf(EPS,end.get("length",12.0)),0,1)
	match end.get("curve","linear"):
		"smooth":u=smoothstep(0,1,u)
		"manual":u=2*u*(1-u)*clampf(end.get("bias",0.5),0,1)+u*u
	return Vector2(lerpf(start_width,1.0,u),u if end.get("alpha",false) else 1.0)

# Replace the current render path only. The solver, source Curve2D, keys and
# point IDs are untouched. A circular fillet loses radius when adjacent spans
# would collide. Both the fill and stroke consume exactly the same samples.
static func fillet(s,path,marks):
	var corners=s.line_style.get("corners",{})
	if corners.is_empty() or marks==null or marks.size()!=path.size() or path.size()<3:return path
	var loop=s.closed and path[0].is_equal_approx(path[-1])
	var n=path.size()-int(loop)
	if n<3:return path
	var count=Heat.count(s)
	var cuts={}
	for i in range(0 if loop else 1,n if loop else n-1):
		var j=roundi(marks[i])
		if absf(marks[i]-j)>EPS or j>=s.point_ids.size():continue
		var radius=float(corners.get(s.point_ids[j],{}).get("radius",0.0))
		if radius<=EPS:continue
		var a=path[i]-path[posmod(i-1,n)]
		var b=path[(i+1)%n]-path[i]
		var turn=a.angle_to(b)
		var half=absf(turn)*0.5
		if minf(a.length(),b.length())<=EPS or half<0.0001 or half>=PI*0.5-0.0001:continue
		cuts[i]={"a":a,"b":b,"turn":turn,"reach":radius*tan(half)}
	if cuts.is_empty():return path
	var result=PackedVector2Array()
	var coords=[]
	for i in n:
		if not cuts.has(i):
			result.append(path[i])
			coords.append(marks[i])
			continue
		var c=cuts[i]
		var prev=posmod(i-1,n)
		var next=(i+1)%n
		var left=c.a.length()
		var right=c.b.length()
		var start_room=left*minf(1.0,c.reach/(c.reach+cuts.get(prev,{}).get("reach",0.0)))
		var end_room=right*minf(1.0,c.reach/(c.reach+cuts.get(next,{}).get("reach",0.0)))
		var reach=minf(c.reach,minf(start_room,end_room)*0.999)
		var radius=reach/tan(absf(c.turn)*0.5)
		var incoming=c.a.normalized()
		var center=path[i]-incoming*reach-incoming.orthogonal()*signf(c.turn)*radius
		var vec=path[i]-incoming*reach-center
		var steps=clampi(ceili(absf(c.turn)*sqrt(maxf(2,radius)*2.0)),4,100)
		steps+=steps%2
		var before=marks[prev]-count if i==0 else marks[prev]
		var after=marks[next]+count if next==0 else marks[next]
		var lo=lerpf(marks[i],before,reach/left)
		var hi=lerpf(marks[i],after,reach/right)
		for k in steps+1:
			var u=float(k)/steps
			result.append(center+vec.rotated(c.turn*u))
			coords.append(lerpf(lo,marks[i],u*2) if u<=0.5 else lerpf(marks[i],hi,u*2-1))
	if loop:
		# Rotate an arc which crosses the origin to keep material coordinates
		# monotone and to begin on exactly the original material zero.
		var first=0
		while first<coords.size() and coords[first]<-EPS:first+=1
		for i in first:
			result.append(result[i])
			coords.append(coords[i]+count)
		result=result.slice(first)
		coords=coords.slice(first)
		coords[0]=0.0
		result.append(result[0])
		coords.append(float(count))
	marks.clear()
	marks.append_array(coords)
	return result
