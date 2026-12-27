extends SceneTree

func _initialize():run.call_deferred()

static func rigid(body):
	var span=body.rods[0]
	var a=body.p[span.x]
	var b=body.p[span.y]
	if absf(a.distance_to(b)-body.rest[span.x].distance_to(body.rest[span.y]))>0.001:return false
	for i in range(span.x+1,span.y):
		if body.p[i].distance_to(Geometry2D.get_closest_point_to_segment(body.p[i],a,b))>0.001:return false
	return true

func mouse(pos,pressed):
	var e=InputEventMouseButton.new()
	e.position=pos
	e.button_index=1
	e.pressed=pressed
	e.button_mask=1 if pressed else 0
	root.push_input(e,true)

func run():
	var scene=load("res://tests/proof/TemperatureB2.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var arts=scene.find_children("*","Node2D",true,false).filter(func(a):return a.has_method("body_for") and a.soft_settings)
	assert(arts.size()==4)
	var bodies=[]
	for a in arts:bodies.append(a.body_for(a.document.shapes[0]))
	var body=bodies[0]
	var xf=arts[0].get_global_transform_with_canvas()*arts[0].document.shapes[0].matrix
	var start=xf*body.p[0]
	mouse(start,true)
	assert(body.held==0)
	var motion=InputEventMouseMotion.new()
	motion.position=start+Vector2(0,65)
	motion.button_mask=1
	root.push_input(motion,true)
	for frame in 12:await process_frame
	assert(rigid(body) and absf(body.p[0].y-body.p[body.rods[0].y].y)>0.1)
	var marks=[]
	var path=arts[0].contour(arts[0].document.shapes[0],marks)
	var span=body.rods[0]
	var samples_on_rod=0
	for i in marks.size():
		if marks[i]<=body.coordinates[span.y]:
			samples_on_rod+=1
			var q=Geometry2D.get_closest_point_to_segment(path[i],body.p[0],body.p[span.y])
			assert(path[i].distance_to(q)<0.001)
	assert(samples_on_rod>span.y+1)
	mouse(motion.position,false)
	assert(body.held==-1 and bodies[1].p==bodies[1].rest)
	print("PASS Temperature runtime mouse rotates free cold rod, independent copies")
	for count in [1,4]:
		var samples=[]
		for b in bodies:
			b.reset()
			b.held=int(b.p.size()*0.75)
			b.goal=b.p[b.held]+Vector2(0,55)
			b.wake()
		for k in 140:
			var t=Time.get_ticks_usec()
			for i in count:bodies[i].advance(1.0/60)
			if k>=20:samples.append(Time.get_ticks_usec()-t)
		samples.sort()
		for i in count:
			var b=bodies[i]
			assert(rigid(b))
			var d=b.p[b.held].distance_to(Geometry2D.get_closest_point_to_segment(b.p[b.held],b.p[b.rods[0].y],b.p[-1]))
			assert(d>1.0,str(d))
		print("PASS Temperature soft half bends with ",count," active · solver us median/p95 ",samples[59],"/",samples[113])
	var a=arts[0]
	var s=a.document.shapes[0]
	var setup=a.effects.duplicate(true)
	body.reset()
	for pins in [1,2]:
		setup.line_physics[s.svg_id].pins[(pins-1)*4]=3.0
		a.effects=setup.duplicate(true)
		body=a.body_for(s)
		body.reset()
		body.held=body.rods[0].y
		body.goal=body.rest[body.held]+Vector2(0,55)
		body.wake()
		for i in 30:body.advance(1.0/60)
		assert(body.p[0]==body.rest[0] and rigid(body))
		var reach=body.p[body.held].distance_to(body.rest[body.held])
		if pins==1:assert(reach>0.05,str(reach))
		else:assert(reach<0.001,str(reach))
	print("PASS Temperature one pin pivots, two pins hold cold span")
	quit()
