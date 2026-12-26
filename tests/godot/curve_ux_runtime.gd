extends SceneTree
const R=preload("res://addons/atelier/runtime/screen_renderer.gd")
const V=preload("res://addons/atelier/runtime/variable_stroke.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

func _initialize():
	call_deferred("check")

func check():
	var path=PackedVector2Array([Vector2.ZERO,Vector2(96,0),Vector2(288,288),Vector2(0,96),Vector2.ZERO])
	var tip=path[2]
	var a=(tip-path[1]).normalized()
	var b=(path[3]-tip).normalized()
	var old=3.0*(a+b).normalized().dot(b)
	assert(old<0.6)
	assert(R.needs_bevel(path) and not R.needs_bevel(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE])))
	var sides=R.affine_stroke_sides(path,12)
	assert(sides.closed and sides.left.size()==5)
	for i in [2,3]:
		var d=a if i==2 else b
		assert(is_equal_approx(absf((sides.left[i]-tip).cross(d)),6))
		assert(absf(absf((sides.right[i]-tip).cross(d))-6)<0.001)
	print("PASS 3x3 acute corner projected width ",old*12," capped -> 12 bevel")
	var s=Shape.new()
	s.svg_id="probe"
	s.stroke=Color.WHITE
	s.fill=Color.TRANSPARENT
	s.width=12
	s.curve=Curve2D.new()
	for p in path:s.curve.add_point(p)
	s.ensure_ids()
	s.width_profile={s.point_ids[2]:150.0}
	var ink=V.mesh(s,path,[0,1,2,3,4])
	assert(ink.points.size()==12 and V.editor_ink(ink).outlines.size()==1)
	assert(absf(ink.points[4].distance_to(tip)-9)<0.001)
	assert(absf(ink.points[6].distance_to(tip)-9)<0.001)
	print("PASS variable join preserves 150% width and one AA boundary")
	var art=Art.new()
	root.add_child(art)
	art.scale=Vector2(2,2)
	var draws=[0]
	art.draw.connect(func():draws[0]+=1)
	var paint=Shape.SvgPaint.new()
	paint.stops=Gradient.new()
	for variant in ["open","profile","closed"]:
		s.closed=variant=="closed"
		s.width_profile={s.point_ids[2]:150.0} if variant=="profile" else {}
		s.curve.set_point_position(4,Vector2.ZERO if s.closed else Vector2(-65,112))
		for gradient in [null,paint]:
			s.stroke_gradient=gradient
			for quality in [0,1]:
				art.edge_smoothing=quality
				var before=draws[0]
				art.document={"shapes":[s]}
				art.queue_redraw()
				for i in 3:await process_frame
				assert(draws[0]>before and s.curve.point_count==5 and s.width==12)
	print("PASS runtime Art draw callbacks for solid and gradient, AA on/off, fixed and variable widths")
	quit()
