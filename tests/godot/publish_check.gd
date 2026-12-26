@tool
extends RefCounted
const UI=preload("edit20_palette_check.gd")
const L10n=preload("res://addons/atelier/editor/localization.gd")
const BASE="res://examples/Look/PublishTest"
static func publish(tree,ui):
	var button
	for item in ui.strip.header.get_children():
		if item is Button and item.text==L10n.t("В игру…"):button=item
	await UI.click_button(tree,button)
	var panel=ui.game
	assert(panel.visible and panel.publish_button.is_visible_in_tree())
	var event=InputEventMouseButton.new()
	event.position=panel.publish_button.get_global_rect().get_center()
	var target=tree.root if panel.is_embedded() else panel
	if panel.is_embedded():event.position+=Vector2(panel.position)
	var motion=InputEventMouseMotion.new()
	motion.position=event.position
	target.push_input(motion,true)
	await tree.process_frame
	assert(panel.gui_get_hovered_control()==panel.publish_button)
	event.button_index=MOUSE_BUTTON_LEFT
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	event.pressed=true
	target.push_input(event,true)
	await tree.process_frame
	event.pressed=false
	event.button_mask=0
	target.push_input(event,true)
	await UI.frames(tree,12)
	print(panel.feedback.text)
	assert("Animations.tres" in panel.feedback.text)
	assert(panel.publish_result.visible and panel.publish_result.dialog_text==panel.feedback.text)
	panel.publish_result.hide()
	await UI.frames(tree)
	if not ui.is_visible_in_tree():
		ui.host.edit_screen.choose("clips")
		await UI.frames(tree,20)
	return ResourceLoader.load(BASE+"Animations.tres","",ResourceLoader.CACHE_MODE_IGNORE)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var figure=EditorInterface.get_edited_scene_root()
	EditorInterface.save_scene_as(BASE+".tscn",false)
	await UI.frames(tree)
	h.focus(figure.get_node("RightPupil"))
	h.edit_screen.choose("clips")
	await UI.frames(tree,25)
	var ui=h.clips
	assert(ui.selected=="Look")
	var lib=await publish(tree,ui)
	assert(lib.has_animation("Look") and lib.has_animation("RESET"))
	var original=FileAccess.get_sha256(BASE+"Native.tscn")
	assert(original!="")
	print("PASS Game dialog publishes linked native Actor and named Look")
	var clips=ui.motor.clips.duplicate(true)
	var other=clips.Look.duplicate(true)
	other.erase("actions")
	other.channels=[other.channels[2]]
	other.channels[0]["keys"]={0.0:0.4,1.0:0.8,3.0:0.0}
	clips.Other=other
	ui.selected="Other"
	ui.commit(clips,"Variant")
	await UI.frames(tree)
	lib=await publish(tree,ui)
	assert(lib.get_animation_list().size()==3 and lib.get_animation("Other").track_get_path(0)==NodePath(".:parameters/gaze_x"))
	print("PASS second named variant without actions uses the same source ID")
	clips=ui.motor.clips.duplicate(true)
	clips.Other.channels[0]["keys"][1.0]=1.0
	ui.commit(clips,"Update")
	await UI.frames(tree)
	lib=await publish(tree,ui)
	assert(lib.get_animation("Other").track_get_key_value(0,1)==1.0)
	assert(lib.get_animation("Look").track_get_key_value(2,1)==0.0)
	assert(FileAccess.get_sha256(BASE+"Native.tscn")==original)
	print("PASS updating Other preserves Look and leaves native scene byte-identical")
	h.edit_screen.leave_motion()
	await UI.frames(tree)
	var art=figure.get_node("LeftPupil")
	var shapes=art.parameters.duplicate(true)
	for points in shapes.gaze_x.tracks.values():
		for k in points:
			if k>0:
				for i in points[k].size():points[k][i].x+=8
	art.parameters=shapes
	EditorInterface.save_scene_as(BASE+".tscn",false)
	await UI.frames(tree)
	tree.quit()
