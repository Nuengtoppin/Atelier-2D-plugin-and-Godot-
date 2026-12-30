extends SceneTree
const Art=preload("res://addons/atelier/runtime/art.gd")
const Manifest=preload("res://addons/atelier/editor/svg_manifest.gd")
const Reader=preload("res://addons/atelier/editor/importer.gd")
const Paint=preload("res://addons/atelier/runtime/svg_paint.gd")
const Falloff=preload("res://addons/atelier/runtime/paint_falloff.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+msg)
func _initialize():
	run.call_deferred()
func write_svg(name:String,body:String)->String:
	var path="user://atelier_svg_"+name+".svg"
	var f=FileAccess.open(path,FileAccess.WRITE)
	f.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">'+body+'</svg>')
	f.close()
	return path
func covered(s,at:Vector2)->bool:
	var art=Art.new()
	art.document={"shapes":[s]}
	var ink=art.compound_ink(s,art.contour(s),art.subpaths(s))
	art.free()
	if ink.is_empty():return false
	for i in range(0,ink.indices.size(),3):
		var tri=PackedVector2Array([ink.points[ink.indices[i]],ink.points[ink.indices[i+1]],ink.points[ink.indices[i+2]]])
		if Geometry2D.is_point_in_polygon(at,tri):return true
	return false

func falloff_checks():
	var ok=true
	for mode in Falloff.Mode.values():
		for sigma in [0.1,0.4,1.0]:
			var prev=Falloff.weight(-1.0,mode,sigma)
			ok=ok and prev==0.0
			for i in range(1,101):
				var w=Falloff.weight(i*0.01,mode,sigma)
				ok=ok and w>=prev and w<=1.0
				prev=w
			ok=ok and prev==1.0
	check(ok and is_equal_approx(Falloff.weight(0.25,Falloff.Mode.SMOOTH),0.15625) and is_equal_approx(Falloff.weight(0.5,Falloff.Mode.GAUSSIAN,0.5),0.45505423),"Normalized, monotone falloff with exact endpoints")
	var src=write_svg("shared",'<defs><linearGradient id="g"><stop offset="0" stop-color="#f00" stop-opacity="0"/><stop offset=".25" stop-color="#00f"/><stop offset="1" stop-color="#0f0" stop-opacity=".25"/></linearGradient></defs><rect width="30" height="30" fill="url(#g)" stroke="url(#g)"/>')
	var s=Reader.new().read(src).shapes[0]
	var paint=s.fill_gradient
	var old=paint.signature()
	check(paint==s.stroke_gradient and paint.ramp()==paint.stops and old.size()==11,"Ordinary SVG keeps shared paint, native ramp and legacy signature")
	paint.falloff=Falloff.Mode.GAUSSIAN
	paint.sigma=0.5
	var ramp=paint.ramp()
	var first=paint.sample(0.125)
	var second=paint.sample(0.625)
	check(old!=paint.signature() and paint.sample(0.25)==Color.BLUE and is_equal_approx(first.b,0.45505423) and is_equal_approx(first.a,first.b) and is_equal_approx(second.g,first.b) and is_equal_approx(second.a,1-0.75*first.b),"Nonuniform gaps preserve the anchor and interpolate straight RGB and alpha")
	paint.sigma=0.1
	var unique=paint.duplicate(true)
	unique.stops.set_color(1,Color.WHITE)
	check(paint.ramp()!=ramp and s.stroke_gradient.sigma==0.1 and paint.sample(0.25)==Color.BLUE and unique.sample(0.25)==Color.WHITE,"Profile invalidation, shared edits and independent copies")
	var error=0.0
	for i in 1001:
		var u=i/1000.0
		var c=paint.sample(u)-paint.ramp().sample(u)
		error=maxf(error,maxf(maxf(absf(c.r),absf(c.b)),maxf(absf(c.g),absf(c.a))))
	check(error<0.002 and paint.stops.get_point_count()==3,"Dense ramp follows narrow Gaussian without baking editable stops")
	var motion=preload("res://addons/atelier/runtime/line_motion.gd")
	unique.sigma=0.7
	var tween=motion.paint(paint,unique,0.5)
	check(tween.falloff==Falloff.Mode.GAUSSIAN and is_equal_approx(tween.sigma,0.4),"Line keys interpolate Gaussian width")
	unique.stops.add_point(0.7,Color.GREEN)
	tween=motion.paint(paint,unique,0.5)
	check(tween.falloff==Falloff.Mode.LINEAR and tween.sample(0.125).is_equal_approx(paint.sample(0.125).lerp(unique.sample(0.125),0.5)),"Unequal stop counts include both keyed profiles exactly once")
	var writer=preload("res://addons/atelier/editor/svg_writer.gd").new()
	var fill=writer.paint("fill",Color.WHITE,paint,Color.WHITE)
	var stroke=writer.paint("stroke",Color(Color.WHITE,0.7),paint,Color.WHITE)
	var rect='</defs><rect width="30" height="30" '+fill+" "+stroke+'/>'
	var shared=Reader.new().read(write_svg("server","<defs>"+"".join(writer.definitions)+rect)).shapes[0]
	check(shared.fill_gradient==shared.stroke_gradient and shared.fill_gradient.stops.get_point_count()==3 and is_equal_approx(shared.stroke.a,0.7),"SVG roundtrip keeps shared servers and separate channel opacities")
	writer.definitions[2]='<stop offset="%s" stop-color="#ff00ff"/>'%paint.ramp().get_offset(1)
	var external=Reader.new().read(write_svg("external","<defs>"+"".join(writer.definitions)+rect)).shapes[0].fill_gradient
	check(external.falloff==Falloff.Mode.LINEAR and external.stops.get_color(1)==Color.MAGENTA,"External SVG sample edits take precedence over stale metadata")
	paint.stops.add_point(0.25,Color.BLACK)
	check(paint.ramp().offsets.count(0.25)==2 and paint.sample(0.25)==paint.stops.sample(0.25),"Coincident stops do not divide by zero")

# Exercise the real fill dispatch, including the case where native triangles
# exist but overlap. Sum absolute areas to catch duplicate translucent passes.
class FillSink:
	var mesh={}
	var simple=false
	func paint_mesh(ink,_color,_gradient,_bounds):mesh=ink
	func draw_colored_polygon(_points,_color):simple=true

func mesh_area(ink)->float:
	var area=0.0
	if ink.is_empty():return area
	for i in range(0,ink.indices.size(),3):
		var a=ink.points[ink.indices[i]]
		var b=ink.points[ink.indices[i+1]]
		var c=ink.points[ink.indices[i+2]]
		area+=absf((b-a).cross(c-a))*0.5
	return area

func static_checks():
	var art=Art.new()
	var s=Art.Shape.new()
	s.closed=true
	s.fill=Color(1,0,0,0.5)
	var a=Vector2.ZERO
	var b=Vector2(100,0)
	var c=Vector2(100,100)
	var d=Vector2(0,100)
	var loop=PackedVector2Array([a,c,b,d])
	for row in [
		[loop,5000.0,"opposite winding lobes"],
		[[a,b,c,d,a,b,c,d],10000.0,"double trace paints once"],
		[[a,b,c,d,a,-b,-c,-d],20000.0,"corner contact"],
		[[a,b,c,d,a,Vector2(100,0.001),Vector2(100,100.001),Vector2(0,100.001)],10000.1,"near coincidence"]
	]:
		var sink=FillSink.new()
		var poly=PackedVector2Array(row[0])
		art._draw_fill(sink,s,poly,[],0,true)
		check(not sink.simple and absf(mesh_area(sink.mesh)-row[1])<0.02,"Static fill: "+row[2]+" area="+str(mesh_area(sink.mesh)))
	var lap=PackedVector2Array([a,b,c,d,a,b,c,d])
	var cached=art.fill_entry(0,lap)
	s.even_odd=true
	check(art.winding_fill(s,lap,cached.indices,cached) and art.compound_ink(s,lap,[],cached).is_empty(),"Evenodd cancels a double trace")
	s.even_odd=false
	check(mesh_area(art.compound_ink(s,lap,[],cached))==10000.0,"Nonzero re-evaluates the same cached geometry")
	var outer=PackedVector2Array([a,b,c,d])
	var holes=[PackedVector2Array([Vector2(20,20),Vector2(60,20),Vector2(60,60),Vector2(20,60)])]
	var rings=art.fill_entry(0,outer,holes)
	s.even_odd=true
	var punched=art.compound_ink(s,outer,holes,rings)
	check(mesh_area(punched)==8400 and is_same(punched,art.compound_ink(s,outer,holes,art.fill_entry(0,outer,holes))),"Same posed contours reuse the editor mesh")
	s.even_odd=false
	check(mesh_area(art.compound_ink(s,outer,holes,rings))==10000,"Winding change invalidates the compound fill")
	s.even_odd=true
	holes[0][1].x=80
	var moved=art.fill_entry(0,outer,holes)
	check(moved!=rings and mesh_area(art.compound_ink(s,outer,holes,moved))==8000,"Moving only a hole replaces the fill mesh")
	s.even_odd=false
	var plain=FillSink.new()
	art._draw_fill(plain,s,PackedVector2Array([a,b,c,d]),[],0,true)
	check(plain.simple and plain.mesh.is_empty(),"Unfolded path resumes native fill")
	var bone=Bone2D.new()
	art.driver=bone
	var guarded=FillSink.new()
	art._draw_fill(guarded,s,loop,[],0,true)
	check(guarded.mesh.is_empty() and art.overlay_failed_fills.has(0),"Bound path retains the failed-fill guard")
	art.driver=null
	bone.free()
	art.free()

func run():
	static_checks()
	falloff_checks()
	var reader=Reader.new()
	var path=write_svg("independent",'<path id="parts" fill="#3499aa" d="M 5 5 L 20 5 L 20 20 L 5 20 Z M 50 50 L 65 50 L 65 65 L 50 65 Z"/>')
	var doc=reader.read(path)
	check(not doc.is_empty(),"Independent filled compound path accepted: "+reader.error)
	if not doc.is_empty():
		check(doc.shapes.size()==2 and doc.shapes[0].svg_id=="parts__1" and doc.shapes[1].svg_id=="parts__2","Deterministic derived IDs and independent fills")
		var warnings=reader.warnings.duplicate()
		var second=reader.read(path,doc)
		check(not second.is_empty() and reader.same_relink_warnings(warnings),"Identical source warnings permit relink")
		if not second.is_empty():check(doc.shapes[0].point_ids==second.shapes[0].point_ids,"Re-read preserves point IDs")
	var overlap=write_svg("overlap",'<path id="overlap" fill="#3499aa" d="M 5 5 L 30 5 L 30 30 L 5 30 Z M 15 15 L 45 15 L 45 45 L 15 45 Z"/>')
	doc=reader.read(overlap)
	check(not doc.is_empty() and doc.shapes.size()==1 and covered(doc.shapes[0],Vector2(23,21)),"Nonzero overlap filled once")
	var hole=write_svg("hole",'<path id="hole" fill-rule="evenodd" d="M 5 5 L 90 5 L 90 90 L 5 90 Z M 30 30 L 50 30 L 50 50 L 30 50 Z"/>')
	doc=reader.read(hole)
	check(not doc.is_empty() and covered(doc.shapes[0],Vector2(13,17)) and not covered(doc.shapes[0],Vector2(37,39)),"Even-odd hole remains transparent")
	if doc:
		var layer=Art.new()
		Manifest.register_shape(Manifest.create(hole,doc),layer,doc.shapes[0])
		check(layer.document.shapes.size()==2 and layer.document.shapes[1].point_ids.size()==4,"Hole is a selectable path with stable editable anchors")
		var detail=layer.document.shapes[1]
		detail.curve.set_point_position(0,Vector2(32,29))
		check(layer.subpaths(layer.document.shapes[0])[0][0]==Vector2(32,29),"Editing a hole changes the rendered subpath")
		layer.free()
	var relative=write_svg("relative",'<path id="relative" fill="none" stroke="#111" d="M 2 2 L 10 10 m 15 0 l 5 5"/>')
	doc=reader.read(relative)
	check(not doc.is_empty() and doc.shapes[0].compound_curves[0].get_point_position(0)==Vector2(25,10),"Relative move uses the previous subpath endpoint")
	var gradient=write_svg("gradient",'<defs><linearGradient id="g"><stop offset="0" stop-color="#f00"/><stop offset="1" stop-color="#00f"/></linearGradient></defs><rect id="grad" x="5" y="5" width="70" height="70" fill="url(#g)"/>')
	doc=reader.read(gradient)
	check(not doc.is_empty() and doc.shapes[0].fill_gradient.stops.sample(0.5).is_equal_approx(Color(0.5,0,0.5,1)),"Editable linear gradient stops preserved")
	var complex=write_svg("complex",'''<defs>
	<linearGradient id="colors"><stop offset="0" style="stop-color:#ff0000;stop-opacity:50%"/><stop offset="100%" stop-color="#0000ff"/></linearGradient>
	<radialGradient id="rad" href="#colors" gradientTransform="translate(2 3) scale(2)" cx="16" cy="16" r="8" fx="12" gradientUnits="userSpaceOnUse"/>
	<symbol id="tile" overflow="visible" viewBox="0 0 40 40"><path id="face" fill="url(#rad)" fill-opacity="0.8" stroke="url(#colors)" stroke-opacity="0.4" d="M0 0H40V40H0Z"/></symbol>
	<g id="pair"><use id="left" href="#tile" width="80" height="80"/></g></defs>
	<g id="outer" transform="translate(3 2)"><use id="copy" href="#pair" x="5"/></g>''')
	doc=reader.read(complex)
	check(not doc.is_empty(),"Local href, referenced stops, nested use and symbol: "+reader.error)
	if doc:
		var s=doc.shapes[0]
		var paint=s.fill_gradient
		check(s.matrix*Vector2(20,20)==Vector2(48,42) and paint.mapping(Rect2())*Vector2(34,35)==Vector2.ZERO,"Viewport, nested group and gradient transforms")
		check(paint.end==Vector2(12,16) and paint.stops.get_color(0).a==0.5 and is_equal_approx(s.fill.a,0.8) and is_equal_approx(s.stroke.a,0.4),"Independent stop, stroke and fill opacity")
		var art=Art.new()
		var meta=Manifest.create(complex,doc)
		Manifest.register_shape(meta,art,s)
		var rev=art.motion_version
		art.fill_gradient.stops.set_color(1,Color.GREEN)
		s.curve.set_point_position(1,Vector2(44,0))
		check(art.motion_version>rev and not Manifest.Diff.equal(Manifest.Diff.signature(s).fill_gradient,meta.items[s.svg_id].base.fill_gradient),"Inspector stop edits invalidate renderer and source signature")
		var packed=PackedScene.new()
		var save="user://atelier_gradient_reopen.tscn"
		check(packed.pack(art)==OK and ResourceSaver.save(packed,save)==OK,"Save vector paint and edited point")
		art.free()
		var copy=ResourceLoader.load(save,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
		check(copy.fill_gradient.stops.get_color(1)==Color.GREEN and copy.stroke_gradient.stops.get_color(1)==Color.BLUE and copy.document.shapes[0].curve.get_point_position(1)==Vector2(44,0),"Reopen retains independent paints and point edit")
		copy.free()
	var symbols=write_svg("symbols",'''<defs>
	<symbol id="cell" viewBox="0 0 10 5" preserveAspectRatio="xMaxYMid meet"><rect id="square" width="3" height="4"/></symbol>
	</defs><use href="#cell" x="5" y="7" width="40" height="40"/><use href="#cell" x="50" width="40" height="40"/>''')
	doc=reader.read(symbols)
	check(not doc.is_empty() and doc.shapes.size()==2 and doc.shapes[0].matrix.origin==Vector2(5,17) and doc.shapes[1].matrix.origin==Vector2(50,10),"Repeated symbol use and default overflow within viewport")
	var outside=write_svg("overflow",'<rect id="off" x="-80" y="-50" width="45" height="22"/>')
	doc=reader.read(outside)
	check(not doc.is_empty() and doc.shapes[0].curve.get_point_position(0)==Vector2(-80,-50) and not reader.warnings.is_empty(),"Artwork beyond viewBox is preserved and diagnosed")
	var stroke=write_svg("stroke",'<rect id="stroke" x="20" y="20" width="20" height="20" opacity=".7" fill-opacity="25%"/>')
	doc=reader.read(stroke)
	check(not doc.is_empty() and doc.shapes[0].fill.a==0.25 and is_equal_approx(doc.shape_opacity.stroke,0.7),"Object opacity is independent of fill opacity")
	var effects=write_svg("effects",'<g id="shade" opacity="0.4"><rect id="a" width="20" height="15"/><rect id="b" width="12" height="8" filter="url(#blur)"/></g>')
	check(reader.read(effects).is_empty(),"Unsupported composition requires explicit choice")
	doc=reader.read_partial(effects)
	check(not doc.is_empty() and doc.shapes.size()==2 and is_equal_approx(doc.group_opacity["/shade"],0.4) and reader.warnings.size()==2,"Partial import reports group multiplication and omitted filter")
	var unsafe=write_svg("unsafe",'<rect width="20" height="20"/><use href="https://invalid.example/a.svg#part"/>')
	check(reader.read_partial(unsafe).is_empty(),"External references blocked even in partial mode")
	var cyclic=write_svg("cycle",'<defs><linearGradient id="a" href="#b"/><linearGradient id="b" href="#a"/></defs><rect width="22" height="21" fill="url(#a)"/>')
	check(reader.read(cyclic).is_empty(),"Cyclic paint references rejected")
	var caps=write_svg("caps",'<path id="line" fill="none" stroke="#111" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M 2 2 L 10 10"/>')
	TranslationServer.set_locale("ru")
	var a=reader.read(caps)
	var russian=reader.warnings.duplicate()
	TranslationServer.set_locale("en")
	var b=reader.read(caps)
	check(not a.is_empty() and not b.is_empty() and reader.same_relink_warnings(russian),"RU/EN cap and join warnings preserve relink identity")
	if not a.is_empty() and not b.is_empty():
		check(a.shapes[0].line_style.get("join")=="round" and a.shapes[0].line_style.get("start",{}).get("cap")=="round" and b.shapes[0].line_style==a.shapes[0].line_style,"Ordinary SVG retains explicit cap/join, independent of locale")
	print("RESULT %d checks, %d failed" % [checks,failures])
	quit(1 if failures>0 else 0)
