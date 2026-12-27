extends SceneTree

func _initialize():call_deferred("check")

func check():
	var proof=FileAccess.open("res://tests/proof/DeformUX.bin",FileAccess.READ)
	var data=proof.get_var()
	var scene=load("res://tests/proof/DeformUX.tscn").instantiate()
	root.add_child(scene)
	for i in 6:await process_frame
	var layer=scene.get_node(data[0])
	var s=layer.document.shapes[0]
	assert(s.point_ids==data[1] and layer.field.rest==data[3] and layer.field.triangles==data[4])
	assert(not layer.warp.limited and layer.field.valid and layer.field.safety==1.0)
	var path=layer.contour(s,[])
	assert(path.size()==data[2].size())
	var error=0.0
	for i in path.size():error=maxf(error,path[i].distance_to(data[2][i]))
	assert(error<0.005)
	print("PASS Runtime Warp + Mesh ellipse, points ",path.size(),", max editor difference ",error)
	# Compare indexed and exhaustive material lookups with identical poses.
	var field=layer.field
	var reference=field.get_script().new()
	reference.configure(layer.skin_data)
	reference.posed=field.posed
	reference.face_rows.clear()
	reference.edge_rows.clear()
	for v in field.rest:
		assert(field.locate(v,field.rest)==reference.locate(v,reference.rest))
	for i in range(0,field.triangles.size(),3):
		var a=field.rest[field.triangles[i]]
		var b=field.rest[field.triangles[i+1]]
		var c=field.rest[field.triangles[i+2]]
		var center=(a+b+c)/3.0
		assert(field.locate(center,field.rest)==reference.locate(center,reference.rest))
	var fractions=[]
	var full=[]
	var sample=s.curve.tessellate(8,0.65)
	assert(field.warp(sample,fractions)==reference.warp(sample,full))
	assert(fractions==full)
	print("PASS Material bins preserve all rest vertex and triangle centroid hits, edge cuts and interpolation fractions")
	quit()
