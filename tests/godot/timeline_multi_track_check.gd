@tool
extends RefCounted
const UI=preload("revision_c_motion_report_check.gd")
const Frames=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")

static func drag(lane, from: Vector2, to: Vector2):
	UI.point(lane,from,true)
	var motion=InputEventMouseMotion.new()
	motion.position=to
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	lane._gui_input(motion)
	UI.point(lane,to,false)

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await Frames.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	host.focus(root.get_node("RightPupil"))
	var clips=host.clips
	assert(clips.open_timeline())
	await Frames.frames(tree)
	var initial=clips.motor.clips.duplicate(true)
	var lane=clips.lane
	var row=clips.extra_start()
	var first=Vector2(lane.xpos(0),lane.center_y(row))
	var second=Vector2(lane.xpos(0),lane.center_y(row+1))
	UI.point(lane,first,true)
	UI.point(lane,first,false)
	UI.point(lane,second,true,true)
	UI.point(lane,second,false,true)
	assert(lane.key_selection.size()==2)
	drag(lane,first,Vector2(lane.xpos(1),first.y))
	assert(clips.motor.clips==initial and lane.key_selection.size()==2)
	drag(lane,first,Vector2(lane.xpos(0.5),first.y))
	var moved=clips.motor.clips
	for i in 2:
		assert(moved.Look.channels[i]["keys"].has(0.5) and not moved.Look.channels[i]["keys"].has(0.0))
	assert(moved.Look.channels[2]==initial.Look.channels[2])
	assert(lane.key_selection.size()==2)
	UI.shortcut(lane,KEY_DELETE)
	assert(not clips.motor.clips.Look.channels[0]["keys"].has(0.5) and not clips.motor.clips.Look.channels[1]["keys"].has(0.5))
	clips.exit_timeline()
	assert(History.run(host.edit_screen) and clips.motor.clips==moved)
	assert(History.run(host.edit_screen) and clips.motor.clips==initial)
	assert(History.run(host.edit_screen,true) and clips.motor.clips==moved)
	print("PASS Timeline selects keys on two tracks, rejects an overlapping move atomically, moves and deletes with distinct Undo actions")
	tree.quit()
