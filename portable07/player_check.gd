extends SceneTree

const Art=preload("res://addons/atelier/runtime/art.gd")

func _initialize():
	call_deferred("run")

func run():
	assert(not Engine.is_editor_hint())
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://portable_expected.json"))
	assert(data is Dictionary and data.size()==2)
	var scene=load("res://BadgeAuthored.tscn").instantiate()
	root.add_child(scene)
	for i in 3:await process_frame
	var maximum=0.0
	for k in data:
		var art=scene.get_node("Figure/Badge/Badge/"+k)
		assert(art is Art and art.warp)
		var s=art.document.shapes[0]
		var expected=data[k]
		assert(Array(s.point_ids)==expected.ids)
		assert(s.fill.to_html(true)==expected.fill and s.stroke.to_html(true)==expected.stroke)
		assert(is_equal_approx(s.width,expected.width))
		var actual=art.contour(s)
		assert(actual.size()==expected.coords.size())
		for j in actual.size():
			maximum=maxf(maximum,actual[j].distance_to(Vector2(expected.coords[j][0],expected.coords[j][1])))
	assert(maximum<=0.0001)
	print("PASS portable game: authored Badge in runtime-only recipient (no editor add-on), both contours match editor, max error ",maximum)
	quit(0)
