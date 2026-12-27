extends SceneTree

const UI=preload("xy_pin_check.gd")
const Proof=preload("q09_editor_check.gd")
const SCENE="res://examples/Wave/Pair.tscn"

func _initialize():
	run.call_deferred()

func run():
	root.size=Vector2i(960,640)
	var stage=load(SCENE).instantiate()
	root.add_child(stage)
	await UI.frames(self)
	var a=stage.left
	var b=stage.right
	var motion=a.motion
	var first=a.get_node("Figure/Wave")
	var second=b.get_node("Figure/Wave")
	assert(a.last_error=="" and b.last_error=="")
	assert(a.get_node("Figure").scene_file_path==b.get_node("Figure").scene_file_path)
	assert(a.motion!=b.motion and a.controls().has("surge"))
	Proof.assert_pose(first,0,0)
	Proof.assert_pose(second,0,0)
	await Proof.shot(self,"pair-rest")
	UI.click(self,stage.play.get_global_rect().get_center())
	assert(a.get_parameter("surge")!=null)
	motion.set_process(false)
	motion._process(1.0)
	await UI.frames(self,3)
	Proof.assert_pose(first,1,1)
	Proof.assert_pose(second,0,0)
	assert(stage.horizontal.value==100 and stage.vertical.value==100)
	await Proof.shot(self,"pair-surge")
	print("PASS Q09 Wave demo starts a real action on Left and keeps Right at rest")

	UI.click(self,stage.repeat.get_global_rect().get_center())
	assert(stage.repeat.button_pressed)
	motion.set_process(false)
	motion._process(2.5)
	await UI.frames(self,3)
	Proof.assert_pose(first,0.5,0.5)
	Proof.assert_pose(second,0,0)
	var x=stage.horizontal.get_global_rect()
	UI.drag(self,x.get_center(),x.position+Vector2(1,x.size.y*0.5))
	assert(a.get_parameter("surge")==null and stage.horizontal.value==0)
	Proof.assert_pose(first,0,0.5)
	var y=stage.vertical.get_global_rect()
	UI.drag(self,y.get_center(),y.end-Vector2(1,y.size.y*0.5))
	Proof.assert_pose(first,0,1)
	Proof.assert_pose(second,0,0)
	await Proof.shot(self,"pair-manual")
	UI.click(self,stage.reset.get_global_rect().get_center())
	await UI.frames(self,2)
	assert(not stage.repeat.button_pressed and stage.horizontal.value==0 and stage.vertical.value==0)
	Proof.assert_pose(first,0,0)
	Proof.assert_pose(second,0,0)
	print("PASS Q09 Wave loop, manual XY takeover during playback, sliders and Reset")
	quit()
