extends SceneTree

func _initialize():
	call_deferred("check")

func point(art):
	art.refresh_values()
	return art.anchors(art.document.shapes[0])[0]

func check():
	var demo = load("res://examples/Look/Playground.tscn").instantiate()
	root.add_child(demo)
	var player = demo.get_node("AnimationPlayer")
	var actor = demo.get_node("Actor")
	var fig = actor.get_node("Figure")
	var motor = fig.get_node("AtelierMotion")
	assert(actor.last_error == "" and player.current_animation == "Scan")
	assert(motor.clips.Look.channels.size() == 4 and fig.get_meta("atelier_xy_controls").size() == 2)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var shell = fig.get_node("Shell")
	var pupil = fig.get_node("LeftPupil")
	var ids = ["head_x", "head_y", "gaze_x", "gaze_y"]
	var nodes = [fig.get_node("HeadX"), fig.get_node("HeadY"), fig.get_node("GazeX"), fig.get_node("GazeY")]
	assert(nodes[0].domain == [-30, 0, 30] and nodes[2].domain == [0, 0.4, 1])
	var frames = [
		[0, 0, 0.4, 0], [0, 0, 1, 0], [30, 0, 0.4, -1],
		[0, -15, 0, 0], [-30, 0, 0.4, 1], [-30, 15, 1, -1], [0, 0, 0.4, 0]
	]
	for t in frames.size():
		player.seek(t, true)
		await process_frame
		var values = frames[t]
		for i in ids.size():
			assert(is_equal_approx(nodes[i].value, values[i]))
			var cursor = actor.get_parameter(ids[i])
			assert(cursor >= 0 and cursor <= 100)
			if values[i] == nodes[i].domain[1]:
				assert(is_equal_approx(cursor, 50.0) and is_zero_approx(nodes[i].key_position()))
		var head = Vector2(values[0] * 58.0 / 30.0, values[1] * 2)
		var gaze = Vector2(signf(values[2] - 0.4) * 22, values[3] * 19)
		assert(point(shell).is_equal_approx(Vector2(0, -151) + head))
		assert(point(pupil).is_equal_approx(Vector2(-65, -39) + head + gaze))
	print("PASS Look native AnimationPlayer drives independent Head and Gaze on one clip and actual vector shapes")
	player.seek(0.5, true)
	assert(is_equal_approx(actor.get_parameter("gaze_x"), 75.0))
	assert(is_equal_approx(nodes[2].value, 0.7))
	assert(point(pupil).is_equal_approx(Vector2(-54, -39)))
	player.seek(2.5, true)
	assert(is_equal_approx(nodes[2].value, 0.2))
	assert(is_equal_approx(nodes[0].value, 15.0))
	assert(point(pupil).is_equal_approx(Vector2(-47, -63.5)))
	for id in ids:assert(actor.release_parameter(id))
	assert(is_equal_approx(nodes[2].value, 0.4) and is_zero_approx(nodes[0].value))
	assert(point(pupil).is_equal_approx(Vector2(-65, -39)))
	print("PASS asymmetric interpolation, public action cursor and release to nonzero neutral")
	quit()
