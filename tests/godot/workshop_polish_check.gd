@tool
extends RefCounted

const Check=preload("workshop_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

static func rectangle(host,a,b):
	host.workspace.layers.run("rectangle")
	assert(Check.mouse(host,a,MOUSE_BUTTON_LEFT,true))
	var move=InputEventMouseMotion.new()
	move.position=b
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(move))
	assert(Check.mouse(host,b,MOUSE_BUTTON_LEFT,false))
	assert(host.chosen is Art)
	return host.chosen

static func check(host):
	var tree=host.get_tree()
	for f in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1920,1080)
	for i in 12:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	for i in 6:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn")
	assert(l.rows.is_empty())
	host.new_group()
	var g1=host.chosen
	var a1=rectangle(host,Vector2(100,100),Vector2(220,200))
	var a2=rectangle(host,Vector2(320,100),Vector2(420,200))
	host.new_group()
	var g2=host.chosen
	var b1=rectangle(host,Vector2(120,120),Vector2(240,220))
	var b2=rectangle(host,Vector2(330,120),Vector2(450,220))
	w.run("pick")
	l.refresh()
	var order0=[b2,b1,a2,a1]
	assert(l.order==order0)
	var overlap=Vector2(170,170)
	assert(host.picking.hits(overlap,[],false)==[b1])
	var transform=g1.transform
	var document=a1.document
	var original_z=g1.z_index
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(g1)
	l.refresh()
	assert(l.stack_plan(g1,-1).has("changes"))
	l.earlier.pressed.emit()
	l.refresh()
	assert(l.order==[a2,a1,b2,b1] and host.picking.hits(overlap,[],false)==[a1])
	assert(a1.get_parent()==g1 and b1.get_parent()==g2 and g1.transform==transform and a1.document==document)
	history.undo()
	l.refresh()
	assert(g1.z_index==original_z and l.order==order0 and host.picking.hits(overlap,[],false)==[b1])
	history.redo()
	l.refresh()
	assert(l.order==[a2,a1,b2,b1])
	print("PASS polish: sibling group draw-order moves entire branch, correct vector hit, parent/geometry unchanged, Undo/Redo")

	# Switch directly from selected nodes to a different visible drawing.
	host.focus(a1)
	w.run("nodes")
	assert(host.nodes.toggle.button_pressed)
	host.workspace.desk.show_dock()
	assert(host.nodes.toggle.button_pressed and host.nodes.art==a1)
	print("PASS polish: opening native parameter dock does not terminate active node editing")
	Check.mouse(host,Vector2(370,160),MOUSE_BUTTON_LEFT,true)
	Check.mouse(host,Vector2(370,160),MOUSE_BUTTON_LEFT,false)
	assert(host.chosen==a2 and host.nodes.art==a2 and host.nodes.toggle.button_pressed)
	var before=a2.document.shapes[0].curve.get_point_position(0)
	var press=host.nodes.matrix()*before
	assert(Check.mouse(host,press,MOUSE_BUTTON_LEFT,true))
	var motion=InputEventMouseMotion.new()
	motion.position=press+Vector2(-12,-7)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(motion))
	assert(Check.mouse(host,motion.position,MOUSE_BUTTON_LEFT,false))
	assert(a2.document.shapes[0].curve.get_point_position(0)!=before and a1.document==document)
	history.undo()
	assert(a2.document.shapes[0].curve.get_point_position(0)==before)
	print("PASS polish: direct LMB switches node editor to another drawing; next drag edits only selected contour")

	w.run("pick")
	host.focus(g1)
	l.refresh()
	l.list.button_clicked.emit(l.items[g1],1,1,MOUSE_BUTTON_LEFT)
	l.refresh()
	assert(g1.get_meta("_edit_lock_",false) and l.effective_locked(a1) and not host.picking.allowed(a1))
	host.focus(a1)
	assert(not l.guard("nodes") and not l.guard("warp") and not l.guard("new"))
	w.run("nodes")
	assert(not host.nodes.toggle.button_pressed and a1.document==document)
	assert(host.picking.hits(overlap,[],false)==[b1])
	history.undo()
	l.refresh()
	assert(not g1.has_meta("_edit_lock_") and host.picking.allowed(a1))
	history.redo()
	l.refresh()
	assert(l.effective_locked(a1))
	# Try moving a group containing a protected child through canvas.
	history.undo()
	host.focus(g1)
	l.refresh()
	l.list.button_clicked.emit(l.items[a1],1,1,MOUSE_BUTTON_LEFT)
	l.refresh()
	assert(l.protected(g1,true) and not l.stack_plan(g1,1).has("changes"))
	assert(not l.guard("warp") and not l.guard("frame"))
	history.undo()
	l.refresh()
	assert(not l.protected(g1,true))
	print("PASS polish: lock inheritance, hidden-from-picking locked layers, direct tool guard, locked child blocks group move/Warp, Undo/Redo")

	host.focus(g1)
	l.refresh()
	l.list.button_clicked.emit(l.items[g1],1,0,MOUSE_BUTTON_LEFT)
	l.refresh()
	assert(not g1.visible and a1.visible and not a1.is_visible_in_tree() and host.picking.hits(overlap,[],false)==[b1])
	history.undo()
	l.refresh()
	assert(g1.visible and a1.is_visible_in_tree() and host.picking.hits(overlap,[],false)==[a1])
	print("PASS polish: eye toggles branch visibility, child flag unchanged, hit test follows, Undo")
	await click_eye(tree,l,g1)
	assert(not g1.visible and a1.visible and not a1.is_visible_in_tree())
	assert(history.undo() and g1.visible)
	print("PASS polish: native Tree eye button receives viewport click")
	l.refresh()

	# Last joint handle drives length/rest of the terminal bone, not ancestor.
	host.focus(g2)
	w.run("chain")
	var rig=host.rig
	assert(rig.mode.selected==rig.CHAIN)
	rig.mouse(Vector2(50,300),1)
	rig.mouse(Vector2(110,300),0)
	rig.mouse(Vector2(110,300),-1)
	rig.mouse(Vector2(170,300),1)
	rig.mouse(Vector2(170,300),-1)
	assert(rig.bones().size()==2)
	w.run("joint")
	assert(rig.mode.selected==rig.JOINT)
	var first=rig.bones()[0]
	var last=rig.bones()[1]
	var before_root=first.transform
	var root_len=first.get_length()
	var original_end=rig.end(last)
	var final_end=original_end+Vector2(20,25)
	var old_rest=last.rest
	var old_length=last.get_length()
	rig.mouse(original_end,1)
	assert(rig.moving==last and rig.tip)
	rig.mouse(final_end,0)
	rig.mouse(final_end,-1)
	assert(first.transform==before_root and is_equal_approx(first.get_length(),root_len))
	assert(rig.end(last).is_equal_approx(final_end) and last.rest!=old_rest and not is_equal_approx(last.get_length(),old_length))
	history.undo()
	assert(rig.end(last).is_equal_approx(original_end) and last.rest==old_rest and is_equal_approx(last.get_length(),old_length))
	history.redo()
	assert(rig.end(last).is_equal_approx(final_end))
	rig.mouse(final_end,1)
	rig.mouse(final_end+Vector2(25,40),0)
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_ESCAPE
	assert(host._forward_canvas_gui_input(key))
	assert(rig.end(last).is_equal_approx(final_end))
	print("PASS polish: terminal bone tip mouse drag changes length/rest alone, Undo/Redo, Esc restores")
	rig.bone_choice.select(1)
	rig.bone_choice.item_selected.emit(1)
	assert(rig.numeric_bone==last and rig.numeric.visible)
	var numeric_end=final_end+Vector2(12,-17)
	rig.coordinate_x.value=numeric_end.x
	rig.coordinate_y.value=numeric_end.y
	rig.numeric_apply.pressed.emit()
	assert(rig.end(last).is_equal_approx(numeric_end) and first.transform==before_root)
	history.undo()
	assert(rig.end(last).is_equal_approx(final_end))
	w.run("pose")
	rig.bone_choice.select(1)
	rig.bone_choice.item_selected.emit(1)
	var before_pose=last.rotation
	var rest=last.rest
	rig.angle.value=35
	rig.numeric_apply.pressed.emit()
	assert(is_equal_approx(last.rotation,rest.get_rotation()+deg_to_rad(35)) and last.rest==rest and first.transform==before_root)
	history.undo()
	assert(is_equal_approx(last.rotation,before_pose))
	print("PASS polish: numeric bone choice + terminal X/Y rest and relative pose angle, both Undo")
	w.run("pick")
	host.focus(g2)
	l.run("outline")
	var outline=host.chosen
	assert(host.pen.creation_kind=="outline")
	for q in [Vector2(500,100),Vector2(600,110),Vector2(560,200)]:
		Check.click(host,q)
	assert(not outline.document.shapes[0].closed and outline.document.shapes[0].fill.a==0)
	key.keycode=KEY_ENTER
	assert(host._forward_canvas_gui_input(key))
	var old_shape=outline.document.shapes[0]
	assert(old_shape.closed and old_shape.fill.a==0 and host.picking.mode=="pick")
	l.refresh()
	assert(not l.fill_button.disabled)
	l.fill_button.pressed.emit()
	assert(outline.document.shapes[0].fill.a>0 and outline.document.shapes[0].closed and outline.document.shapes[0].point_ids==old_shape.point_ids)
	assert(host.picking.hits(Vector2(555,145),[],false)==[outline])
	l.refresh()
	l.fill_button.pressed.emit()
	assert(outline.document.shapes[0].fill.a==0 and host.picking.hits(Vector2(555,145),[],false).is_empty())
	history.undo()
	assert(outline.document.shapes[0].fill.a>0)
	var transparent=preload("res://addons/atelier/editor/contour.gd").copy_shape(outline.document.shapes[0])
	transparent.fill.a=0.4
	assert(preload("res://addons/atelier/editor/topology.gd").new().commit(host,outline,transparent,"QA partial alpha")=="")
	l.refresh()
	l.fill_button.pressed.emit()
	l.refresh()
	l.fill_button.pressed.emit()
	assert(is_equal_approx(outline.document.shapes[0].fill.a,0.4))
	assert(outline.document.shapes[0].point_ids==old_shape.point_ids)
	print("PASS polish: closed outline separate from filled shape; independent fill toggle and alpha restore, Undo, same points and IDs")

	host.focus(g2)
	w.run("new")
	var curved=host.chosen
	assert(host.pen.enabled.button_pressed and host.pen.target==curved and host.pen.creation_kind=="")
	# The native 2D fixture needs a tangent on both sides of the middle knot.
	host.pen.smooth_next=true
	Check.click(host,Vector2(500,295))
	var second=Vector2(580,335)
	assert(Check.mouse(host,second,MOUSE_BUTTON_LEFT,true))
	motion.position=second+Vector2(15,50)
	assert(host._forward_canvas_gui_input(motion))
	assert(Check.mouse(host,motion.position,MOUSE_BUTTON_LEFT,false))
	Check.click(host,Vector2(685,290))
	assert(host._forward_canvas_gui_input(key))
	var curve=curved.document.shapes[0].curve
	assert(not curved.document.shapes[0].closed and curved.document.shapes[0].fill.a==0 and not curve.get_point_out(1).is_zero_approx())
	assert(not curve.get_point_in(1).is_zero_approx())
	var paths=host.picking.geometry(curved)
	assert(paths.size()==1 and paths[0][0].size()>3 and not paths[0][1])
	var pt=paths[0][0][int(paths[0][0].size()/3)]
	host.picking.select_nodes([])
	w.run("pick")
	assert(host.picking.hits(pt,[],false)==[curved])
	Check.click(host,pt)
	assert(host.chosen==curved)
	l.refresh()
	assert(l.fill_button.disabled)
	print("PASS polish: real curved open stroke (Bezier handles, tessellated path), direct canvas selection away from origin, fill disabled")
	w.run("pick")
	# Flat tie of four sibling groups: middle swap cannot simply jump to top/bottom.
	host.new_group()
	var g3=host.chosen
	var c=rectangle(host,Vector2(700,100),Vector2(760,160))
	host.new_group()
	var g4=host.chosen
	var d=rectangle(host,Vector2(780,100),Vector2(840,160))
	for g in [g1,g2,g3,g4]:g.z_index=0
	l.refresh()
	var expected=[d,c]+l.descendants(g2)+l.descendants(g1)
	assert(l.order==expected)
	var swapped=[d]+l.descendants(g2)+[c]+l.descendants(g1)
	host.focus(g2)
	l.refresh()
	assert(l.stack_plan(g2,-1).has("changes"))
	l.shift_layer(-1)
	l.refresh()
	assert(l.order==swapped and c.get_parent()==g3 and d.get_parent()==g4)
	history.undo()
	l.refresh()
	assert(l.order==expected)
	print("PASS polish: exact middle group swap in four-way equal-Z tie, no reparent and Undo")
	w.run("pick")
	host.focus(g1)
	l.refresh()
	l.list.button_clicked.emit(l.items[g1],1,1,MOUSE_BUTTON_LEFT)
	var save=PackedScene.new()
	assert(save.pack(root)==OK)
	assert(ResourceSaver.save(save,"res://tests/proof/WorkshopPolishReopen.tscn")==OK)
	var copy=load("res://tests/proof/WorkshopPolishReopen.tscn").instantiate()
	assert(copy.get_node(str(g1.name)).get_meta("_edit_lock_",false))
	assert(copy.get_node(str(g1.name)).z_index==g1.z_index)
	copy.free()
	print("PASS polish: branch order and lock persist in packed scene")

