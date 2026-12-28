extends SceneTree

const Meter = preload("profile_meter.gd")
const Art = preload("res://addons/atelier/runtime/art.gd")
const WARMUP = 40
const SAMPLES = 180
const BENCHMARKS = ["Willow/Studio", "Wave/Pair", "Look/Playground", "Mole/Playground", "Daisy/Studio"]
const VISUALS = ["Daisy/Studio", "Willow/Studio", "Wave/Pair", "Look/Playground", "Mole/Playground", "Sprout/Travel", "Tie/Tie"]

func _initialize():
	run.call_deferred()

func start_scene(example: String) -> Node:
	var scene = load("res://examples/" + example + ".tscn").instantiate()
	root.add_child(scene)
	if example == "Wave/Pair":
		scene.repeat.button_pressed = true
		scene.play.pressed.emit()
		assert(scene.left.motion != scene.right.motion)
	elif example == "Daisy/Studio":
		assert(scene.get_node("AtelierMotion").play_clip("Daisy", 1.0, true))
		var skin = scene.get_node("daisy/Daisy/Stalk").skin_data
		assert(skin.maps.size() == 2 and scene.get_node("daisy/Daisy/Crown/Ray0").has_warp())
		print("MESH vertices=", skin.vertices.size(), " triangles=", skin.faces.size() / 3, " bones=", skin.maps.size())
	var shapes := 0
	var points := 0
	for node in scene.find_children("*", "Node2D", true, false):
		if node is Art:
			for shape in node.document.get("shapes", []):
				shapes += 1
				if shape.curve:
					points += shape.curve.point_count
	assert(points > 0)
	print("SCENE ", example, " contours=", shapes, " anchors=", points)
	return scene

func run():
	assert(DisplayServer.get_name() != "headless")
	root.size = Vector2i(1920, 1080)
	var view := root.get_viewport_rid()
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size, " ", RenderingServer.get_current_rendering_method())
	if Meter.comparing_frames():
		for example in VISUALS:
			var scene := start_scene(example)
			await capture_frames(example, scene)
			scene.queue_free()
			await process_frame
		print("PASS runtime frame comparison")
		quit()
		return

	RenderingServer.viewport_set_measure_render_time(view, true)
	for example in BENCHMARKS:
		var scene := start_scene(example)
		for i in WARMUP:
			await RenderingServer.frame_post_draw
		var rows := []
		for i in SAMPLES:
			Meter.reset()
			var start := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			rows.append(Meter.sample(view, Time.get_ticks_usec() - start))
		Meter.report(example, rows)
		if example == "Wave/Pair":
			assert(scene.right.get_parameter("surge") == null)
		scene.queue_free()
		await process_frame
	print("PASS runtime profile")
	quit()

# GPU readback and contour capture run in a separate process from timings.
func capture_frames(example: String, scene: Node):
	for i in 121:
		await RenderingServer.frame_post_draw
		if i not in [3, 10, 20, 29, 39, 50, 59, 71, 82, 97, 110, 120]:
			continue
		var image := root.get_texture().get_image()
		var rows := []
		for node in scene.find_children("*", "Node2D", true, false):
			if node is Art:
				for shape in node.document.get("shapes", []):
					if shape.curve and shape.curve.point_count > 1:
						var marks := []
						rows.append([node.contour(shape, marks), marks, node.contour(shape)])
		assert(not rows.is_empty())
		print("FRAME ", example, "/", i, " ", Meter.digest(image.get_data()), " ", Meter.digest(var_to_bytes(rows)))
