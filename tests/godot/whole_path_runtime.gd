extends SceneTree
# Loaded by a separate game process from the editor-authored test scene.
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
func mouse(at,pressed):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e,true)

func _initialize():run.call_deferred()

func run():
	var source=load("res://tests/proof/WholePath.tscn")
	var scene=source.instantiate()
	var other=source.instantiate()
	root.add_child(scene)
	root.add_child(other)
	await process_frame
	var a=scene.get_node("Figure/Silk")
	var b=other.get_node("Figure/Silk")
	var s=a.document.shapes[0]
	var t=b.document.shapes[0]
	var leaf=a.document.shapes[1]
	var m=Heat.get_map(a,s,"physics")
	assert(m.whole_path and m.pins.has(0) and m.path_value>0.25 and m.path_value<0.44)
	assert(not a.line_preview and Heat.get_map(a,leaf,"physics").path_value==1.0)
	var body=a.body_for(s)
	var quiet=b.body_for(t)
	assert(body.mobility[0]==0 and is_equal_approx(body.mobility[-1],0.12+0.88*m.path_value))
	assert(quiet!=body and quiet.p==body.p)
	other.position.x=3100
	var tip=a.get_global_transform_with_canvas()*s.matrix*body.p[-1]
	mouse(tip,true)
	assert(body.held>=0)
	var e=InputEventMouseMotion.new()
	e.position=tip+Vector2(-30,60)
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,true)
	for i in 12:await process_frame
	assert(body.p[0]==body.rest[0] and body.p[-1].distance_to(body.rest[-1])>5)
	mouse(e.position,false)
	assert(body.held==-1 and quiet.p==quiet.rest)
	print("PASS whole path game input on saved line, release, root stays pinned, second actor unchanged")
	var settings=a.soft_settings.duplicate(true)
	settings[s.svg_id].cold_rigid=true
	a.soft_settings=settings
	var effects=a.effects.duplicate(true)
	effects.line_physics[s.svg_id].path_value=0.05
	a.effects=effects
	body=a.body_for(s)
	assert(body.rods==[Vector2i(0,body.p.size()-1)] and body.mobility[0]==0)
	effects=a.effects.duplicate(true)
	effects.line_physics[s.svg_id].path_value=0.06
	a.effects=effects
	assert(a.body_for(s).rods.is_empty())
	effects=a.effects.duplicate(true)
	effects.line_physics[s.svg_id].whole_path=false
	a.effects=effects
	assert(Heat.weight(Heat.get_map(a,s,"physics"),1)<0.6)
	assert(is_equal_approx(Heat.weight(Heat.get_map(b,t,"physics"),2),m.path_value))
	print("PASS whole path cold threshold and restoration of saved local brush weights")
	compare(a,s,m)
	scene.free()
	other.free()
	await check_free_rope()
	quit()

func compare(a,s,m):
	var values=[]
	var expected=PackedVector2Array()
	for phase in ["whole","paint","mixed"]:
		var whole=phase=="whole"
		var data=a.effects.duplicate(true)
		var map=data.line_physics[s.svg_id]
		map.whole_path=whole
		map.path_value=m.path_value
		map.weights=m.weights.duplicate()
		if phase=="paint":map.weights.fill(m.path_value)
		a.effects=data
		var b=a.body_for(s)
		b.reset()
		b.held=b.p.size()-1
		b.goal=b.rest[-1]+Vector2(-23,60)
		b.wake()
		var samples=[]
		var motion=PackedVector2Array()
		for i in 160:
			var start=Time.get_ticks_usec()
			b.advance(1.0/60)
			if i>=40:samples.append(Time.get_ticks_usec()-start)
			motion.append(b.p[-1])
		if whole:expected=motion
		elif phase=="mixed":
			assert(expected[-1].distance_to(motion[-1])>0.01)
		else:
			for i in motion.size():assert(expected[i].distance_to(motion[i])<0.002)
		samples.sort()
		values.append([samples[59],samples[113]])
	print("PASS whole path and constant paint agree across 160 drag steps, solver us median/p95 whole, constant paint, mixed paint ",values)

func check_free_rope():
	var scene=load("res://tests/proof/FreeRope.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var a=scene.get_node("Figure/Silk")
	a.set_process(false)
	var s=a.document.shapes[0]
	var body=a.body_for(s)
	assert(body.config.free_rope and is_equal_approx(body.config.stretch,0.75) and body.mobility[0]==0)
	body.reset()
	var tip=a.get_global_transform_with_canvas()*s.matrix*body.p[-1]
	mouse(tip,true)
	assert(body.held>=0)
	var e=InputEventMouseMotion.new()
	e.position=tip+Vector2(-30,60)
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,true)
	for i in 120:body.advance(1.0/60)
	mouse(e.position,false)
	for i in 120:body.advance(1.0/60)
	assert(body.held==-1 and body.p[0]==body.rest[0])
	assert(body.p[-1].distance_to(body.rest[-1])>5)
	print("PASS editor-authored free rope in separate game process, pin and no return to rest after release")
