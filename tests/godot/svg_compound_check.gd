extends SceneTree
const Art=preload("res://addons/atelier/runtime/art.gd")
const Manifest=preload("res://addons/atelier/editor/svg_manifest.gd")
const Reader=preload("res://addons/atelier/editor/importer.gd")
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

func run():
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
