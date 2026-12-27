extends SceneTree
const Audit=preload("q12_editor_check.gd")
func _initialize():
	call_deferred("run")

func run():
	var scene=load(Audit.OUT).instantiate()
	root.add_child(scene)
	Audit.compare(scene)
	await process_frame
	await Audit.shot(self,"game")
	quit()
