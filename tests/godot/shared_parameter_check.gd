@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Art=preload("res://addons/atelier/runtime/art.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

static func mouse(host,p,pressed):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	return host._forward_canvas_gui_input(e)

static func motion(host,p):
	var e=InputEventMouseMotion.new()
	e.position=p
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	return host._forward_canvas_gui_input(e)

static func drag(host,start,finish):
	assert(mouse(host,start,true))
	assert(motion(host,finish))
	assert(mouse(host,finish,false))

static func press(parent,caption):
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption:
			b.pressed.emit()
			return true
	return false

static func select_item(picker,index):
	assert(index>=0 and index<picker.item_count)
	picker.select(index)
	picker.item_selected.emit(index)

static func draw(host,a,d):
	var g=host.group_keys
	var s=a.document.shapes[0]
	var t=g.xf(a,s)
	var anchors=t*g.pre_anchors(a,s)
	for i in anchors.size():
		var h=g.hit(anchors[i])
		if not h.is_empty() and h.art==a and h.point==i:
			drag(host,anchors[i],anchors[i]+t.basis_xform(d))
			return
	assert(false,"No unambiguous node on "+str(a.name))

static func select_channel(g,a,kind):
	var target=-1
	for i in g.channel_target.item_count:
		if g.channel_target.get_item_metadata(i)==a:target=i
	select_item(g.channel_target,target)
	var channel=-1
	for i in g.channel_kind.item_count:
		if g.channel_kind.get_item_metadata(i)==kind:channel=i
	select_item(g.channel_kind,channel)

static func choose_channel(g,a,kind,value):
	select_channel(g,a,kind)
	assert(g.channel_value.editable)
	g.channel_value.value=value
	g.channel_apply.pressed.emit()
	assert(g.channel_drafts[a][kind]==value)

static func snapshot(a):
	a.refresh_values()
	var s=a.document.shapes[0]
	return {"contour":a.contour(s),"anchors":a.anchors(s),"ids":s.point_ids.duplicate(),"warp":a.parameter_value("warp",100),"slide":a.parameter_value("slide",a.slide_position)}

static func equal(a,b):
	if a.ids!=b.ids or not is_equal_approx(a.warp,b.warp) or not is_equal_approx(a.slide,b.slide):return false
	for key in ["contour","anchors"]:
		if a[key].size()!=b[key].size():return false
		for i in a[key].size():
			if not a[key][i].is_equal_approx(b[key][i]):return false
	return true

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 25:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn")
	# The same library button Dima sees; no constructing Art by hand.
	var lib=w.library
	lib.source.select(0)
	lib.search.text="tie"
	lib.scan()
	var index=-1
	for i in lib.list.item_count:
		if str(lib.list.get_item_metadata(i)).to_lower()=="res://samples/tie.svg":index=i
	assert(index>=0)
	lib.list.select(index)
	lib.insert.pressed.emit()
	var figure=host.rig.root
	var blade=figure.find_child("Blade",true,false)
	var silk=blade.find_child("Silk",true,false)
	var light=blade.find_child("Light",true,false)
	var stripe=blade.find_child("Stripe",true,false)
	assert(silk is Art and light is Art and stripe is Art)
	var base_docs=[silk.document.duplicate(true),light.document.duplicate(true),stripe.document.duplicate(true)]
	var history=host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	# Author real two-bone skin on the same Tie, then pose away from rest.
	host.focus(figure)
	select_item(host.rig.mode,host.rig.CHAIN)
	var rig_canvas=host.rig.canvas()
	var local=figure.global_transform.affine_inverse()*silk.global_transform*silk.document.shapes[0].matrix
	drag(host,rig_canvas*(local*Vector2(210,85)),rig_canvas*(local*Vector2(210,210)))
	assert(mouse(host,rig_canvas*(local*Vector2(210,345)),true))
	assert(mouse(host,rig_canvas*(local*Vector2(210,345)),false))
	var enter=InputEventKey.new()
	enter.pressed=true
	enter.keycode=KEY_ENTER
	assert(host._forward_canvas_gui_input(enter))
	assert(host.rig.bones().size()==2)
	host.rig.select(host.rig.OFF)
	host.focus(blade)
	w.run("weights")
	var weights=host.weights
	weights.density.value=12
	assert(press(weights.panel,LocaleText.t("Автовеса")))
	assert(blade.field and blade.field.maps.size()==2 and silk.skin_owner()==blade)
	w.run("pick")
	host.focus(figure)
	select_item(host.rig.mode,host.rig.POSE)
	select_item(host.rig.bone_choice,1)
	host.rig.angle.value=15
	host.rig.numeric_apply.pressed.emit()
	assert(is_equal_approx(Param.angle(host.rig.bones()[1]),15))
	host.rig.select(host.rig.OFF)
	host.focus(blade)
	var skin_before=blade.skin_data.duplicate(true)
	w.run("warp")
	var warp=host.warp_tool
	assert(warp.valid() and silk.warp==stripe.warp and light.warp==silk.warp)
	var grid=silk.warp.grid.duplicate(true)
	var pts=warp.points()
	drag(host,pts[4],pts[4]+Vector2(7,-3))
	assert(silk.warp.grid!=grid)
	w.run("pick")
	print("PASS shared: real Tie library insert, actual two-bone weighted skin, non-rest pose and Warp cage gesture")
	# Existing sliding seam tool: Stripe anchors to Silk, mode «By travel».
	host.focus(stripe)
	w.desk.activate("slide")
	var f=host.influences
	assert(f.ready() and f.art==stripe)
	var guide=-1
	for i in f.guide.item_count:
		if f.guide.get_item_metadata(i)[0]==silk:guide=i
	select_item(f.guide,guide)
	select_item(f.mode,1)
	var point=f.xf()*stripe.anchors(f.shape)[1]
	assert(mouse(host,point,true))
	assert(mouse(host,point,false))
	assert(press(f.panel,LocaleText.t("Назначить шов")))
	assert(stripe.slide_guide==silk and stripe.effects.slide.mode==1)
	f.travel.value=50
	w.run("pick")
	host.focus(blade)
	w.layers.run("group_keys")
	var g=host.group_keys
	# Source list cannot bind an old selection after the user changes it.
	host.focus(stripe)
	assert(not g.begin() and not g.active)
	host.picking.select_nodes([silk,light,stripe])
	assert(Param.selection_figure(EditorInterface.get_selection().get_selected_nodes())==figure)
	w.desk.create_control.pressed.emit()
	assert(g.members.size()==3 and g.source.item_count>0)
	var new_index=g.bones.find(null)
	assert(g.source.selected==new_index)
	print("PASS parameter workflow: centralized + Parameter opens one shared driver for selected artwork")
	g.title.text="Растяжение"
	g.begin_button.pressed.emit()
	assert(g.active and g.bone is Param.Shared and g.bone.value==0)
	var control=g.bone
	var id=g.token
	assert(silk.parameters.has(id) and stripe.parameters.has(id))
	# Another editor can change the source between two native slider events.
	var previous_version = history.get_version()
	g.pose_slider.drag_started.emit()
	g.pose_slider.value = 25
	control.value = 15
	g.pose_slider.value = 50
	g.pose_slider.value = 80
	g.pose_slider.drag_ended.emit(true)
	assert(not g.scrubbing and g.active and control.value == 15 and g.pose_slider.value == 15)
	assert(history.get_version() == previous_version)
	control.value = 0
	g.sync()
	# UI slider gesture coalesced into one history action.
	g.pose_slider.drag_started.emit()
	g.pose_slider.value=45
	g.pose_slider.value=100
	g.pose_slider.drag_ended.emit(true)
	assert(control.value==100)
	history.undo()
	assert(control.value==0 and g.active)
	history.redo()
	assert(control.value==100 and g.active)
	print("PASS shared: one named source across three drawings, one slider gesture undo/redo")
	var before=[silk.parameters.duplicate(true),light.parameters.duplicate(true),stripe.parameters.duplicate(true)]
	draw(host,silk,Vector2(15,-9))
	draw(host,light,Vector2(8,5))
	choose_channel(g,silk,"warp",25)
	choose_channel(g,stripe,"slide",85)
	assert(g.drafts.size()==2 and g.channel_drafts.size()==2)
	var ec=host.effect_context
	ec.show()
	for i in 4:await tree.process_frame
	var ec_stripe=-1
	for i in ec.art_pick.item_count:
		if ec.art_pick.get_item_metadata(i)==stripe:ec_stripe=i
	select_item(ec.art_pick,ec_stripe)
	for i in 4:await tree.process_frame
	assert(ec.art==stripe and ec.data.any(func(r):return r.action=="slide" and r.detail.contains(LocaleText.pair("ход 85.0%", "travel 85.0%"))))
	assert(ec.actions.values().all(func(b):return b.disabled) and g.pending())
	print("PASS merged effect/parameter: group draft reports effective slide value read-only without changing saved channels")
	var snap_before=host.snap.magnet.button_pressed
	var staged_curves=g.drafts.duplicate(true)
	var staged_channels=g.channel_drafts.duplicate(true)
	for chord in [KEY_N,KEY_V,KEY_L,KEY_G,KEY_M]:
		var e=InputEventKey.new()
		e.pressed=true
		e.alt_pressed=true
		e.keycode=chord
		assert(host._forward_canvas_gui_input(e))
	assert(g.active and g.drafts==staged_curves and g.channel_drafts==staged_channels and host.snap.magnet.button_pressed==snap_before)
	var native_chord=InputEventKey.new()
	native_chord.pressed=true
	native_chord.alt_pressed=true
	native_chord.shift_pressed=true
	native_chord.keycode=KEY_G
	assert(not host._forward_canvas_gui_input(native_chord))
	print("PASS merged input/parameter: local Alt+N/V/L/G/M cannot escape active mixed draft; Shift+Alt left native")
	assert(silk.parameters==before[0] and light.parameters==before[1] and stripe.parameters==before[2])
	assert(not g.set_pose(50) and control.value==100)
	var expected=[snapshot(silk),snapshot(light),snapshot(stripe)]
	assert(expected[0].warp==25 and expected[2].slide==85)
	g.commit_button.pressed.emit()
	assert(not g.pending())
	assert(silk.preview_channels.is_empty() and stripe.preview_channels.is_empty())
	assert(equal(snapshot(silk),expected[0]) and equal(snapshot(light),expected[1]) and equal(snapshot(stripe),expected[2]))
	assert(silk.document==base_docs[0] and light.document==base_docs[1] and stripe.document==base_docs[2] and blade.skin_data==skin_before)
	assert(silk.parameters[id].channels.warp.base==100 and stripe.parameters[id].channels.slide.base==50)
	assert(silk.parameters[id].tracks[silk.document.shapes[0].svg_id].has(100))
	history.undo()
	assert(silk.parameters==before[0] and light.parameters==before[1] and stripe.parameters==before[2])
	history.redo()
	assert(equal(snapshot(silk),expected[0]) and equal(snapshot(light),expected[1]) and equal(snapshot(stripe),expected[2]))
	print("PASS shared: pre-stage anchor drags plus Warp and sliding seam property keys in one draft, one Undo, final contour parity")
	# Deletion / undo and independent property unbind / undo.
	g.key_remove.pressed.emit()
	assert(not silk.parameters[id].tracks[silk.document.shapes[0].svg_id].has(100) and stripe.parameters[id].channels.slide.samples.is_empty())
	history.undo()
	assert(equal(snapshot(silk),expected[0]) and equal(snapshot(stripe),expected[2]))
	g.channel_remove.pressed.emit()
	assert(not stripe.parameters[id].channels.has("slide"))
	history.undo()
	assert(equal(snapshot(stripe),expected[2]))
	print("PASS shared: remove grouped key and disconnect one property, each reversible")
	# Older scenes could lose the grid while keeping its channel.
	var retained=silk.parameters.duplicate(true)
	var old_grid=silk.warp
	var old_space=silk.warp_space
	silk.warp=null
	silk.warp_space=null
	g.update_channel_targets()
	select_channel(g,silk,"warp")
	assert(not g.channel_value.editable and g.channel_apply.disabled and not g.channel_remove.disabled)
	assert(not g.stage_channel(90) and not g.pending())
	g.channel_remove.pressed.emit()
	assert(not silk.parameters[id].channels.has("warp") and silk.parameters[id].tracks==retained[id].tracks)
	history.undo()
	assert(silk.parameters==retained and not silk.warp)
	history.redo()
	assert(not silk.parameters[id].channels.has("warp") and not silk.warp)
	history.undo()
	silk.warp_space=old_space
	silk.warp=old_grid
	g.update_channel_targets()
	assert(silk.parameters==retained and equal(snapshot(silk),expected[0]))
	print("PASS shared: detached Warp strength is removable and reversible, never writable")
	# Sample the actual displaced curves at neutral, negative branch and intermediate.
	var cases={}
	for x in [-100,0,50,100]:
		g.pose_slider.value=x
		assert(control.value==x)
		var frames=[snapshot(silk),snapshot(light),snapshot(stripe)]
		assert(is_equal_approx(frames[0].warp,100-75*clampf(x/100.0,0,1)))
		assert(is_equal_approx(frames[2].slide,50+35*clampf(x/100.0,0,1)))
		cases[x]=frames
	g.finish_button.pressed.emit()
	assert(not g.active)
	# If the effect tool is open, ordinary parameter slider movement must not
	# activate the individual key editor or modify scene geometry.
	host.focus(stripe)
	w.desk.activate("slide")
	w.desk.dock.make_visible()
	for i in 5:await tree.process_frame
	w.desk.refresh_shared()
	assert(w.desk.shared_widgets.size()==1)
	var slider=w.desk.shared_widgets[control][1]
	assert(slider.editable)
	ec.show()
	for i in 4:await tree.process_frame
	assert(ec.art==stripe)
	slider.drag_started.emit()
	slider.value=50
	for i in 4:await tree.process_frame
	assert(is_equal_approx(f.travel.value,stripe.parameter_value("slide",50)) and not f.travel.editable)
	assert(ec.data.any(func(r):return r.action=="parameter" and r.detail.contains("67.5%")))
	assert(control.value==50 and w.desk.shared_drag.get("source")==control and f.panel.is_visible_in_tree())
	slider.drag_ended.emit(true)
	print("PASS merged effect/parameter: live shared slider updates read-only travel and effect card before Undo commit")
	assert(f.panel.is_visible_in_tree() and not host.keys.editing() and not g.active)
	assert(equal(snapshot(silk),cases[50][0]))
	slider.value=100
	assert(equal(snapshot(stripe),cases[100][2]))
	w.desk.shared_widgets[control][0].pressed.emit()
	assert(g.active and g.bone==control and g.members.size()==3)
	g.finish_button.pressed.emit()
	assert(not g.active)
	# Interrupt transient preview by changing selection to an unrelated scene
	# root. Stale callback neither writes old source nor creates history.
	w.desk.refresh_shared()
	slider=w.desk.shared_widgets[control][1]
	slider.drag_started.emit()
	slider.value=50
	assert(control.value==50)
	host.focus(root)
	w.desk.refresh_shared()
	assert(control.value==100)
	w.desk.shared_adjust(20,control)
	w.desk.shared_finish(true,control)
	assert(control.value==100 and w.desk.shared_drag.is_empty())
	host.picking.select_nodes([silk,stripe])
	assert(Param.selection_figure(EditorInterface.get_selection().get_selected_nodes())==figure)
	w.desk.refresh_shared()
	assert(w.desk.shared_widgets.size()==1)
	slider=w.desk.shared_widgets[control][1]
	assert(slider.editable)
	slider.value=50
	assert(control.value==50 and equal(snapshot(silk),cases[50][0]))
	slider.value=100
	assert(control.value==100)
	host.focus(stripe)
	print("PASS shared: preview slider remains in effect context, signed interpolation; stale context cancels transient drag; same-Figure multiselect preserves driver")
	# Actual Edit screen, one shared object on both native sliders. No duplicate data.
	EditorInterface.set_main_screen_editor("Edit")
	for i in 12:await tree.process_frame
	assert(host.edit_screen.active)
	w.run("pick")
	host.focus(stripe)
	w.desk.refresh_shared()
	w.desk.toggle_pin(control)
	w.desk.refresh_pins()
	assert(w.desk.pin_widgets.has(control) and w.desk.pin_box.visible)
	var pin=w.desk.pin_widgets[control][0]
	assert(pin.editable)
	pin.drag_started.emit()
	pin.value=50
	pin.drag_ended.emit(true)
	assert(control.value==50 and equal(snapshot(silk),cases[50][0]))
	w.desk.refresh_shared()
	assert(w.desk.shared_widgets[control][1].value==50)
	history.undo()
	assert(control.value==100)
	history.redo()
	assert(control.value==50)
	w.desk.shared_widgets[control][1].value=100
	w.desk.refresh_pins()
	assert(pin.value==100)
	host.focus(root)
	w.desk.refresh_pins()
	assert(w.desk.pin_widgets.is_empty())
	host.focus(stripe)
	w.desk.refresh_pins()
	assert(w.desk.pin_widgets.has(control))
	w.desk.refresh_shared()
	var pin_popup=w.desk.shared_widgets[control][3].get_popup()
	var panel_menu=w.desk.pin_rows.get_child(0).get_child(0)
	assert(panel_menu is MenuButton and pin_popup.is_item_checked(4))
	assert(w.desk.pin_rows.get_child_count()==1)
	panel_menu.get_popup().index_pressed.emit(0)
	assert(not w.desk.pin_box.visible and w.desk.pin_toggle.visible and w.desk.is_pinned(control))
	w.desk.pin_toggle.pressed.emit()
	assert(w.desk.pin_box.visible and pin_popup.is_item_checked(4))
	w.desk.pin_rows.get_child(0).get_child(-1).pressed.emit()
	assert(not pin_popup.is_item_checked(4) and not w.desk.pin_box.visible)
	w.desk.toggle_pin(control)
	w.desk.pin_rows.get_child(0).get_child(0).get_popup().index_pressed.emit(1)
	assert(w.desk.pin_widgets.is_empty() and not pin_popup.is_item_checked(4))
	assert(not w.desk.pin_toggle.visible and not w.desk.is_pinned(control) and control.value==100)
	print("PASS parameter workflow: inline menu hides reversibly, close and unpin clear the check mark immediately")
	EditorInterface.set_main_screen_editor("2D")
	for i in 5:await tree.process_frame
	print("PASS parameter workflow: pinned canvas slider and dock share driver; one history step, selection safety, unpin")
	# Motion explicit override wins, but author data and other targets stay intact.
	silk.drive({"warp":90})
	assert(silk.parameter_value("warp",100)==90 and stripe.parameter_value("slide",50)==85 and control.value==100)
	silk.drive({})
	assert(equal(snapshot(silk),cases[100][0]))
	var Baker=load("res://addons/atelier/editor/baker.gd")
	assert(Baker.new().validate(figure)!="")
	print("PASS shared: transient property motion precedence and explicit unsupported bake rejection")
	# Existing influence controls are allowed outside action authoring. Hidden
	# or reduced contributions are not falsely presented as raw cursor motion.
	for strength in [0,50]:
		host.focus(silk)
		w.desk.activate("fx")
		var influence=-1
		for i in f.row.item_count:
			if f.row.get_item_metadata(i)==id:influence=i
		select_item(f.row,influence)
		f.enabled.button_pressed=true
		f.strength.value=strength
		assert(press(f.panel,LocaleText.t("Применить")))
		w.run("pick")
		w.desk.shared_edit(control)
		assert(g.active)
		draw(host,silk,Vector2(7,-3))
		if strength==0:
			assert(g.drafts.is_empty() and silk.preview_key.is_empty() and not g.notice.is_empty())
		else:
			assert(g.drafts.has(silk) and not g.notice.is_empty())
			g.discard_button.pressed.emit()
		g.finish_button.pressed.emit()
		w.run("pick")
		history.undo()
		assert(equal(snapshot(silk),cases[100][0]))
	print("PASS shared: zero influence blocks hidden correction; partial strength shows actual contribution; Undo restores")
	w.run("pick")
	# Existing XY field is a shared axis *point* with several property tracks.
	# It does not author arbitrary joint XY contour samples. Use the same tie's
	# already authored Warp + slide without modifying the named source data.
	host.focus(silk)
	w.run("clips")
	var clips=host.clips
	assert(clips.figure==figure)
	clips.title.text="Tie XY"
	assert(press(clips,LocaleText.t("+ Клип")))
	var warp_target=-1
	var slide_target=-1
	for i in clips.entries.size():
		var e=clips.entries[i]
		if e.kind=="warp" and e.node==silk.warp_space:warp_target=i
		if e.kind=="slide" and e.node==stripe:slide_target=i
	select_item(clips.targets,warp_target)
	clips.value.value=100
	assert(press(clips,LocaleText.t("Сетка 3×3")))
	assert(clips.track().source=="xy" and clips.track().samples.size()==9)
	select_item(clips.targets,slide_target)
	clips.value.value=50
	assert(press(clips,LocaleText.t("Сетка 3×3")))
	assert(clips.track().source=="xy" and clips.track().samples.size()==9)
	clips.x.value=100
	clips.y.value=100
	select_item(clips.targets,warp_target)
	clips.value.value=70
	select_item(clips.targets,slide_target)
	clips.value.value=20
	assert(press(clips,LocaleText.t("Записать позу")))
	assert(clips.motor.clips["Tie XY"].tracks.size()==2)
	var xy_cases={}
	for xy_point in [Vector2(0,0),Vector2(80,80),Vector2(100,100)]:
		clips.x.value=xy_point.x
		clips.y.value=xy_point.y
		var vals=[snapshot(silk),snapshot(light),snapshot(stripe)]
		if xy_point==Vector2(0,0):assert(vals[0].warp==100 and vals[2].slide==50)
		if xy_point==Vector2(100,100):assert(vals[0].warp==70 and vals[2].slide==20)
		xy_cases[xy_point]=vals
		assert(control.value==100)
	print("PASS XY: actual clip controls create two 3x3 property tracks; one XY point records both, shared axes preview both")
	var controller=clips.motor
	w.run("pick")
	assert(equal(snapshot(silk),cases[100][0]) and equal(snapshot(stripe),cases[100][2]))
	host.focus(silk)
	w.run("motors")
	var m=host.motors
	var mi=-1
	for i in m.entries.size():
		var entry=m.entries[i]
		assert(entry.kind!="angle/"+id)
		if entry.kind=="warp" and entry.node==silk.warp_space:mi=i
	assert(mi>=0)
	m.entries[mi].button.pressed.emit()
	m.low.value=0
	m.high.value=100
	m.entries[mi].meter.value=0.5
	assert(silk.driven.has("warp") and control.value==100 and silk.parameter_value("warp",100)==m.preview.motor_values[m.entries[mi].uid])
	w.run("pick")
	assert(equal(snapshot(silk),cases[100][0]))
	print("PASS motion: existing property motor preview overrides and restores, no per-Art motor duplicate for named source")
	# The shared menu jumps to the actual numeric parameter channel, not a second driver.
	host.focus(silk)
	w.desk.shared_command(3,control)
	assert(clips.is_visible_in_tree() and clips.channels.kind()=="parameter")
	clips.library.name_field.text="Shared Control Preview"
	clips.library.duration.value=2
	clips.library.buttons.new.pressed.emit()
	assert(clips.selected=="Shared Control Preview")
	assert(clips.channels.target.selected>=0 and clips.channels.paths[clips.channels.target.selected]==str(figure.get_path_to(control)))
	clips.seek(0)
	clips.channels.numeric.value=0
	clips.channels.write_key()
	clips.seek(1)
	clips.channels.numeric.value=100
	clips.channels.write_key()
	clips.seek(0.5)
	assert(is_equal_approx(control.value,50))
	assert(equal(snapshot(silk),cases[50][0]))
	w.run("pick")
	assert(control.value==100)
	print("PASS parameter workflow: animate menu chooses existing source; time keys interpolate shared geometry and restore base")
	host.focus(silk)
	w.desk.shared_command(6,control)
	assert(m.is_visible_in_tree() and m.picked>=0 and m.entries[m.picked].node==control and m.entries[m.picked].kind=="shared")
	m.low.value=0
	m.high.value=100
	m.entries[m.picked].meter.value=0.5
	assert(is_equal_approx(control.value,50))
	assert(equal(snapshot(silk),cases[50][0]))
	m.command("reset",-2)
	assert(control.value==100)
	m.save()
	assert(controller.motors.values().any(func(c):return c.kind=="shared"))
	w.run("pick")
	assert(control.value==100)
	print("PASS parameter workflow: one named shared motor drives the real slider; reset, save and leave restore base")
	var controller_path=str(root.get_path_to(controller))
	var paths=[str(root.get_path_to(silk)),str(root.get_path_to(light)),str(root.get_path_to(stripe))]
	var control_path=str(root.get_path_to(control))
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK)
	assert(ResourceSaver.save(packed,"res://tests/proof/TieSharedParams.tscn")==OK)
	var file=FileAccess.open("res://tests/proof/TieSharedParamsParity.bin",FileAccess.WRITE)
	file.store_var({"cases":cases,"paths":paths,"control":control_path,"id":id,"controller":controller_path,"xy":xy_cases})
	file.close()
	EditorInterface.open_scene_from_path("res://tests/proof/TieSharedParams.tscn")
	for i in 25:await tree.process_frame
	var re=EditorInterface.get_edited_scene_root()
	assert(re.scene_file_path=="res://tests/proof/TieSharedParams.tscn")
	var rc=re.get_node(control_path)
	assert(rc is Param.Shared and rc.value==100 and str(rc.get_meta(Param.ID))==id)
	for i in paths.size():
		assert(equal(snapshot(re.get_node(paths[i])),cases[100][i]))
	print("PASS shared: editor save/reopen, stable source ID, identical composed Tie")
	tree.quit()
