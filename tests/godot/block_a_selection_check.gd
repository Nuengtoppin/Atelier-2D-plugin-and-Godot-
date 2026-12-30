@tool
extends RefCounted

const Buttons=preload("edit20_palette_check.gd")
const Events=preload("window_gesture_check.gd")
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

static func layer_click(h,n,button=-1):
	var tree=h.get_tree()
	var list=h.workspace.layers.list
	var row=h.workspace.layers.items[n]
	list.scroll_to_item(row)
	await UI.frames(tree,3)
	var rect=list.get_item_area_rect(row,0) if button<0 else list.get_item_area_rect(row,1,button)
	assert(rect.has_area() and list.get_item_at_position(rect.get_center())==row)
	var at=list.get_global_rect().position+rect.get_center()
	Events.motion(at,at,0)
	await UI.frames(tree,3)
	await click(tree,at)

static func drag_layer(h,a,history,gap=false):
	var tree=h.get_tree()
	var version=history.get_version()
	var base=a.transform
	var canvas=h.edit_screen.canvas
	var from=canvas_point(h,a,Vector2(190,115)) if gap else canvas.get_global_rect().position+h.frame.layout(a).pts[h.frame.MOVE_HANDLE]
	assert(h.picking.frame_allowed() and canvas.drawable_rect().has_point(from-canvas.get_global_rect().position))
	UI.drag(tree,from,from+Vector2(22,12))
	await UI.frames(tree,6)
	assert(a.transform!=base and history.get_version()==version+1)
	Events.key(KEY_Z,true)
	await UI.frames(tree,8)
	assert(a.transform.is_equal_approx(base) and history.get_version()==version and h.picking.roots==[a])

static func access_undo(h,a,part,history):
	var tree=h.get_tree()
	var w=h.edit_screen
	var layers=h.workspace.layers
	var version=history.get_version()
	await layer_click(h,a)
	for n in [a,part]:
		for button in [0,1]:
			await layer_click(h,n,button)
			assert(n.visible==(button==1) and n.get_meta("_edit_lock_",false)==(button==1))
			assert(layers.protected(a) and h.picking.roots.is_empty() and not h.picking.frame_allowed())
			assert(history.get_version()==version+1)
			if n==a:
				Events.key(KEY_Z,true)
				await UI.frames(tree,8)
			else:await Buttons.click_button(tree,w.undo_button,w.category_scroll)
			assert(not layers.protected(a) and history.get_version()==version)
			assert(EditorInterface.get_selection().get_selected_nodes()==[a] and layers.items[a].is_selected(0))
			assert(h.picking.roots==[a] and h.picking.frame_allowed(),"Frame after Undo: %s / %s"%[n.name,button])
			await drag_layer(h,a,history)
	print("PASS Layers: layer and parent eye/lock Undo restores row, frame, drag and one-step Undo (4/4) ",TranslationServer.get_tool_locale())
	await tree_path_click(h,a,"Right")
	await layer_click(h,part,0)
	assert(h.picking.path_intent() and ids(h.picking).is_empty())
	for redo in [false,true,false]:
		await Buttons.click_button(tree,w.redo_button if redo else w.undo_button,w.category_scroll)
		assert(layers.protected(a)==redo and not h.picking.frame_allowed())
		assert(ids(h.picking)==([] if redo else ["Right"]) and h.picking.path_intent())
		assert(layers.ink_rows.paths[a]["Right"].is_selected(0)==(not redo))
	assert(history.get_version()==version)
	await layer_click(h,a,1)
	assert(ids(h.picking).is_empty() and h.picking.path_intent())
	await layer_click(h,a,1)
	assert(ids(h.picking)==["Right"] and not h.picking.frame_allowed())
	for i in 2:await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	assert(history.get_version()==version and ids(h.picking)==["Right"])
	print("PASS Layers: parent visibility Undo/Redo and layer unlock retain exact path intent")