# Tree consults both the input event and get_local_mouse_position() on
# press. A native graphical Window always reports the real desktop pointer.
# Use the actual dock Tree inside an isolated viewport for that one click,
# without moving the user's mouse. Headless checks the original Window.
static func click_eye(tree,l,group):
	await frames(tree,5)
	var control=l.list
	var parent=control.get_parent()
	var slot=control.get_index()
	var size=control.size
	var button=control.get_item_area_rect(l.items[group],1,0)
	assert(button.has_area() and control.is_visible_in_tree())
	assert(control.get_item_at_position(button.get_center())==l.items[group])
	assert(control.get_button_id_at_position(button.get_center())==0)
	var viewport=null
	if DisplayServer.get_name()!="headless":
		viewport=SubViewport.new()
		viewport.disable_3d=true
		viewport.size=Vector2i(size.ceil())
		parent.add_child(viewport)
		control.reparent(viewport,false)
		control.position=Vector2.ZERO
		control.size=size
		await frames(tree,3)
		button=control.get_item_area_rect(l.items[group],1,0)
		assert(button.has_area() and control.get_button_id_at_position(button.get_center())==0)
	var pos=control.get_global_transform_with_canvas()*button.get_center()
	var hover=InputEventMouseMotion.new()
	hover.position=pos
	hover.global_position=pos
	send_pointer(viewport,hover)
	await tree.process_frame
	assert(control.get_item_at_position(control.get_local_mouse_position())==l.items[group])
	for pressed in [true,false]:
		var click=InputEventMouseButton.new()
		click.position=pos
		click.global_position=pos
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=pressed
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		send_pointer(viewport,click)
		await tree.process_frame
	if viewport:
		control.reparent(parent,false)
		parent.move_child(control,slot)
		viewport.queue_free()
	await frames(tree,4)
	assert(control.get_parent()==parent and control.is_visible_in_tree())

static func send_pointer(viewport,event):
	if viewport:
		viewport.push_input(event,true)
	else:
		Input.parse_input_event(event)
		Input.flush_buffered_events()

static func frames(tree,count):
	for i in count:await tree.process_frame
