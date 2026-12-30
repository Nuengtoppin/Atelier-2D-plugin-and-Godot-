@tool
extends RefCounted

const UI = preload("edit20_palette_check.gd")
const L = preload("res://addons/atelier/editor/localization.gd")


static func inspect_mesh(h,stem,history):
	var inspector=preload("edit21_inspector_check.gd")
	var image_layer=preload("res://addons/atelier/runtime/image_layer.gd")
	var tree=h.get_tree()
	var ctx=h.effect_context
	var fx=ctx.effects
	var old=stem.skin_data.duplicate(true)
	var version=history.get_version()
	h.focus(stem)
	await UI.frames(tree,12)
	var dock:Node=EditorInterface.get_inspector()
	while dock and not dock is EditorDock:dock=dock.get_parent()
	dock.make_visible()
	await UI.frames(tree,15)
	var panel=inspector.panel(h,stem)
	assert(panel and not panel.effects_button.disabled)
	panel.effects_button.pressed.emit()
	await UI.frames(tree,8)
	var i=ctx.data.find_custom(func(r):return r.action=="mesh")
	assert(i>=0 and ctx.data[i].extra.binding.owner==stem and ctx.data[i].members.size()==3,str(ctx.data))
	fx.entries[i].select(0)
	assert(fx.message.text.contains("Leaf") and not fx.edit.disabled)
	var other=stem.get_node("Leaf")
	other.set_meta("_edit_lock_",true)
	ctx.refresh()
	assert(ctx.widgets[i].disabled and ctx.data[i].block.contains("Leaf"))
	other.remove_meta("_edit_lock_")
	ctx.refresh()
	fx.entries[i].select(0)
	fx.open()
	await UI.frames(tree,12)
	assert(h.edit_screen.mode=="weights" and h.weights.target==stem)
	fx.overlay.button_pressed=false
	assert(not ctx.overlay_visible() and stem.skin_data==old)
	fx.overlay.button_pressed=true
	h.edit_screen.choose("pick")
	print("PASS Inspector: group owner, real members, locked sibling, shared editor and hidden handles")
	var bitmap=image_layer.new()
	var texture=Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
	texture.fill(Color.SKY_BLUE)
	bitmap.source=image_layer.ImageSource.new()
	assert(bitmap.source.encode(texture,Rect2(10,10,8,8),"swatch.png"))
	stem.add_child(bitmap)
	bitmap.owner=EditorInterface.get_edited_scene_root()
	h.focus(bitmap)
	await UI.frames(tree,8)
	ctx.show()
	ctx.refresh()
	assert(ctx.image_ready() and not ctx.read_ready() and not ctx.shape_pick.visible)
	assert(ctx.data.size()==1 and ctx.data[0].action=="mesh" and ctx.data[0].extra.binding.owner==stem,str(ctx.data))
	h.focus(stem.get_node("Vein"))
	ctx.refresh()
	assert(ctx.read_ready() and ctx.shape_pick.visible and ctx.art!=bitmap)
	bitmap.queue_free()
	await UI.frames(tree,10)
	assert(history.get_version()==version and stem.skin_data==old)
	print("PASS Inspector: PNG reports assigned mesh only, changing selection restores vector diagnostics")

static func check_details(h, art):
	var tree = h.get_tree()
	var w = h.edit_screen
	var bar = w.toolbar_view
	var box = w.canvas.get_global_rect()
	var camera = w.canvas.camera()
	var lattice = art.warp
	assert(lattice)
	h.focus(art)
	await UI.frames(tree)
	var pages = {
		"warp": h.warp_tool.panel, "joins": h.joins, "patch": h.patch_tool.panel,
		"soft": h.influences.panel, "surface": h.surface,
	}
	for id in pages:
		var page: Control = pages[id]
		await UI.click_button(tree, w.commands[id], w.palette_scroll)
		assert(w.category == "draw" and w.commands[id].button_pressed and page.is_visible_in_tree(), id)
		assert(not h.workspace.bottom_view.is_visible_in_tree() and w.canvas.get_global_rect() == box)
		for other in bar.page_details:
			assert(other.is_visible_in_tree() == (other == page))
		await UI.click_button(tree, bar.more)
		var body = bar.page_details[page]
		assert(body.is_visible_in_tree() and body.status.is_visible_in_tree())
		assert(Rect2i(Vector2i.ZERO, tree.root.size).encloses(Rect2i(bar.popup.position, bar.popup.size)))
		for spin: SpinBox in body.find_children("*", "SpinBox", true, false):
			if spin.is_visible_in_tree():
				var line := spin.get_line_edit()
				assert(is_zero_approx(line.get_scroll_offset()), line.text)
		await UI.menu_key(tree, KEY_ESCAPE)
		await UI.frames(tree, 5)
		assert(not bar.popup.visible and page.is_visible_in_tree() and w.commands[id].button_pressed)
		await UI.click_button(tree, w.done_button, w.exit_scroll)
		assert(w.mode == "pick" and not page.is_visible_in_tree() and not w.motion_visible())
		assert(w.canvas.get_global_rect() == box and w.canvas.camera().is_equal_approx(camera))
		assert(art.warp == lattice and h.chosen == art)
	print("PASS Deformation panels keep a single owner and fixed canvas while More opens and closes")


