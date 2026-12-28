@tool
extends RefCounted

# Adapted from AtelierLabs/Vector/SoftContour. The current keyed/sewn curve
# replaces the circular rest shape. Simulation state never enters the scene.
const Heat=preload("line_heat.gd")
const STEP=1.0/120.0
const PASSES=5
const COLD=0.050001 # Include 5% after PackedFloat32Array rounding.
var rods:Array[Vector2i]=[]
var closed=false
var rest=PackedVector2Array()
var p=PackedVector2Array()
var velocity=PackedVector2Array()
var mobility=PackedFloat32Array()
var gradients=PackedVector2Array()
var coordinates=PackedFloat32Array()
var lengths=PackedFloat32Array()
var arc=PackedFloat32Array()
var end=0.0
var perimeter=0.0
var area0=0.0
var held=-1
var goal=Vector2.ZERO
var grab_offset=Vector2.ZERO
var sleeping=true
var quiet=0
var accumulator=0.0
var limited=0
var pull_scale=1.0
var config={}
var material={}
var stamp=null

static func area(points):
	var a=0.0
	for i in points.size():a+=points[i-1].cross(points[i])
	return a*0.5

func wake():
	quiet=0
	sleeping=false

func reset():
	p=rest.duplicate()
	velocity.fill(Vector2.ZERO)
	held=-1
	accumulator=0.0
	limited=0
	pull_scale=1.0
	quiet=0
	sleeping=config.get("gravity",0)==0

func release():
	if held>=0:
		held=-1
		wake()

func prepare(art,s,path,marks,settings):
	var rule=art.effects.get("slide",{})
	var m=Heat.get_map(art,s,"physics")
	var seam=-1
	if rule.get("source")==s.svg_id and rule.enabled and rule.count==s.curve.point_count and rule.strength>0 and is_instance_valid(art.slide_guide):
		seam=rule.index
	# For a free rope, an explicitly sewn branch terminal is a support.
	# Its final position is still solved by the existing one-way junction.
	var branch_pin=-1
	if settings.get("free_rope",false) and not s.closed:
		var branch=art.Branch.limb_rule(art,s.svg_id)
		if not branch.is_empty() and art.Branch.reason(art,branch,art.live_branches()).is_empty():
			branch_pin=s.point_ids.find(branch.end)
	var key=hash([s.curve,s.closed,path,marks,m,seam,branch_pin,settings])
	if stamp==key:return
	stamp=key
	config=settings
	closed=s.closed
	if m.is_empty():
		var split=art.effects.get("line_split",{}).has(s.svg_id)
		m=Heat.create(s,{} if split else rule)
		if split or rule.get("source")!=s.svg_id:m.weights.fill(0.5)
	material=m
	end=float(m.starts.size()-1)
	var limit=m.knots.size()-int(closed)
	var stride=maxi(1,ceili(float(limit)/64.0))
	var next=PackedVector2Array()
	var coords=PackedFloat32Array()
	var weights=PackedFloat32Array()
	var j=1
	for i in limit:
		if i%stride and not m.pins.has(i) and not m.starts.has(i):continue
		var t=m.knots[i]
		while j<marks.size()-1 and marks[j]<t:j+=1
		var u=clampf((t-marks[j-1])/maxf(0.000001,marks[j]-marks[j-1]),0,1)
		next.append(path[j-1].lerp(path[j],u))
		coords.append(t)
		var pin=m.pins.has(i) or (seam>=0 and Heat.distance(m,i,m.starts[seam])<0.00001) or (branch_pin>=0 and i==m.starts[branch_pin])
		var heat=Heat.value(m,i,-1)
		weights.append(0.0 if pin else 0.12+heat*0.88)
	var old=rest
	var rebuild=coordinates!=coords
	rest=next
	coordinates=coords
	mobility=weights
	rods.clear()
	if settings.get("cold_rigid",false) and (art.effects.get("line_physics",{}).has(s.svg_id) or (art.line_preview.get("channel")=="physics" and art.line_preview.get("shape")==s.svg_id)):
		find_rods(m)
	velocity.resize(rest.size())
	gradients.resize(rest.size())
	lengths.clear()
	arc=PackedFloat32Array([0])
	perimeter=0.0
	for i in rest.size()-int(not closed):
		var length=rest[i].distance_to(rest[(i+1)%rest.size()])
		lengths.append(length)
		perimeter+=length
		arc.append(perimeter)
	area0=area(rest) if closed else 0.0
	if rebuild:
		reset()
	else:
		for i in rest.size():
			if mobility[i]==0:
				p[i]=rest[i]
				velocity[i]=Vector2.ZERO
				if held==i:held=-1
			else:p[i]+=rest[i]-old[i]
		if rods:project_rods()
		wake()

