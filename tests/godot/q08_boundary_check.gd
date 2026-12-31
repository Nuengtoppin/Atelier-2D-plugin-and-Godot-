extends SceneTree
## The two drags reproduce an overshoot at the narrow tip of the closed
## Willow leaf. The solver polygon itself remains valid at frame 118.
const STUDIO="res://examples/Willow/Studio.tscn"
const EPS=0.001

func _initialize():run.call_deferred()

func mouse(at:Vector2,down:bool,local_coords:bool=true):
	var event=InputEventMouseButton.new()
	event.position=at
	event.global_position=at
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed=down
	root.push_input(event,local_coords)

func drag(at,prev,local_coords:bool=true):
	var event=InputEventMouseMotion.new()
	event.position=at
	event.relative=at-prev
	event.global_position=at
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,local_coords)

func capture(tag):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	assert(image.save_png("res://tests/proof/Q08-"+tag+".png")==OK)

func check_compression():
	# A valid inward curve of depth 80 cannot fit in a space of height
	# 50 after compression. Particle edges are still a valid rectangle.
	var loop=preload("res://addons/atelier/runtime/soft_body.gd").new()
	loop.rest=PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,100),Vector2(0,100)])
	loop.p=PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,50),Vector2(0,50)])
	loop.closed=true
	loop.sleeping=false
	loop.held=2
	loop.end=4
	loop.coordinates=PackedFloat32Array([0,1,2,3])
	loop.material={"knots":PackedFloat32Array([0,1,2,3,4])}
	var path=loop.rest.duplicate()
	path.insert(1,Vector2(50,80))
	path.append(path[0])
	var samples=[0.0,0.5,1.0,2.0,3.0,4.0]
	var result=loop.deform(path,samples)
	assert(loop.held==2 and loop.p[2]==Vector2(100,50))
	assert(result.marks==samples and result.path.size()==samples.size())
	assert(result.path[1]==Vector2(50,0) and result.path[3]==loop.p[2])
	assert(not Geometry2D.triangulate_polygon(result.path.slice(0,-1)).is_empty())
	print("PASS Q08 compressed inward boundary uses the safe edges and keeps every material sample")

func check_directions(stage,art,leaf):
	var count=0
	var max_error=0.0
	for z in [0.5,1.0,1.6,3.0]:
		stage.scale=Vector2(z,z)
		stage.position=Vector2(470,320)-Vector2(840,430)*z
		for k in 8:
			for reach in [13.0,24.0,42.0]:
				var body=art.body_for(leaf)
				body.reset()
				var xf=art.get_global_transform_with_canvas()*leaf.matrix
				var initial=xf*leaf.curve.get_point_position(1)
				var last=initial
				mouse(initial,true)
				var grabbed=body.held
				assert(grabbed>=0)
				for i in range(1,34):
					var at=initial+Vector2.RIGHT.rotated(k*PI/4)*reach*z*minf(1.0,i/26.0)
					drag(at,last)
					last=at
					body.advance(1.0/60)
					var points=body.p.duplicate()
					var marks=[]
					var path=art.contour(leaf,marks)
					max_error=maxf(max_error,absf(body.area(body.p)/body.area0-1.0))
					assert(body.p==points and body.held==grabbed,str(["lost drag",z,k,i,reach]))
					assert(not Geometry2D.triangulate_polygon(path.slice(0,-1)).is_empty())
					for q in body.coordinates.size():
						var index=marks.find(body.coordinates[q])
						assert(index>=0 and body.p[q].distance_to(path[index])<EPS)
					count+=1
				mouse(last,false)
				assert(body.held<0)
				body.reset()
	assert(max_error<0.05 and count==3168)
	print("PASS Q08 8 directions, 3 distances, 4 zooms, ",count," boundary samples, relative area error ",max_error)

