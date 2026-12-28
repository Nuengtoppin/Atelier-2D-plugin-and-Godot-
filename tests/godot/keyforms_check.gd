@tool
extends RefCounted

const UI=preload("edit09_check.gd")
const Keys=preload("edit15_keys_check.gd")
const Events = preload("window_gesture_check.gd")
const Wait=preload("xy_pin_check.gd")
const UIKey=preload("effect_context_check.gd")
const Locale=preload("res://addons/atelier/editor/localization.gd")

static func mode(g,i):
	g.tools.tool.select(i)
	g.tools.tool.item_selected.emit(i)

static func create(h,arts,label,whole=false):
	h.picking.select_nodes(arts)
	var desk=h.workspace.desk
	desk.refresh_shared()
	assert(not desk.create_control.disabled)
	desk.create_control.pressed.emit()
	var g=h.group_keys
	g.title.text=label
	for i in 3:g.range_fields[i].value=[0,0,1][i]
	g.begin_button.pressed.emit()
	assert(g.active and g.members.size()==arts.size(),g.notice)
	assert(g.first_key.visible and g.coordinate==0)
	if whole:
		g.scope.select(1)
		g.scope.item_selected.emit(1)
	g.first_key.pressed.emit()
	assert(g.marks()==[0,1000] and g.bone.value==1)
	return g.bone

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await Wait.frames(tree,45)
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,20)
	var fig=EditorInterface.get_edited_scene_root()
	if fig.scene_file_path=="res://examples/Daisy/Studio.tscn":
		var face=fig.get_node("daisy/Daisy/Face")
		var stalk=fig.get_node("daisy/Daisy/Stalk")
		var left=face.get_node("Left")
		var tip=face.driver
		var base=left.transform
		var weights=stalk.skin_data.duplicate(true)
		var rest_bone=tip.rest
		h.focus(left)
		h.workspace.desk.show_dock()
		await Wait.frames(tree)
		var g=h.group_keys
		create(h,[left,face.get_node("Right")],"FaceTurn",true)
		var shape=left.document.shapes[0]
		var center=g.xf(left,shape)*(left.drawing_frame().affine_inverse()*Vector2.ZERO)
		mode(g,g.tools.ROTATE)
		Keys.drag(h.edit_screen.canvas,center+Vector2(40,0),center+Vector2(0,40))
		assert(g.pending(),g.notice)
		g.commit_button.pressed.emit()
		g.pose.value=0.5
		var local=left.anchors(shape)
		assert(is_equal_approx(left.drawing_transform().get_rotation(),PI/4))
		g.finish_button.pressed.emit()
		h.workspace.run("pick")
		h.focus(face)
		var before=left.global_transform*local[0]
		preload("tie_workflow_integrated_check.gd").bone_pose(h,tip,18)
		assert((left.global_transform*local[0]).distance_to(before)>1)
		assert(left.anchors(shape)==local and face.driver==tip and tip.rest==rest_bone)
		assert(left.transform==base and stalk.skin_data==weights)
		preload("tie_workflow_integrated_check.gd").bone_pose(h,tip,0)
		await Wait.frames(tree)
		assert(h.rig.has_preview() and not h.rig.preview_changed())
		assert(h.workspace.desk.create_control.disabled and not g.active)
		await preload("motion_exit_check.gd").click(tree,h.edit_screen.rig_reset)
		assert(not h.rig.has_preview() and left.transform==base and tip.rest==rest_bone)
		h.workspace.run("pick")
		create(h,[stalk.get_node("Stem")],"Protected")
		assert(g.active and g.members.size()==1 and g.members[0].art==stalk.get_node("Stem"))
		g.scope.select(1)
		g.scope.item_selected.emit(1)
		Keys.drag(h.edit_screen.canvas,center,center+Vector2(15,0))
		assert(g.notice!="" and not g.pending() and stalk.skin_data==weights)
		print("PASS rigid group follows numeric bone pose and protected mesh rejects whole-drawing edit")
		tree.quit()
		return
	if fig.scene_file_path=="res://examples/Studies/GlobeXY.tscn":
		var globe=fig.get_node("Figure/Globe/Globe")
		var decal=fig.get_node("Figure/Globe/Shine")
		var shape=decal.document.shapes[0]
		var base=decal.contour(shape)
		var relief=globe.relief.duplicate(true)
		h.focus(decal)
		h.workspace.desk.show_dock()
		await Wait.frames(tree)
		var g=h.group_keys
		create(h,[globe,decal],"Tilt")
		for target in [globe,decal]:
			for i in g.channel_target.item_count:
				if g.channel_target.get_item_metadata(i)==target:
					g.channel_target.select(i)
					g.channel_target.item_selected.emit(i)
					break
			g.channel_value.value=-30
			g.channel_apply.pressed.emit()
		assert(g.channel_drafts[globe].view==-30 and g.channel_drafts[decal].offset_x==-30)
		var preview=decal.contour(shape)
		assert(preview!=base)
		g.commit_button.pressed.emit()
		assert(decal.contour(shape)==preview and globe.relief==relief)
		g.pose.value=0.5
		assert(globe.parameter_value("view",0)==-15 and decal.parameter_value("offset_x",0)==-15)
		g.pose.value=0
		assert(decal.contour(shape)==base and decal.surface_target==globe)
		print("PASS negative 2.5D view and decal offset preview commit halfway and rest")
		tree.quit()
		return
	if fig.scene_file_path=="res://tests/proof/Keyforms.tscn":
		assert(fig.get_node("Blink").domain==[0.0,0.0,1.0])
		var pupil=fig.get_node("RightPupil")
		assert(pupil.parameters.gaze_x.has("xy_corners"))
		h.focus(pupil)
		h.workspace.desk.show_dock()
		await Wait.frames(tree)
		h.workspace.desk.shared_edit(fig.get_node("Turn"))
		var g=h.group_keys
		assert(g.active and g.scope.selected==1 and g.members.size()==2)
		g.pose.value=0.5
		assert(is_equal_approx(pupil.drawing_transform().get_rotation(),PI/4))
		g.pose.value=0
		g.finish_button.pressed.emit()
		print("PASS reopened Studio with Blink and XY correction")
		tree.quit()
		return
	var c=h.edit_screen.canvas
	c.zoom=1.5
	c.offset=c.size*0.5
	var g=h.group_keys
	var d=h.workspace.desk
	var pupil=fig.get_node("RightPupil")
	var s=pupil.document.shapes[0]
	var sig=g.curve_signature(s)
	var rest=pupil.anchors(s)
	var history=h.get_undo_redo()
	var undo=history.get_history_undo_redo(history.get_object_history_id(fig))
	h.focus(pupil)
	d.show_dock()
	await Wait.frames(tree)
	var move=create(h,[pupil],"321")
	assert(g.tools.tool.is_visible_in_tree() and g.commit_button.is_visible_in_tree())
	var xf=g.xf(pupil,s)
	var center=xf*((rest[0]+rest[2])*0.5)
	var offset=Vector2(9,-4)
	Keys.drag(c,center,center+xf.basis_xform(offset))
	assert(g.pending(),g.notice)
	g.commit_button.pressed.emit()
	for i in rest.size():assert(pupil.anchors(s)[i].is_equal_approx(rest[i]+offset))
	undo.undo()
	assert(pupil.anchors(s)==rest)
	undo.redo()
	assert(g.curve_signature(s)==sig)
	print("PASS 321 interior drag moves all RightPupil anchors, including closure, undo/redo")
	var points=xf*pupil.anchors(s)
	for i in [0,1]:
		UI.mouse(c,points[i],MOUSE_BUTTON_LEFT,true,true)
		UI.mouse(c,points[i],MOUSE_BUTTON_LEFT,false,true)
	mode(g,g.tools.MOVE)
	Keys.drag(c,center,center+Vector2(12,0))
	assert(g.drafts[pupil].size()==3)
	g.discard_button.pressed.emit()
	g.tools.clear.pressed.emit()
	mode(g,g.tools.HANDLE)
	var tip=points[0]+xf.basis_xform(s.curve.get_point_out(0))
	Keys.drag(c,tip,tip+Vector2(6,3))
	assert(g.handles.has(pupil))
	g.commit_button.pressed.emit()
	assert(not pupil.pose_curve(s).get_point_out(0).is_equal_approx(s.curve.get_point_out(0)))
	undo.undo()
	mode(g,g.tools.ROTATE)
	center=xf*((pupil.anchors(s)[0]+pupil.anchors(s)[2])*0.5)
	Keys.drag(c,center+Vector2(60,0),center+Vector2(0,60))
	assert(g.pending())
	g.commit_button.pressed.emit()
	assert(pupil.pose_curve(s).get_point_out(0).is_equal_approx(s.curve.get_point_out(0).rotated(PI/2)))
	undo.undo()
	assert(g.curve_signature(s)==sig)
	print("PASS Shift multiselect, handle key and rotation without source edits")
	g.pose.value=0
	g.finish_button.pressed.emit()
	h.workspace.run("pick")
	var eyes=[]
	for side in ["Left","Right"]:
		for name in ["Eye","Pupil","Glint"]:eyes.append(fig.get_node(side+name))
	var blink=create(h,eyes,"Blink")
	var eye=eyes[0]
	var eye_shape=eye.document.shapes[0]
	var matrix=g.xf(eye,eye_shape)
	mode(g,g.tools.HEIGHT)
	Keys.drag(c,matrix*Vector2(0,-70),matrix*Vector2(0,-13))
	assert(g.pending(),g.notice)
	g.commit_button.pressed.emit()
	for a in [eyes[0],eyes[3]]:
		var shape=a.document.shapes[0]
		assert(absf(a.anchors(shape)[2].y-a.anchors(shape)[0].y-6)<0.01)
		for p in a.contour(shape):assert(absf(p.y+10)<3.01)
	g.edit_range.button_pressed=true
	g.range_fields[2].value=2
	g.policy.select(0)
	g.apply_range.pressed.emit()
	assert(blink.domain[2]==2 and blink.value==1 and g.marks()==[0,1000],g.notice)
	undo.undo()
	assert(blink.domain[2]==1 and blink.value==1)
	g.edit_range.button_pressed=true
	g.range_fields[1].value=-1
	g.range_fields[0].value=-2
	g.range_fields[2].value=2
	g.policy.select(1)
	g.apply_range.pressed.emit()
	assert(blink.value==2 and g.marks()==[0,3000],g.notice)
	assert(eye.parameters[g.token].bezier.LeftEye.has(3000))
	undo.undo()
	assert(blink.domain[1]==0 and blink.value==1 and g.marks()==[0,1000])
	print("PASS keep numbers and proportional remap preserve tangent timing and undo")
	g.pose.value=0.5
	g.hold.button_pressed=true
	assert(is_equal_approx(eye.anchors(eye_shape)[0].y,-70))
	undo.undo()
	assert(not g.hold.button_pressed)
	print("PASS explicit Hold only, Undo restores interpolation")
	assert(absf(eye.anchors(eye_shape)[2].y-eye.anchors(eye_shape)[0].y-63)<0.01)
	g.pose.value=0
	g.finish_button.pressed.emit()
	h.workspace.run("pick")
	print("PASS Blink 0 to 1 scales six eye layers with cubic handles and continuous halfway")
	h.focus(pupil)
	d.refresh_shared()
	await Wait.frames(tree)
	d.pairs.set_point(Vector2(1,1),"@xy/gaze")
	await Wait.frames(tree)
	d.pairs.command(6,"@xy/gaze")
	assert(g.active and g.corner_button.visible)
	var pos=Keys.point(g,pupil)
	var correction=Vector2(-4,-3)
	Keys.drag(c,pos,pos+g.xf(pupil,s).basis_xform(correction))
	assert(not g.corner_button.disabled)
	g.corner_button.pressed.emit()
	assert(pupil.parameters.gaze_x.has("xy_corners"))
	undo.undo()
	assert(not pupil.parameters.gaze_x.has("xy_corners"))
	undo.redo()
	g.finish_button.pressed.emit()
	h.workspace.run("pick")
	d.pairs.set_point(Vector2(0.4,0),"@xy/gaze")
	assert(g.curve_signature(s)==sig)
	var glint=fig.get_node("RightGlint")
	var turn=create(h,[pupil,glint],"Turn",true)
	var binding=pupil.drawing_frame()
	assert(binding!=null and pupil.parameters[g.token].tracks.is_empty())
	var pivot=binding.affine_inverse()*Vector2.ZERO
	center=g.xf(pupil,s)*pivot
	mode(g,g.tools.ROTATE)
	Keys.drag(c,center+Vector2(60,0),center+Vector2(0,60))
	mode(g,g.tools.MOVE)
	Keys.drag(c,center,center+g.xf(pupil,s).basis_xform(Vector2(6,2)))
	assert(g.pending() and g.drafts.is_empty() and g.handles.is_empty())
	var preview=pupil.anchors(s)
	g.commit_button.pressed.emit()
	assert(pupil.anchors(s)==preview and pupil.parameters[g.token].tracks.is_empty())
	assert(pupil.parameters[g.token].channels.drawing_rotation.samples.has(1000))
	undo.undo()
	assert(pupil.anchors(s)==rest)
	undo.redo()
	assert(pupil.anchors(s)==preview)
	mode(g,g.tools.SCALE)
	var moved_center=g.xf(pupil,s)*(pivot+Vector2(6,2))
	Keys.drag(c,moved_center+Vector2(60,0),moved_center+Vector2(90,0))
	g.commit_button.pressed.emit()
	assert(is_equal_approx(pupil.parameter_value("drawing_scale_x",1),1.5))
	undo.undo()
	g.pose.value=0.5
	var half=pupil.anchors(s)
	assert(half[0].distance_to(pivot+Vector2(3,1)+(rest[0]-pivot).rotated(PI/4))<0.001)
	assert(is_equal_approx(half[0].distance_to(half[2]),58))
	assert(pupil.drawing_frame()==binding and g.curve_signature(s)==sig)
	g.pose.value=0
	g.finish_button.pressed.emit()
	h.workspace.run("pick")
	print("PASS whole drawing and glint move, rotate and scale, pivot, undo and 45 degree midpoint")
	EditorInterface.save_scene_as("res://tests/proof/Keyforms.tscn",false)
	h.focus(pupil)
	d.shared_command(3,blink)
	var c_ui=h.clips
	assert(c_ui.library.visible and c_ui.library.source==blink)
	await preload("clip_library_check.gd").activate(tree,c_ui.library.buttons.add)
	assert(not c_ui.library.visible and c_ui.selected=="Look")
	for axis in [blink,move,turn]:
		c_ui.channels.select_parameter(axis)
		for t in [0,1]:
			c_ui.seek(t)
			c_ui.channels.numeric.value=t
			c_ui.channels.write_key()
	var game=c_ui.game
	game.show_game()
	for axis in [blink,move,turn]:
		var alias="blink" if axis==blink else ("pupil" if axis==move else "turn")
		game.rebuild("")
		game.alias_box.text=alias
		game.fields[1].value=25
		game.fields[3].value=1
		for b in game.choices.get_children():
			b.button_pressed=str(b.get_meta("link"))=="node:"+str(axis.name)+":parameter"
		game.record()
		assert(c_ui.motor.clips.Look.actions.has(alias),game.feedback.text)
	game.release()
	c_ui.stop()
	var dest="res://tests/proof/KeyformsActor.tscn"
	if FileAccess.file_exists(dest):EditorInterface.save_scene_as("res://tests/proof/Keyforms.tscn",false)
	else:game.build(dest)
	assert(FileAccess.file_exists(dest),game.feedback.text)
	game.hide()
	await Wait.frames(tree,15)
	if not c_ui.is_visible_in_tree():
		h.edit_screen.choose("clips")
		await Wait.frames(tree,20)
	var published=await preload("publish_check.gd").publish(tree,c_ui,"res://tests/proof/Keyforms")
	assert(published.get_animation("Look").get_track_count()==7)
	print("PASS Blink and pupil tracks published to native player")
	print("PASS Gaze corner correction via paired X menu and Edit canvas, save")
	h.edit_screen.leave_motion()
	h.workspace.run("pick")
	h.focus(pupil)
	h.workspace.run("keys")
	var k=h.keys
	k.source.select(k.source.item_count-1)
	k.source.item_selected.emit(k.source.item_count-1)
	k.title.text="IndividualScale"
	UIKey.press(k.panel,Locale.t("Назначить"))
	k.number.value=80
	mode(k,k.tools.SCALE)
	# Leaving Timeline changes the dock height on the next layout pass.
	# In a small window a press in the old dock must not reach the canvas.
	await Wait.frames(tree, 3)
	assert(k.editing() and k.art == pupil and k.shape == s and k.current() == 80)
	center = k.xf() * ((rest[0] + rest[2]) * 0.5)
	var start: Vector2 = center + Vector2(60, 0)
	var end: Vector2 = center + Vector2(30, 0)
	assert(c.drawable_rect().has_point(start) and c.drawable_rect().has_point(end))
	var previous_points: PackedVector2Array = pupil.anchors(s)
	var prior = undo.get_current_action()
	var version = undo.get_version()
	assert(not k.keys().has(80))
	Input.use_accumulated_input = false
	Events.button(c.global_position + start, true)
	assert(c.held and k.moving >= 0)
	Events.motion(c.global_position + start, c.global_position + end)
	assert(not pupil.preview_key.is_empty() and undo.get_version() == version)
	Events.button(c.global_position + end, false)
	await Wait.frames(tree, 3)
	assert(not c.held and k.moving < 0 and pupil.preview_key.is_empty())
	assert(k.keys().has(80) and undo.get_version() != version)
	var scaled: PackedVector2Array = pupil.anchors(s)
	assert(absf(scaled[2].y - scaled[0].y - 29) < 0.01)
	assert(g.curve_signature(s) == sig)
	Events.key(KEY_Z, true)
	await Wait.frames(tree, 3)
	assert(undo.get_current_action() == prior and not k.keys().has(80))
	assert(pupil.anchors(s) == previous_points and g.curve_signature(s) == sig)
	Events.key(KEY_Z, true, true)
	await Wait.frames(tree, 3)
	assert(k.keys().has(80) and pupil.anchors(s) == scaled and g.curve_signature(s) == sig)
	print("PASS Window autokey scale after Timeline, exact Undo and Redo with an unchanged base")
	tree.quit()
