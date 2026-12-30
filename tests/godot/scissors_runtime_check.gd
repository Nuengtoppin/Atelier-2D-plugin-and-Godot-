extends SceneTree

## Run after the editor's --scissors-check in an isolated project.
## A transparent runtime viewport detects a white patch, double paint or a live mask.
const FILE := "res://tests/proof/Scissors.tscn"
const Art = preload("res://addons/atelier/runtime/art.gd")
const Profile = preload("res://addons/atelier/runtime/ink_profile.gd")


func _initialize():
	if not FileAccess.file_exists(FILE) or DisplayServer.get_name() == "headless":
		print("Requires graphical Godot and the scene from --scissors-check")
		quit(2)
		return
	run.call_deferred()


static func bounds(s) -> Rect2:
	var box = Rect2(s.curve.get_point_position(0),Vector2.ZERO)
	for i in s.curve.point_count:
		box = box.expand(s.curve.get_point_position(i))
	return box


static func _pixels(view: SubViewport) -> Image:
	for i in 3:
		await view.get_tree().process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


func separated(view: SubViewport, art):
	var paths = art.document.shapes
	var a = paths[0]
	var b = paths[1]
	var cut = a.curve.get_point_position(1)
	assert(b.curve.get_point_position(0) == cut)
	b.curve.set_point_position(0, cut+Vector2(24,0))
	art.queue_redraw()
	var moved := await _pixels(view)
	assert(moved.get_pixelv(Vector2i(cut)+Vector2i(8,0)).a == 0)
	for piece in paths:
		assert(piece.has_meta(&"_atelier_cut_tips"))
		piece.remove_meta(&"_atelier_cut_tips")
	art.queue_redraw()
	var ordinary := await _pixels(view)
	assert(moved.get_data() == ordinary.get_data())
	print("PASS moving one end restores ordinary independent stroke AA pixel for pixel")


func run():
	var view := SubViewport.new()
	view.size = Vector2i(1152,768)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var scene = load(FILE).instantiate()
	view.add_child(scene)
	var drawings = scene.find_children("*","Node2D",true,false).filter(func(n):return n is Art)
	assert(drawings.size() == 4)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	for art in drawings:
		var paths = art.document.shapes
		var s = paths[0]
		var xf: Transform2D = art.global_transform * s.matrix
		if not s.closed:
			assert(paths.size() == 2 and not paths[1].closed)
			var left = Profile.prepare(s)
			var right = Profile.prepare(paths[1])
			var pin = Profile.sample(left,1)
			assert(pin.distance_to(Profile.sample(right,0)) < 0.0001)
			var cut = xf*s.curve.get_point_position(1)
			var row := []
			for j in range(-3,4):
				row.append(roundi(image.get_pixelv(Vector2i(cut)+Vector2i(j,0)).a*255))
			print("TRACE junction coverage (bytes) ", row, " profile alpha ", roundi(pin.z*s.stroke.a*255))
			assert(row.all(func(a):return absi(a-roundi(pin.z*s.stroke.a*255)) <= 6),str(row))
			for piece in paths:
				var middle = xf*piece.curve.sample(0,0.5)
				assert(image.get_pixelv(Vector2i(middle)).a > 0.15)
			print("PASS runtime renders both Bézier pieces with equal split width and opacity pins")
			continue
		var box := bounds(s)
		var delta := Vector2(box.size.x*0.4,0)
		var empty := box.get_center()
		if paths.size()==1:
			empty += delta
		else:
			assert(art.subpaths(s).size()==1 and s.even_odd)
		var hole := image.get_pixelv(Vector2i(xf*empty))
		var ink := image.get_pixelv(Vector2i(xf*(box.get_center()-delta)))
		assert(hole.a==0.0 and absf(ink.a-s.fill.a)<0.01, str([art.name,hole,ink,s.fill]))
		print("PASS runtime ", art.name, " hole or notch alpha ", hole.a, ", fill ", ink.a, " target ", s.fill.a)
	assert(image.save_png("user://scissors_runtime.png")==OK)
	await separated(view,drawings[0])
	view.queue_free()
	await process_frame
	quit()
