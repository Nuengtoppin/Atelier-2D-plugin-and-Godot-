@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Layer=preload("res://addons/atelier/runtime/layer.gd")

static func frames(tree,n=12):
	for i in n:await tree.process_frame

# Send genuine native Window input to the currently visible Button. This
# exercises the same GUI routing as a mouse click, not a pressed.emit stub.
static func click_button(tree,b:Button,clip:Control=null):
	assert(b.is_visible_in_tree() and not b.disabled)
	var visible=b.get_global_rect()
	if clip:visible=visible.intersection(clip.get_global_rect())
	assert(visible.size.x>8 and visible.size.y>8)
	var e=InputEventMouseButton.new()
	e.position=visible.get_center()
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.pressed=true
	tree.root.push_input(e,true)
	await tree.process_frame
	e.pressed=false
	e.button_mask=0
	tree.root.push_input(e,true)
	await frames(tree,10)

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
		assert(w.modes[id].get_parent() == w.category_rows.motion, id)
	for exit in [w.end_key_button, w.resume_key_button, w.end_motion_button]:
		assert(w.exit_scroll.is_ancestor_of(exit))
	var persistent=["pick","frame","marquee","lasso","nodes","width","pen","pencil","erase_path","rectangle","ellipse","bucket","dropper","hand","zoom","fill"]
	var expected=persistent+["fit","create_figure","bones","chain","joint","bind","pose","warp","weights","fx","joins","patch","surface","keys","group_keys","motors","clips","xy"]
	assert(w.palette_buttons.size()==34 and w.palette_buttons.size()==expected.size() and w.palette_buttons.keys().all(func(id):return id in expected))
	assert(w.palette_scroll.get_parent()==w.body and c.get_parent()==w.body)
	assert(not w.palette_buttons.fit.visible and w.commands.fit==w.palette_buttons.fit and w.width_tool==w.palette_buttons.width)
	var unique={}
	for b in w.palette_buttons.values():unique[b.get_instance_id()]=true
	assert(unique.size()==expected.size())
	assert(w.palette_scroll.get_global_rect().end.x<=c.get_global_rect().position.x)
	for id in w.palette_buttons:
		var b=w.palette_buttons[id]
		assert(b.icon!=null and b.text.is_empty() and not b.accessibility_name.is_empty() and not b.tooltip_text.is_empty(),"Missing icon/label: "+id)
		assert(w.palette_stack.is_ancestor_of(b) or w.family_tools.is_ancestor_of(b))
	for id in persistent:
		assert(w.palette_buttons[id].is_visible_in_tree() and w.persistent_tools.is_ancestor_of(w.palette_buttons[id]),"Missing persistent tool: "+id)
	print("TOOLS Edit20: ",w.palette_buttons.keys()," / ",w.palette_buttons.values().map(func(b):return b.accessibility_name))
	assert(w.mode_caption.is_visible_in_tree() and undo.get_version()==version)
	print("PASS Edit20: one real vertical mode palette, 34 labelled icons including command-only Fit, 16 persistent tools and independent status")
	w.build_command_menu()
	assert(w.commands.size()==w.modes.size()+9 and w.commands.pen==w.modes.pen)
	var prior_layout=EditorInterface.distraction_free_mode
	c.view_command(15)
	await frames(tree,12)
	assert(EditorInterface.distraction_free_mode!=prior_layout)
	c.view_command(15)
	await frames(tree,16)
	assert(EditorInterface.distraction_free_mode==prior_layout and undo.get_version()==version)
	c.fit()
	var fitted=c.camera()
	var command_popup=w.command_menu.get_popup()
	var fit_index=-1
	for i in command_popup.item_count:
		if command_popup.get_item_metadata(i)=="fit":fit_index=i
	assert(fit_index>=0 and not command_popup.is_item_disabled(fit_index))
	c.offset+=Vector2(80,40)
	command_popup.id_pressed.emit(command_popup.get_item_id(fit_index))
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
	for id in persistent:
		assert(w.palette_buttons[id].is_visible_in_tree() and w.persistent_tools.is_ancestor_of(w.palette_buttons[id]),"Missing persistent tool in Rig: "+id)
	await click_button(tree,w.category_buttons.draw)
	await click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(w.mode=="nodes" and h.nodes.art==art and w.mode_caption.text==w.modes.nodes.accessibility_name)
	await click_button(tree,w.category_buttons.deform)
	assert(w.category=="deform" and w.mode=="nodes" and h.chosen==art and w.node_tools.visible)
	for id in persistent:
		assert(w.palette_buttons[id].is_visible_in_tree() and w.persistent_tools.is_ancestor_of(w.palette_buttons[id]),"Missing persistent tool in Deform: "+id)
	var key=InputEventKey.new()
	key.alt_pressed=false
	key.pressed=true
	key.keycode=KEY_N
	c.grab_focus()
	c._gui_input(key)
	await frames(tree)
	assert(w.category=="draw" and w.mode=="nodes" and h.chosen==art and undo.get_version()==version)
	print("PASS Edit20: actual native clicks select mode and nodes, browsing another palette preserves tool/selection; shortcut reveals its palette")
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
	var normal_height=w.modes.pen.custom_minimum_size.y
	if w.palette_scroll.get_v_scroll_bar().max_value<=w.palette_scroll.get_v_scroll_bar().page:
		w.modes.pen.custom_minimum_size.y=w.palette_scroll.size.y
		await frames(tree,15)
	assert(w.palette_scroll.get_v_scroll_bar().max_value>w.palette_scroll.get_v_scroll_bar().page)
	w.palette_scroll.ensure_control_visible(w.fill_button)
	await frames(tree)
	assert(w.palette_scroll.scroll_vertical>0)
	var initial_fill=art.document.shapes[0].fill
	await click_button(tree,w.fill_button,w.palette_scroll)
	assert(art.document.shapes[0].fill.a==0 and initial_fill.a>0 and art.document.shapes[0].point_ids==ids)
	w.modes.pen.custom_minimum_size.y=normal_height
	NativeHistory.run(w)
	assert(art.document.shapes[0].fill==initial_fill and undo.get_version()==version)
	print("PASS Edit20: three real editor sizes; last drawing tool reached through actual narrow rail scrolling and native click, Undo restores")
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
	await click_button(tree,w.modes.motors,w.family_scroll)
	assert(w.motion_visible() and w.locked and w.end_motion_button.is_visible_in_tree() and w.exit_scroll.visible)
	for id in persistent:
		assert(w.palette_buttons[id].is_visible_in_tree() and w.persistent_tools.is_ancestor_of(w.palette_buttons[id]),"Missing persistent tool in Motion: "+id)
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
