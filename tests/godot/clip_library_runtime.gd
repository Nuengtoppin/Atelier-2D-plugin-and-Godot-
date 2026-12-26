extends SceneTree
const Channels=preload("res://addons/atelier/runtime/motion/channels.gd")

func _initialize():
	run.call_deferred()

func run():
	var fig=load("res://tests/proof/ClipLibrary.tscn").instantiate()
	root.add_child(fig)
	var controller=fig.get_node("AtelierMotion")
	var gaze=fig.get_node("GazeX")
	for id in ["Slow","Quick","Hold"]:
		var expected={"Slow":0.125,"Quick":0.0625,"Hold":0.0}[id]
		assert(controller.seek(id,0.125))
		assert(is_equal_approx(gaze.value,expected))
		controller.stop()
		controller.play_clip(id,1.0,false)
		controller._process(0.125)
		assert(is_equal_approx(gaze.value,expected))
		controller.stop()
	assert(controller.seek("Hold",1.0) and is_equal_approx(gaze.value,0.2))
	fig.free()
	print("PASS saved Slow / Quick / Hold independent runtime playback and custom Curve")
	var track={"kind":"parameter","keys":{0.0:0,1.0:1}}
	assert(Channels.sample(track,-0.1)==null and Channels.sample(track,0.25)==0.25)
	for mode in ["hold","ease_in","ease_out","ease_in_out"]:
		track.transitions={0.0:mode}
		assert(is_equal_approx(Channels.sample(track,0.25),{"hold":0.0,"ease_in":0.0625,"ease_out":0.4375,"ease_in_out":0.15625}[mode]))
		assert(Channels.sample(track,1.0)==1)
	for kind in Channels.DISCRETE:
		track.kind=kind
		assert(Channels.sample(track,0.75)==0)
	print("PASS legacy linear, easing, step boundaries and discrete channels")
	quit()
