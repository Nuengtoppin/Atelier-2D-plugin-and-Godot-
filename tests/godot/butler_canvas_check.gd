@tool
extends RefCounted
const G=preload("res://addons/atelier/editor/gizmos.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const H=preload("native_history_check_helper.gd")

static func old_edge(s,xf,p):
	var best=7.0*G.scale_ui()
	var index=-1
	for i in G.Heat.count(s):
		var points=G.segment(s,xf,i)
		for j in range(1,points.size()):
			var distance=Geometry2D.get_closest_point_to_segment(p,points[j-1],points[j]).distance_to(p)
			if distance<best:best=distance;index=i
	return index

static func p95(values):
	values.sort()
	return values[ceili(values.size()*0.95)-1]

static func key(canvas,code):
	var event=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	canvas._gui_input(event)

static func motion(canvas,position,shift=false):
	var e=InputEventMouseMotion.new()
	e.position=position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.shift_pressed=shift
	canvas._gui_input(e)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var w=h.edit_screen
	var canvas=w.canvas
	w.create_figure.pressed.emit()
	w.modes.pen.pressed.emit()
	await UI.frames(tree,5)
	var art=h.chosen
	assert(w.active and art==h.pen.target)
	canvas.zoom=1.0
	canvas.offset=Vector2(70,50)
	canvas.guides.rulers=true
	# The ruler is presentation, not an authoring surface.
	I.click(canvas,Vector2(10,10))
	assert(art.document.shapes.is_empty())
	var a=Vector2(150,160)
	var b=a+Vector2(150,0)
	var c=b+Vector2(130,30)
	I.click(canvas,a)
	I.click(canvas,b)
	I.click(canvas,c)
	assert(art.document.shapes[0].curve.point_count==3)
	key(canvas,KEY_BACKSPACE)
	assert(art.document.shapes[0].curve.point_count==2,h.pen.hint.text)
	assert(h.pen.extending)
	I.click(canvas,c)
	var ids=art.document.shapes[0].point_ids.duplicate()
	var dbl=InputEventMouseButton.new()
	dbl.position=c
	dbl.button_index=MOUSE_BUTTON_LEFT
	dbl.pressed=true
	dbl.double_click=true
	canvas._gui_input(dbl)
	I.mouse(canvas,c,1,false)
	assert(art.document.shapes[0].point_ids==ids and h.pen.active=="")
	print("PASS Butler Pen Backspace and double-click finish with stable IDs; ruler blocks new point")
	w.modes.nodes.pressed.emit()
	await UI.frames(tree,3)
	var shape=art.document.shapes[0]
	var xf=h.nodes.matrix()
	var mid=xf*shape.curve.get_point_position(1)
	I.mouse(canvas,mid,1,true,false,false,true)
	motion(canvas,mid+Vector2(45,28))
	var paired=h.nodes.drag.curve.get_point_in(1)
	assert(paired.length()>0 and paired.is_equal_approx(-h.nodes.drag.curve.get_point_out(1)))
	motion(canvas,mid+Vector2(60,-20),true)
	I.mouse(canvas,mid+Vector2(60,-20),1,false,true)
	var changed=art.document.shapes[0]
	assert(changed.curve.get_point_in(1).is_equal_approx(paired) and not paired.is_equal_approx(-changed.curve.get_point_out(1)))
	assert(C.node_mode(changed,1)==0 and changed.point_ids==ids)
	print("PASS Butler symmetric handles become independent during one gesture; IDs unchanged")
	# Long path, with an arc whose ends are on opposite sides of the view.
	var long=C.copy_shape(changed)
	long.curve.clear_points()
	long.point_ids.clear()
	for i in 96:
		var pos=Vector2(i*92,sin(i*0.3)*30)
		long.curve.add_point(pos,Vector2(-28,14),Vector2(28,-14))
	long.ensure_ids()
	var before=[]
	var after=[]
	for z in [1.0,3.98,6.96,8.0]:
		var transform=Transform2D(Vector2(z,0),Vector2(0,z),Vector2(120,200))
		for i in 12:
			var q=transform*Vector2(45+i*1.25,8)
			var now=Time.get_ticks_usec()
			var original=old_edge(long,transform,q)
			before.append(Time.get_ticks_usec()-now)
			now=Time.get_ticks_usec()
			var candidate=G.edge_at(long,transform,q)
			after.append(Time.get_ticks_usec()-now)
			assert(original==candidate)
	assert(G.hull_intersects([Vector2(-100,300),Vector2(200,100),Vector2(500,100),Vector2(900,300)],Rect2(50,50,500,500)))
	print("PASS Butler long curve hover identical to prior picks, p95 before/after microseconds ",p95(before)," / ",p95(after))
	# Use the actual canvas routing, not only the mathematical hit-test.
	var doc=art.document.duplicate()
	doc.shapes=[long]
	art.document=doc
	h.nodes.sync_document()
	w.refresh()
	await UI.frames(tree,6)
	var samples=[]
	var frames=[]
	for z in [1.0,3.98,6.96]:
		canvas.zoom=z
		canvas.offset=Vector2(180,180)-art.global_transform*long.matrix*long.curve.get_point_position(1)*z
		var point=h.nodes.matrix()*art.document.shapes[0].curve.get_point_position(1)
		I.mouse(canvas,point,1,true)
		assert(h.nodes.drag!=null)
		for i in 20:
			var destination=point+Vector2(sin(i*0.3)*35,cos(i*0.3)*20)
			var now=Time.get_ticks_usec()
			motion(canvas,destination)
			if i in [3,9,15]:canvas.zoom_at(destination,1.15 if i!=9 else 1.0/1.15)
			samples.append(Time.get_ticks_usec()-now)
			await tree.process_frame
			if DisplayServer.get_name()!="headless":RenderingServer.force_draw(true)
			frames.append(Time.get_ticks_usec()-now)
		key(canvas,KEY_ESCAPE)
		I.mouse(canvas,point,1,false)
		assert(h.nodes.drag==null and art.document.shapes[0].point_ids==long.point_ids)
	print("PASS Butler 96 point held motion/zoom/Escape at 100/398/696% | input p95 ms ",p95(samples)/1000.0," frame p95 ms ",p95(frames)/1000.0," driver ",DisplayServer.get_name())
	# Exercise the real Pen context command rather than calling Joins directly.
	var empty=art.document.duplicate()
	empty.shapes=[]
	art.document=empty
	w.choose("pen")
	await UI.frames(tree,5)
	canvas.zoom=1.0
	canvas.offset=Vector2(70,50)
	var stem_start=Vector2(340,150)
	var stem_end=Vector2(340,370)
	var limb_start=Vector2(480,250)
	var limb_end=Vector2(360,250)
	I.click(canvas,stem_start)
	I.mouse(canvas,stem_end,MOUSE_BUTTON_LEFT,true)
	I.mouse(canvas,stem_end,MOUSE_BUTTON_RIGHT,true)
	I.mouse(canvas,stem_end,MOUSE_BUTTON_LEFT,false)
	assert(not h.pen.draft and art.document.shapes[0].curve.point_count==1)
	I.mouse(canvas,stem_start,MOUSE_BUTTON_RIGHT,true)
	assert(art.document.shapes.is_empty() and w.mode=="pen")
	I.click(canvas,stem_start)
	I.click(canvas,stem_end)
	var fixed=art.document.shapes[0].point_ids.duplicate()
	I.click(canvas,limb_end)
	I.mouse(canvas,limb_end,MOUSE_BUTTON_RIGHT,true)
	assert(not h.pen.end_menu.visible and art.document.shapes[0].point_ids==fixed)
	assert(H.native(w) and art.document.shapes[0].curve.point_count==3)
	assert(H.native(w,true) and art.document.shapes[0].point_ids==fixed)
	w.pen_finish.pressed.emit()
	I.click(canvas,stem_start)
	assert(h.pen.at_start)
	I.click(canvas,Vector2(280,140))
	assert(art.document.shapes[0].curve.point_count==3)
	I.mouse(canvas,limb_start,MOUSE_BUTTON_RIGHT,true)
	I.mouse(canvas,limb_start,MOUSE_BUTTON_RIGHT,false)
	I.mouse(canvas,limb_start,MOUSE_BUTTON_RIGHT,true)
	assert(h.pen.at_start and art.document.shapes[0].point_ids==fixed)
	I.mouse(canvas,stem_start,MOUSE_BUTTON_RIGHT,true)
	assert(h.pen.end_menu.visible)
	h.pen.end_menu.hide()
	await Buttons.click_button(tree,w.pen_finish,w.exit_scroll)
	assert(h.pen.finished_path and not h.pen.extending and art.document.shapes.size()==1)
	print("PASS Pen right-click cancels draft or removes one new endpoint, reverse resume protects old IDs, native Undo/Redo")
	# After Finish an empty click outside the frame deselects the drawing.
	await Buttons.click_button(tree,w.pen_new,w.toolbar_view.scroll)
	assert(h.chosen==art and h.pen.extending and not h.pen.finished_path and h.pen.active=="")
	I.click(canvas,limb_start)
	I.click(canvas,limb_end)
	assert(art.document.shapes.size()==2)
	I.mouse(canvas,limb_end,MOUSE_BUTTON_RIGHT,true,true)
	assert(h.pen.end_menu.visible)
	h.pen.end_menu.hide()
	h.pen.end_menu.id_pressed.emit(2)
	assert(w.mode=="joins" and h.joins.branch_pick.button_pressed)
	I.click(canvas,Vector2(340,250))
	assert(art.branch_rules.size()==1 and art.document.shapes[0].curve.point_count==2)
	assert(art.branch_rules[0].get("anchor_fraction",0)>0.1)
	assert(H.native(w) and art.branch_rules.is_empty())
	assert(H.native(w,true) and art.branch_rules.size()==1)
	print("PASS Butler Pen endpoint context attaches to stem segment, one Undo/Redo, no extra node")
	print("PASS Butler canvas acceptance")
