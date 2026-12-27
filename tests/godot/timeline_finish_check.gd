@tool
extends RefCounted

const UI=preload("revision_c_motion_report_check.gd")
const Frames=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")

static func motion(lane, at: Vector2):
	var event=InputEventMouseMotion.new()
	event.position=at
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	lane._gui_input(event)

static func wheel(lane, at: Vector2, flags: String):
	var event=InputEventMouseButton.new()
	event.position=at
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	event.pressed=true
	event.ctrl_pressed=flags=="zoom"
	event.shift_pressed=flags=="pan"
	lane._gui_input(event)

static func range_drag(lane, row, time, add=false, cancel=false):
	var from=Vector2(lane.xpos(time-0.11),lane.center_y(row)-5)
	var end=Vector2(lane.xpos(time+0.11),lane.center_y(row+1)+5)
	UI.point(lane,from,true,add)
	motion(lane,end)
	assert(lane.marquee.get("active",false))
	if cancel:UI.shortcut(lane,KEY_ESCAPE)
	UI.point(lane,end,false,add)
	assert(lane.marquee.is_empty())

static func prepare_clip(clips, figure):
	var data=clips.motor.clips.duplicate(true)
	var head_x=data.Look.channels[0]
	var head_y=data.Look.channels[1]
	assert(head_x.path=="HeadX" and head_y.path=="HeadY")
	head_x.transitions={1.0:"ease_in"}
	head_y.transitions={1.0:"hold"}
	head_y["keys"][0.5]=-4
	head_y["keys"][3.5]=4
	for path in ["RightEye","LeftEye","RightPupil"]:
		var art=figure.get_node(path)
		var values={"x":art.position.x,"y":art.position.y,"sx":art.scale.x,"rotation":art.rotation_degrees,"alpha":art.modulate.a*100.0}
		for kind in values:
			data.Look.channels.push_front({"path":path,"kind":kind,"label":path+" "+kind,"keys":{0.0:values[kind]}})
	var first_parameter=data.Look.channels.size()-4
	data.Look.channels.append({"path":".","kind":"event","label":"Preview markers","keys":{0.25:"before",0.75:"start",1.0:"inside",2.25:"end",2.75:"after"}})
	clips.commit(data,"Timeline QA fixture")
	return first_parameter

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await Frames.frames(tree,35)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var figure=EditorInterface.get_edited_scene_root()
	host.focus(figure.get_node("RightPupil"))
	var clips=host.clips
	assert(clips.open_timeline())
	await Frames.frames(tree)
	var index=prepare_clip(clips,figure)
	var initial=clips.motor.clips.duplicate(true)
	var lane=clips.lane
	var row=clips.extra_start()+index
	lane.bar.value=row
	assert(lane.top>0 and row>=lane.top and row+1<lane.top+lane.page(),str([row,lane.top,lane.page()]))
	clips.seek(0.75)
	for n in 3:wheel(lane,Vector2(lane.xpos(1.55),lane.center_y(row)),"zoom")
	wheel(lane,Vector2(lane.xpos(1.55),lane.center_y(row)),"pan")
	assert(lane.time_zoom>1.5 and lane.time_start>0)
	assert(not lane.time_visible(0.0))
	range_drag(lane,row,1.0)
	assert(lane.key_selection.size()==2 and lane.key_selection.values().all(func(times):return times==[1.0]),str(lane.key_selection))
	range_drag(lane,row,2.0,true)
	assert(lane.key_selection.values().all(func(times):return times==[1.0,2.0]),str(lane.key_selection))
	var selection=lane.key_selection.duplicate(true)
	range_drag(lane,row,2.0,false,true)
	assert(lane.key_selection==selection and is_equal_approx(clips.seconds.value,0.75) and clips.motor.clips==initial)
	print("PASS Box selection tracks scroll and zoom, Shift adds rows and Escape leaves the cursor and keys intact")

	var channels=clips.channels
	var strip=clips.strip
	strip.track_types.show_popup()
	await Frames.frames(tree,4)
	var menu=strip.track_types.get_popup()
	var ripple_index=menu.item_count-2
	assert(menu.visible and not menu.is_item_disabled(ripple_index))
	menu.id_pressed.emit(menu.get_item_id(ripple_index))
	menu.hide()
	assert(channels.ripple_dialog.visible)
	channels.ripple_frames.value=-12
	channels.ripple_dialog.confirmed.emit()
	assert(channels.ripple_dialog.visible and "HeadY" in channels.ripple_error.text and clips.motor.clips==initial)
	channels.ripple_frames.value=30
	channels.ripple_dialog.confirmed.emit()
	assert(channels.ripple_dialog.visible and clips.motor.clips==initial)
	channels.ripple_frames.value=6
	channels.ripple_dialog.confirmed.emit()
	assert(not channels.ripple_dialog.visible)
	var shifted=clips.motor.clips.duplicate(true)
	assert(shifted.Look.channels[index]["keys"].has(3.25))
	assert(shifted.Look.channels[index+1]["keys"].has(3.75))
	assert(shifted.Look.channels[index]["keys"].has(0.0) and shifted.Look.channels[index+1]["keys"].has(0.5))
	assert(shifted.Look.channels[index].transitions=={1.25:"ease_in"} and shifted.Look.channels[index+1].transitions=={1.25:"hold"})
	assert(shifted.Look.channels[index+2]==initial.Look.channels[index+2] and shifted.Look.actions==initial.Look.actions)
	clips.exit_timeline()
	assert(History.run(host.edit_screen) and clips.motor.clips==initial)
	assert(History.run(host.edit_screen,true) and clips.motor.clips==shifted)
	print("PASS Ripple rejects a conflict on the second track and clip overflow, then shifts the unselected tail with one Undo/Redo")

	assert(clips.open_timeline())
	await Frames.frames(tree,4)
	strip.range_button.pressed.emit()
	assert(strip.range_dialog.visible)
	strip.range_enabled.button_pressed=true
	strip.range_in.value=2.0
	strip.range_out.value=1.0
	strip.range_dialog.confirmed.emit()
	assert(strip.range_dialog.visible and not strip.range_error.text.is_empty())
	strip.range_in.value=0.75
	strip.range_out.value=2.25
	strip.range_dialog.confirmed.emit()
	assert(not strip.range_dialog.visible and lane.preview_range==Vector2(0.75,2.25))
	clips.loop.button_pressed=true
	clips.seek(0.0)
	clips.play(1)
	var motor=clips.motor
	motor.set_process(false)
	var clock=motor.player.clocks.main
	assert(is_equal_approx(clock.time,0.75))
	motor._process(1.75)
	assert(is_equal_approx(clock.time,1.0))
	clips.seek(0.0)
	clips.play(-1)
	assert(is_equal_approx(clock.time,2.25))
	motor._process(1.75)
	assert(is_equal_approx(clock.time,2.0))
	clips.loop.button_pressed=false
	clips.seek(0.0)
	clips.play(1)
	motor._process(2.0)
	assert(is_equal_approx(clock.time,2.25) and not clock.playing and motor.clips==shifted)
	print("PASS A–B preview validates bounds, loops both directions and stops at B without editing authored data")
	strip.range_button.pressed.emit()
	strip.range_enabled.button_pressed=false
	strip.range_dialog.confirmed.emit()
	clips.seek(0.0)
	clips.play(1)
	assert(not clock.has("preview_range") and not clock.has("preview_wrapped"))
	motor._process(3.5)
	assert(is_equal_approx(clock.time,3.5))
	strip.range_button.pressed.emit()
	strip.range_enabled.button_pressed=true
	strip.range_in.value=0.75
	strip.range_out.value=2.25
	strip.range_dialog.confirmed.emit()
	assert(lane.preview_range.y>0 and motor.clips==shifted)
	motor.autoplay="Look"
	clips.exit_timeline()
	EditorInterface.save_scene_as("res://tests/proof/TimelineFinish.tscn",false)
	assert(FileAccess.file_exists("res://tests/proof/TimelineFinish.tscn"))
	print("PASS Reset restores the full preview; the saved clip preserves only the authored ripple changes")
	tree.quit()
