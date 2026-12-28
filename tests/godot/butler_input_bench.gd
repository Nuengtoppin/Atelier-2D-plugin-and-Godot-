@tool
extends RefCounted
const C=preload("res://addons/atelier/editor/contour.gd")
const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const Gestures = preload("window_gesture_check.gd")
const ITERATIONS = 100
const WARMUP = 20

# Preserve the direct-Control series and forced draw for old captures.
# WindowGestures exercises routing. profile_editor measures natural frames.

static func pct(values,f):
	values.sort()
	return values[ceili(values.size()*f)-1]/1000.0

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,30)
	var w=h.edit_screen
	var canvas=w.canvas
	if not is_instance_valid(h.rig.root):w.create_figure.pressed.emit()
	else:h.focus(h.rig.root)
	w.choose("pen")
	await UI.frames(tree,8)
	var art=h.chosen
	assert(art and h.pen.target==art)
	var shape=C.fresh(art.document)
	shape.stroke=Color("512f46")
	shape.fill=Color.TRANSPARENT
	shape.width=4.0
	shape.closed=false
	for count in [6,96]:
		shape=C.copy_shape(shape)
		shape.curve.clear_points()
		shape.point_ids.clear()
		for i in count:shape.curve.add_point(Vector2(i*92,sin(i*0.3)*30),Vector2(-28,14),Vector2(28,-14))
		shape.ensure_ids()
		var doc=art.document.duplicate()
		doc.shapes=[shape]
		art.document=doc
		w.choose("nodes")
		h.nodes.sync_document()
		w.refresh()
		await UI.frames(tree,12)
		for z in [1.0,3.98,6.96]:
			canvas.zoom=z
			canvas.offset=Vector2(250,220)-(art.global_transform*shape.matrix*shape.curve.get_point_position(1))*z
			canvas.queue_redraw()
			await UI.frames(tree,8)
			var point=h.nodes.matrix()*art.document.shapes[0].curve.get_point_position(1)
			var original := Gestures.snapshot(art)
			I.mouse(canvas,point,1,true)
			assert(h.nodes.drag!=null)
			var input=[]
			var total=[]
			var draw=[]
			for i in ITERATIONS:
				var destination=point+Vector2(sin(i*0.13)*35,cos(i*0.13)*20)
				var event=InputEventMouseMotion.new()
				event.position=destination
				event.button_mask=MOUSE_BUTTON_MASK_LEFT
				var now=Time.get_ticks_usec()
				canvas._gui_input(event)
				if i%10==3:canvas.zoom_at(destination,1.15)
				if i%10==8:canvas.zoom_at(destination,1.0/1.15)
				var replied=Time.get_ticks_usec()
				await tree.process_frame
				var pre_render=Time.get_ticks_usec()
				if DisplayServer.get_name()!="headless":RenderingServer.force_draw(true)
				var done=Time.get_ticks_usec()
				if i >= WARMUP:
					input.append(replied-now)
					total.append(done-now)
					draw.append(done-pre_render)
			var cancel=InputEventKey.new()
			cancel.keycode=KEY_ESCAPE
			cancel.pressed=true
			canvas._gui_input(cancel)
			I.mouse(canvas,point,1,false)
			assert(h.nodes.drag == null and Gestures.snapshot(art) == original)
			assert(total.size() == ITERATIONS - WARMUP)
			print("BENCH count=",count," zoom=",z," input_p95_ms=",pct(input,.95)," frame_p50_ms=",pct(total,.5)," frame_p95_ms=",pct(total,.95)," frame_max_ms=",pct(total,1.0)," forced_draw_p95_ms=",pct(draw,.95)," canvas=",canvas.size," driver=",DisplayServer.get_name()," n=",total.size()," warmup=",WARMUP," route=direct_control")
			await UI.frames(tree,5)
	print("PASS Butler input benchmark 6 cases and cancellation")
