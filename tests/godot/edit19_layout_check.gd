@tool
extends RefCounted
const I=preload("edit09_check.gd")
const Buttons = preload("edit20_palette_check.gd")
const ReliefGeometry=preload("res://addons/atelier/runtime/relief_geometry.gd")

static func frames(tree,n=12):
	for i in n:await tree.process_frame

static func status_layout(label: Label) -> Array:
	return [
		label.size_flags_horizontal, label.mouse_filter, label.visible, label.autowrap_mode,
		label.clip_text, label.custom_minimum_size, label.max_lines_visible, label.text_overrun_behavior,
	]


static func assert_fitted(w,window):
	var c=w.canvas
	assert(w.get_combined_minimum_size()==Vector2.ZERO)
	assert(w.size.is_equal_approx(w.get_parent().size) and w.layout.size.is_equal_approx(w.size))
	assert(w.size.x<=window.x and w.size.y<=window.y and w.size.y>=window.y*0.68)
	assert(w.body.size.x==w.size.x and c.size.x>100 and c.size.y>100 and c.size.y>=w.size.y*0.45)
	assert(w.body.get_global_rect().encloses(c.get_global_rect()) and w.palette_scroll.size.x>0 and w.palette_scroll.size.x<100*EditorInterface.get_editor_scale())
	assert(w.get_global_rect().encloses(c.get_global_rect()))
	for child in w.layout.get_children():
		if child is Control and child.visible and child!=w.body:
			assert(child.size.y<80,"Toolbar extends vertically instead of scrolling")
	print("LAYOUT window ",window," screen ",w.size," canvas ",c.size)

static func check_window_sizes(tree, w, split, undo):
	var version = undo.get_version()
	# A fitting Edit canvas alone can still leave the right dock offscreen.
	tree.root.size = Vector2i(1920, 1080)
	await frames(tree, 15)
	var tab: Button = w.main_tab.button
	var tabs = EditorInterface.get_base_control().find_child("EditorMainScreenButtons", true, false)
	if tabs and tabs.get_parent().get_class() == "EditorTitleBar" and tabs.has_node("Edit"):
		assert(tab == tabs.get_node("Edit"), "Expected the stock Atelier tab")
	var caption_width := tab.get_combined_minimum_size().x if tab else 0.0
	for d in [Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(1280, 720), Vector2i(1024, 600)]:
		tree.root.size = d
		await frames(tree, 40)
		assert(tree.root.size == d)
		assert_fitted(w, d)
		if tab:
			assert(split.get_global_rect().end.x <= d.x, str([d, split.get_global_rect()]))
			assert(tab.text == "Edit" and tab.button_pressed and tab.icon)
			assert(not tab.clip_text or not tab.tooltip_text.is_empty())
	print("PASS Edit19 fits 1920x1080, 1366x768, 1280x720 and 1024x600 with bounded dock minima")
	if tab:
		EditorInterface.set_main_screen_editor("2D")
		await frames(tree, 15)
		assert(not tab.button_pressed and not w.active)
		await Buttons.click_button(tree, tab)
		assert(tab.button_pressed and w.active)
		EditorInterface.set_main_screen_editor("2D")
		await frames(tree, 15)
		EditorInterface.set_main_screen_editor("Edit")
		await frames(tree, 15)
		assert(tab.button_pressed and w.active and undo.get_version() == version)
	tree.root.size = Vector2i(1920, 1080)
	await frames(tree, 25)
	if tab:
		assert(not tab.clip_text and tab.get_combined_minimum_size().x == caption_width)
		assert(not tab.has_theme_constant_override("h_separation"))
		assert(not tab.has_theme_constant_override("icon_max_width"))
		for key in w.main_tab.STYLES:
			assert(not tab.has_theme_stylebox_override(key))
		print("PASS narrow Edit tab keeps the native name and click path, wide title restores all overrides")