static func double_click_path(h,a,history):
	var tree=h.get_tree()
	var w=h.edit_screen
	var layers=h.workspace.layers
	var version=history.get_version()
	for depth in [0,1,2,3]:
		h.picking.target_kind=depth
		await tree_path_click(h,a,"Right")
		assert(ids(h.picking)==["Right"] and h.nodes.active==1)
		var point=canvas_point(h,a,Vector2(80,135) if depth==3 else Vector2(125,135))
		await click(tree,point)
		await click(tree,point,false,false,true)
		assert(w.mode=="nodes" and h.nodes.art==a and h.nodes.active==0 and ids(h.picking)==["Left"],"Double-click depth %d"%depth)
		assert(h.picking.path_primary().id=="Left" and h.picking.scope==a)
		assert(layers.ink_rows.paths[a]["Left"].is_selected(0) and not layers.ink_rows.paths[a]["Right"].is_selected(0))
		assert(not layers.items[a].is_selected(0) and not h.picking.frame_allowed())
		for id in ["warp","weights","bind"]:
			assert(w.modes[id].disabled and h.workspace.path_scope_reason(id)!="",id)
		if depth==0:
			Events.key(KEY_F2)
			await UI.frames(tree,6)
			assert(layers.rename_dialog.visible and layers.rename_target==a and layers.rename_path=="Left")
			layers.rename_dialog.hide()
		assert(history.get_version()==version)
		h.picking.leave()
		await UI.frames(tree,6)
	h.picking.target_kind=0
	await tree_path_click(h,a,"Left")
	var right=canvas_point(h,a,Vector2(270,135))
	await click(tree,right)
	await click(tree,right,false,false,true)
	assert(w.mode=="nodes" and h.nodes.active==1 and ids(h.picking)==["Right"])
	assert(layers.ink_rows.paths[a]["Right"].is_selected(0) and history.get_version()==version)
	h.picking.leave()
	await UI.frames(tree,6)
	print("PASS Layers: double-click targets the exact path in Nodes and Tree, guards Warp/Mesh/Bind at all four depths")

static func translated_names(h,a,peer,history):
	var tree=h.get_tree()
	var layers=h.workspace.layers
	var version=history.get_version()
	var path=a.get_path()
	var original=a.document.shapes[0]
	var visible=str(layers.list.tr("Up"))
	for use_path in [false,true]:
		if use_path:await tree_path_click(h,a,"Left")
		else:await layer_click(h,a)
		Events.key(KEY_F2)
		await UI.frames(tree,6)
		assert(layers.rename_dialog.visible and layers.rename_target==a)
		assert(layers.rename_path==("Left" if use_path else ""))
		layers.rename_field.text="Up"
		layers.rename_dialog.confirmed.emit()
		await UI.frames(tree,8)
		assert(not layers.rename_dialog.visible and history.get_version()==version+1,layers.rename_error.text)
		await layer_click(h,peer) # the current selection is always kept visible
		var row=layers.ink_rows.paths[a]["Left"] if use_path else layers.items[a]
		assert(row.get_text(0)=="Up")
		for query in ["no-match-738",visible.to_upper(),"up",""]:
			layers.layer_filter.text=query
			layers.layer_filter.text_changed.emit(query)
			assert(layers.items[a].visible==(query!="no-match-738"),query)
			if use_path and query!="no-match-738" and query!="":assert(not layers.items[a].collapsed)
			assert(h.picking.roots==[peer] and history.get_version()==version+1)
		assert(a.document.shapes[0].svg_id=="Left" and a.document.shapes[0].point_ids==original.point_ids)
		if use_path:assert(a.get_path()==path and a.document.shapes[0].contour_name=="Up")
		else:assert(a.name=="Up")
		history.undo()
		await UI.frames(tree,8)
		assert(history.get_version()==version and a.get_path()==path and a.document.shapes[0]==original)
	print("PASS Layers: F2 layer and path search by authored Up and visible ",visible,", names and IDs restored by Undo")

