extends SceneTree

const Proof = preload("window_artist_data.gd")

func _initialize():
	run.call_deferred()

func run():
	var scene = load(Proof.OUT)
	var first = scene.instantiate()
	var second = scene.instantiate()
	root.add_child(first)
	root.add_child(second)
	var a := Proof.new(first)
	var b := Proof.new(second)
	assert(a.ink.driver != b.ink.driver and a.ink.warp != b.ink.warp and a.mesh.field != b.mesh.field)
	assert(a.thread.body_for(a.thread.document.shapes[0]) != b.thread.body_for(b.thread.document.shapes[0]))
	assert(a.ink.driven.has("warp") and b.ink.driven.has("warp") and a.motion.bank != b.motion.bank)
	print("PASS two fresh runtime instances resolve their own bones, meshes, Warp, masks, seams and soft bodies")
	a.motion.stop()
	assert(a.ink.driven.is_empty() and b.ink.driven.has("warp"))
	var rest = a.ink.contour(a.ink.document.shapes[0])
	var start = b.ink.contour(b.ink.document.shapes[0])
	var prior: float = b.ink.driven.warp
	for i in 180:
		await process_frame
		if absf(b.ink.driven.warp - prior) > 1.0:
			break
	assert(absf(b.ink.driven.warp - prior) > 1.0 and b.ink.contour(b.ink.document.shapes[0]) != start)
	assert(a.ink.driven.is_empty() and a.ink.contour(a.ink.document.shapes[0]) == rest)
	print("PASS stopping one motor leaves the second instance advancing the saved deformation")
	quit()
