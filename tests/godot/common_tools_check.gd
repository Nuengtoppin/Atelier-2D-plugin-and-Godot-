@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const History=preload("native_history_check_helper.gd")

static func shot(tree,w,label):
	if DisplayServer.get_name()=="headless":return
	var path="user://common_%s_%s_%s.png"%[EditorInterface.get_editor_scale(),TranslationServer.get_tool_locale(),label]
	assert(tree.root.get_texture().get_image().save_png(path)==OK)
	print("SHOT ",ProjectSettings.globalize_path(path)," window=",tree.root.size," canvas=",w.canvas.size)

static func check_icons():
	var icons = preload("res://addons/atelier/editor/tabler_icons.gd")
	for glyph in icons.PATHS:
		var small: Texture2D = icons.icon(glyph, 16)
		var large: Texture2D = icons.icon(glyph, 20, Color.WHITE, 1.5)
		assert(small and large and small.get_size() == Vector2(16, 16) and large.get_size() == Vector2(30, 30), glyph)
		assert(icons.icon(glyph, 16) == small and icons.icon(glyph, 16, Color.GREEN) != small)
		if DisplayServer.get_name() != "headless":
			assert(small.get_image().get_used_rect().has_area() and large.get_image().get_used_rect().has_area(), glyph)
	assert(icons.icon("transform_point", 16) == icons.icon("transform-point", 16))
	print("PASS Tabler toolbar textures at 1x and 1.5x with separate scale and tint cache entries")

