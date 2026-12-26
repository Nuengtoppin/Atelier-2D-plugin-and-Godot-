@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const I=preload("edit09_check.gd")
static func drag(h,a,b):
	var c=h.edit_screen.canvas
	var xf=h.rig.canvas()
	I.mouse(c,xf*a,MOUSE_BUTTON_LEFT,true)
	I.motion(c,xf*b,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,xf*b,MOUSE_BUTTON_LEFT,false)
static func click(h,p):I.click(h.edit_screen.canvas,h.rig.canvas()*p)
static func key(c,k):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=k
	c._gui_input(e)
static func middle(r,b):return (r.root.global_transform.affine_inverse()*b.global_transform)*Vector2(b.get_length()*0.55,0)
static func bone(w,r,b):
	var i=r.numeric_bones.find(b)
	assert(i>=0)
	w.rig_bones.select(i)
	w.rig_bones.item_selected.emit(i)
static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and scene.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	var r=h.rig
	assert(w.active)
	var lib=h.workspace.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	var index=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":index=i
	assert(index>=0)
	lib.list.select(index)
	lib.insert.pressed.emit()
	for i in 10:await tree.process_frame
	var unit=h.chosen
	var fig=r.root
	assert(is_instance_valid(fig) and unit.is_inside_tree() and r.bones().is_empty())
	var silk=unit.get_node("Tie/Blade/Silk")
	var transformed=Transform2D(0.12,Vector2(1.09,0.93),0.0,Vector2(27,18))
	h.change(fig,"transform",fig.transform,transformed,"Edit10 rotated Figure fixture")
	c.fit()
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var v=undo.get_version()
	w.modes.chain.pressed.emit()
	assert(w.mode=="chain" and r.mode.selected==r.CHAIN and r.root==fig and r.canvas().is_equal_approx(c.camera()*fig.global_transform))
	var p0=Vector2(230,70)
	var p1=Vector2(230,145)
	var p2=Vector2(220,245)
	drag(h,p0,p1)
	assert(r.bones().size()==1)
	click(h,p2)
	assert(r.bones().size()==2)
	key(c,KEY_ENTER)
	assert(r.anchor==null and r.chain==null and r.bones().size()==2)
	var b1=r.bones()[0]
	var b2=r.bones()[1]
	assert(b2.get_parent()==b1 and r.end(b1).distance_to(p1)<0.001 and r.end(b2).distance_to(p2)<0.001 and undo.get_version()!=v)
	assert(b1.transform.is_equal_approx(b1.rest) and b2.transform.is_equal_approx(b2.rest))
	print("PASS Edit10: real Library SVG insert and two native bones created on transformed Figure through Edit chain")
	w.modes.pick.pressed.emit()
	I.select_and_compare(h,c,silk)
	w.modes.bind.pressed.emit()
	assert(w.mode=="bind" and r.targets[r.layer.selected]==silk)
	var bind_base=silk.transform
	click(h,middle(r,b2))
	assert(silk.driver==b2 and silk.transform.is_equal_approx(bind_base))
	w.rig_unlink.pressed.emit()
	assert(silk.driver==null)
	NativeHistory.run(w)
	assert(silk.driver==b2)
	NativeHistory.run(w,true)
	assert(silk.driver==null)
	NativeHistory.run(w)
	assert(silk.driver==b2)
	print("PASS Edit10: select Art, direct bone bind and unlink, same history Undo/Redo")
	var old_tip=r.end(b2)
	var old_rest=b2.rest
	var old_length=b2.get_length()
	var old_art=silk.transform
	var target=old_tip+Vector2(11,-8)
	w.modes.joint.pressed.emit()
	assert(w.mode=="joint" and h.chosen==silk)
	drag(h,old_tip,target)
	assert(r.end(b2).distance_to(target)<0.001 and not b2.rest.is_equal_approx(old_rest) and absf(b2.get_length()-old_length)>0.1 and silk.transform.is_equal_approx(old_art))
	var new_rest=b2.rest
	var new_length=b2.get_length()
	var new_tip=r.end(b2)
	EditorInterface.set_main_screen_editor("2D")
	for i in 8:await tree.process_frame
	assert(not w.active and NativeHistory.native(w))
	h.history_changed()
	assert(b2.rest.is_equal_approx(old_rest) and is_equal_approx(b2.get_length(),old_length) and r.end(b2).distance_to(old_tip)<0.001)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	NativeHistory.run(w,true)
	assert(b2.rest.is_equal_approx(new_rest) and is_equal_approx(b2.get_length(),new_length) and r.end(b2).distance_to(new_tip)<0.001 and silk.transform.is_equal_approx(old_art))
	print("PASS Edit10: last bone tip rest/length edit preserves drawing; native Undo then Edit Redo")
	w.modes.joint.pressed.emit()
	bone(w,r,b2)
	var numeric_tip=r.end(b2)
	w.rig_x.value=numeric_tip.x+6
	w.rig_y.value=numeric_tip.y+4
	w.rig_numeric.pressed.emit()
	assert(r.end(b2).distance_to(numeric_tip+Vector2(6,4))<0.2)
	NativeHistory.run(w)
	assert(b2.rest.is_equal_approx(new_rest))
	print("PASS Edit10: numeric dropdown and final tip coordinates use same rest command")
	w.modes.pose.pressed.emit()
	assert(w.mode=="pose" and h.chosen==silk)
	var rest=b2.rest
	var length=b2.get_length()
	var old_angle=b2.rotation
	var art_base=silk.transform
	var doc=silk.document
	var params=silk.parameters.duplicate(true)
	var ids=silk.document.shapes[0].point_ids.duplicate()
	v=undo.get_version()
	click(h,middle(r,b2))
	assert(not r.has_preview() and undo.get_version()==v and is_equal_approx(b2.rotation,old_angle))
	var a=middle(r,b2)
	var parent=b2.get_parent()
	var local=parent.to_local(fig.to_global(a))
	var dest=fig.to_local(parent.to_global(b2.position+(local-b2.position).rotated(deg_to_rad(23))))
	drag(h,a,dest)
	assert(r.has_preview() and absf(rad_to_deg(angle_difference(old_angle,b2.rotation))-23)<0.1)
	assert(b2.rest.is_equal_approx(rest) and is_equal_approx(b2.get_length(),length) and not silk.transform.is_equal_approx(art_base))
	assert(silk.document==doc and silk.parameters==params and silk.document.shapes[0].point_ids==ids and undo.get_version()==v)
	w.rig_reset.pressed.emit()
	assert(not r.has_preview() and is_equal_approx(b2.rotation,old_angle) and silk.transform==art_base and undo.get_version()==v)
	print("PASS Edit10: actual FK drag changes angle only, bound Art moves; Reset exact with no Undo or key changes")
	bone(w,r,b2)
	var want=rad_to_deg(angle_difference(rest.get_rotation(),old_angle))+32.0
	w.rig_angle.value=want
	w.rig_numeric.pressed.emit()
	assert(r.has_preview() and absf(rad_to_deg(angle_difference(rest.get_rotation(),b2.rotation))-want)<0.11 and undo.get_version()==v)
	var committed_angle=b2.rotation
	var committed_art=silk.transform
	w.rig_apply.pressed.emit()
	assert(not r.has_preview() and undo.get_version()!=v and b2.rest.is_equal_approx(rest) and silk.parameters==params)
	EditorInterface.set_main_screen_editor("2D")
	for i in 8:await tree.process_frame
	assert(not w.active and NativeHistory.native(w))
	h.history_changed()
	assert(is_equal_approx(b2.rotation,old_angle) and silk.transform.is_equal_approx(art_base))
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	NativeHistory.run(w,true)
	assert(is_equal_approx(b2.rotation,committed_angle) and silk.transform.is_equal_approx(committed_art) and silk.document==doc and silk.parameters==params and b2.rest.is_equal_approx(rest))
	print("PASS Edit10: numeric FK preview and Apply one action; Native Undo, Edit Redo preserve rest and keys")
	w.modes.pose.pressed.emit()
	bone(w,r,b2)
	w.rig_angle.value=want+18
	w.rig_numeric.pressed.emit()
	assert(r.has_preview())
	v=undo.get_version()
	EditorInterface.set_main_screen_editor("2D")
	for i in 8:await tree.process_frame
	assert(not r.has_preview() and is_equal_approx(b2.rotation,committed_angle) and silk.transform==committed_art and undo.get_version()==v)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 8:await tree.process_frame
	w.modes.pose.pressed.emit()
	bone(w,r,b2)
	w.rig_angle.value=want-15
	w.rig_numeric.pressed.emit()
	assert(r.has_preview())
	var path="res://tests/proof/Edit10Rig_%d_%d.tscn"%[int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	EditorInterface.save_scene_as(path,false)
	for i in 10:await tree.process_frame
	assert(FileAccess.file_exists(path) and not r.has_preview() and is_equal_approx(b2.rotation,committed_angle))
	EditorInterface.reload_scene_from_path(path)
	for i in 25:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path==path)
	var refig=reopened.get_node("Figure")
	var re_b2=refig.get_node("Skeleton2D/Bone_1/Bone_2")
	var re_silk=refig.get_node("tie/Tie/Blade/Silk")
	assert(re_silk.driver==re_b2 and re_b2.rest.is_equal_approx(rest) and is_equal_approx(re_b2.rotation,committed_angle) and re_silk.document.shapes[0].point_ids==ids)
	print("PASS Edit10: screen switch and real Save Scene As reset un-applied FK; reload retains committed rig and binding")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 12:await tree.process_frame
	h.focus(re_silk)
	w.refresh()
	re_silk.set_meta("_edit_lock_",true)
	h.sync()
	assert(w.modes.pose.disabled and w.modes.joint.disabled)
	re_silk.remove_meta("_edit_lock_")
	refig.visible=false
	h.sync()
	assert(w.modes.chain.disabled and w.modes.bind.disabled)
	refig.visible=true
	h.sync()
	w.modes.pose.pressed.emit()
	assert(w.mode=="pose")
	bone(w,r,re_b2)
	w.rig_angle.value=want+10
	w.rig_numeric.pressed.emit()
	assert(r.has_preview())
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 25:await tree.process_frame
	assert(not r.has_preview() and c.scene==EditorInterface.get_edited_scene_root() and c.scene.scene_file_path=="res://examples/Studies/Keys.tscn")
	print("PASS Edit10: hidden and locked Figure block authoring; scene switch discards temporary FK context")
	tree.quit(0)
