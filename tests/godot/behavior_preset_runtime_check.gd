extends SceneTree

const Actor=preload("res://addons/atelier/runtime/actor.gd")
const Controller=preload("res://addons/atelier/runtime/motion/controller.gd")
const Preset=preload("res://addons/atelier/runtime/motion/behavior_preset.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")


func _initialize():
	run.call_deferred()

func blink(id: String, duration: float, trigger: Preset.Trigger) -> Preset:
	var preset=Preset.new()
	preset.id=id
	preset.target_id="blink"
	preset.duration=duration
	preset.trigger=trigger
	preset.event="blink_now"
	return preset

func run():
	var figure=load("res://examples/Look/Studio.tscn").instantiate()
	var controller=figure.get_node("AtelierMotion")
	var clip=controller.clips.Look.duplicate(true)
	# Use the existing eye drawings, with one shared action on their scales.
	var links=[]
	for path in ["RightEye","LeftEye","RightPupil","LeftPupil","RightGlint","LeftGlint"]:
		var base=figure.get_node(path).scale.y
		clip.channels.append({
			"kind":"sy","path":path,"label":"Blink",
			"keys":{0.0:base,0.5:base*0.15,1.0:base}
		})
		links.append("node:"+path+":sy")
	clip.actions.blink={"start":0.0,"end":1.0,"lo":0.0,"hi":100.0,"links":links}
	controller.clips={"Look":clip}
	controller.autoplay=""
	var slow=blink("slow",2.0,Preset.Trigger.MANUAL)
	var quick=blink("quick",0.4,Preset.Trigger.EVENT)
	var natural=blink("natural",1.0,Preset.Trigger.AUTO)
	natural.playback=Preset.Playback.CYCLE
	natural.seed=12
	natural.interval=Vector2(0.5,1.7)
	natural.cooldown=0.2
	var gaze=Preset.new()
	gaze.id="gaze"
	gaze.target=Preset.Target.XY
	gaze.target_id="gaze_x"
	gaze.y_id="gaze_y"
	gaze.trigger=Preset.Trigger.AUTO
	gaze.playback=Preset.Playback.SWING
	gaze.duration=1.0
	gaze.from_value=Vector2(0.2,0.1)
	gaze.to_value=Vector2(0.9,0.8)
	var head=figure.get_node("HeadX")
	head.set_meta(Controller.UID,"hair_driver")
	controller.auto_motors=true
	controller.motors={"hair_driver":{"kind":"shared","id":"hair_driver","seconds":1.0,"mode":"swing","curve":"linear","low":0.0,"high":25.0}}
	controller.behavior_presets.assign([slow,gaze])
	var packed=PackedScene.new()
	assert(packed.pack(figure)==OK)
	assert(DirAccess.make_dir_recursive_absolute("user://atelier-behavior-test")==OK)
	var source="user://atelier-behavior-test/Figure.tscn"
	assert(ResourceSaver.save(packed,source)==OK)
	figure.free()
	var scene=load(source)
	var preset_resource="user://atelier-behavior-test/BlinkQuick.tres"
	assert(ResourceSaver.save(quick,preset_resource)==OK)
	var a=actor(scene,[],true)
	var b=actor(scene,[load(preset_resource),gaze],false)
	var c=actor(scene,[natural,gaze],false)
	var d=actor(scene,[natural,gaze],false)
	assert(a.last_error.is_empty() and b.last_error.is_empty() and c.last_error.is_empty() and d.last_error.is_empty())
	var source_clip=a.motion.clips.duplicate(true)
	var eye=a.get_node("Figure/RightEye")
	var other_eye=b.get_node("Figure/RightEye")
	var eye_base=eye.scale.y
	assert(a.play_behavior("slow") and b.trigger_behavior("blink_now"))
	a.motion._process(0.5)
	b.motion._process(0.2)
	assert(eye.scale.y<eye_base and other_eye.scale.y<eye.scale.y)
	assert(a.get_parameter("parameters/head_x")>0 and b.get_parameter("parameters/head_x")>0)
	assert(a.parameter_owner("head_x")=="motor" and a.parameter_owner("gaze_x")=="behavior:gaze")
	assert(a.get_parameter("parameters/gaze_x")!=b.get_parameter("parameters/gaze_x"))
	print("PASS shared Blink Action has independent slow and event-triggered quick timing; XY gaze and legacy motor advance concurrently")
	assert(a.play_action("blink"))
	a.motion._process(0.5)
	assert(is_equal_approx(eye.scale.y,eye_base*0.15))
	assert(a.release_parameter("blink"))
	assert(a.release_behavior("slow") and is_equal_approx(eye.scale.y,eye_base))
	assert(a.set_parameter("parameters/gaze_x",0.99))
	assert(a.parameter_owner("gaze_x")=="manual" and a.parameter_owner("gaze_y")=="clip:Look")
	a.motion._process(0.2)
	assert(is_equal_approx(a.get_parameter("parameters/gaze_x"),0.99) and a.get_parameter("parameters/head_x")>0)
	assert(a.release_parameter("parameters/gaze_x") and a.parameter_owner("gaze_x")=="behavior:gaze")
	assert(a.motion.clips==source_clip)
	print("PASS manual ownership, atomic XY suppression, action priority and release restore the lower writer")
	for index in 70:
		c.motion._process(0.07)
		d.motion._process(0.07)
		assert(c.motion.behavior.scheduler.slots.natural.phase==d.motion.behavior.scheduler.slots.natural.phase)
	assert(c.motion.behavior.scheduler.slots.natural.preset==d.motion.behavior.scheduler.slots.natural.preset)
	var different=actor(scene,[natural,gaze],false,31)
	different.motion._process(1.01)
	c.motion.configure_behaviors([natural],0)
	c.motion._process(1.01)
	assert(different.motion.behavior.scheduler.slots.natural.left!=c.motion.behavior.scheduler.slots.natural.left)
	var conflict=slow.duplicate()
	conflict.id="conflict"
	a.motion.configure_behaviors([slow,conflict],0)
	assert(a.motion.behavior.scheduler.slots.has("slow") and not a.play_behavior("conflict"))
	assert(a.motion.behavior.scheduler.errors[0].contains("slow / conflict"))
	print("PASS saved presets reuse resources across instances; same seed replays intervals and conflicts identify the accepted writer")
	var demo=load("res://examples/Mole/Behaviors/Pair.tscn").instantiate()
	root.add_child(demo)
	var quick_actor=demo.get_node("Quick")
	var natural_actor=demo.get_node("Natural")
	quick_actor.motion.set_process(false)
	natural_actor.motion.set_process(false)
	assert(natural_actor.behavior_status().states.blink_natural=="play")
	assert(quick_actor.behavior_status().states.blink_quick=="idle")
	demo.get_node("TriggerBlink").pressed.emit()
	assert(quick_actor.behavior_status().states.blink_quick=="play")
	quick_actor.motion._process(0.12)
	assert(quick_actor.get_node("Figure/Голова/Глаза/Закрыты").modulate.a>0)
	assert(natural_actor.get_node("Figure/Голова/Глаза/Закрыты").modulate.a==0)
	print("PASS neutral demo event button closes one Actor's existing eyelid drawing")
	check_returns(scene)
	check_action_returns(scene)
	quit()