static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1280, 720)
	await UI.frames(tree, 45)
	var root = EditorInterface.get_edited_scene_root()
	var stem = root.get_node("daisy/Daisy/Stalk")
	var baseline = stem.skin_data.duplicate(true)
	var manager = h.get_undo_redo()
	var history = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var version = history.get_version()
	var a = h.weights
	var handles = a.cage_pose.handles
	var native := {}
	for item in [a.name_tag, a.cage_pose.brush, a.exact.mode, handles.level, handles.radius, handles.strength, handles.falloff,
			h.surface.amount, h.surface.sx, h.surface.view, h.joins.priority, h.patch_tool.length_box]:
		native[item] = [item.get_parent(), item.get_index(), item.custom_minimum_size]
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 22)
	var w = h.edit_screen
	var bar = w.toolbar_view
	h.focus(stem)
	await UI.frames(tree)
	await UI.click_button(tree, w.category_buttons.draw, w.category_scroll)
	var box = w.canvas.get_global_rect()
	var before = w.canvas.camera()
	await UI.click_button(tree, w.commands.weights, w.palette_scroll)
	assert(a.target == stem and stem.field and a.channel.item_count >= 2)
	var modes = [a.paint, a.points.button, a.cage_pose.button, a.exact.mode]
	for tool in [a.paint, a.cage_pose.button, a.points.button, a.paint, a.exact.mode]:
		await UI.click_button(tree, tool, bar.scroll)
		assert(w.mode == "weights" and w.category == "draw" and w.commands.weights.button_pressed)
		assert(modes.filter(func(b): return b.button_pressed) == [tool])
		assert(h.brush_quick.bar.is_visible_in_tree() == (tool == a.paint))
		assert(not a.radius.is_visible_in_tree() and not a.power.is_visible_in_tree())
		assert(a.name_tag.is_visible_in_tree() and a.name_tag.text==stem.name)
		assert(a.cage_pose.brush.is_visible_in_tree()==(tool==a.cage_pose.button))
		assert(handles.level.is_visible_in_tree() == (tool == a.cage_pose.button))
		assert(a.exact.panel.is_visible_in_tree() == (tool == a.exact.mode))
		assert(not h.workspace.bottom_view.is_visible_in_tree())
		assert(w.canvas.get_global_rect() == box and w.canvas.camera().is_equal_approx(before))
		var expected := L.t("Веса")
		if tool == a.cage_pose.button:
			expected = L.pair("Поза", "Pose")
			await UI.click_button(tree, handles.level, bar.scroll)
			await UI.select_item(tree, handles.level.get_popup(), handles.FRAME)
			assert(handles.level.selected == handles.FRAME and not handles.radius.editable)
		elif tool == a.points.button:
			expected = L.pair("Основа", "Base")
		elif tool == a.paint:
			assert(h.brush_quick.radius_source == a.radius and h.brush_quick.power_source == a.power)
			# A fresh manual mesh is unavailable on an already weighted layer.
			var initial_hint = a.hint.text
			await UI.more_action(tree, w, a.panel, a.draft_button.text)
			assert(a.hint.text != initial_hint, a.hint.text)
			assert(not a.draft_button.button_pressed and a.paint.button_pressed and a.hint.text != "")
		assert(bar.target.text == expected, str([tool.text, bar.target.text]))
		assert(stem.skin_data == baseline and history.get_version() == version)
	print("PASS Mesh keeps a single active modifier and correct write target across brush, pose, rest and numeric weights")
	await UI.click_button(tree, w.done_button, w.exit_scroll)
	await UI.frames(tree)
	assert(w.mode == "pick" and not a.editing() and stem.skin_data == baseline)
	await preload("deformer_layers_check.gd").open_owner(h, "weights", stem,
		[stem.get_node("Stem"), stem.get_node("Leaf"), stem.get_node("Vein")],
		[root.get_node("daisy/Daisy/Crown/Ray0")], history)
	await check_details(h, root.get_node("daisy/Daisy/Crown/Ray0"))
	await inspect_mesh(h,stem,history)
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree, 15)
	for item in native:
		assert([item.get_parent(), item.get_index(), item.custom_minimum_size] == native[item])
	assert(a.radius.visible and a.power.visible and a.pose_button.visible)
	assert(history.get_version() == version and not w.active)
	print("PASS Mesh returns the original controls to the native panel without a scene edit")
	tree.quit()
