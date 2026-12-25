@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Check=preload("workshop_check.gd")
const Polish=preload("workshop_polish_check.gd")

static func point(art,i):
	var s=art.document.shapes[0]
	return art.get_viewport_transform()*art.global_transform*s.matrix*s.curve.get_point_position(i)

static func drag(host,a,b):
	assert(Check.mouse(host,a,MOUSE_BUTTON_LEFT,true))
	var move=InputEventMouseMotion.new()
	move.position=b
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(move))
	assert(Check.mouse(host,b,MOUSE_BUTTON_LEFT,false))

static func finish(host):
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_ENTER
	assert(host._forward_canvas_gui_input(key))

static func check(host):
	var tree=host.get_tree()
	for f in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 12:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	for i in 6:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and l.rows.is_empty())
	var a=Polish.rectangle(host,Vector2(100,100),Vector2(220,200))
	var g=a.get_parent()
	w.run("nodes")
	var pen=host.pen
	pen.style_sync()
	assert(pen.style_row.visible and pen.style_target()==a.document.shapes[0])
	var original=a.document.shapes[0]
	assert(original.fill.a>0 and original.stroke.a>0)
	var ids=original.point_ids.duplicate()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	pen.stroke_switch.button_pressed=false
	assert(a.document.shapes[0].stroke.a==0 and a.document.shapes[0].fill==original.fill and a.document.shapes[0].point_ids==ids)
	assert(host.chosen==a and host.nodes.toggle.button_pressed)
	history.undo()
	assert(a.document.shapes[0].stroke==original.stroke)
	history.redo()
	assert(a.document.shapes[0].stroke.a==0)
	pen.fill_switch.button_pressed=false
	assert(a.document.shapes[0].fill.a==0 and a.document.shapes[0].stroke.a==0)
	assert(host.chosen==a and host.nodes.toggle.button_pressed)
	history.undo()
	history.undo()
	assert(a.document.shapes[0].fill==original.fill and a.document.shapes[0].stroke==original.stroke)
	pen.fill.color=Color(0.13,0.83,0.45,0.7)
	pen.stroke.color=Color(0.8,0.2,0.1,0.4)
	pen.width.value=9
	pen.apply_style.pressed.emit()
	var changed=a.document.shapes[0]
	assert(changed.fill==Color(0.13,0.83,0.45,0.7) and changed.stroke==Color(0.8,0.2,0.1,0.4) and is_equal_approx(changed.width,9))
	assert(changed.point_ids==ids and host.chosen==a and host.nodes.toggle.button_pressed)
	history.undo()
	assert(a.document.shapes[0].fill==original.fill and a.document.shapes[0].stroke==original.stroke and a.document.shapes[0].width==original.width)
	print("PASS drawing: independent stroke/fill switches, multi-property style one Undo, stable IDs, art selection and node tool")

	w.run("pick")
	host.focus(g)
	l.run("ellipse")
	pen.fill_switch.button_pressed=false
	pen.stroke_switch.button_pressed=true
	pen.stroke.color=Color(0.4,0.8,0.2,0.65)
	pen.width.value=7
	drag(host,Vector2(300,100),Vector2(400,200))
	var ellipse=host.chosen
	assert(ellipse.document.shapes[0].fill.a==0 and ellipse.document.shapes[0].stroke==Color(0.4,0.8,0.2,0.65) and ellipse.document.shapes[0].width==7)
	w.run("nodes")
	var es=ellipse.document.shapes[0]
	var before_in=es.curve.get_point_in(1)
	var before_out=es.curve.get_point_out(1)
	assert(not before_in.is_zero_approx() and not before_out.is_zero_approx())
	Check.mouse(host,point(ellipse,1),MOUSE_BUTTON_LEFT,true)
	Check.mouse(host,point(ellipse,1),MOUSE_BUTTON_LEFT,false)
	host.nodes.sharpen_button.pressed.emit()
	var sharp=ellipse.document.shapes[0]
	assert(sharp.curve.get_point_in(1).is_zero_approx() and sharp.curve.get_point_out(1).is_zero_approx() and sharp.point_ids==es.point_ids and sharp.width==es.width)
	assert(host.chosen==ellipse and host.nodes.toggle.button_pressed)
	history.undo()
	assert(ellipse.document.shapes[0].curve.get_point_in(1)==before_in and ellipse.document.shapes[0].curve.get_point_out(1)==before_out)
	print("PASS drawing: selected Bezier knot sharpening does not move anchor, change IDs or stroke width; Undo")
	host.focus(g)
	l.run("form")
	pen.stroke_switch.button_pressed=false
	for q in [Vector2(500,100),Vector2(600,120),Vector2(570,200)]:Check.click(host,q)
	assert(host.chosen.document.shapes[0].fill.a==0)
	finish(host)
	var fill=host.chosen
	assert(fill.document.shapes[0].closed and fill.document.shapes[0].fill.a>0 and fill.document.shapes[0].stroke.a==0)
	print("PASS drawing: no-fill ellipse respects actual stroke/width defaults; fill-only shape after closure")

	host.focus(g)
	l.run("line")
	pen.stroke_switch.button_pressed=true
	var snap=host.snap
	snap.magnet.button_pressed=true
	snap.radius.value=12
	var anchor=point(a,0)
	var edge=point(a,0).lerp(point(a,1),0.53)
	Check.click(host,anchor+Vector2(4,4))
	var line=host.chosen
	assert(point(line,0).is_equal_approx(anchor))
	Check.click(host,edge+Vector2(0,-5))
	assert(point(line,1).is_equal_approx(edge))
	finish(host)
	assert(not line.document.shapes[0].closed and line.seam_rules.is_empty() and line.effects.is_empty() and a.document.shapes[0].point_ids==ids)
	assert(line.document.shapes[0].point_ids[0]!=ids[0])
	print("PASS drawing: real pen placement snaps to existing anchor and curve segment, independent point IDs / no weld")

	host.focus(line)
	w.run("nodes")
	var last=point(line,1)
	var end=point(a,2)
	drag(host,last,end+Vector2(4,3))
	assert(point(line,1).is_equal_approx(end) and point(a,2).is_equal_approx(end))
	history.undo()
	assert(point(line,1).is_equal_approx(last))
	snap.magnet.button_pressed=false
	var raw=end+Vector2(4,3)
	drag(host,last,raw)
	assert(point(line,1).is_equal_approx(raw))
	history.undo()
	assert(point(line,1).is_equal_approx(last) and line.effects.is_empty())
	print("PASS drawing: direct node drag snaps, one Undo, disabled magnet preserves raw placement")

	snap.magnet.button_pressed=true
	var popup=snap.options.get_popup()
	popup.index_pressed.emit(0)
	popup.index_pressed.emit(1)
	popup.index_pressed.emit(2)
	assert(not snap.anchors and not snap.segments and snap.grid)
	snap.grid_step.value=20
	var screen=root.get_viewport_transform()
	var grid_a=screen*Vector2(200,340)
	var grid_b=screen*Vector2(280,420)
	host.focus(g)
	l.run("rectangle")
	pen.fill_switch.button_pressed=true
	pen.stroke_switch.button_pressed=true
	drag(host,grid_a+Vector2(3,4),grid_b+Vector2(4,4))
	var grid_rect=host.chosen
	assert(point(grid_rect,0).is_equal_approx(grid_a) and point(grid_rect,2).is_equal_approx(grid_b))
	print("PASS drawing: grid targets primitive drag in scene coordinates, screen-space capture")

	popup.index_pressed.emit(2)
	popup.index_pressed.emit(0)
	popup.index_pressed.emit(1)
	host.focus(g)
	l.refresh()
	l.list.button_clicked.emit(l.items[a],1,1,MOUSE_BUTTON_LEFT)
	var candidate=point(a,3)+Vector2(4,3)
	assert(snap.point(candidate,line,line.document.shapes[0].svg_id).is_equal_approx(candidate))
	history.undo()
	assert(not l.effective_locked(a) and snap.point(candidate,line,line.document.shapes[0].svg_id).is_equal_approx(point(a,3)))
	snap.magnet.button_pressed=false
	print("PASS drawing: lock excludes anchor candidates and Undo reinstates them")
	var save=PackedScene.new()
	assert(save.pack(root)==OK)
	assert(ResourceSaver.save(save,"res://tests/proof/WorkshopDrawingReopen.tscn")==OK)
	var copy=load("res://tests/proof/WorkshopDrawingReopen.tscn").instantiate()
	var reellipse=copy.get_node(str(g.name)+"/"+str(ellipse.name))
	assert(reellipse.document.shapes[0].fill.a==0 and reellipse.document.shapes[0].stroke==ellipse.document.shapes[0].stroke and reellipse.document.shapes[0].width==7)
	copy.free()
	print("PASS drawing: selected style and primitive appearance persist in packed scene")

	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 12:await tree.process_frame
	var ribbon=EditorInterface.get_edited_scene_root().get_node("Figure/Bend/Ribbon")
	host.focus(ribbon)
	w.run("weights")
	assert(host.weights.available() and not host.weights.paint.disabled)
	host.weights.paint.button_pressed=true
	w.refresh()
	var proxy=host.brush_quick
	assert(proxy.bar.visible and proxy.radius_source==host.weights.radius and proxy.power_source==host.weights.power)
	assert(proxy.radius_label.text==LocaleText.t("Радиус") and proxy.power_label.text==LocaleText.t("Сила") and proxy.radius.prefix=="" and proxy.power.prefix=="" and proxy.power_label.visible)
	proxy.radius.value=73
	assert(host.weights.radius.value==73)
	host.weights.power.value=67
	assert(proxy.power.value==67 and host.chosen==ribbon)
	host.weights.stop()
	w.refresh()
	assert(not proxy.bar.visible)
	proxy.radius.value=17
	assert(host.weights.radius.value==73)
	print("PASS drawing: quick brush shares actual radius/strength Range bidirectionally and detaches safely")

	w.run("keys")
	assert(host.keys.bound())
	host.keys.edit.button_pressed=true
	w.refresh()
	assert(not pen.style_row.visible)
	var before=ribbon.document
	pen._style()
	assert(ribbon.document==before and host.keys.editing())
	w.release_key()
	print("PASS drawing: active key hides quick styling; stale callback cannot write source")
