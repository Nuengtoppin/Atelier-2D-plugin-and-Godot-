extends SceneTree

func _initialize():
	call_deferred("check")

func contour(art):
	return art.contour(art.document.shapes[0])

# Projection splits segments at mesh edges, so compare paths geometrically.
func deviation(a, b):
	var worst = 0.0
	for p in a:
		assert(p.is_finite())
		var nearest = INF
		for i in range(1, b.size()):
			var q = Geometry2D.get_closest_point_to_segment(p, b[i-1], b[i])
			nearest = minf(nearest, p.distance_to(q))
		worst = maxf(worst, nearest)
	return worst

func check():
	if "--pair" in OS.get_cmdline_user_args():
		await check_track(16.0 if "--revised" in OS.get_cmdline_user_args() else 11.0)
		return
	var demo = load("res://examples/Daisy/Playground.tscn").instantiate()
	root.add_child(demo)
	await process_frame
	var actor = demo.get_node("Actor")
	var tip = actor.get_node("Figure/Skeleton2D/Bone_1/Bone_2")
	var flower = actor.get_node("Figure/daisy/Daisy")
	var face = flower.get_node("Face")
	var mouth = face.get_node("Mouth")
	var crown = flower.get_node("Crown")
	var ray = crown.get_node("Ray0")
	var stalk = flower.get_node("Stalk")
	var stem = stalk.get_node("Stem")
	assert(actor.last_error == "" and actor.controls().size() == 3)
	assert(face.driver == tip and crown.driver == tip)
	assert(stem.skin_owner() == stalk and stalk.field.maps.size() == 2)
	for i in stalk.field.rest.size():
		var total = 0.0
		for weights in stalk.field.maps.values():
			assert(weights[i] >= 0.0)
			total += weights[i]
		assert(is_equal_approx(total, 1.0))
	for petal in crown.get_children():
		assert(petal.warp == ray.warp and petal.warp_space == crown)
	print("PASS Daisy reopened actor, rigid links, normalized weights and shared cage")
	var previous = contour(stem)
	var neutral = previous
	var lips = mouth.anchors(mouth.document.shapes[0])[1]
	var top = contour(ray)
	# The controls scrub time, so frame 13 is 12/23 of the action range.
	var half = 600.0 / 23.0
	assert(actor.set_parameter("smile", half))
	await process_frame
	var halfway = mouth.anchors(mouth.document.shapes[0])[1]
	assert(is_equal_approx(halfway.y - lips.y, 5.5))
	assert(is_zero_approx(tip.rotation) and contour(ray) == top)
	assert(actor.release_parameter("smile"))
	assert(actor.set_parameter("bloom", half * 2))
	await process_frame
	assert(contour(ray) != top and mouth.anchors(mouth.document.shapes[0])[1].is_equal_approx(lips))
	assert(actor.release_parameter("bloom"))
	print("PASS Daisy isolated smile halfway and bloom at peak")
	var peak = 0.0
	var max_lag = 0.0
	var max_step = 0.0
	var finished = []
	actor.action_finished.connect(func(id): finished.append(id))
	for button in demo.get_node("Actions").get_children():
		button.pressed.emit()
	for frame in 65:
		await process_frame
		var expected = tip.to_global(Vector2(tip.get_length(),0))
		max_lag = maxf(max_lag, expected.distance_to(face.to_global(Vector2(210,130))))
		assert(face.global_transform.is_equal_approx(crown.global_transform))
		assert(stalk.field.valid and not stalk.field.missing and stalk.field.safety == 1.0)
		var now = contour(stem)
		assert(now.size() >= 4 and now[0].is_equal_approx(now[-1]))
		max_step = maxf(max_step, maxf(deviation(now, previous), deviation(previous, now)))
		previous = now
		peak = maxf(peak, tip.rotation_degrees)
		if frame == 29:
			assert(now != neutral and contour(ray) != top)
			assert(mouth.anchors(mouth.document.shapes[0])[1].y > lips.y + 10)
	print("Daisy peak degrees ", peak, ", max step ", max_step, ", max head lag ", max_lag)
	assert(max_lag < 0.01 and max_step < 2 and peak > 17.9)
	assert(finished.size() == 3 and absf(tip.rotation) < 0.001)
	assert(contour(stem) == neutral)
	print("PASS Daisy three simultaneous actions, continuous stem and return to rest")
	quit()

func check_track(expected):
	var pair = load("res://examples/Daisy/Pair.tscn").instantiate()
	root.add_child(pair)
	var player = pair.get_node("AnimationPlayer")
	var left = pair.get_node("Left")
	var right = pair.get_node("Right")
	var path = "Figure/daisy/Daisy/Face/Mouth"
	var mouth = left.get_node(path)
	var still = right.get_node(path)
	assert(left.last_error == "" and right.last_error == "")
	assert(player.current_animation == "Smile" and player.is_playing())
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rest = still.anchors(still.document.shapes[0])[1]
	assert(is_equal_approx(still.parameters["@manual"].tracks.Mouth[100][1].y, expected))
	for t in [0.0, 0.5, 1.0, 1.5, 2.0]:
		player.seek(t, true)
		await process_frame
		var amount = 1.0 - absf(t - 1.0)
		assert(is_equal_approx(left.get_parameter("smile"), amount * 1200.0 / 23.0))
		var current = mouth.anchors(mouth.document.shapes[0])[1]
		assert(current.is_equal_approx(rest + Vector2(0, expected * amount)))
		assert(right.get_parameter("smile") == null)
		assert(still.anchors(still.document.shapes[0])[1].is_equal_approx(rest))
	print("PASS Daisy AnimationPlayer drives left smile only, peak ", expected)
	quit()
