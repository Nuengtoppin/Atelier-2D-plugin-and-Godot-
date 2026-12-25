extends SceneTree
const Job=preload("res://addons/atelier/editor/animate/import_document.gd")
func _initialize():
	run.call_deferred()

func run():
	var base="res://FrameQA_"+str(Time.get_ticks_usec())
	if "--demo" in OS.get_cmdline_user_args():base="res://tests/imported"
	for pair in [["neutral_fixture.fla","Badge"],["actual-neutral-xfl/DOMDocument.xml","Unpacked"],["MoleTest.fla","Mole"]]:
		var job=Job.new()
		var result=job.convert("res://tests/animate/"+pair[0],base+"/"+pair[1])
		print(result," ",job.src.errors," ",job.src.warnings)
		assert(result!="" and not job.src.errors)
		var obj=load(result).instantiate()
		root.add_child(obj)
		var motor=obj.get_node("AtelierMotion")
		if pair[1]=="Mole":
			assert(job.library.size()==3 and motor.clips.Timeline.frames==48)
			var glasses=obj.get_node("Очки/Glasses")
			var eyes=glasses.get_node("Глаза").get_children()
			assert(eyes.size()==2 and eyes[0].scene_file_path==eyes[1].scene_file_path and eyes[0]!=eyes[1])
			assert(obj.get_node("Крот/Каска").get_child_count()>0)
			var spark=obj.get_node("Искры").get_child(0)
			var lamp=obj.get_node("Фонарь/Lamp/AtelierMotion")
			assert(lamp.player.clocks.main.playing)
			lamp.seek("Timeline",0.4)
			for frame in [0,11,12,18,20,21,24,36,47,0]:
				assert(motor.seek("Timeline",frame/24.0))
				assert(spark.visible==(frame<12))
				for eye in eyes:
					assert(eye.get_node("Зрачок").get_child(0).visible==(frame<18))
					assert(eye.get_node("Зрачок").get_child(4).visible==(frame>=21))
				assert(is_equal_approx(lamp.player.clocks.main.time,0.4))
			motor.play_clip("Timeline")
			motor._process(2.125)
			assert(is_equal_approx(motor.player.clocks.main.time,0.125))
			motor.stop()
			assert(spark.visible)
		else:
			assert(obj.get_node("BadgeBase").get_child(0).document.shapes[0].curve.point_count==9)
			assert(motor.clips.Timeline.cels.size()==3)
		obj.free()
		print("PASS ",pair[1])
	quit()
