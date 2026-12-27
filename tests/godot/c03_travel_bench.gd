@tool
extends RefCounted

## GUI only. Uses just the APIs available on 79cae10 for a paired comparison.
const FX=preload("res://addons/atelier/runtime/art.gd").FX
const SAMPLES=240
const WARMUP=40

static func frames(tree,count):
	for i in count:await tree.process_frame

# Dispatch through the editor window so hit-testing and event routing
# contribute to the cost, like a drag initiated by an artist.
static func pointer(tree,c,point,button,pressed=true):
	var e=InputEventMouseButton.new()
	e.position=c.global_position+point
	e.global_position=e.position
	e.button_index=button
	e.pressed=pressed
	e.button_mask=(1 << (button-1)) if pressed else 0
	tree.root.push_input(e,true)

static func motion(tree,c,point,delta):
	var e=InputEventMouseMotion.new()
	e.position=c.global_position+point
	e.global_position=e.position
	e.relative=delta
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)

static func trace(name,inputs,geometry,overlay,full):
	var file=FileAccess.open("res://tests/"+name+".csv",FileAccess.WRITE)
	assert(file)
	file.store_line("frame,input_us,geometry_us,overlay_us,frame_us")
	for i in SAMPLES:
		file.store_line("%d,%d,%d,%d,%d"%[i,inputs[i],geometry[i],overlay[i],full[i]])
	file.close()

static func stats(samples):
	samples.sort()
	return "p50=%.3f ms p95=%.3f ms max=%.3f ms"%[samples[ceili(SAMPLES*0.50)-1]/1000.0,samples[ceili(SAMPLES*0.95)-1]/1000.0,samples[-1]/1000.0]

static func check(h):
	assert(DisplayServer.get_name()!="headless")
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,40)
	print("Editor scale ",EditorInterface.get_editor_scale()," viewport mouse events")
	assert(is_equal_approx(EditorInterface.get_editor_scale(),1.0))
	assert(tree.root.size==Vector2i(1920,1080),str(tree.root.size))
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sprout/Travel.tscn")
	var art=root.get_node("Figure/Ink")
	var simple="--simple-drag" in OS.get_cmdline_user_args()
	if simple:
		art.free()
		art=root.get_node("Figure/Ellipse")
	var s=art.document.shapes[0]
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,8)
	var w=h.edit_screen
	var c=w.canvas
	h.focus(art)
	w.modes.nodes.pressed.emit()
	await frames(tree,5)
	c.fit_rect(Rect2(70,50,900,390))
	if simple:
		await simple_drag(h,c,s,tree)
		return
	pointer(tree,c,h.nodes.matrix()*s.curve.get_point_position(1),MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.get_item_index(36)>=0)
	h.nodes.node_menu.hide()
	h.nodes.node_menu.id_pressed.emit(36)
	await frames(tree,8)
	var f=h.influences
	assert(w.mode=="fx" and f.art==art and f.editing())
	c.fit_rect(Rect2(70,50,900,390))
	c.zoom_at(c.size*0.5,1.0/c.zoom)
	OS.low_processor_usage_mode=false
	await frames(tree,4)
	var guide=FX.guide_path(art)
	var poses=[]
	var locations=[]
	for i in WARMUP+SAMPLES:
		var step=0.5+0.38*sin(TAU*i/80.0)
		var pos=FX.project(guide,Vector2.ZERO,step).point
		poses.append(pos)
		locations.append(h.viewport_for(art)*pos)
	print("Travel Edit | ",RenderingServer.get_video_adapter_name()," | ",tree.root.size," | canvas ",c.size," | zoom ",c.zoom," | 2 paths, 1 slide | ",WARMUP," warmup, ",SAMPLES," frames")
	pointer(tree,c,f.anchor_pixels()[1],1,true)
	assert(f.dragging and f.scrub)
	var inputs=[]
	var full=[]
	var geometry=[]
	var overlay=[]
	var err=0.0
	var draws=0
	await RenderingServer.frame_post_draw
	var previous=Time.get_ticks_usec()
	for i in WARMUP+SAMPLES:
		await tree.process_frame
		var draw=c.draw_pass
		var start=Time.get_ticks_usec()
		motion(tree,c,locations[i],locations[i]-locations[i-1] if i>0 else Vector2.ZERO)
		var elapsed=Time.get_ticks_usec()-start
		await RenderingServer.frame_post_draw
		var stamp=Time.get_ticks_usec()
		if i>=WARMUP:
			inputs.append(elapsed)
			full.append(stamp-previous)
			if "ink_geometry_us" in c:
				geometry.append(c.get("ink_geometry_us"))
				overlay.append(c.get("ink_overlay_us"))
			if c.draw_pass>draw:draws+=1
			assert(f.dragging and f.scrub and art.overlay_paths.size()==1)
			var endpoint=art.global_transform*s.matrix*art.overlay_paths[0][1][-1]
			err=maxf(err,endpoint.distance_to(poses[i]))
		previous=stamp
	pointer(tree,c,locations[-1],1,false)
	assert(draws==SAMPLES,str(draws))
	if geometry:trace("Travel",inputs,geometry,overlay,full)
	print("Travel Edit | GUI input ",stats(inputs))
	print("Travel Edit | full frame ",stats(full))
	print("Travel Edit | redraws ",draws,"/",SAMPLES," | max pointer gap ",err," world units")
	assert(inputs.size()==SAMPLES and full.size()==SAMPLES)
	if not "--baseline" in OS.get_cmdline_user_args():assert(err<0.01,str(err))
	if geometry:
		print("Travel Edit | geometry ",stats(geometry))
		print("Travel Edit | overlay ",stats(overlay))
	print("PASS C03 Travel benchmark")
	tree.quit(0)

