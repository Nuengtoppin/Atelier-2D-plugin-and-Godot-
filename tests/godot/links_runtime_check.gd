extends SceneTree
const FX=preload("res://addons/atelier/runtime/effects.gd")

func _initialize():
	call_deferred("check")

func check():
	var scene=load("res://tests/proof/LinksTieReopen.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var thread=scene.get_node("Figure/tie/Tie/Folder/Ink")
	var s=thread.document.shapes[0]
	var actual=thread.contour(s)
	var f=FileAccess.open("res://tests/proof/LinksExpected.bin",FileAccess.READ)
	var expected=f.get_var()
	f.close()
	assert(expected==actual and thread.effects.slide.mode==FX.ZONE)
	var outside=FX.solve(thread,s,1)
	assert(outside.contact and outside.delta[1].length()>1)
	assert(FX.project(outside.path,outside.end,-1).point.distance_to(outside.end)<0.01)
	print("PASS links runtime: loaded actual edited tie in non-editor game process, exact saved geometry parity")
	quit()
