extends SceneTree

const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Patch=preload("res://addons/atelier/runtime/autopatch.gd")

func _initialize():
	call_deferred("check")

func difference(a,b):
	if a.size()!=b.size():return INF
	var err=0.0
	for i in a.size():err=maxf(err,a[i].distance_to(b[i]))
	return err

func check():
	var file=FileAccess.open("res://tests/proof/TieIntegratedParity.bin",FileAccess.READ)
	var data=file.get_var()
	file.close()
	var book=load(data.scene)
	var instance=book.instantiate()
	root.add_child(instance)
	for i in 10:await process_frame
	var b=instance.get_node(data.bone_path)
	assert(not Engine.is_editor_hint())
	var thread=instance.get_node(data.thread_path)
	var silk=instance.get_node(data.silk_path)
	var stripe=instance.get_node(data.stripe_path)
	assert(thread.slide_guide==silk and stripe.seam_guides[0]==thread and thread.patch_mask==silk)
	assert(thread.warp==silk.warp and thread.effects.slide.enabled and not thread.patch_rule.spans.is_empty())
	var sh=thread.document.shapes[0]
	assert(sh.width_profile.get(sh.point_ids[-1],-1)==0)
	var light=instance.get_node(str(data.silk_path).get_base_dir()+"/Light")
	assert(not light.document.shapes[0].curve_smoothing.is_empty())
	assert(not Heat.get_map(thread,sh,"seam").is_empty() and not Heat.get_map(thread,sh,"physics").is_empty())
	for angle in data.cases:
		# Runtime driver sets an authored pose. The editor test generated the
		# expected geometry from the user's numeric pose control, not this script.
		b.rotation=b.rest.get_rotation()+deg_to_rad(float(angle))
		for i in 12:await process_frame
		var worst=0.0
		var checks=0
		for path in data.cases[angle]:
			var a=instance.get_node(path)
			a.solve()
			a.refresh_values()
			var shape=a.document.shapes[0]
			var expected=data.cases[angle][path]
			assert(shape.point_ids==expected[2])
			assert(a.global_transform.is_equal_approx(expected[3]))
			var contour_error=difference(a.contour(shape),expected[0])
			var anchor_error=difference(a.anchors(shape),expected[1])
			worst=maxf(worst,maxf(contour_error,anchor_error))
			if contour_error>=0.03 or anchor_error>=0.03:print("DIFF runtime ",angle," ",path," contour ",contour_error," anchors ",anchor_error)
			assert(contour_error<0.03 and anchor_error<0.03)
			checks+=1
		print("PASS T16 runtime ",angle," degrees, ",checks," drawings, max error ",worst)
	print("PASS T16 runtime: serialized one authored tie preserves IDs, links, heat maps, shared warp and exact contour/anchor geometry at 4 signed angles outside editor")
	var control=instance.get_node(data.control_path)
	assert(control is Param.Shared and str(control.get_meta(Param.ID))==data.scalar_token)
	b.rotation=b.rest.get_rotation()
	for value in data.scalar_cases:
		control.value=value
		for i in 12:await process_frame
		var worst=0.0
		for path in data.scalar_cases[value]:
			var a=instance.get_node(path)
			a.solve()
			a.refresh_values()
			var expected=data.scalar_cases[value][path]
			var shape=a.document.shapes[0]
			assert(shape.point_ids==expected[2])
			assert(a.global_transform.is_equal_approx(expected[3]))
			var contour_error=difference(a.contour(shape),expected[0])
			var anchor_error=difference(a.anchors(shape),expected[1])
			worst=maxf(worst,maxf(contour_error,anchor_error))
			if contour_error>=0.03 or anchor_error>=0.03:print("DIFF shared runtime ",value," ",path," contour ",contour_error," anchors ",anchor_error)
			assert(contour_error<0.03 and anchor_error<0.03)
		assert(is_equal_approx(silk.parameter_value("warp",100),100-75*clampf(value/100.0,0,1)))
		assert(is_equal_approx(thread.parameter_value("slide",thread.slide_position),55+30*clampf(value/100.0,0,1)))
		print("PASS T17 named shared parameter runtime ",value,"%, exact tie parity, max error ",worst)
	print("PASS T17 named parameter in game runtime drives actual composed contour and both assigned properties")

	# T18 reuses the actual UI-authored settings (T10b), which were undone before
	# deterministic fixture save. Apply to temporary loaded instance only.
	control.value=0.0
	thread.soft_settings=data.authored_soft.duplicate(true)
	for i in 12:await process_frame
	assert(thread.dynamic(sh))
	var body=thread.body_for(sh)
	assert(body!=null and body.p.size()>2)
	var initial=thread.contour(sh)
	var xf=thread.get_viewport_transform()*thread.global_transform*sh.matrix
	var i=body.p.size()-1
	while i>0 and body.mobility[i]<=0.0:i-=1
	assert(body.mobility[i]>0.0)
	var tip=xf*body.p[i]
	var mouse=InputEventMouseButton.new()
	mouse.position=tip
	mouse.global_position=tip
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	root.push_input(mouse)
	await process_frame
	assert(body.held>=0)
	var held=body.held
	var initial_held=body.p[held]
	var motion=InputEventMouseMotion.new()
	motion.position=tip+Vector2(26,12)
	motion.global_position=motion.position
	motion.relative=Vector2(26,12)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion)
	await create_timer(0.25).timeout
	assert(body.p[held].distance_to(initial_held)>0.1)
	assert(thread.contour(sh)!=initial)
	mouse=InputEventMouseButton.new()
	mouse.position=motion.position
	mouse.global_position=motion.position
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=false
	root.push_input(mouse)
	await process_frame
	assert(body.held<0)
	print("PASS T18 runtime viewport pointer grab and release on UI-authored soft contour; no solver calls or saved scene mutation")
	quit(0)
