@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const UI=preload("effect_context_check.gd")
const Bank=preload("res://addons/atelier/runtime/motion/motor_bank.gd")
const Controller=preload("res://addons/atelier/runtime/motion/controller.gd")

static func shot(a):
	a.refresh_values()
	var s=a.document.shapes[0]
	return [a.contour(s),a.anchors(s),s.point_ids.duplicate(),a.parameter_value("warp",100)]

static func drag(c,p,q,shift=false):
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true,shift)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,false,shift)

static func target(panel,space):
	for i in panel.entries.size():
		if panel.entries[i].kind=="warp" and panel.entries[i].node==space:return i
	assert(false,"Warp not offered")
	return -1

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	var lib=h.workspace.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":lib.list.select(i);break
	lib.insert.pressed.emit()
	var figure=h.rig.root
	var blade=h.chosen.get_node("Tie/Blade")
	var silk=blade.get_node("Silk")
	var light=blade.get_node("Light")
	h.focus(blade)
	w.choose("warp")
	var warp=h.warp_tool
	drag(c,warp.points()[4],warp.points()[4]+Vector2(12,-7))
	var grid=silk.warp.grid.duplicate(true)
	var doc=silk.document
	var base=shot(silk)
	w.choose("pick")
	h.focus(silk)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	w.modes.motors.pressed.emit()
	await tree.process_frame
	var m=h.motors
	assert(w.mode=="motors" and m.is_visible_in_tree() and w.locked and w.end_motion_button.visible)
	var mi=target(m,blade)
	UI.choose(m.names,mi)
	m.low.value=0
	m.high.value=100
	m.seconds.value=2
	UI.choose(m.curve,Bank.CURVES.keys().find("linear"))
	UI.press(m,LocaleText.t("Назначить"))
	assert(m.owner_motor and m.owner_motor.motors.size()==1)
	var owner=m.owner_motor
	var key=m.entries[m.picked].key
	assert(owner.motors[key].curve=="linear")
	UI.press(m,LocaleText.t("Кривая…"))
	await tree.process_frame
	await tree.process_frame
	var graph=m.graph
	assert(graph.visible and graph.path.point_count==2)
	var pt=graph.screen(Vector2(0.5,0.25))
	var e=InputEventMouseButton.new()
	e.position=pt
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	graph.graph.gui_input.emit(e)
	e.pressed=false
	graph.graph.gui_input.emit(e)
	assert(graph.path.point_count==3 and owner.motors[key].curve=="linear")
	graph.confirmed.emit()
	graph.hide()
	assert(owner.motors[key].curve=="custom" and owner.motors[key].path.point_count==3)
	h.clips.pad.enabled=true
	c.queue_redraw()
	for i in 3:await tree.process_frame
	var pad=h.clips.pad
	assert(pad.active() and pad.slider_view() and pad.square.has_area())
	var version=undo.get_version()
	drag(c,pad.square.position+Vector2(pad.square.size.x*0.25,20),pad.square.position+Vector2(pad.square.size.x*0.5,20))
	assert(is_equal_approx(m.preview.bank.phase(m.entries[m.picked].uid),0.5))
	assert(is_equal_approx(silk.parameter_value("warp",100),25.0))
	assert(shot(silk)!=base and silk.document==doc and silk.warp.grid==grid and undo.get_version()==version)
	UI.press(w.toolbar_view.sections.motors,LocaleText.t("▶  Пуск"))
	assert(m.preview.bank.states[m.entries[m.picked].uid].playing)
	UI.press(w.toolbar_view.sections.motors,LocaleText.t("Пауза"))
	assert(not m.preview.bank.states[m.entries[m.picked].uid].playing)
	w.end_motion_button.pressed.emit()
	assert(not w.motion_visible() and not is_instance_valid(m.preview) and silk.driven.is_empty() and shot(silk)==base)
	print("PASS Edit16: actual Motor assignment, curve graph point, Edit phase drag, play/pause, return-to-rest without preview history")

	EditorInterface.set_main_screen_editor("2D")
	await tree.process_frame
	NativeHistory.native(w)
	h.history_changed()
	assert(owner.motors[key].curve=="linear")
	EditorInterface.set_main_screen_editor("Edit")
	await tree.process_frame
	NativeHistory.run(w,true)
	assert(owner.motors[key].curve=="custom" and owner.motors[key].path.point_count==3)
	print("PASS Edit16: native Undo / Edit Redo shares persistent custom motor data")

	w.modes.clips.pressed.emit()
	await tree.process_frame
	var clips=h.clips
	assert(w.mode=="clips" and clips.is_visible_in_tree())
	clips.title.text="Time Tie"
	clips.length.value=2
	UI.press(clips,LocaleText.t("+ Клип"))
	var ci=target(clips,blade)
	UI.choose(clips.targets,ci)
	clips.seconds.value=0
	clips.value.value=0
	UI.press(clips,LocaleText.t("+ Ключ"))
	clips.seconds.value=1
	clips.value.value=100
	UI.press(clips,LocaleText.t("+ Ключ"))
	assert(clips.track().samples=={0.0:0.0,1.0:100.0} and w.locked,str([clips.track(),w.locked]))
	for i in 3:await tree.process_frame
	var lane=clips.lane
	assert(lane.rows[ci].marks.size()==2)
	var pos=Vector2(lane.key_x(ci,1.0),lane.center_y(ci))
	var dest=Vector2(lane.key_x(ci,1.5),pos.y)
	drag(lane,pos,dest)
	assert(clips.track().samples=={0.0:0.0,1.5:100.0})
	I.click(lane,Vector2(lane.xpos(0.75),14*lane.sc))
	assert(is_equal_approx(clips.seconds.value,0.75) and is_equal_approx(silk.parameter_value("warp",100),50))
	var cases={}
	for t in [0.0,0.5,0.75,1.5]:
		clips.timeline.value=t
		cases[t]=[shot(silk),shot(light)]
	UI.press(w.toolbar_view.sections.clips,"▶")
	assert(owner.player.clocks.main.playing)
	UI.press(w.toolbar_view.sections.clips,LocaleText.t("Пауза"))
	assert(not owner.player.clocks.main.playing)
	assert(silk.document==doc and silk.warp.grid==grid)
	print("PASS Edit16: actual timed keys, track diamond drag, track scrub and play/pause use shared controller")

	# Existing baker through the same export dialog. Nothing baked into source.
	clips.fps.value=4
	clips.export_button.pressed.emit()
	assert(clips.destination.visible)
	clips.destination.file_selected.emit("res://tests/proof/Edit16TimeBaked.scn")
	clips.destination.hide()
	for i in 120:
		await tree.process_frame
		if not clips.exporting:break
	assert(not clips.exporting and ResourceLoader.exists("res://tests/proof/Edit16TimeBaked.scn"),clips.status.text)
	assert(silk.document==doc and silk.warp.grid==grid)
	print("PASS Edit16: same time-only baker through export dialog, source untouched")
	w.end_motion_button.pressed.emit()
	assert(shot(silk)==base and owner.player==null)
	w.modes.clips.pressed.emit()
	await tree.process_frame
	clips.title.text="XY Tie"
	clips.length.value=2
	UI.press(clips,LocaleText.t("+ Клип"))
	UI.choose(clips.targets,target(clips,blade))
	clips.value.value=50
	UI.press(clips,LocaleText.t("Сетка 3×3"))
	assert(clips.track().source=="xy" and clips.track().samples.size()==9)
	clips.value.value=15
	UI.press(clips,LocaleText.t("+ Ключ"))
	c.queue_redraw()
	for i in 4:await tree.process_frame
	assert(w.mode=="xy" and pad.active() and not pad.slider_view())
	# The old tall shell accidentally hid the actual small-canvas bug: do
	# not accept stale coordinates from the previous motor slider overlay.
	assert(pad.sc>=0.28 and Rect2(Vector2.ZERO,c.size).encloses(pad.panel) and pad.panel.encloses(pad.square))
	drag(c,pad.screen(Vector2(0.35,0.35)),pad.screen(Vector2(1,1)))
	assert(Vector2(clips.x.value,clips.y.value)==Vector2(100,100))
	clips.value.value=90
	UI.press(clips,LocaleText.t("+ Ключ"))
	var xy_cases={}
	for q in [Vector2(0,0),Vector2(50,50),Vector2(100,100)]:
		for i in 2:await tree.process_frame
		I.click(c,pad.screen(q/100))
		xy_cases[q]=[shot(silk),shot(light)]
	assert(xy_cases[Vector2(0,0)][0][3]==15 and xy_cases[Vector2(100,100)][0][3]==90)
	assert(silk.document==doc and silk.warp.grid==grid)
	var xy_data=owner.clips.duplicate(true)
	clips.fps.value=4
	clips.export_button.pressed.emit()
	clips.destination.file_selected.emit("res://tests/proof/Edit16XYRejected.scn")
	clips.destination.hide()
	for i in 80:
		await tree.process_frame
		if not clips.exporting:break
	assert(not ResourceLoader.exists("res://tests/proof/Edit16XYRejected.scn") and owner.clips==xy_data)
	assert(clips.status.text.contains("XY"))
	print("PASS Edit16: actual XY cursor, 3×3 property samples and live interpolation; baker refuses XY without a write")

	# A scrubbed preview must not remain active after save or screen change.
	c.queue_redraw()
	await tree.process_frame
	I.mouse(c,pad.screen(Vector2(0.2,0.2)),MOUSE_BUTTON_LEFT,true)
	assert(pad.drag!="")
	I.motion(c,pad.screen(Vector2(0.4,0.4)),0)
	assert(pad.drag=="" and owner.clips==xy_data)
	EditorInterface.save_scene_as("res://tests/proof/Edit16Motion.tscn",false)
	# Save clears transient data but must preserve the artist's Motion workspace.
	assert(w.motion_visible() and owner.player==null and silk.driven.is_empty() and shot(silk)==base)
	w.end_motion_button.pressed.emit()
	assert(not w.motion_visible() and not w.locked)
	assert(owner.clips==xy_data and silk.document==doc and silk.warp.grid==grid)
	# User-visible layer lock blocks assignment to any protected branch.
	var layers=h.workspace.layers
	layers.show()
	for i in 3:await tree.process_frame
	assert(layers.items.has(silk))
	layers.on_layer_button(layers.items[silk],1,1,MOUSE_BUTTON_LEFT)
	assert(layers.effective_locked(silk))
	w.refresh()
	assert(w.modes.motors.disabled and w.modes.clips.disabled and w.modes.xy.disabled)
	w.choose("motors")
	assert(not w.motion_visible() and owner.clips==xy_data)
	layers.on_layer_button(layers.items[silk],1,1,MOUSE_BUTTON_LEFT)
	h.focus(silk)
	w.refresh()
	assert(not layers.effective_locked(silk))
	w.modes.xy.pressed.emit()
	for i in 3:await tree.process_frame
	assert(w.mode=="xy" and pad.active() and clips.track().source=="xy")
	var before_guard=undo.get_version()
	layers.on_layer_button(layers.items[silk],1,1,MOUSE_BUTTON_LEFT)
	assert(not layers.effective_locked(silk) and undo.get_version()==before_guard)
	# Escape exits motion without touching authored clips.
	R.key(c,KEY_ESCAPE)
	assert(not w.motion_visible() and owner.player==null and owner.clips==xy_data and shot(silk)==base)
	print("PASS Edit16: actual artist lock guard, explicit XY main-screen mode, blocked lock while previewing, Escape returns safely")
	var motor_cases={}
	w.modes.motors.pressed.emit()
	await tree.process_frame
	UI.choose(m.names,target(m,blade))
	for phase in [0.0,0.5,1.0]:
		m.phase.value=0.1 if phase==m.phase.value else phase
		m.phase.value=phase
		motor_cases[phase]=[shot(silk),shot(light)]
	EditorInterface.set_main_screen_editor("2D")
	await tree.process_frame
	assert(not is_instance_valid(m.preview) and silk.driven.is_empty() and shot(silk)==base)
	print("PASS Edit16: lost mouse release, save and screen switch cancel transient preview; committed motion survives")

	var path=str(root.get_path_to(owner))
	var paths=[str(root.get_path_to(silk)),str(root.get_path_to(light))]
	var file=FileAccess.open("res://tests/proof/Edit16Parity.bin",FileAccess.WRITE)
	file.store_var({"scene":"res://tests/proof/Edit16Motion.tscn","owner":path,"paths":paths,"time":cases,"xy":xy_cases,"motor":motor_cases,"key":key})
	file.close()
	EditorInterface.open_scene_from_path("res://tests/proof/Edit16Motion.tscn")
	for i in 25:await tree.process_frame
	var re=EditorInterface.get_edited_scene_root()
	var rc=re.get_node(path)
	assert(rc.motors[key].curve=="custom" and rc.clips.keys().size()==2 and rc.player==null)
	assert(rc.clips["Time Tie"].tracks.values()[0].samples.size()==2 and rc.clips["XY Tie"].tracks.values()[0].samples.size()==9)
	assert(shot(re.get_node(paths[0]))==base)
	print("PASS Edit16: saved/reopened neutral tie retains authored curves, keys, IDs and undriven base")
	tree.quit()
