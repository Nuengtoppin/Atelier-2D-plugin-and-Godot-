@tool
extends RefCounted

const UI=preload("xy_pin_check.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

static func shot(tree,name):
	if "--capture" not in OS.get_cmdline_user_args():return
	await UI.frames(tree,8)
	var img=tree.root.get_texture().get_image()
	img.save_png("res://tests/proof/"+name+".png")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1540,900)
	await UI.frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var scene=EditorInterface.get_edited_scene_root()
	if scene.scene_file_path=="res://examples/Look/Studio.tscn":
		await check_look(h,scene)
		return
	var fig=scene.get_node("Figure")
	var art=fig.get_node("tie/Tie/Blade/Light")
	var motor=fig.get_node("AtelierMotion")
	var legacy=motor.clips.duplicate(true)
	var d=h.workspace.desk
	var pair=d.pairs
	var g=h.group_keys
	var c=h.clips
	h.focus(art)
	d.show_dock()
	await UI.frames(tree,16)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var dialog=pair.dialog
	if "--reopen" in OS.get_cmdline_user_args():
		assert(pair.items.size()==2 and pair.widgets.size()==2 and pair.items.values()[0].title=="Голова")
		var a=pair.items.values()[0].axes
		var b=pair.items.values()[1].axes
		assert(pair.value(a)==Vector2.ZERO and pair.value(b)==Vector2(0,25))
		var pad=pair.widgets[pair.items.keys()[0]].pad
		UI.click(tree,pad.global_position+pad.screen(Vector2(15,30)))
		assert(pair.value(a)==Vector2(15,30) and pair.value(b)==Vector2(0,25))
		undo.undo()
		await UI.frames(tree)
		assert(pair.value(a)==Vector2.ZERO)
		var gaze_id=pair.items.keys()[1]
		var clips_before=motor.clips.duplicate(true)
		var shapes_before=art.parameters.duplicate(true)
		assert(clips_before.Act.channels.size()==4)
		for row in clips_before.Act.channels:assert(row["keys"].size()==2)
		pair.unlink(gaze_id)
		await UI.frames(tree)
		for step in 4:
			var linked=step%2==1
			assert(pair.items.has(gaze_id)==linked)
			assert(motor.clips==clips_before and art.parameters==shapes_before)
			for axis in b:
				assert(Param.find_source(fig,axis.get_meta(Param.ID))==axis)
				assert(d.shared_widgets.has(axis)!=linked)
			if step==3:break
			if linked:undo.redo()
			else:undo.undo()
			await UI.frames(tree)
		print("PASS reopening then unpairing and undo/redo keep four authored channels, IDs and shape keys")
		print("PASS reopened figure has both XY cards and fully editable original sliders in a fresh session")
		tree.quit()
		return
	assert(not pair.create_button.disabled)
	UI.click(tree,pair.create_button.get_global_rect().get_center())
	await UI.frames(tree,6)
	assert(dialog.visible and dialog.assign.button_pressed)
	dialog.title_edit.text="Голова"
	var limits=[-30,0,30,-15,0,45]
	for i in 6:dialog.ranges[i].value=limits[i]
	await shot(tree,"Create-Figure-XY")
	dialog.ranges[1].value=35
	dialog.confirmed.emit()
	assert(dialog.visible and not fig.has_meta(pair.META))
	dialog.ranges[1].value=0
	dialog.confirmed.emit()
	await UI.frames(tree)
	assert(not dialog.visible and pair.items.size()==1)
	var head=pair.items.keys()[0]
	var axes=pair.items[head].axes
	assert(axes[0].domain==[-30.0,0.0,30.0] and axes[1].domain==[-15.0,0.0,45.0])
	assert(art.parameters.has(axes[0].get_meta(Param.ID)) and motor.clips==legacy)
	undo.undo()
	await UI.frames(tree)
	assert(not fig.has_meta(pair.META) and not axes[0].is_inside_tree() and not axes[1].is_inside_tree())
	undo.redo()
	await UI.frames(tree)
	assert(pair.items[head].axes==axes and axes[0].owner==scene)
	print("PASS figure XY creates both axes and selected drawing assignments in one undoable edit, no new clip")
	pair.widgets[head].menu.index_pressed.emit(1)
	assert(g.active and g.bone==axes[0])
	g.set_pose(30)
	assert(g.change_draft(art,1,Vector2(12,0)) and g.commit())
	g.set_pose(0)
	g.finish()
	h.workspace.run("pick")
	h.focus(art)
	await UI.frames(tree)
	var old=[]
	for index in 2:
		d.create_control.pressed.emit()
		g.title.text=["Зрачок X","Зрачок Y"][index]
		var bounds=[-1.0,0.0,1.0] if index==0 else [10.0,25.0,70.0]
		for i in 3:g.range_fields[i].value=bounds[i]
		assert(g.begin())
		old.append(g.bone)
		g.set_pose(bounds[2])
		assert(g.change_draft(art,1,Vector2(0,8)) and g.commit())
		g.set_pose(bounds[1])
		g.finish()
		h.workspace.run("pick")
		h.focus(art)
		await UI.frames(tree,4)
	d.show_dock()
	await UI.frames(tree)
	var before=art.parameters.duplicate(true)
	d.shared_command(7,old[0])
	await UI.frames(tree,5)
	assert(dialog.visible and dialog.source_mode.selected==1)
	dialog.title_edit.text="Взгляд"
	dialog.choices[1].select(dialog.choices[0].selected)
	dialog.confirmed.emit()
	assert(dialog.visible and pair.items.size()==1)
	dialog.choices[1].select(dialog.controls.find(old[1]))
	dialog.confirmed.emit()
	await UI.frames(tree)
	assert(pair.items.size()==2)
	var gaze=pair.items.keys()[1]
	assert(pair.items[gaze].axes==old and art.parameters==before and motor.clips==legacy)
	pair.unlink(gaze)
	await UI.frames(tree)
	assert(pair.items.size()==1 and old[0].is_inside_tree() and d.shared_widgets.has(old[1]) and art.parameters==before)
	undo.undo()
	await UI.frames(tree)
	assert(fig.get_meta(pair.META).has(gaze) and pair.items.has(gaze) and pair.items[gaze].axes==old and not d.shared_widgets.has(old[0]))
	print("PASS pair existing sliders, reject a duplicate axis, undo unlink without changing IDs or shape keys")
	for id in [head,gaze]:pair.widgets[id].pin.pressed.emit()
	await UI.frames(tree)
	var hp=d.xy_pins[head]
	var gp=d.xy_pins[gaze]
	assert(hp.visible and gp.visible and not hp.get_rect().intersects(gp.get_rect()))
	var cam=h.edit_screen.canvas.camera()
	var v=undo.get_version()
	UI.drag(tree,hp.global_position+hp.square.get_center(),hp.global_position+hp.screen(Vector2(15,30)))
	assert(pair.value(axes)==Vector2(15,30) and pair.value(old)==Vector2(0,25))
	assert(h.edit_screen.canvas.camera().is_equal_approx(cam))
	undo.undo()
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2.ZERO and undo.get_version()==v)
	undo.redo()
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2(15,30))
	UI.click(tree,gp.global_position+gp.screen(Vector2(-0.5,40)))
	await UI.frames(tree)
	assert(pair.value(old)==Vector2(-0.5,40) and pair.value(axes)==Vector2(15,30))
	assert(is_equal_approx(art.values[axes[0].get_meta(Param.ID)],15000))
	await shot(tree,"Figure-XY")
	if "--capture" in OS.get_cmdline_user_args():
		var img=tree.root.get_texture().get_image()
		img.get_region(Rect2i(hp.get_global_rect().merge(gp.get_global_rect()).grow(12))).save_png("res://tests/proof/Figure-Pads.png")
		img.get_region(Rect2i(d.dock.get_global_rect())).save_png("res://tests/proof/Figure-Parameters.png")
	print("PASS independent canvas XY controllers with different ranges, real art changes, one undo per drag")
	pair.command(3,head)
	pair.command(3,gaze)
	assert(pair.value(axes)==Vector2.ZERO and pair.value(old)==Vector2(0,25))
	pair.widgets[head].key.pressed.emit()
	await UI.frames(tree)
	assert(c.is_visible_in_tree() and c.figure==fig)
	c.title.text="Act"
	c.length.value=2
	c.create()
	c.seek(0)
	await UI.frames(tree)
	assert(hp.visible and gp.visible and hp.editable and gp.editable)
	pair.all_keys.pressed.emit()
	await UI.frames(tree)
	assert(motor.clips.Act.channels.size()==4)
	c.seek(1)
	UI.click(tree,hp.global_position+hp.screen(Vector2(24,15)))
	UI.click(tree,gp.global_position+gp.screen(Vector2(0.75,55)))
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2(24,15) and pair.value(old)==Vector2(0.75,55))
	pair.widgets[gaze].key.pressed.emit()
	await UI.frames(tree)
	assert(motor.clips.Act.channels[0]["keys"].size()==1 and motor.clips.Act.channels[2]["keys"].size()==2)
	assert(pair.value(axes)==Vector2(24,15) and pair.value(old)==Vector2(0.75,55))
	pair.widgets[head].key.pressed.emit()
	await UI.frames(tree)
	assert(motor.clips.Act.channels.size()==4)
	for row in motor.clips.Act.channels:assert(row.kind=="parameter" and row["keys"].size()==2)
	assert(motor.clips[UI.ID]==legacy[UI.ID])
	c.seek(0.5)
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2(12,7.5) and pair.value(old)==Vector2(0.375,40))
	assert(hp.point==Vector2(12,7.5) and gp.point==Vector2(0.375,40))
	if "--capture" in OS.get_cmdline_user_args():
		h.workspace.bottom_view.custom_minimum_size.y=282*d.scale
		await UI.frames(tree,10)
		h.edit_screen.canvas.fit()
		await shot(tree,"Figure-Timeline")
	print("PASS one clip, four parameter channels, key one or all XY, keep the other draft, exact independent interpolation")
	c.seek(1)
	pair.command(4,gaze)
	await UI.frames(tree)
	assert(motor.clips.Act.channels[0]["keys"].size()==2 and motor.clips.Act.channels[2]["keys"].size()==1)
	undo.undo()
	await UI.frames(tree)
	c.seek(1)
	assert(pair.value(old)==Vector2(0.75,55))
	pair.set_point(Vector2(-1,15),gaze)
	c.seek(0.5)
	assert(pair.value(old)==Vector2(0.375,40))
	pair.set_point(Vector2(-1,15),gaze)
	h._apply_changes()
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2.ZERO and pair.value(old)==Vector2(0,25) and c.parameter_preview.is_empty())
	var saved=PackedScene.new()
	assert(saved.pack(scene)==OK and ResourceSaver.save(saved,"res://tests/proof/FigureXY.tscn")==OK)
	print("PASS pair key deletion and undo, scrubbing and save discard draft values and retain original rest")
	var empty=Node2D.new()
	empty.name="OtherFigure"
	empty.set_meta("atelier_group",true)
	empty.add_child(Skeleton2D.new())
	h.attach(scene,empty,scene)
	h.focus(empty)
	d.show_dock()
	await UI.frames(tree)
	assert(pair.items.is_empty() and d.xy_pins.is_empty() and not pair.create_button.disabled)
	pair.create_button.pressed.emit()
	dialog.title_edit.text="Free"
	assert(not dialog.assign.button_pressed)
	dialog.confirmed.emit()
	await UI.frames(tree)
	assert(pair.items.size()==1 and not d.xy_controller(empty))
	var free=pair.items.keys()[0]
	pair.widgets[free].pin.pressed.emit()
	await UI.frames(tree)
	var pad=d.xy_pins[free]
	UI.click(tree,pad.global_position+pad.square.end)
	assert(pair.value(pair.items[free].axes)==Vector2(100,100))
	h.focus(art)
	await UI.frames(tree)
	assert(pair.items.size()==2 and d.xy_pins.size()==2 and not pair.items.has(free))
	print("PASS XY without clip, motion controller or drawing, figure isolation and pin restoration")
	tree.quit()

