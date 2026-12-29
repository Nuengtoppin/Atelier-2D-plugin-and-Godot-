@tool
extends RefCounted
const Buttons = preload("edit20_palette_check.gd")
const Stack=preload("res://addons/atelier/editor/layer_stack.gd")
const NativeHistory=preload("native_history_check_helper.gd")
const Polish=preload("workshop_polish_check.gd")

static func click_row(tree,l,n,shift=false,ctrl=false):
	l.list.scroll_to_item(l.items[n])
	for i in 4:await tree.process_frame
	var rect=l.list.get_item_area_rect(l.items[n],0)
	var e=InputEventMouseButton.new()
	e.position=l.list.get_global_rect().position+rect.get_center()
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.pressed=true
	tree.root.push_input(e,true)
	await tree.process_frame
	e.pressed=false
	e.button_mask=0
	tree.root.push_input(e,true)
	for i in 6:await tree.process_frame
static func canvas_click(tree,canvas,point,shift=false):
	assert(Rect2(Vector2.ZERO,canvas.size).has_point(point))
	var e=InputEventMouseButton.new()
	e.position=canvas.get_global_rect().position+point
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.shift_pressed=shift
	e.pressed=true
	tree.root.push_input(e,true)
	await tree.process_frame
	# Release Shift before the mouse, as can happen on a quick click.
	e.shift_pressed=false
	e.pressed=false
	e.button_mask=0
	tree.root.push_input(e,true)
	for i in 4:await tree.process_frame

static func key_group(tree,control,shift=false):
	control.grab_focus()
	var e=InputEventKey.new()
	e.keycode=KEY_G
	e.physical_keycode=KEY_G
	e.ctrl_pressed=true
	e.shift_pressed=shift
	e.pressed=true
	tree.root.push_input(e,true)
	await tree.process_frame
	e.pressed=false
	tree.root.push_input(e,true)
	for i in 6:await tree.process_frame
static func check_paint_order(host, arts: Array, front: Array):
	var canvas = host.edit_screen.canvas
	assert(host.picking.hit_artwork() == front and canvas.visible_art() == arts)
	var layer = arts[0]
	var z = layer.z_index
	layer.z_index += 2
	var hits = host.picking.hit_artwork()
	var painted = canvas.visible_art()
	assert(hits[0] == layer and painted[-1] == layer)
	painted.reverse()
	assert(painted == hits)
	layer.set_meta("_edit_lock_", true)
	assert(not host.picking.hit_artwork().has(layer) and canvas.visible_art().has(layer))
	layer.remove_meta("_edit_lock_")
	layer.hide()
	assert(not host.picking.hit_artwork().has(layer) and not canvas.visible_art().has(layer))
	layer.show()
	layer.z_index = z
	assert(host.picking.artwork() == front and canvas.visible_art() == arts)
	print("PASS paint and pick order reflect live Z, ties, hidden and locked layers immediately")