static func new_names(h,ink,history):
	var tree=h.get_tree()
	var l=h.workspace.layers
	var w=h.edit_screen
	var version=history.get_version()
	await layer_click(h,ink)
	await Buttons.click_button(tree,l.edit_folder)
	var outer=h.chosen
	await Buttons.click_button(tree,l.edit_folder)
	var inner=h.chosen
	await Buttons.click_button(tree,l.edit_new)
	var child=h.chosen
	w.choose("pick")
	await UI.frames(tree,6)
	assert(child.get_parent()==inner and inner.get_parent()==outer and outer.get_parent()==ink.get_parent())
	assert(child.name!=ink.name and inner.name!=outer.name)
	for n in [inner,child]:
		await layer_click(h,n)
		l.edit_more.get_popup().id_pressed.emit(l.MOVE_PARENT)
		await UI.frames(tree,8)
		assert(n.get_parent()==ink.get_parent(),l.status.text)
	for i in 5:await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	assert(history.get_version()==version)
	print("PASS Layers: new layers and groups in separate branches keep distinct names when moving up")

static func sibling_order(h,a,peer,history):
	var tree=h.get_tree()
	var l=h.workspace.layers
	var w=h.edit_screen
	var version=history.get_version()
	var parent=a.get_parent()
	# The bottom edge of another sibling is distinct from empty space below the tree.
	await layer_click(h,peer)
	l.items[a].collapsed=true
	l.items[peer].collapsed=true
	await UI.frames(tree,4)
	assert(l.order==[peer,a] and not l.items[a].get_next_visible())
	var start=l.list.get_global_rect().position+l.list.get_item_area_rect(l.items[peer],0).get_center()
	var row=l.list.get_item_area_rect(l.items[a],0)
	var end=l.list.get_global_rect().position+Vector2(row.get_center().x,row.end.y-2)
	Events.motion(start,start,0)
	await UI.frames(tree,2)
	Events.button(start,true)
	await UI.frames(tree,2)
	Events.motion(start,start+Vector2(18,0))
	await UI.frames(tree,3)
	Events.motion(start+Vector2(18,0),end)
	await UI.frames(tree,4)
	assert(tree.root.gui_is_dragging() and l.list.get_drop_section_at_position(end-l.list.get_global_rect().position)>0)
	Events.button(end,false)
	await UI.frames(tree,10)
	assert(peer.get_parent()==parent and l.order==[a,peer] and l.items[peer].is_selected(0))
	assert(history.get_version()==version+1)
	await Buttons.click_button(tree,l.edit_new)
	var added=h.chosen
	w.choose("pick")
	await UI.frames(tree,6)
	assert(added.get_parent()==parent and l.order==[a,added,peer])
	await new_names(h,added,history)
	await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	assert(l.order==[a,peer])
	await Buttons.click_button(tree,w.redo_button,w.category_scroll)
	assert(l.order==[a,added,peer])
	await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	await layer_click(h,peer)
	w.choose("rectangle")
	await UI.frames(tree,5)
	var at=w.canvas.get_global_rect().get_center()
	UI.drag(tree,at,at+Vector2(65,45))
	await UI.frames(tree,6)
	assert(h.chosen!=peer and h.chosen.get_parent()==parent and l.order==[a,h.chosen,peer])
	w.choose("pick")
	await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	await Buttons.click_button(tree,w.undo_button,w.category_scroll)
	assert(l.order==[peer,a] and history.get_version()==version)
	print("PASS Layers: bottom edge of folded sibling reorders locally, new sibling keeps its slot through Redo")

static func hover_snapshot(h):
	var result={}
	var canvas=h.edit_screen.canvas
	for art in canvas.visible_art():
		if art.overlay_ready and art.get_instance_id() in canvas.rendered_ids:
			result[art]=h.picking.hover_stamp(art)
	return result

