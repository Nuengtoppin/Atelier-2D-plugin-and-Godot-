@tool
extends RefCounted

const C=preload("res://addons/atelier/editor/contour.gd")
const L10n=preload("res://addons/atelier/editor/localization.gd")

static func frames(tree,count=10):
	for i in count:
		await tree.process_frame

static func artwork(h,parent,label,position):
	var a=h.item(label,parent,true)
	var shape=C.primitive(Rect2(position,Vector2(70,50)),Transform2D.IDENTITY,false)
	shape.fill=Color("719fbc")
	shape.stroke=Color("223344")
	shape.width=2.0
	a.document=C.replace({},shape)
	return a

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1920,1080)
	await frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,20)
	var l=h.workspace.layers
	var canvas=h.edit_screen.canvas
	assert(h.edit_screen.active)
	l.show()
	l.dock.make_visible()
	var figure=h.make_figure()
	var source=h.item("Source",figure)
	var dest=h.item("Destination",figure)
	var inside=h.item("Nested",source)
	inside.position=Vector2(12,9)
	dest.transform=Transform2D(0.13,Vector2(1.2,0.9),0.0,Vector2(15,-9))
	var move=artwork(h,inside,"Movable",Vector2(80,100))
	var external=artwork(h,dest,"Neighbor",Vector2(190,100))
	external.slide_guide=move
	h.add_tree(root,figure,"Focus fixture")
	h.picking.select_nodes([source])
	h.workspace.run("pick")
	await frames(tree,12)
	l.refresh()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=history.get_version()
	var order=l.order.duplicate()
	var document=move.document
	var ids=move.document.shapes[0].point_ids.duplicate()
	var world=move.global_transform
	var outside_color=external.modulate
	var scope_color=move.modulate
	var outside_tint=canvas.tint_for(external)
	var inside_tint=canvas.tint_for(move)
	assert(l.items.has(figure) and l.items.has(external))

	# Enter through the artist tree, not a second selection state. Ancestor
	# breadcrumb rows are visible but cannot select or edit out-of-scope.
	l.list.set_selected(l.items[source],0)
	l.list.item_activated.emit()
	await frames(tree,5)
	assert(l.rename_dialog.visible and l.rename_target==source and h.picking.scope==null)
	l.rename_dialog.hide()
	l.show_context([],Vector2.ZERO,false,true)
	assert(not l.context.is_item_disabled(l.context.get_item_index(l.FOCUS_GROUP)))
	l.context.hide()
	l.context.id_pressed.emit(l.FOCUS_GROUP)
	await frames(tree,8)
	l.refresh()
	assert(h.picking.scope==source and l.focus_back.visible)
	assert(l.focus_back.text.contains("Source"))
	assert(l.items[source].visible and l.items[inside].visible and l.items[move].visible)
	assert(l.items[figure].visible and not l.items[figure].is_selectable(0))
	assert(not l.items[dest].visible and not l.items[external].visible)
	assert(canvas.visible_art().has(external) and not h.picking.inside(external))
	assert(canvas.focus_tint_for(external).is_equal_approx(Color(outside_tint,outside_tint.a*0.35)))
	assert(canvas.focus_tint_for(move).is_equal_approx(inside_tint))
	assert(external.modulate==outside_color and move.modulate==scope_color and external.visible and move.visible)
	assert(history.get_version()==version)
	print("PASS A2 focus tree projects only local branch with read-only breadcrumbs, external art stays visible and dimmed without document edits")

	# Changing to a real curve editor must not lose local focus or switch
	# the rendering tint/links used for external neighboring geometry.
	h.picking.select_nodes([move])
	h.workspace.run("nodes")
	await frames(tree,8)
	l.refresh()
	assert(h.picking.scope==source and h.chosen==move and h.nodes.toggle.button_pressed)
	assert(l.items[move].is_selected(0) and not l.items[external].visible)
	assert(canvas.focus_tint_for(external).is_equal_approx(Color(outside_tint,outside_tint.a*0.35)))
	assert(external.slide_guide==move and move.document==document)
	h.workspace.run("pick")
	l.focus_back.pressed.emit()
	await frames(tree,8)
	l.refresh()
	assert(h.picking.scope==null and not l.focus_back.visible)
	assert(l.items[figure].is_selectable(0) and l.items[external].visible and l.items[dest].visible)
	assert(canvas.focus_tint_for(external).is_equal_approx(outside_tint))
	assert(move.global_transform.is_equal_approx(world) and move.document==document and move.document.shapes[0].point_ids==ids)
	assert(external.slide_guide==move and l.order==order and history.get_version()==version)
	print("PASS A2 change tool inside focus and explicit Back restore all tree rows, tint, IDs, order, references and unchanged undo history")

	# Validate a concrete inherited-tint veto at hover; no expensive full
	# transaction or mutation may be needed just to explain the refusal.
	h.picking.select_nodes([move])
	l.refresh()
	l.list.drop_mode_flags=Tree.DROP_MODE_ON_ITEM|Tree.DROP_MODE_INBETWEEN
	l.items[dest].collapsed=true
	l.list.scroll_to_item(l.items[dest])
	await frames(tree,6)
	var point=l.list.get_item_area_rect(l.items[dest],0).get_center()
	assert(l.list.get_drop_section_at_position(point)==0)
	var payload={"atelier_layers":[move],"scene":root}
	var old_color=dest.modulate
	dest.modulate=Color(0.7,0.85,1.0,1.0)
	var rejection=L10n.pair("Перенос меняет унаследованную кость, сетку, цвет или масштаб.","Move changes inherited bone, mesh, color or singular scale.")
	assert(not l.can_drop_layer(point,payload) and l.status.text==rejection,l.status.text)
	l.drop_layer(point,payload)
	assert(move.get_parent()==inside and move.global_transform.is_equal_approx(world))
	assert(move.document.shapes[0].point_ids==ids and external.slide_guide==move and l.order==order)
	assert(history.get_version()==version)
	print("PASS A2 inherited tint is a known hover veto with localized reason and inert drop, no new undo")

	dest.modulate=old_color
	assert(l.can_drop_layer(point,payload),l.status.text)
	l.drop_layer(point,payload)
	l.refresh()
	assert(move.get_parent()==dest and move.global_transform.is_equal_approx(world))
	assert(move.document.shapes[0].point_ids==ids and external.slide_guide==move and l.order==order)
	assert(history.get_version()==version+1)
	history.undo()
	l.refresh()
	assert(move.get_parent()==inside and move.global_transform.is_equal_approx(world) and l.order==order)
	assert(move.document.shapes[0].point_ids==ids and external.slide_guide==move)
	history.redo()
	l.refresh()
	assert(move.get_parent()==dest and move.document.shapes[0].point_ids==ids and l.order==order)
	assert(external.slide_guide==move and move.global_transform.is_equal_approx(world))
	print("PASS A2 after removing veto the real drop preserves parent-space world pose, order, path identity and direct reference with one Undo/Redo")
	h.picking.select_nodes([dest])
	h.workspace.run("pick")
	await frames(tree,4)
	canvas.grab_focus()
	var events=preload("window_gesture_check.gd")
	events.key(KEY_C,true)
	await frames(tree,5)
	assert(l.clipboard.branch and l.clipboard.branch!=dest,l.status.text)
	h.picking.select_nodes([source])
	canvas.grab_focus()
	var stamp=history.get_version()
	events.key(KEY_V,true)
	await frames(tree,8)
	var pasted=h.chosen
	assert(pasted!=source and pasted.get_parent()==source and history.get_version()==stamp+1,l.status.text)
	var neighbor=pasted.get_node("Neighbor")
	var copied=pasted.get_node("Movable")
	assert(neighbor.slide_guide==copied and copied!=move and external.slide_guide==move)
	assert(copied.document.shapes[0]!=move.document.shapes[0] and copied.document.shapes[0].point_ids==ids)
	history.undo()
	assert(not pasted.is_inside_tree() and history.get_version()==stamp)
	history.redo()
	assert(pasted.is_inside_tree() and neighbor.slide_guide==copied)
	print("PASS Ctrl+C/V nested folder clones internal links, independent resources and one Undo/Redo")
	h.picking.select_nodes([external])
	l.clipboard_action(l.COPY_DRAWING)
	assert(history.get_version()==stamp+1 and external.slide_guide==move and l.status.text!="")
	h.picking.select_nodes([move])
	h.workspace.run("pick")
	await frames(tree,4)
	l.edit_new.pressed.emit()
	var sibling=h.chosen
	assert(sibling.get_parent()==dest and sibling.get_index()==move.get_index()+1)
	l.refresh()
	assert(l.items[sibling].get_text(0)==L10n.pair("Слой 1","Layer 1"))
	h.workspace.run("pick")
	h.picking.select_nodes([move])
	canvas.grab_focus()
	events.key(KEY_D,true)
	await frames(tree,6)
	var cloned=h.chosen
	assert(cloned!=move and cloned.get_parent()==dest and cloned.get_index()==move.get_index()+1 and sibling.get_index()==cloned.get_index()+1,l.status.text)
	assert(cloned.document.shapes[0]!=move.document.shapes[0] and cloned.document.shapes[0].point_ids==ids)
	history.undo()
	assert(not cloned.is_inside_tree() and external.slide_guide==move)
	history.redo()
	assert(cloned.is_inside_tree() and cloned.get_index()==move.get_index()+1)
	print("PASS Ctrl+D creates an independent sibling between two layers and keeps the original guide on Undo/Redo")
	h.workspace.run("pick")
	h.picking.select_nodes([dest])
	l.edit_folder.pressed.emit()
	assert(h.chosen.get_parent()==dest and l.is_folder(h.chosen))
	print("PASS external references refuse unsafe duplicate, Layer and Folder keep selected container")
	tree.quit()
