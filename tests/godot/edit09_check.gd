@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

static func mouse(canvas,p,button,pressed,shift=false,ctrl=false,alt=false):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=button
	e.pressed=pressed
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.alt_pressed=alt
	e.button_mask=(1 << (button-1)) if pressed else 0
	canvas._gui_input(e)

static func motion(canvas,p,mask):
	var e=InputEventMouseMotion.new()
	e.position=p
	e.button_mask=mask
	canvas._gui_input(e)

static func click(canvas,p,shift=false):
	mouse(canvas,p,MOUSE_BUTTON_LEFT,true,shift)
	mouse(canvas,p,MOUSE_BUTTON_LEFT,false,shift)

static func find_hit(host,art):
	for path in host.picking.geometry(art):
		if not path[1]:continue
		var tri=Geometry2D.triangulate_polygon(path[0])
		for j in range(0,tri.size(),3):
			var q=(path[0][tri[j]]+path[0][tri[j+1]]+path[0][tri[j+2]])/3.0
			var hit=host.picking.detail(q)
			if not hit.is_empty() and hit[0]==art:return q
	return Vector2.INF

static func select_and_compare(host,canvas,art):
	var hit=find_hit(host,art)
	assert(hit!=Vector2.INF and Rect2(Vector2.ZERO,canvas.size).has_point(hit))
	click(canvas,hit)
	assert(host.chosen==art and EditorInterface.get_selection().get_selected_nodes()==[art])