static func check(h):
	var tree=h.get_tree()
	for i in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 15:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var root=EditorInterface.get_edited_scene_root()
	var l=h.workspace.layers
	l.show()
	h.new_group()
	var figure=h.chosen
	h.new_folder()
	var ink_folder=h.chosen
	ink_folder.position=Vector2(47,29)
	h.draw_new()
	var ink=h.chosen
	h.workspace.run("pick")
	l.show()
	h.picking.select_nodes([ink])
	await tree.process_frame
	l.refresh()
	assert(ink.name=="Ink" and ink.get_parent()==ink_folder)
	var ink_world=ink.global_transform
	var ink_payload={"atelier_layers":[ink],"scene":root}
	var blank=Vector2(20,l.list.size.y-10)
	assert(not l.list.get_item_at_position(blank),str(l.list.size))
	var ink_area=l.list.get_item_area_rect(l.items[ink],0)
	var bottom=Vector2(ink_area.get_center().x,ink_area.end.y-2)
	assert(l.can_drop_layer(bottom,ink_payload) and l.drop_plan(bottom,ink_payload).destination==figure)
	assert(l.can_drop_layer(blank,ink_payload))
	l.drop_layer(blank,ink_payload)
	assert(ink.get_parent()==figure and ink.global_transform.is_equal_approx(ink_world),l.status.text)
	assert(NativeHistory.native(h.edit_screen) and ink.get_parent()==ink_folder)
	assert(NativeHistory.native(h.edit_screen) and not ink.is_inside_tree())
	assert(NativeHistory.native(h.edit_screen) and not ink_folder.is_inside_tree())
	h.focus(figure)
	print("PASS new Ink in nested folder drops into blank Tree area at Figure root, reversible")
	var arts=[]
	for i in 6:
		assert(h.rig.root==figure)
		var p=Vector2(70+90*i,80)
		arts.append(Polish.rectangle(h,p,p+Vector2(70,80)))
	h.workspace.run("pick")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 12:await tree.process_frame
	l.refresh()
	var initial=arts.duplicate()
	initial.reverse()
	assert(l.order==initial)
	check_paint_order(h, arts, initial)
	await click_row(tree,l,arts[5])
	await click_row(tree,l,arts[3],true)
	assert(l.items[arts[5]].is_selected(0) and l.items[arts[4]].is_selected(0) and l.items[arts[3]].is_selected(0) and h.picking.roots.size()==3)
	await click_row(tree,l,arts[4],false,true)
	assert(not l.items[arts[4]].is_selected(0) and h.picking.roots.size()==2)
	print("PASS Layer selection: real native Tree click, Shift range and Ctrl toggle synchronize selection with canvas")
	var screen = h.edit_screen
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var version := history.get_version()
	var selected_nodes = EditorInterface.get_selection().get_selected_nodes()
	var picked_layers = h.picking.roots.duplicate()
	for category in ["rig", "deform", "motion", "draw"]:
		await Buttons.click_button(tree, screen.category_buttons[category], screen.category_scroll)
		assert(screen.category == category and h.rig.root == figure)
		assert(screen.mode == "pick" and not screen.locked)
		assert(not screen.motion_visible() and not screen.timeline_button.button_pressed)
		assert(EditorInterface.get_selection().get_selected_nodes() == selected_nodes and h.picking.roots == picked_layers)
		assert(l.items[arts[5]].is_selected(0) and l.items[arts[3]].is_selected(0) and not l.items[arts[4]].is_selected(0))
		assert(history.get_version() == version)
	print("PASS two nonadjacent layers stay selected across Draw, Rig, Deform and Motion")
	var before={}
	for a in arts:before[a]=[a.document,a.global_transform,a.z_index,a.get_parent()]
	h.picking.select_nodes([arts[0],arts[2]])
	l.refresh()
	assert(l.items[arts[0]].is_selected(0) and l.items[arts[2]].is_selected(0))
	assert(h.picking.roots.size()==2 and h.picking.is_combined())
	var plan=Stack.plan(l,[arts[0],arts[2]],arts[5],false)
	assert(plan.has("changes"),str(plan.get("why","Unknown error")))
	l.apply_order(plan)
	l.refresh()
	assert(l.order==[arts[2],arts[0],arts[5],arts[4],arts[3],arts[1]])
	for a in arts:assert(a.document==before[a][0] and a.global_transform==before[a][1] and a.get_parent()==before[a][3])
	assert(l.items[arts[0]].is_selected(0) and l.items[arts[2]].is_selected(0))
	print("PASS Layer stack: two nonadjacent selected layers move as one block over four siblings; exact world transforms and IDs")
	assert(NativeHistory.native(h.edit_screen))
	l.refresh()
	assert(l.order==initial)
	for a in arts:assert(a.z_index==before[a][2])
	assert(NativeHistory.native(h.edit_screen,true))
	l.refresh()
	assert(l.order==[arts[2],arts[0],arts[5],arts[4],arts[3],arts[1]])
	print("PASS Layer stack: native Undo/Redo restores exact original and reordered depths")
	var lock=arts[4]
	lock.set_meta("_edit_lock_",true)
	l.refresh()
	assert(not Stack.plan(l,[arts[2],arts[0]],arts[1],true).has("changes"))
	lock.remove_meta("_edit_lock_")
	print("PASS Layer stack: locked intervening branch rejects without mutation")
	var other=arts[3]
	h.picking.select_nodes([other])
	l.refresh()
	var data={"atelier_layers":[other],"scene":root}
	l.list.drop_mode_flags=Tree.DROP_MODE_INBETWEEN
	var rect=l.list.get_item_area_rect(l.items[arts[2]],0)
	var pos=Vector2(rect.position.x+12,rect.position.y+2)
	assert(l.list.get_drop_section_at_position(pos)==-1)
	assert(l.can_drop_layer(pos,data))
	l.drop_layer(pos,data)
	l.refresh()
	assert(l.order[0]==other and l.items[other].is_selected(0))
	print("PASS Layer stack: real Tree drop target and actual drop callback, selection synchronized")
	# Reversible grouping preserves actual draw order, world transforms and IDs.
	var snapshot=l.order.duplicate()
	var children=Array(figure.get_children())
	var canvas=h.edit_screen.canvas
	canvas.fit()
	for i in 4:await tree.process_frame
	var edit=preload("edit09_check.gd")
	await canvas_click(tree,canvas,edit.find_hit(h,arts[0]))
	await canvas_click(tree,canvas,edit.find_hit(h,arts[2]),true)
	assert(h.picking.roots.size()==2 and l.items[arts[0]].is_selected(0) and l.items[arts[2]].is_selected(0))
	await key_group(tree,canvas)
	l.refresh()
	var folder=h.chosen
	assert(folder!=null and folder.get_child_count()==2 and arts[0].get_parent()==folder and arts[2].get_parent()==folder)
	assert(l.order==snapshot and l.items[folder].is_selected(0))
	for a in arts:assert(a.global_transform.is_equal_approx(before[a][1]) and a.document==before[a][0])
	assert(NativeHistory.native(h.edit_screen))
	l.refresh()
	assert(not folder.is_inside_tree() and Array(figure.get_children())==children and l.order==snapshot)
	assert(NativeHistory.native(h.edit_screen,true))
	l.refresh()
	assert(folder.is_inside_tree() and l.order==snapshot)
	print("PASS Layer tree: canvas Ctrl+G for noncontiguous grouping, unchanged render order and exact hierarchy restored after Undo/Redo")
	l.items[folder].collapsed=true
	await canvas_click(tree,canvas,edit.find_hit(h,arts[0]))
	assert(h.picking.roots==[arts[0]] and l.items[arts[0]].is_selected(0))
	assert(not l.items[folder].collapsed,"Canvas pick hidden by folded parent")
	assert(l.list.get_selected()==l.items[arts[0]])
	l.items[folder].collapsed=true
	l.refresh()
	assert(l.items[folder].collapsed)
	await canvas_click(tree,canvas,edit.find_hit(h,arts[2]),true)
	assert(h.picking.roots.size()==2 and l.items[arts[0]].is_selected(0) and l.items[arts[2]].is_selected(0))
	await canvas_click(tree,canvas,edit.find_hit(h,arts[0]),true)
	assert(h.picking.roots==[arts[2]] and not l.items[arts[0]].is_selected(0) and l.items[arts[2]].is_selected(0))
	print("PASS Layer tree: viewport click reveals folded drawing and Shift at press extends selection")
	# Rendered placement stays exact when moving to a transformed local folder.
	h.focus(figure)
	h.new_folder()
	var dest=h.chosen
	dest.transform=Transform2D(0.33,Vector2(1.3,0.8),0.12,Vector2(70,-40))
	var move=arts[1]
	assert(h.tree_tools.relocate_layers([move],folder))
	assert(move.get_parent()==folder)
	var old=move.global_transform
	var reference=arts[4]
	reference.slide_guide=move
	h.picking.select_nodes([move])
	l.refresh()
	var drop={"atelier_layers":[move],"scene":root}
	l.list.drop_mode_flags=Tree.DROP_MODE_ON_ITEM|Tree.DROP_MODE_INBETWEEN
	l.items[dest].collapsed=true
	l.list.scroll_to_item(l.items[dest])
	for i in 5:await tree.process_frame
	var area=l.list.get_item_area_rect(l.items[dest],0)
	var point=area.get_center()
	assert(l.list.get_drop_section_at_position(point)==0,str(area)+" section="+str(l.list.get_drop_section_at_position(point)))
	assert(l.can_drop_layer(point,drop))
	l.drop_layer(point,drop)
	l.refresh()
	assert(move.get_parent()==dest and move.global_transform.is_equal_approx(old) and reference.slide_guide==move,str(l.status.text))
	assert(l.order==snapshot and l.items[move].is_selected(0) and not l.items[dest].collapsed)
	assert(NativeHistory.native(h.edit_screen))
	assert(move.get_parent()==folder and move.global_transform.is_equal_approx(old) and reference.slide_guide==move)
	assert(NativeHistory.native(h.edit_screen,true))
	assert(move.get_parent()==dest and move.global_transform.is_equal_approx(old) and reference.slide_guide==move)
	print("PASS Layer tree: real Tree drop into transformed folder preserves world coordinates and a direct Node reference, Undo/Redo")
	h.picking.select_nodes([move])
	l.refresh()
	if l.projected_root==figure:
		await Buttons.click_button(tree,l.edit_figure)
		await Buttons.select_item(tree,l.edit_figure.get_popup(),l.edit_figure.get_popup().get_item_index(2))
		await Buttons.frames(tree,6)
		assert(l.show_roots and l.projected_root==null)
	l.list.scroll_to_item(l.items[figure])
	await tree.process_frame
	var root_area=l.list.get_item_area_rect(l.items[figure],0)
	for y in [root_area.position.y+1,root_area.get_center().y,root_area.end.y-2]:
		var root_pos=Vector2(root_area.get_center().x,y)
		assert(l.can_drop_layer(root_pos,drop) and l.drop_plan(root_pos,drop).destination==figure)
	l.drop_layer(root_area.get_center(),drop)
	l.refresh()
	assert(move.get_parent()==figure and l.order==snapshot and move.global_transform.is_equal_approx(old) and reference.slide_guide==move)
	assert(NativeHistory.native(h.edit_screen) and move.get_parent()==dest)
	h.picking.select_nodes([move])
	l.refresh()
	l.edit_more.get_popup().id_pressed.emit(l.MOVE_PARENT)
	l.refresh()
	assert(move.get_parent()==figure and l.order==snapshot and move.global_transform.is_equal_approx(old) and reference.slide_guide==move)
	assert(NativeHistory.native(h.edit_screen) and move.get_parent()==dest)
	print("PASS nested layer to Figure via Tree and parent command, order, transform, reference, Undo")
	# MAN-06: entire ordinary folders are layer branches too. Within one
	# Figure a central row drop must preserve all children and world transforms.
	h.picking.select_nodes([folder])
	l.refresh()
	l.list.scroll_to_item(l.items[dest])
	for i in 5:await tree.process_frame
	var folder_drop={"atelier_layers":[folder],"scene":root}
	var folder_point=l.list.get_item_area_rect(l.items[dest],0).get_center()
	var folder_world=folder.global_transform
	var child_world=arts[0].global_transform
	assert(l.can_drop_layer(folder_point,folder_drop) and l.drop_plan(folder_point,folder_drop).destination==dest,l.status.text)
	l.drop_layer(folder_point,folder_drop)
	l.refresh()
	assert(folder.get_parent()==dest and arts[0].get_parent()==folder and arts[2].get_parent()==folder)
	assert(folder.global_transform.is_equal_approx(folder_world) and arts[0].global_transform.is_equal_approx(child_world) and l.order==snapshot)
	assert(NativeHistory.native(h.edit_screen) and folder.get_parent()==figure and l.order==snapshot)
	print("PASS MAN-06 ordinary group nests inside same-Figure folder using a center row drop, preserves world and Undo")
	h.picking.select_nodes([folder])
	await key_group(tree,l.list,true)
	l.refresh()
	assert(not folder.is_inside_tree() and arts[0].get_parent()==figure and arts[2].get_parent()==figure and l.order==snapshot)
	assert(NativeHistory.native(h.edit_screen))
	assert(folder.is_inside_tree() and arts[0].get_parent()==folder and arts[2].get_parent()==folder)
	assert(NativeHistory.native(h.edit_screen,true))
	l.refresh()
	assert(not folder.is_inside_tree() and l.order==snapshot)
	print("PASS Layer tree: Tree Ctrl+Shift+G ungroup is reversible, no flattening or lost outlines")
	# Explicit path-bound animation and action retarget, then save/reopen.
	var Motion=preload("res://addons/atelier/runtime/motion/controller.gd")
	var motor=Motion.new()
	motor.name="AtelierMotion"
	figure.add_child(motor)
	motor.owner=root
	var art=arts[5]
	var old_path=str(figure.get_path_to(art))
	var channel={"kind":"alpha","path":old_path,"label":"Tint","keys":{0.0:100.0,1.0:50.0}}
	var old_link=Motion.Actions.channel_id(channel)
	motor.clips={"Test":{"duration":1.0,"tracks":{},"channels":[channel],"actions":{"Tint":{"links":[old_link],"lo":0.0,"hi":1.0,"start":0.0,"end":1.0}}}}
	var mixer=AnimationPlayer.new()
	mixer.name="NativeAnim"
	figure.add_child(mixer)
	mixer.owner=root
	var animation=Animation.new()
	animation.length=1.0
	var track=animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track,NodePath(old_path+":modulate"))
	animation.track_insert_key(track,0.0,Color.WHITE)
	var lib=AnimationLibrary.new()
	lib.add_animation("Tint",animation)
	mixer.add_animation_library("",lib)
	h.picking.select_nodes([art])
	# Identity-local folder, so even local-coordinate keys can retain semantics.
	h.focus(figure)
	h.new_folder()
	var plain=h.chosen
	h.picking.select_nodes([art])
	assert(h.tree_tools.relocate_layers([art],plain),str(l.status.text))
	var new_path=str(figure.get_path_to(art))
	assert(new_path!=old_path and motor.clips.Test.channels[0].path==new_path)
	assert(motor.clips.Test.actions.Tint.links==["node:"+new_path+":alpha"])
	assert(animation.track_get_path(track)==NodePath(new_path+":modulate"))
	assert(NativeHistory.native(h.edit_screen))
	assert(motor.clips.Test.channels[0].path==old_path and animation.track_get_path(track)==NodePath(old_path+":modulate"))
	assert(NativeHistory.native(h.edit_screen,true))
	assert(motor.clips.Test.channels[0].path==new_path and animation.track_get_path(track)==NodePath(new_path+":modulate"))
	print("PASS Layer tree: persistent motion channel, action link and native Animation path retarget together with Undo/Redo")
	var additional=AnimationPlayer.new()
	additional.name="OtherAnimation"
	figure.add_child(additional)
	additional.owner=root
	additional.add_animation_library("",lib)
	assert(not h.tree_tools.relocate_layers([art],figure) and art.get_parent()==plain)
	assert(animation.track_get_path(track)==NodePath(new_path+":modulate"))
	figure.remove_child(additional)
	additional.free()
	print("PASS Layer tree: reject path rewrite of an animation shared by two mixers")
	animation.track_set_path(track,NodePath(str(art.get_path())+":modulate"))
	assert(not h.tree_tools.relocate_layers([art],figure) and art.get_parent()==plain)
	animation.track_set_path(track,NodePath(new_path+":modulate"))
	print("PASS Layer tree: reject absolute animated path rather than writing editor-specific scene path")
	# A folder with a reference cannot be destructively ungrouped.
	motor.clips.Test.channels.append({"kind":"visible","path":str(figure.get_path_to(plain)),"label":"Folder","keys":{0.0:true}})
	h.picking.select_nodes([plain])
	assert(not l.group_selection(true) and plain.is_inside_tree() and art.get_parent()==plain)
	motor.clips.Test.channels.pop_back()
	print("PASS Layer tree: ungroup refuses a referenced group with no mutation")
	h.picking.select_nodes([move])
	h.edit_screen.modes.nodes.pressed.emit()
	h.pen.width.value=7.5
	h.pen.apply_style.pressed.emit()
	assert(is_equal_approx(move.document.shapes[0].width,7.5))
	assert(move.document.shapes[0].fill.a>0)
	h.pen.fill_switch.button_pressed=false
	assert(move.document.shapes[0].fill.a==0)
	h.edit_screen.modes.pick.pressed.emit()
	l.refresh()
	l.opacity.number.value=63
	assert(is_equal_approx(move.modulate.a,0.63))
	var protected_art=arts[3]
	for id in [1,0]:
		l.refresh()
		l.list.button_clicked.emit(l.items[protected_art],1,id,MOUSE_BUTTON_LEFT)
		assert(not h.picking.allowed(protected_art))
	assert(not protected_art.visible and protected_art.get_meta("_edit_lock_",false))
	var moved_path=root.get_path_to(move)
	var protected_path=root.get_path_to(protected_art)
	var moved_ids=move.document.shapes[0].point_ids.duplicate()
	var saved="res://tests/proof/LayerWorkflowSaved.tscn"
	var storage=PackedScene.new()
	assert(storage.pack(root)==OK and ResourceSaver.save(storage,saved)==OK)
	assert(FileAccess.file_exists(saved))
	var packed=load(saved)
	var instance=packed.instantiate()
	var output=instance.get_node(str(figure.name))
	var restored=output.get_node(new_path)
	assert(restored.document.shapes[0].point_ids==art.document.shapes[0].point_ids)
	assert(output.get_node("AtelierMotion").clips.Test.channels[0].path==new_path)
	assert(output.get_node("NativeAnim").get_animation("Tint").track_get_path(track)==NodePath(new_path+":modulate"))
	instance.free()
	print("PASS Layer tree: save and new PackedScene instance retain artwork IDs and remapped motion/native animation paths")
	# True draw-order group: artists retain editable separate contours even
	# when the folder is temporarily one stacking block.
	h.picking.select_nodes([arts[0],arts[4]])
	assert(l.group_selection(),str(l.status.text))
	l.refresh()
	var draw_group=h.chosen
	var original_order=l.order.duplicate()
	var original_z={}
	for a in original_order:original_z[a]=a.z_index
	original_z[draw_group]=draw_group.z_index
	assert(l.toggle_draw_order_group(),str(l.status.text))
	l.refresh()
	var block=l.descendants(draw_group)
	assert(l.order.find(block[-1])-l.order.find(block[0])+1==block.size())
	assert(draw_group.has_meta(l.DrawOrderGroup.KEY) and l.items[draw_group].collapsed)
	assert(arts[0].document==before[arts[0]][0] and arts[4].document==before[arts[4]][0])
	l.items[draw_group].collapsed=false
	h.picking.select_nodes([arts[0]])
	l.refresh()
	assert(l.items[arts[0]].is_selected(0))
	print("PASS Draw-order group: folder becomes a contiguous stacking block, expands to independently editable drawings")
	h.picking.select_nodes([draw_group])
	l.refresh()
	assert(l.toggle_draw_order_group(),str(l.status.text))
	l.refresh()
	assert(l.order==original_order and not draw_group.has_meta(l.DrawOrderGroup.KEY))
	for a in original_z:assert(a.z_index==original_z[a])
	assert(NativeHistory.native(h.edit_screen))
	assert(draw_group.has_meta(l.DrawOrderGroup.KEY))
	assert(NativeHistory.native(h.edit_screen,true))
	assert(not draw_group.has_meta(l.DrawOrderGroup.KEY))
	print("PASS Draw-order group: restore original global stacking and all original Z values; native toggle Undo/Redo")
	EditorInterface.open_scene_from_path(saved)
	for i in 30:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path==saved and reopened!=root)
	var part=reopened.get_node(moved_path)
	var hidden=reopened.get_node(protected_path)
	assert(not hidden.visible and hidden.get_meta("_edit_lock_",false))
	# Node2D saves decomposed local transforms. Compare the reconstructed
	# drawing in world units, including near-zero translations.
	for probe in [Vector2.ZERO,Vector2(100,0),Vector2(0,100)]:
		assert((part.global_transform*probe).distance_to(old*probe)<0.001,str(part.global_transform," vs ",old))
	assert(is_equal_approx(part.modulate.a,0.63))
	var shape=part.document.shapes[0]
	assert(shape.point_ids==moved_ids and shape.fill.a==0 and is_equal_approx(shape.width,7.5))
	assert(l.items.has(part) and l.items.has(hidden))
	print("PASS Layer tree: editor reopens moved outline, style, opacity, visibility and lock")