static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var w=h.edit_screen
	var c=w.canvas
	var art=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var doc=art.document
	var ids=art.document.shapes[0].point_ids.duplicate()
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var v=undo.get_version()
	# Exercise the real editor root, not a standalone mock HBox. All four
	# hidden plugin tabs must no longer contribute stale wrapped-label minima.
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree,20)
	for dock in [h.workspace.layers.dock,h.workspace.library.dock,h.workspace.desk.dock,h.effect_context.dock]:
		assert(dock.get_combined_minimum_size().y<=100)
	var shared := {}
	var fx = h.influences
	var active = fx.soft.active
	var native_soft = [active.text, active.accessibility_name, fx.soft.level.heading.visible]
	var labels := {}
	for label in [h.joins.status, fx.hint, h.surface.status, h.weights.hint, h.warp_tool.hint, h.patch_tool.hint]:
		labels[label] = status_layout(label)
	for item in [h.pen.primitive_destination, h.snap.magnet, h.snap.radius, h.snap.options,
			h.pen.style_title, h.pen.apply_style, h.pen.fill_hex, h.pen.stroke_hex,
			h.group_keys.finish_button, h.weights.points.button, h.patch_tool.brush,
			h.joins.pick, h.joins.flip, h.joins.status, h.surface.brush, h.warp_tool.menu_button,
			h.warp_tool.clear_cubic, h.warp_tool.handles.radius, h.warp_tool.handles.strength, h.warp_tool.handles.falloff,
			fx.hint, fx.shapes, fx.edit, fx.guide, fx.mode, fx.row, fx.earlier, fx.later, fx.enabled,
			fx.soft.active, fx.soft.grab, fx.soft.materials, fx.soft.pin, fx.soft.paint, fx.soft.level, fx.assign_button,
			fx.heat.button, fx.heat.target, fx.heat.level, fx.heat.pin_toggle, fx.heat.brush_fields,
			h.weights.panel, h.weights.channel, h.weights.exact.panel, h.weights.draft_button,
			h.warp_tool.panel, h.joins, h.joins.save_button, h.patch_tool.panel, fx.panel,
			fx.travel, fx.travel_label, fx.apply_button, h.surface, h.surface.view, h.surface.pitch, h.surface.ink,
			h.keys.track, h.keys.source, h.keys.auto, h.clips.strip.exit_button, h.clips.frame_box]:
		shared[item] = [item.get_parent(), item.get_index(), item.custom_minimum_size]
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,40)
	assert(c.draw_pass>0 and c.rendered_ids.has(art.get_instance_id()))
	assert(Rect2(Vector2.ZERO,c.size).has_point(I.find_hit(h,art)),"Initial camera fit must show artwork in actual bounded canvas")
	var split = EditorInterface.get_base_control().find_child("DockHSplitMain", true, false)
	await check_window_sizes(tree, w, split, undo)
	# Programmatic reflow of the actual native splitter, in the disposable
	# editor only. Production code never changes dock offsets. Physical drag
	# remains a manual UI check.
	assert(split is SplitContainer and split.dragging_enabled)
	var offsets=split.split_offsets.duplicate()
	assert(offsets.size()>=2)
	var before_width=w.size.x
	var shifted=offsets.duplicate()
	shifted[0]+=70
	shifted[-1]-=70
	split.split_offsets=shifted
	await frames(tree,25)
	var narrow_width=w.size.x
	assert(narrow_width<before_width and w.size.y<=tree.root.size.y and c.size.x<w.size.x and w.body.size.x==w.size.x)
	split.split_offsets=offsets
	await frames(tree,25)
	assert(is_equal_approx(w.size.x,before_width))
	print("PASS Edit19: native divider offsets reflow real canvas ",before_width," → ",narrow_width," → ",w.size.x,"; restored original offsets (not physical drag)")
	# Initial fit must be in the actual canvas, and resizing must preserve
	# the view center without writing the document or scene.
	c.fit()
	var hit=I.find_hit(h,art)
	assert(Rect2(Vector2.ZERO,c.size).has_point(hit))
	I.select_and_compare(h,c,art)
	await frames(tree,10)
	var view=c.camera().affine_inverse()*(c.size*0.5)
	tree.root.size=Vector2i(1366,768)
	await frames(tree,25)
	assert((c.camera().affine_inverse()*(c.size*0.5)).is_equal_approx(view))
	assert(h.chosen==art and art.document==doc and undo.get_version()==v)
	print("PASS Edit19: view center preserved through actual editor resize; selected Art and scene history unchanged")
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,20)
	for id in w.category_buttons:
		w.category_buttons[id].pressed.emit()
		assert(w.category==id and w.category_buttons[id].button_pressed and h.chosen==art and w.mode=="pick")
		Buttons.check_groups(w)
		assert(undo.get_version()==v)
	print("PASS Edit19: view presets keep all tool families mounted, preserve selected Art and do not write history")
	w.category_buttons.draw.pressed.emit()
	assert(w.modes.nodes.get_parent() == w.tool_palette.groups.nodes and w.modes.nodes.tooltip_text.contains("(N)"))
	w.modes.nodes.pressed.emit()
	assert(w.mode=="nodes" and w.node_tools.visible and w.category=="draw" and h.chosen==art)
	w.category_buttons.rig.pressed.emit()
	assert(w.mode=="nodes" and w.category=="rig" and h.chosen==art and w.node_tools.visible)
	var key=InputEventKey.new()
	key.pressed=true
	key.alt_pressed=false
	key.keycode=KEY_N
	c.grab_focus()
	c._gui_input(key)
	assert(w.mode=="nodes" and w.category=="rig" and h.chosen==art)
	key.alt_pressed=true
	key.keycode=KEY_V
	c._gui_input(key)
	assert(w.mode=="pick" and h.chosen==art)
	key.alt_pressed=false
	key.keycode=KEY_N
	c.grab_focus()
	c._gui_input(key)
	assert(w.mode=="nodes" and w.category=="rig" and w.modes.nodes.is_visible_in_tree())
	print("PASS Edit19: Nodes and selection shortcuts preserve the chosen view")
	var view_bar = w.toolbar_view
	assert(view_bar.row.is_ancestor_of(h.snap.magnet) and view_bar.row.is_ancestor_of(h.pen.width))
	assert(view_bar.row.get_global_rect().end.y <= c.get_global_rect().position.y)
	assert(view_bar.footer.get_global_rect().position.y >= c.get_global_rect().end.y)
	assert(view_bar.footer.is_ancestor_of(w.strip) and view_bar.footer.is_ancestor_of(w.timeline_button))
	await Buttons.click_button(tree, view_bar.more)
	assert(view_bar.popup.visible and view_bar.popup.is_ancestor_of(h.snap.radius))
	assert(view_bar.popup.is_ancestor_of(h.pen.fill_hex) and h.pen.fill_hex.is_visible_in_tree())
	view_bar.popup.hide()
	await frames(tree, 5)
	assert(undo.get_version() == v and w.mode == "nodes" and h.chosen == art)
	w.modes.pick.pressed.emit()
	w.category_buttons.motion.pressed.emit()
	w.modes.motors.pressed.emit()
	await frames(tree,15)
	assert(w.mode=="motors" and w.locked and w.end_motion_button.is_visible_in_tree())
	assert(h.workspace.bottom_view.get_combined_minimum_size().y<=100 and h.workspace.bottom_view.is_visible_in_tree() and c.size.y>100)
	print("LAYOUT bottom open ",h.workspace.bottom_view.size," screen ",w.size," canvas ",c.size)
	var version=undo.get_version()
	w.category_buttons.draw.pressed.emit()
	assert(w.motion_visible() and w.mode=="motors" and w.category=="draw" and w.end_motion_button.is_visible_in_tree())
	assert(w.modes.nodes.disabled and undo.get_version()==version)
	w.end_motion_button.pressed.emit()
	await frames(tree,15)
	assert(not w.motion_visible() and not w.locked and w.mode=="pick" and undo.get_version()==version and art.document==doc)
	print("PASS Edit19: motion preview/lock survives browsing palettes; visible exit route returns to source without a write")
	# A visible tree node may still be fully clipped after opening the lower dock.
	tree.root.size = Vector2i(1280, 720)
	await frames(tree, 22)
	var origin = c.get_global_transform_with_canvas() * c.camera()
	await Buttons.click_button(tree, w.timeline_button)
	await frames(tree, 16)
	var clip = w.commands.clips
	assert(w.motion_visible() and clip.is_visible_in_tree() and clip.button_pressed)
	var rail: Rect2 = w.palette_scroll.get_global_rect()
	assert(rail.grow(1).encloses(clip.get_global_rect()), str([rail, clip.get_global_rect()]))
	assert((c.get_global_transform_with_canvas() * c.camera()).is_equal_approx(origin))
	w.palette_scroll.scroll_vertical = 0
	await frames(tree, 5)
	assert(w.palette_scroll.scroll_vertical == 0)
	await Buttons.click_button(tree, w.end_motion_button, w.exit_scroll)
	await frames(tree, 15)
	assert(not w.motion_visible() and h.chosen == art and undo.get_version() == version)
	tree.root.size = Vector2i(1920, 1080)
	await frames(tree, 22)
	print("PASS opening Timeline reveals the whole active command, leaves the view fixed and allows manual rail scroll")
	# Native dock content, not fake placeholders, stays accessible; using the
	# actual widgets must not return to the stale oversized minimum problem.
	for dock in [h.workspace.layers.dock,h.workspace.library.dock,h.workspace.desk.dock,h.effect_context.dock]:
		dock.make_visible()
		await frames(tree,15)
		assert(dock.is_visible_in_tree() and dock.get_combined_minimum_size().y<=100 and dock.get_child(0) is ScrollContainer)
		assert(w.size.y<=tree.root.size.y and w.get_global_rect().encloses(c.get_global_rect()))
	print("PASS Edit19: actual Layers/Library/Parameters/Effects docks open inside bounded editor shell")
	assert(art.document==doc and art.document.shapes[0].point_ids==ids)
	# Reproduce a strict inverse miss on a triangle boundary after a small
	# viewport round trip, and reject a point genuinely outside that triangle.
	var field=ReliefGeometry.new()
	field.field.posed=PackedVector2Array([Vector2.ZERO,Vector2(10,0),Vector2(0,10)])
	field.field.rest=field.field.posed.duplicate()
	field.field.triangles=PackedInt32Array([0,1,2])
	var near=Vector2(4,-0.00001)
	assert(not field.unmap(near).is_finite() and h.surface.cursor_material(field,near).is_equal_approx(Vector2(4,0)))
	assert(not h.surface.cursor_material(field,Vector2(4,-0.1)).is_finite())
	print("PASS Edit19: editor-only brush tolerance restores shared-edge cursor without modifying runtime inverse or accepting outside points")
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree,15)
	assert(not w.active and not w.visible and h.pen.style_row.get_parent()!=w.style_slot and h.brush_quick.bar.get_parent()!=w.brush_slot)
	assert(undo.get_version()==v)
	assert([active.text, active.accessibility_name, fx.soft.level.heading.visible] == native_soft)
	for label in labels:
		assert(status_layout(label) == labels[label])
	assert(h.workspace.desk.part[0].get_parent().visible)
	assert(h.warp_tool.cubic.visible and h.warp_tool.handles.level.visible and h.warp_tool.pick_button.visible)
	for item in shared:
		assert([item.get_parent(), item.get_index(), item.custom_minimum_size] == shared[item], str(item))
	print("PASS Edit19: More uses the original fields and releases every borrowed control at its native index")
	print("PASS Edit19: native 2D remains usable with shared controls restored; no scene or Art edits")
	tree.quit()
