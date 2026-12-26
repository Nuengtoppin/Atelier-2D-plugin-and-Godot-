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
	if not demo:
		var native=load("res://tests/proof/KeyformsNative.tscn").instantiate()
		root.add_child(native)
		var player=native.get_node("AnimationPlayer")
		player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		player.play("Look")
		var turn=native.get_node("Figure/Turn")
		var path=NodePath(".:parameters/"+str(turn.get_meta("atelier_bone_id")))
		var look=player.get_animation("Look")
		var turn_track=look.find_track(path,Animation.TYPE_VALUE)
		assert(turn_track>=0)
		var isolated=look.duplicate(true)
		for i in range(isolated.get_track_count()-1,-1,-1):
			if i!=turn_track:isolated.remove_track(i)
		var test_lib=AnimationLibrary.new()
		test_lib.add_animation("Turn",isolated)
		player.add_animation_library("probe",test_lib)
		player.play("RESET")
		player.advance(0)
		player.play("probe/Turn")
		player.seek(0.5,true)
		var pupil=anchors(native.get_node("Figure/RightPupil"))
		assert(is_equal_approx(turn.value,0.5))
		assert(is_equal_approx(pupil[0].distance_to(pupil[2]),58.0))
		assert(pupil[0].distance_to(pivot+Vector2(3,1)+(rest[0]-pivot).rotated(PI/4))<0.001)
		print("PASS native Turn alone rotates 45 degrees at halfway, preserves diameter 58 and saved pivot")
		player.play("Look")
		var reference=load("res://tests/proof/Keyforms.tscn").instantiate()
		root.add_child(reference)
		for t in [0.0,0.125,0.5,0.875,1.0,1.5,2.0,2.831,3.0]:
			player.seek(t,true)
			assert(reference.get_node("AtelierMotion").seek("Look",t))
			for part in ["LeftEye","RightEye","LeftPupil","RightPupil","LeftGlint","RightGlint"]:
				var expected=anchors(reference.get_node(part))
				var actual=anchors(native.get_node("Figure/"+part))
				for i in expected.size():assert(expected[i].distance_to(actual[i])<0.001,str([part,t,i,actual[i],expected[i]]))
		print("PASS published seven-axis native Look matches Blink and both pupils at nine times")
	quit()
