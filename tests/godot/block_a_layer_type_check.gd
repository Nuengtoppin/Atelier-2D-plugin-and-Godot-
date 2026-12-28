extends SceneTree

# Classification is authored style metadata; no editor controls or raster
# rendering are needed to verify the shared layer/contour key.
const Icons=preload("res://addons/atelier/editor/layer_icons.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const ImageLayer=preload("res://addons/atelier/runtime/image_layer.gd")

func _initialize():check.call_deferred()

func path(id:String,count:int=3)->Shape:
	var s=Shape.new()
	s.svg_id=id
	s.curve=Curve2D.new()
	var points=[Vector2.ZERO,Vector2(30,0),Vector2(30,20)]
	for i in count:s.curve.add_point(points[i])
	s.fill=Color.TRANSPARENT
	s.stroke=Color.BLACK
	s.width=2.0
	return s

func check():
	var icons=Icons.new()
	var line=path("line")
	assert(icons.shape_kind(line)=="line")
	line.closed=true
	assert(icons.shape_kind(line)=="outline")
	line.fill=Color.WHITE
	assert(icons.shape_kind(line)=="both")
	line.stroke=Color.TRANSPARENT
	assert(icons.shape_kind(line)=="fill")
	line.ink_visible=false
	assert(icons.shape_kind(line)=="fill")
	line.fill=Color.TRANSPARENT
	assert(icons.shape_kind(line)=="empty")
	print("PASS Block A type: open/closed stroke, fill, both and hidden authored type")

	var two=path("two",2)
	two.fill=Color.WHITE
	assert(icons.shape_kind(two)=="line")
	two.curve.set_point_out(0,Vector2(5,15))
	assert(icons.shape_kind(two)=="both")
	print("PASS Block A type: two straight anchors cannot be filled; curved SVG path may be")

	var painted=path("paint")
	painted.closed=true
	painted.fill_gradient=Shape.SvgPaint.new()
	painted.fill_gradient.stops=Gradient.new()
	painted.fill_gradient.stops.colors=PackedColorArray([Color.TRANSPARENT,Color.WHITE])
	assert(icons.shape_kind(painted)=="outline") # base alpha disables fill
	painted.fill=Color.WHITE
	painted.fill_gradient.stops.colors=PackedColorArray([Color.TRANSPARENT,Color.TRANSPARENT])
	assert(icons.shape_kind(painted)=="outline") # all stops transparent
	painted.fill_gradient.stops.colors=PackedColorArray([Color.TRANSPARENT,Color.WHITE])
	assert(icons.shape_kind(painted)=="both")
	painted.stroke_gradient=Shape.SvgPaint.new()
	painted.stroke_gradient.stops=Gradient.new()
	painted.stroke_gradient.stops.colors=PackedColorArray([Color.TRANSPARENT,Color.TRANSPARENT])
	assert(icons.shape_kind(painted)=="fill")
	painted.stroke_gradient.stops.colors=PackedColorArray([Color.WHITE,Color.TRANSPARENT])
	painted.width=0.0
	assert(icons.shape_kind(painted)=="fill")
	painted.width=2.0
	assert(icons.shape_kind(painted)=="both")
	painted.stroke=Color.TRANSPARENT
	assert(icons.shape_kind(painted)=="fill")
	print("PASS Block A type: fill and stroke gradients obey channel alpha, stop alpha and width")

	var art=Art.new()
	var outline=path("inner")
	outline.closed=true
	art.document={"shapes":[line,painted]}
	assert(icons.kind(art)=="fill") # empty contour cannot force mixed
	art.document={"shapes":[line,painted,outline]}
	assert(icons.kind(art)=="mixed")
	painted.compound_owner=painted.svg_id
	outline.compound_owner=painted.svg_id
	art.document={"shapes":[painted,outline]}
	assert(icons.kind(art)=="fill") # secondary boundary uses its owner's paint
	var raster=Shape.new()
	raster.svg_id="raster"
	var image=Image.create_empty(2,2,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	raster.png=image.save_png_to_buffer()
	assert(icons.shape_kind(raster)=="bitmap")
	art.document={"shapes":[raster,painted,outline]}
	assert(icons.kind(art)=="mixed")
	art.document={"shapes":[raster]}
	assert(icons.kind(art)=="bitmap")
	art.document={"shapes":[]}
	assert(icons.kind(art)=="empty")
	art.free()
	var bitmap=ImageLayer.new()
	assert(icons.kind(bitmap)=="bitmap") # explicit native image layer
	bitmap.free()
	print("PASS Block A type: neutral layer aggregates real authored content, compound owner and raster")
	quit()
