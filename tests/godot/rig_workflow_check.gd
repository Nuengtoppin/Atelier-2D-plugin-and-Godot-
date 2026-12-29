@tool
extends RefCounted
const R=preload("edit10_rig_check.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var fig=EditorInterface.get_edited_scene_root()
	if fig.scene_file_path=="res://Workshop.tscn":
		await preload("rig_binding_check.gd").check(h)
		return
	assert(fig.scene_file_path=="res://examples/Look/Studio.tscn")
	tree.root.size=Vector2i(1366,768)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var r=h.rig
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(fig))
	h.focus(fig)
	for i in 5:await tree.process_frame
	w.canvas.fit()
	# Keep the entire fixture chain inside the actual drawable viewport.
	# Old synthetic clicks silently created an off-canvas bone outside the viewport.
	w.canvas.offset+=w.canvas.drawable_rect().get_center()-r.canvas()*Vector2(200,100)
	for point in [Vector2(100,100),Vector2(200,100),Vector2(300,100)]:
		assert(w.canvas.drawable_rect().has_point(r.canvas()*point))
	w.modes.chain.pressed.emit()
	R.drag(h,Vector2(100,100),Vector2(200,100))
	R.click(h,Vector2(300,100))
	R.key(w.canvas,KEY_ENTER)
	assert(r.bones().size()==2)
	var b=r.bones()[0]
	var tip=r.bones()[1]
	w.modes.bind.pressed.emit()
	assert(w.rig_layers.get_item_text(0)=="Figure · 9")
	var drawings=r.targets.duplicate()
	assert(drawings.size()==9)
	R.click(h,R.middle(r,b))
	assert(drawings.all(func(n):return n.driver==b))
	undo.undo()
	assert(drawings.all(func(n):return n.driver==null))
	undo.redo()
	assert(drawings.all(func(n):return n.driver==b))
	print("PASS RigWorkflow Figure · 9 binds as one Undo/Redo")
	w.modes.pose.pressed.emit()
	R.bone(w,r,b)
	w.rig_angle.value=38
	w.rig_numeric.pressed.emit()
	assert(r.has_preview())
	for n in drawings:assert(absf(rad_to_deg(n.rotation)-38)<0.01)
	for i in 5:await tree.process_frame
	for tab in ["motion","deform","rig","draw","rig"]:
		var click=InputEventMouseButton.new()
		click.position=w.category_buttons[tab].get_global_rect().get_center()
		click.button_index=MOUSE_BUTTON_LEFT
		click.button_mask=MOUSE_BUTTON_MASK_LEFT
		click.pressed=true
		tree.root.push_input(click,true)
		click.pressed=false
		click.button_mask=0
		tree.root.push_input(click,true)
		assert(w.category==tab and r.has_preview(),str([tab,w.category,click.position,w.category_scroll.get_global_rect(),r.has_preview()]))
	w.modes.pick.pressed.emit()
	assert(r.has_preview() and w.mode=="pose")
	var layers=h.workspace.layers
	layers.refresh()
	layers.list.deselect_all()
	layers.items[fig.get_node("Shell")].select(0)
	layers.on_multi(null,0,true)
	for i in 3:await tree.process_frame
	assert(r.has_preview() and EditorInterface.get_selection().get_selected_nodes()==[fig])
	w.rig_reset.pressed.emit()
	assert(not r.has_preview())
	assert(EditorInterface.get_selection().get_selected_nodes()==[fig])
	print("PASS RigWorkflow FK 38 all drawings, tabs, preview guard and Reset")
	w.modes.bind.pressed.emit()
	w.rig_unlink.pressed.emit()
	assert(drawings.all(func(n):return n.driver==null))
	undo.undo()
	assert(drawings.all(func(n):return n.driver==b))
	undo.redo()
	layers.show()
	layers.refresh()
	layers.schedule()
	layers.list.deselect_all()
	layers.items[fig.get_node("Shell")].select(0)
	layers.items[fig.get_node("Mask")].select(0)
	layers.on_multi(null,0,true)
	for i in 5:await tree.process_frame
	w.modes.bind.pressed.emit()
	R.click(h,R.middle(r,tip))
	assert(drawings.filter(func(n):return n.driver==tip).size()==2,str([EditorInterface.get_selection().get_selected_nodes(),r.hint.text,w.mode]))
	r.inspect_bone(tip)
	for i in 5:await tree.process_frame
	assert(r.numeric_bone==tip and EditorInterface.get_selection().get_selected_nodes().size()==2)
	var effects=h.effect_context
	effects.show()
	for i in 6:await tree.process_frame
	effects.art_pick.select(effects.scope.find(fig.get_node("Mask")))
	effects.art_pick.item_selected.emit(effects.art_pick.selected)
	effects.open_tool("fx")
	for i in 5:await tree.process_frame
	assert(h.influences.art==fig.get_node("Mask") and h.influences.writable(),effects.reason())
	assert(EditorInterface.get_selection().get_selected_nodes().size()==2)
	w.modes.pick.pressed.emit()
	w.modes.fx.pressed.emit()
	assert(h.influences.art==fig.get_node("Mask") and h.influences.writable())
	w.modes.joint.pressed.emit()
	assert(w.mode=="joint" and r.numeric_bone==tip and not h.influences.panel.is_visible_in_tree())
	h.focus(fig)
	for i in 5:await tree.process_frame
	w.modes.bind.pressed.emit()
	for i in 6:await tree.process_frame
	w.canvas.fit()
	var eye=fig.get_node("LeftEye")
	eye.set_meta("_edit_lock_",true)
	R.click(h,R.middle(r,b))
	assert(eye.driver==null and drawings.filter(func(n):return n.driver==b).size()==6,str([w.mode,r.mode.selected,r.hint.text,r.binding_caption,EditorInterface.get_selection().get_selected_nodes(),w.canvas.size,r.canvas()*R.middle(r,b)]))
	eye.remove_meta("_edit_lock_")
	R.click(h,R.middle(r,b))
	assert(drawings.filter(func(n):return n.driver==b).size()==7)
	w.rig_unlink.pressed.emit()
	assert(drawings.filter(func(n):return n.driver==tip).size()==2,str([EditorInterface.get_selection().get_selected_nodes(),r.hint.text,w.mode]))
	print("PASS RigWorkflow Layers, scoped FX to Rig, locked member and mixed drivers")
	w.modes.joint.pressed.emit()
	R.bone(w,r,b)
	assert(r.delete_blocker(b)!="")
	R.bone(w,r,tip)
	assert(r.delete_blocker(tip)!="")
	w.modes.bind.pressed.emit()
	w.rig_unlink.pressed.emit()
	w.modes.joint.pressed.emit()
	R.bone(w,r,tip)
	var motor=fig.get_node("AtelierMotion")
	motor.axis_x=tip
	assert(r.delete_blocker(tip)!="")
	motor.axis_x=null
	tip.set_meta("atelier_bone_id","rig_qa")
	eye.parameters["rig_qa"]={"tracks":{}}
	assert(r.delete_blocker(tip).contains("parameters"))
	eye.parameters.erase("rig_qa")
	eye.skin_data={"bounds":Rect2(0,0,100,100),"cells":Vector2i(2,2),"maps":{"rig_qa":PackedFloat32Array([1,1,1,1,1,1,1,1,1])}}
	assert(r.delete_blocker(tip).contains("skin_data"))
	eye.skin_data={}
	tip.remove_meta("atelier_bone_id")
	assert(r.delete_blocker(tip)=="",r.delete_blocker(tip))
	w.rig_delete.pressed.emit()
	assert(w.bone_dialog.visible)
	w.bone_dialog.hide()
	w.bone_dialog.confirmed.emit()
	assert(not tip.is_inside_tree())
	undo.undo()
	assert(tip.get_parent()==b and tip.owner==fig)
	undo.redo()
	assert(not tip.is_inside_tree())
	undo.undo()
	assert(tip.owner==fig)
	h.picking.select_nodes([fig.get_node("Shell"),fig.get_node("Mask")])
	layers.refresh()
	assert(layers.group_selection())
	var folder=h.chosen
	w.modes.bind.pressed.emit()
	assert(w.rig_layers.get_item_text(0)==layers.layer_caption(folder)+" · 2",r.hint.text)
	R.click(h,R.middle(r,b))
	assert(folder.driver==b)
	w.rig_unlink.pressed.emit()
	assert(folder.driver==null)
	print("PASS RigWorkflow guarded deletion, confirmation, Undo/Redo and folder binding")
