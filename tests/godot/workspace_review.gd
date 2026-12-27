@tool
extends RefCounted
const Test=preload("atelier_gizmos_check.gd")
const Wait=preload("edit21_inspector_check.gd")
const Click=preload("edit20_palette_check.gd")
static func snap(h,id):
	var w=h.edit_screen
	var ui=h.clips
	var b=h.workspace.bottom_view
	await Wait.frames(h.get_tree(),9)
	print("LAYOUT ",id," viewport ",h.get_tree().root.size," canvas ",w.canvas.size," bottom ",b.size if b.is_visible_in_tree() else Vector2.ZERO," panel ",ui.size," sheet ",ui.lane.size," scroll ",b.get_v_scroll_bar().visible," mode ",w.mode)
	assert(h.get_tree().root.size==Vector2i(1920,1080))
	await Test.shot(h,"Workspace-"+id)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await Wait.frames(tree,60)
	var w=h.edit_screen
	var ui=h.clips
	var c=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,26)
	w.choose("pick")
	h.focus(EditorInterface.get_edited_scene_root().get_node("Знак"))
	await Wait.frames(tree,12)
	w.choose("clips")
	await Wait.frames(tree,25)
	ui.seek(0.5)
	ui.pick_row(1,0.5)
	c.fit()
	await snap(h,"Motion")
	if "--before" in OS.get_cmdline_user_args():tree.quit();return
	await extra(h)
	w.leave_motion()
	await Wait.frames(tree,6)
	EditorInterface.open_scene_from_path("res://examples/Sleeve/SleeveStudio07.tscn")
	var root=await preload("edit22_library_check.gd").wait_scene(tree,"res://examples/Sleeve/SleeveStudio07.tscn")
	EditorInterface.set_main_screen_editor("Edit")
	await Wait.frames(tree,15)
	var panel=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Panel")
	w.choose("pick")
	h.focus(panel)
	await Wait.frames(tree,12)
	w.choose("nodes")
	await Wait.frames(tree,10)
	w.pose_mode.select(1)
	w.pose_mode.item_selected.emit(1)
	await Wait.frames(tree,8)
	c.fit()
	await snap(h,"Draw")
	w.choose("pick")
	await Wait.frames(tree,8)
	w.choose("pose")
	await Wait.frames(tree,15)
	c.fit()
	await snap(h,"Rig")
	w.choose("pick")
	h.focus(panel)
	await Wait.frames(tree,12)
	w.choose("warp")
	await Wait.frames(tree,15)
	c.fit()
	await snap(h,"Deform")
	tree.quit()

static func extra(h):
	var tree=h.get_tree()
	var ui=h.clips
	assert(ui.lane.page()>=7)
	var strip=ui.strip
	await Click.click_button(tree,strip.tabs.channel)
	var popup=strip.track_types.get_popup()
	assert(popup.visible)
	popup.id_pressed.emit(ui.channels.kinds.selected)
	popup.hide()
	assert(strip.current=="channel" and ui.channels.is_visible_in_tree() and not ui.title.is_visible_in_tree())
	await snap(h,"Track")
	await Click.click_button(tree,strip.tabs.clip)
	assert(ui.title.is_visible_in_tree() and not ui.channels.is_visible_in_tree())
	await Click.click_button(tree,strip.tabs.key)
	assert(ui.targets.is_visible_in_tree() and not ui.title.is_visible_in_tree())
	await Click.click_button(tree,strip.fold)
	assert(not ui.lane.visible)
	await snap(h,"Fold")
	await Click.click_button(tree,strip.fold)
	strip.step(1)
	assert(ui.frame_box.value==14)
	strip.step(-1)
	assert(ui.frame_box.value==13)
	print("PASS strip controls")
