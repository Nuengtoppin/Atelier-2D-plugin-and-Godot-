@tool
extends RefCounted

const UI=preload("res://tests/godot/xy_pin_check.gd")
const Contour=preload("res://addons/atelier/editor/contour.gd")

static func rectangle(doc:Dictionary,id:String,at:Vector2,color:Color):
	var s=Contour.fresh(doc)
	s.svg_id=id
	s.contour_name=id
	s.fill=color
	s.stroke=Color("202b40")
	s.width=3.0
	for p in [Vector2(0,0),Vector2(90,0),Vector2(90,70),Vector2(0,70)]:
		s.curve.add_point(at+p)
	Contour.connect_ends(s)
	s.ensure_ids()
	return s

static func click(tree,point:Vector2,shift=false,ctrl=false,twice=false):
	var e=InputEventMouseButton.new()
	e.position=point
	e.global_position=point
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	e.double_click=twice
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)
	await tree.process_frame
	e.pressed=false
	e.double_click=false
	e.shift_pressed=false
	e.ctrl_pressed=false
	e.button_mask=0
	tree.root.push_input(e,true)
	await UI.frames(tree,6)

static func tree_path_click(h,a,id,shift=false,ctrl=false):
	var tree=h.get_tree()
	var l=h.workspace.layers
	var row=l.ink_rows.paths[a][id]
	var parent=row.get_parent()
	while parent and parent!=l.list.get_root():
		parent.collapsed=false
		parent=parent.get_parent()
	l.list.scroll_to_item(row)
	await UI.frames(tree,6)
	var rect=l.list.get_item_area_rect(row,0)
	assert(rect.has_area(), "Path row is not visible")
	await click(tree,l.list.get_global_rect().position+rect.get_center(),shift,ctrl)

static func canvas_point(h,a,p:Vector2)->Vector2:
	var canvas=h.edit_screen.canvas
	var local=h.canvas_for(a)*p
	assert(Rect2(Vector2.ZERO,canvas.size).has_point(local), "Fixture contour outside Edit canvas")
	return canvas.get_global_rect().position+local

static func ids(picking)->Array:
	return picking.selected_paths().map(func(p):return p.id)

