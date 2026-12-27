@tool
extends RefCounted

const UI=preload("motion_exit_check.gd")
const Frames=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")

static func point(lane,position,pressed,shift=false):
	var click=InputEventMouseButton.new()
	click.position=position
	click.button_index=MOUSE_BUTTON_LEFT
	click.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	click.pressed=pressed
	click.shift_pressed=shift
	lane._gui_input(click)

static func shortcut(lane,code,ctrl=false):
	var key=InputEventKey.new()
	key.keycode=code
	key.ctrl_pressed=ctrl
	key.pressed=true
	lane._gui_input(key)

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	await Frames.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var artwork=root.get_node("RightPupil")
	host.focus(artwork)
	var browser=host.workspace.desk.browser
	browser.refresh()
	assert(browser.figures.get_selected_metadata()==root)
	var clips=host.clips
	assert(clips.open_timeline())
	await Frames.frames(tree)
	assert(clips.selected=="Look" and host.chosen==artwork)
	var authored=clips.motor.clips.duplicate(true)
	var gaze=root.get_node("GazeX")
	var rest=gaze.value
	var lane=clips.lane
	point(lane,Vector2(lane.xpos(1.5),12),true)
	point(lane,Vector2(lane.xpos(1.5),12),false)
	await Frames.frames(tree)
	var time=clips.seconds.value
	assert(time>1.3 and time<1.7,str([time,lane.size,lane.rows.size(),lane.duration]))
	await UI.click(tree,clips.strip.exit_button)
	assert(not host.edit_screen.motion_visible() and is_equal_approx(gaze.value,rest))
	assert(clips.open_timeline())
	await Frames.frames(tree)
	assert(clips.seconds.value==time and clips.motor.player==null and clips.motor.clips==authored)
	assert(host.chosen==artwork)
	print("PASS Revision C Timeline bookmark restores cursor and leaves authored base intact")
	clips.game.show_game()
	await Frames.frames(tree)
	clips.game.show_report()
	await Frames.frames(tree)
	var text=clips.game.report_text.text
	assert(clips.game.export_report.visible and "Native clips" in text and "Live Actor" in text and "gaze_x" in text)
	clips.game.export_report.hide()
	clips.game.hide()
	print("PASS Revision C preflight shows native target IDs and Live Actor before any export")
	var index=clips.extra_start()
	var y=lane.center_y(index)
	var authored_keys=authored.Look.channels[0]["keys"]
	var keys=authored_keys.keys()
	keys.sort()
	for i in 3:
		var pos=Vector2(lane.xpos(keys[i]),y)
		point(lane,pos,true,i>0)
		point(lane,pos,false,i>0)
	assert(lane.selected_times.size()==3)
	var before=Vector2(lane.xpos(keys[0]),y)
	var after=Vector2(lane.xpos(keys[0]+0.25),y)
	point(lane,before,true)
	var motion=InputEventMouseMotion.new()
	motion.position=after
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	lane._gui_input(motion)
	point(lane,after,false)
	var moved=clips.motor.clips.Look.channels[0]["keys"]
	assert(moved.size()==keys.size() and moved.has(keys[0]+0.25) and not moved.has(keys[0]),str(moved))
	await UI.click(tree,clips.strip.exit_button)
	assert(not host.edit_screen.motion_visible())
	assert(History.run(host.edit_screen))
	await Frames.frames(tree)
	assert(clips.motor.clips.Look.channels[0]["keys"]==authored_keys,str(clips.motor.clips.Look.channels[0]["keys"]))
	assert(History.run(host.edit_screen,true))
	await Frames.frames(tree)
	assert(clips.motor.clips.Look.channels[0]["keys"]==moved)
	print("PASS Revision C three selected time keys move together and Undo/Redo in one action")
	assert(clips.open_timeline())
	await Frames.frames(tree)
	index=clips.extra_start()
	y=lane.center_y(index)
	for i in 3:
		var pos=Vector2(lane.xpos(keys[i]+0.25),y)
		point(lane,pos,true,i>0)
		point(lane,pos,false,i>0)
	assert(lane.selected_times.size()==3)
	shortcut(lane,KEY_C,true)
	var paste_at=Vector2(lane.xpos(0.5),12)
	point(lane,paste_at,true)
	point(lane,paste_at,false)
	shortcut(lane,KEY_V,true)
	var pasted=clips.motor.clips.Look.channels[0]["keys"]
	assert(pasted.size()==moved.size()+3 and pasted[0.5]==moved[0.25],str(pasted))
	shortcut(lane,KEY_DELETE)
	assert(clips.motor.clips.Look.channels[0]["keys"]==moved)
	print("PASS Revision C copied keys paste from the cursor and can be removed together")
	var zoom=InputEventMouseButton.new()
	zoom.position=Vector2(lane.xpos(1.5),12)
	zoom.button_index=MOUSE_BUTTON_WHEEL_UP
	zoom.ctrl_pressed=true
	zoom.pressed=true
	lane._gui_input(zoom)
	assert(lane.time_zoom>1 and is_equal_approx(lane.xpos(1.5),zoom.position.x))
	var start=lane.time_start
	zoom.ctrl_pressed=false
	zoom.shift_pressed=true
	zoom.button_index=MOUSE_BUTTON_WHEEL_DOWN
	lane._gui_input(zoom)
	assert(lane.time_start>start)
	clips.strip.fit_clip()
	assert(lane.time_zoom==1 and lane.time_start==0 and clips.motor.clips.Look.channels[0]["keys"]==moved)
	print("PASS Revision C wheel zoom and pan retain the clip times and fit restores the entire ruler")
	tree.quit()
