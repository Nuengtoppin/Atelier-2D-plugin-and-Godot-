extends SceneTree
const Param=preload("res://addons/atelier/runtime/parameter.gd")

func _initialize():
	call_deferred("run")

func run():
	var scene=load("res://tests/proof/FigureXY.tscn").instantiate()
	root.add_child(scene)
	var fig=scene.get_node("Figure")
	var motor=fig.get_node("AtelierMotion")
	var art=fig.get_node("tie/Tie/Blade/Light")
	var defs=fig.get_meta("atelier_xy_controls")
	assert(defs.size()==2)
	var list=[]
	for label in ["Голова","Взгляд"]:
		var pair=defs.values().filter(func(row):return row.title==label)[0]
		for id in [pair.x,pair.y]:list.append(Param.find_source(fig,id))
	assert(list.map(func(n):return n.value)==[0.0,0.0,0.0,25.0])
	assert(motor.seek("Act",0.5))
	assert(list.map(func(n):return n.value)==[12.0,7.5,0.375,40.0])
	art.refresh_values()
	var token=str(list[0].get_meta(Param.ID))
	var shape=art.document.shapes[0]
	var delta=Param.sample(art.parameters[token].tracks[shape.svg_id],art.values[token],shape.curve.point_count)
	assert(delta[1].is_equal_approx(Vector2(4.8,0)))
	print("PASS runtime loads persistent figure XY pairs, applies head and gaze to the same artwork at a shared clock")
	motor.stop()
	assert(motor.play_clip("Act",1.0,false))
	motor._process(1.0)
	assert(list.map(func(n):return n.value)==[24.0,15.0,0.75,55.0])
	motor.stop()
	assert(list.map(func(n):return n.value)==[0.0,0.0,0.0,25.0])
	assert(motor.seek("Tie XY",0.0))
	motor.set_axes(Vector2(100,100))
	assert(art.driven.warp==70)
	motor.stop()
	print("PASS playback and stop restore rest values, legacy XY grid remains usable in the same scene")
	quit()
