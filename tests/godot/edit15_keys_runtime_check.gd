extends SceneTree

func _initialize():call_deferred("check")

func difference(a,b):
	if a.size()!=b.size():return INF
	var err=0.0
	for i in a.size():err=maxf(err,a[i].distance_to(b[i]))
	return err

func check():
	var file=FileAccess.open("res://tests/proof/Edit15Parity.bin",FileAccess.READ)
	assert(file!=null)
	var data=file.get_var()
	file.close()
	var instance=load(data.scene).instantiate()
	root.add_child(instance)
	for i in 8:await process_frame
	assert(not Engine.is_editor_hint())
	var control=instance.get_node(data.control)
	var bone=instance.get_node(data.bone)
	assert(is_equal_approx(bone.rotation-bone.rest.get_rotation(),deg_to_rad(25)))
	for val in data.cases:
		control.value=val
		for i in 8:await process_frame
		var worst=0.0
		for path in data.cases[val]:
			var a=instance.get_node(path)
			var s=a.document.shapes[0]
			a.refresh_values()
			var expected=data.cases[val][path]
			assert(s.point_ids==expected[2])
			assert(is_equal_approx(a.parameter_value("warp",100),expected[3]))
			worst=maxf(worst,maxf(difference(a.contour(s),expected[0]),difference(a.anchors(s),expected[1])))
		assert(worst<0.03)
		print("PASS Edit15 runtime: named value ",val," and individual bone pose; exact authored parity, maximum difference ",worst)
	quit()
