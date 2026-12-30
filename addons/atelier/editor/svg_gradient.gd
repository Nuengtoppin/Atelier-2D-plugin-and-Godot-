@tool
extends RefCounted
## Resolve only local paint servers. A href chain inherits attributes and
## the first complete stop list, in source order, per SVG paint semantics.
const Paint=preload("../runtime/svg_paint.gd")
const L10n=preload("localization.gd")

static func read(reader,value:String,viewport:Vector2,current:String):
	var match_ref=RegEx.create_from_string("^url\\(\\s*['\"]?#([^)'\":\\s]+)['\"]?\\s*\\)$").search(value.strip_edges())
	if not match_ref:
		reader.error=L10n.pair("Недопустимая ссылка на градиент","Invalid gradient reference")+" · "+value
		return null
	var id=match_ref.get_string(1)
	var visited={}
	var attrs={}
	var children=[]
	var tag=""
	while id!="":
		var node=reader.ids.get(id,{})
		if node.get("tag","") not in ["linearGradient","radialGradient"] or visited.has(id) or visited.size()>=32:
			reader.error=L10n.pair("Неизвестный или циклический градиент","Unknown or circular gradient")+" · "+id
			return null
		visited[id]=true
		if tag=="":tag=node.tag
		attrs.merge(reader.inline_style(node.attrs),false)
		if children.is_empty():children=node.children.filter(func(child):return child.tag=="stop")
		var ref=node.attrs.get("href",node.attrs.get("xlink:href",""))
		if ref!="" and not ref.begins_with("#"):
			reader.error=L10n.pair("Внешний градиент запрещён","External gradient blocked")
			return null
		id=ref.trim_prefix("#")
	if children.is_empty() or children.size()>1024:
		reader.error=L10n.pair("Требуется 1–1024 точки градиента","Expected 1–1024 gradient stops")+" · "+value
		return null
	var colors=PackedColorArray()
	var offsets=PackedFloat32Array()
	var offset=0.0
	for child in children:
		var props=reader.inline_style(child.attrs)
		var color=reader._paint(props.get("stop-color","black"),props.get("color",attrs.get("color",current)))
		color.a*=reader._fraction(props.get("stop-opacity","1"),"stop-opacity",value)
		offset=maxf(offset,reader._fraction(props.get("offset","0"),"offset",value))
		if reader.error!="":return null
		offsets.append(offset)
		colors.append(color)
	var paint=Paint.new()
	var gradient=Gradient.new()
	gradient.offsets=offsets
	gradient.colors=colors
	if attrs.get("color-interpolation","sRGB")=="linearRGB":gradient.interpolation_color_space=Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB
	paint.stops=gradient
	if attrs.has("data-atelier-falloff"):restore_profile(paint,attrs,children)
	paint.resource_name=match_ref.get_string(1)
	if attrs.get("gradientUnits","objectBoundingBox") not in ["objectBoundingBox","userSpaceOnUse"]:
		reader.error="gradientUnits · "+value
		return null
	paint.object_bounds=attrs.get("gradientUnits","objectBoundingBox")=="objectBoundingBox"
	var basis=Vector2.ONE if paint.object_bounds else viewport
	if attrs.has("gradientTransform"):paint.transform=reader._transform(attrs.gradientTransform)
	if reader.error!="":return null
	match attrs.get("spreadMethod","pad"):
		"pad":paint.spread=Paint.Spread.PAD
		"repeat":paint.spread=Paint.Spread.REPEAT
		"reflect":paint.spread=Paint.Spread.REFLECT
		_:reader.error="spreadMethod · "+value
	if tag=="linearGradient":
		paint.start=point(reader,attrs.get("x1","0%"),attrs.get("y1","0%"),basis,paint.object_bounds)
		paint.end=point(reader,attrs.get("x2","100%"),attrs.get("y2","0%"),basis,paint.object_bounds)
	else:
		paint.kind=Paint.Kind.RADIAL
		paint.start=point(reader,attrs.get("cx","50%"),attrs.get("cy","50%"),basis,paint.object_bounds)
		paint.end=point(reader,attrs.get("fx",attrs.get("cx","50%")),attrs.get("fy",attrs.get("cy","50%")),basis,paint.object_bounds)
		paint.radius=distance(reader,attrs.get("r","50%"),basis.length()/sqrt(2.0),paint.object_bounds)
		if paint.radius<0.0 or distance(reader,attrs.get("fr","0"),basis.length()/sqrt(2.0),paint.object_bounds)!=0.0:
			reader.error=L10n.pair("Неподдерживаемый радиус r/fr","Unsupported gradient radius r/fr")+" · "+value
	if not paint.start.is_finite() or not paint.end.is_finite() or not is_finite(paint.radius):
		reader.error=L10n.pair("Координата градиента вне диапазона","Gradient coordinate out of range")+" · "+value
	return paint if reader.error=="" else null

# Keep all standard stops if metadata is missing, stale or malformed. An
# external edit to even an intermediate SVG sample must not be discarded.
static func restore_profile(paint,attrs,children):
	var profile=attrs.get("data-atelier-falloff")
	if profile not in ["smooth","gaussian"]:return
	var candidate=Paint.new()
	candidate.falloff=Paint.Falloff.Mode.SMOOTH
	if profile=="gaussian":
		var raw=attrs.get("data-atelier-sigma","")
		if not raw.is_valid_float() or raw.to_float()<0.1 or raw.to_float()>1.0:return
		candidate.falloff=Paint.Falloff.Mode.GAUSSIAN
		candidate.sigma=raw.to_float()
	var offsets=PackedFloat32Array()
	var colors=PackedColorArray()
	for i in children.size():
		if children[i].attrs.get("data-atelier-anchor","")!="1":continue
		offsets.append(paint.stops.get_offset(i))
		colors.append(paint.stops.get_color(i))
	if offsets.size()<2:return
	candidate.stops=Gradient.new()
	candidate.stops.offsets=offsets
	candidate.stops.colors=colors
	candidate.stops.interpolation_color_space=paint.stops.interpolation_color_space
	if candidate.ramp_size()!=children.size():return
	var standard=candidate.ramp()
	for i in children.size():
		if not is_equal_approx(standard.get_offset(i),paint.stops.get_offset(i)):return
		var a=standard.get_color(i)
		var b=paint.stops.get_color(i)
		if a.to_html(false)!=b.to_html(false) or not is_equal_approx(a.a,b.a):return
	paint.stops=candidate.stops
	paint.falloff=candidate.falloff
	paint.sigma=candidate.sigma

static func point(reader,x:String,y:String,basis:Vector2,relative:bool)->Vector2:
	return Vector2(distance(reader,x,basis.x,relative),distance(reader,y,basis.y,relative))

static func distance(reader,raw:String,basis:float,relative:bool)->float:
	var value=raw.strip_edges()
	if value.ends_with("%"):
		value=value.trim_suffix("%")
		if value.is_valid_float() and is_finite(float(value)):return float(value)*basis*0.01
	if relative and not value.is_valid_float():
		reader.error=L10n.pair("Координата градиента","Gradient coordinate")+" · "+raw
		return 0.0
	return reader._length(raw,"gradient")
