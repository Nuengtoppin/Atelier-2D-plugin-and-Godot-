extends SceneTree

## Run after the Q02 editor check in a disposable copy. The input PNG is
## embedded in the scene. The runtime has no dependency on the editor.
const OUT="res://tests/proof/Q02Aurora.tscn"
const IDS="res://tests/proof/Q02-ids.bin"
const SIZE=Vector2i(960,640)
const Bitmap=preload("res://addons/atelier/runtime/image_layer.gd")
const Stroke=preload("res://addons/atelier/runtime/variable_stroke.gd")
const Center=Vector2(480,279)
const Moon=Vector2(480,247)
const Mark=Vector2(190,427)
const End=Vector2(822,438)

static func identity(scene):
	var result=[]
	for shape in scene.get_node("Figure/Ink").document.shapes:
		var knots=[]
		for i in shape.curve.point_count:
			knots.append([shape.curve.get_point_position(i),shape.curve.get_point_in(i),shape.curve.get_point_out(i)])
		result.append([shape.svg_id,shape.point_ids,shape.contour_name,shape.closed,shape.matrix,shape.compound_owner,knots])
	result.append(scene.get_node("Figure/Ink").document.shapes[4].line_style.profile[0].id)
	result.append(scene.get_node("Figure/Aurora").document.item_id)
	return result

static func same_ids(scene):
	var file=FileAccess.open(IDS,FileAccess.READ)
	var old=file.get_var()
	var now=identity(scene)
	if old.size()!=now.size():return false
	for i in now.size()-2:
		if old[i].slice(0,6)!=now[i].slice(0,6):return false
		if old[i][6].size()!=now[i][6].size():return false
		for j in old[i][6].size():
			for k in 3:
				if old[i][6][j][k].distance_to(now[i][6][j][k])>0.001:return false
	return old[-2]==now[-2] and old[-1]==now[-1]

static func inside(mesh,point):
	for i in range(0,mesh.indices.size(),3):
		# The ring's horizontal center lies on the tessellator's shared edges.
		# Include those edges just like the editor's visible-ink hit test.
		var tri=PackedVector2Array([mesh.points[mesh.indices[i]],mesh.points[mesh.indices[i+1]],mesh.points[mesh.indices[i+2]]])
		if Geometry2D.is_point_in_polygon(point,tri):return true
	return false

static func verify(scene):
	var art=scene.get_node("Figure/Ink")
	var png=scene.get_node("Figure/Aurora")
	assert(png is Bitmap and png.source.texture.get_size()==Vector2(SIZE) and png.global_position.length()<0.01)
	assert(art.document.shapes.size()==6 and same_ids(scene))
	var paths=art.document.shapes
	var ring=paths[0]
	var hole=paths[1]
	var orbit=paths[2]
	var star=paths[3]
	var ridge=paths[4]
	var echo=paths[5]
	assert(ring.closed and hole.closed and ring.compound_owner==ring.svg_id and hole.compound_owner==ring.svg_id and ring.even_odd)
	var fill=art.compound_ink(ring,art.contour(ring),art.subpaths(ring))
	assert(not inside(fill,Moon) and inside(fill,Center+Vector2(170,0)))
	assert(ring.fill_gradient.kind==0 and ring.fill_gradient.stops.get_point_count()==3)
	assert(ring.fill_gradient.stops.get_color(1).a<0.9 and ring.fill_gradient.stops.get_color(0).is_equal_approx(Color("f0a74f")))
	assert(orbit.line_style.dash==5 and orbit.line_style.gap==10 and orbit.closed)
	assert(star.fill_gradient.kind==1 and star.fill_gradient.stops.get_color(1).is_equal_approx(Color("ef6c43")))
	assert(ridge.stroke_gradient.kind==0 and ridge.curve.point_count==8 and ridge.width==14)
	var style=ridge.line_style
	var pin=style.profile[0]
	assert(style.profile.size()==1 and pin.anchor==ridge.point_ids[0])
	assert(absf(pin.u-53.0/113.0)<0.0005 and is_equal_approx(pin.left,2.3) and is_equal_approx(pin.right,0.7) and is_equal_approx(pin.alpha,0.62))
	assert(style.start.cap=="round" and style.end.cap=="taper" and style.end.length==108 and not style.end.get("alpha",false))
	assert(is_zero_approx(style.end.get("tip",0.0)) and style.end.curve=="smooth")
	assert(style.join=="round" and style.corners[ridge.point_ids[2]].join=="bevel" and style.corners[ridge.point_ids[4]].radius==22)
	assert(echo.line_style.join=="miter" and echo.line_style.start.cap=="square" and echo.line_style.end.cap=="butt")
	var marks=[]
	var path=art.contour(ridge,marks)
	var rounded=Stroke.fillet(ridge,path,marks)
	assert(rounded.size()>path.size() and not rounded.has(ridge.curve.get_point_position(4)))
	var ink=art.stroke_representation(ridge,rounded,marks).ink
	var left=false
	var right=false
	var tip=false
	var start=false
	for i in ink.points.size():
		var p=ink.points[i]
		if p.distance_to(Mark+Vector2.UP*16.1)<0.05 and absf(ink.colors[i].a-0.62)<0.001:left=true
		if p.distance_to(Mark+Vector2.DOWN*4.9)<0.05:right=true
		if p.distance_to(End)<0.001 and ink.colors[i].a>0.99:tip=true
		if p.distance_to(Vector2(130,427))<0.01:start=true
	assert(left and right and tip and start,str([left,right,tip,start]))
	return true

static func contrast(a,b):
	return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))

static func compare(image,back):
	assert(image.get_size()==SIZE and back.get_size()==SIZE)
	for p in [Moon,Center+Vector2(-105,-36),Vector2(92,299),Mark+Vector2(0,9),Vector2(826,438)]:
		assert(contrast(image.get_pixelv(p),back.get_pixelv(p))<0.015,str([p,image.get_pixelv(p),back.get_pixelv(p)]))
	for p in [Center+Vector2(170,0),Center-Vector2(170,0),Mark+Vector2(0,-14),Mark+Vector2(0,3),Vector2(132,427),Vector2(480,95)]:
		assert(contrast(image.get_pixelv(p),back.get_pixelv(p))>0.06,str([p,image.get_pixelv(p),back.get_pixelv(p)]))
	assert(contrast(image.get_pixel(480,95),image.get_pixel(500,95))>0.08)
	return true

func _initialize():
	run.call_deferred()

func run():
	var scene=ResourceLoader.load(OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	root.add_child(scene)
	await process_frame
	assert(verify(scene))
	print("PASS Q02 game opens saved scene, embedded PNG, vector IDs, Bezier handles, gradients, cutout and variable stroke geometry")
	if DisplayServer.get_name()!="headless":
		root.size=SIZE
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var frame=root.get_texture().get_image()
		assert(frame.save_png("res://tests/proof/Q02-runtime.png")==OK)
		scene.get_node("Figure/Ink").hide()
		for i in 2:await process_frame
		await RenderingServer.frame_post_draw
		var back=root.get_texture().get_image()
		assert(compare(frame,back))
		print("PASS Q02 raster comparison of aperture, gradients, independent edges, round cap and narrow tip against PNG-only frame")
	scene.free()
	quit()
