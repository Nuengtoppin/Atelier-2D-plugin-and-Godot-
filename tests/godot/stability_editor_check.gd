@tool
extends RefCounted

const Wait=preload("edit21_inspector_check.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await Wait.frames(tree,60)
	var scene=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,24)
	var rig=scene.get_node("Rig")
	var eyes=scene.get_node("Голова/Глаза")
	var variant=eyes.get_node("Закрыты")
	var ctrl=scene.get_node("AtelierMotion")
	# The Scene dock otherwise treats Figure-relative channels as invalid
	# NodePaths owned by the controller when a node in the tree is renamed.
	for channel in ctrl.clips.Studio.channels:
		assert(channel.path is String and scene.has_node(channel.path))
	h.focus(scene.get_node("Знак"))
	await Wait.frames(tree,10)
	assert(h.rig.root==scene and h.rig.bones().size()==1)
	assert(not w.modes.pose.disabled and not w.modes.chain.disabled)
	w.choose("pose")
	await Wait.frames(tree,5)
	assert(h.rig.numeric_bones.has(rig.get_child(0)))
	print("PASS named Rig in Studio, enabled tools and pose selector")
	w.choose("pick")
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	h.change(variant,"name",variant.name,&"Сон","Rename variant")
	h.change(eyes,"name",eyes.name,&"Веки","Rename folder")
	assert(ctrl.clips.Studio.channels.all(func(row):return row.path is String and scene.has_node(row.path)))
	assert(ctrl.seek("Studio",0.75) and ctrl.message=="" and variant.modulate.a==1)
	assert(ctrl.set_parameter("blink",50) and variant.modulate.a==1)
	ctrl.stop()
	undo.undo()
	undo.undo()
	assert(scene.has_node("Голова/Глаза/Закрыты") and ctrl.open("Studio") and ctrl.message=="")
	ctrl.stop()
	undo.redo()
	undo.redo()
	assert(scene.has_node("Голова/Веки/Сон") and ctrl.open("Studio") and ctrl.message=="")
	ctrl.stop()
	undo.undo()
	undo.undo()
	print("PASS editor rename, blink, Undo and Redo")
	var tie=load("res://examples/Tie/Tie.tscn").instantiate()
	tree.root.add_child(tie)
	var fig=tie.get_node("Figure")
	var issues=h.tree_tools.audit(fig)
	print("Audit: ",issues)
	assert(not issues.any(func(s):return "Растяжение галстука" in s))
	var shared=fig.get_node("Растяжение галстука")
	shared.remove_meta("atelier_bone_id")
	assert(h.tree_tools.audit(fig).any(func(s):return "Растяжение галстука" in s))
	tie.free()
	print("PASS valid shared parameter recognized, missing source detected")
	tree.quit()
