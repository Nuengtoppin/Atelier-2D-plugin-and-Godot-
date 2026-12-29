extends SceneTree
const FILE="res://tests/proof/BezierWarp.tscn"
const DATA="res://tests/proof/BezierWarp.bin"
const FX=preload("res://addons/atelier/runtime/effects.gd")

static func gap(b):
	var guide=b.slide_guide
	var s=guide.document.shapes[0]
	var a=preload("warp_links_b2_runtime.gd").anchor(b,b.effects.slide.index)
	var path=guide.global_transform*s.matrix*guide.contour(s)
	return FX.project(path,a,-1).point.distance_to(a)

func _initialize():run.call_deferred()

func run():
	var data=FileAccess.open(DATA,FileAccess.READ).get_var()
	var rotated = load("res://tests/proof/OrientedWarp.tres")
	assert(rotated.active and not rotated.limited and rotated.field.posed == data.rotated_field)
	print("PASS Runtime reproduces all rotated smooth field samples from the editor")
	var scene=load(FILE).instantiate()
	root.add_child(scene)
	await process_frame
	var control=scene.get_node(data.control)
	var a=scene.get_node(data.a)
	var b=scene.get_node(data.b)
	assert(b.slide_guide==a and a.warp==b.warp and a.warp.grid.has("bezier_v1"))
	for value in [0,50,100]:
		if value:
			var saved=load("res://tests/proof/Bezier%d.tscn"%value).instantiate()
			assert(saved.get_node(data.control).value==value)
			saved.free()
		control.value=value
		for i in 5:await process_frame
		var worst=0.0
		for j in 2:
			var art=[a,b][j]
			var s=art.document.shapes[0]
			var path=art.contour(s)
			var ref=data.cases[value][j]
			assert(s.point_ids==data.ids[j] and path.size()==ref.size())
			for k in path.size():worst=maxf(worst,path[k].distance_to(ref[k]))
		assert(worst<0.01 and gap(b)<0.01)
		print("PASS Bezier runtime ",value," drift ",worst," gap ",gap(b))
	quit()
