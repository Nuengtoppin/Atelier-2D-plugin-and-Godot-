extends SceneTree

const SCENE="res://examples/Willow/Studio.tscn"
var packed

func _initialize():
	call_deferred("test")

func create():
	var actor=packed.instantiate()
	root.add_child(actor)
	return actor.get_node("Figure")

func photo(label):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var filename="res://tests/proof/willow-game-"+label+".png"
	assert(root.get_texture().get_image().save_png(ProjectSettings.globalize_path(filename))==OK)

func test():
	packed=load(SCENE)
	if "--bench-willow" in OS.get_cmdline_user_args():
		await benchmark()
		print("PASS Willow 1, 4, 8 runtime benchmark")
		quit()
		return
	var a=create()
	var b=create()
	var m=a.get_node("AtelierMotion")
	var n=b.get_node("AtelierMotion")
	var art=a.get_node("Willow")
	var s=art.document.shapes[0]
	var other=b.get_node("Willow")
	var silk=a.get_node("Silk")
	var loose=silk.document.shapes[0]
	assert(m.current=="Willow" and n.current==m.current and m.player!=n.player)
	assert(a.get_node("Breeze").patch_entries()[0].mask==a.get_node("Sun"))
	assert(b.get_node("Breeze").patch_entries()[0].mask==b.get_node("Sun"))
	assert(art.driver!=other.driver and art.driver.name=="Bone_2")
	m.pause()
	n.pause()
	b.get_parent().position=Vector2(1024,0)
	# Cross the knot and retime this in-between as another editable key.
	var ink=art.LineMotion.snapshot(s)
	var marker=ink.line_style.profile[0]
	marker.anchor=s.point_ids[1]
	marker.u=0.75
	marker.left=0.5
	var mid_profile=art.LineMotion.sample(s,{100:ink},50.0).line_style.profile
	assert(mid_profile.size()==3 and mid_profile[0].id=="Trunk0")
	assert(is_equal_approx(mid_profile[0].left,0.975))
	var profile=art.LineMotion.Profile
	var lengths=profile.lengths(s)
	var arc=profile.arc(lengths,profile.position(s,mid_profile[0]))
	assert(is_equal_approx(2*arc,profile.arc(lengths,1.75)))
	assert(art.LineMotion.sample(s,{100:ink},50.0,true)==s)
	ink.ink_visible=false
	ink.width=7
	assert(art.LineMotion.sample(s,{-70:ink},-90.0).width==7)
	assert(not art.LineMotion.sample(s,{-70:ink},-90.0).ink_visible)
	assert(art.LineMotion.sample(s,{-70:ink},60.0)==s)
	var gradient=a.get_node("Sun").document.shapes[0]
	var other_paint=art.LineMotion.snapshot(gradient)
	other_paint.fill_gradient.stops.set_color(0,Color.BLUE)
	var mixed=art.LineMotion.sample(gradient,{100:other_paint},50.0)
	var expected=gradient.fill_gradient.stops.get_color(0).lerp(Color.BLUE,0.5)
	assert(mixed.fill_gradient.stops.get_color(0).is_equal_approx(expected))
	print("PASS Q09 single stable marker across knots, hold, signed branches, gradient, visibility")
	var base=art.contour(s)
	await photo("rest")
	print("PASS Q10 Willow scene plays without editor, fork and patch dependencies resolve per actor")
	assert(m.play_action("Gust"))
	m.set_process(false)
	m._process(0.75)
	art.refresh_values()
	other.refresh_values()
	var mid=art.styled_shape(s)
	assert(is_equal_approx(mid.width,28.0) and is_equal_approx(mid.line_style.profile[1].alpha,0.68))
	assert(other.styled_shape(other.document.shapes[0]).width==25 and s.width==25)
	assert(is_equal_approx(a.get_node("Wind").value,50.0) and b.get_node("Wind").value==0.0)
	var tip=art.contour(s)[-1]-base[-1]
	assert(tip.distance_to(Vector2(18.5,11.5))<0.05,str(tip))
	await photo("mid")
	m._process(0.75)
	art.refresh_values()
	assert(is_equal_approx(art.styled_shape(s).width,31.0))
	await photo("peak")
	print("PASS Q09 action on one instance only, geometric midpoint, width 28 and alpha 68%, second instance at rest")
	var body=silk.body_for(loose)
	var other_silk=b.get_node("Silk")
	var body_b=other_silk.body_for(other_silk.document.shapes[0])
	assert(body!=body_b)
	var event=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=loose.curve.get_point_position(1)
	root.push_input(event,true)
	assert(body.held>=0 and body_b.held==-1)
	var start=body.p[body.held]
	var motion=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	for i in 12:
		motion.position=event.position+Vector2(-1,-6)*(i+1)
		root.push_input(motion,true)
		body.advance(1.0/60)
		silk.queue_redraw()
		await process_frame
	assert(body.p[body.held].distance_to(start)>20 and body_b.held<0 and body_b.sleeping)
	await photo("drag")
	event.position=motion.position
	event.pressed=false
	root.push_input(event,true)
	assert(body.held<0)
	body.reset()
	assert(body.sleeping)
	print("PASS Q08 viewport input grabbed, displaced, released and reset an elastic path, actors have separate simulation")
	m.stop()
	assert(m.play_clip("Willow",1.0,true))
	m.set_process(false)
	m._process(3.75)
	assert(is_equal_approx(a.get_node("Wind").value,50.0))
	m.stop()
	assert(not m.player and b.get_node("Wind").value==0.0)
	print("PASS Q09 loop continues after wrap, stop clears playback")
	quit()

func benchmark():
	root.size=Vector2i(1920,1080)
	print("BENCH ",RenderingServer.get_video_adapter_name()," ",root.size," 40 warmup, 240 measured frames")
	assert(root.size==Vector2i(1920,1080))
	for count in [1,4,8]:
		var actors=[]
		for i in count:
			var f=create()
			var scale_factor=1.0 if count==1 else (0.8 if count==4 else 0.5)
			var columns=2 if count==4 else 4
			var actor=f.get_parent()
			actor.position=Vector2((i%columns)*960,floorf(float(i)/columns)*640)*scale_factor
			actor.scale=Vector2.ONE*scale_factor
			actors.append(actor)
		for _i in 40:await RenderingServer.frame_post_draw
		var samples=[]
		var start=Time.get_ticks_usec()
		for _i in 240:
			await RenderingServer.frame_post_draw
			var end=Time.get_ticks_usec()
			samples.append((end-start)/1000.0)
			start=end
		var csv=FileAccess.open("res://tests/Willow-"+str(count)+".csv",FileAccess.WRITE)
		assert(csv and samples.size()==240)
		csv.store_line("frame,frame_ms")
		for i in samples.size():csv.store_line("%d,%.3f"%[i,samples[i]])
		csv.close()
		samples.sort()
		print("BENCH 1920x1080 Willow x",count," scale=",actors[0].scale.x," median=",samples[119]," p95=",samples[227]," max=",samples[-1]," ms")
		await photo("bench"+str(count))
		for actor in actors:actor.queue_free()
		await process_frame
