extends SceneTree

# The checked-in drawings and keys are the original, editor-authored example.
func _initialize():
	check.call_deferred()

func anchors(art):
	art.refresh_values()
	return art.anchors(art.document.shapes[0])

func left_edge(art):
	var path = art.contour(art.document.shapes[0])
	var x = INF
	for point in path:
		x = minf(x, point.x)
	return x

func check():
	var studio = load("res://examples/Sprout/Studio.tscn").instantiate()
	root.add_child(studio)
	var figure = studio.get_node("Figure")
	var motion = figure.get_node("AtelierMotion")
	var leaf = figure.get_node("Ellipse2")
	var face = figure.get_node("Group")
	var eyes = [face.get_node("Ellipse3"), face.get_node("Ellipse4")]
	var stalk = figure.get_node("Rectangle")
	var bone = figure.get_node("Skeleton2D/Bone_1")
	assert(stalk.driver == bone and face.driver == bone and leaf.driver == bone.get_node("Bone_2"))
	assert(motion.current == "Sprout" and motion.player.clocks.main.playing)
	motion.set_process(false)
	var clip = motion.clips.Sprout
	assert(clip.frames == 72 and clip.fps == 24 and clip.duration == 3)
	assert(clip.channels.size() == 2 and clip.tracks.size() == 1)
	assert(figure.get_node("HeadTilt").value == 0 and figure.get_node("Blink").value == 0)
	var open = [anchors(eyes[0]), anchors(eyes[1])]
	var mouth = anchors(face.get_node("Ink"))
	var tip = left_edge(leaf)
	print("PASS Sprout starts on the saved two-bone rig with two expression channels and Warp")

	# Frame 31 is at 1.25 seconds on the one-based ruler.
	motion._process(30.0 / clip.fps)
	assert(is_equal_approx(figure.get_node("HeadTilt").value, 45.0))
	assert(is_equal_approx(figure.get_node("Blink").value, 1.0))
	var tilted = anchors(face.get_node("Ink"))
	var turn = (mouth[1] - mouth[0]).angle_to(tilted[1] - tilted[0])
	assert(absf(turn - 0.5561633) < 0.001)
	for i in eyes.size():
		var blink = anchors(eyes[i])
		assert(blink[1].distance_to(blink[3]) < open[i][1].distance_to(open[i][3]) * 0.2)
		assert(absf(blink[0].distance_to(blink[2]) - open[i][0].distance_to(open[i][2])) < 0.01)
	assert(left_edge(leaf) > tip + 10.0)
	print("PASS Sprout frame 31 turns the face, narrows both eyes and rounds the leaf together")

	motion._process(31.0 / clip.fps)
	assert(is_equal_approx(figure.get_node("HeadTilt").value, 0.0))
	assert(is_equal_approx(figure.get_node("Blink").value, 0.0))
	for i in eyes.size():
		var returned = anchors(eyes[i])
		for j in returned.size():
			assert(returned[j].distance_to(open[i][j]) < 0.01)
	assert(absf(left_edge(leaf) - tip) < 0.01)
	print("PASS Sprout frame 62 restores both eyes and the bent leaf")
	quit()
