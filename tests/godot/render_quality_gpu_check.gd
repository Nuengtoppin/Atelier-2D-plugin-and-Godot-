extends SceneTree
const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
const Detail=preload("res://addons/atelier/runtime/render_curve.gd")
const SZ=Vector2i(500,500)
var failed:=0
var checks:=0
var native_vp:SubViewport
var edit_vp:SubViewport
var art:Node2D
var camera:Camera2D
var edit:Node2D
var scene_fixture:Node2D
class EditView extends Node2D:
	var source:Node2D
	var xf:=Transform2D.IDENTITY
	func _draw():
		if source:source.render_to(SinkProxy.new(self,xf,Color.WHITE,source.smoothing_enabled()),false)
	const SinkProxy=preload("res://addons/atelier/runtime/screen_renderer.gd")
func check(ok:bool,msg:String):
	checks+=1
	if not ok:failed+=1
	print(("PASS " if ok else "FAIL ")+msg)
func _initialize():
	run.call_deferred()
func make_curve(coords:Array,closed:bool,fill:Color,ink:Color,width:float)->Resource:
	var s:=Shape.new()
	s.curve=Curve2D.new()
	for row in coords:
		s.curve.add_point(row[0],row[1],row[2])
	s.ensure_ids()
	s.svg_id=Resource.generate_scene_unique_id()
	s.closed=closed
	s.fill=fill
	s.stroke=ink
	s.width=width
	return s
func make_fixture():
	var group:=Node2D.new()
	group.name="QualityFigure"
	group.set_meta("atelier_group",true)
	var node:=Art.new()
	node.name="Ink"
	node.set_meta("artwork",true)
	group.add_child(node)
	node.owner=group
	var clear:=Color(0,0,0,0)
	var fill=make_curve([[Vector2(-28,-20),Vector2.ZERO,Vector2(7,-9)],[Vector2(-7,-22),Vector2(-7,-7),Vector2(6,5)],[Vector2(-11,-5),Vector2(6,-6),Vector2(-7,6)],[Vector2(-28,-20),Vector2(2,8),Vector2.ZERO]],true,Color(0.1,0.5,0.65,0.63),clear,0.0)
	var outline=make_curve([[Vector2(3,-21),Vector2.ZERO,Vector2(6,-6)],[Vector2(24,-19),Vector2(-4,-7),Vector2(7,8)],[Vector2(4,-4),Vector2(11,7),Vector2(-3,-8)]],true,Color(0.8,0.35,0.28),Color(0.14,0.11,0.2),1.6)
	var taper=make_curve([[Vector2(-26,12),Vector2.ZERO,Vector2(8,-7)],[Vector2(-6,12),Vector2(-6,5),Vector2(9,8)],[Vector2(25,19),Vector2(-9,-7),Vector2.ZERO]],false,clear,Color(0.16,0.1,0.2),3.0)
	taper.width_profile={taper.point_ids[0]:100.0,taper.point_ids[1]:140.0,taper.point_ids[2]:0.0}
	node.document={"shapes":[fill,outline,taper]}
	return group
func vp()->SubViewport:
	var v:=SubViewport.new()
	v.size=SZ
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	return v
func settle():
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
func print_image_metrics(a:Image,b:Image)->int:
	return compare_images(a,b).count
func compare_images(a:Image,b:Image)->Dictionary:
	var count:=0
	var max_err:=0.0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var c:=a.get_pixel(x,y)
			var d:=b.get_pixel(x,y)
			if c!=d:
				count+=1
				max_err=maxf(max_err,maxf(absf(c.r-d.r),maxf(absf(c.g-d.g),maxf(absf(c.b-d.b),absf(c.a-d.a)))))
	return {"count":count,"max_lsb":roundi(max_err*255)}
func region_diff(a:Image,b:Image,rect:Rect2i)->int:
	var count:=0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			if a.get_pixel(x,y)!=b.get_pixel(x,y):count+=1
	return count