# Optional open-line shape matching. Heat still controls mobility. A cold
# interval may translate and rotate, unless the artist pins it to the rest.
# Use raw painted temperatures, never the falloff around a pin or seam.
func find_rods(m:Dictionary):
	if closed:return
	if m.get("whole_path",false):
		if m.path_value<=COLD and coordinates.size()>=2:rods.append(Vector2i(0,coordinates.size()-1))
		return
	var first=-1
	var i=0
	for j in coordinates.size():
		var gap=false
		while i<m.knots.size() and m.knots[i]<coordinates[j]:
			if m.weights[i]>COLD:gap=true
			i+=1
		var cold=i<m.knots.size() and m.weights[i]<=COLD
		if first>=0 and (not cold or gap):
			if j-first>=2:rods.append(Vector2i(first,j-1))
			first=-1
		if cold and first<0:first=j
	if first>=0 and coordinates.size()-first>=2:rods.append(Vector2i(first,coordinates.size()-1))

func fit_rod(span:Vector2i)->Transform2D:
	var origin:=Vector2.ZERO
	var center:=Vector2.ZERO
	var pin=-1
	for i in range(span.x,span.y+1):
		if mobility[i]==0:
			if pin>=0:return Transform2D.IDENTITY
			pin=i
		origin+=rest[i]
		center+=p[i]
	if pin>=0:
		origin=rest[pin]
		center=origin
	else:
		origin/=span.y-span.x+1
		center/=span.y-span.x+1
	var dot:=0.0
	var cross:=0.0
	for i in range(span.x,span.y+1):
		var u:Vector2=rest[i]-origin
		var v:Vector2=p[i]-center
		dot+=u.dot(v)
		cross+=u.cross(v)
	var angle:=atan2(cross,dot) if absf(dot)+absf(cross)>0.000001 else 0.0
	return Transform2D(angle,center-origin.rotated(angle))

func project_rods():
	for span in rods:
		var xf:=fit_rod(span)
		for i in range(span.x,span.y+1):
			if mobility[i]>0:p[i]=xf*rest[i]

func offset(t):
	if rest.is_empty():return Vector2.ZERO
	if closed and t>=end:t=0.0
	var j=coordinates.bsearch(t)
	if j==0:return p[0]-rest[0]
	if not closed and j==rest.size():return p[-1]-rest[-1]
	var a=j-1
	var b=j%rest.size()
	var right=coordinates[b] if b else end
	var u=clampf((t-coordinates[a])/maxf(0.000001,right-coordinates[a]),0,1)
	var left=posmod(a-1,p.size()) if closed else maxi(0,a-1)
	var next=(b+1)%p.size() if closed else mini(p.size()-1,b+1)
	return (p[a]-rest[a]).cubic_interpolate(p[b]-rest[b],p[left]-rest[left],p[next]-rest[next],u)

