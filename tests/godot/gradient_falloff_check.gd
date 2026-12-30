@tool
extends RefCounted
const Actions=preload("workspace_actions_check.gd")
const UI=preload("edit20_palette_check.gd")
const Events=preload("window_gesture_check.gd")
const InputUI=preload("edit_input_check.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")
const Paint=preload("res://addons/atelier/runtime/svg_paint.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	Input.use_accumulated_input=false
	await UI.frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var root=EditorInterface.get_edited_scene_root()
	var manager=h.get_undo_redo()
	var history:UndoRedo=manager.get_history_undo_redo(manager.get_object_history_id(root))
	var w=h.edit_screen
	var c=w.canvas
	var strip=w.strip
	var scroll=w.toolbar_view.scroll
	await UI.click_button(tree,w.category_buttons.draw)
	await Actions.tool(h,"rectangle")
	var a=c.global_position+c.camera()*Vector2(200,160)
	var b=c.global_position+c.camera()*Vector2(760,480)
	Actions.drag(a,b)
	await UI.frames(tree,10)
	var art=h.chosen
	assert(art and h.pen.style_target()==art.document.shapes[0])
	await Actions.tool(h,"gradient")
	await UI.select_item(tree,strip.kind.get_popup(),1)
	await UI.frames(tree,18)
	assert(strip.bar.is_visible_in_tree() and strip.handles.button_pressed)
	var initial=art.document.shapes[0]
	var base=initial.fill_gradient
	assert(base and base.kind==Paint.Kind.LINEAR and base.falloff==Paint.Falloff.Mode.LINEAR and not strip.sigma.visible)
	assert(scroll.is_ancestor_of(strip.channel) and scroll.is_ancestor_of(strip.kind) and scroll.is_ancestor_of(strip.falloff))
	print("PASS selected path gradient from public Edit menu and one contextual row")
	var action=history.get_current_action()
	await Actions.option(h,strip.falloff,Paint.Falloff.Mode.GAUSSIAN,scroll)
	if scroll.size.x>=1080*EditorInterface.get_editor_scale():
		assert(scroll.get_global_rect().encloses(strip.channel.get_global_rect()))
		assert(scroll.get_global_rect().encloses(strip.handles.get_global_rect()))
	await InputUI.type_value(tree,strip.sigma.get_line_edit(),"32",scroll)
	var paint=art.document.shapes[0].fill_gradient
	assert(history.get_current_action()==action+2 and paint.falloff==Paint.Falloff.Mode.GAUSSIAN and is_equal_approx(paint.sigma,0.32))
	assert(paint.stops.colors==base.stops.colors and paint.start==base.start and paint.end==base.end)
	assert(base.falloff==Paint.Falloff.Mode.LINEAR and strip.ramp.texture.gradient==paint.ramp())
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	assert(is_equal_approx(art.document.shapes[0].fill_gradient.sigma,0.4) and strip.sigma.value==40)
	await UI.click_button(tree,w.redo_button,w.category_scroll)
	assert(art.document.shapes[0].fill_gradient==paint and strip.sigma.value==32)
	print("PASS Gaussian width, unmodified anchors, Undo and Redo")
	await UI.click_button(tree,strip.add_stop,scroll)
	var middle=art.document.shapes[0].fill_gradient.stops
	assert(middle.get_point_count()==3 and middle.get_color(1).is_equal_approx(paint.sample(0.5)))
	await InputUI.type_value(tree,strip.location.get_line_edit(),"62",scroll)
	await InputUI.type_value(tree,strip.opacity.get_line_edit(),"35",scroll)
	var edited=art.document.shapes[0]
	var stops=edited.fill_gradient.stops
	assert(is_equal_approx(stops.get_offset(1),0.62) and stops.get_color(1).is_equal_approx(Color(middle.get_color(1),0.35)))
	assert(edited.fill==initial.fill and edited.stroke==initial.stroke and edited.width==initial.width and middle.get_color(1).a==1.0)
	await UI.click_button(tree,strip.remove_stop,scroll)
	assert(art.document.shapes[0].fill_gradient.stops.get_point_count()==2 and strip.remove_stop.disabled)
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	assert(art.document.shapes[0].fill_gradient.stops==stops)
	print("PASS add, move, edit alpha only, remove and restore a stop without repainting RGB or tint")
	await Actions.option(h,strip.kind,2,scroll)
	var radial=art.document.shapes[0].fill_gradient
	assert(radial.kind==Paint.Kind.RADIAL and radial.falloff==Paint.Falloff.Mode.GAUSSIAN and radial.sigma==paint.sigma)
	assert(radial.stops.offsets==stops.offsets and radial.stops.colors==stops.colors)
	var tip=c.global_position+strip.geometry().pts[2]
	Actions.drag(tip,tip-Vector2(42,0))
	await UI.frames(tree,8)
	var fill=art.document.shapes[0].fill_gradient
	assert(fill.radius<radial.radius and fill.sigma==radial.sigma and fill.stops.colors==stops.colors)
	print("PASS radial conversion and canvas handles keep the selected profile")
	await Actions.option(h,strip.channel,1,scroll)
	await Actions.option(h,strip.kind,1,scroll)
	await Actions.option(h,strip.falloff,Paint.Falloff.Mode.SMOOTH,scroll)
	var stroke=art.document.shapes[0].stroke_gradient
	assert(stroke.falloff==Paint.Falloff.Mode.SMOOTH and not strip.sigma.visible and art.document.shapes[0].fill_gradient==fill)
	await Actions.option(h,strip.channel,0,scroll)
	assert(strip.sigma.visible and strip.sigma.value==32 and strip.kind.selected==2)
	print("PASS independent Fill and Stroke geometry and transitions")
	await Actions.option(h,strip.stops,1,scroll)
	action=history.get_current_action()
	await UI.click_button(tree,strip.stop_color,scroll)
	assert(strip.stop_color.get_popup().visible and h.pen.preview)
	await InputUI.key(tree,KEY_ESCAPE)
	assert(not strip.stop_color.get_popup().visible and not h.pen.preview)
	assert(history.get_current_action()==action and art.document.shapes[0].fill_gradient==fill)
	print("PASS dismissing a stop picker keeps resource identity and history")
	await UI.click_button(tree,strip.stop_color,scroll)
	var popup=strip.stop_color.get_popup()
	var red=strip.stop_color.get_picker().find_children("*","HSlider",true,false)[0]
	var at=Vector2(popup.position)+red.get_global_rect().position+red.size*Vector2(0.25,0.5)
	Events.motion(at-Vector2.ONE,at,0)
	await UI.frames(tree,3)
	Actions.click(at)
	await UI.frames(tree,5)
	assert(h.pen.preview and history.get_current_action()==action and art.document.shapes[0].fill_gradient==fill)
	Actions.click(w.mode_caption.get_global_rect().get_center())
	await UI.frames(tree,10)
	var before=fill.stops.get_color(1)
	var after=art.document.shapes[0].fill_gradient.stops.get_color(1)
	assert(not popup.visible and history.get_current_action()==action+1)
	assert(after.r!=before.r and after.g==before.g and after.b==before.b and after.a==before.a,str([before,after]))
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	assert(art.document.shapes[0].fill_gradient==fill)
	print("PASS native RGB slider changes one component without rounding precise alpha or other RGB channels")
	var path="res://tests/proof/GradientFalloff.tscn"
	EditorInterface.save_scene_as(path,false)
	await UI.frames(tree,12)
	var saved=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var reopened=saved.get_node(root.get_path_to(art)).document.shapes[0]
	var loaded_fill=reopened.fill_gradient.signature()
	var loaded_stroke=reopened.stroke_gradient.signature()
	saved.free()
	assert(Diff.equal(loaded_fill,fill.signature()) and Diff.equal(loaded_stroke,stroke.signature()))
	print("PASS Save As and uncached scene reload retain both gradients")
	tree.quit()
