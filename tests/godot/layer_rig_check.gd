@tool
extends RefCounted
const Sleeve=preload("sleeve07_check.gd")
const NativeHistory=preload("native_history_check_helper.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 15:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	var figure=root.get_node("Figure")
	var bone=figure.get_node("Skeleton2D/Bone_1/Bone_2")
	var cloth=figure.get_node("sleeve/Sleeve/Cloth")
	var cuff=figure.get_node("sleeve/Sleeve/Cuff")
	var panel=Sleeve.drawing(figure,"Panel")
	var fold=Sleeve.drawing(figure,"Fold")
	var mesh=panel.skin_owner()
	var l=h.workspace.layers
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	l.show()
	var before={}
	for angle in [0,20,40]:
		await Sleeve.set_pose(h,figure,bone,angle)
		before[angle]=Sleeve.snapshot(figure)
		assert(Sleeve.guide_error(fold)<0.03)
	await Sleeve.set_pose(h,figure,bone,0)
	assert(h.rig.has_preview() and not h.rig.preview_changed())
	await preload("motion_exit_check.gd").click(tree,h.edit_screen.rig_reset)
	assert(not h.rig.has_preview())
	Sleeve.assert_snap(before[0],Sleeve.snapshot(figure))
	h.workspace.run("pick")
	h.picking.select_nodes([panel,fold])
	l.refresh()
	var order=l.order.duplicate()
	assert(l.group_selection(),str(l.status.text))
	var folder=h.chosen
	assert(panel.get_parent()==folder and fold.get_parent()==folder and folder.get_parent()==cloth)
	assert(panel.skin_owner()==mesh and fold.skin_owner()==mesh and fold.slide_guide==panel)
	assert(h.tree_tools.relocate_layers([folder],cuff),str(l.status.text))
	l.refresh()
	assert(folder.get_parent()==cuff and l.order==order)
	assert(panel.skin_owner()==mesh and fold.skin_owner()==mesh and fold.slide_guide==panel)
	assert(h.reimporter.source_for(panel)==figure.get_node("sleeve"))
	assert(NativeHistory.native(h.edit_screen))
	assert(folder.get_parent()==cloth)
	assert(NativeHistory.native(h.edit_screen,true))
	assert(folder.get_parent()==cuff)
	print("PASS Layer rig: shared mesh/warp/seam and source IDs survive multi-layer grouping and transfer through another folder, Undo/Redo")
	assert(not h.tree_tools.relocate_layers([folder],figure) and folder.get_parent()==cuff)
	print("PASS Layer rig: move outside inherited skin owner rejected before reaching Undo history")
	for angle in [0,20,40]:
		await Sleeve.set_pose(h,figure,bone,angle)
		Sleeve.assert_snap(before[angle],Sleeve.snapshot(figure))
		assert(Sleeve.guide_error(fold)<0.03)
		print("PASS Layer rig: geometry, corrective keys and seam at ",angle," degrees match the original")
	await Sleeve.set_pose(h,figure,bone,0)
	assert(h.rig.has_preview() and not h.rig.preview_changed())
	await preload("motion_exit_check.gd").click(tree,h.edit_screen.rig_reset)
	assert(not h.rig.has_preview())
	Sleeve.assert_snap(before[0],Sleeve.snapshot(figure))
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK and ResourceSaver.save(packed,"res://tests/proof/LayerRigSaved.tscn")==OK)
	var file=FileAccess.open("res://tests/proof/LayerRigParity.bin",FileAccess.WRITE)
	file.store_var(before)
	file.close()