static func hover_parity(h,a,snapshot):
	var hits=0
	for p in [Vector2(125,135),Vector2(80,100),Vector2(200,150),Vector2(250,135),Vector2(420,130)]:
		var point=h.canvas_for(a)*p
		for kind in [0,1,2,3]:
			var fresh=h.picking.detail(point,kind)
			assert(h.picking.hover_detail(point,kind,snapshot)==fresh,"hover parity at %s / %d"%[str(point),kind])
			if not fresh.is_empty():hits+=1
	assert(hits>0)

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
	await translated_names(h,a,peer,history)
	await sibling_order(h,a,peer,history)
	await access_undo(h,a,part,history)
	await double_click_path(h,a,history)
	h.focus(figure)
	screen.choose("pick")
	await UI.frames(tree,8)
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
	for depth in [1,2,3]:
		picking.target_kind=depth
		await layer_click(h,a)
		for gap in [false,true]:await drag_layer(h,a,history,gap)
	assert(a.document==original_doc and history.get_version()==version)
	print("PASS MAN-19/26: selected layer drag by handle and gap, Curve/Fill/Stroke (6/6)")
	# MAN-16: reuse only the geometry rendered in this draw pass. Both
	# hover and click resolve the same visible path identities and depth.
	picking.select_nodes([a])
	canvas.queue_redraw()
	await UI.frames(tree,8)
	var hover_pass=hover_snapshot(h)
	assert(picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	# No stale overlay is accepted after losing readiness or rerendering.
	a.overlay_ready=false
	assert(not picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	canvas.queue_redraw()
	await UI.frames(tree,8)
	assert(not picking.hover_ready(a,hover_pass))
	hover_pass=hover_snapshot(h)
	assert(picking.hover_ready(a,hover_pass))
	# A changed camera must fall back immediately, even before redraw.
	var zoom=canvas.zoom
	var offset=canvas.offset
	canvas.zoom_at(canvas.drawable_rect().get_center(),1.1)
	assert(not picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	canvas.zoom=zoom
	canvas.offset=offset
	canvas.queue_redraw()
	await UI.frames(tree,8)
	hover_pass=hover_snapshot(h)
	a.position+=Vector2(35,0)
	assert(not picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	a.transform=base
	canvas.queue_redraw()
	await UI.frames(tree,8)
	# The same transform with a changed Warp pose must also invalidate.
	var warp=preload("res://addons/atelier/runtime/warp.gd").new()
	var grid=preload("res://addons/atelier/runtime/cage.gd").grid(Rect2(70,90,235,100))
	grid.smooth=true
	warp.grid=grid
	a.warp_space=a
	a.warp=warp
	canvas.queue_redraw()
	await UI.frames(tree,8)
	hover_pass=hover_snapshot(h)
	assert(picking.hover_ready(a,hover_pass))
	var next=grid.duplicate(true)
	next.delta[4]+=Vector2(7,4)
	assert(warp.try_grid(next) and a.has_warp())
	assert(not picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	canvas.queue_redraw()
	await UI.frames(tree,8)
	hover_pass=hover_snapshot(h)
	assert(picking.hover_ready(a,hover_pass))
	hover_parity(h,a,hover_pass)
	print("PASS MAN-16 passive hover parity in Layer/Curve/Fill/Stroke, readiness, rerender, zoom, transform and live Warp pose")
	# Open another actual editor scene. No token from the old draw can be
	# consulted for a path in the new scene.
	EditorInterface.open_scene_from_path("res://examples/Daisy/Playground.tscn")
	await UI.frames(tree,40)
	assert(EditorInterface.get_edited_scene_root()!=scene and picking.canvas_scene!=scene)
	if is_instance_valid(a):assert(not picking.hover_ready(a,hover_pass))
	var new_mouse=canvas.drawable_rect().get_center()
	for kind in [0,1,2,3]:assert(picking.hover_detail(new_mouse,kind,hover_pass)==picking.detail(new_mouse,kind))
	print("PASS MAN-16 changing editor scenes cannot reuse the old draw pass")
	tree.quit()
