@tool
extends Resource
## Editable SVG paint server. Coordinates stay in the source path's local
## space. Texture caches belong to the renderer and never enter a scene.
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

var textures:Dictionary={}

func invalidate():
	textures.clear()
	emit_changed()

func signature()->Array:
	return [kind,object_bounds,transform,start,end,radius,spread,
		Array(stops.offsets),Array(stops.colors),stops.interpolation_mode,stops.interpolation_color_space] if stops else []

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
	if kind==Kind.LINEAR and spread==Spread.PAD:
		var linear=GradientTexture1D.new()
		linear.width=1024
		linear.gradient=stops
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
		field.gradient=stops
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
				field.set_pixel(x,y,stops.sample(clampf(t,0.0,1.0)))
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