# A valid particle loop can still fold at a sharp tip when the cubic
# displacement is sampled between particles. Keep all material samples
# and the grab. Rendering must not change the ongoing simulation.
func safe_boundary(path,marks):
	var base=Heat.expand(path,marks,material,Vector2.ZERO,-1,[])
	if p.size()<3 or base.path.size()<4:return base
	var linear=base.path.duplicate()
	var edges=PackedVector2Array()
	edges.resize(linear.size())
	var right=1
	for i in linear.size()-1:
		var t=base.marks[i]
		while right<coordinates.size() and coordinates[right]<t:right+=1
		var a=right-1
		var b=right%p.size()
		var upper=coordinates[b] if b else end
		var u=clampf((t-coordinates[a])/maxf(0.000001,upper-coordinates[a]),0.0,1.0)
		# Prefer the drawn curvature with linearly interpolated offsets.
		linear[i]+=(p[a]-rest[a]).lerp(p[b]-rest[b],u)
		# Even that curvature can fold between two severely compressed
		# particles. In that case follow the validated physical polygon.
		edges[i]=p[a].lerp(p[b],u)
	for candidate in [linear,edges]:
		candidate[-1]=candidate[0]
		if not Geometry2D.triangulate_polygon(candidate.slice(0,-1)).is_empty():
			base.path=candidate
			break
	return base

func deform(path,marks):
	var result=Heat.expand(path,marks,material,Vector2.ZERO,-1,[])
	# Match every visible sample, even knots between simulation particles.
	var span=0
	var frame=Transform2D.IDENTITY
	var entered=false
	for i in result.path.size():
		var t=result.marks[i]
		while span<rods.size() and t>coordinates[rods[span].y]:
			span+=1
			entered=false
		if span<rods.size() and t>=coordinates[rods[span].x]:
			if not entered:
				frame=fit_rod(rods[span])
				entered=true
			result.path[i]=frame*result.path[i]
		else:result.path[i]+=offset(t)
	if closed:
		result.path[-1]=result.path[0]
		if not sleeping and Geometry2D.triangulate_polygon(result.path.slice(0,result.path.size()-1)).is_empty():
			return safe_boundary(path,marks)
	return result

func pointer(e,xf):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE and held>=0:
		reset()
		return true
	if not e is InputEventMouse or absf(xf.determinant())<0.000001:return false
	if held>=0:
		if e is InputEventMouseButton and not e.pressed and e.button_index==1:release()
		elif e is InputEventMouseButton and e.pressed and e.button_index==2:reset()
		elif e is InputEventMouseMotion:goal=xf.affine_inverse()*e.position+grab_offset
		return true
	if not e is InputEventMouseButton or e.button_index!=1 or not e.pressed:return false
	var best=14.0
	var idx=-1
	for i in lengths.size():
		var j=(i+1)%p.size()
		var q=Geometry2D.get_closest_point_to_segment(e.position,xf*p[i],xf*p[j])
		var d=q.distance_to(e.position)
		if d<best:
			best=d
			idx=i if q.distance_to(xf*p[i])<q.distance_to(xf*p[j]) else j
	if idx<0 or mobility[idx]==0:return false
	held=idx
	goal=p[held]
	grab_offset=goal-xf.affine_inverse()*e.position
	wake()
	return true

func project_area():
	if not closed or config.area<=0 or absf(area0)<0.001:return
	var denominator=0.0
	for i in p.size():
		var v=p[(i+1)%p.size()]-p[i-1]
		gradients[i]=Vector2(v.y,-v.x)*0.5
		denominator+=gradients[i].length_squared()*mobility[i]
	if denominator<0.0001:return
	var fraction=1.0-pow(1.0-config.area,1.0/PASSES)
	var factor=fraction*(area0-area(p))/denominator
	for i in p.size():p[i]+=gradients[i]*factor*mobility[i]

func valid_loop(points):
	var a=area(points)
	return a*area0>0 and not Geometry2D.triangulate_polygon(points).is_empty() and (config.area!=1.0 or absf(a/area0-1.0)<=0.025)

