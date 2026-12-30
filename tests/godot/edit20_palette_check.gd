@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Layer=preload("res://addons/atelier/runtime/layer.gd")

static func frames(tree,n=12):
	for i in n:await tree.process_frame

static func menu_key(tree, code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await tree.process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await tree.process_frame


static func select_item(tree, popup: PopupMenu, index: int):
	assert(popup.visible and index >= 0 and not popup.is_item_disabled(index))
	for i in popup.item_count + 1:
		if popup.get_focused_item() == index:
			break
		await menu_key(tree, KEY_DOWN)
	assert(popup.get_focused_item() == index, str([popup.get_focused_item(), index, popup.item_count]))
	await menu_key(tree, KEY_ENTER)
	await frames(tree, 8)
	assert(not popup.visible)


static func open_command(tree, b: Button, clip: Control):
	var group = b.get_parent()
	if group.id == "shapes":
		if not group.arrow.is_visible_in_tree():
			await click_button(tree, group.face, clip)
		clip = group.arrow.get_parent().get_parent()
		assert(clip is ScrollContainer and not group.is_ancestor_of(group.arrow))
	assert(group.arrow and group.arrow.is_visible_in_tree() and not group.arrow.disabled)
	# Move onto the menu button before pressing it. A tool change can
	# reflow the palette while the pointer is still over the canvas.
	if clip is ScrollContainer and clip.is_ancestor_of(group.arrow):
		clip.ensure_control_visible(group.arrow)
		await frames(tree, 5)
	var motion := InputEventMouseMotion.new()
	motion.position = group.arrow.get_global_rect().get_center()
	motion.global_position = motion.position
	motion.relative = motion.position - tree.root.get_mouse_position()
	tree.root.push_input(motion, true)
	await frames(tree, 3)
	assert(tree.root.gui_get_hovered_control() == group.arrow, str([b.id, motion.position, group.arrow.get_global_rect(), tree.root.gui_get_hovered_control()]))
	await click_button(tree, group.arrow, clip)
	var menu: PopupMenu = group.arrow.get_popup()
	var index: int = group.items.find(b)
	assert(menu.visible and index >= 0 and menu.get_item_metadata(index) == b.get_meta("atelier_command"))
	await select_item(tree, menu, index)
	assert(not group.arrow.disabled)
	check_face(b)


static func check_face(b: Button):
	var group = b.get_parent()
	assert(group.preferred == b, b.accessibility_name)
	var active = group.items.filter(func(item): return item.toggle_mode and item.id != "bones" and item.button_pressed)
	assert(active.size() <= 1 and group.face.is_visible_in_tree())
	if active:
		assert(group.face == active[0])
	else:
		assert(group.face == b)


static func check_groups(w):
	var family_ids := ["select", "pen", "nodes", "shapes", "color", "erase", "bones", "deform", "connections", "motion", "navigation"]
	assert(w.tool_palette.groups.keys() == family_ids)
	var commands := {}
	for id in family_ids:
		var group = w.tool_palette.groups[id]
		assert(group.get_parent() == w.persistent_tools and group.is_visible_in_tree(), id)
		assert(group.face.is_visible_in_tree() and group.items.has(group.face), id)
		assert(group.items.filter(func(b): return b.is_visible_in_tree()) == [group.face])
		if group.items.size() > 1:
			if id == "shapes":
				assert(group.arrow == w.toolbar_view.shape_kind and w.toolbar_view.scroll.is_ancestor_of(group.arrow))
				assert(group.arrow.is_visible_in_tree() == (w.mode in ["rectangle", "ellipse"] and w.color_tools.active == ""))
			else:
				assert(group.arrow.is_visible_in_tree())
			assert(group.arrow.icon and not group.arrow.disabled)
			w.tool_palette.populate(group)
			assert(group.arrow.get_popup().item_count == group.items.size())
		for i in group.items.size():
			var b = group.items[i]
			assert(b == w.commands[b.id] and b == w.palette_buttons[b.id] and not commands.has(b.id))
			assert(b.icon and b.text.is_empty() and not b.accessibility_name.is_empty() and not b.tooltip_text.is_empty(), b.id)
			assert(b.handler.is_valid() and b.get_meta("atelier_icon_source", "").begins_with("tabler/"))
			if group.arrow:
				var popup: PopupMenu = group.arrow.get_popup()
				assert(popup.get_item_metadata(i) == b.id and popup.is_item_disabled(i) == b.disabled, b.id)
				assert(popup.get_item_tooltip(i) == b.tooltip_text, b.id)
				if b.disabled:
					assert(popup.get_item_tooltip(i).contains(w.unavailable(b.id)), b.id)
				if b.disabled:
					assert(not w.unavailable(b.id).is_empty() and popup.get_item_text(i).contains(w.unavailable(b.id)))
			commands[b.id] = true
	var legacy = w.commands.outline
	assert(legacy == w.draw_buttons.outline and not legacy.visible and legacy.handler.is_valid())
	assert(legacy.get_parent() == w.tool_palette.groups.pen and not commands.has("outline") and commands.has("form"))
	var taper = w.commands.taper
	assert(not taper.visible and taper.handler.is_valid() and taper.get_parent() == w.tool_palette.groups.nodes)
	assert(not commands.has("taper") and commands.has("nodes") and commands.size() + 2 == w.commands.size())


# Reach a grouped command through its real menu when another tool is on
# the button. Scroll the owning control first, just as on a small window.
static func click_button(tree, b: Button, clip: Control = null):
	assert(not b.disabled, b.tooltip_text)
	if not b.is_visible_in_tree() and b.has_meta("atelier_command"):
		await open_command(tree, b, clip)
		return
	assert(b.is_visible_in_tree(), b.tooltip_text)
	if clip is ScrollContainer and clip.is_ancestor_of(b) and not clip.get_global_rect().encloses(b.get_global_rect()):
		clip.ensure_control_visible(b)
		await frames(tree, 5)
	var visible=b.get_global_rect()
	if clip:visible=visible.intersection(clip.get_global_rect())
	assert(visible.size.x>8 and visible.size.y>8)
	var e=InputEventMouseButton.new()
	e.position=visible.get_center()
	e.button_index=MOUSE_BUTTON_LEFT
	# The editor owns the embedded More subwindow. Send the pointer through
	# its normal hover and hit tests, including any scroll offset.
	var window := b.get_window()
	if window != tree.root:
		e.position += Vector2(window.position)
		e.global_position = e.position
		var motion := InputEventMouseMotion.new()
		motion.position = e.position
		motion.global_position = e.position
		motion.relative = Vector2(4, 6)
		motion.screen_relative = motion.relative
		motion.velocity = motion.relative * 60
		motion.screen_velocity = motion.velocity
		Input.parse_input_event(motion)
		await frames(tree, 3)
		assert(window.gui_get_hovered_control() == b and b.is_hovered(), b.text)
	for pressed in [true, false]:
		e.pressed = pressed
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		if window == tree.root:
			tree.root.push_input(e, true)
		else:
			Input.parse_input_event(e)
		if pressed:
			await tree.process_frame
	await frames(tree,10)

static func more_action(tree, w, page: Control, caption: String):
	var bar = w.toolbar_view
	# The previous tool can have a different exit row and More button width.
	await frames(tree, 8)
	var controls = bar.page_details[page]
	var previous = w.canvas.get_global_rect()
	await click_button(tree, bar.more)
	assert(bar.popup.visible and controls.is_visible_in_tree() and not w.host.workspace.bottom_view.is_visible_in_tree())
	for b in controls.find_children("*", "Button", true, false):
		if b.text == caption and b.is_visible_in_tree():
			await click_button(tree, b, controls)
			if bar.popup.visible:
				await menu_key(tree, KEY_ESCAPE)
			await frames(tree, 8)
			assert(page.is_visible_in_tree() and not bar.popup.visible and w.canvas.get_global_rect() == previous)
			return
	assert(false, "Missing visible action " + caption)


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
	var l=h.workspace.layers
	var art=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var doc=art.document
	var parent=art.get_parent()
	var ids=art.document.shapes[0].point_ids.duplicate()
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=undo.get_version()
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,40)
	assert(w.active and c.rendered_ids.has(art.get_instance_id()))
	for id in ["keys", "group_keys", "motors", "clips", "xy"]:
		assert(w.modes[id].get_parent() == w.tool_palette.groups.motion, id)
	for exit in [w.end_key_button, w.resume_key_button, w.end_motion_button]:
		assert(w.exit_scroll.is_ancestor_of(exit))
	var expected = [
		"pick", "marquee", "lasso", "frame", "scissors", "parent", "outer", "pen", "pencil", "line", "outline", "form",
		"nodes", "width", "taper", "rectangle", "ellipse", "bucket", "dropper", "fill", "stroke", "gradient",
		"erase_path", "chain", "joint", "bind", "pose", "branch", "create_figure", "bones", "warp", "weights",
		"surface", "fx", "soft", "heat", "joins", "stitch_points", "stitch_edges", "stitch_fork", "slide",
		"patch", "magnet", "join", "keys", "group_keys", "parameters", "xy", "motors", "clips", "hand", "zoom", "fit"
	]
	assert(w.commands.size() == expected.size() and w.commands.keys().all(func(id): return id in expected))
	assert(w.palette_scroll.get_parent() == w.body and c.get_parent() == w.body)
	assert(w.commands.fit == w.palette_buttons.fit and w.width_tool == w.palette_buttons.width)
	assert(w.palette_scroll.get_global_rect().end.x <= c.get_global_rect().position.x)
	assert(w.commands.pen == w.modes.pen and w.commands.pencil == w.draw_buttons.pencil)
	assert(w.tool_palette.groups.pen.items.map(func(item):return item.id)==["line","pen","pencil","form"])
	assert(w.commands.rectangle.icon!=w.commands.ellipse.icon)
	w.tool_palette.populate(w.tool_palette.groups.shapes)
	var shape_popup=w.tool_palette.groups.shapes.arrow.get_popup()
	for i in shape_popup.item_count:assert(shape_popup.get_item_icon(i)!=null)
	check_groups(w)
	assert(w.mode_caption.is_visible_in_tree() and undo.get_version() == version)
	assert(w.commands.scissors.family == "select" and w.commands.scissors.icon != null)
	print("PASS Edit20: one rail with 11 families, %d distinct commands, labelled icons and live disabled reasons" % expected.size())
	var prior_layout=EditorInterface.distraction_free_mode
	c.view_command(15)
	await frames(tree,12)
	assert(EditorInterface.distraction_free_mode!=prior_layout)
	c.view_command(15)
	await frames(tree,16)
	assert(EditorInterface.distraction_free_mode==prior_layout and undo.get_version()==version)
	c.fit()
	var fitted=c.camera()
	c.offset += Vector2(80, 40)
	await open_command(tree, w.commands.fit, w.palette_scroll)
	assert(w.tool_palette.groups.navigation.face == w.commands.fit)
	assert(c.camera().is_equal_approx(fitted))
	c.offset+=Vector2(-30,60)
	var fit_key=InputEventKey.new()
	fit_key.keycode=KEY_F
	fit_key.pressed=true
	c._gui_input(fit_key)
	assert(c.camera().is_equal_approx(fitted))
	I.select_and_compare(h,c,art)
	await click_button(tree,w.category_buttons.rig)
	assert(w.category=="rig" and w.mode=="pick" and h.chosen==art)
	check_groups(w)
	await click_button(tree,w.category_buttons.draw)
	await click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(w.mode=="nodes" and h.nodes.art==art and not w.mode_caption.text.is_empty() and w.mode_caption.tooltip_text==w.modes.nodes.accessibility_name)
	await click_button(tree,w.category_buttons.deform)
	assert(w.category=="deform" and w.mode=="nodes" and h.chosen==art and w.node_tools.visible)
	check_groups(w)
	var key=InputEventKey.new()
	key.alt_pressed=false
	key.pressed=true
	key.keycode=KEY_N
	c.grab_focus()
	c._gui_input(key)
	await frames(tree)
	assert(w.category=="deform" and w.mode=="nodes" and h.chosen==art and undo.get_version()==version)
	print("PASS Edit20: native clicks and shortcuts keep the selected view and drawing")
	for dim in [Vector2i(1920,1080),Vector2i(1366,768),Vector2i(1024,600)]:
		tree.root.size=dim
		await frames(tree,25)
		assert(w.size.x<=dim.x and w.size.y<=dim.y and w.body.get_global_rect().encloses(c.get_global_rect()))
		assert(w.palette_scroll.size.x<100*EditorInterface.get_editor_scale() and c.size.x>100 and c.size.y>100)
		print("LAYOUT Edit20 ",dim," rail ",w.palette_scroll.size," canvas ",c.size)
	# At the smallest layout, selected node settings reduce the available
	# vertical space. If the native 600 px window still fits all buttons,
	# reduce the disposable test window further to force genuine overflow.
	if w.palette_scroll.get_v_scroll_bar().max_value<=w.palette_scroll.get_v_scroll_bar().page:
		tree.root.size=Vector2i(1024,480)
		await frames(tree,25)
	# Larger controls still need to scroll when the shorter palette fits.
	var normal_height=w.tool_palette.groups.pen.face.custom_minimum_size.y
	if w.palette_scroll.get_v_scroll_bar().max_value<=w.palette_scroll.get_v_scroll_bar().page:
		w.tool_palette.groups.pen.face.custom_minimum_size.y=w.palette_scroll.size.y
		await frames(tree,15)
	assert(w.palette_scroll.get_v_scroll_bar().max_value>w.palette_scroll.get_v_scroll_bar().page)
	w.palette_scroll.ensure_control_visible(w.tool_palette.groups.navigation)
	await frames(tree)
	assert(w.palette_scroll.scroll_vertical>0)
	var initial_fill=art.document.shapes[0].fill
	await click_button(tree,w.fill_button,w.palette_scroll)
	assert(art.document.shapes[0].fill.a==0 and initial_fill.a>0 and art.document.shapes[0].point_ids==ids)
	w.tool_palette.groups.pen.face.custom_minimum_size.y=normal_height
	NativeHistory.run(w)
	assert(art.document.shapes[0].fill==initial_fill and undo.get_version()==version)
	print("PASS Edit20: three real editor sizes; last family reached by rail scroll and hidden fill reached by native menu input, Undo restores")
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,25)
	w.modes.pick.pressed.emit()
	l.show()
	await frames(tree,15)
	assert(l.edit_controls and l.edit_row.is_visible_in_tree() and l.layer_filter.is_visible_in_tree())
	for row in l.legacy_rows:assert(not row.visible)
	assert(l.earlier.get_parent()==l.edit_row and l.later.get_parent()==l.edit_row)
	var layer_menu=l.edit_more.get_popup()
	for id in [l.RENAME,l.FRONT,l.BACK,l.GROUP_LAYERS,l.UNGROUP_LAYERS,l.DRAW_ORDER_GROUP,l.MOVE_PARENT]:
		var index=layer_menu.get_item_index(id)
		assert(index>=0 and not layer_menu.is_item_disabled(index))
	for i in layer_menu.item_count:
		if not layer_menu.is_item_separator(i) and layer_menu.get_item_id(i) not in [l.RENAME,l.FRONT,l.BACK,l.GROUP_LAYERS,l.UNGROUP_LAYERS,l.DRAW_ORDER_GROUP,l.MOVE_PARENT]:
			assert(layer_menu.is_item_disabled(i))
	var band=root.get_node("Figure_Copy/sleeve/Sleeve/Cuff/Band")
	var shade=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Shade")
	l.items[parent].collapsed=true
	var before_order=l.order.duplicate()
	l.layer_filter.text="Band"
	l.layer_filter.text_changed.emit("Band")
	await frames(tree)
	assert(l.items[band].visible and l.items[art].visible and not l.items[shade].visible and not l.items[parent].collapsed)
	assert(h.chosen==art and l.order==before_order and art.get_parent()==parent and undo.get_version()==version)
	l.layer_filter.text=""
	l.layer_filter.text_changed.emit("")
	assert(l.items[shade].visible and l.items[parent].collapsed and l.items[art].is_selected(0))
	print("PASS Edit20: compact Layers dock hides old draw controls, search shows matching branches and selected Art, restores fold state without edits")
	# Existing guarded creation routes are used from the layer row, not a
	# renamed text button on a private mirror hierarchy.
	var outer=l.box.get_parent() as ScrollContainer
	outer.ensure_control_visible(l.edit_row)
	await frames(tree)
	await click_button(tree,l.edit_folder,outer)
	var folder=h.chosen
	assert(folder is Layer and not folder is Art and folder!=parent and folder.is_inside_tree())
	await click_button(tree,l.edit_new,outer)
	var created=h.chosen
	assert(created is Art and created.get_parent()==folder and w.mode=="pen")
	NativeHistory.run(w)
	assert(not created.is_inside_tree())
	NativeHistory.run(w)
	assert(not folder.is_inside_tree())
	assert(art.get_parent()==parent and art.document.shapes[0].point_ids==ids)
	h.picking.select_nodes([art])
	h.sync()
	await frames(tree)
	print("PASS Edit20: native layer row creates real folder and drawing/Pen, existing Undo removes both; no duplicate model")
	await click_button(tree,w.category_buttons.motion)
	await click_button(tree,w.modes.motors,w.palette_scroll)
	assert(w.motion_visible() and w.locked and w.end_motion_button.is_visible_in_tree() and w.exit_scroll.visible)
	check_groups(w)
	await click_button(tree,w.category_buttons.draw)
	assert(w.category=="draw" and w.mode=="motors" and w.modes.nodes.disabled and l.edit_new.disabled and l.edit_folder.disabled)
	await click_button(tree,w.end_motion_button,w.exit_scroll)
	assert(not w.motion_visible() and not w.locked and not w.exit_scroll.visible)
	print("PASS Edit20: preview lock still guards node/layer creation while browsing; separate native exit stays reachable")
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree,20)
	assert(not w.active and not c.is_processing() and not l.edit_controls and not l.layer_filter.visible and not l.edit_row.is_visible_in_tree())
	for row in l.legacy_rows:assert(not row.visible)
	assert(l.earlier.get_parent()==l.style_bar and l.later.get_parent()==l.style_bar and l.list.get_parent()==l.box)
	assert(art.get_parent()==parent and art.document.shapes[0].point_ids==ids and art.document.shapes[0].fill==initial_fill)
	print("PASS Edit20: native 2D hides legacy layer controls; original scroll/tree and author data preserved")
