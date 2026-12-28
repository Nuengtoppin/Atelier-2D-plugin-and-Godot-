extends SceneTree

const Shape=preload("res://addons/atelier/runtime/shape.gd")
const V=preload("res://addons/atelier/runtime/variable_stroke.gd")
const Profile=preload("res://addons/atelier/runtime/ink_profile.gd")

func path_shape(path,closed=false):
	var s=Shape.new()
	s.svg_id="C02"
	s.width=10
	s.stroke=Color(0,0.5,1,0.8)
	s.fill=Color.TRANSPARENT
	s.closed=closed
	s.curve=Curve2D.new()
	for p in path:s.curve.add_point(p)
	s.ensure_ids()
	return s

func verify(ink):
	assert(not ink.is_empty() and not ink.indices.is_empty())
	assert(ink.points.size()==ink.colors.size() and ink.indices.size()%3==0)
	for i in ink.indices:
		assert(i>=0 and i<ink.points.size() and ink.points[i].is_finite())
		assert(ink.colors[i].a>=0.0 and ink.colors[i].a<=1.0)

func extent(mesh):
	var b=Rect2(mesh.points[0],Vector2.ZERO)
	for pt in mesh.points:b=b.expand(pt)
	return b

func near_point(ink,x,y,alpha=-1.0):
	for i in ink.points.size():
		if ink.points[i].distance_to(Vector2(x,y))<0.001:
			if alpha<0 or absf(ink.colors[i].a-alpha)<0.001:return true
	return false

func check_transition_boundaries():
	var path := PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	var shape = path_shape(path)
	for curve in ["linear", "smooth", "manual"]:
		var left := {"cap": "taper", "curve": curve, "tip": 0.3, "length": 35.0, "bias": 0.9, "alpha": true}
		var right := {"cap": "taper", "curve": curve, "tip": 0.0, "length": 25.0, "bias": 0.2, "alpha": true}
		shape.line_style = {"version": 1, "start": left, "end": right}
		for has_widths in [false, true]:
			shape.width_profile = {shape.point_ids[0]: 55.0, shape.point_ids[1]: 165.0} if has_widths else {}
			var builder := V.ProfileMesh.new()
			verify(builder.build(shape, path, [0.0, 1.0], {}))
			for d in [0.0, 7.0, 34.99, 35.0, 36.0, 75.0, 75.01, 93.0, 100.0]:
				var fade := Profile.transition(left, d) * Profile.transition(right, 100.0 - d)
				var half := Profile.legacy_width(shape, d / 100.0) * 0.5 * fade.x
				var sample = builder._sample(d)
				assert(sample.left == half and sample.right == half)
				assert(is_equal_approx(sample.color.a, shape.stroke.a * fade.y))
	print("PASS per-sample width and alpha match material transitions across both cap boundaries")

