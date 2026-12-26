extends SceneTree

func _initialize():
	call_deferred("check")

func anchors(a):
	a.refresh_values()
	return a.anchors(a.document.shapes[0])

func check():
	var demo="--example" in OS.get_cmdline_user_args()
	var scene=load("res://examples/Keyforms/Playground.tscn" if demo else "res://tests/proof/KeyformsActor.tscn").instantiate()
	root.add_child(scene)
	var actor=scene.get_node("Actor") if demo else scene
	var fig=actor.get_node("Figure")
	assert(actor.last_error=="" and actor.controls().size()==7)
	var a=fig.get_node("RightPupil")
	var rest=anchors(a)
	if demo:
		var panel=scene.get_node("Controls")
		panel.get_node("pupil").value=1
		assert(anchors(a)[0].is_equal_approx(rest[0]+Vector2(9,-4)))
		panel.get_node("blink").value=0.5
		assert(is_equal_approx(fig.get_node("Blink").value,0.5))
		panel.get_child(-1).pressed.emit()
		assert(anchors(a)==rest)
		print("PASS example sliders and reset")
	var glint=fig.get_node("RightGlint")
	var highlight=anchors(glint)
	var pivot=Vector2(65,-10)
	for t in [0.25,0.5,0.75,1.0]:
		assert(actor.set_parameter("turn",t))
		var rotated=anchors(a)
		var center=pivot+Vector2(6,2)*t
		assert(rotated[0].distance_to(center+(rest[0]-pivot).rotated(PI*0.5*t))<0.001)
		assert(is_equal_approx(rotated[0].distance_to(rotated[2]),58.0))
		assert(anchors(glint)[0].distance_to(center+(highlight[0]-pivot).rotated(PI*0.5*t))<0.001)
		var s=a.document.shapes[0]
		for path in [a.contour(s),a.rendered_contour(s,null,Transform2D.IDENTITY)]:
			assert(path[0].distance_to(rotated[0])<0.001)
	assert(actor.set_parameter("turn",0.5))
	assert(actor.set_parameter("head_x",100))
	assert(actor.set_parameter("blink",0.5))
	var mid=anchors(a)
	assert(is_equal_approx(mid[0].distance_to(mid[2]),30.45))
	assert(mid[0].distance_to(pivot+Vector2(61,1)+Vector2(0,-15.225).rotated(PI/4))<0.001)
	assert(a.contour(a.document.shapes[0])[0].distance_to(mid[0])<0.001)
	for id in ["turn","head_x","blink"]:assert(actor.release_parameter(id))
	assert(anchors(a)==rest)
	print("PASS semantic drawing turn preserves diameter and glint orbit, combines with Head and Blink")
	for v in [0.25,0.5,1.0]:
		assert(actor.set_parameter("pupil",v))
		for i in rest.size():assert(anchors(a)[i].is_equal_approx(rest[i]+Vector2(9,-4)*v))
	assert(actor.release_parameter("pupil"))
	assert(anchors(a)==rest)
	print("PASS actor 321 quarter, half and full displacement, release")
	for v in [0.0,0.25,0.5,0.75,1.0]:
		assert(actor.set_parameter("blink",v))
		for name in ["LeftEye","RightEye"]:
			var eye=fig.get_node(name)
			var s=eye.document.shapes[0]
			var half_height=60-57*v
			assert(absf(anchors(eye)[0].y+10+half_height)<0.001)
			for path in [eye.contour(s),eye.rendered_contour(s,null,Transform2D.IDENTITY)]:
				for p in path:assert(absf(p.y+10)<=half_height+0.001)
	assert(actor.release_parameter("blink"))
	print("PASS Blink geometry at five samples for both solver and rendering")
	for xy in [Vector2(1,0),Vector2(0,1),Vector2(1,1),Vector2(0.5,0.5),Vector2(0,0)]:
		assert(actor.set_parameter("gaze_x",50+50*xy.x))
		assert(actor.set_parameter("gaze_y",50+50*xy.y))
		assert(actor.set_parameter("head_x",100))
		var first=rest[0]+Vector2(58,0)+Vector2(22,19)*xy+Vector2(-4,-3)*minf(xy.x,xy.y)
		assert(anchors(a)[0].is_equal_approx(first),str([xy,first,anchors(a)[0]]))
		assert(anchors(a)[0]==anchors(a)[-1])
	print("PASS real corner residual with neutral axes, diagonal and concurrent Head X")
	quit()
