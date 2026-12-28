extends Node
## Only mounted in the disposable graphical shortcut test. Confirm which
## runtime actually reached a rendered frame before the editor stops it.
const Art = preload("res://addons/atelier/runtime/art.gd")
const RECEIPT = "res://.godot/atelier_play_result.json"

func _ready():
	if not Engine.is_editor_hint():
		observe.call_deferred()

func observe():
	var tree := get_tree()
	for i in 12:
		await RenderingServer.frame_post_draw
	var scene = tree.current_scene
	var contours := 0
	var points := 0
	for node in scene.find_children("*", "Node2D", true, false):
		if node is Art:
			for shape in node.document.get("shapes", []):
				contours += 1
				if shape.curve:
					points += shape.curve.point_count
	assert(contours > 0 and points > 0)
	match scene.scene_file_path:
		"res://examples/Mole/Playground.tscn":
			assert(scene.left.motion != scene.right.motion)
			var before = scene.right.get_parameter("tilt")
			assert(scene.left.set_parameter("tilt", 4.0))
			assert(scene.right.get_parameter("tilt") == before and scene.left.get_parameter("tilt") == 4.0)
		"res://examples/Wave/Pair.tscn":
			assert(scene.left.motion != scene.right.motion)
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.position = scene.play.get_global_rect().get_center()
				click.button_index = MOUSE_BUTTON_LEFT
				click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
				click.pressed = down
				tree.root.push_input(click, true)
				await tree.process_frame
			assert(scene.left.get_parameter("surge") != null and scene.right.get_parameter("surge") == null)
		"res://examples/Willow/Studio.tscn":
			assert(scene.get_node("Figure/Willow") is Art)
		_:
			assert(false, scene.scene_file_path)
	for i in 12:
		await RenderingServer.frame_post_draw
	var frame := tree.root.get_texture().get_image()
	assert(not frame.is_empty())
	var colors := {}
	for y in range(0, frame.get_height(), 32):
		for x in range(0, frame.get_width(), 32):
			colors[frame.get_pixel(x, y)] = true
	assert(colors.size() > 5)
	var info := {
		"path": scene.scene_file_path, "contours": contours, "points": points,
		"size": str(frame.get_size()), "colors": colors.size(), "pid": OS.get_process_id(),
		"device": RenderingServer.get_video_adapter_name()
	}
	var file := FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify(info))
	file.close()
