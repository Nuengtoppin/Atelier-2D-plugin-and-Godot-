extends SceneTree

const Actor=preload("res://addons/atelier/runtime/actor.gd")

func _initialize():
	run.call_deferred()

func run():
	var scene=ResourceLoader.load("res://GroupClipboardProof.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	assert(scene is PackedScene)
	var first=actor(scene)
	var second=actor(scene)
	assert(first.last_error.is_empty() and second.last_error.is_empty())
	assert(first.motion.clips.Paste.channels[1].transitions[0.5] is Curve)
	first.motion._process(0.875)
	second.motion._process(0.625)
	assert(is_equal_approx(first.get_parameter("head_x"),-19))
	assert(second.get_parameter("head_x")>-19 and second.get_parameter("head_x")<0)
	var before=second.get_parameter("head_y")
	first.motion._process(0.25)
	assert(is_equal_approx(second.get_parameter("head_y"),before))
	print("PASS Reopened saved scene retains sub-frame keys and Curve and plays independently in two live Actors")
	quit()

func actor(scene: PackedScene):
	var node=Actor.new()
	node.clip_name="Paste"
	node.play_base=true
	var figure=scene.instantiate()
	figure.name="Figure"
	node.add_child(figure)
	root.add_child(node)
	node.motion.set_process(false)
	return node