func _initialize():
	check_transition_boundaries()
	var path=PackedVector2Array([Vector2.ZERO,Vector2(100,0)])
	var s=path_shape(path)
	var pin=Profile.new_pin(s,0.43,Vector3(3.0,0.0,0.25))
	s.line_style={"version":1,"profile":[pin],"start":{"cap":"square"},"end":{"cap":"taper","length":20.0,"alpha":true}}
	var ink=V.mesh(s,path,[0,1])
	verify(ink)
	assert(near_point(ink,43,-15,0.2) and near_point(ink,43,0,0.2) and near_point(ink,100,0,0.0))
	assert(near_point(ink,-5,-5) and near_point(ink,-5,5))
	assert(s.curve.point_count==2 and s.point_ids.size()==2)
	assert(V.editor_ink(ink).outlines.size()==1)
	var mirror=V.scene_width(s,path,[0,1],Transform2D.FLIP_X)
	assert(near_point(mirror.ink,43,-15,0.2) and near_point(mirror.ink,43,0,0.2))
	print("PASS C02 asymmetric 43% width pin, alpha, square and tapered caps, one outline")
	var stored=s.line_style.duplicate(true)
	var same_points=s.point_ids.duplicate()
	var scene="user://C02-profile.tres"
	assert(ResourceSaver.save(s,scene)==OK)
	var copy=ResourceLoader.load(scene,"",ResourceLoader.CACHE_MODE_IGNORE)
	assert(copy.line_style==stored and copy.point_ids==same_points)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scene))
	print("PASS C02 profile roundtrip")
	s.line_style={"start":{"cap":"round"},"end":{"cap":"round"}}
	ink=V.mesh(s,path,[0,1])
	assert(near_point(ink,-5,0) and near_point(ink,105,0))
	assert(V.editor_ink(ink).outlines.size()==1)
	s.line_style={"dash":10.0,"gap":10.0,"phase":3.0}
	ink=V.mesh(s,path,[0,1])
	assert(V.editor_ink(ink).outlines.size()==6)
	assert(near_point(ink,7,5) and near_point(ink,17,5) and near_point(ink,100,-5))
	ink=V.mesh(s,PackedVector2Array([Vector2(21,0),path[1]]),[0.21,1],{"offset":21.0,"total":100.0,"start":{"cap":"taper","length":5.0}})
	assert(near_point(ink,21,0) and near_point(ink,26,5) and near_point(ink,27,-5) and near_point(ink,37,-5))
	s.line_style={}
	ink=V.mesh(s,path,[0,1],{"start":{"cap":"taper","length":20.0},"end":{"cap":"butt","length":15.0,"alpha":true}})
	assert(near_point(ink,0,0) and near_point(ink,20,-5) and near_point(ink,100,-5,0))
	ink=V.mesh(s,path,[0,1],{"start":{"cap":"taper","length":130.0},"end":{"cap":"taper","length":130.0}})
	verify(ink)
	print("PASS C02 round caps, dashed phase across AutoPatch cuts, width independent of opacity")
	path=PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,100),Vector2(0,100),Vector2.ZERO])
	s=path_shape(path,true)
	var corners={s.point_ids[0]:{"radius":12.0},s.point_ids[1]:{"radius":10.0}}
	s.line_style={"corners":corners,"profile":[Profile.new_pin(s,0.0,Vector3(2,1,0.75)),Profile.new_pin(s,2.0,Vector3(0.5,0.5,0.25))]}
	var profile=Profile.prepare(s)
	assert(Profile.sample(profile,0)==Profile.sample(profile,4))
	ink=V.mesh(s,path,[0,1,2,3,4])
	verify(ink)
	assert(V.editor_ink(ink).outlines.size()==2)
	assert(near_point(ink,-10,-10,0.6))
	var marks=[0,1,2,3,4]
	var filleted=V.fillet(s,path,marks)
	assert(filleted.size()>5 and filleted.size()==marks.size())
	assert(filleted[0]==filleted[-1] and marks[0]==0 and marks[-1]==4)
	assert(absf(filleted[0].distance_to(Vector2(12,12))-12)<0.001)
	for i in range(1,marks.size()):assert(marks[i]>=marks[i-1])
	assert(path[0]==Vector2.ZERO and s.curve.get_point_position(0)==Vector2.ZERO)
	ink=V.mesh(s,filleted,marks)
	verify(ink)
	ink=V.mesh(s,PackedVector2Array([Vector2(0,50),Vector2.ZERO,Vector2(50,0)]),[3.5,4,0.5],{"start":{"cap":"taper"},"end":{"cap":"round"}})
	verify(ink)
	print("PASS C02 periodic closed profile, local fillet, wrapped mask run")
	for p in [Vector2(2,0.01),Vector2(80,0.0001),Vector2(80,-0.0001),Vector2(99.9,0.001),Vector2(200,0),Vector2(100,60)]:
		path=PackedVector2Array([Vector2.ZERO,Vector2(100,0),p])
		s=path_shape(path)
		for width in [1.0,5.0,20.0]:
			s.width=width
			for join in ["bevel","miter","round"]:
				s.line_style={"join":join,"limit":3.0}
				ink=V.mesh(s,path,[0,1,2])
				verify(ink)
				assert(extent(ink).size.x<250 and extent(ink).size.y<120)
				for sx in [1.5,-1.5]:
					var world=Transform2D(0.6,Vector2(sx,0.8),0.0,Vector2(10,20))
					var result=V.scene_width(s,path,[0,1,2],world)
					assert(result.kind=="mesh")
					verify(result.ink)
	print("PASS C02 joins and near reversals at 1/5/20, rotation, scale and reflection")
	path=PackedVector2Array([Vector2(350,160),Vector2(575,160),Vector2(355,167)])
	s=path_shape(path)
	s.width=20.0
	s.line_style={"join":"bevel"}
	ink=V.mesh(s,path,[0,1,2])
	assert(ink.folded and ink.outlines.size()==1)
	assert(ink.outlines[0][0]==ink.outlines[0][-1])
	var fill=preload("res://addons/atelier/runtime/svg_fill.gd")
	var union=preload("res://addons/atelier/runtime/stroke_union.gd")
	var bars=[]
	for b in [Rect2(0,0,20,5),Rect2(15,0,5,20),Rect2(0,15,20,5),Rect2(0,0,5,20)]:
		bars.append(PackedVector2Array([b.position,Vector2(b.end.x,b.position.y),b.end,Vector2(b.position.x,b.end.y)]))
	var fused=fill.tessellate(bars,false)
	# Reject a whole union before spending the rest of the per-vertex
	# shading budget, while preserving all vertices exactly at the limit.
	assert(fill.tessellate(bars,false,fused.points.size()-1).is_empty())
	assert(fill.tessellate(bars,false,fused.points.size())==fused)
	assert(fill.tessellate(bars,false,1).is_empty())
	var rings=union.extract(fused)
	assert(rings.size()==2)
	var signs=[]
	for ring in rings:
		var positions=PackedVector2Array()
		for idx in ring:positions.append(fused.points[idx])
		signs.append(Geometry2D.is_polygon_clockwise(positions))
	assert(signs[0]!=signs[1])
	print("PASS C02 folded stroke outlines and AA ring with hole")
	path=PackedVector2Array([Vector2.ZERO,Vector2(1000,0)])
	s=path_shape(path)
	s.line_style={"dash":0.01,"gap":0.01}
	ink=V.mesh(s,path,[0,1])
	assert(ink.points.size()<=8192*4 and ink.points[-1].x>999.5)
	print("PASS C02 dash budget preserves entire path")
	var art=preload("res://addons/atelier/runtime/art.gd").new()
	var outer=path_shape(PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,100),Vector2(0,100)]),true)
	var inner=path_shape(PackedVector2Array([Vector2(10,10),Vector2(90,10),Vector2(90,90),Vector2(10,90)]),true)
	inner.svg_id="hole"
	outer.compound_owner=outer.svg_id
	inner.compound_owner=outer.svg_id
	inner.line_style={"corners":{inner.point_ids[0]:{"radius":7.0}}}
	art.document={"shapes":[outer,inner]}
	var paths=art.subpaths(outer.duplicate())
	assert(paths.size()==1 and paths[0].size()>5 and paths[0][0]==paths[0][-1])
	inner.ink_visible=false
	assert(art.subpaths(outer).is_empty())
	cache_invalidation(art)
	await folded_profile_limits()
	art.free()
	print("PASS C02 compound owner matched by ID, inner radius and visibility")
	quit()

