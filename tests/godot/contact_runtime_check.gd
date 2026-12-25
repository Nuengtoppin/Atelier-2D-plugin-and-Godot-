extends SceneTree
const FX=preload("res://addons/atelier/runtime/effects.gd")

func _initialize():
	call_deferred("check")

func check():
	var scene=load("res://tests/proof/ContactTieReopen.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var a=scene.get_node("Figure/tie/Tie/Folder/Ink")
	var b=scene.get_node("Figure/tie/Tie/Blade/Silk")
	var sa=a.document.shapes[0]
	var sb=b.document.shapes[0]
	var file=FileAccess.open("res://tests/proof/ContactExpected.bin",FileAccess.READ)
	var expected=file.get_var()
	file.close()
	assert(a.contour(sa)==expected[0] and b.contour(sb)==expected[1])
	var initial=FX.contact_plan(a)
	assert(initial.contact and initial.warning=="")
	var vb=b.motion_version
	# Runtime transform with reversed query order; target first, then source.
	a.position+=Vector2(-3,0)
	var changed_b=b.contour(sb)
	var changed_a=a.contour(sa)
	assert(changed_b!=expected[1] and changed_a!=expected[0] and b.motion_version>vb)
	assert(FX.contact_plan(a).contact)
	assert(b.contour(sb)==changed_b and a.contour(sa)==changed_a)
	a.position-=Vector2(-3,0)
	assert(b.contour(sb)==expected[1] and a.contour(sa)==expected[0])
	print("PASS contact runtime: exact editor/game geometry, live transform invalidation and reverse-order stable recovery")
	var key=scene.get_node("Figure").get_instance_id()
	assert(FX.contact_figures.has(key))
	scene.free()
	assert(not FX.contact_figures.has(key))
	print("PASS contact runtime: Figure registry released on scene exit")
	quit()
