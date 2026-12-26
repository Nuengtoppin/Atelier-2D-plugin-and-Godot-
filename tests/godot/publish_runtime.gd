extends SceneTree
const Channels=preload("res://addons/atelier/runtime/motion/channels.gd")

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
	var channel=a.get_node("Figure/AtelierMotion").clips.Other.channels[0]
	p.play("Other")
	for t in [0.0,0.123,0.125,0.55,0.9999,1.0]:
		p.seek(t,true)
		assert(is_equal_approx(a.get(gaze),0.4 if t<0.125 else (0.1 if t<1.0 else 1.0)))
	print("PASS late first key and exact native hold through 0.9999 s")
	var worst=0.0
	for i in 3001:
		var t=1.0+i/1000.0
		p.seek(t,true)
		worst=maxf(worst,absf(a.get(gaze)-Channels.sample(channel,t)))
	print("Curve and easing max absolute error ",worst)
	assert(worst<0.0001)
	print("PASS native Curve, ease in/out and smoothstep agree with Channels.sample at 3001 times")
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
	var outgoing=Channels.sample(channel,1.26)
	var incoming=Channels.sample(a.get_node("Figure/AtelierMotion").clips.Look.channels[2],0.26)
	print("endpoints ",outgoing," ",incoming)
	assert(a.get(gaze)>minf(outgoing,incoming) and a.get(gaze)<maxf(outgoing,incoming))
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
	tree.advance(0.337)
	var expected=lerpf(Channels.sample(a.get_node("Figure/AtelierMotion").clips.Look.channels[2],1.337),Channels.sample(channel,1.337),0.25)
	assert(absf(a.get(gaze)-expected)<0.0001 and b.get(gaze)==0.4)
	print("PASS native fractional mix of Curve and linear at 1.337 s")
	quit()