func step():
	if sleeping or p.size()<2:return
	var previous=p.duplicate()
	var decay=exp(-config.damping*STEP)
	var stiffness=config.elastic
	var free_rope=not closed and config.get("free_rope",false)
	var stretch=clampf(config.get("stretch",0.9),0.0,1.0) if free_rope else stiffness
	# Free rope resists changes of length but has no preferred position or curvature.
	var passes=PASSES+int(stretch*15.0) if free_rope else PASSES
	for i in p.size():
		if mobility[i]==0:continue
		var spring=Vector2.ZERO if free_rope else (rest[i]-p[i])*(65.0+stiffness*440.0)*(1.3-mobility[i]*0.77)
		velocity[i]=(velocity[i]+(spring+Vector2(0,config.gravity*mobility[i]))*STEP)*decay
		p[i]+=velocity[i]*STEP
	if held>=0:
		var pull=(goal-p[held]).limit_length(maxf(2,perimeter*0.035))*pull_scale
		for i in p.size():
			var d=absf(arc[i]-arc[held])
			if closed:d=minf(d,perimeter-d)
			var influence=1.0-smoothstep(0,maxf(1,perimeter*0.19),d)
			p[i]+=pull*influence*mobility[i]*0.28
	for iteration in passes:
		for k in lengths.size():
			var i=k if iteration%2==0 else lengths.size()-1-k
			var j=(i+1)%p.size()
			var w=mobility[i]+mobility[j]
			if w<=0:continue
			var edge=p[j]-p[i]
			var length=edge.length()
			if length<0.00001:continue
			var strength=lerpf(0.08,1.0,stretch) if free_rope else (0.22+stiffness*0.6)*(1.0-w*0.23)
			var correction=edge*((length-lengths[i])/length*strength/w)
			p[i]+=correction*mobility[i]
			p[j]-=correction*mobility[j]
		if not free_rope and iteration%2==0:
			for i in range(int(not closed),p.size()-int(not closed)):
				var j=(i+1)%p.size()
				var bend=(p[i-1]+p[j]-2.0*p[i])-(rest[i-1]+rest[j]-2.0*rest[i])
				var correction=bend*(0.032+stiffness*0.016)
				p[i]+=correction*2.0*mobility[i]
				p[i-1]-=correction*mobility[i-1]
				p[j]-=correction*mobility[j]
		project_area()
		if rods:project_rods()
	if closed and not valid_loop(p):
		# Preserve the established grab guard during an active pull.
		if held>=0:
			p=previous
			velocity.fill(Vector2.ZERO)
			pull_scale*=0.25
			limited+=1
			return
		# Reject a fold without teleporting the released shape to its rest pose.
		# Backtrack to the largest valid fraction of this attempted step.
		var attempted=p.duplicate()
		var accepted=previous.duplicate()
		var lo=0.0
		var hi=1.0
		for attempt in 8:
			var u=(lo+hi)*0.5
			for i in p.size():p[i]=previous[i].lerp(attempted[i],u)
			if valid_loop(p):
				accepted=p.duplicate()
				lo=u
			else:hi=u
		p=accepted
		pull_scale=maxf(0.01,pull_scale*0.25)
		limited+=1
	else:pull_scale=minf(1,pull_scale+0.03)
	var motion=0.0
	for i in p.size():
		velocity[i]=((p[i]-previous[i])/STEP).limit_length(1450)
		motion=maxf(motion,velocity[i].length_squared())
	if held<0 and motion<0.25:
		quiet+=1
		if quiet>=45:
			sleeping=true
			velocity.fill(Vector2.ZERO)
			if config.gravity==0 and not free_rope:
				var near=true
				for i in p.size():
					if p[i].distance_to(rest[i])>0.25:near=false
				if near:p=rest.duplicate()
	else:quiet=0

func advance(delta):
	if sleeping:return
	accumulator=minf(accumulator+delta,STEP*10)
	while accumulator>=STEP and not sleeping:
		accumulator-=STEP
		step()

