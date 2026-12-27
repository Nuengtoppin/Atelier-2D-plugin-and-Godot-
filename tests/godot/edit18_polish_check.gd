@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const UI=preload("effect_context_check.gd")
const Pick=preload("res://addons/atelier/editor/selection.gd")

static func alt(c,k):
	var e=InputEventKey.new()
	e.keycode=k
	e.alt_pressed=true
	e.pressed=true
	c._gui_input(e)

static func drag(c,p,q,kind):
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true,false,false,kind==4)
	assert(c.host.frame.drag.kind==kind)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,false)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var art=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var original=root.get_node("Figure/sleeve/Sleeve/Cloth/Motif")
	var doc=art.document
	var ids=art.document.shapes[0].point_ids.duplicate()
	var parent=art.get_parent()
	var before_original=original.transform
	h.change(art.figure,"transform",art.figure.transform,Transform2D(0.13,Vector2(1.07,0.94),0.0,art.figure.position),"transformed fixture")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	c.fit()
	I.select_and_compare(h,c,art)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var base=art.transform
	var v=undo.get_version()
	alt(c,KEY_G)
	assert(w.mode=="frame" and h.picking.mode=="frame" and h.chosen==art)
	assert(undo.get_version()==v and w.modes.frame.button_pressed)
	var f=h.frame
	var data=f.layout(art)
	var p=data.xf*(data.box.position+data.box.size*Vector2(0.25,0.4))
	assert(f.hit(data,p)==f.MOVE)
	var delta=Vector2(19,13)
	drag(c,p,p+delta,f.MOVE)
	assert(art.transform.origin.is_equal_approx(base.origin+f.parent_canvas(art).affine_inverse().basis_xform(delta)))
	assert(h.chosen==art and art.document==doc and art.get_parent()==parent and original.transform==before_original)
	NativeHistory.run(w)
	assert(art.transform.is_equal_approx(base) and undo.get_version()==v)
	NativeHistory.run(w,true)
	assert(not art.transform.is_equal_approx(base))
	NativeHistory.run(w)
	print("PASS Edit18: Alt+G explicit frame and actual translation under transformed parent; Undo/Redo")
	# Deliberate rotation/scale handles, same existing math.
	w.modes.frame.pressed.emit()
	data=f.layout(art)
	var center=f.pivot(art,data.box)
	var fixed=base*center
	var p_inv=f.parent_canvas(art).affine_inverse()
	p=data.pts[f.ROTATE]
	var q=f.parent_canvas(art)*(fixed+(p_inv*p-fixed).rotated(0.35))
	drag(c,p,q,f.ROTATE)
	assert(is_equal_approx(art.rotation,base.get_rotation()+0.35) and (art.transform*center).is_equal_approx(fixed))
	NativeHistory.run(w)
	assert(art.transform.is_equal_approx(base))
	data=f.layout(art)
	p=data.pts[4]
	q=data.xf*(center+(data.local[4]-center)*Vector2(1.2,0.85))
	drag(c,p,q,4)
	assert(art.scale.is_equal_approx(base.get_scale()*Vector2(1.2,0.85)))
	NativeHistory.run(w)
	assert(art.transform.is_equal_approx(base) and art.document.shapes[0].point_ids==ids)
	print("PASS Edit18: actual rotate and corner scale handles, fixed pivot and exact restoration")
	data=f.layout(art)
	p=data.pts[4]
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true)
	I.motion(c,p+Vector2(15,9),MOUSE_BUTTON_MASK_LEFT)
	assert(not art.transform.is_equal_approx(base))
	R.key(c,KEY_ESCAPE)
	assert(art.transform.is_equal_approx(base) and w.mode=="frame" and not w.gesture_active())
	R.key(c,KEY_ESCAPE)
	assert(w.mode=="pick")
	art.set_meta("_edit_lock_",true)
	h.sync()
	alt(c,KEY_G)
	assert(w.mode!="frame" and art.transform.is_equal_approx(base) and undo.get_version()==v)
	art.remove_meta("_edit_lock_")
	h.sync()
	I.select_and_compare(h,c,art)
	print("PASS Edit18: Escape cancels actual frame gesture; protected selection rejects shortcut")
	w.modes.nodes.pressed.emit()
	var magnet=h.snap.magnet.button_pressed
	alt(c,KEY_M)
	assert(h.snap.magnet.button_pressed!=magnet and w.snap_button.button_pressed==h.snap.magnet.button_pressed)
	alt(c,KEY_M)
	assert(h.snap.magnet.button_pressed==magnet and undo.get_version()==v)
	w.modes.pen.pressed.emit()
	alt(c,KEY_M)
	assert(h.snap.magnet.button_pressed!=magnet)
	alt(c,KEY_M)
	w.modes.pick.pressed.emit()
	alt(c,KEY_M)
	assert(h.snap.magnet.button_pressed==magnet and undo.get_version()==v)
	print("PASS Edit18: Alt+M changes shared snap state only in Nodes/Pen")
	assert(not w.document_button.disabled and not w.folder_button.disabled)
	w.document_button.pressed.emit()
	assert(h.tree_tools.panel.is_visible_in_tree())
	UI.press(h.tree_tools.panel,LocaleText.t("Проверить связи"))
	assert(h.tree_tools.report.visible and not h.tree_tools.report.text.is_empty() and undo.get_version()==v)
	w.modes.pick.pressed.emit()
	var bones=h.rig.bones()
	assert(not bones.is_empty())
	var native_gizmo=bones[0].get("editor_settings/show_bone_gizmo")
	w.bones_button.set_pressed_no_signal(true)
	w.bones_button.pressed.emit()
	await tree.process_frame
	assert(w.bones_visible and h.rig.mode.selected==h.rig.OFF and native_gizmo==bones[0].get("editor_settings/show_bone_gizmo") and undo.get_version()==v)
	w.bones_button.set_pressed_no_signal(false)
	w.bones_button.pressed.emit()
	assert(not w.bones_visible)
	print("PASS Edit18: existing document validation route and passive bone toggle introduce no resource or native gizmo writes")
	# Mesh weights on existing copied sleeve: use the actual shared quick row.
	w.modes.weights.pressed.emit()
	var wt=h.weights
	assert(w.mode=="weights" and wt.available() and not wt.paint.disabled)
	wt.paint.button_pressed=true
	w.refresh()
	var quick=h.brush_quick
	assert(quick.bar.get_parent()==w.brush_slot and quick.bar.is_visible_in_tree() and quick.radius_source==wt.radius and quick.power_source==wt.power)
	quick.radius.value=wt.radius.value+3
	assert(quick.radius.value==wt.radius.value)
	wt.power.value=37
	assert(quick.power.value==37)
	w.modes.pick.pressed.emit()
	assert(not quick.bar.visible and undo.get_version()==v)
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	assert(quick.bar.get_parent()!=w.brush_slot and quick.bar.is_inside_tree())
	print("PASS Edit18: exact shared weight brush radius/strength in Edit, unlinked when leaving tool, returned to native 2D")
	var pick=Pick.new()
	var paths=pick.geometry(art)
	assert(not paths.is_empty() and paths==pick.visible_geometry(art))
	assert(pick.art_canvas(art).is_equal_approx(art.get_global_transform_with_canvas()))
	pick.multi.proxy.free()
	assert(art.document==doc and art.transform.is_equal_approx(base) and original.transform==before_original)
	print("PASS Edit18: standalone picker returns nonempty exact geometry without host")
	tree.quit()
