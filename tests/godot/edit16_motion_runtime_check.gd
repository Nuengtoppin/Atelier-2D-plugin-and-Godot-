extends SceneTree

func _initialize():call_deferred("check")

func difference(a,b):
	if a.size()!=b.size():return INF
	var err=0.0
	for i in a.size():err=maxf(err,a[i].distance_to(b[i]))
	return err

func compare(instance,paths,expected):
	var worst=0.0
	for i in paths.size():
		var a=instance.get_node(paths[i])
		a.refresh_values()
		var s=a.document.shapes[0]
		assert(s.point_ids==expected[i][2])
		assert(is_equal_approx(a.parameter_value("warp",100),expected[i][3]))
		worst=maxf(worst,maxf(difference(a.contour(s),expected[i][0]),difference(a.anchors(s),expected[i][1])))
	assert(worst<0.03)
	return worst

func check():
	var file=FileAccess.open("res://tests/proof/Edit16Parity.bin",FileAccess.READ)
	assert(file!=null)
	var data=file.get_var()
	file.close()
	var instance=load(data.scene).instantiate()
	root.add_child(instance)
	for i in 8:await process_frame
	assert(not Engine.is_editor_hint())
	var ctrl=instance.get_node(data.owner)
	var worst=0.0
	for t in data.time:
		assert(ctrl.seek("Time Tie",t))
		ctrl.pause()
		for i in 3:await process_frame
		worst=maxf(worst,compare(instance,data.paths,data.time[t]))
	print("PASS Edit16 runtime: live time clip at four times, max geometry difference ",worst)
	ctrl.stop()
	worst=0.0
	for q in data.xy:
		assert(ctrl.seek("XY Tie",0))
		ctrl.pause()
		ctrl.set_axes(q)
		for i in 3:await process_frame
		worst=maxf(worst,compare(instance,data.paths,data.xy[q]))
	print("PASS Edit16 runtime: live XY field at three points, max geometry difference ",worst)
	ctrl.stop()
	ctrl.run_motors()
	worst=0.0
	for phase in data.motor:
		ctrl.bank.seek(data.key,phase)
		ctrl.evaluate_motors()
		for i in 3:await process_frame
		worst=maxf(worst,compare(instance,data.paths,data.motor[phase]))
	print("PASS Edit16 runtime: assigned custom motor at three phases, max geometry difference ",worst)
	ctrl.stop()
	var baked=load("res://tests/proof/Edit16TimeBaked.scn").instantiate()
	root.add_child(baked)
	for i in 3:await process_frame
	assert(baked.select("Time Tie") and baked.sequences["Time Tie"].frames.size()==9 and not baked.commands.is_empty())
	var a=baked.sequences["Time Tie"].frames[0]
	assert(baked.seek(1.5) and baked.frame==6 and a!=baked.sequences["Time Tie"].frames[6])
	assert(baked.get_child_count()==0)
	print("PASS Edit16 runtime: time-only sampled vector scene loads and seeks with no live rig or editor UI")
	quit()
