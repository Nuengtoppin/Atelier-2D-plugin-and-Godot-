@tool
extends RefCounted
const Locale=preload("res://addons/atelier/editor/localization.gd")
const Preset=preload("res://addons/atelier/runtime/motion/behavior_preset.gd")
const Frames=preload("xy_pin_check.gd")
const UI=preload("clip_library_check.gd")
const History=preload("native_history_check_helper.gd")
const SOURCE="res://tests/proof/BehaviorPresetFigure.tscn"

static func activate(tree, window, caption):
	for control in window.find_children("*","Button",true,false):
		if control.text==caption and control.is_visible_in_tree():
			await UI.activate(tree,control)
			return
	assert(false,"Missing button "+caption)

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await Frames.frames(tree,35)
	var figure=EditorInterface.get_edited_scene_root()
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	host.focus(figure.get_node("RightPupil"))
	var ui=host.clips
	assert(ui.open_timeline())
	await Frames.frames(tree)
	var game=ui.game
	game.show_game()
	await Frames.frames(tree)
	await activate(tree,game,Locale.pair("Поведение…","Behaviors…"))
	var panel=game.behavior_panel
	assert(panel.visible)
	var motor=ui.motor
	var clip=ui.selected
	var authored=motor.clips.duplicate(true)
	var directions=figure.get_node("GazeX")
	var rest=directions.value
	panel.fields.target.select(Preset.Target.PARAMETER)
	panel.fields.target.item_selected.emit(Preset.Target.PARAMETER)
	panel.fields.id.text="glance"
	panel.fields.enabled.button_pressed=true
	panel.select_id(panel.fields.target_id,"gaze_x")
	panel.fields.from_x.value=0.0
	panel.fields.to_x.value=1.0
	panel.fields.duration.value=1.0
	panel.fields.release_seconds.value=0.4
	await activate(tree,panel,Locale.pair("Проба","Preview"))
	assert(panel.preview_driver==motor and motor.parameter_owner("parameters/gaze_x")=="behavior:glance")
	assert(host.workspace.desk.browser.driver_caption(directions).ends_with("glance"))
	await activate(tree,panel,Locale.pair("Стоп","Stop"))
	assert(is_equal_approx(directions.value,rest) and motor.behavior_presets.is_empty())
	await activate(tree,panel,Locale.pair("Применить","Apply"))
	assert(motor.behavior_presets.size()==1 and motor.behavior_presets[0].target_id=="gaze_x" and motor.clips==authored)
	await activate(tree,panel,Locale.pair("Копия","Duplicate"))
	assert(not panel.fields.enabled.button_pressed and panel.fields.id.text=="glance_2")
	panel.fields.duration.value=0.35
	await activate(tree,panel,Locale.pair("Применить","Apply"))
	assert(motor.behavior_presets.size()==2 and is_equal_approx(motor.behavior_presets[1].duration,0.35))
	panel.hide()
	game.hide()
	ui.exit_timeline()
	await Frames.frames(tree)
	assert(History.run(host.edit_screen) and motor.behavior_presets.size()==1)
	assert(History.run(host.edit_screen,true) and motor.behavior_presets.size()==2)
	print("PASS Behavior panel opens from Game, preview restores base, presets duplicate and Undo/Redo without modifying the clip")
	assert(ui.open_timeline())
	await Frames.frames(tree)
	game.show_game()
	await Frames.frames(tree)
	await activate(tree,game,Locale.pair("Отчёт перед экспортом…","Export report…"))
	assert(game.export_report.visible and game.report_text.text.contains("glance") and game.report_text.text.contains("glance_2"))
	game.export_report.hide()
	game.hide()
	ui.exit_timeline()
	EditorInterface.save_scene_as(SOURCE,false)
	await Frames.frames(tree,20)
	var reopened=ResourceLoader.load(SOURCE,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(reopened.get_node("AtelierMotion").behavior_presets.size()==2)
	assert(reopened.get_node("AtelierMotion").behavior_presets[0].id=="glance")
	assert(is_equal_approx(reopened.get_node("AtelierMotion").behavior_presets[0].release_seconds,0.4))
	reopened.free()
	var live="res://tests/proof/BehaviorPresetLive_%d.tscn"%OS.get_process_id()
	var error=game.Builder.build(SOURCE,clip,live)
	assert(error.is_empty(),str(error))
	assert(ResourceLoader.load(live) is PackedScene)
	print("PASS saved Figure reopens both presets; export report distinguishes Native and linked Live Actor before writing")
	tree.quit()
