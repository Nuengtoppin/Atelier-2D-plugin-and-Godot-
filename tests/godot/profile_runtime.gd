extends SceneTree

const Meter = preload("profile_meter.gd")
const Art = preload("res://addons/atelier/runtime/art.gd")
const WARMUP = 40
const SAMPLES = 180

func _initialize():
	run.call_deferred()

func run():
	assert(DisplayServer.get_name() != "headless")
	root.size = Vector2i(1920, 1080)
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size, " ", RenderingServer.get_current_rendering_method())
	for example in ["Willow/Studio", "Wave/Pair", "Look/Playground", "Mole/Playground", "Daisy/Studio"]:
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
