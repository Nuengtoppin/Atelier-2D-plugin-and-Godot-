extends SceneTree
# Run after --deform-ux-check on a disposable project with a real renderer.
# Frame intervals include the solver, scene update and rendering. Viewport
# timings are narrower render-server counters and can be absent on GL.
func _initialize():
	call_deferred("run")

func p95(samples):
	samples.sort()
	return samples[ceili(0.95*samples.size())-1]

func run():
	if DisplayServer.get_name()=="headless":
		printerr("A hardware renderer is required")
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	var viewport=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	var proof=FileAccess.open("res://tests/proof/DeformUX.bin",FileAccess.READ).get_var()
	var packed=load("res://tests/proof/DeformUX.tscn")
	var layers=[]
	var origins=[]
	var base=[]
	print("DEVICE ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method()," ",root.size)
	var skin={}
	for mode in ["Warp","WarpMesh","Three"]:
		var count=3 if mode=="Three" else 1
		while layers.size()<count:
			var scene=packed.instantiate()
			root.add_child(scene)
			var art=scene.get_node(proof[0])
			layers.append(art)
			base.append(art.warp.grid.duplicate(true))
			origins.append(art.global_position)
		for i in count:
			layers[i].get_parent().get_parent().position=Vector2(960 if count==1 else 320+i*640,540)-origins[i]
		if mode=="Warp":
			skin=layers[0].skin_data
			layers[0].skin_data={}
		elif mode=="WarpMesh":layers[0].skin_data=skin
		var samples=[]
		var work=[]
		var cpu=[]
		var gpu=[]
		var memory=[]
		var last=0
		var elapsed=0.0
		for frame in 151:
			await process_frame
			var t=Time.get_ticks_usec()
			for i in count:
				var candidate=base[i].duplicate(true)
				var factor=0.75+0.2*sin(0.1*frame+i)
				for j in candidate.delta.size():candidate.delta[j]*=factor
				if not layers[i].warp.try_grid(candidate):
					printerr("Invalid benchmark pose")
					quit(1)
					return
			if frame>30:work.append((Time.get_ticks_usec()-t)*0.001)
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			if frame in [30,90,150]:memory.append(Performance.get_monitor(Performance.MEMORY_STATIC))
			if frame>30:
				samples.append((now-last)*0.001)
				elapsed+=samples[-1]
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			last=now
		print("PROFILE ",mode," copies=%d N=%d FPS=%.1f frame p95 ms=%.3f viewport CPU/GPU p95 ms=%.3f/%.3f"%[count,samples.size(),1000.0*samples.size()/elapsed,p95(samples),p95(cpu),p95(gpu)])
		print("PROFILE grid update p95 ms ",p95(work)," · static bytes at frames 30/90/150 ",memory)
		var image=root.get_texture().get_image()
		assert(image.get_size()==Vector2i(1920,1080))
		for layer in layers:
			assert((mode=="Warp" or layer.field.rest.size()==307) and not layer.warp.limited)
			assert(image.get_pixelv(Vector2i(layer.global_position))!=image.get_pixel(10,10))
		assert(image.save_png("res://tests/proof/BFrames%s.png"%mode)==OK)
	print("PASS runtime frame benchmark")
	quit()