static func check(h):
	check_icons()
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var w=h.edit_screen
	var c=w.canvas
	var root=EditorInterface.get_edited_scene_root()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	assert(c.paper==Color.WHITE and c.stage_rect()==Rect2(0,0,960,640))
	assert(w.modes.frame.icon!=null and w.modes.frame.get_meta("atelier_icon_source","")=="tabler/transform-point")
	assert(not w.palette_buttons.fit.visible and w.commands.fit==w.palette_buttons.fit)
	assert(w.width_tool.visible and w.width_tool.icon!=null)
	print("PASS Approved Transform Point glyph, width entry and Fit command without permanent button")
	# Per-project brush metadata deliberately survives an editor restart. Make
	# this fixture independent of colors selected by any earlier test run.
	w.next_colors.swatches[0].color=Color("f09353")
	w.next_colors.swatches[0].color_changed.emit(Color("f09353"))
	await Buttons.click_button(tree,w.draw_buttons.rectangle,w.palette_scroll)
	c.offset=Vector2(80,50)
	c.zoom=1
	var a=c.global_position+c.offset+Vector2(150,145)
	var b=a+Vector2(240,0)
	UI.drag(tree,a-Vector2(70,60),a+Vector2(70,60))
	await UI.frames(tree)
	var first=h.chosen
	UI.drag(tree,b-Vector2(70,60),b+Vector2(70,60))
	await UI.frames(tree)
	var second=h.chosen
	assert(first!=second and first.document.shapes[0].fill==Color("f09353") and second.document.shapes[0].fill==Color("f09353"))
	var saved_defaults=h.pen.brush.duplicate()
	var first_fill=first.document.shapes[0].fill
	var second_fill=second.document.shapes[0].fill
	var default_version=history.get_version()
	w.next_colors.swatches[0].color=Color("214aaf")
	w.next_colors.swatches[0].color_changed.emit(Color("214aaf"))
	assert(h.pen.brush[0]==Color("214aaf") and first.document.shapes[0].fill==first_fill and second.document.shapes[0].fill==second_fill)
	assert(history.get_version()==default_version)
	w.next_colors.swatches[0].color_changed.emit(saved_defaults[0])
	print("PASS Next drawing colors do not recolor the previous path or edit scene history")
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	await Buttons.click_button(tree,w.strip.colors[5])
	assert(second.document.shapes[0].fill==Color("ce3548"))
	await Buttons.click_button(tree,w.fill_button,w.palette_scroll)
	assert(second.document.shapes[0].fill.a==0)
	var ids=second.document.shapes[0].point_ids.duplicate()
	var before=history.get_version()
	await Buttons.click_button(tree,w.bucket,w.palette_scroll)
	await Buttons.click_button(tree,w.strip.colors[13])
	assert(history.get_version()==before and w.bucket.button_pressed and not w.modes.pick.button_pressed)
	assert(h.pen.stroke.disabled and not h.pen.fill.disabled)
	var saved_color=first.document.shapes[0].fill
	first.set_meta("_edit_lock_",true)
	UI.click(tree,a)
	await UI.frames(tree)
	assert(first.document.shapes[0].fill==saved_color and history.get_version()==before and h.chosen==second)
	first.remove_meta("_edit_lock_")
	UI.click(tree,b)
	await UI.frames(tree)
	assert(second.document.shapes[0].fill==Color("3478df") and h.chosen==second)
	assert(History.native(w) and second.document.shapes[0].fill.a==0 and history.get_version()==before)
	assert(History.native(w,true) and second.document.shapes[0].point_ids==ids)
	print("PASS Bucket paints a transparent closed path once and keeps selected drawing and IDs")
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	await Buttons.click_button(tree,w.dropper,w.palette_scroll)
	var original=second.document.shapes[0].fill
	var sample_version=history.get_version()
	UI.click(tree,b)
	await UI.frames(tree)
	assert(second.document.shapes[0].fill==original and history.get_version()==sample_version and not w.dropper.button_pressed)
	print("PASS Identical sampled color leaves scene history unchanged")
	await Buttons.click_button(tree,w.dropper,w.palette_scroll)
	UI.click(tree,a)
	await UI.frames(tree)
	assert(not w.dropper.button_pressed and h.chosen==second and second.document.shapes[0].fill==first.document.shapes[0].fill)
	assert(History.native(w) and second.document.shapes[0].fill==original)
	assert(History.native(w,true))
	print("PASS Eyedropper samples another vector shape into the selected channel with Undo and Redo")
	# A gradient source is sampled at the click, not by copying its tint.
	h.focus(first)
	await UI.frames(tree)
	w.strip.kind.select(1)
	w.strip.kind.item_selected.emit(1)
	await UI.frames(tree)
	var gradient=first.document.shapes[0].fill_gradient
	assert(gradient)
	h.focus(second)
	await UI.frames(tree)
	await Buttons.click_button(tree,w.dropper,w.palette_scroll)
	UI.click(tree,a)
	await UI.frames(tree)
	assert(second.document.shapes[0].fill.is_equal_approx(gradient.stops.sample(0.5)))
	assert(History.native(w) and History.native(w))
	await UI.frames(tree)
	assert(first.document.shapes[0].fill_gradient==null)
	var image=Image.create_empty(2,2,false,Image.FORMAT_RGBA8)
	image.fill(Color("62a5dc"))
	var source=preload("res://addons/atelier/runtime/image_source.gd").new()
	assert(source.encode(image,Rect2(90,100,80,80),"test.png"))
	var layer=preload("res://addons/atelier/runtime/image_layer.gd").new()
	layer.source=source
	root.add_child(layer)
	layer.owner=root
	await UI.frames(tree)
	await Buttons.click_button(tree,w.dropper,w.palette_scroll)
	UI.click(tree,a)
	await UI.frames(tree)
	assert(second.document.shapes[0].fill.is_equal_approx(Color("62a5dc")) and History.native(w))
	layer.free()
	await UI.frames(tree)
	print("PASS Gradient and undeformed PNG sampling preserve the source and undo on the destination")
	before=history.get_version()
	await Buttons.click_button(tree,w.magnifier,w.palette_scroll)
	var anchor=c.camera().affine_inverse()*(a-c.global_position)
	UI.click(tree,a)
	await UI.frames(tree)
	assert(c.zoom>1 and (c.camera()*anchor).distance_to(a-c.global_position)<0.01)
	await Buttons.click_button(tree,w.hand_tool,w.palette_scroll)
	var prior=c.offset
	UI.drag(tree,a,a+Vector2(34,21))
	await UI.frames(tree)
	assert(c.offset.distance_to(prior+Vector2(34,21))<0.01 and not w.magnifier.button_pressed)
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	assert(not w.hand_tool.button_pressed and history.get_version()==before)
	print("PASS Hand and Zoom preserve history and cursor anchor")
	for width in [1920,1280]:
		tree.root.size=Vector2i(width,1080 if width==1920 else 720)
		await UI.frames(tree,28)
		c.fit()
		await UI.frames(tree)
		var view=c.get_global_transform_with_canvas()*c.camera()
		for id in ["draw","rig","deform","motion","draw"]:
			await Buttons.click_button(tree,w.category_buttons[id],w.category_scroll)
			await UI.frames(tree,10)
			assert(w.category==id and h.chosen==second)
			assert((c.get_global_transform_with_canvas()*c.camera()).is_equal_approx(view),str([width,id]))
			if id=="draw":
				for tile in w.strip.colors:assert(w.get_global_rect().encloses(tile.get_global_rect()))
			await shot(tree,w,str(width)+"_"+id)
			for key in ["pick","frame","nodes","pen","pencil","erase_path","rectangle","ellipse","bucket","dropper","hand","zoom"]:
				var tool=w.palette_buttons[key]
				assert(tool.is_visible_in_tree() and w.persistent_tools.is_ancestor_of(tool))
				assert(w.palette_scroll.get_global_rect().encloses(tool.get_global_rect()),str([id,key,tool.get_global_rect(),w.palette_scroll.get_global_rect()]))
	await Buttons.click_button(tree,w.category_buttons.motion,w.category_scroll)
	await UI.frames(tree)
	assert(w.category == "motion" and not w.motion_visible() and not w.timeline_button.button_pressed)
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(w.mode=="nodes" and not w.motion_visible() and h.chosen==second)
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	assert(history.get_version()==before and not w.locked)
	print("PASS Common tools stay visible across Draw Rig Deform Motion at both window sizes")
	EditorInterface.save_scene_as("res://CommonToolsProof.tscn",false)
	await UI.frames(tree)
	var copy=ResourceLoader.load("res://CommonToolsProof.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored=copy.get_node(root.get_path_to(second)).document.shapes[0]
	assert(stored.point_ids==ids and stored.fill.is_equal_approx(first.document.shapes[0].fill))
	copy.free()
	print("PASS Save and reopen preserve artwork without editor controls")
	tree.quit()
