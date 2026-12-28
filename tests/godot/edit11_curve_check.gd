@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const I=preload("edit09_check.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
# Fit the complete synthetic drawing area, not whatever native 2D view was
# last remembered. All authored coordinates below remain Figure-relative.
static func frame_fixture(c,fig):
	c.fit_rect(fig.global_transform*Rect2(50,50,365,260))

static func visible_click(c,p):
	assert(c.drawable_rect().has_point(p),"Edit11 fixture click outside drawable canvas: %s vs %s"%[p,c.drawable_rect()])
	I.click(c,p)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	assert(w.active and h.pen.style_row.get_parent()==w.style_slot)
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.15,0.93),0.0,Vector2(20,30)),"Fixture")
	frame_fixture(c,fig)
	w.draw_buttons.line.pressed.emit()
	var line=h.chosen
	assert(w.mode=="pen" and h.pen.creation_kind=="line" and h.pen.enabled.button_pressed)
	var coords=[Vector2(70,80),Vector2(180,100),Vector2(240,185)]
	for p in coords:visible_click(c,h.canvas_for(line)*p)
	w.pen_finish.pressed.emit()
	assert(line.document.shapes.size()==1)
	var s=line.document.shapes[0]
	assert(not s.closed and s.fill.a==0 and s.curve.point_count==3 and w.mode=="pick")
	for i in 3:assert(s.curve.get_point_position(i).is_equal_approx(coords[i]))
	print("PASS Edit11: explicit line via shared Pen input on transformed Figure, finish leaves fill transparent")
	# Existing Pen style controls are the real controls in this Main Screen.
	# These three layers intentionally stay independent for cross-layer
	# links below. The visible Pen presets add a path to the selected Art.
	w.choose("new")
	w.draw_buttons.outline.pressed.emit()
	var outline=h.chosen
	assert(outline != line and outline.document.shapes.is_empty())
	for q in [Vector2(70,220),Vector2(145,220),Vector2(115,285)]:visible_click(c,h.canvas_for(outline)*q)
	w.pen_finish.pressed.emit()
	assert(outline.document.shapes[0].closed and outline.document.shapes[0].fill.a==0)
	w.modes.nodes.pressed.emit()
	h.pen.fill_switch.button_pressed=true
	assert(outline.document.shapes[0].fill.a>0)
	h.pen.fill_switch.button_pressed=false
	assert(outline.document.shapes[0].fill.a==0)
	h.pen.width.value=7.5
	h.pen.apply_style.pressed.emit()
	assert(is_equal_approx(outline.document.shapes[0].width,7.5))
	print("PASS Edit11: explicit outline, canonical fill toggles and width apply through actual style controls")
	w.choose("new")
	w.draw_buttons.form.pressed.emit()
	var form=h.chosen
	assert(form != outline and form != line and form.document.shapes.is_empty())
	assert(w.mode=="pen" and h.pen.creation_kind=="form")
	var points=[Vector2(290,75),Vector2(390,85),Vector2(380,190),Vector2(275,170)]
	for p in points:visible_click(c,h.canvas_for(form)*p)
	w.pen_close.pressed.emit()
	assert(form.document.shapes.size()==1 and form.document.shapes[0].closed and form.document.shapes[0].fill.a>0 and w.mode=="pick")
	w.modes.nodes.pressed.emit()
	assert(w.mode=="nodes")
	var ids=form.document.shapes[0].point_ids.duplicate()
	var initial=form.document.shapes[0].curve.get_point_position(1)
	var xf=h.nodes.matrix()
	assert(c.drawable_rect().has_point(xf*initial) and c.drawable_rect().has_point(xf*(initial+Vector2(12,-5))))
	I.mouse(c,xf*initial,MOUSE_BUTTON_LEFT,true)
	I.motion(c,xf*(initial+Vector2(12,-5)),MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,xf*(initial+Vector2(12,-5)),MOUSE_BUTTON_LEFT,false)
	assert(form.document.shapes[0].curve.get_point_position(1).is_equal_approx(initial+Vector2(12,-5)))
	assert(form.document.shapes[0].point_ids==ids)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	assert(not w.active and h.pen.style_row.get_parent()!=w.style_slot)
	NativeHistory.native(w)
	assert(form.document.shapes[0].curve.get_point_position(1).is_equal_approx(initial))
	EditorInterface.set_main_screen_editor("Edit")
	for i in 6:await tree.process_frame
	NativeHistory.run(w,true)
	assert(form.document.shapes[0].curve.get_point_position(1).is_equal_approx(initial+Vector2(12,-5)))
	print("PASS Edit11: filled closure and direct node drag retain IDs; Undo/Redo cross screen and same style control")
	w.draw_buttons.rectangle.pressed.emit()
	assert(h.workspace.layers.primitive_mode=="rectangle")
	c.fit_rect(Rect2(fig.global_transform*Vector2(430,80)-Vector2(30,30),Vector2(200,150)))
	var a=h.canvas_for(fig)*Vector2(430,80)
	var b=a+Vector2(85,65)
	assert(c.drawable_rect().has_point(a) and c.drawable_rect().has_point(b))
	I.mouse(c,a,MOUSE_BUTTON_LEFT,true)
	I.motion(c,b,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,b,MOUSE_BUTTON_LEFT,false)
	var rect=h.chosen
	assert(rect.document.shapes[0].closed and rect.document.shapes[0].curve.point_count==5)
	w.draw_buttons.ellipse.pressed.emit()
	c.fit_rect(Rect2(fig.global_transform*Vector2(440,200)-Vector2(30,30),Vector2(200,150)))
	a=h.canvas_for(fig)*Vector2(440,200)
	b=a+Vector2(70,48)
	assert(c.drawable_rect().has_point(a) and c.drawable_rect().has_point(b))
	I.mouse(c,a,MOUSE_BUTTON_LEFT,true)
	I.motion(c,b,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,b,MOUSE_BUTTON_LEFT,false)
	var ellipse=h.chosen
	assert(ellipse.document.shapes[0].closed and ellipse.document.shapes[0].curve.get_point_out(1).length()>0)
	print("PASS Edit11: rectangle and ellipse use canonical primitive drag on Edit path, editable Bezier")
	frame_fixture(c,fig)
	w.modes.pick.pressed.emit()
	h.focus(line)
	w.modes.nodes.pressed.emit()
	var src=h.nodes.matrix()*line.document.shapes[0].curve.get_point_position(0)
	assert(c.drawable_rect().has_point(src))
	I.mouse(c,src,MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.get_item_index(9)>=0)
	h.nodes.node_menu.id_pressed.emit(9)
	h.nodes.node_menu.hide()
	assert(line.document.shapes[0].width_profile.get(line.document.shapes[0].point_ids[0],100.0)==0.0)
	var before=line.document.shapes[0].curve.point_count
	var middle=h.nodes.matrix()*line.document.shapes[0].curve.sample(0,0.5)
	assert(c.drawable_rect().has_point(middle))
	I.mouse(c,middle,MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.get_item_index(3)>=0)
	h.nodes.node_menu.id_pressed.emit(3)
	h.nodes.node_menu.hide()
	assert(line.document.shapes[0].curve.point_count==before+1)
	src=h.nodes.matrix()*line.document.shapes[0].curve.get_point_position(0)
	print("PASS Edit11: point menu taper and insertion into existing path work directly on Edit canvas")
	assert(c.drawable_rect().has_point(src))
	I.mouse(c,src,MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.get_item_index(30)>=0)
	h.nodes.node_menu.id_pressed.emit(30)
	h.nodes.node_menu.hide()
	assert(not h.nodes.links.pending.is_empty())
	var goal=h.canvas_for(form)*form.document.shapes[0].matrix*form.document.shapes[0].curve.get_point_position(0)
	assert(c.drawable_rect().has_point(goal))
	I.mouse(c,src,MOUSE_BUTTON_LEFT,true)
	I.motion(c,goal,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,goal,MOUSE_BUTTON_LEFT,false)
	assert(line.slide_guide==form and line.effects.has("slide"))
	NativeHistory.run(w)
	assert(not line.effects.has("slide"))
	NativeHistory.run(w,true)
	assert(line.slide_guide==form)
	print("PASS Edit11: RMB point link, actual press/drag/release on other Art knot and shared Undo/Redo")
	line.set_meta("_edit_lock_",true)
	h.sync()
	var version=undo.get_version()
	w.choose("pen")
	assert(not h.pen.enabled.button_pressed and undo.get_version()==version)
	line.remove_meta("_edit_lock_")
	h.sync()
	w.choose("pick")
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK and ResourceSaver.save(scene,"res://tests/proof/Edit11Curves.tscn")==OK)
	var packed=ResourceLoader.load("res://tests/proof/Edit11Curves.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var copy=packed.get_node(str(root.get_path_to(line)))
	assert(copy.document.shapes[0].point_ids==line.document.shapes[0].point_ids and copy.effects.has("slide"))
	packed.free()
	print("PASS Edit11: locked Art rejects Pen; saved scene reload preserves point IDs and connection")
