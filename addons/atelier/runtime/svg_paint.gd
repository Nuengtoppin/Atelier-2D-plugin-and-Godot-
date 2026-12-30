@tool
extends Resource
## Editable SVG paint server. Coordinates stay in the source path's local
## space. Texture caches belong to the renderer and never enter a scene.
const Falloff=preload("paint_falloff.gd")
enum Kind { LINEAR, RADIAL }
enum Spread { PAD, REFLECT, REPEAT }
@export var stops:Gradient:
	set(value):
		if stops and stops.changed.is_connected(invalidate):stops.changed.disconnect(invalidate)
		stops=value
		if stops:stops.changed.connect(invalidate)
		invalidate()
@export var kind:Kind=Kind.LINEAR:
	set(value):
		kind=value
		invalidate()
@export var object_bounds:=true:
	set(value):
		object_bounds=value
		invalidate()
@export var transform:=Transform2D.IDENTITY:
	set(value):
		transform=value
		invalidate()
## Start point for a line or center of the outer circle.
@export var start:=Vector2.ZERO:
	set(value):
		start=value
		invalidate()
## End point for a line or focal point of a radial gradient.
@export var end:=Vector2.RIGHT:
	set(value):
		end=value
		invalidate()
@export_range(0,10000,0.0001,"or_greater") var radius:=0.5:
	set(value):
		radius=value
		invalidate()
@export var spread:Spread=Spread.PAD:
	set(value):
		spread=value
		invalidate()

## Easing is local to each interval, independent of geometry and color space.
@export var falloff:Falloff.Mode=Falloff.Mode.LINEAR:
	set(value):
		falloff=value
		invalidate()
## Gaussian standard deviation, as a fraction of the interval.
@export_range(0.1,1.0,0.01) var sigma:float=Falloff.DEFAULT_SIGMA:
	set(value):
		sigma=Falloff.width(value)
		invalidate()

var textures:Dictionary={}
var _ramp:Gradient

func invalidate():
	_ramp=null
	textures.clear()
	emit_changed()

func signature()->Array:
	if not stops:return []
	var result=[kind,object_bounds,transform,start,end,radius,spread,
		Array(stops.offsets),Array(stops.colors),stops.interpolation_mode,stops.interpolation_color_space]
	# Keep signatures of existing SVG imports byte-for-byte compatible.
	if falloff!=Falloff.Mode.LINEAR:result.append(falloff)
	if falloff==Falloff.Mode.GAUSSIAN:result.append(sigma)
	return result

func sample(t:float)->Color:
	if falloff!=Falloff.Mode.LINEAR:
		var i=stops.offsets.bsearch(t)
		if i>0 and i<stops.get_point_count():
			var lo=stops.get_offset(i-1)
			var hi=stops.get_offset(i)
			if lo<t and t<hi:
				t=lerpf(lo,hi,Falloff.weight((t-lo)/(hi-lo),falloff,sigma))
	# Native interpolation preserves the chosen color space and straight alpha.
	return stops.sample(t)

# Keep the approximation error under 0.002 in normalized progress.
func _steps()->int:
	return 24 if falloff==Falloff.Mode.SMOOTH else maxi(24,ceili(10.0/sigma))

# Check SVG limits and untrusted metadata before allocating the dense ramp.
func ramp_size()->int:
	var count=stops.get_point_count()
	if falloff==Falloff.Mode.LINEAR:return count
	var extra=_steps()-1
	for i in range(1,count):
		if stops.get_offset(i)>stops.get_offset(i-1):count+=extra
	return count

# The native gradient textures, toolbar and standard SVG stops share this
# piecewise-linear approximation. Never bake it back into the editable stops.
func ramp()->Gradient:
	if falloff==Falloff.Mode.LINEAR or stops.get_point_count()<2:return stops
	if _ramp:return _ramp
	var steps=_steps()
	var offsets=PackedFloat32Array()
	var colors=PackedColorArray()
	for i in stops.get_point_count():
		var hi=stops.get_offset(i)
		if i>0:
			var lo=stops.get_offset(i-1)
			if hi>lo:
				for j in range(1,steps):
					var u=float(j)/steps
					offsets.append(lerpf(lo,hi,u))
					colors.append(stops.sample(lerpf(lo,hi,Falloff.weight(u,falloff,sigma))))
		offsets.append(hi)
		colors.append(stops.get_color(i))
	_ramp=Gradient.new()
	_ramp.offsets=offsets
	_ramp.colors=colors
	_ramp.interpolation_color_space=stops.interpolation_color_space
	return _ramp

