extends SceneTree

const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Profile=preload("res://addons/atelier/runtime/ink_profile.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Paint=preload("res://addons/atelier/runtime/svg_paint.gd")

# Exact former algorithm, independent of production cache. No tolerance.
func reference(s)->PackedFloat64Array:
	var result:=PackedFloat64Array([0.0])
	var c:Curve2D=s.curve
	for i in Heat.count(s):
		var j=(i+1)%c.point_count
		var d:float
		if c.get_point_out(i)==Vector2.ZERO and c.get_point_in(j)==Vector2.ZERO:
			d=c.get_point_position(i).distance_to(c.get_point_position(j))
		else:
			var segment=Curve2D.new()
			segment.add_point(c.get_point_position(i),Vector2.ZERO,c.get_point_out(i))
			segment.add_point(c.get_point_position(j),c.get_point_in(j))
			d=segment.get_baked_length()
		result.append(result[-1]+maxf(Profile.EPS,d))
	return result

func make_shape(count:int):
	var s=Shape.new()
	s.curve=Curve2D.new()
	s.width=12.0
	s.stroke=Color(0.1,0.6,0.8,0.8)
	for i in count:
		var p=Vector2(i*12.0,sin(i*0.4)*32.0)
		var a=Vector2(-5.0,cos(i*0.4)*9.0) if i%4!=0 else Vector2.ZERO
		var b=Vector2(7.0,sin(i*0.7)*11.0) if i%5!=0 else Vector2.ZERO
		s.curve.add_point(p,a,b)
	s.ensure_ids()
	s.line_style={"profile":[Profile.new_pin(s,0.6,Vector3(1.7,0.3,0.5)),Profile.new_pin(s,count-2.2,Vector3(0.4,1.2,0.0))],"end":{"cap":"taper","length":25.0}}
	return s

func compare(s):
	var expected=reference(s)
	assert(Profile.lengths(s)==expected)
	assert(Profile.lengths(s)==expected)
	return expected

func _initialize():
	var s=make_shape(96)
	var cold=compare(s)
	# Returned array may be freely mutated without corrupting private prefix.
	var detached=Profile.lengths(s)
	detached[1]=-999.0
	assert(Profile.lengths(s)==cold)
	var segment_before=s._ink_arc_segments.duplicate()
	s.curve.set_point_position(45,s.curve.get_point_position(45)+Vector2(4,3))
	var moved=compare(s)
	assert(moved!=cold)
	for i in segment_before.size():
		if i not in [44,45]:assert(s._ink_arc_segments[i]==segment_before[i])
	segment_before=s._ink_arc_segments.duplicate()
	s.curve.set_point_out(15,Vector2(15,-9))
	assert(compare(s)!=moved)
	for i in segment_before.size():
		if i!=15:assert(s._ink_arc_segments[i]==segment_before[i])
	s.curve.set_point_in(30,Vector2.ZERO)
	compare(s)
	# Source curve bake interval was never used by the per-segment algorithm.
	var bake_before=compare(s)
	s.curve.bake_interval=13.0
	assert(compare(s)==bake_before)
	# Real topology changes including closed path and new point invalidate.
	s.closed=true
	compare(s)
	s.curve.add_point(Vector2(24,22),Vector2(-4,1),Vector2(3,4),2)
	s.point_ids.insert(2,s.new_point_id())
	compare(s)
	s.curve.remove_point(2)
	s.point_ids.remove_at(2)
	assert(compare(s)==reference(s))
	s.closed=false
	assert(compare(s)==bake_before)
	print("PASS Arc cache exact old bake math after local edits, in/out handles, bake interval, split/remove, closed/open and COW")
	# Same-geometry material edits cannot invalidate numerical lengths; preset
	# mapping and gradient/opacity changes still pass through actual profile.
	var expected=compare(s)
	var old_style=Profile.prepare(s)
	var preset=Profile.preset_from(s,"Arc Cache")
	s.line_style={"preset":preset}
	var grad=Paint.new()
	grad.stops=Gradient.new()
	grad.stops.set_color(1,Color(1,0,0,0.35))
	s.stroke_gradient=grad
	assert(compare(s)==expected)
	var restored=Profile.prepare(s)
	assert(restored.source==old_style.source and restored.controls.size()==old_style.controls.size())
	var clone=s.duplicate(true)
	assert(clone._ink_arc_prefix.is_empty())
	assert(compare(clone)==expected)
	clone.curve.set_point_position(0,Vector2(-100,0))
	assert(compare(clone)!=expected and compare(s)==expected)
	var shallow=s.duplicate()
	assert(compare(shallow)==expected)
	shallow.curve.set_point_out(50,Vector2(2,3))
	assert(compare(s)==compare(shallow))
	for item in s.get_property_list():
		if item.name.begins_with("_ink_arc_"):assert(not (int(item.usage)&PROPERTY_USAGE_STORAGE))
	print("PASS Arc cache style/preset/gradient, clone isolation/shared source mutation, non-storage properties")
	# Stable and one-point-moving styled curves, same 96-node shape, no
	# timing threshold in CI; measure before/after and compare exact outputs.
	var bench=make_shape(96)
	compare(bench)
	var rounds=400
	var mark=Time.get_ticks_usec()
	for i in rounds:reference(bench)
	var old_static=Time.get_ticks_usec()-mark
	mark=Time.get_ticks_usec()
	for i in rounds:Profile.lengths(bench)
	var new_static=Time.get_ticks_usec()-mark
	var base=bench.curve.get_point_position(45)
	mark=Time.get_ticks_usec()
	for i in rounds:
		bench.curve.set_point_position(45,base+Vector2(i%7,i%5))
		reference(bench)
	var old_moving=Time.get_ticks_usec()-mark
	mark=Time.get_ticks_usec()
	for i in rounds:
		bench.curve.set_point_position(45,base+Vector2(i%7,i%5))
		Profile.lengths(bench)
	var new_moving=Time.get_ticks_usec()-mark
	compare(bench)
	print("BENCH arc 96 nodes 400 iterations stable old/new %.3f/%.3f ms; moving old/new %.3f/%.3f ms" % [old_static/1000.0,new_static/1000.0,old_moving/1000.0,new_moving/1000.0])
	# Guard against paying the cache overhead for simple straight strokes.
	for i in bench.curve.point_count:
		bench.curve.set_point_in(i,Vector2.ZERO)
		bench.curve.set_point_out(i,Vector2.ZERO)
	compare(bench)
	mark=Time.get_ticks_usec()
	for i in rounds:reference(bench)
	old_static=Time.get_ticks_usec()-mark
	mark=Time.get_ticks_usec()
	for i in rounds:Profile.lengths(bench)
	new_static=Time.get_ticks_usec()-mark
	print("BENCH straight arc 96 nodes 400 iterations old/new %.3f/%.3f ms" % [old_static/1000.0,new_static/1000.0])
	quit()
