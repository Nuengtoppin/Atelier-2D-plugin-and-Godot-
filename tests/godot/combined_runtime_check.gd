extends SceneTree
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
func _initialize():call_deferred("check")
func load_data(name):
	var f=FileAccess.open("res://tests/proof/Combined_"+name+".bin",FileAccess.READ)
	var data=f.get_var()
	f.close()
	return data
func check():
	var data=load_data("PairedContact")
	var instance=load("res://tests/proof/Combined_PairedContact.tscn").instantiate()
	root.add_child(instance)
	for i in 12:await process_frame
	var source=instance.get_node(data.source)
	var target=instance.get_node(data.target)
	assert(source.slide_guide==target and source.effects.slide.paired and FX.contact_plan(source).contact)
	assert(source.contour(source.document.shapes[0])==data.source_path)
	assert(target.contour(target.document.shapes[0])==data.target_path)
	print("PASS C07 runtime actual paired-contact checkpoint exact source/target paths")
	instance.free()
	data=load_data("SharedCage")
	instance=load("res://tests/proof/Combined_SharedCage.tscn").instantiate()
	root.add_child(instance)
	for i in 12:await process_frame
	var owner=instance.get_node(data.owner)
	assert(owner.skin_data==data.skin and owner.field.pose_active)
	for path in data.paths:
		var art=owner.get_node(path)
		var paths=[]
		for shape in art.document.shapes:paths.append(art.contour(shape))
		assert(paths==data.paths[path])
	print("PASS C08 runtime actual shared silhouette checkpoint, ",data.paths.size()," separate drawings exact")
	instance.free()
	quit(0)