static func check_look(h, fig):
	var tree=h.get_tree()
	var pupil=fig.get_node("LeftPupil")
	var shell=fig.get_node("Shell")
	h.focus(pupil)
	var desk=h.workspace.desk
	desk.show_dock()
	await UI.frames(tree,16)
	var pair=desk.pairs
	var head="@xy/head"
	var gaze="@xy/gaze"
	assert(pair.items.size()==2 and pair.widgets.has(head) and pair.widgets.has(gaze))
	var home=pupil.anchors(pupil.document.shapes[0])[0]
	var base=shell.anchors(shell.document.shapes[0])[0]
	for id in [head,gaze]:pair.widgets[id].pin.pressed.emit()
	await UI.frames(tree)
	var hp=desk.xy_pins[head]
	var gp=desk.xy_pins[gaze]
	assert(hp.visible and gp.visible and not hp.get_rect().intersects(gp.get_rect()))
	UI.click(tree,hp.global_position+hp.screen(Vector2(15,0)))
	await UI.frames(tree)
	assert(pair.value(pair.items[head].axes).is_equal_approx(Vector2(15,0)))
	assert(pair.value(pair.items[gaze].axes).is_equal_approx(Vector2(0.4,0)))
	assert(shell.anchors(shell.document.shapes[0])[0].is_equal_approx(base+Vector2(29,0)))
	pair.set_point(Vector2(0.7,0.5),gaze)
	await UI.frames(tree)
	assert(pupil.anchors(pupil.document.shapes[0])[0].is_equal_approx(home+Vector2(40,9.5)))
	assert(shell.anchors(shell.document.shapes[0])[0].is_equal_approx(base+Vector2(29,0)))
	print("PASS Look editor pins drive separate head and pupil geometry")
	for id in [head,gaze]:pair.command(3,id)
	await UI.frames(tree)
	assert(pupil.anchors(pupil.document.shapes[0])[0].is_equal_approx(home))
	assert(pair.value(pair.items[gaze].axes).is_equal_approx(Vector2(0.4,0)))
	print("PASS Look reset restores fractional gaze neutral")
	tree.quit()
