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
	var scene=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,30)
	w.choose("pick")
	h.focus(scene.get_node("Знак"))
	await Wait.frames(tree,12)
	w.choose("clips")
	await Wait.frames(tree,24)
	var ui=h.clips
	c.zoom=1.05
	c.offset=c.size*Vector2(0.35,0.5)-Vector2(320,180)*c.zoom
	w.update_view_label()
	ui.game.show_game()
	await Wait.frames(tree,8)
	var panel=ui.game
	assert(panel.visible and panel.existing.item_count==4)
	panel.rebuild("lamp")
	panel.cursor.value=84
	await Wait.frames(tree,8)
	assert(is_equal_approx(scene.get_node("Голова/Фонарь").driven.manual,84))
	await Test.shot(h,"Game-Panel")
	panel.release()
	panel.fields[3].value=200
	panel.record()
	assert(ui.motor.clips.Studio.actions.lamp.hi==200)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	undo.undo()
	await Wait.frames(tree,4)
	assert(ui.motor.clips.Studio.actions.lamp.hi==100)
	panel.rebuild("blink")
	panel.erase()
	panel.rebuild("")
	panel.alias_box.text="eye"
	panel.fields[0].value=16
	panel.fields[1].value=25
	for b in panel.choices.get_children():
		if str(b.get_meta("link")).ends_with(":drawing"):b.button_pressed=true
	panel.record()
	assert(ui.motor.clips.Studio.actions.has("eye"))
	panel.cursor.value=50
	assert(scene.get_node("Голова/Глаза/Закрыты").modulate.a==1)
	undo.undo()
	undo.undo()
	await Wait.frames(tree,4)
	assert(ui.motor.clips.Studio.actions.has("blink") and not ui.motor.clips.Studio.actions.has("eye"))
	if "--build-test" in OS.get_cmdline_user_args():
		panel.rebuild("lamp")
		panel.build("res://examples/Mole/Copy.tscn")
		await Wait.frames(tree,5)
		var a=load("res://examples/Mole/Copy.tscn").instantiate()
		tree.root.add_child(a)
		assert(a.controls().size()==3)
		assert(a.get_property_list().any(func(p):return str(p.name)=="game/lamp/value"))
		a.set("game/lamp/value",31.0)
		a.set("game/lamp/hold",true)
		assert(a.initial.lamp.value==31.0 and a.initial.lamp.enabled)
		var packed=PackedScene.new()
		assert(packed.pack(a)==OK)
		var reopened=packed.instantiate()
		assert(reopened.initial.lamp.value==31.0)
		reopened.free()
		a.free()
		print("PASS editor build and inspector save")
	panel.hide()
	print("PASS game panel create, edit, preview, release, remove, undo")
	tree.quit()