func check_returns(scene: PackedScene):
	var gaze=Preset.new()
	gaze.id="return_gaze"
	gaze.target=Preset.Target.XY
	gaze.target_id="gaze_x"
	gaze.y_id="gaze_y"
	gaze.duration=2.0
	gaze.from_value=Vector2(0.2,-0.5)
	gaze.to_value=Vector2(0.8,0.5)
	var first=actor(scene,[gaze],false)
	var reference=actor(scene,[gaze],false)
	var original=first.motion.clips.duplicate(true)
	for node in [first,reference]:
		assert(node.motion.play_clip("Look") and node.play_behavior(gaze.id))
	assert(first.set_parameter("parameters/gaze_x",0.99))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(first.release_parameter("parameters/gaze_x",0.5))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),0.99))
	assert(first.parameter_owner("gaze_x")=="behavior:return_gaze")
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),lerpf(0.99,reference.get_parameter("parameters/gaze_x"),0.5)))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),reference.get_parameter("parameters/gaze_x")))
	print("PASS Explicit manual release eases to the advancing lower owner across two independent Actors")

	var from_x=first.get_parameter("parameters/gaze_x")
	var from_y=first.get_parameter("parameters/gaze_y")
	assert(first.release_behavior(gaze.id,0.5) and reference.release_behavior(gaze.id))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),from_x))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_y"),from_y))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),lerpf(from_x,reference.get_parameter("parameters/gaze_x"),0.5)))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_y"),lerpf(from_y,reference.get_parameter("parameters/gaze_y"),0.5)))
	assert(first.play_behavior(gaze.id))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_x"),gaze.from_value.x))
	assert(is_equal_approx(first.get_parameter("parameters/gaze_y"),gaze.from_value.y))
	assert(first.motion.clips==original)
	print("PASS XY returns both axes to the moving base and a new owner takes over immediately without changing keys")

	var extra=Param.Shared.new()
	extra.name="ReturnTest"
	extra.set_meta(Param.ID,"return_test")
	extra.value=10.0
	first.get_node("Figure").add_child(extra)
	assert(first.set_parameter("parameters/return_test",90.0))
	assert(first.release_parameter("parameters/return_test",0.5))
	assert(is_equal_approx(extra.value,90.0))
	first.motion._process(0.25)
	assert(is_equal_approx(extra.value,50.0))
	first.motion._process(0.25)
	assert(is_equal_approx(extra.value,10.0))
	assert(first.play_action("blink"))
	assert(first.release_parameter("blink"))
	print("PASS Unbound SharedParameter returns to rest and existing Action releases retain their contract")