class FillProbe extends Node2D:
	var indexed := false
	var smooth := true
	var reflected := false
	var color := Color(0.1, 0.4, 0.8, 0.62)
	var offset := Vector2.ZERO
	var cache := Sink.FillCache.new()

	func _draw():
		var points := PackedVector2Array([
			Vector2(-85, -80), Vector2(70, -75), Vector2(15, -12),
			Vector2(100, 92), Vector2(-85, 88), Vector2(-36, -7)
		])
		var scale_x := -1.6 if reflected else 1.6
		var xf := Transform2D(0.13, Vector2(scale_x, 1.4), 0.1, Vector2(250, 250) + offset)
		var sink = Sink.new(self, xf, Color(0.9, 0.7, 0.6, 0.8), smooth)
		sink.draw_set_transform_matrix(Transform2D.IDENTITY)
		if indexed:
			var entry := cache.lookup(0, points)
			sink.paint_indexed_fill(points, entry.indices, color, null, Rect2(), entry)
		else:
			sink.draw_colored_polygon(points, color)

func compare_fill():
	var view := vp()
	view.transparent_bg = true
	var probe := FillProbe.new()
	view.add_child(probe)
	for smooth in [true, false]:
		for reflected in [true, false]:
			probe.smooth = smooth
			probe.reflected = reflected
			probe.indexed = false
			probe.queue_redraw()
			await settle()
			var expected := view.get_texture().get_image()
			probe.indexed = true
			probe.queue_redraw()
			await settle()
			var actual := view.get_texture().get_image()
			var visible := expected.get_pixel(250, 250).a > 0.3
			check(visible and expected.get_data() == actual.get_data(),
				"Indexed concave fill matches Godot polygon, smooth=%s reflected=%s" % [smooth, reflected])
	probe.smooth = true
	for phase in ["repeat", "color", "translate"]:
		if phase == "color":
			probe.color = Color(0.83, 0.03, 0.45, 0.54)
		elif phase == "translate":
			probe.offset = Vector2(14.25, -8.75)
		probe.indexed = false
		probe.queue_redraw()
		await settle()
		var reference := view.get_texture().get_image().get_data()
		probe.indexed = true
		var matches := true
		for i in 2:
			probe.queue_redraw()
			await settle()
			matches = matches and view.get_texture().get_image().get_data() == reference
		check(matches, "Retained fill matches fresh coverage on " + phase)
	view.queue_free()