static func check(host):
	var tree=host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var original=root.get_node("Figure/sleeve/Sleeve/Cloth/Motif")
	var copy=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var w=host.edit_screen
	var doc=copy.document
	var figure=copy.figure
	var expected=copy.document.shapes[0].point_ids.duplicate()
	var original_shape=original.document.shapes[0]
	var original_pos=original_shape.curve.get_point_position(0)
	var undo=host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	# Work on the actual copied Figure under a nonuniform rotated parent;
	# use the canonical undoable scene property change, not a viewport proxy.
	var transformed=Transform2D(0.13,Vector2(1.07,0.94),0.0,figure.position)
	host.change(figure,"transform",figure.transform,transformed,"Edit09 transformed parent fixture")
	assert(figure.transform.is_equal_approx(transformed))
	var version=undo.get_version()
	EditorInterface.set_main_screen_editor("Edit")
	for i in 20:await tree.process_frame
	assert(w.active and w.is_visible_in_tree() and w.canvas.scene==root and EditorInterface.get_edited_scene_root()==root)
	var c=w.canvas
	w.canvas.fit()
	for i in 10:await tree.process_frame
	assert(c.draw_pass>0 and c.rendered_ids.has(copy.get_instance_id()) and c.rendered_ids.has(original.get_instance_id()))
	assert(copy.document==doc and copy.figure==figure and undo.get_version()==version)
	assert(host.canvas_for(copy).is_equal_approx(c.camera()*copy.global_transform))
	var g=host.picking.geometry(copy)
	var v=host.picking.visible_geometry(copy)
	assert(not g.is_empty() and not v.is_empty())
	# render_to recorded the same geometry used by the existing hit test.
	assert(g[0][0]==v[0][0])
	print("PASS Edit09: actual EditorPlugin main screen, same scene/Art/document/IDs and canonical renderer geometry")

	var center=c.size*0.5
	var world=c.camera().affine_inverse()*center
	mouse(c,center,MOUSE_BUTTON_WHEEL_UP,true)
	assert((c.camera()*world).is_equal_approx(center))
	var before_pan=c.offset
	mouse(c,center,MOUSE_BUTTON_MIDDLE,true)
	motion(c,center+Vector2(12,9),MOUSE_BUTTON_MASK_MIDDLE)
	mouse(c,center+Vector2(12,9),MOUSE_BUTTON_MIDDLE,false)
	assert(c.offset.is_equal_approx(before_pan+Vector2(12,9)) and undo.get_version()==version)
	c.fit()
	w.modes.pick.pressed.emit()
	select_and_compare(host,c,copy)
	assert(host.rig.root==figure and copy.document==doc and undo.get_version()==version)
	print("PASS Edit09: wheel zoom and middle pan affect only the separate view; actual canvas selection establishes copied Figure")
	# Reuse the actual overlap menu (its Window lives under the native plugin
	# controls). Unsupported canvas operations must be disabled in Edit.
	var overlap_point=find_hit(host,copy)
	var rows=host.picking.overlap_candidates(overlap_point)
	assert(rows.size()>1 and rows[0].node==copy)
	mouse(c,overlap_point,MOUSE_BUTTON_RIGHT,true)
	var layers=host.workspace.layers
	assert(layers.context.visible and host.picking.overlap_menu.item_count==rows.size())
	var warp_index=layers.context.get_item_index(1000+layers.commands.find("warp"))
	assert(warp_index>=0 and not layers.context.is_item_disabled(warp_index))
	var keys_menu=layers.context_groups["ArtistKeys"]
	var key_index=keys_menu.get_item_index(1000+layers.commands.find("keys"))
	assert(key_index>=0 and not keys_menu.is_item_disabled(key_index))
	assert(w.supports("motors") and w.supports("clips") and w.supports("xy"))
	host.picking.overlap_menu.id_pressed.emit(1)
	layers.context.hide()
	assert(host.chosen==rows[1].node and undo.get_version()==version)
	select_and_compare(host,c,copy)
	print("PASS Edit09: shared RMB overlap chooser picks lower artwork without a write; Warp available after stage 12; key editing available after stage 15; motors/clips/XY available after stage 16")

	copy.visible=false
	c.queue_redraw()
	for i in 5:await tree.process_frame
	assert(not c.rendered_ids.has(copy.get_instance_id()) and not host.picking.artwork().has(copy))
	copy.visible=true
	copy.set_meta("_edit_lock_",true)
	c.queue_redraw()
	for i in 5:await tree.process_frame
	assert(c.rendered_ids.has(copy.get_instance_id()) and not host.picking.artwork().has(copy))
	copy.remove_meta("_edit_lock_")
	host.sync()
	var points_a=find_hit(host,original)
	var points_b=find_hit(host,copy)
	assert(points_a!=Vector2.INF and points_b!=Vector2.INF)
	w.modes.marquee.pressed.emit()
	var lo=points_a.min(points_b)-Vector2(30,30)
	var hi=points_a.max(points_b)+Vector2(30,30)
	mouse(c,lo,MOUSE_BUTTON_LEFT,true)
	motion(c,hi,MOUSE_BUTTON_MASK_LEFT)
	mouse(c,hi,MOUSE_BUTTON_LEFT,false)
	assert(host.picking.roots.has(original) and host.picking.roots.has(copy) and host.picking.mode=="marquee")
	w.modes.lasso.pressed.emit()
	var polygon=[lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y),lo]
	mouse(c,polygon[0],MOUSE_BUTTON_LEFT,true)
	for q in polygon.slice(1):motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	mouse(c,lo,MOUSE_BUTTON_LEFT,false)
	assert(host.picking.roots.has(original) and host.picking.roots.has(copy) and host.picking.mode=="lasso")
	var selected=host.picking.roots.duplicate()
	mouse(c,lo,MOUSE_BUTTON_LEFT,true)
	motion(c,hi,MOUSE_BUTTON_MASK_LEFT)
	var escape=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.pressed=true
	c._gui_input(escape)
	assert(host.picking.trace.is_empty() and host.picking.roots==selected)
	mouse(c,hi,MOUSE_BUTTON_LEFT,false)
	mouse(c,lo,MOUSE_BUTTON_LEFT,true)
	motion(c,hi,MOUSE_BUTTON_MASK_LEFT)
	motion(c,hi,0)
	assert(host.picking.trace.is_empty() and host.picking.roots==selected)
	assert(undo.get_version()==version)
	print("PASS Edit09: hidden Art is not drawn or picked; locked Art remains drawn but excluded from hit test; original rectangle and lasso select both Figures without edits")

	w.modes.pick.pressed.emit()
	select_and_compare(host,c,copy)
	# Pick already supports the shared Frame drag. Prove the new view adapter
	# uses parent-local coordinates and scene history (not a visual-only offset).
	var move_from=find_hit(host,copy)
	assert(host.frame.hit(host.frame.layout(copy),move_from)==host.frame.MOVE)
	var old_transform=copy.transform
	var delta=Vector2(12,-7)
	var expected_origin=old_transform.origin+host.canvas_for(copy.get_parent()).affine_inverse().basis_xform(delta)
	mouse(c,move_from,MOUSE_BUTTON_LEFT,true)
	motion(c,move_from+delta,MOUSE_BUTTON_MASK_LEFT)
	mouse(c,move_from+delta,MOUSE_BUTTON_LEFT,false)
	assert(copy.transform.origin.is_equal_approx(expected_origin))
	NativeHistory.run(w)
	assert(copy.transform.is_equal_approx(old_transform) and copy.document.shapes[0].point_ids==expected)
	version=undo.get_version()
	print("PASS Edit09: Pick frame drag uses the same canonical transform action and rotated parent-local inverse, Undo restores")
	w.modes.nodes.pressed.emit()
	assert(host.nodes.toggle.button_pressed and host.nodes.art==copy and w.mode=="nodes" and host.nodes.active==0)
	var s=copy.document.shapes[0]
	var old=s.curve.get_point_position(0)
	var mat=host.nodes.matrix()
	var start=mat*old
	var desired=old+Vector2(5,-3)
	var dest=mat*desired
	host.snap.magnet.button_pressed=false
	mouse(c,start,MOUSE_BUTTON_LEFT,true)
	assert(host.nodes.drag!=null)
	motion(c,dest,MOUSE_BUTTON_MASK_LEFT)
	mouse(c,dest,MOUSE_BUTTON_LEFT,false)
	assert(copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(desired))
	assert(copy.document.shapes[0].point_ids==expected and original.document.shapes[0].curve.get_point_position(0)==original_pos)
	assert(undo.get_version()!=version)
	var new_doc=copy.document
	NativeHistory.run(w)
	assert(copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(old))
	NativeHistory.run(w,true)
	assert(copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(desired))
	print("PASS Edit09: existing node gesture changes only copy, preserves IDs, uses real scene Undo/Redo")
	var before_fill=copy.document.shapes[0].fill
	assert(before_fill.a>0 and not w.fill_button.disabled)
	w.fill_button.pressed.emit()
	assert(copy.document.shapes[0].fill.a==0)
	NativeHistory.run(w)
	assert(copy.document.shapes[0].fill==before_fill and copy.document.shapes[0].point_ids==expected)
	new_doc=copy.document
	print("PASS Edit09: fill toggle routes to existing topology commit and native history, without changing node IDs")

	# An uncommitted drag must not survive switching to native 2D.
	mat=host.nodes.matrix()
	start=mat*desired
	mouse(c,start,MOUSE_BUTTON_LEFT,true)
	motion(c,start+Vector2(20,0),MOUSE_BUTTON_MASK_LEFT)
	assert(host.nodes.drag!=null and copy.document!=new_doc)
	EditorInterface.set_main_screen_editor("2D")
	for i in 8:await tree.process_frame
	assert(not w.active and host.nodes.drag==null and copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(desired))
	assert(host.canvas_for(copy).is_equal_approx(copy.get_viewport_transform()*copy.global_transform))
	assert(EditorInterface.get_edited_scene_root()==root and host.chosen==copy)
	print("PASS Edit09: switch to native 2D sees same committed document and cancels uncommitted drag")
	# The native screen observes exactly the same scene history, not a
	# second undo stack associated with the Edit Control.
	assert(NativeHistory.native(w))
	host.history_changed()
	host.sync()
	assert(not w.active and copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(old))
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	assert(w.active and w.canvas.scene==root and host.chosen==copy)
	NativeHistory.run(w,true)
	assert(copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(desired) and figure.transform.is_equal_approx(transformed))
	print("PASS Edit09: native scene Undo and Edit Redo share the same history under rotated nonuniform parent")
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	assert(not w.active)

	var save_path="res://tests/proof/Edit09Run_%d_%d.tscn"%[int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	EditorInterface.save_scene_as(save_path,false)
	assert(FileAccess.file_exists(save_path))
	for i in 8:await tree.process_frame
	EditorInterface.reload_scene_from_path(save_path)
	for i in 25:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path==save_path)
	var reopen_copy=reopened.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	assert(reopen_copy.document.shapes[0].point_ids==expected and reopen_copy.document.shapes[0].curve.get_point_position(0).is_equal_approx(desired) and reopen_copy.figure.transform.is_equal_approx(transformed))
	EditorInterface.set_main_screen_editor("Edit")
	for i in 12:await tree.process_frame
	assert(w.active and c.scene==reopened and c.rendered_ids.has(reopen_copy.get_instance_id()))
	EditorInterface.open_scene_from_path("res://Workshop.tscn")
	for i in 20:await tree.process_frame
	assert(c.scene==EditorInterface.get_edited_scene_root() and c.scene.scene_file_path=="res://Workshop.tscn" and c.rendered_ids.is_empty())
	print("PASS Edit09: editor Save Scene As / reload preserves exact authored coordinates and identities; scene switch clears old viewport")
	tree.quit(0)
