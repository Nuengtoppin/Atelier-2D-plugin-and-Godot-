extends SceneTree
func _initialize():
	call_deferred("check")

func check():
	var scene=load("res://tests/proof/TurnVariantsNative.tscn")
	var actor=scene.instantiate()
	var idle=scene.instantiate()
	root.add_child(actor)
	root.add_child(idle)
	var p=actor.get_node("AnimationPlayer")
	var turn=actor.get_node("Figure/Turn")
	var pupil=actor.get_node("Figure/RightPupil")
	var prop="parameters/"+str(turn.get_meta("atelier_bone_id"))
	p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for pair in [["Slow",0.25],["Quick",0.75],["Hold",0.0]]:
		p.play(pair[0])
		p.seek(0.5,true)
		assert(is_equal_approx(actor.get(prop),pair[1]))
	p.seek(0.9999,true)
	assert(turn.value==0.0)
	p.seek(1.0,true)
	assert(turn.value==1.0)
	p.stop()
	print("PASS native Turn variants reopen with distinct easing and an exact Hold boundary")
	var mixer=AnimationTree.new()
	var graph=AnimationNodeBlendTree.new()
	for id in ["Slow","Quick"]:
		var leaf=AnimationNodeAnimation.new()
		leaf.animation=id
		graph.add_node(id,leaf)
	graph.add_node("Turn",AnimationNodeBlend2.new())
	graph.connect_node("Turn",0,"Slow")
	graph.connect_node("Turn",1,"Quick")
	graph.connect_node("output",0,"Turn")
	mixer.tree_root=graph
	mixer.anim_player=NodePath("../AnimationPlayer")
	mixer.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	actor.add_child(mixer)
	mixer.active=true
	mixer.set("parameters/Turn/blend_amount",0.25)
	mixer.advance(0)
	mixer.advance(0.5)
	var amount=0.375
	assert(is_equal_approx(turn.value,amount) and idle.get(prop)==0.0)
	pupil.refresh_values()
	var points=pupil.anchors(pupil.document.shapes[0])
	var expected=Vector2(65,-10)+Vector2(6,2)*amount+Vector2(0,-29).rotated(amount*PI/2)
	assert(points[0].distance_to(expected)<0.001 and is_equal_approx(points[0].distance_to(points[2]),58.0))
	print("PASS AnimationTree mixes Slow and Quick to 33.75 degrees, diameter 58, second Actor idle")
	quit()
