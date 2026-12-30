extends SceneTree

const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const RenderCurve=preload("res://addons/atelier/runtime/render_curve.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

# Original renderer path and material-mark math, retained independently as a
# strict oracle. Raw path is sampled from the actual pose, not rest alone.
func reference(art,s,marks,xf:Transform2D)->PackedVector2Array:
	var c=art.pose_curve(s)
	var delta=art.offsets(s)
	if art.pose_draft.get("shape")==s and not art.pose_draft.delta.is_empty():
		delta=delta.duplicate()
		for i in art.pose_draft.delta:delta[i]+=art.pose_draft.delta[i]
	c=art.drawing_curve(art.keyform_curve(s,c,delta))
	var out:=PackedVector2Array()
	var n:int=c.point_count
	var close:bool=s.closed and c.get_point_position(0)!=c.get_point_position(n-1)
	for j in range(1,n+int(close)):
		var k:=j%n
		var a:Vector2=c.get_point_position(j-1)
		var d:Vector2=c.get_point_position(k)
		var part:=RenderCurve.segment(a,a+c.get_point_out(j-1),d+c.get_point_in(k),d,xf)
		if marks!=null:
			var lengths:=[0.0]
			for i in range(1,part.size()):lengths.append(lengths[-1]+part[i-1].distance_to(part[i]))
			for i in range(0 if out.is_empty() else 1,part.size()):marks.append(j-1+float(lengths[i])/maxf(float(lengths[-1]),0.000001))
		if not delta[j-1].is_zero_approx() or not delta[k].is_zero_approx():part=Param.displace(part,delta[j-1],delta[k])
		if not out.is_empty():part.remove_at(0)
		out.append_array(part)
	if s.closed and out.size()>1:out[-1]=out[0]
	return out

func make_shape():
	var s=Shape.new()
	s.svg_id="Render-cache"
	s.curve=Curve2D.new()
	s.width=12.0
	s.stroke=Color(0.1,0.6,0.8,0.8)
	for i in 96:
		var p=Vector2(i*12.0,sin(i*0.4)*32.0)
		var a=Vector2(-5.0,cos(i*0.4)*9.0) if i%4!=0 else Vector2.ZERO
		var b=Vector2(7.0,sin(i*0.7)*11.0) if i%5!=0 else Vector2.ZERO
		s.curve.add_point(p,a,b)
	s.ensure_ids()
	s.line_style={"end":{"cap":"taper","length":25.0}}
	return s

func compare(art,s,xf:Transform2D):
	assert(art.can_refine(s))
	var expected_marks=[]
	var expected=reference(art,s,expected_marks,xf)
	var actual_marks=[]
	var actual=art.rendered_contour(s,actual_marks,xf)
	assert(actual==expected and actual_marks==expected_marks)
	actual_marks=[]
	assert(art.rendered_contour(s,actual_marks,xf)==expected and actual_marks==expected_marks)
	assert(art.rendered_contour(s,null,xf)==expected)
	return expected

class ContourSink:
	var paths: Array[PackedVector2Array] = []
	var view := Transform2D.IDENTITY.scaled(Vector2(8.0, 8.0))

	func screen_transform(xf: Transform2D) -> Transform2D:
		return view * xf

	func draw_set_transform_matrix(_xf: Transform2D):
		pass

	func draw_polyline(path: PackedVector2Array, _color: Color, _width: float, _aa: bool):
		paths.append(path)

func check_render_pass():
	var figure := Node2D.new()
	var drawing := Art.new()
	var other := Art.new()
	for layer in [drawing, other]:
		figure.add_child(layer)
		layer.figure = figure
	var plain = make_shape()
	plain.fill = Color.TRANSPARENT
	plain.line_style = {}
	var corrected = plain.duplicate(true)
	corrected.svg_id = "corrected"
	corrected.curve_smoothing = {corrected.point_ids[0]: 0.6}
	drawing.document = {"shapes": [plain, corrected]}
	var sink := ContourSink.new()
	var smooth = reference(drawing, plain, [], sink.view)
	var material = drawing.contour(plain)
	assert(smooth != material and drawing.can_refine(plain) and not drawing.can_refine(corrected))
	# Guide membership changes on a sibling without modifying this drawing.
	for linked in [false, true, false]:
		other.surface_target = drawing if linked else null
		assert(drawing.can_refine(plain) == (not linked))
		sink.paths.clear()
		drawing.render_to(sink, true)
		assert(sink.paths.size() == 2 and drawing.overlay_paths.size() == 2)
		assert(sink.paths[0] == (material if linked else smooth))
		assert(sink.paths[1] == drawing.contour(corrected))
		for i in 2:
			assert(drawing.overlay_paths[i][1] == sink.paths[i])
	figure.free()
	print("PASS each draw rechecks guides and keeps per-path smoothing and hit geometry")

func check_fill_cache():
	var cache := Art.FillCache.new()
	var polygon := PackedVector2Array([Vector2.ZERO, Vector2(40, 0), Vector2(8, 8), Vector2(0, 40)])
	var first := cache.lookup(0, polygon)
	assert(first.indices == Geometry2D.triangulate_polygon(polygon))
	assert(cache.lookup(0, polygon.duplicate()) == first)
	polygon[2].x += 0.00001
	var moved := cache.lookup(0, polygon)
	assert(moved != first and moved.points == polygon and moved.indices == Geometry2D.triangulate_polygon(polygon))
	assert(Art.FillCache.new().lookup(0, polygon) != moved)
	var large := PackedVector2Array()
	large.resize(Art.FillCache.POINT_LIMIT)
	assert(cache.lookup(1, large) == null)
	for i in range(1, Art.FillCache.SLOT_LIMIT):
		assert(cache.lookup(i, polygon) != null)
	assert(cache.lookup(Art.FillCache.SLOT_LIMIT, polygon) == null)
	assert(cache.lookup(0, large) == null)
	assert(cache.lookup(0, polygon) != null)
	assert(cache._point_count == polygon.size() * Art.FillCache.SLOT_LIMIT)
	var compound := Art.FillCache.new()
	var paths := [polygon.duplicate(), polygon.duplicate()]
	var rings := compound.lookup(0, polygon, paths)
	assert(compound._point_count == 3 * polygon.size() and rings.indices.is_empty())
	assert(compound.lookup(0, polygon, paths.duplicate(true)) == rings)
	paths[1][2].x += 0.00001
	assert(compound.lookup(0, polygon, paths) != rings)
	assert(compound.lookup(0, polygon, [large]) == null and compound._point_count == 0)
	assert(compound.lookup(0, polygon).indices == first.indices)
	print("PASS edit fill cache compares every subpath and counts all rings against the point budget")
	var layer := Art.new()
	layer._edit_fills = cache
	layer.document = {"shapes": []}
	assert(layer._edit_fills == null)
	layer.free()
	print("PASS editor fills compare every point, bound slots and vertices, clear on document replacement")

func _initialize():
	check_render_pass()
	check_fill_cache()
	var art=Art.new()
	var s=make_shape()
	art.document={"shapes":[s]}
	var xf=Transform2D(0.52,Vector2(8,5),0.11,Vector2(405,-22))
	var first=compare(art,s,xf)
	var translated=xf
	translated.origin+=Vector2(100,25)
	assert(compare(art,s,translated)==first)
	# Return from wheel zoom after changing one control. The original
	# subdivision is eligible only where all four controls still match.
	var retained = s._render_controls[0]
	var closer := xf.scaled(Vector2(1.15, 1.15))
	compare(art, s, closer)
	var tangent = s.curve.get_point_in(15)
	s.curve.set_point_in(15, tangent + Vector2(3.0, -7.0))
	compare(art, s, xf)
	assert(retained != null and is_same(retained, s._render_controls[0]))
	s.curve.set_point_in(15, tangent)
	compare(art, s, closer)
	assert(compare(art, s, xf) == first)
	compare(art,s,Transform2D(0.71,Vector2(8,5),0.11,Vector2(405,-22)))
	compare(art,s,Transform2D(0.52,Vector2(2,7),-0.18,Vector2.ZERO))
	compare(art,s,Transform2D.FLIP_X*xf)
	compare(art,s,xf)
	s.curve.set_point_position(24,s.curve.get_point_position(24)+Vector2(12,4))
	compare(art,s,xf)
	s.curve.set_point_in(20,Vector2(-12,13))
	s.curve.set_point_out(33,Vector2(12,9))
	compare(art,s,xf)
	s.closed=true
	compare(art,s,xf)
	s.curve.add_point(Vector2(50,22),Vector2(-2,3),Vector2(7,3),4)
	s.point_ids.insert(4,s.new_point_id())
	compare(art,s,xf)
	s.curve.remove_point(4)
	s.point_ids.remove_at(4)
	s.closed=false
	compare(art,s,xf)
	art.pose_draft={"shape":s,"curve":s.curve.duplicate(),"delta":{24:Vector2(20,-10)}}
	art.pose_draft.curve.set_point_out(45,Vector2(5,-11))
	compare(art,s,xf)
	art.pose_draft={}
	compare(art,s,xf)
	var second=Art.new()
	second.document={"shapes":[s]}
	second.pose_draft={"shape":s,"curve":s.curve.duplicate(),"delta":{12:Vector2(4,7)}}
	second.pose_draft.curve.set_point_position(13,Vector2(120,-30))
	compare(second,s,xf)
	compare(art,s,xf)
	# Direct raw-result mutation must never touch a retained array, including
	# cached normalized marks.
	var a=s.curve.get_point_position(0)
	var d=s.curve.get_point_position(1)
	var b=a+s.curve.get_point_out(0)
	var c=d+s.curve.get_point_in(1)
	var raw=s.render_segment(0,s.curve.point_count-1,a,b,c,d,xf,true)
	raw.points[0]=Vector2(999,999)
	raw.marks[0]=999.0
	compare(art,s,xf)
	var clone=s.duplicate(true)
	assert(clone._render_controls.is_empty())
	var other=Art.new()
	other.document={"shapes":[clone]}
	compare(other,clone,xf)
	clone.curve.set_point_position(0,Vector2(-90,22))
	compare(other,clone,xf)
	compare(art,s,xf)
	for item in s.get_property_list():
		if item.name.begins_with("_render_"):assert(not (int(item.usage)&PROPERTY_USAGE_STORAGE))
	var oversized=s.render_segment(0,1025,a,b,c,d,xf,false)
	assert(oversized.points==RenderCurve.segment(a,b,c,d,xf) and s._render_controls.is_empty())
	assert(s._render_cache_points == 0 and s._render_previous == null)
	var large = Shape.new()
	for basis in [Transform2D.IDENTITY, Transform2D.FLIP_X, Transform2D.FLIP_Y]:
		var expected = RenderCurve.segment(Vector2.ZERO, Vector2(0, 250), Vector2(250, 250), Vector2(250, 0), basis)
		assert(expected.size() > 16 and expected.size() <= 256)
		for index in 1024:
			var segment = large.render_segment(index, 1024, Vector2.ZERO, Vector2(0, 250), Vector2(250, 250), Vector2(250, 0), basis, false)
			assert(segment.points == expected and large._render_cache_points <= Shape._RENDER_CACHE_BUDGET)
		assert(large._render_previous == null)
	print("PASS two exact views invalidate adjacent controls and share the original subdivision budget")
	print("PASS Render segment cache matches original points and marks exactly across rigid/keyed pose, camera movement/rotation/scale/shear, topology, COW and independent actor/clone")
	var bench=make_shape()
	art.document={"shapes":[bench]}
	var view=Transform2D(0.0,Vector2(8,8),0.0,Vector2.ZERO)
	compare(art,bench,view)
	var rounds=200
	var tick=Time.get_ticks_usec()
	for i in rounds:reference(art,bench,[],view)
	var old_static=Time.get_ticks_usec()-tick
	tick=Time.get_ticks_usec()
	for i in rounds:art.rendered_contour(bench,[],view)
	var new_static=Time.get_ticks_usec()-tick
	var p=bench.curve.get_point_position(45)
	tick=Time.get_ticks_usec()
	for i in rounds:
		bench.curve.set_point_position(45,p+Vector2(i%7,i%5))
		reference(art,bench,[],view)
	var old_move=Time.get_ticks_usec()-tick
	tick=Time.get_ticks_usec()
	for i in rounds:
		bench.curve.set_point_position(45,p+Vector2(i%7,i%5))
		art.rendered_contour(bench,[],view)
	var new_move=Time.get_ticks_usec()-tick
	compare(art,bench,view)
	print("BENCH render 96 nodes @800%%, 200 iterations stable old/new %.3f/%.3f ms; moving old/new %.3f/%.3f ms" % [old_static/1000.0,new_static/1000.0,old_move/1000.0,new_move/1000.0])
	for i in bench.curve.point_count:
		bench.curve.set_point_in(i,Vector2.ZERO)
		bench.curve.set_point_out(i,Vector2.ZERO)
	compare(art,bench,view)
	tick=Time.get_ticks_usec()
	for i in rounds:reference(art,bench,[],view)
	old_static=Time.get_ticks_usec()-tick
	tick=Time.get_ticks_usec()
	for i in rounds:art.rendered_contour(bench,[],view)
	new_static=Time.get_ticks_usec()-tick
	print("BENCH straight render 96 nodes @800%%, 200 iterations old/new %.3f/%.3f ms" % [old_static/1000.0,new_static/1000.0])
	# The fast path must retain zero and sub-microunit material fractions.
	bench.curve.set_point_position(0, Vector2.ZERO)
	bench.curve.set_point_position(1, Vector2.ZERO)
	bench.curve.set_point_position(2, Vector2(0.0000001, 0.0))
	compare(art, bench, view)
	bench.closed = true
	compare(art, bench, Transform2D.FLIP_X * view)
	print("PASS straight chords keep duplicate points and exact fractional material marks")
	other.free()
	second.free()
	art.free()
	quit()
