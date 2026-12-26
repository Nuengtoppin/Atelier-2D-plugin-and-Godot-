@tool
extends RefCounted

const EditInput = preload("edit15_keys_check.gd")
const UI = preload("tie_workflow_integrated_check.gd")
const L = preload("res://addons/atelier/editor/localization.gd")
const Studio = "res://examples/Daisy/Studio.tscn"
const Actor = "res://examples/Daisy/Actor.tscn"

static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root(): break
	for i in 60: await tree.process_frame
	var fig = EditorInterface.get_edited_scene_root()
	if fig.scene_file_path == Studio:
		var daisy = fig.get_node("daisy/Daisy")
		var bone = fig.get_node("Skeleton2D/Bone_1/Bone_2")
		assert(daisy.get_node("Face").driver == bone and daisy.get_node("Crown").driver == bone)
		assert(daisy.get_node("Stalk").field.valid)
		assert(fig.get_node("AtelierMotion").clips.Daisy.actions.size() == 3)
		var mouth_art = daisy.get_node("Face/Mouth")
		if "--revise" in OS.get_cmdline_user_args():
			assert(FileAccess.file_exists("res://Blank.tscn"))
			await revise(h, mouth_art)
		if "--revised" in OS.get_cmdline_user_args():
			assert(is_equal_approx(mouth_art.parameters["@manual"].tracks.Mouth[100][1].y, 16.0))
			print("PASS Daisy saved corrective key reopened")
		print("PASS Daisy editor reopened Studio with rig and actions")
		tree.quit()
		return
	assert(fig.scene_file_path == "res://Blank.tscn" and fig.get_child_count() == 1)
	assert(not FileAccess.file_exists(Studio) and not FileAccess.file_exists(Actor))
	EditorInterface.set_main_screen_editor("2D")
	var w = h.workspace
	h.focus(fig)
	w.layers.show()
	var lib = w.library
	lib.dock.make_visible()
	UI.select_item(lib.source, 0)
	lib.search.text = "daisy.svg"
	lib.search.text_changed.emit(lib.search.text)
	assert(lib.list.item_count == 1)
	lib.list.select(0)
	lib.insert.pressed.emit()
	for i in 5: await tree.process_frame
	var flower = fig.get_node("daisy/Daisy")
	var face = flower.get_node("Face")
	var mouth = face.get_node("Mouth")
	var crown = flower.get_node("Crown")
	var stalk = flower.get_node("Stalk")
	var stem = stalk.get_node("Stem")
	h.focus(fig)
	w.run("chain")
	var r = h.rig
	UI.drag(h, r.canvas()*Vector2(210,375), r.canvas()*Vector2(210,260))
	UI.Check.click(h, r.canvas()*Vector2(210,130))
	assert(UI.key(h, KEY_ENTER))
	var tip = r.bones()[1]
	h.picking.select_nodes([face, crown])
	w.run("bind")
	UI.Check.click(h, UI.bone_point(h, tip))
	assert(face.driver == tip and crown.driver == tip)
	var history = h.get_undo_redo()
	var undo = history.get_history_undo_redo(history.get_object_history_id(fig))
	undo.undo()
	assert(face.driver == null and crown.driver == null)
	undo.redo()
	assert(face.driver == tip and crown.driver == tip)
	print("PASS Daisy library, chain and multi-bind undo/redo")
	h.focus(stalk)
	w.run("weights")
	var m = h.weights
	m.density.value = 15
	UI.press(m.panel, L.t("Автовеса"))
	assert(stalk.field.maps.size() == 2 and stem.skin_owner() == stalk)
	UI.select_item(m.channel, 0)
	m.radius.value = 32
	m.power.value = 60
	var old = stalk.skin_data.duplicate(true)
	var at = r.canvas()*Vector2(208,267)
	UI.drag(h, at, at+Vector2(0,8))
	assert(old != stalk.skin_data)
	w.run("pick")
	var base = UI.points(stem)
	UI.bone_pose(h, tip, 18)
	assert(base != UI.points(stem))
	UI.bone_pose(h, tip, 0)
	w.run("pick")
	print("PASS Daisy painted mesh follows the bend")
	h.focus(mouth)
	w.run("keys")
	var k = h.keys
	UI.select_item(k.source, k.source.item_count-1)
	k.title.text = "Smile"
	UI.press(k.panel, L.t("Назначить"))
	k.number.value = 100
	var center = UI.anchor(mouth, 1)
	UI.drag(h, center, center+mouth.get_viewport_transform().basis_xform(Vector2(0,11)))
	assert(k.keys().has(100))
	k.slider.value = 0
	k.edit.button_pressed = false
	w.run("pick")
	h.focus(crown)
	w.layers.run("warp")
	var wt = h.warp_tool
	assert(wt.valid() and wt.members.size() == 10)
	var grid = wt.points()
	wt.lock.button_pressed = false
	for i in grid.size():
		var radial = grid[i]-grid[4]
		if radial.length() > 0:
			UI.drag(h, grid[i], grid[i]+radial*0.16)
	assert(wt.warp.grid.delta[0].length() > 10 and wt.warp.grid.smooth)
	w.run("pick")
	print("PASS Daisy smile shape and shared smooth Warp")
	h.focus(fig)
	w.run("clips")
	var c = h.clips
	c.title.text = "Daisy"
	c.length.value = 1
	c.fps.value = 24
	UI.press(c, L.t("+ Клип"))
	var ch = c.channels
	UI.select_item(ch.kinds, ch.Types.NAMES.keys().find("rotation"))
	UI.select_item(ch.target, ch.paths.find(str(fig.get_path_to(tip))))
	for t in [0.0, 0.5, 23.0/24]:
		c.seconds.value = t
		ch.numeric.value = 18 if t == 0.5 else 0
		UI.press(ch, L.t("+ В кадр"))
	for node in [mouth, crown]:
		var idx = c.entries.find_custom(func(e): return e.node == node)
		assert(idx >= 0)
		UI.select_item(c.targets, idx)
		for t in [0.0, 0.5, 23.0/24]:
			c.seconds.value = t
			c.value.value = 100 if t == 0.5 else 0
			UI.press(c, L.t("+ Ключ"))
	var panel = c.game
	panel.show_game()
	for id in ["nod","smile","bloom"]:
		panel.rebuild("")
		panel.alias_box.text = id
		panel.fields[1].value = 24
		for option in panel.choices.get_children():
			var link = str(option.get_meta("link"))
			option.button_pressed = link.ends_with({"nod":":rotation","smile":"/manual","bloom":"/warp"}[id])
		panel.record()
		assert(c.motor.clips.Daisy.actions.has(id), panel.feedback.text)
	panel.release()
	c.stop()
	EditorInterface.save_scene_as(Studio, false)
	panel.build(Actor)
	panel.hide()
	assert(FileAccess.file_exists(Actor), panel.feedback.text)
	print("PASS Daisy saved and built three actions")
	tree.quit()

static func revise(h, mouth):
	var tree = h.get_tree()
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15: await tree.process_frame
	var screen = h.edit_screen
	assert(screen.active)
	screen.canvas.fit()
	h.focus(mouth)
	screen.choose("keys")
	var k = h.keys
	UI.select_item(k.source, k.source.item_count - 1)
	assert(k.bound() and k.title.text == "Smile")
	k.edit.button_pressed = true
	k.number.value = 100
	assert(k.editing() and is_equal_approx(k.keys()[100][1].y, 11.0))
	var p = k.xf() * mouth.anchors(k.shape)[1]
	EditInput.drag(screen.canvas, p, p + k.xf().basis_xform(Vector2(0, 5)))
	assert(is_equal_approx(k.keys()[100][1].y, 16.0))
	k.slider.value = 0
	k.edit.button_pressed = false
	screen.choose("pick")
	# The headless renderer has no thumbnail texture. Save to the same path.
	EditorInterface.save_scene_as(Studio, false)
	print("PASS Daisy Edit changed Smile from 11 to 16 and saved Studio")
