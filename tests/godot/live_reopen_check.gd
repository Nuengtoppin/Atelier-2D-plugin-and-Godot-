@tool
extends RefCounted

const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const Live=preload("live_ink_check.gd")
const History=preload("native_history_check_helper.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,15)
	var root=EditorInterface.get_edited_scene_root()
	var fig=root.get_node("Figure")
	var silk=fig.get_node("Silk")
	var art=fig.get_node("Willow")
	var loose=silk.document.shapes[0]
	var main=art.document.shapes[0]
	var w=h.edit_screen
	var c=w.canvas
	assert(fig.get_node("Sun").document.shapes[0].fill_gradient.stops.get_point_count()==2)
	assert(fig.get_node("Breeze").patch_entries().size()==2)
	assert(fig.get_node("Canopy").driver==art.driver and art.driver.name=="Bone_2")
	assert(art.branch_rules[0].anchor==main.point_ids[1])
	assert(main.curve.get_point_position(2)==Vector2(454,259))
	var p=art.parameters["wind-axis"]
	assert(p.line_keys[main.svg_id].keys()==p.tracks[main.svg_id].keys())
	assert(p.line_keys[main.svg_id].values()[0].line_style.profile[1].anchor==main.point_ids[1])
	print("PASS Q10 Willow reopened with original IDs, shape and paint on same axis, 2 cuts, gradient, 2 bones, fork")
	w.choose("pick")
	h.focus(silk)
	w.choose("nodes")
	h.effect_context.show()
	await UI.frames(tree,8)
	c.zoom=0.88
	c.offset=Vector2(45,12)
	var ctx=h.effect_context
	for k in [1,2,0]:
		var s=silk.document.shapes[k]
		var at=s.curve.get_point_position(0)
		# Both ends of Plain are within the active leaf's edge-drag radius.
		# Click the exposed middle of this straight line while still in Nodes.
		if k==2:at=at.lerp(s.curve.get_point_position(1),0.5)
		var pos=h.canvas_for(silk)*at
		var hit=h.picking.detail(pos)
		assert(hit and hit[0]==silk and hit[1]==k,s.contour_name)
		I.click(c,pos)
		await UI.frames(tree,5)
		assert(h.nodes.active==k and ctx.art==silk and ctx.shape==s,"Wrong path selected: "+s.contour_name)
		assert(ctx.data.any(func(row):return row.action=="soft")==(k!=2),s.contour_name)
	await Live.shot(h,"06-reopen")
	var entries=ctx.effects
	var idx=ctx.data.find_custom(func(r):return r.action=="soft")
	var before=silk.soft_settings.duplicate(true)
	var heat_before=silk.effects.duplicate(true)
	assert(idx>=0)
	entries.entries[idx].select(0)
	await UI.frames(tree,3)
	assert(not entries.remove.disabled,entries.remove.tooltip_text)
	entries.remove.pressed.emit()
	await UI.frames(tree,6)
	assert(not silk.soft_settings.has(loose.svg_id))
	assert(silk.soft_settings["pen-2"]==before["pen-2"] and silk.effects==heat_before)
	assert(not ctx.data.any(func(r):return r.action=="soft"))
	await Live.shot(h,"06b-removed")
	assert(History.native(w))
	await UI.frames(tree,6)
	assert(silk.soft_settings==before and silk.effects==heat_before)
	assert(ctx.data.any(func(r):return r.action=="soft"))
	await Live.shot(h,"06c-restored")
	print("PASS Q06 remove Soft on selected path then Undo restores settings, weights and neighbor intact")
	ctx.actions.soft.pressed.emit()
	await UI.frames(tree,8)
	var inf=h.influences
	var soft=inf.soft
	var old=silk.soft_settings.duplicate(true)
	assert(inf.shape==loose and soft.active.button_pressed)
	soft.elastic.value=37
	soft.apply(inf)
	assert(is_equal_approx(silk.soft_settings[loose.svg_id].elastic,0.37))
	soft.active.button_pressed=false
	assert(not silk.dynamic(loose))
	soft.active.button_pressed=true
	assert(silk.dynamic(loose) and silk.soft_settings["pen-2"]==old["pen-2"] and not silk.soft_settings.has("pen-3"))
	print("PASS Q06 canvas clicks resolve all 3 paths, exact assignments, independent material edit, disable and re-enable")
	soft.grab.button_pressed=true
	var start=h.canvas_for(silk)*loose.curve.get_point_position(1)
	I.mouse(c,start,1,true)
	assert(soft.held_art==silk and soft.held_shape==loose)
	var body=silk.bodies[loose.svg_id]
	assert(body.held>=0)
	var first=body.p[body.held]
	for i in 16:
		I.motion(c,start+Vector2(2,-6)*(i+1),MOUSE_BUTTON_MASK_LEFT)
		await tree.process_frame
	assert(body.p[body.held].distance_to(first)>20)
	await Live.shot(h,"07-drag")
	I.mouse(c,start+Vector2(32,-96),1,false)
	assert(body.held<0 and soft.held_art==null)
	soft.reset(inf)
	assert(body.sleeping)
	h.change(silk,"soft_settings",silk.soft_settings,old,"Restore material")
	soft.stop()
	print("PASS Q08 drag, held deformation, release, reset on the reopened elastic line")
	w.choose("pick")
	h.focus(art)
	w.choose("clips")
	await UI.frames(tree,8)
	assert(w.motion_visible())
	h.clips.seek(1.5)
	await UI.frames(tree,3)
	assert(is_equal_approx(fig.get_node("Wind").value,100.0))
	if DisplayServer.get_name()=="headless":EditorInterface.save_scene_as(Live.OUT,false)
	else:assert(EditorInterface.save_scene()==OK)
	await UI.frames(tree,10)
	assert(w.motion_visible() and h.workspace.bottom_view.scroll_horizontal==0)
	await Live.shot(h,"08-saved")
	var lane=h.clips.lane
	var view=h.workspace.bottom_view.get_global_rect()
	print("Motion lane ",lane.get_global_rect()," viewport ",view)
	assert(lane.rows.size()>0 and view.has_point(lane.global_position+Vector2(45,48)*lane.sc))
	var disk=ResourceLoader.load(Live.OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(disk.get_node("Figure/Wind").value==0.0)
	disk.free()
	assert(is_equal_approx(h.clips.seconds.value,1.5) and is_equal_approx(fig.get_node("Wind").value,100.0),"Lost cursor: "+str(h.clips.seconds.value))
	print("PASS Q09 save keeps Motion, time and labels while disk has neutral pose")
	h.clips.stop()
	var press_f5="--press-f5" in OS.get_cmdline_user_args()
	if press_f5 or "--play-willow" in OS.get_cmdline_user_args():
		var startup_scene:String=str(ProjectSettings.get_setting("application/run/main_scene"))
		if startup_scene.begins_with("uid://"):startup_scene=ResourceUID.get_id_path(ResourceUID.text_to_id(startup_scene))
		assert(startup_scene==Live.OUT,str(startup_scene))
		if press_f5:
			assert(DisplayServer.get_name()!="headless")
			w.canvas.grab_focus()
			for down in [true,false]:
				var key=InputEventKey.new()
				key.keycode=KEY_F5
				key.physical_keycode=KEY_F5
				key.pressed=down
				tree.root.push_input(key,true)
				await tree.process_frame
		else:EditorInterface.play_main_scene()
		await tree.create_timer(4.0).timeout
		assert(EditorInterface.is_playing_scene())
		print("PASS F5 editor launched ",EditorInterface.get_playing_scene()," via ","key" if press_f5 else "API")
		await tree.create_timer(4.0).timeout
		EditorInterface.stop_playing_scene()
		await UI.frames(tree,12)
	tree.quit()