static func same_ids(picking,expected:Array)->bool:
	var selected=ids(picking)
	return selected.size()==expected.size() and expected.all(func(id):return selected.has(id))

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1540,900)
	await UI.frames(tree,50)
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and scene.get_child_count()==0)
	var figure=h.make_figure()
	var part=h.item("Part",figure)
	var a=h.item("Two contours",part,true)
	var left=rectangle({},"Left",Vector2(80,100),Color("74b9ec"))
	var doc=Contour.replace({},left)
	var right=rectangle(doc,"Right",Vector2(225,100),Color("e7b758"))
	a.document=Contour.replace(doc,right)
	var peer=h.item("Sibling",part,true)
	peer.document=Contour.replace({},rectangle({},"SiblingPath",Vector2(410,100),Color("c190dc")))
	h.add_tree(scene,figure,"Selection fixture")
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var screen=h.edit_screen
	var canvas=screen.canvas
	var picking=h.picking
	var layers=h.workspace.layers
	layers.show()
	h.focus(figure)
	screen.choose("pick")
	canvas.fit()
	await UI.frames(tree,12)
	var original_doc=a.document
	var manager=h.get_undo_redo()
	var history=manager.get_history_undo_redo(manager.get_object_history_id(scene))
	var version=history.get_version()
	# Parent and leaf are real canvas selection levels. Entering a parent
	# should not silently select the contour that happened to be under it.
	picking.target_kind=4
	await click(tree,canvas_point(h,a,Vector2(125,135)))
	assert(picking.roots==[part] and not picking.path_intent())
	await click(tree,canvas_point(h,a,Vector2(125,135)),false,false,true)
	assert(picking.scope==part and picking.roots==[part] and not picking.path_intent())
	picking.target_kind=0
	await click(tree,canvas_point(h,a,Vector2(125,135)))
	assert(picking.roots==[a] and not picking.path_intent())
	assert(figure.is_ancestor_of(a) and a.get_parent()==part and history.get_version()==version)
	print("PASS Block A selection: canvas group focus and ordinary layer selection do not merge contours or write history")

	picking.target_kind=1
	await click(tree,canvas_point(h,a,Vector2(125,135)))
	assert(ids(picking)==["Left"] and picking.roots==[a] and picking.path_primary().id=="Left")
	await click(tree,canvas_point(h,a,Vector2(270,135)),true)
	assert(same_ids(picking,["Left","Right"]) and picking.roots==[a] and picking.path_primary().id=="Right")
	await click(tree,canvas_point(h,a,Vector2(125,135)),false,true)
	assert(ids(picking)==["Right"] and picking.path_primary().id=="Right")
	screen.choose("marquee")
	await UI.frames(tree,8)
	assert(picking.mode=="marquee" and picking.target_kind==1 and picking.scope==part and ids(picking)==["Right"],"Tool switch must retain path scope")
	# Fit uses an outer margin, which can put a blank start point on the
	# ruler. Marquee must start on the drawable canvas, not the ruler.
	var origin=canvas.get_global_rect().position
	var drawable=canvas.drawable_rect()
	var local_from=(canvas_point(h,a,Vector2(65,85))-origin).clamp(drawable.position+Vector2.ONE,drawable.end-Vector2.ONE)
	var local_to=(canvas_point(h,a,Vector2(330,185))-origin).clamp(drawable.position+Vector2.ONE,drawable.end-Vector2.ONE)
	var from=origin+local_from
	var to=origin+local_to
	assert(drawable.has_point(local_from) and drawable.has_point(local_to))
	var region=PackedVector2Array([local_from,Vector2(local_to.x,local_from.y),local_to,Vector2(local_from.x,local_to.y)])
	var region_ids=picking.path_hits(local_from,region,1).map(func(ref):return ref.id)
	assert(region_ids.size()==2 and region_ids.has("Left") and region_ids.has("Right"),str(region_ids))
	UI.mouse(tree,from,true)
	await tree.process_frame
	assert(not picking.trace.is_empty(),"Marquee press did not begin path trace: from="+str(from)+" local="+str(local_from)+" drawable="+str(drawable)+" canvas="+str(canvas.get_global_rect())+" held="+str(canvas.held)+" pointer="+str(canvas.last_pointer)+" mode="+screen.mode+" picking="+picking.mode+" locked="+str(screen.locked)+" focus="+str(tree.root.gui_get_focus_owner())+" hovered="+str(tree.root.gui_get_hovered_control()))
	var movement=InputEventMouseMotion.new()
	movement.position=to
	movement.global_position=to
	movement.relative=to-from
	movement.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(movement,true)
	await tree.process_frame
	assert(not picking.trace.is_empty(),"Marquee motion unexpectedly canceled capture")
	UI.mouse(tree,to,false)
	await UI.frames(tree,8)
	assert(same_ids(picking,["Left","Right"]) and picking.roots==[a],"Marquee final ids="+str(ids(picking))+" roots="+str(picking.roots)+" trace="+str(picking.trace)+" mode="+picking.mode)
	assert(not picking.frame_allowed() and a.document==original_doc and history.get_version()==version)
	print("PASS Block A selection: Shift, Ctrl and marquee select exact contour identities inside one layer, not whole-layer transform")

	# The native Tree mirrors the selection and a path row click is passive.
	screen.choose("pick")
	picking.target_kind=0
	await click(tree,canvas_point(h,a,Vector2(125,135)))
	await UI.frames(tree,8)
	assert(not picking.path_intent())
	await tree_path_click(h,a,"Left")
	assert(screen.mode=="pick" and ids(picking)==["Left"])
	await tree_path_click(h,a,"Right",true)
	assert(screen.mode=="pick" and same_ids(picking,["Left","Right"]))
	await tree_path_click(h,a,"Left",false,true)
	assert(screen.mode=="pick" and ids(picking)==["Right"])
	assert(layers.ink_rows.paths[a]["Right"].is_selected(0) and not layers.ink_rows.paths[a]["Left"].is_selected(0))
	assert(not layers.items[a].is_selected(0) and history.get_version()==version)
	print("PASS Block A selection: path rows mirror selection and Ctrl/Shift without implicitly opening Nodes")

	# Existing shape indices may change. The authoritative ref is svg_id;
	# a contour title change is not identity, and Undo must preserve it.
	var previous=a.document
	var moved=Contour.copy_shape(previous.shapes[1])
	moved.contour_name="Renamed path"
	var reordered=previous.duplicate()
	reordered.shapes=[moved,previous.shapes[0]]
	h.change(a,"document",previous,reordered,"Reorder fixture contours")
	await UI.frames(tree,8)
	assert(ids(picking)==["Right"] and picking.path_primary().index==0 and picking.path_primary().shape.contour_name=="Renamed path")
	assert(picking.path_primary().shape.point_ids==right.point_ids)
	history.undo()
	await UI.frames(tree,8)
	assert(ids(picking)==["Right"] and picking.path_primary().index==1 and picking.path_primary().shape.point_ids==right.point_ids)
	assert(history.get_version()==version)
	print("PASS Block A selection: rename, reorder and Undo resolve primary contour by stable ID, preserving anchors")

	# Hiding a chosen path must not make Nodes edit an unrelated visible path.
	var hidden_doc=a.document.duplicate()
	var hidden=Contour.copy_shape(a.document.shapes[1])
	hidden.ink_visible=false
	hidden_doc.shapes=[a.document.shapes[0],hidden]
	h.change(a,"document",a.document,hidden_doc,"Hide selected contour fixture")
	await UI.frames(tree,5)
	assert(picking.path_intent() and picking.selected_paths().is_empty())
	screen.choose("nodes")
	await UI.frames(tree,5)
	assert(not h.nodes.usable())
	history.undo()
	await UI.frames(tree,5)
	assert(ids(picking)==["Right"] and history.get_version()==version)
	screen.choose("pick")
	await UI.frames(tree,5)
	# These commands currently change complete Art layers, so an explicit
	# contour-selection must not widen to the owner's other paths.
	var before=a.document
	var pose=a.transform
	for command in ["warp","weights","bind"]:
		assert(h.workspace.path_scope_reason(command)!="",command)
		h.workspace.run(command)
		assert(screen.mode=="pick" and a.warp==null and a.driver==null and a.field==null,command)
		assert(history.get_version()==version and a.transform==pose and a.document==before)
		assert(ids(picking)==["Right"])
	assert(layers.whole_layer_reason()!="")
	assert(not layers.group_selection() and a.get_parent()==part and history.get_version()==version)
	# Explicit whole-layer selection is a different target, permitted by the
	# scope rule. A parent + its own child is still one root, never double counted.
	picking.select_nodes([part,a])
	assert(picking.roots==[part] and not picking.path_intent())
	assert(h.workspace.path_scope_reason("warp")=="")
	var members=h.warp_tool.drawings()
	assert(members.size()==2 and members.has(a) and members.has(peer))
	assert(history.get_version()==version and a.document==original_doc and a.get_parent()==part)
	print("PASS Block A selection: Warp/Mesh/bone guard rejects narrow scope without Undo; explicit parent scope deduplicates members")
	# MAN-19/26: depth remains Curve when the ordinary layer row is selected.
	# Visible frame handles still respond, but a stationary click selects a
	# contour rather than widening its target to the entire layer.
	picking.target_kind=1
	picking.select_nodes([a])
	await UI.frames(tree,8)
	assert(picking.frame_allowed() and not picking.path_intent())
	var base=a.transform
	var layout=h.frame.layout(a)
	var handle=canvas.get_global_rect().position+layout.pts[h.frame.MOVE_HANDLE]
	assert(canvas.drawable_rect().has_point(handle-canvas.get_global_rect().position))
	# The Bucket's last press could have lost its release outside the canvas.
	screen.color_tools.consume_release=true
	UI.mouse(tree,handle,true)
	await tree.process_frame
	assert(not screen.color_tools.consume_release and not picking.pending_frame.is_empty())
	var move=InputEventMouseMotion.new()
	move.position=handle+Vector2(22,12)
	move.global_position=move.position
	move.relative=Vector2(22,12)
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(move,true)
	await tree.process_frame
	assert(picking.dragging_frame and a.transform!=base)
	UI.mouse(tree,move.position,false)
	await UI.frames(tree,6)
	assert(not picking.dragging_frame and history.get_version()==version+1 and a.document==original_doc)
	history.undo()
	await UI.frames(tree,6)
	assert(a.transform.is_equal_approx(base) and history.get_version()==version)
	await click(tree,canvas_point(h,a,Vector2(125,135)))
	assert(ids(picking)==["Left"] and not picking.frame_allowed())
	print("PASS MAN-19/26: layer frame responds at Curve depth, stale Bucket release cannot stop drag, stationary click selects exact contour")
	tree.quit()