func check_window_stretch(stage:Node2D,art:Node2D):
	# Godot localizes raw window events before they reach _unhandled_input.
	root.content_scale_size=Vector2i(960,640)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	stage.scale=Vector2(0.8,0.8)
	stage.position=Vector2(-130,-40)
	root.canvas_transform=Transform2D(0.0,Vector2(37,19))
	var shape=art.document.shapes[0]
	var rope=art.body_for(shape)
	for size in [Vector2i(960,640),Vector2i(720,480),Vector2i(1440,960),Vector2i(1120,640),Vector2i(960,800)]:
		root.size=size
		await process_frame
		await process_frame
		assert(root.size==size)
		rope.reset()
		var window_xf=root.get_final_transform()
		var xf=window_xf*root.canvas_transform*art.global_transform*shape.matrix
		var start=xf*rope.rest[-1]
		if size==Vector2i(720,480):
			# A second application of the stretch used to grab empty space.
			var miss=window_xf*start
			mouse(miss,true,false)
			assert(rope.held==-1,str(["empty hit",size,miss,rope.held]))
			mouse(miss,false,false)
		mouse(start,true,false)
		assert(rope.held==rope.p.size()-1,str(["free end",size,rope.held]))
		var end=start+Vector2(-12,-26)
		drag(end,start,false)
		assert((xf*rope.goal).distance_to(end)<EPS)
		rope.advance(1.0/60)
		assert(rope.p[0]==rope.rest[0] and rope.p[-1]!=rope.rest[-1])
		mouse(end,false,false)
		assert(rope.held==-1)
	print("PASS Q08 window stretch, letterbox offsets, empty hit and free-end drag with a pinned end")

func run():
	root.size=Vector2i(960,640)
	var scene=load(STUDIO).instantiate()
	root.add_child(scene)
	var silk=scene.get_node("Figure/Silk")
	# The same fixed timestep and input samples in headless and graphical tests.
	silk.set_process(false)
	var leaf=silk.document.shapes[1]
	var ids=leaf.point_ids.duplicate()
	var source=leaf.curve.duplicate()
	var body=silk.body_for(leaf)
	var line=silk.body_for(silk.document.shapes[0])
	var start=leaf.curve.get_point_position(1)
	var last=start
	var max_error=0.0
	var count=0
	var max_move=0.0
	for i in 151:
		if i in [12,95]:
			last=start
			mouse(start,true)
		if i in range(13,43):
			var at=start+Vector2(-0.2,-0.6)*(i-12)
			drag(at,last)
			last=at
		if i==53:mouse(last,false)
		if i in range(96,116):
			var at=start+Vector2(0.55,-0.75)*(i-95)
			drag(at,last)
			last=at
		if i==122:
			for down in [true,false]:
				var key=InputEventKey.new()
				key.pressed=down
				key.keycode=KEY_ESCAPE
				root.push_input(key,true)
			mouse(last,false)
		var held=(12<=i and i<53) or (95<=i and i<122)
		assert((body.held>=0)==held,str(["held",i,body.held]))
		var points=body.p.duplicate()
		var v=body.velocity.duplicate()
		var marks=[]
		var boundary=silk.contour(leaf,marks)
		if i==0:count=marks.size()
		assert(boundary.size()==count and marks.size()==count and boundary[-1]==boundary[0])
		assert(body.p==points and body.velocity==v and (body.held>=0)==held,str(["drawing must not reset a drag",i]))
		assert(not Geometry2D.triangulate_polygon(boundary.slice(0,-1)).is_empty(),str(["outline",i]))
		assert(not Geometry2D.triangulate_polygon(body.p).is_empty())
		for j in body.coordinates.size():
			var index=marks.find(body.coordinates[j])
			assert(index>=0 and boundary[index].distance_to(body.p[j])<EPS,str(["material point",i,j,index]))
		max_error=maxf(max_error,absf(body.area(body.p)/body.area0-1.0))
		assert(max_error<0.05)
		assert(line.held==-1 and line.p==line.rest and not silk.bodies.has("pen-3"))
		if i in [42,118]:
			var movement=body.p[body.held].distance_to(body.rest[body.held])
			assert(movement>5 and body.goal.distance_to(last)<1)
			max_move=maxf(max_move,movement)
			silk.queue_redraw()
			await capture("pull-"+str(i))
		if i==123:assert(body.sleeping and body.p==body.rest)
		body.advance(1.0/60)
	assert(leaf.point_ids==ids and body.p==body.rest and body.held==-1)
	for j in ids.size():
		assert(leaf.curve.get_point_position(j)==source.get_point_position(j))
		assert(leaf.curve.get_point_in(j)==source.get_point_in(j) and leaf.curve.get_point_out(j)==source.get_point_out(j))
	print("PASS Q08 closed leaf stays filled and grabbed through two drags, sampled displacement ",max_move,", relative solver area error ",max_error)
	print("PASS Q08 sampled knots, both neighbors, release and Esc reset without edits to the source")
	check_compression()
	check_directions(scene,silk,leaf)
	await check_window_stretch(scene,silk)
	quit()
