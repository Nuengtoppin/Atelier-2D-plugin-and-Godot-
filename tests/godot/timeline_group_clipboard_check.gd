@tool
extends RefCounted
const UI=preload("revision_c_motion_report_check.gd")
const Frames=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const Locale=preload("res://addons/atelier/runtime/localization.gd")

static func click(lane, position, shift=false):
	UI.point(lane,position,true,shift)
	UI.point(lane,position,false,shift)

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await Frames.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var figure=EditorInterface.get_edited_scene_root()
	host.focus(figure.get_node("RightPupil"))
	var clips=host.clips
	assert(clips.open_timeline())
	await Frames.frames(tree)
	var data=clips.motor.clips.duplicate(true)
	var head_x=data.Look.channels[0]
	var head_y=data.Look.channels[1]
	var curve=Curve.new()
	curve.add_point(Vector2.ZERO)
	curve.add_point(Vector2(0.3,0.8))
	curve.add_point(Vector2.ONE)
	head_x.transitions={0.0:curve}
	head_x["keys"][0.375]=-19
	head_y["keys"][0.125]=11
	var to_y={"kind":"parameter","path":"HeadY","label":"Target Y","keys":{1.625:13}}
	var to_x={"kind":"parameter","path":"HeadX","label":"Target X","keys":{3.0:5}}
	data.Paste={"duration":4.0,"fps":10.0,"frames":40,"tracks":{},"channels":[to_y,to_x]}
	data.Missing={"duration":4.0,"fps":10.0,"frames":40,"tracks":{},"channels":[to_x]}
	clips.commit(data,"QA setup")
	await Frames.frames(tree)
	var lane=clips.lane
	var first=clips.extra_start()
	click(lane,Vector2(lane.xpos(0),lane.center_y(first)))
	click(lane,Vector2(lane.xpos(0.375),lane.center_y(first)),true)
	click(lane,Vector2(lane.xpos(0.125),lane.center_y(first+1)),true)
	assert(lane.key_selection.size()==2)
	UI.shortcut(lane,KEY_C,true)
	var original=clips.motor.clips.duplicate(true)
	var dialog=clips.channels.clipboard_error
	clips.restore_clip(figure,"Missing")
	click(lane,Vector2(lane.xpos(0.5),12))
	assert(lane.key_selection.is_empty())
	UI.shortcut(lane,KEY_V,true)
	assert(dialog.visible and "HeadY" in dialog.dialog_text and clips.motor.clips==original)
	assert(dialog.title==("Вставка ключей отменена" if Locale.is_russian() else "Key paste cancelled"))
	dialog.hide()
	await Frames.frames(tree)
	print("PASS Clipboard routes a cross-clip paste after the selection clears and reports a missing match in ",TranslationServer.get_tool_locale())

	clips.restore_clip(figure,"Paste")
	click(lane,Vector2(lane.xpos(1.5),12))
	UI.shortcut(lane,KEY_V,true)
	assert(dialog.visible and "Target Y" in dialog.dialog_text and "1.625" in dialog.dialog_text and clips.motor.clips==original,str([lane.playhead,dialog.visible,dialog.dialog_text,clips.motor.clips.Paste.channels]))
	dialog.hide()
	await Frames.frames(tree)
	click(lane,Vector2(lane.xpos(3.9),12))
	UI.shortcut(lane,KEY_V,true)
	assert(dialog.visible and "Target X" in dialog.dialog_text and clips.motor.clips==original)
	dialog.hide()
	await Frames.frames(tree)
	print("PASS A collision on the second mapped track or an out-of-range key rejects all changes")

	click(lane,Vector2(lane.xpos(0.5),12))
	UI.shortcut(lane,KEY_V,true)
	assert(not dialog.visible,dialog.dialog_text)
	var result=clips.motor.clips
	var pasted_x=result.Paste.channels[1]
	assert(pasted_x["keys"]=={0.5:0,0.875:-19,3.0:5},str(pasted_x["keys"]))
	assert(result.Paste.channels[0]["keys"]=={0.625:11,1.625:13})
	assert(result.Look==original.Look and lane.key_selection.size()==2)
	var pasted_curve=pasted_x.transitions[0.5]
	assert(pasted_curve!=curve and is_equal_approx(pasted_curve.sample(0.3),curve.sample(0.3)))
	print("PASS Reordered tracks match by path and type, preserve sub-frame offsets at different FPS and duplicate Curve resources")

	clips.exit_timeline()
	assert(History.run(host.edit_screen) and clips.motor.clips==original)
	assert(History.run(host.edit_screen,true) and clips.motor.clips==result)
	print("PASS One editor Undo/Redo restores the entire paste")
	EditorInterface.save_scene_as("res://GroupClipboardProof.tscn",false)
	assert(FileAccess.file_exists("res://GroupClipboardProof.tscn"))
	tree.quit()
