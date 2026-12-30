extends SceneTree
const Check=preload("mesh_cage_check.gd")
func _initialize():
	call_deferred("run")
func run():
	var source=load("res://tests/proof/mesh_cage_tie.tscn").instantiate()
	root.add_child(source)
	for i in 3:await process_frame
	var owner=source.get_node("Figure/tie/Tie")
	var f=FileAccess.open("res://tests/proof/mesh_cage_expected.bin",FileAccess.READ)
	var expected=f.get_var()
	assert(Check.art_state(owner)==expected,"Standalone contours must equal authoring preview")
	assert(owner.field.pose_active and owner.field.valid and owner.field.maps.size()==2)
	print("PASS standalone mesh cage: authored and F5-equivalent contour comparison")
	await pose_keys()
	quit()

const Layer=preload("res://addons/atelier/runtime/layer.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

func triangle(size:=1.0):
	return {"bounds":Rect2(0,0,size,size),"cells":Vector2i(3,3),"maps":{},
		"vertices":PackedVector2Array([Vector2.ZERO,Vector2.RIGHT*size,Vector2.DOWN*size]),
		"rings":[PackedInt32Array([0,1,2])],"faces":PackedInt32Array([0,1,2])}

func translation(v:Vector2):
	return PackedVector2Array([v,v,v])

func install(owner,base,keys,id:="bend"):
	owner.skin_data=base
	var data=base.duplicate(true)
	data.pose_keys={"source":id,"topology_signature":owner.field.topology_signature,"samples":keys}
	owner.skin_data=data

func pose_keys():
	var figure=Node2D.new()
	figure.set_meta("atelier_group",true)
	var layer=Layer.new()
	var x=Param.Shared.new()
	x.domain=[-1.0,2.0,6.0]
	x.value=2.0
	x.set_meta(Param.ID,"bend")
	figure.add_child(x)
	figure.add_child(layer)
	root.add_child(figure)
	var data=triangle(20.0)
	data.pose_offsets=translation(Vector2(-1,3))
	install(layer,data,{-3000:translation(Vector2(-6,0)),4000:translation(Vector2(8,4))})
	var m=layer.field
	var expected=layer.skin_data.duplicate(true)
	for v in [2.0,4.0,6.0,4.0,0.5,2.0,4.0]:
		x.value=v
		layer.update_skin()
		var delta=Vector2(2,1)*(v-2.0) if v>2 else Vector2(2,0)*(v-2.0)
		for i in 3:assert(m.posed[i]==m.rest[i]+data.pose_offsets[i]+delta)
		assert(m.sculpt_delta(Vector2(4,4)).is_equal_approx(delta+data.pose_offsets[0]))
		assert(m==layer.field and layer.skin_data==expected and not m.key_track.error)
		assert(not m.update(layer))
	print("PASS mesh keys: asymmetric neutral, base, forward/reverse/seek midpoint and shared line offsets")
	x.remove_meta(Param.ID)
	layer.update_skin()
	assert(m.key_track.error=="source" and m.posed[0]==data.pose_offsets[0])
	x.set_meta(Param.ID,"bend")
	var duplicate=x.duplicate()
	figure.add_child(duplicate)
	layer.update_skin()
	assert(m.key_track.error=="source" and m.posed[0]==data.pose_offsets[0])
	duplicate.free()
	layer.update_skin()
	assert(m.posed[0]==Vector2(3,5))
	for problem in ["topology","samples"]:
		var broken=expected.duplicate(true)
		if problem=="topology":broken.pose_keys.topology_signature="old"
		else:broken.pose_keys.samples[4000]=PackedVector2Array([Vector2.ZERO])
		layer.skin_data=broken
		assert(layer.field.key_track.error==problem and layer.field.posed[0]==Vector2(-1,3))
		assert(layer.skin_data==broken)
	print("PASS mesh keys: wrong topology, count, lost and duplicate source use base without rewriting")
	var fold=PackedVector2Array([Vector2.ZERO,Vector2(-3,0),Vector2(0,-1.5)])
	install(layer,triangle(),{4000:fold})
	m=layer.field
	var limited=m.posed.duplicate()
	assert(m.valid and m.key_track.limit.face==0 and m.key_track.clamped)
	assert(m.posed[1].x>0.0 and m.posed[1].x<0.001)
	for value in [2.0,6.0,4.0]:
		x.value=value
		layer.update_skin()
		assert(m.posed==(m.rest if value==2.0 else limited))
	assert(m.key_track.limit.start==0 and m.key_track.limit.end==4000)
	# A second interval folds after a harmless translation. A later valid pose
	# cannot cross the forbidden interval even when seeking from the far end.
	var step=translation(Vector2(2,1))
	for j in 3:fold[j]+=step[j]
	install(layer,triangle(),{1000:step,3000:fold,4000:step})
	m=layer.field
	assert(m.valid and m.key_track.limit.start==1000 and m.key_track.limit.end==3000)
	var safe=m.posed.duplicate()
	x.value=6.0
	layer.scale.x=-1.0
	layer.update_skin()
	assert(m.posed==safe and m.key_track.clamped and m.safety==1.0)
	print("PASS mesh keys: interior quadratic fold, direct seek, safe prefix after key and whole-owner mirror")
	var bone=Bone2D.new()
	bone.set_autocalculate_length_and_angle(false)
	bone.rest=Transform2D.IDENTITY
	bone.set_meta(Param.ID,"bone")
	figure.add_child(bone)
	layer.scale=Vector2.ONE
	var skin=triangle()
	skin.maps={"bone":PackedFloat32Array([1,1,1])}
	install(layer,skin,{4000:PackedVector2Array([Vector2.ZERO,Vector2(-0.75,0),Vector2.ZERO])})
	m=layer.field
	assert(m.valid and m.posed[1]==Vector2(0.25,0) and not m.key_track.clamped)
	bone.scale.x=0.5
	layer.update_skin()
	assert(m.valid and m.posed[1].x>0.0 and m.key_track.clamped and m.key_track.limit.face==0)
	bone.scale=Vector2.ONE
	layer.update_skin()
	assert(m.posed[1]==Vector2(0.25,0) and not m.key_track.clamped)
	figure.free()
	print("PASS mesh keys: changing bone pose recalculates the safe interval and recovers")
	var actors=load("res://examples/Runtime/DialActor.tscn")
	var a=actors.instantiate()
	var b=actors.instantiate()
	for actor in [a,b]:
		root.add_child(actor)
		var part=Layer.new()
		part.name="Sleeve"
		actor.get_node("Figure").add_child(part)
		install(part,triangle(20.0),{100:translation(Vector2(8,4))},"level_source")
	assert(a.set_parameter("level",50) and b.set_parameter("level",100))
	await process_frame
	await process_frame
	assert(a.get_node("Figure/Sleeve").field.posed[0]==Vector2(4,2))
	assert(b.get_node("Figure/Sleeve").field.posed[0]==Vector2(8,4))
	assert(b.set_parameter("level",0))
	await process_frame
	await process_frame
	assert(b.get_node("Figure/Sleeve").field.posed[0]==Vector2.ZERO)
	assert(a.get_node("Figure/Sleeve").field.posed[0]==Vector2(4,2))
	a.free()
	b.free()
	print("PASS mesh keys: Actor.set_parameter drives independent owners through existing motion channels")
