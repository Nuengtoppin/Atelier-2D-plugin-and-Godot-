@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const M=preload("mesh_cage_check.gd")

static func mouse(c,p,on):I.mouse(c,p,MOUSE_BUTTON_LEFT,on)
static func drag(c,p,q):
	mouse(c,p,true)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	mouse(c,q,false)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	var lib=h.workspace.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":lib.list.select(i);break
	lib.insert.pressed.emit()
	var unit=h.chosen
	var fig=h.rig.root
	var owner=unit.get_node("Tie")
	var blade=owner.get_node("Blade")
	var knot=owner.get_node("Knot")
	var silk=blade.get_node("Silk")
	var cap=knot.get_node("Cap")
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.09,0.93),0.0,Vector2(27,18)),"Transformed parent")
	c.fit()
	c.zoom_at(c.size*0.5,1.15)
	var doc=M.source_state(owner)
	var initial=M.art_state(owner)
	# An individual contour must never implicitly receive a shared whole-layer cage.
	h.focus(silk)
	assert(h.picking.select_path_targets([h.picking.path_ref([silk,0])]))
	assert(h.picking.path_primary().art==silk and h.picking.path_primary().index==0)
	assert(h.picking.path_intent() and h.picking.selected_paths().size()==1)
	var before_scope=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root)).get_version()
	assert(h.workspace.path_scope_reason("warp")!="" and h.workspace.path_scope_reason("weights")!="" and h.workspace.path_scope_reason("bind")!="")
	w.choose("warp")
	assert(not silk.warp and not h.warp_tool.active and h.picking.path_intent())
	assert(h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root)).get_version()==before_scope)
	h.picking.select_nodes([])
	print("PASS Edit12: selected contour does not silently broaden to whole-layer Warp/Mesh/bone binding")
	# Choose two actual groups through Edit clicks, not native tree rows.
	w.targets.select(4)
	w.targets.item_selected.emit(4)
	I.click(c,I.find_hit(h,silk))
	I.click(c,I.find_hit(h,cap),true)
	assert(h.picking.roots.size()==2 and h.picking.roots.has(blade) and h.picking.roots.has(knot))
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	assert(w.actions_button.disabled==false)
	w.actions_button.pressed.emit()
	var actions=h.workspace.layers
	assert(actions.context.visible and actions.commands.has("warp"))
	actions.context.id_pressed.emit(1000+actions.commands.find("warp"))
	actions.context.hide()
	for i in 5:await tree.process_frame
	var warp=h.warp_tool
	assert(w.mode=="warp" and warp.active and warp.panel.is_visible_in_tree())
	assert(silk.warp and silk.warp==cap.warp and silk.warp_space==owner and h.picking.roots.size()==2 and h.picking.roots.has(blade) and h.picking.roots.has(knot))
	var grid=silk.warp.grid.duplicate(true)
	var p=warp.points()[4]
	var q=p+Vector2(9,5)
	var nav=preload("canvas_navigation_check.gd")
	var ui=preload("xy_pin_check.gd")
	var original_zoom=c.zoom
	var original_offset=c.offset
	ui.mouse(tree,c.global_position+p,true)
	assert(warp.index==4)
	nav.zoom_out(tree,c,c.global_position+p)
	ui.mouse(tree,c.global_position+q,false)
	assert(warp.points()[4].distance_to(q)<0.1)
	c.zoom=original_zoom
	c.offset=original_offset
	assert(silk.warp.grid!=grid and M.source_state(owner)==doc and M.art_state(owner)!=initial)
	var changed=silk.warp.grid.duplicate(true)
	var posed=M.art_state(owner)
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	NativeHistory.native(w)
	assert(silk.warp.grid==grid)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 6:await tree.process_frame
	NativeHistory.run(w,true)
	assert(silk.warp.grid==changed and M.art_state(owner)==posed)
	print("PASS Edit12: actual Actions + shared Warp on two groups, transformed zoom drag and cross-screen Undo/Redo")
	h.picking.select_nodes([blade,knot])
	w.modes.warp.pressed.emit()
	var version=undo.get_version()
	p=warp.points()[4]
	mouse(c,p,true)
	I.motion(c,p+Vector2(5,-4),MOUSE_BUTTON_MASK_LEFT)
	assert(silk.warp.grid!=changed)
	R.key(c,KEY_ESCAPE)
	assert(silk.warp.grid==changed and undo.get_version()==version)
	mouse(c,p,true)
	I.motion(c,p+Vector2(5,-4),MOUSE_BUTTON_MASK_LEFT)
	I.motion(c,p+Vector2(5,-4),0)
	assert(silk.warp.grid==changed and undo.get_version()==version)
	mouse(c,p,true)
	I.motion(c,p+Vector2(5,-4),MOUSE_BUTTON_MASK_LEFT)
	blade.set_meta("_edit_lock_",true)
	h.sync()
	assert(silk.warp.grid==changed and undo.get_version()==version)
	blade.remove_meta("_edit_lock_")
	h.sync()
	w.choose("warp")
	assert(warp.active and warp.valid())
	warp.reset()
	assert(silk.warp.grid==grid and M.art_state(owner)==initial)
	NativeHistory.run(w)
	assert(silk.warp.grid==changed)
	var retained=silk.warp
	var history_before_done=undo.get_version()
	await preload("motion_exit_check.gd").click(tree,w.done_button)
	assert(w.mode=="pick" and not warp.active and silk.warp==retained and cap.warp==retained)
	assert(silk.warp.grid==changed and undo.get_version()==history_before_done)
	h.focus(silk)
	h.effect_context.show()
	h.effect_context.preview.select(3)
	h.effect_context.preview.item_selected.emit(3)
	var comparison=h.effect_context.preview_geometry()
	assert(not comparison.source.is_empty() and not comparison.result.is_empty())
	h.effect_context.preview.select(0)
	h.effect_context.preview.item_selected.emit(0)
	h.picking.select_nodes([blade,knot])
	w.choose("warp")
	warp.remove()
	assert(not silk.warp and not cap.warp and M.source_state(owner)==doc)
	print("PASS Edit12: Escape/lost release revert preview, reset Undo, remove shared rule")
	w.modes.pick.pressed.emit()
	h.picking.select_nodes([blade,knot])
	w.modes.weights.pressed.emit()
	var wt=h.weights
	for i in 5:await tree.process_frame
	assert(w.mode=="weights" and wt.panel.is_visible_in_tree() and wt.target==owner)
	wt.density.value=10
	wt.build(false)
	assert(owner.field and not owner.field.rings.is_empty())
	var base=owner.skin_data.duplicate(true)
	var rest=owner.field.rest.duplicate()
	wt.points.button.button_pressed=true
	assert(wt.editing() and wt.points.button.button_pressed)
	original_zoom=c.zoom
	original_offset=c.offset
	var topology_changed=false
	for i in rest.size():
		p=wt.xf()*owner.field.posed[i]
		if not Rect2(Vector2.ZERO,c.size).has_point(p):continue
		ui.mouse(tree,c.global_position+p,true)
		if wt.points.drag!=i:
			R.key(c,KEY_ESCAPE)
			ui.mouse(tree,c.global_position+p,false)
			continue
		nav.zoom_out(tree,c,c.global_position+p)
		I.motion(c,p+Vector2(1.0,0.5),MOUSE_BUTTON_MASK_LEFT)
		ui.mouse(tree,c.global_position+p+Vector2(1.0,0.5),false)
		c.zoom=original_zoom
		c.offset=original_offset
		if owner.skin_data!=base:topology_changed=true;break
	assert(topology_changed and owner.field.rest!=rest and M.source_state(owner)==doc)
	NativeHistory.run(w)
	assert(owner.skin_data==base and owner.field.rest==rest)
	print("PASS Edit12: topology handles modify rest mesh, not original curves; Undo restores exact basis")
	wt.cage_pose.button.button_pressed=true
	assert(wt.editing())
	var found=false
	for i in owner.field.rest.size():
		p=wt.xf()*owner.field.posed[i]
		mouse(c,p,true)
		if wt.cage_pose.index!=i:R.key(c,KEY_ESCAPE);continue
		I.motion(c,p+Vector2(3,2),MOUSE_BUTTON_MASK_LEFT)
		if owner.field.pose_offsets==PackedVector2Array() or not owner.field.pose_active:R.key(c,KEY_ESCAPE);continue
		mouse(c,p+Vector2(3,2),false)
		if owner.skin_data.has("pose_offsets"):found=true;break
	assert(found and owner.field.rest==rest and M.source_state(owner)==doc)
	var posed_mesh=owner.skin_data.duplicate(true)
	NativeHistory.run(w)
	assert(owner.skin_data==base)
	NativeHistory.run(w,true)
	assert(owner.skin_data==posed_mesh)
	print("PASS Edit12: shared silhouette build + actual cage handle drag retained topology and source; Undo/Redo")
	w.modes.pick.pressed.emit()
	h.focus(unit)
	w.modes.chain.pressed.emit()
	var bone_box=Rect2(h.rig.canvas()*Vector2(230,70),Vector2.ZERO)
	for v in [Vector2(230,145),Vector2(220,245)]:bone_box=bone_box.expand(h.rig.canvas()*v)
	var safe_view=c.drawable_rect().grow(-16.0)
	c.offset+=safe_view.get_center()-bone_box.get_center()
	c.zoom_at(safe_view.get_center(),minf(1.0,minf(safe_view.size.x/maxf(1.0,bone_box.size.x),safe_view.size.y/maxf(1.0,bone_box.size.y))))
	for v in [Vector2(230,70),Vector2(230,145),Vector2(220,245)]:assert(c.drawable_rect().has_point(h.rig.canvas()*v))
	R.drag(h,Vector2(230,70),Vector2(230,145))
	R.click(h,Vector2(220,245))
	R.key(c,KEY_ENTER)
	assert(h.rig.bones().size()==2)
	w.modes.pick.pressed.emit()
	h.focus(owner)
	w.modes.weights.pressed.emit()
	wt.build(true)
	assert(owner.field.maps.size()==2 and owner.field.rest==rest and owner.skin_data.pose_offsets==posed_mesh.pose_offsets)
	wt.paint.button_pressed=true
	var weights=owner.skin_data.duplicate(true)
	p=wt.xf()*owner.field.posed[owner.field.posed.size()/2]
	drag(c,p,p+Vector2(2,1))
	assert(owner.skin_data!=weights)
	var painted=owner.skin_data.duplicate(true)
	NativeHistory.run(w)
	assert(owner.skin_data==weights)
	NativeHistory.run(w,true)
	assert(owner.skin_data==painted)
	wt.paint.button_pressed=true
	p=wt.xf()*owner.field.posed[owner.field.posed.size()/2]
	I.mouse(c,p,MOUSE_BUTTON_RIGHT,true)
	I.motion(c,p+Vector2(4,2),MOUSE_BUTTON_MASK_RIGHT)
	owner.set_meta("_edit_lock_",true)
	h.sync()
	assert(owner.skin_data==painted)
	owner.remove_meta("_edit_lock_")
	h.sync()
	print("PASS Edit12: two existing bone channels, actual brush stroke, Undo/Redo, preserved topology")
	w.modes.pick.pressed.emit()
	h.focus(owner)
	owner.set_meta("_edit_lock_",true)
	h.sync()
	var unchanged=undo.get_version()
	w.choose("warp")
	w.choose("weights")
	assert(not warp.active and not wt.editing() and undo.get_version()==unchanged)
	owner.remove_meta("_edit_lock_")
	h.sync()
	h.picking.select_nodes([blade,knot])
	w.choose("warp")
	assert(silk.warp and silk.warp==cap.warp)
	p=warp.points()[4]
	drag(c,p,p+Vector2(4,3))
	var final_grid=silk.warp.grid.duplicate(true)
	w.choose("pick")
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK and ResourceSaver.save(scene,"res://tests/proof/Edit12Deform.tscn")==OK)
	var copy=ResourceLoader.load("res://tests/proof/Edit12Deform.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var target=copy.get_node(str(root.get_path_to(owner)))
	assert(target.skin_data==painted)
	var copy_silk=copy.get_node(str(root.get_path_to(silk)))
	var copy_cap=copy.get_node(str(root.get_path_to(cap)))
	assert(copy_silk.warp==copy_cap.warp and copy_silk.warp.grid==final_grid)
	copy.free()
	print("PASS Edit12: protected owner rejected and save/reopen retains brush/cage resource")
