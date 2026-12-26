extends SceneTree

const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Field=preload("res://addons/atelier/runtime/motion/pose_field.gd")

func _initialize():
	call_deferred("run")

func run():
	var scene=load("res://tests/proof/ParameterRanges.tscn").instantiate()
	root.add_child(scene)
	var fig=scene.get_node("Figure")
	var src=fig.get_node("Изгиб")
	var motor=fig.get_node("AtelierMotion")
	var art=fig.get_node("tie/Tie/Blade/Light")
	assert(src.domain==[-2.0,0.25,1.0] and src.value==0.25)
	src.value=-0.5
	art.refresh_values()
	var id=src.get_meta(Param.ID)
	var keys=art.parameters[id].tracks[art.document.shapes[0].svg_id]
	var delta=Param.sample(keys,art.values[id],art.document.shapes[0].curve.point_count)
	assert(delta[1].is_equal_approx(Vector2(6,0)))
	assert(motor.seek("Ranges",0.5) and is_equal_approx(src.value,-0.1875))
	motor.set_axes(Vector2(1.5,70))
	var key=motor.clips.Ranges.tracks.keys()[0]
	assert(is_equal_approx(motor.player.values[key],40.0))
	motor.stop()
	assert(src.value==-0.5)
	print("PASS runtime ranges: saved custom keys, time channel and XY interpolation match the editor")
	var old={"tracks":{"a":{"source":"xy","samples":{Vector2(175,-160):10.0}}}}
	assert(Field.bounds(old)==[-100.0,175.0,-160.0,100.0])
	assert(Field.bounds({})==Field.DEFAULT_AXES)
	print("PASS runtime ranges: original scales and legacy outlying XY keys remain reachable")
	var singleton=Param.Shared.new()
	for domain in [[0.0,0.0,1.0],[-1.0,0.0,1.0],[15.0,30.0,250.0],[-8.0,-2.0,-2.0]]:
		singleton.domain=domain
		singleton.value=domain[1]
		assert(singleton.key_position()==0)
		for edge in [0,2]:
			singleton.value=domain[edge]
			assert(is_equal_approx(singleton.display_value(singleton.key_position()),domain[edge]))
		singleton.value=500.0
		assert(singleton.value==domain[2])
	singleton.free()
	print("PASS runtime ranges: unilateral, normalized, positive above 100 and negative domains")
	quit()