func cache_invalidation(art):
	var p=PackedVector2Array([Vector2(12,40),Vector2(96,48),Vector2(140,12)])
	var marks=[0.0,1.0,2.0]
	var s=path_shape(p)
	s.line_style={"join":"round","profile":[Profile.new_pin(s,0.75,Vector3(1.6,0.3,0.7))]}
	check_view_cache(s, p, marks)
	var previous=art.animated_profile(s,p,marks,0)
	assert(is_same(previous,art.animated_profile(s,p,marks,0)))
	for change in 9:
		match change:
			0:s.line_style.profile[0].alpha=0.25
			1:s.width=14.0
			2:s.stroke=Color(0.7,0.5,0.9,0.6)
			3:marks[1]=0.99
			4:p[2]=Vector2(135,12)
			5:s.curve.set_point_out(1,Vector2(5,-11))
			6:s.width_profile[s.point_ids[1]]=90
			7:s.point_ids[0]="different-anchor"
			8:s.line_style.join="bevel"
		var actual=art.animated_profile(s,p,marks,0)
		var fresh=V.representation(s,p,marks)
		assert(not is_same(previous,actual))
		for key in ["points","indices","colors"]:assert(actual.ink[key]==fresh.ink[key])
		assert(actual.ink.outlines==V.editor_ink(fresh.ink).outlines)
		previous=actual
	var other=preload("res://addons/atelier/runtime/art.gd").new()
	assert(other.animated_strokes.is_empty())
	assert(not is_same(other.animated_profile(s,p,marks,0),previous))
	other.free()
	art.document={"shapes":[s]}
	assert(art.animated_strokes.is_empty())
	print("PASS Q11 animated profiles reuse only matching geometry, materials and connectivity per actor")

