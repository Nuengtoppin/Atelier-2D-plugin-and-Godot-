@tool
extends RefCounted
const Polish=preload("workshop_polish_check.gd")
const Stack=preload("res://addons/atelier/editor/layer_stack.gd")
const NativeHistory=preload("native_history_check_helper.gd")

static func save(root,path):
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK and ResourceSaver.save(scene,path)==OK)

static func rectangle(h,label,a,b,tint):
	var n=Polish.rectangle(h,a,b)
	n.name=label
	var shape=n.document.shapes[0]
	shape.fill=tint
	shape.stroke=Color("243445")
	shape.width=3.0
	n.queue_redraw()
	return n

static func check(h):
	var tree=h.get_tree()
	for i in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 12:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var root=EditorInterface.get_edited_scene_root()
	var l=h.workspace.layers
	l.show()
	h.new_group()
	var figure=h.chosen
	var back=rectangle(h,"Back Hair",Vector2(190,130),Vector2(410,320),Color("534f9c"))
	var face=rectangle(h,"Face",Vector2(275,170),Vector2(480,360),Color("ffcf9c"))
	var front=rectangle(h,"Front Hair",Vector2(170,105),Vector2(380,225),Color("8c63d4"))
	h.workspace.run("pick")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 12:await tree.process_frame
	l.refresh()
	assert(l.order==[front,face,back])
	h.picking.select_nodes([front,back])
	assert(l.group_selection(),str(l.status.text))
	l.refresh()
	var group=h.chosen
	group.name="Hair"
	l.refresh()
	assert(l.order==[front,face,back] and front.get_parent()==group and back.get_parent()==group)
	var original=[front.z_index,face.z_index,back.z_index,group.z_index]
	save(root,"res://tests/proof/LayerDemo_Before.tscn")
	assert(l.toggle_draw_order_group(),str(l.status.text))
	l.refresh()
	assert(l.order==[front,back,face])
	save(root,"res://tests/proof/LayerDemo_OneSlot.tscn")
	var packed=load("res://tests/proof/LayerDemo_OneSlot.tscn").instantiate()
	var copy=packed.get_node(str(figure.name)).get_node("Hair")
	assert(copy.has_meta(l.DrawOrderGroup.KEY) and copy.get_child_count()==2)
	packed.free()
	print("PASS Draw-order demo: front hair/face/back hair remain interleaved normally, one-slot mode puts the hair into one block; metadata saved")
	var plan=Stack.plan(l,[group],face,true)
	assert(plan.has("changes"),str(plan.get("why","Unknown error")))
	l.apply_order(plan)
	l.refresh()
	assert(l.order==[face,front,back])
	save(root,"res://tests/proof/LayerDemo_OneSlotMoved.tscn")
	var expected_z=back.z_index
	back.z_index+=1
	assert(not l.toggle_draw_order_group() and group.has_meta(l.DrawOrderGroup.KEY))
	back.z_index=expected_z
	print("PASS Draw-order demo: externally changed Z is not silently overwritten")
	assert(l.toggle_draw_order_group(),str(l.status.text))
	l.refresh()
	assert(l.order==[front,face,back] and [front.z_index,face.z_index,back.z_index,group.z_index]==original)
	save(root,"res://tests/proof/LayerDemo_Restored.tscn")
	print("PASS Draw-order demo: move the entire block behind face, disable block mode, restore exact original interleaving and Z")
	assert(NativeHistory.native(h.edit_screen))
	l.refresh()
	assert(l.order==[face,front,back] and group.has_meta(l.DrawOrderGroup.KEY))
	assert(not l.group_selection(true))
	assert(NativeHistory.native(h.edit_screen,true))
	l.refresh()
	assert(l.order==[front,face,back] and not group.has_meta(l.DrawOrderGroup.KEY))
	print("PASS Draw-order demo: restore toggle Undo/Redo, structural ungroup safely blocked in single-layer mode")
	# Reopen the real saved one-slot scene and restore from serialized metadata.
	EditorInterface.open_scene_from_path("res://tests/proof/LayerDemo_OneSlotMoved.tscn")
	for i in 20:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path.ends_with("LayerDemo_OneSlotMoved.tscn"))
	var fig=reopened.get_node("Figure")
	var hair=fig.get_node("Hair")
	var restored_front=hair.get_node("Front Hair")
	var restored_back=hair.get_node("Back Hair")
	var restored_face=fig.get_node("Face")
	h.picking.select_nodes([hair])
	l.refresh()
	assert(hair.has_meta(l.DrawOrderGroup.KEY) and l.toggle_draw_order_group(),str(l.status.text))
	l.refresh()
	assert(l.order==[restored_front,restored_face,restored_back] and [restored_front.z_index,restored_face.z_index,restored_back.z_index,hair.z_index]==original)
	print("PASS Draw-order demo: actual editor reopen restores exact original draw order from the saved one-slot snapshot")
