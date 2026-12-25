extends SceneTree
const P=preload("res://addons/atelier/runtime/parameter.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
func drawing(fig,name):
	for a in fig.find_children("*","Node2D",true,false):
		if a is Art and a.name==name:return a
	assert(false,"drawing missing "+name)
	return null

func render_point(a,s,point):
	var marks=[]
	var path=a.contour(s,marks)
	assert(path.size()==marks.size())
	var mark=-1
	var d=INF
	for i in marks.size():
		if absf(marks[i]-point)<d:
			d=absf(marks[i]-point)
			mark=i
	assert(mark>=0 and d<0.0001)
	return a.global_transform*s.matrix*path[mark]

func inspect(fig,wanted):
	var maximum=0.0
	for a in fig.find_children("*","Node2D",true,false):
		if not a is Art:continue
		var s=a.document.shapes[0]
		var expected=wanted[s.svg_id]
		assert(s.point_ids==expected.ids and s.fill==expected.fill and s.stroke==expected.stroke and s.width==expected.width)
		assert((fig.global_transform.affine_inverse()*a.global_transform).is_equal_approx(expected.matrix))
		for pair in [[a.contour(s),expected.contour],[a.anchors(s),expected.anchors]]:
			assert(pair[0].size()==pair[1].size())
			for i in pair[0].size():
				maximum=maxf(maximum,pair[0][i].distance_to(pair[1][i]))
	assert(maximum<0.03,"runtime error "+str(maximum))
	var fold=drawing(fig,"Fold")
	var panel=drawing(fig,"Panel")
	assert(fold.slide_guide==panel and fold.skin_owner()==panel.skin_owner())
	var a=fold.document.shapes[0]
	var b=panel.document.shapes[0]
	var rule=fold.effects.slide
	var target=b.point_ids.find(rule.target_id)
	assert(target>=0)
	var contact=render_point(fold,a,rule.index).distance_to(render_point(panel,b,target))
	assert(contact<0.03,"actual final fold anchor distance "+str(contact))
	return [maximum,contact]

func _initialize():call_deferred("check")
func check():
	var file=FileAccess.open("res://tests/proof/_library23_parity.bin",FileAccess.READ)
	assert(file!=null)
	var data=file.get_var()
	file.close()
	var scene=ResourceLoader.load(data.scene,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	root.add_child(scene)
	assert(scene.get_child_count()==3)
	assert(scene.get_child(0).scene_file_path=="res://tests/proof/_library23_source.tscn")
	assert(scene.get_child(1).scene_file_path=="" and scene.get_child(2).scene_file_path=="")
	assert(scene.get_child(1).transform.is_equal_approx(data.transform))
	assert(scene.get_children().map(func(n):return str(n.name))==data.names)
	assert(FileAccess.get_sha256("res://tests/proof/_library23_source.tscn")==data.asset_sha)
	assert(FileAccess.get_sha256("res://examples/Sleeve/SleeveStudio07.tscn")==data.source_sha)
	for angle in [0,20,40]:
		for fig in scene.get_children():
			var bone=fig.get_node("Skeleton2D/Bone_1/Bone_2")
			bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await process_frame
		var results=[]
		for j in 3:
			var fig=scene.get_child(j)
			assert(P.angle(fig.get_node("Skeleton2D/Bone_1/Bone_2"))==angle)
			results.append(inspect(fig,data.cases[angle][j]))
		print("PASS Edit23 runtime at ",angle,"°: ",results)
	scene.free()
	quit()
