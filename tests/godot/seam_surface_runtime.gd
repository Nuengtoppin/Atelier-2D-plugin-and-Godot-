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
	assert(decals.size()==2)
	for decal in decals:
		var leader=decal.surface_target
		var relief=leader.relief.duplicate(true)
		relief.light=false
		leader.relief=relief
		var s=decal.document.shapes[0]
		var path=decal.contour(s)
		relief=relief.duplicate(true)
		relief.view=-relief.view
		leader.relief=relief
		assert(decal.contour(s)!=path)
	scene.free()
	print("PASS saved Ink and decal follow the relief without lighting at runtime")
	quit()
