extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var scene=load("res://examples/Sleeve/PoseSleeveDemo.tscn").instantiate()
	root.add_child(scene)
	var panel=scene.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Panel")
	var bone=scene.get_node("Figure_Copy/Skeleton2D/Bone_1/Bone_2")
	var s=panel.document.shapes[0]
	var id=panel.parameters.keys()[0]
	var original=panel.parameters
	var plain=original.duplicate(true)
	plain[id].erase("bezier")
	for x in [20,10,0,40]:
		bone.rotation=bone.rest.get_rotation()+deg_to_rad(x)
		for i in 6:await process_frame
		panel.refresh_values()
		var curve=panel.pose_curve(s)
		var rendered=panel.contour(s)
		panel.parameters=plain
		var baseline=panel.contour(s)
		panel.parameters=original
		var factor=1.0 if x==20 else 0.5 if x==10 else 0.0
		var expected=s.curve.get_point_out(2)+factor*original[id].bezier.Panel[20][5]
		print("angle ",panel.values[id]," contour changed ",rendered!=baseline)
		if abs(panel.values[id]-x)>0.01 or not curve.get_point_out(2).is_equal_approx(expected) or (rendered!=baseline)!=(factor>0):
			quit(1)
			return
	print("PASS Pose runtime")
	quit()
