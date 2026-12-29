extends SceneTree

func _initialize():
	run.call_deferred()

func pointer(pos,button,pressed):
	var e=InputEventMouseButton.new()
	e.position=pos
	e.button_index=button
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e,true)

func run():
	var scene=load("res://tests/proof/SoftEdit.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var ink=scene.find_children("*","Node2D",true,false).filter(func(n):return n.has_method("body_for") and n.soft_settings)[0]
	var shape=ink.document.shapes[0]
	var body=ink.body_for(shape)
	var pin=body.mobility.find(0.0)
	var free=body.mobility.find(Array(body.mobility).max())
	assert(pin>=0 and body.held<0 and ink.is_processing_unhandled_input())
	var fixed=body.p[pin]
	var start=ink.get_global_transform_with_canvas()*shape.matrix*body.p[free]
	pointer(start,1,true)
	assert(body.held>=0)
	var initial=body.p[body.held]
	var drag=InputEventMouseMotion.new()
	drag.position=start+Vector2(32,22)
	drag.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag,true)
	for frame in 10:await process_frame
	assert(body.p[body.held].distance_to(initial)>0.01 and body.p[pin].is_equal_approx(fixed))
	pointer(drag.position,1,false)
	assert(body.held<0)
	scene.free()
	print("PASS saved Soft path receives runtime mouse events and keeps its seam fixed")
	scene=load("res://tests/proof/Edit14Surface.tscn").instantiate()
	root.add_child(scene)
	var decals=scene.find_children("*","Node2D",true,false).filter(func(n):return n.has_method("has_surface") and n.has_surface())
	assert(decals.size()==3)
	var raster_count=0
	for decal in decals:
		var leader=decal.surface_target
		var relief=leader.relief.duplicate(true)
		relief.light=false
		leader.relief=relief
		var raster=decal.has_method("image_outline")
		var s=null if raster else decal.document.shapes[0]
		var path=decal.image_outline() if raster else decal.contour(s)
		relief=relief.duplicate(true)
		relief.view=-relief.view
		leader.relief=relief
		var turned=decal.image_outline() if raster else decal.contour(s)
		assert(turned!=path)
		if raster:
			raster_count+=1
			var rest=decal.image_outline(true)
			assert(path.size()==decal.GRID*4 and turned.size()==path.size() and rest.size()==4 and decal.surface_x==8)
			var live=leader.surface_field()
			assert(live.prepare(leader))
			var relative=leader.global_transform.affine_inverse()*decal.global_transform
			var corner=relative.affine_inverse()*live.map(relative*rest[0]+live.offset_for(decal))
			assert(turned[0].distance_to(corner)<0.001)
			var image=decal.source.texture.get_image()
			assert(image.get_size()==Vector2i(16,16) and absf(image.get_pixel(8,8).a-0.65)<0.01)
	assert(raster_count==1)
	print("PASS saved Surface PNG follows relief at runtime with original UV rectangle and alpha")
	scene.free()
	print("PASS saved Ink and decal follow the relief without lighting at runtime")
	scene=load("res://tests/proof/SurfaceInk.tscn").instantiate()
	root.add_child(scene)
	var stroke=scene.find_children("*","Node2D",true,false).filter(func(n):return n.has_method("has_surface") and n.document.get("surface_local",false))[0]
	assert(stroke.has_surface())
	var surface=stroke.surface_target
	var config=surface.relief.duplicate(true)
	config.light=false
	surface.relief=config
	var trace=stroke.document.shapes[0]
	var before=stroke.contour(trace)
	var saved=trace.curve.get_point_position(0)
	var base=surface.document.shapes[0].curve
	base.set_point_position(1,base.get_point_position(1)+Vector2(11,0))
	var bent=stroke.contour(trace)
	assert(bent!=before)
	config=config.duplicate(true)
	config.view=-config.view
	surface.relief=config
	var turned=stroke.contour(trace)
	assert(turned!=bent)
	surface.rotation+=0.18
	var rotated=stroke.contour(trace)
	var expected=surface.global_transform*surface.surface_field().field.map(saved)
	assert((stroke.global_transform*rotated[0]).distance_to(expected)<0.01)
	assert(trace.curve.get_point_position(0)==saved)
	scene.free()
	print("PASS saved Surface Ink follows bending, relief turn and node rotation in material coordinates")
	scene=load("res://tests/proof/SurfaceClosed.tscn").instantiate()
	root.add_child(scene)
	var ring=scene.find_children("*","Node2D",true,false).filter(func(n):return n.has_method("has_surface") and n.document.get("surface_local",false))[0]
	var outline=ring.document.shapes[0]
	var tilted=ring.contour(outline)
	assert(ring.has_surface() and outline.closed and tilted[0].distance_to(tilted[-1])<0.01)
	var rest=ring.surface_target.relief.duplicate(true)
	assert(rest.pitch==45)
	rest.erase("pitch")
	ring.surface_target.relief=rest
	assert(ring.contour(outline)!=tilted)
	scene.free()
	quit()
