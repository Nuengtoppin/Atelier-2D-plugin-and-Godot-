@tool
extends RefCounted

const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Field=preload("res://addons/atelier/runtime/motion/pose_field.gd")

static func frames(tree,count=10):
	for i in count:await tree.process_frame

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,45)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,24)
	var root=EditorInterface.get_edited_scene_root()
	var fig=root.get_node("Figure")
	var art=fig.get_node("tie/Tie/Blade/Light")
	var d=h.workspace.desk
	var g=h.group_keys
	h.focus(art)
	d.show_dock()
	await frames(tree)
	d.create_control.pressed.emit()
	assert(g.range_row.visible)
	g.title.text="Изгиб"
	g.range_fields[0].value=3
	g.range_fields[1].value=0.25
	g.range_fields[2].value=1
	assert(not g.begin())
	g.range_fields[0].value=-2
	g.begin_button.pressed.emit()
	var src=g.bone
	assert(g.active and src is Param.Shared and src.value==0.25 and g.coordinate==0)
	assert(g.pose_slider.min_value==-2 and g.pose_slider.max_value==1)
	assert(is_equal_approx(g.pose_slider.mark_ratio(src.value),0.75))
	var shape=art.document.shapes[0]
	var before=g.pre_anchors(art,shape)[1]
	for x in [-1.25,0.875]:
		g.pose_slider.value=x
		assert(is_equal_approx(src.value,x))
		assert(g.change_draft(art,1,Vector2(12,0)))
		assert(g.commit())
	assert(g.set_pose(0.5625))
	assert(is_equal_approx(src.value,0.563))
	assert(g.set_pose(-0.5))
	assert((g.pre_anchors(art,shape)[1]-before).is_equal_approx(Vector2(6,0)))
	assert(g.key_list.item_count==3 and g.pose_slider.marks==[-1.25,0.25,0.875])
	g.finish()
	h.workspace.run("pick")
	h.focus(art)
	d.refresh_shared()
	if not d.is_pinned(src):d.toggle_pin(src)
	await frames(tree)
	var pin=d.pin_widgets[src][0]
	assert(pin.marks==d.shared_widgets[src][1].marks and pin.marks==[-1.25,0.25,0.875])
	assert(pin.neutral==0.25 and is_equal_approx(pin.mark_ratio(-1.25),0.25))
	# Reconfigure the same source while both controls are mounted.
	var dock_slider = d.shared_widgets[src][1]
	var original_domain = src.domain.duplicate()
	var old_value = src.value
	var history = h.get_undo_redo()
	var range_history = history.get_history_undo_redo(history.get_object_history_id(root))
	var before_range = range_history.get_version()
	for limits in [[-3.0, 0.25, 4.0], original_domain]:
		src.domain = limits
		d.refresh_shared()
		d.refresh_pins()
		assert(pin == d.pin_widgets[src][0] and dock_slider == d.shared_widgets[src][1])
		for control in [pin, dock_slider]:
			assert(control.min_value == limits[0] and control.max_value == limits[2])
			assert(control.step == src.increment() and control.value == src.value)
		assert(range_history.get_version() == before_range and src.value == old_value)
	print("PASS live range edits refresh mounted dock and pin without changing the source or history")
	pin.value=0.875
	assert(src.value==0.875)
	d.shared_command(5,src)
	assert(src.value==0.25)
	await frames(tree)
	print("PASS ranges: noncentral neutral, fractional keys, interpolation, dock, pin and reset")
	d.shared_command(6,src)
	var m=h.motors
	assert(m.low.min_value==-2 and m.high.max_value==1 and m.high.step==0.001)
	m.entries[m.picked].meter.value=0.5
	assert(is_equal_approx(src.value,-0.5))
	h.workspace.run("pick")
	assert(src.value==0.25)
	d.shared_command(3,src)
	var c=h.clips
	c.library.name_field.text="Ranges"
	c.library.duration.value=2
	c.library.buttons.new.pressed.emit()
	c.channels.select_parameter(src)
	assert(c.channels.numeric.min_value==-2 and c.channels.numeric.max_value==1)
	c.seek(0)
	c.channels.numeric.value=-1.25
	c.channels.write_key()
	c.seek(1)
	c.channels.numeric.value=0.875
	c.channels.write_key()
	c.seek(0.5)
	assert(is_equal_approx(src.value,-0.1875))
	print("PASS ranges: an independent parameter keeps artist units in motor and time keys")
	var warp=c.entries.find_custom(func(e):return e.kind=="warp")
	assert(warp>=0)
	c.targets.select(warp)
	c.targets.item_selected.emit(warp)
	c.open_pad()
	c.edit_axes()
	var limits=[-1.0,3.0,10.0,70.0]
	for i in 4:c.axis_fields[i].value=limits[i]
	c.axis_dialog.confirmed.emit()
	assert(not c.axis_dialog.visible)
	assert(c.xy_bounds()==limits and c.x.min_value==-1 and c.y.min_value==10 and c.y.max_value==70)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	undo.undo()
	await frames(tree,3)
	assert(c.xy_bounds()==Field.DEFAULT_AXES)
	undo.redo()
	await frames(tree,3)
	assert(c.xy_bounds()==limits and c.x.max_value==3 and c.y.min_value==10)
	c.make_grid()
	assert(c.track().samples.size()==9 and c.track().samples.has(Vector2(0,40)))
	c.x.value=0
	c.y.value=70
	c.value.value=0
	c.record()
	c.x.value=3
	c.value.value=80
	c.record()
	await frames(tree,20)
	var pad=c.pad
	assert(pad.active() and pad.field.axes==limits)
	var q=pad.from_screen(pad.square.position+pad.square.size*Vector2(0.25,0.5))
	assert(pad.units(q)==Vector2(0,40))
	pad.seek(Vector2(0.25,1))
	await frames(tree)
	assert(is_equal_approx(c.x.value,1.5) and c.y.value==70)
	assert(is_equal_approx(c.value.value,40))
	assert(is_equal_approx(Field.XY.cursor(pad.field).x,0.25))
	c.edit_axes()
	c.axis_fields[1].value=2
	c.axis_dialog.confirmed.emit()
	assert(c.axis_dialog.visible and not c.axis_error.text.is_empty())
	c.axis_dialog.hide()
	assert(c.xy_bounds()==limits and c.track().samples.size()==9)
	print("PASS ranges: distinct XY bounds, asymmetric zero, no fake zero on Y, grid, cursor and interpolation")
	h.workspace.run("pick")
	h.focus(art)
	h.workspace.run("motors")
	var ix=m.entries.find_custom(func(e):return e.kind=="axis_x" and e.clip=="Ranges")
	var iy=m.entries.find_custom(func(e):return e.kind=="axis_y" and e.clip=="Ranges")
	assert(ix>=0 and iy>=0)
	m.select(ix)
	assert(m.low.min_value==-1 and m.high.max_value==3)
	m.select(iy)
	assert(m.low.min_value==10 and m.high.max_value==70)
	h.workspace.run("pick")
	print("PASS ranges: axis motor limits match each axis")
	var saved=PackedScene.new()
	assert(saved.pack(root)==OK)
	assert(ResourceSaver.save(saved,"res://tests/proof/ParameterRanges.tscn")==OK)
	print("PASS ranges: saved custom parameter and XY field")
	tree.quit()
