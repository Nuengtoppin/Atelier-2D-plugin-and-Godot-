extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var path="res://tests/proof/TimelineFinish.tscn"
	var packed=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	assert(packed is PackedScene)
	var figure=packed.instantiate()
	root.add_child(figure)
	var motion=figure.get_node("AtelierMotion")
	motion.set_process(false)
	assert(motion.current=="Look" and not motion.player.clocks.main.has("preview_range"))
	motion._process(1.25)
	assert(is_equal_approx(figure.get_node("HeadX").value,-30))
	assert(is_equal_approx(figure.get_node("HeadY").value,-15))
	motion._process(2.0)
	assert(is_equal_approx(motion.player.clocks.main.time,3.25))
	assert(is_equal_approx(figure.get_node("HeadX").value,30))
	print("PASS Reopened Timeline scene plays authored ripple keys through the full clip in game")

	var markers=[]
	motion.marker_reached.connect(func(label):markers.append(label))
	motion.seek("Look",0.0)
	var clock=motion.player.clocks.main
	clock.preview_range=Vector2(0.75,2.25)
	motion.play_clip("Look",1.0,true)
	motion._process(1.75)
	assert(markers==["start","inside","start","inside"],str(markers))
	print("PASS Bounded clock emits only in-range markers in playback order at its wrap")
	quit()
