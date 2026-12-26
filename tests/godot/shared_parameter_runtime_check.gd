extends SceneTree

const Param=preload("res://addons/atelier/runtime/parameter.gd")

func _initialize():
	call_deferred("run")

func snapshot(a):
	a.refresh_values()
	var s=a.document.shapes[0]
	return {"contour":a.contour(s),"anchors":a.anchors(s),"ids":s.point_ids.duplicate(),"warp":a.parameter_value("warp",100),"slide":a.parameter_value("slide",a.slide_position)}

func equal(a,b):
	if a.ids!=b.ids or not is_equal_approx(a.warp,b.warp) or not is_equal_approx(a.slide,b.slide):return false
	for key in ["contour","anchors"]:
		if a[key].size()!=b[key].size():return false
		for i in a[key].size():
			if not a[key][i].is_equal_approx(b[key][i]):return false
	return true

func run():
	var file=FileAccess.open("res://tests/proof/TieSharedParamsParity.bin",FileAccess.READ)
	var data=file.get_var()
	var scene=load("res://tests/proof/TieSharedParams.tscn").instantiate()
	root.add_child(scene)
	var control=scene.get_node(data.control)
	assert(control is Param.Shared and str(control.get_meta(Param.ID))==data.id)
	for x in [-100,0,50,100]:
		control.value=x
		await process_frame
		await process_frame
		for i in data.paths.size():
			var a=scene.get_node(data.paths[i])
			assert(a.manual_value==0 and equal(snapshot(a),data.cases[x][i]),"Mismatch at "+str(x)+" for "+str(a.name))
	print("PASS standalone shared: 3 Art curves × 4 values (actual runtime, no editor API), same single saved source and property channels")
	# Adversarial external scene edits after warm source lookup: ambiguous IDs
	# cannot continue driving the old target, and nested Figure IDs are isolated.
	var figure=control.get_parent()
	control.value=100
	var original=scene.get_node(data.paths[0])
	original.refresh_values()
	assert(original.values[data.id]==100)
	var duplicate=Param.Shared.new()
	duplicate.set_meta(Param.ID,data.id)
	duplicate.value=-80
	figure.add_child(duplicate)
	original.refresh_values()
	assert(original.values[data.id]==0 and equal(snapshot(original),data.cases[0][0]))
	duplicate.free()
	original.refresh_values()
	assert(original.values[data.id]==100 and equal(snapshot(original),data.cases[100][0]))
	var nested=Node2D.new()
	nested.set_meta("atelier_group",true)
	figure.add_child(nested)
	control.reparent(nested)
	original.refresh_values()
	assert(original.values[data.id]==0 and equal(snapshot(original),data.cases[0][0]))
	control.reparent(figure)
	nested.free()
	original.refresh_values()
	assert(original.values[data.id]==100 and equal(snapshot(original),data.cases[100][0]))
	print("PASS standalone shared: warmed source cannot survive duplicate IDs or reparent into a different Figure")
	var controller=scene.get_node(data.controller)
	assert(controller.open("Tie XY"))
	for point in data.xy:
		controller.set_axes(point)
		await process_frame
		for i in data.paths.size():
			assert(equal(snapshot(scene.get_node(data.paths[i])),data.xy[point][i]))
	controller.stop()
	assert(equal(snapshot(original),data.cases[100][0]))
	print("PASS standalone XY: one axis point drives both property tracks; 3 Arts × 3 sampled positions match editor; stop restores named pose")
	assert(controller.seek("Shared Control Preview",0.5))
	assert(is_equal_approx(control.value,50) and equal(snapshot(original),data.cases[50][0]))
	controller.stop()
	assert(control.value==100)
	controller.run_motors()
	var motor_id=""
	for key in controller.active_motors:
		if controller.active_motors[key].kind=="shared":motor_id=key
	assert(motor_id!="")
	controller.bank.seek(motor_id,0.5)
	controller.evaluate_motors()
	assert(is_equal_approx(control.value,50) and equal(snapshot(original),data.cases[50][0]))
	controller.stop()
	assert(control.value==100 and equal(snapshot(original),data.cases[100][0]))
	print("PASS standalone parameter workflow: saved timeline and motor drive the same shared source and restore base")
	quit()