func check_view_cache(shape: Shape, points: PackedVector2Array, marks: Array):
	var cache := preload("res://addons/atelier/runtime/profile_cache.gd").new()
	var close := points.duplicate()
	close.insert(1, points[0].lerp(points[1], 0.4))
	var dense := [0.0, 0.4, 1.0, 2.0]
	var first := cache.evaluate(shape, points, marks, 0, true)
	var second := cache.evaluate(shape, close, dense, 0, true)
	assert(not is_same(first, second))
	assert(is_same(first, cache.evaluate(shape, points, marks, 0, true)))
	assert(is_same(second, cache.evaluate(shape, close, dense, 0, true)))
	# Never take a previous zoom's colors on a material edit.
	var color := shape.stroke
	shape.stroke.a = 0.125
	var edited := cache.evaluate(shape, points, marks, 0, true)
	var fresh = V.representation(shape, points, marks)
	assert(not is_same(first, edited) and edited.ink.colors == fresh.ink.colors)
	assert(edited.ink.points == fresh.ink.points and edited.ink.indices == fresh.ink.indices)
	shape.stroke = color
	assert(cache.previous_points > 0)
	cache.clear()
	assert(cache.slots.is_empty() and cache.previous.is_empty() and cache.previous_points == 0)
	cache.evaluate(shape, points, marks, 0, false)
	cache.evaluate(shape, close, dense, 0, false)
	assert(cache.previous.is_empty())
	# A large number of shapes share one Art budget for the extra view.
	var total := 0
	for slot in 2048:
		cache.evaluate(shape, points, marks, slot, true)
		total += cache.slots[slot].weight()
		cache.evaluate(shape, close, dense, slot, true)
		if total > cache.PREVIOUS_POINT_LIMIT:
			assert(not cache.previous.has(slot))
			break
	assert(total > cache.PREVIOUS_POINT_LIMIT and cache.previous_points <= cache.PREVIOUS_POINT_LIMIT)
	print("PASS exact profile zoom reuse rejects edited paint, respects a shared budget and stays off at runtime")

func folded_profile_limits():
	var shape=Shape.new()
	shape.stroke=Color(0,0.5,1,0.8)
	var a=V.ProfileMesh.new()
	a.source=shape
	a.points=PackedVector2Array([Vector2.ZERO,Vector2(12,0),Vector2(0,8)])
	a.colors=PackedColorArray([shape.stroke,shape.stroke,shape.stroke])
	# 300 triangles already exceed the 240,000 shading budget at input.
	for i in 300:a.indices.append_array([0,1,2])
	var first={"points":a.points,"colors":a.colors,"indices":a.indices}
	assert(is_same(a._union_fold(first),first))
	assert(V.ProfileMesh._rejected_frame==Engine.get_process_frames())
	var b=V.ProfileMesh.new()
	b.source=shape.duplicate()
	b.source.stroke=Color(1.0,0.1,0.2,0.25)
	b.points=a.points.duplicate()
	b.indices=a.indices.duplicate()
	b.colors=PackedColorArray([b.source.stroke,b.source.stroke,b.source.stroke])
	var second={"points":b.points,"colors":b.colors,"indices":b.indices}
	assert(is_same(b._union_fold(second),second))
	assert(second.colors!=first.colors and second.colors[0]==b.source.stroke)
	var frame=Engine.get_process_frames()
	await process_frame
	await process_frame
	assert(Engine.get_process_frames()!=frame)
	assert(is_same(b._union_fold(second),second))
	assert(V.ProfileMesh._rejected_frame==Engine.get_process_frames())
	# Editing the input in place must not change the stored rejection.
	a.points[2].y=5
	a.indices[0]=1
	assert(V.ProfileMesh._rejected_indices==b.indices and V.ProfileMesh._rejected_points==b.points)
	b.indices=PackedInt32Array([0,1,2])
	var valid=b._union_fold({})
	assert(valid.get("folded",false) and valid.colors[0]==b.source.stroke)
	b.points[2].y=0
	var flat={}
	assert(is_same(b._union_fold(flat),flat))
	b.points[2].y=8
	var restored=b._union_fold({})
	assert(restored.get("folded",false) and restored.points==valid.points)
	print("PASS Q11 rejected fold never shares paint and expires on geometry or index changes")
