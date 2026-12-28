@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const T=preload("edit20_palette_check.gd")

static func click(tree,button):
	var parent=button.get_parent()
	while parent:
		if parent is ScrollContainer:parent.ensure_control_visible(button)
		parent=parent.get_parent()
	await UI.frames(tree,6)
	await T.click_button(tree,button)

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
	var art=fig.get_node("RightPupil")
	var w=h.edit_screen
	var d=h.workspace.desk
	var g=h.group_keys
	var c=h.clips
	var pair=d.pairs
	h.focus(art)
	d.show_dock()
	await UI.frames(tree,18)
	w.choose("pick")
	var prior=fig.get_node("AtelierMotion").clips.duplicate(true)
	assert(w.end_motion_button == c.strip.exit_button and w.exit_scroll.is_ancestor_of(c.strip.exit_button))
	assert(not d.topic.get_parent().visible)
	await click(tree,w.category_buttons.motion)
	await UI.frames(tree,12)
	assert(w.category == "motion" and w.mode == "pick" and not w.motion_visible())
	assert(h.chosen == art and fig.get_node("AtelierMotion").clips == prior)
	var family = w.tool_palette.groups.motion
	var preferred = family.preferred
	await click(tree, w.timeline_button)
	assert(family.face == w.commands.clips and w.commands.clips.is_visible_in_tree())
	assert(w.timeline_button.button_pressed and c.is_visible_in_tree() and w.mode == "clips")
	for control in c.strip.transport:
		assert(w.toolbar_view.sections.clips.is_ancestor_of(control) and control.is_visible_in_tree())
	assert(w.toolbar_view.sections.clips.is_ancestor_of(c.frame_box))
	var selected = c.selected
	var cursor = c.seconds.value
	for view in ["draw", "deform", "rig", "motion"]:
		await click(tree, w.category_buttons[view])
		assert(w.category == view and w.mode == "clips" and w.locked and h.chosen == art)
		assert(c.is_visible_in_tree() and c.selected == selected and c.seconds.value == cursor)
		assert(w.timeline_button.button_pressed and w.modes.nodes.disabled)
	await click(tree, w.timeline_button)
	assert(w.category == "motion" and not w.timeline_button.button_pressed)
	assert(family.preferred == preferred and family.face == preferred)
	assert(not w.motion_visible() and w.mode == "pick" and h.chosen == art and c.motor.clips == prior)
	await click(tree, w.category_buttons.draw)
	assert(not d.topic.get_parent().visible and not w.toolbar_view.sections.clips.visible)
	print("PASS one shared transport and Exit in the Edit header, no duplicate navigation after closing Timeline")
	print("PASS Motion is passive, Timeline is explicit and browsing preserves the active clip cursor")
	await click(tree,d.create_control)
	g.title.text="321"
	await click(tree,g.begin_button)
	assert(g.active)
	var src=g.bone
	var saved=fig.get_node("AtelierMotion").clips.duplicate(true)
	g.pose_slider.value=45
	await click(tree,g.finish_button)
	assert(not g.active and src.parameter_title=="321")
	await UI.frames(tree)
	assert(h.workspace.layers.relations.links[art].has(src))
	d.browser.inspect_source(src)
	await UI.frames(tree)
	assert(d.browser.current==str(src.get_meta(d.Param.ID)) and art in d.browser.related)
	assert(d.browser.details.text.contains("321"))
	d.browser.fold.button_pressed=false
	await UI.frames(tree)
	print("PASS created 321 and finished group at 45 without recording a shape key")
	await click(tree,pair.widgets["@xy/gaze"].key)
	assert(w.motion_visible() and c.selected=="Look")
	c.channels.select_parameter(fig.get_node("GazeY"))
	assert(c.channels.paths[c.channels.target.selected]=="GazeY")
	c.seek(2)
	await UI.frames(tree)
	for id in ["@xy/head","@xy/gaze"]:
		if not d.field_pinned(fig,id):await click(tree,pair.widgets[id].pin)
		var pin=d.xy_pins[id]
		UI.click(tree,pin.global_position+pin.square.get_center()+Vector2(22,12))
		await UI.frames(tree)
	await click(tree,d.advanced)
	var popup=d.shared_widgets[src][3].get_popup()
	if not d.is_pinned(src):popup.id_pressed.emit(4)
	await UI.frames(tree)
	assert(d.is_pinned(src) and c.parameter_preview.size()==4 and not d.shared_ok(src))
	d.update_shared_menu(popup,src)
	assert(not popup.is_item_disabled(0) and not popup.is_item_disabled(3))
	await click(tree,c.strip.transport[3])
	assert(w.motion_visible() and w.locked and c.parameter_preview.is_empty() and c.motor.player==null)
	assert(fig.get_node("HeadX").value==0 and is_equal_approx(fig.get_node("GazeX").value,0.4))
	print("PASS Stop clears temporary XY values and keeps the clip open")
	# The exit itself must fit without scrolling the categories to reveal it.
	assert(w.get_global_rect().encloses(w.end_motion_button.get_global_rect()))
	assert(not w.category_scroll.get_global_rect().intersects(w.end_motion_button.get_global_rect()))
	await click(tree,w.end_motion_button)
	assert(not w.locked and not w.motion_visible() and d.shared_ok(src) and w.mode=="pick")
	assert(h.chosen==art and not w.modes.nodes.disabled and not w.modes.group_keys.disabled)
	h.workspace.bottom_view.get_parent().make_visible()
	await UI.frames(tree)
	assert(not w.motion_visible() and not w.locked and d.shared_ok(src))
	print("PASS upper Exit stays in Pick after the native bottom panel reopens")
	await click(tree,pair.widgets["@xy/head"].key)
	assert(c.channels.paths[c.channels.target.selected]=="HeadX")
	pair.set_point(Vector2(24,12),"@xy/head")
	await click(tree,d.pin_toggle)
	assert(not d.xy_pins["@xy/head"].visible and not c.parameter_preview.is_empty())
	await click(tree,c.strip.exit_button)
	assert(c.parameter_preview.is_empty() and c.motor.player==null and not w.motion_visible() and not w.locked)
	assert(fig.get_node("HeadX").value==0 and h.chosen==art and d.is_pinned(src))
	print("PASS timeline Exit restores base with hidden pins and unrecorded draft")
	await click(tree,d.pin_toggle)
	await click(tree,pair.widgets["@xy/gaze"].key)
	pair.set_point(Vector2(0.7,0.6),"@xy/gaze")
	popup.id_pressed.emit(3)
	await UI.frames(tree)
	assert(w.motion_visible() and c.channels.paths[c.channels.target.selected]==str(src.name))
	assert(c.parameter_preview.is_empty() and c.motor.clips==saved)
	assert(c.library.visible and c.library.source==src and c.library.buttons.open.disabled)
	c.library.buttons.add.pressed.emit()
	await UI.frames(tree)
	assert(not c.library.visible and c.selected=="Look" and c.motor.clips==saved)
	await click(tree,d.shared_widgets[src][0])
	assert(g.active and g.bone==src and h.chosen==art and not w.motion_visible())
	await click(tree,g.finish_button)
	assert(not g.active and src.value==45 and c.motor.clips==saved)
	print("PASS 321 Animate switches channel and name opens Group for RightPupil with no clip changes")
	await click(tree,pair.widgets["@xy/head"].key)
	pair.set_point(Vector2(-8,5),"@xy/head")
	UI.click(tree,w.canvas.global_position+Vector2(45,50))
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	esc.pressed=false
	tree.root.push_input(esc,true)
	await UI.frames(tree)
	assert(not w.motion_visible() and not w.locked and c.parameter_preview.is_empty())
	assert(c.motor.clips==saved and d.is_pinned(src) and h.chosen==art)
	await click(tree,w.palette_buttons.nodes)
	assert(w.mode=="nodes" and h.nodes.art==art)
	print("PASS Escape on canvas unlocks Nodes for the selected drawing")
	await click(tree,w.category_buttons.motion)
	await click(tree,w.palette_buttons.keys)
	assert(h.keys.panel.is_visible_in_tree() and w.mode=="keys" and h.chosen==art)
	assert(c.motor.clips==saved)
	print("PASS 1D shape keys open for the same drawing after exit")
	tree.quit()