func check_action_returns(scene: PackedScene):
	var slow=blink("release_blink",2.0,Preset.Trigger.MANUAL)
	var first=actor(scene,[slow],false)
	var reference=actor(scene,[slow],false)
	var eye=first.get_node("Figure/RightEye")
	var other_eye=reference.get_node("Figure/RightEye")
	var rest=eye.scale.y
	assert(first.play_behavior(slow.id) and reference.play_behavior(slow.id))
	assert(first.set_parameter("blink",50.0))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	var closed=eye.scale.y
	assert(first.release_parameter("blink",0.5))
	assert(is_equal_approx(eye.scale.y,closed))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(is_equal_approx(eye.scale.y,lerpf(closed,other_eye.scale.y,0.5)))
	first.motion._process(0.25)
	reference.motion._process(0.25)
	assert(is_equal_approx(eye.scale.y,other_eye.scale.y))
	print("PASS Named Blink Action smoothly returns to a running preset on a second Actor's reference clock")

	var automatic=blink("release_once",0.3,Preset.Trigger.MANUAL)
	automatic.to_value.x=0.5
	automatic.release_seconds=0.4
	var resource_path="user://atelier-behavior-test/ReleaseOnce.tres"
	assert(ResourceSaver.save(automatic,resource_path)==OK)
	var saved=ResourceLoader.load(resource_path,"",ResourceLoader.CACHE_MODE_IGNORE)
	assert(saved.release_seconds==0.4)
	first.motion.configure_behaviors([saved])
	assert(first.play_behavior(saved.id))
	first.motion._process(0.3)
	assert(is_equal_approx(eye.scale.y,rest*0.15),str(eye.scale.y))
	first.motion._process(0.2)
	assert(is_equal_approx(eye.scale.y,rest*0.575))
	first.motion._process(0.2)
	assert(is_equal_approx(eye.scale.y,rest))
	assert(is_equal_approx(other_eye.scale.y,rest*0.3625))
	print("PASS Saved BehaviorPreset returns automatically from its exact Action endpoint")

	var finished=[]
	first.action_finished.connect(func(id):finished.append(id))
	assert(first.play_action("gaze_y",4.0,false,0.5))
	first.motion._process(0.625)
	assert(finished==["gaze_y"] and first.get_parameter("gaze_y")==null)
	var y=first.get_parameter("parameters/gaze_y")
	assert(is_equal_approx(y,0.84375),str(y))
	first.motion._process(0.375)
	assert(is_zero_approx(first.get_parameter("parameters/gaze_y")))
	assert(finished==["gaze_y"])
	print("PASS Named Action automatic release accounts for frame overshoot and emits completion once")

func actor(scene: PackedScene, presets: Array, use_figure: bool, seed_offset: int=0):
	var node=Actor.new()
	node.clip_name="Look"
	node.use_figure_behaviors=use_figure
	node.behavior_seed_offset=seed_offset
	node.behavior_presets.assign(presets)
	var instance=scene.instantiate()
	instance.name="Figure"
	node.add_child(instance)
	root.add_child(node)
	node.motion.set_process(false)
	return node