func run():
	await compare_fill()
	root.title="Atelier GPU quality acceptance"
	native_vp=vp()
	edit_vp=vp()
	# Show the independent test on the computer, not just headless commands.
	for i in 2:
		var s:=Sprite2D.new()
		s.texture=(native_vp if i==0 else edit_vp).get_texture()
		s.centered=false
		s.position=Vector2(i*SZ.x,0)
		root.add_child(s)
	scene_fixture=make_fixture()
	native_vp.add_child(scene_fixture)
	art=scene_fixture.get_node("Ink")
	camera=Camera2D.new()
	native_vp.add_child(camera)
	camera.make_current()
	edit=EditView.new()
	edit.source=art
	edit_vp.add_child(edit)
	await settle()
	var a:=Vector2(0,0)
	var b:=Vector2(0,75)
	var c:=Vector2(95,75)
	var d:=Vector2(95,0)
	var prev=0
	for z in [1.0,3.0,8.0]:
		var xf:=Transform2D(0.0,Vector2(z,z),0,Vector2.ZERO)
		var path:=Detail.segment(a,b,c,d,xf)
		var err:=0.0
		for i in 1001:
			var t:=float(i)/1000.0
			var pt:Vector2=a.bezier_interpolate(b,c,d,t)
			var distance:=INF
			for j in range(1,path.size()):
				distance=minf(distance,pt.distance_to(Geometry2D.get_closest_point_to_segment(pt,path[j-1],path[j])))
			err=maxf(err,distance*z)
		check(err<=0.251,"Adaptive curve max error %.3f px at %d%% (%d vertices)" % [err,int(z*100),path.size()])
		check(path.size()>=prev,"Monotonic detail at %d%%" % int(z*100))
		prev=path.size()
		camera.zoom=Vector2(z,z)
		camera.force_update_scroll()
		await settle()
		edit.xf=native_vp.get_canvas_transform()*art.global_transform
		edit.queue_redraw()
		await settle()
		var runtime:=native_vp.get_texture().get_image()
		var preview:=edit_vp.get_texture().get_image()
		var mismatch:=compare_images(runtime,preview)
		check(mismatch.count<=25 and mismatch.max_lsb<=1,"Runtime vs shared Edit adapter at %d%%: %d different pixels, max %d channel LSB" % [int(z*100),mismatch.count,mismatch.max_lsb])
		runtime.save_png("user://atelier_qa_runtime_%d.png" % int(z*100))
		preview.save_png("user://atelier_qa_edit_%d.png" % int(z*100))
	var auto_img:=native_vp.get_texture().get_image()
	var original_shape_ids=art.document.shapes.map(func(s):return s.point_ids.duplicate())
	art.edge_smoothing=1
	await settle()
	var off_img:=native_vp.get_texture().get_image()
	off_img.save_png("user://atelier_qa_off_800.png")
	check(print_image_metrics(auto_img,off_img)>100,"Auto/Off changes GPU edge coverage")
	check(region_diff(auto_img,off_img,Rect2i(0,0,240,240))>50,"AA affects uninked translucent fill edge")
	check(region_diff(auto_img,off_img,Rect2i(250,0,250,240))>50,"AA affects ordinary outline")
	check(region_diff(auto_img,off_img,Rect2i(0,250,500,250))>50,"AA affects variable-width taper")
	check(auto_img.get_pixel(120,120)==off_img.get_pixel(120,120),"Translucent fill interior unchanged")
	check(art.document.shapes.map(func(s):return s.point_ids)==original_shape_ids,"Rendering preserves point IDs")
	# Persist the real property through PackedScene serialization.
	var packed:=PackedScene.new()
	check(packed.pack(scene_fixture)==OK,"Pack fixture with Off")
	check(ResourceSaver.save(packed,"user://atelier_qa_option_off.tscn")==OK,"Save Off scene")
	var reopened:Node=load("user://atelier_qa_option_off.tscn").instantiate()
	check(reopened.get_node("Ink").edge_smoothing==1,"Off survives save and reopen")
	# Verify restored scene in the live runtime viewport, not only its property.
	native_vp.remove_child(scene_fixture)
	scene_fixture.queue_free()
	scene_fixture=reopened
	native_vp.add_child(scene_fixture)
	art=scene_fixture.get_node("Ink")
	edit.source=art
	await settle()
	check(print_image_metrics(off_img,native_vp.get_texture().get_image())<=3,"Reopened Off scene renders Off")
	art.edge_smoothing=0
	await settle()
	check(print_image_metrics(auto_img,native_vp.get_texture().get_image())<=3,"Auto restores original GPU pixels")
	check(packed.pack(scene_fixture)==OK,"Pack restored Auto")
	check(ResourceSaver.save(packed,"user://atelier_qa_option_auto.tscn")==OK,"Save Auto scene")
	var again:Node=load("user://atelier_qa_option_auto.tscn").instantiate()
	check(again.get_node("Ink").edge_smoothing==0,"Auto survives save and reopen")
	native_vp.remove_child(scene_fixture)
	scene_fixture.queue_free()
	scene_fixture=again
	native_vp.add_child(scene_fixture)
	art=scene_fixture.get_node("Ink")
	edit.source=art
	await settle()
	check(print_image_metrics(auto_img,native_vp.get_texture().get_image())<=3,"Reopened Auto scene renders Auto")
	# Project-level Off can be set without changing artist data.
	ProjectSettings.set_setting(Sink.QUALITY_SETTING,false)
	await settle()
	check(print_image_metrics(off_img,native_vp.get_texture().get_image())<=3,"Project setting Off matches per-Art Off")
	ProjectSettings.set_setting(Sink.QUALITY_SETTING,true)
	await settle()
	check(print_image_metrics(auto_img,native_vp.get_texture().get_image())<=3,"Project setting Auto restores rendering")
	var fill=art.document.shapes[0]
	var before=art.contour(fill)
	fill.curve_smoothing={"test":1}
	check(not art.can_refine(fill),"Constrained curve retains solver path")
	check(art.rendered_contour(fill,null,Transform2D(0.0,Vector2(8,8),0,Vector2.ZERO))==before,"Fallback preserves baseline contour")
	fill.curve_smoothing={}
	print("RESULT %d checks, %d failed" % [checks,failed])
	quit(1 if failed>0 else 0)
