extends SceneTree
const Test=preload("mesh_anchor_check.gd")
func _initialize():
	call_deferred("run")
func run():
	var source=load("res://tests/proof/mesh_anchor_tie.tscn").instantiate()
	root.add_child(source)
	for i in 3:await process_frame
	var thread=source.get_node("Figure/Folder/Ink")
	var f=FileAccess.open("res://tests/proof/mesh_anchor_expected.bin",FileAccess.READ)
	var expected=f.get_var()
	assert(Test.point_result(thread).is_equal_approx(expected[0]))
	assert(thread.contour(thread.document.shapes[0])==expected[1] and thread.effects==expected[2])
	print("PASS mesh anchor standalone: exact authored material point and contour")
	quit()