func mapping(bounds:Rect2)->Transform2D:
	var frame=transform
	if object_bounds:
		frame=Transform2D(Vector2(bounds.size.x,0),Vector2(0,bounds.size.y),bounds.position)*frame
	var line=end-start
	if absf(frame.determinant())<0.000000000001 or (line.is_zero_approx() if kind==Kind.LINEAR else radius<=0.0):
		# SVG specifies the final stop for a degenerate vector or radius.
		return Transform2D(Vector2.ZERO,Vector2.ZERO,Vector2.ONE)
	if kind==Kind.LINEAR:
		return (frame*Transform2D(line,-line.orthogonal(),start)).affine_inverse()
	return (frame*Transform2D(Vector2(radius,0),Vector2(0,radius),start)).affine_inverse()

# A radial SVG with a displaced focal point has non-concentric isocircles.
# Evaluate |p - (1-t)f| = t in normalized coordinates. The result remains
# radial under arbitrary affine gradientTransform, including reflections.
static func radial_t(p:Vector2,f:Vector2)->float:
	var offset=p-f
	var dot=offset.dot(f)
	var den=maxf(0.000001,1.0-f.length_squared())
	return (dot+sqrt(dot*dot+den*offset.length_squared()))/den

func texture(span:int)->Texture2D:
	# Several paths can share one server. Keep each active repeat span alive
	# while CanvasItem commands refer to its RID, including antialias strips.
	if textures.has(span):return textures[span]
	var cache:Texture2D
	var colors=ramp()
	if kind==Kind.LINEAR and spread==Spread.PAD:
		var linear=GradientTexture1D.new()
		linear.width=1024
		linear.gradient=colors
		cache=linear
	elif kind==Kind.LINEAR or start==end or radius<=0.0:
		var field=GradientTexture2D.new()
		field.width=512 if kind==Kind.RADIAL else 2048
		field.height=512 if kind==Kind.RADIAL else 2
		field.fill=GradientTexture2D.FILL_RADIAL if kind==Kind.RADIAL else GradientTexture2D.FILL_LINEAR
		field.fill_from=Vector2(0.5,0.5)
		field.fill_to=field.fill_from+Vector2(0.5/float(span),0)
		if spread==Spread.REFLECT:field.repeat=GradientTexture2D.REPEAT_MIRROR
		elif spread==Spread.REPEAT:field.repeat=GradientTexture2D.REPEAT
		field.gradient=colors
		cache=field
	else:
		var focus=((end-start)/radius).limit_length(0.99999)
		const SIDE=384
		var field=Image.create_empty(SIDE,SIDE,false,Image.FORMAT_RGBA8)
		for y in SIDE:
			for x in SIDE:
				var p=(Vector2(x+0.5,y+0.5)*(2.0/SIDE)-Vector2.ONE)*span
				var t=radial_t(p,focus)
				if spread==Spread.REFLECT:t=pingpong(t,1.0)
				elif spread==Spread.REPEAT:t=fposmod(t,1.0)
				field.set_pixel(x,y,colors.sample(clampf(t,0.0,1.0)))
		cache=ImageTexture.create_from_image(field)
	textures[span]=cache
	return cache

func coordinates(points:PackedVector2Array,bounds:Rect2)->Dictionary:
	var uv=mapping(bounds)*points
	var reach=1
	if spread!=Spread.PAD:
		for p in uv:
			var extent=absf(p.x) if kind==Kind.LINEAR else maxf(absf(p.x),absf(p.y))
			reach=maxi(reach,ceili(minf(extent,1000000.0)))
		# Power-of-two buckets cap cache growth when deformations alter bounds.
		reach=nearest_po2(reach)
	if kind==Kind.LINEAR and spread==Spread.PAD:
		for i in uv.size():uv[i]=Vector2(uv[i].x,0.5)
	else:
		for i in uv.size():uv[i]=uv[i]*(0.5/reach)+Vector2(0.5,0.5)
	return {"uv":uv,"texture":texture(reach)}
