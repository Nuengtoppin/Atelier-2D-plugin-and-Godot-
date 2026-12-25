extends SceneTree
const Check=preload("mesh_cage_check.gd")
func _initialize():
	call_deferred("run")
func run():
	var source=load("res://tests/proof/mesh_cage_tie.tscn").instantiate()
	root.add_child(source)
	for i in 3:await process_frame
	var owner=source.get_node("Figure/tie/Tie")
	var f=FileAccess.open("res://tests/proof/mesh_cage_expected.bin",FileAccess.READ)
	var expected=f.get_var()
	assert(Check.art_state(owner)==expected,"Standalone contours must equal authoring preview")
	assert(owner.field.pose_active and owner.field.valid and owner.field.maps.size()==2)
	print("PASS standalone mesh cage: authored and F5-equivalent contour comparison")
	quit()
