extends SceneTree

const Art=preload("res://addons/atelier/runtime/art.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")

func _initialize():call_deferred("check")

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

func check():
	var file=FileAccess.open("res://tests/proof/Sleeve07Parity.bin",FileAccess.READ)
	assert(file!=null)
	var data=file.get_var()
	file.close()
	var scene=load(data.scene).instantiate()
	root.add_child(scene)
	for i in 12:await process_frame
	var figs=[]
	var bones=[]
	for p in data.fixtures:figs.append(scene.get_node(p))
	for p in data.bones:bones.append(scene.get_node(p))
	assert(drawing(figs[0],"Motif").warp!=drawing(figs[1],"Motif").warp)
	for angle in [0,20,40]:
		for bone in bones:bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await process_frame
		var details=[]
		for j in 2:
			assert(Param.angle(bones[j])==angle)
			details.append(inspect(figs[j],data.cases[angle][j]))
		print("PASS S09 runtime at ",angle," degrees, both sleeves independent, max contour/anchor & final stitched point error ",details)
	bones[0].rotation=bones[0].rest.get_rotation()
	for i in 12:await process_frame
	assert(Param.angle(bones[0])==0 and Param.angle(bones[1])==40)
	inspect(figs[0],data.cases[0][0])
	inspect(figs[1],data.cases[40][1])
	print("PASS S10 runtime original at neutral and copy at 40° concurrently, exact reference geometry and seams")
	scene.free()
	quit(0)
