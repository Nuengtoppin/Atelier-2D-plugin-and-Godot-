extends SceneTree
const Art=preload("res://addons/atelier/runtime/art.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
func _initialize():check.call_deferred()
func check():
	var f=FileAccess.open("res://tests/proof/LayerRigParity.bin",FileAccess.READ)
	assert(f!=null)
	var wanted=f.get_var()
	f.close()
	var scene=load("res://tests/proof/LayerRigSaved.tscn").instantiate()
	root.add_child(scene)
	var figure=scene.get_node("Figure")
	var bone=figure.get_node("Skeleton2D/Bone_1/Bone_2")
	for angle in [0,20,40]:
		bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await process_frame
		var max_error=0.0
		var panel
		var fold
		for art in figure.find_children("*","Node2D",true,false):
			if not art is Art:continue
			var shape=art.document.shapes[0]
			var reference=wanted[angle][shape.svg_id]
			assert(shape.point_ids==reference.ids and (figure.global_transform.affine_inverse()*art.global_transform).is_equal_approx(reference.matrix))
			for pair in [[art.contour(shape),reference.contour],[art.anchors(shape),reference.anchors]]:
				assert(pair[0].size()==pair[1].size())
				for i in pair[0].size():max_error=maxf(max_error,pair[0][i].distance_to(pair[1][i]))
			if shape.svg_id=="Panel":panel=art
			if shape.svg_id=="Fold":fold=art
		assert(max_error<0.03 and is_instance_valid(fold) and is_instance_valid(panel) and fold.slide_guide==panel and fold.skin_owner()==panel.skin_owner())
		var plan=FX.solve(fold,fold.document.shapes[0],fold.effects.slide.index)
		assert(not plan.is_empty() and FX.guide_data(fold).point.distance_to(plan.end)<0.03)
		print("PASS Layer rig runtime ",angle," degrees, max contour/anchor drift ",max_error)
	scene.free()
	quit()
