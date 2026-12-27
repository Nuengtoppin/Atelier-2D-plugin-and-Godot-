extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var packed=load("res://PencilProof.tscn")
	var a=packed.instantiate()
	var b=packed.instantiate()
	root.add_child(a)
	root.add_child(b)
	await process_frame
	var ink=a.get_node("Figure/Ink")
	var shapes=ink.document.shapes
	assert(shapes.size()==2 and shapes[0].svg_id!=shapes[1].svg_id)
	for path in shapes:
		assert(not path.closed and path.fill.a==0 and path.stroke.a>0 and path.width==6.5)
		assert(path.curve.point_count==path.point_ids.size() and path.point_ids.size()>=2)
		assert(path.point_ids==b.get_node("Figure/Ink").document.shapes[shapes.find(path)].point_ids)
	print("PASS Runtime reopens both pencil contours with stable IDs and stroke material")
	quit()
