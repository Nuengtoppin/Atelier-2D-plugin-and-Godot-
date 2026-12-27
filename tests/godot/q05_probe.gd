@tool
extends RefCounted

## Independent contact probes. No calls to the slide, join or contact
## solvers to compute the target. Geometry is checked in world coordinates.
const FILE="res://tests/proof/Q05Willow.tscn"
const EPS=0.01
const COLOR_EPS=0.09
const PIXELS=3.0
const EDGE_PIXELS=2.5
const ROLES=["Fixed","Ribbon","Travel","Zone","Nearest","Triangle","Bud"]

static func verify_links(figure):
	var stem=figure.get_node("Trunk")
	var modes={"Fixed":3,"Travel":1,"Zone":4,"Nearest":0,"Triangle":5,"Bud":2}
	var guide=stem.document.shapes[0]
	for name in modes:
		var a=figure.get_node(name)
		var slide=a.effects.slide
		if a.slide_guide!=stem or slide.mode!=modes[name] or not slide.enabled:return false
		if slide.source!=a.document.shapes[0].svg_id or slide.guide!=guide.svg_id:return false
	var ribbon=figure.get_node("Ribbon")
	if ribbon.seam_rules.size()!=1 or ribbon.seam_guides!=[stem]:return false
	var shape=ribbon.document.shapes[0]
	var r=ribbon.seam_rules[0]
	return r.enabled and r.reverse and r.source==shape.svg_id and r.shape==guide.svg_id and r.a==shape.point_ids[2] and r.b==shape.point_ids[3] and r.c==guide.point_ids[6] and r.d==guide.point_ids[7]

static func path(a):
	var s=a.document.shapes[0]
	var points
	if Engine.is_editor_hint():
		var ink=a.overlay_paths.filter(func(r):return not r[2] and r[4]==0)
		assert(ink.size()==1,"Expected a single rendered stroke on "+a.name)
		points=ink[0][1]
	else:points=a.contour(s)
	return a.global_transform*s.matrix*points

static func nearest(chain,p):
	var best=Vector2.INF
	var distance=INF
	for i in range(1,chain.size()):
		var q=Geometry2D.get_closest_point_to_segment(p,chain[i-1],chain[i])
		if q.distance_squared_to(p)<distance:
			distance=q.distance_squared_to(p)
			best=q
	return best

static func sample(chain,fraction):
	var total=0.0
	for k in range(1,chain.size()):total+=chain[k-1].distance_to(chain[k])
	var remaining=total*clampf(fraction,0,1)
	for k in range(1,chain.size()):
		var length=chain[k-1].distance_to(chain[k])
		if remaining<=length and length>0:return chain[k-1].lerp(chain[k],remaining/length)
		remaining-=length
	return chain[-1]

static func closest_pair(one,two):
	var gap=INF
	var points=[]
	for p in one:
		var q=nearest(two,p)
		if p.distance_to(q)<gap:
			points=[p,q]
			gap=p.distance_to(q)
	for q in two:
		var p=nearest(one,q)
		if p.distance_to(q)<gap:
			points=[p,q]
			gap=p.distance_to(q)
	return points

static func rest(a,idx):
	var s=a.document.shapes[0]
	return a.global_transform*s.matrix*s.curve.get_point_position(idx)

static func contact(a,stem):
	var line=path(a)
	var guide=path(stem)
	var result=[]
	var wanted=Vector2.ZERO
	match str(a.name):
		"Fixed":
			wanted=rest(stem,8)
		"Ribbon":
			# Check the entire shared segment, including both ends and the
			# material direction, not just two shapes crossing somewhere.
			var lo=rest(stem,7)
			var hi=rest(stem,6)
			# This authored ribbon uses a straight edge with no inserted marks.
			# Check orientation as well as overlap; a reversed or crossing edge fails.
			assert(line.size()==8)
			for k in 17:
				var fraction=float(k)/16.0
				result.append([line[2].lerp(line[3],fraction),lo.lerp(hi,fraction)])
			return result
		"Travel":
			wanted=sample(guide,a.slide_position*0.01)
		"Zone":
			var point=rest(a,0)
			wanted=point if Geometry2D.is_point_in_polygon(point,guide) else nearest(guide,point)
		"Nearest":
			wanted=nearest(guide,rest(a,0))
		"Triangle":
			var mesh=stem.skin_owner()
			var anchor=a.effects.slide.mesh_anchor
			for i in 3:
				wanted+=(mesh.global_transform*mesh.field.posed[anchor.face[i]])*anchor.bary[i]
		"Bud":
			return [closest_pair(line,guide)]
		_:assert(false,"Unknown contact "+str(a.name))
	return [[line[0],wanted]]

static func similar(a,b):
	return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))<=COLOR_EPS

# The nearest authored ink sample must be close to the ideal contact.
# Also measure any visible gap between authored stroke and support colours
# in a small neighbourhood. Pixel centres are at half-integer coordinates.
static func visible(image,at,ink,outline,fill):
	var source=[]
	var support=[]
	var distance=INF
	var center=Vector2i(at.floor())
	for x in range(-13,14):
		for y in range(-13,14):
			var q=center+Vector2i(x,y)
			if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(q):continue
			var c=image.get_pixelv(q)
			if similar(c,ink):
				distance=minf(distance,(Vector2(q)+Vector2(0.5,0.5)).distance_to(at))
				source.append(Vector2(q))
			if similar(c,outline) or similar(c,fill):support.append(Vector2(q))
	var gap=INF
	for a in source:
		for b in support:
			gap=minf(gap,a.distance_to(b))
			if gap==1:break
		if gap==1:break
	return Vector2(distance,maxf(0,gap-1))

static func check(a,stem,image,screen,label):
	var geometry=0.0
	var pixels=Vector2.ZERO
	var samples=contact(a,stem)
	var target=stem.document.shapes[0]
	for k in samples.size():
		var pair=samples[k]
		geometry=maxf(geometry,pair[0].distance_to(pair[1]))
		if image:
			var measurement=visible(image,screen*pair[1],a.document.shapes[0].stroke,target.stroke,target.fill)
			pixels=pixels.max(measurement)
	var info=[label,a.name,"world gap",geometry]
	if image:info.append_array(["ink px",pixels.x,"paper gap px",pixels.y])
	print("MEASURE Q05 ",info)
	assert(geometry<=EPS and pixels.x<=PIXELS and pixels.y<=EDGE_PIXELS,str(info))
	return geometry<=EPS and pixels.x<=PIXELS and pixels.y<=EDGE_PIXELS
