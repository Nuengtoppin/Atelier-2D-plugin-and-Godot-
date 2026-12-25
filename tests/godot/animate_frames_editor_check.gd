@tool
extends RefCounted
const Test=preload("atelier_gizmos_check.gd")
const Wait=preload("edit21_inspector_check.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await Wait.frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,28)
	w.choose("pick")
	var studio=root.name=="Studio"
	h.focus(root.get_node("Знак") if studio else root.get_node("Знак").get_child(0))
	await Wait.frames(tree,15)
	w.choose("clips")
	await Wait.frames(tree,25)
	var ui=h.clips
	print("MOTION ",w.mode," ",ui.is_visible_in_tree()," tracks ",ui.lane.rows.size()," root ",h.rig.root," ",ui.selected)
	c.zoom=1.05
	c.offset=c.size*0.5-Vector2(320,180)*c.zoom
	w.update_view_label()
	c.queue_redraw()
	ui.seek(0)
	if studio:
		assert(ui.lane.rows.size()==7)
		ui.pick_row(1,0.0)
		await Test.shot(h,"Studio-Open")
		ui.frame_box.value=19
		await Wait.frames(tree,6)
		assert(root.get_node("Голова/Глаза/Открыты").modulate.a==0)
		assert(root.get_node("Голова/Глаза/Закрыты").modulate.a==1)
		assert(ui.channels.choices.selected==3)
		await Test.shot(h,"Studio-Blink")
		ui.channels.choices.select(2)
		ui.channels.write_key()
		await Wait.frames(tree,4)
		assert(root.get_node("Голова/Глаза/Прикрыты").modulate.a==1)
		var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
		history.undo()
		await Wait.frames(tree,4)
		ui.seek(0.75)
		assert(root.get_node("Голова/Глаза/Закрыты").modulate.a==1)
		h._apply_changes()
		await Wait.frames(tree,3)
		assert(root.get_node("Rig/Наклон").rotation==0 and root.get_node("Голова").rotation==0)
		print("PASS studio edit and undo")
		tree.quit()
		return
	await Test.shot(h,"Mole-Open")
	assert(ui.is_visible_in_tree() and ui.lane.rows.size()>=6)
	ui.frame_box.value=19
	await Wait.frames(tree,5)
	var eye=root.get_node("Очки/Glasses/Глаза").get_child(0)
	assert(eye.get_node("Зрачок").get_child(3).visible)
	await Test.shot(h,"Mole-Blink")
	ui.move_key(ui.entries.size(),0.5,0.625)
	await Wait.frames(tree,6)
	assert(ui.cel_clip().cels[0]["keys"][1].at==15)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	undo.undo()
	await Wait.frames(tree,6)
	assert(root.get_node("AtelierMotion").clips.Timeline.cels[0]["keys"][1].at==12)
	print("PASS editor frames and undo")
	if "--dialog-qa" in OS.get_cmdline_user_args():
		w.leave_motion()
		await Wait.frames(tree,6)
		var d=w.animate_dialog
		d.file_selected.emit(ProjectSettings.globalize_path("res://tests/animate/neutral_fixture.fla"))
		await Wait.frames(tree,12)
		assert(d.output!="" and d.report.visible)
		d.report.hide()
		d.report.confirmed.emit()
		for q in 140:
			await tree.process_frame
			var scene=EditorInterface.get_edited_scene_root()
			if scene and scene.scene_file_path==d.output:break
		assert(EditorInterface.get_edited_scene_root().get_node("BadgeDetail").get_child_count()>0)
		print("PASS import dialog, save to folder and open")
	tree.quit()
