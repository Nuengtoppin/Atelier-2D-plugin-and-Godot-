extends SceneTree

func _initialize():
	call_deferred("check")

func check():
	var original=load("res://examples/Look/Studio.tscn").instantiate()
	var edited=load("res://tests/proof/Authoring.tscn").instantiate()
	root.add_child(original)
	root.add_child(edited)
	await process_frame
	var layout=edited.get_meta("_atelier_parameter_layout")
	assert(layout.parent.gaze_x==layout.parent.gaze_y and layout.folders[layout.parent.gaze_x]=="Head")
	for id in ["head_x","head_y","gaze_x","gaze_y"]:
		var param=preload("res://addons/atelier/runtime/parameter.gd")
		assert(param.find_source(edited,id).name==param.find_source(original,id).name)
	assert(edited.get_node("GazeX").parameter_title=="321")
	for t in [0.0,0.5,1.0,1.5,2.0,2.5,3.0]:
		for fig in [original,edited]:
			assert(fig.get_node("AtelierMotion").seek("Look",t))
		for source in ["HeadX","HeadY","GazeX","GazeY"]:
			assert(is_equal_approx(original.get_node(source).value,edited.get_node(source).value))
		for part in ["Shell","RightPupil","LeftPupil","RightGlint"]:
			var before=original.get_node(part)
			var after=edited.get_node(part)
			before.refresh_values()
			after.refresh_values()
			assert(before.anchors(before.document.shapes[0])==after.anchors(after.document.shapes[0]))
	assert(edited.get_node("GazeX").value==1)
	print("PASS Figure runtime: saved authoring metadata and title preserve Look interpolation and anchors")
	quit()
