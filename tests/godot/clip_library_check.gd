@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const Types=preload("res://addons/atelier/runtime/motion/channels.gd")

static func activate(tree,button):
	await UI.frames(tree,5)
	assert(button.is_visible_in_tree() and not button.disabled)
	button.grab_focus()
	var event=InputEventAction.new()
	event.action="ui_accept"
	event.pressed=true
	button.get_viewport().push_input(event,true)
	await tree.process_frame
	event.pressed=false
	button.get_viewport().push_input(event,true)
	await UI.frames(tree,5)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var fig=EditorInterface.get_edited_scene_root()
	var src=fig.get_node("GazeX")
	var c=h.clips
	var d=h.workspace.desk
	var lib=c.library
	var ch=c.channels
	var graph=ch.graph
	h.focus(fig.get_node("RightPupil"))
	d.show_dock()
	await UI.frames(tree,18)
	d.shared_command(3,src)
	await UI.frames(tree)
	assert(lib.visible and lib.uses.has("Look") and lib.buttons.add.disabled)
	await activate(tree,lib.buttons.open)
	assert(not lib.visible and c.selected=="Look" and ch.paths[ch.target.selected]=="GazeX")
	d.shared_command(3,src)
	await UI.frames(tree)
	lib.name_field.text="Slow"
	lib.duration.value=2
	await activate(tree,lib.buttons.new)
	assert(c.selected=="Slow" and not ch.clip().has("channels"))
	assert(ch.paths[ch.target.selected]=="GazeX")
	c.strip.track_types.show_popup()
	await UI.frames(tree,5)
	var types=c.strip.track_types.get_popup()
	assert(types.visible and types.item_count==Types.NAMES.size()+3)
	types.id_pressed.emit(Types.NAMES.keys().find("parameter"))
	types.hide()
	assert(c.strip.current=="channel" and ch.paths[ch.target.selected]=="GazeX")
	print("PASS Animate offers existing uses and a blank clip")
	for t in [0.0,1.0,1.5]:
		c.seek(t)
		ch.numeric.value=1 if t==1.0 else 0
		ch.write_key()
	c.seek(0.5)
	assert(is_equal_approx(src.value,0.5))
	var original=ch.clip().duplicate(true)
	lib.open_library()
	lib.name_field.text="Quick"
	await activate(tree,lib.buttons.copy)
	assert(c.selected=="Quick")
	ch.move(0,1.0,0.5)
	assert(c.motor.clips.Slow==original)
	ch.pick(0,0.25)
	await activate(tree,ch.graph_button)
	assert(graph.visible)
	graph.shape_menu.item_selected.emit(2)
	await activate(tree,graph.get_ok_button())
	assert(is_equal_approx(src.value,0.25))
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(fig))
	undo.undo()
	c.seek(0.25)
	assert(is_equal_approx(src.value,0.5))
	undo.redo()
	c.seek(0.25)
	assert(is_equal_approx(src.value,0.25))
	print("PASS independent Quick key move, ease in, Undo/Redo")
	lib.open_library()
	lib.name_field.text="Pause"
	await activate(tree,lib.buttons.copy)
	ch.pick(0,0.1)
	await activate(tree,ch.graph_button)
	graph.shape_menu.item_selected.emit(1)
	graph.segment.item_selected.emit(1)
	graph.shape_menu.item_selected.emit(5)
	await UI.frames(tree,6)
	var point=InputEventMouseButton.new()
	point.position=graph.screen(Vector2(0.5,0.2))
	point.button_index=MOUSE_BUTTON_LEFT
	point.pressed=true
	graph.graph.gui_input.emit(point)
	await activate(tree,graph.get_ok_button())
	lib.open_library()
	lib.duration.value=2.5
	lib.fps.value=30
	await activate(tree,lib.buttons.resize)
	assert(ch.clip().fps==30 and ch.clip().frames==75)
	c.motor.autoplay="Pause"
	c.motor.motors["probe/axis_x/Pause"]={"kind":"axis_x","clip":"Pause","id":"probe","label":"Pause · X"}
	lib.name_field.text="Hold"
	await activate(tree,lib.buttons.rename)
	assert(c.motor.autoplay=="Hold" and c.selected=="Hold" and not c.motor.clips.has("Pause"))
	undo.undo()
	assert(c.motor.autoplay=="Pause" and c.selected=="Pause")
	assert(c.motor.motors["probe/axis_x/Pause"].clip=="Pause")
	undo.redo()
	assert(c.motor.autoplay=="Hold" and c.selected=="Hold")
	assert(c.motor.motors["probe/axis_x/Hold"].clip=="Hold")
	c.motor.motors.erase("probe/axis_x/Hold")
	print("PASS duration, FPS, autoplay and motor retarget and undo")
	c.seek(0.25)
	assert(src.value==0)
	c.seek(0.5)
	assert(src.value==1)
	c.seek(1.0)
	assert(is_equal_approx(src.value,0.2))
	c.stop()
	c.play(1)
	c.motor._process(0.25)
	c.pause()
	var paused=src.value
	c.motor._process(0.6)
	assert(src.value==paused and paused==0)
	c.stop()
	print("PASS Hold, custom Curve, rename, playback and pause")
	lib.open_library()
	lib.search.text="Qui"
	lib.search.text_changed.emit("Qui")
	assert(lib.clips.item_count==1 and lib.selected()=="Quick")
	await activate(tree,lib.buttons.delete)
	assert(lib.confirm.visible and c.motor.clips.has("Quick"))
	await activate(tree,lib.confirm.get_ok_button())
	assert(not c.motor.clips.has("Quick"))
	lib.hide()
	undo.undo()
	assert(c.motor.clips.has("Quick") and c.motor.clips.Slow==original)
	var file="res://tests/proof/ClipLibrary.tscn"
	EditorInterface.save_scene_as(file,false)
	await UI.frames(tree,12)
	var reopened=ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var bank=reopened.get_node("AtelierMotion").clips
	for key in ["Slow","Quick","Hold"]:
		assert(is_equal_approx(Types.sample(bank[key].channels[0],0.25),{"Slow":0.25,"Quick":0.25,"Hold":0.0}[key]))
	assert(is_equal_approx(Types.sample(bank.Hold.channels[0],1.0),0.2))
	reopened.free()
	print("PASS filter, delete warning, undo and saved Figure reopen")
	h.edit_screen.leave_motion()
	h.focus(fig.get_node("RightPupil"))
	var assets=h.workspace.library
	assets.dock.make_visible()
	assets.source.select(assets.CLIPS)
	assets.search.text="Quick"
	assets.rebuild()
	assert(assets.list.item_count==1 and assets.payload_for(0)==null)
	await activate(tree,assets.insert)
	assert(c.selected=="Quick" and h.edit_screen.motion_visible())
	h.edit_screen.leave_motion()
	d.shared_command(6,src)
	await UI.frames(tree,8)
	assets.dock.make_visible()
	assets.source.select(assets.PRESETS)
	assets.source.item_selected.emit(assets.PRESETS)
	assert(assets.list.item_count==4 and assets.list.get_item_icon(2))
	assets.list.select(2)
	assets.list.item_selected.emit(2)
	await activate(tree,assets.insert)
	assert(h.motors.settings().curve=="pulse")
	print("PASS library clip activation and motor preset preview")
	tree.quit()