static func simple_drag(h,c,s,tree):
	OS.low_processor_usage_mode=false
	c.zoom_at(c.size*0.5,1.0/c.zoom)
	await frames(tree,5)
	var origin=h.nodes.matrix()*s.curve.get_point_position(2)
	print("Simple Edit | ",RenderingServer.get_video_adapter_name()," | ",tree.root.size," | canvas ",c.size," | zoom ",c.zoom," | 1 path, 0 effects | ",WARMUP," warmup, ",SAMPLES," frames")
	pointer(tree,c,origin,1,true)
	assert(h.nodes.drag!=null)
	var inputs=[]
	var full=[]
	var geometry=[]
	var overlay=[]
	var draws=0
	var last=origin
	await RenderingServer.frame_post_draw
	var previous=Time.get_ticks_usec()
	for i in WARMUP+SAMPLES:
		await tree.process_frame
		var before=last
		last=origin+Vector2(64*sin(TAU*i/80.0),24*sin(TAU*i/40.0))
		var draw=c.draw_pass
		var start=Time.get_ticks_usec()
		motion(tree,c,last,last-before)
		var elapsed=Time.get_ticks_usec()-start
		await RenderingServer.frame_post_draw
		var stamp=Time.get_ticks_usec()
		if i>=WARMUP:
			assert(h.nodes.drag!=null)
			if c.draw_pass>draw:draws+=1
			inputs.append(elapsed)
			full.append(stamp-previous)
			geometry.append(c.get("ink_geometry_us"))
			overlay.append(c.get("ink_overlay_us"))
		previous=stamp
	pointer(tree,c,last,1,false)
	assert(draws==SAMPLES,str(draws))
	trace("Simple",inputs,geometry,overlay,full)
	print("Simple Edit | GUI input ",stats(inputs))
	print("Simple Edit | geometry ",stats(geometry))
	print("Simple Edit | overlay ",stats(overlay))
	print("Simple Edit | full frame ",stats(full))
	print("Simple Edit | redraws ",draws,"/",SAMPLES)
	print("PASS C06 simple drag benchmark")
	tree.quit(0)
