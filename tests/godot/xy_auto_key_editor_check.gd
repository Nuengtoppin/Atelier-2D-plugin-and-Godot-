@tool
extends RefCounted
const Frames=preload("xy_pin_check.gd")
const UI=preload("clip_library_check.gd")
const History=preload("native_history_check_helper.gd")

static func press(pad,position,down):
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	click.position=position
	click.pressed=down
	pad._gui_input(click)

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await Frames.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	host.focus(root.get_node("RightPupil"))
	host.workspace.desk.show_dock()
	var clips=host.clips
	assert(clips.open_timeline())
	await Frames.frames(tree)
	var motor=clips.motor
	var initial=motor.clips.duplicate(true)
	var pairs=host.workspace.desk.pairs
	var pad=pairs.widgets["@xy/gaze"].pad
	clips.seek(1.25)
	await Frames.frames(tree)
	var at=pad.screen(Vector2(0.6,0.35))
	assert(not clips.strip.auto_key_xy.button_pressed and pad.editable)
	press(pad,at,true)
	press(pad,at,false)
	assert(motor.clips==initial and not clips.parameter_preview.is_empty())
	await UI.activate(tree,clips.strip.auto_key_xy)
	assert(clips.strip.auto_key_xy.button_pressed)
	at=pad.screen(Vector2(0.72,0.55))
	press(pad,at,true)
	assert(motor.clips==initial)
	var lost=InputEventMouseMotion.new()
	lost.position=at
	pad._gui_input(lost)
	assert(pairs.drag.is_empty() and motor.clips==initial)
	press(pad,at,true)
	press(pad,at,false)
	await Frames.frames(tree)
	var authored=motor.clips
	var axes=authored.Look.channels.filter(func(ch):return str(ch.path) in ["GazeX","GazeY"] and ch.kind=="parameter")
	assert(axes.size()==2 and axes.all(func(ch):return ch["keys"].has(1.25)))
	clips.exit_timeline()
	assert(not clips.strip.auto_key_xy.button_pressed)
	assert(History.run(host.edit_screen) and motor.clips==initial)
	assert(History.run(host.edit_screen,true) and motor.clips==authored)
	print("PASS XY auto-key only commits both axes after release; lost release, Undo/Redo and preview-only defaults")
	tree.quit()
