extends SceneTree

func _initialize():
	call_deferred("check")

func check():
	var packed=load("res://examples/Look/PublishTestNative.tscn")
	var a=packed.instantiate()
	var b=packed.instantiate()
	root.add_child(a)
	root.add_child(b)
	var p=a.get_node("AnimationPlayer")
	var gaze="parameters/gaze_x"
	assert(a.get(gaze)==0.4 and p.has_animation("Look") and p.has_animation("Other"))
	p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	p.play("Other")
	p.seek(1,true)
	await process_frame
	assert(a.get(gaze)==1.0 and b.get(gaze)==0.4)
	var eye=a.get_node("Figure/LeftPupil")
	eye.refresh_values()
	assert(eye.anchors(eye.document.shapes[0])[0].is_equal_approx(Vector2(-35,-39)))
	print("PASS reopened Actor follows changed Figure shape without republishing, sibling stays at 0.4")
	p.play("Look",0.5)
	p.advance(0.25)
	p.advance(0.01)
	print("transition ",a.get(gaze))
	assert(a.get(gaze)>0.3 and a.get(gaze)<0.9)
	p.advance(0.6)
	p.seek(1,true)
	assert(a.get(gaze)==0 and a.get("parameters/head_x")==-30)
	p.play("RESET")
	p.advance(0)
	assert(a.get(gaze)==0.4 and a.get("parameters/head_x")==0)
	print("PASS AnimationPlayer blends two named clips and RESET restores asymmetric neutral")
	p.stop()
	var tree=AnimationTree.new()
	tree.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var graph=AnimationNodeBlendTree.new()
	for id in ["Look","Other"]:
		var leaf=AnimationNodeAnimation.new()
		leaf.animation=id
		graph.add_node(id,leaf)
	graph.add_node("Mix",AnimationNodeBlend2.new())
	graph.connect_node("Mix",0,"Look")
	graph.connect_node("Mix",1,"Other")
	graph.connect_node("output",0,"Mix")
	tree.tree_root=graph
	tree.anim_player=NodePath("../AnimationPlayer")
	a.add_child(tree)
	tree.active=true
	tree.set("parameters/Mix/blend_amount",0.25)
	tree.advance(0)
	tree.advance(1)
	print("mix ",a.get(gaze)," ",a.get("parameters/head_x"))
	assert(is_equal_approx(a.get(gaze),0.25) and is_equal_approx(a.get("parameters/head_x"),-22.5))
	assert(b.get(gaze)==0.4 and b.get("parameters/head_x")==0)
	print("PASS native AnimationTree Blend2 on one property per source, including missing track fallback")
	quit()
