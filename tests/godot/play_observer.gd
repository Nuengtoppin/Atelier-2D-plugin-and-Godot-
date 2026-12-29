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
		"res://tests/proof/Brush.tscn":
			var drawing: Art = scene.get_node("Figure/Ink")
			var mark=drawing.document.shapes[-1]
			assert(mark.closed and mark.even_odd and mark.compound_closed==PackedByteArray([1]))
			assert(mark.fill.a==0.5 and mark.width==0 and mark.stroke.a==0)
			assert(not drawing.compound_ink(mark,mark.curve.tessellate(),drawing.subpaths(mark)).is_empty())
		"res://tests/proof/ArtistRegion.tscn":
			var drawing: Art = scene.get_node("Figure/Ink")
			assert(drawing.document.shapes.size()==5 and drawing.document.shapes[0].closed and drawing.document.shapes[0].fill==Color("3478df"))
			for i in range(1,5):
				assert(not drawing.document.shapes[i].closed and drawing.document.shapes[i].curve.point_count==2)
		"res://tests/proof/WorkspaceActions.tscn":
			var drawing: Art = scene.get_node("Figure/Ink")
			var keyed: Art = scene.get_node("Figure/Rectangle")
			assert(drawing.document.shapes.size() == 3 and keyed.document.shapes.size() == 1)
			var shape = keyed.document.shapes[0]
			# This cage was attached but never moved. It is intentionally
			# neutral. The separate WindowArtist scene uses an active Warp.
			assert(keyed.warp and keyed.warp_space == keyed and not keyed.has_warp())
			assert(keyed.warp.grid.delta.size() == 9)
			for offset in keyed.warp.grid.delta:
				assert(offset.is_zero_approx())
			var sample: PackedVector2Array = keyed.parameters["@manual"].tracks[shape.svg_id][45]
			assert(is_equal_approx(keyed.manual_value, 45.0) and sample[1].length() > 0.1)
			var posed = keyed.anchors(shape)
			var base = keyed.base_anchors(shape)
			assert(posed.size() == sample.size())
			for i in sample.size():
				assert(posed[i].distance_to(base[i] + sample[i]) < 0.001)
			assert(scene.get_node("Figure/Skeleton2D").get_bone_count() == 1)
		"res://tests/proof/WindowArtist.tscn":
			var proof := preload("window_artist_data.gd").new(scene)
			assert(proof.mesh and proof.thread and proof.ink.driven.has("warp"))
			assert(proof.neighbor.seam_guides[0] == proof.mesh and proof.thread.patch_mask == proof.mesh)
		_:
			assert(false, scene.scene_file_path)
	for i in 12:
		await RenderingServer.frame_post_draw
	var frame := tree.root.get_texture().get_image()
	assert(not frame.is_empty())
	var colors := {}
	# A thin freehand stroke may fit entirely between 32 px samples.
	var stride := 4 if scene.scene_file_path.begins_with("res://tests/proof/") else 32
	for y in range(0, frame.get_height(), stride):
		for x in range(0, frame.get_width(), stride):
			colors[frame.get_pixel(x, y)] = true
	assert(colors.size() > 5)
	var filename: String = scene.scene_file_path.get_file().get_basename()
	var screenshot := "res://.godot/atelier_play_" + filename + ".png"
	var saved := frame.save_png(screenshot)
	assert(saved == OK)
	var info := {
		"path": scene.scene_file_path, "contours": contours, "points": points,
		"size": str(frame.get_size()), "colors": colors.size(), "pid": OS.get_process_id(),
		"device": RenderingServer.get_video_adapter_name()
	}
	var file := FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify(info))
	file.close()
