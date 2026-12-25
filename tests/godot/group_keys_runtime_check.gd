extends SceneTree

const Param=preload("res://addons/atelier/runtime/parameter.gd")

func _initialize():
	call_deferred("check")

func same_points(a,b):
	if a.size()!=b.size():return false
	for i in a.size():
		if not a[i].is_equal_approx(b[i]):return false
	return true

func check():
	var p=load("res://tests/proof/GroupKeysReopen.tscn").instantiate()
	root.add_child(p)
	await process_frame
	var file=FileAccess.open("res://tests/proof/GroupKeysParity.bin",FileAccess.READ)
	var data=file.get_var()
	file.close()
	var a=p.get_node(data.paths[0])
	var c=p.get_node(data.paths[1])
	var b=p.get_node(data.paths[2])
	assert(b.get_meta(Param.ID)==data.id and not Engine.is_editor_hint())
	for x in data.cases:
		b.rotation=b.rest.get_rotation()+deg_to_rad(float(x))
		await process_frame
		for i in 2:
			var n=[a,c][i]
			n.solve()
			n.refresh_values()
			var s=n.document.shapes[0]
			var ref=data.cases[x][i]
			assert(s.point_ids==ref[2] and n.preview_key.is_empty())
			assert(n.global_transform.is_equal_approx(ref[3]))
			assert(same_points(n.anchors(s),ref[0]))
			assert(same_points(n.contour(s),ref[1]))
	print("PASS group keys runtime: both Art final contour and anchors match editor at -45, 0, 22, 45, 90 degrees")
	quit(0)
