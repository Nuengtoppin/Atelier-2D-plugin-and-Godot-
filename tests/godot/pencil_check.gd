@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const History=preload("native_history_check_helper.gd")
const Drawing=preload("drawing_hierarchy_check.gd")

static func brush_shelf(h, history, art):
	var tree = h.get_tree()
	var lib = h.workspace.library
	var settings = EditorInterface.get_editor_settings()
	var old = lib.brush_list()
	settings.set_project_metadata("atelier_pen", lib.BRUSH_KEY, [])
	var version = history.get_version()
	var doc = art.document
	var ink = h.workspace.layers.pencil_options
	lib.dock.make_visible()
	await UI.frames(tree, 6)
	assert(lib.brush_row.is_visible_in_tree())
	h.pen.stroke.color = Color("427ed080")
	h.pen.stroke.color_changed.emit(h.pen.stroke.color)
	h.pen.width.value = 6.5
	h.pen.brush_cap = "square"
	h.pen.brush_join = "bevel"
	ink.quick_preset(1)
	ink.smoothing = 63
	ink.simplicity = 1.25
	await Buttons.click_button(tree, lib.save_brush)
	assert(lib.brush_list().size() == 1)
	await Buttons.click_button(tree, lib.save_brush)
	assert(lib.brush_list().size() == 1)
	ink.quick_preset(0)
	ink.draw_fill = true
	h.pen.stroke.color = Color.ORANGE_RED
	h.pen.stroke.color_changed.emit(h.pen.stroke.color)
	h.pen.width.value = 17
	h.pen.brush_cap = "round"
	h.pen.brush_join = "round"
	await Buttons.click_button(tree, lib.save_brush)
	assert(lib.brush_list().size() == 2)
	await Buttons.click_button(tree, lib.brushes)
	await Buttons.select_item(tree, lib.brushes.get_popup(), 0)
	assert(not ink.draw_fill and ink.smoothing == 63 and ink.simplicity == 1.25)
	await Buttons.click_button(tree, lib.brushes)
	await Buttons.select_item(tree, lib.brushes.get_popup(), 1)
	assert(ink.draw_fill and ink.preset == 0 and h.pen.width.value == 17)
	await Buttons.click_button(tree, lib.remove_brush)
	await Buttons.select_item(tree, lib.remove_brush.get_popup(), 1)
	assert(lib.brush_list().size() == 1)
	await Buttons.click_button(tree, lib.brushes)
	await Buttons.select_item(tree, lib.brushes.get_popup(), 0)
	assert(h.pen.stroke.color.is_equal_approx(Color("427ed080")) and h.pen.width.value == 6.5)
	assert(is_same(art.document,doc) and history.get_version() == version)
	settings.set_project_metadata("atelier_pen", lib.BRUSH_KEY, old)
	print("PASS Library saves, selects and removes Pencil and Brush fill presets without changing existing artwork or Undo")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,45)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var scene=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	var layers=h.workspace.layers
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var initial=history.get_version()
	await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	assert(w.mode=="pencil" and w.strip.channel.selected==1 and not h.pen.stroke.disabled)
	assert(not h.pen.fill.visible and not h.pen.fill_switch.visible and h.pen.width.visible)
	await check_brush_labels(h,w,history)
	var preset: String = w.category
	for kind in ["pencil", "rectangle", "ellipse"]:
		if w.mode != kind:
			await Buttons.click_button(tree, w.commands[kind], w.palette_scroll)
		var prompt: String = layers.status.text
		assert(not prompt.is_empty() and layers.primitive_mode == kind)
		await Buttons.click_button(tree, w.category_buttons.motion, w.category_scroll)
		assert(w.mode == kind and layers.status.text == prompt)
		await Buttons.click_button(tree, w.modes.pick, w.palette_scroll)
		assert(w.mode == "pick" and layers.status.text != prompt and history.get_version() == initial)
		await Buttons.click_button(tree, w.category_buttons[preset], w.category_scroll)
	await Buttons.click_button(tree, w.draw_buttons.pencil, w.palette_scroll)
	var options = layers.pencil_options
	await Buttons.click_button(tree, w.toolbar_view.pencil_options, w.toolbar_view.scroll)
	assert(options.dialog.visible and options.modes.selected == options.preset)
	await Buttons.menu_key(tree, KEY_ESCAPE)
	await Buttons.frames(tree, 8)
	assert(not options.dialog.visible and w.mode == "pencil" and history.get_version() == initial)
	print("PASS Pencil row opens the existing smoothing dialog and Escape returns to the same stroke settings")
	await Buttons.click_button(tree,w.strip.colors[5])
	h.pen.width.value=6.5
	var color=h.pen.stroke.color
	assert(color.is_equal_approx(Color("ce3548")) and color==h.pen.brush[1])
	var a=c.get_global_rect().get_center()-Vector2(110,50)
	UI.mouse(tree,a,true)
	for i in 100:Drawing.move(tree,a+Vector2(i,0))
	await UI.frames(tree,3)
	assert(layers.primitive_drag and layers.samples.size()>50 and history.get_version()==initial)
	var key=InputEventKey.new()
	key.pressed=true
	key.keycode=KEY_ESCAPE
	tree.root.push_input(key,true)
	UI.mouse(tree,a,false)
	await UI.frames(tree)
	assert(not w.gesture_active() and scene.get_child_count()==0 and history.get_version()==initial)
	print("PASS Pencil Esc drops preview without creating Figure or history")
	if w.mode!="pencil":await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	UI.mouse(tree,a,true)
	for i in 100:Drawing.move(tree,a+Vector2(i,0))
	var b=a+Vector2(130,44)
	UI.mouse(tree,b,false)
	await UI.frames(tree)
	var art=scene.get_node("Figure/Ink")
	var first=art.document.shapes[0]
	var ids=first.point_ids.duplicate()
	assert(first.curve.point_count==3 and ids.size()==3 and first.stroke==color and first.width==6.5 and first.fill.a==0 and not first.closed)
	assert((c.camera()*art.global_transform*first.curve.get_point_position(2)).distance_to(b-c.global_position)<0.01)
	assert(History.native(w) and scene.get_child_count()==0)
	assert(History.native(w,true) and first.point_ids==ids)
	await UI.frames(tree)
	print("PASS Pencil simplifies a drag and preserves release, stroke, IDs and a single native Undo for Figure")
	h.focus(art)
	if w.mode!="pencil":await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	await brush_shelf(h, history, art)
	var start=a+Vector2(0,110)
	var world=c.camera().affine_inverse()*(start-c.global_position)
	UI.mouse(tree,start,true)
	Drawing.move(tree,start+Vector2(20,0))
	var mid=start+Vector2(40,15)
	var start_zoom=c.zoom
	UI.mouse(tree,mid,true,MOUSE_BUTTON_WHEEL_UP)
	UI.mouse(tree,mid,false,MOUSE_BUTTON_WHEEL_UP)
	assert(c.zoom>start_zoom)
	var offset=c.offset
	UI.mouse(tree,mid,true,MOUSE_BUTTON_MIDDLE)
	var motion=InputEventMouseMotion.new()
	motion.position=mid+Vector2(32,25)
	motion.button_mask=MOUSE_BUTTON_MASK_MIDDLE|MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(motion,true)
	UI.mouse(tree,motion.position,false,MOUSE_BUTTON_MIDDLE)
	assert(c.offset.distance_to(offset+Vector2(32,25))<0.01)
	var end=mid+Vector2(180,35)
	UI.mouse(tree,end,false)
	await UI.frames(tree)
	assert(art.document.shapes.size()==2 and first.point_ids==ids)
	var second=art.document.shapes[1]
	assert(second.stroke.is_equal_approx(Color("427ed080")) and second.width==6.5)
	assert(second.line_style.start.cap=="square" and second.line_style.join=="bevel")
	print("PASS Library brush restores color, alpha, width, caps, joins and smoothing on the next freehand path")
	assert(second.svg_id!=first.svg_id and second.curve.get_point_position(0).distance_to(world)<0.01)
	assert((c.camera()*second.curve.get_point_position(second.curve.point_count-1)).distance_to(end-c.global_position)<0.01)
	assert(History.native(w) and art.document.shapes.size()==1)
	assert(History.native(w,true) and art.document.shapes.size()==2)
	await UI.frames(tree)
	print("PASS Pencil appends a separate path through wheel and middle pan without displacing endpoints")
	await Buttons.click_button(tree,w.draw_buttons.erase_path,w.palette_scroll)
	assert(w.mode=="erase_path" and art.document.shapes.size()==2)
	await Buttons.click_button(tree,w.toolbar_view.erase_whole,w.toolbar_view.scroll)
	assert(art.document.shapes.size()==1 and art.document.shapes[0]==first and first.point_ids==ids)
	assert(History.native(w) and art.document.shapes[1]==second)
	assert(History.native(w,true) and art.document.shapes.size()==1)
	assert(History.native(w) and art.document.shapes[1]==second)
	await UI.frames(tree)
	print("PASS Eraser removes exactly the chosen path and restores the same shapes and IDs")
	await Buttons.click_button(tree,w.modes.pick)
	assert(h.pen.style_path.is_visible_in_tree() and h.pen.style_path.item_count==3)
	h.pen.style_path.select(1)
	h.pen.style_path.item_selected.emit(1)
	assert(not w.draw_buttons.erase_path.disabled and h.pen.style_target()==first)
	await UI.frames(tree)
	var before=history.get_version()
	art.set_meta("_edit_lock_",true)
	w.refresh()
	assert(w.draw_buttons.erase_path.disabled and w.draw_buttons.pencil.disabled)
	w.choose("erase_path")
	art.remove_meta("_edit_lock_")
	var other=h.item("GuideUser",null,true)
	art.get_parent().add_child(other)
	other.owner=scene
	other.slide_guide=art
	w.choose("erase_path")
	assert(history.get_version()==before and art.document.shapes.size()==2)
	other.free()
	w.refresh()
	await UI.frames(tree)
	assert(h.pen.style_target()==first)
	await Buttons.click_button(tree,w.draw_buttons.erase_path,w.palette_scroll)
	assert(w.mode=="erase_path" and art.document.shapes.size()==2)
	await Buttons.click_button(tree,w.toolbar_view.erase_whole,w.toolbar_view.scroll)
	assert(art.document.shapes.size()==1 and art.document.shapes[0]==second)
	assert(History.native(w) and art.document.shapes[0]==first)
	await UI.frames(tree)
	print("PASS Locked and referenced artwork rejects erasing, explicit earlier path remains independently erasable")
	EditorInterface.save_scene_as("res://PencilProof.tscn",false)
	await UI.frames(tree,12)
	var copy=ResourceLoader.load("res://PencilProof.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var shapes=copy.get_node("Figure/Ink").document.shapes
	assert(shapes.size()==2 and shapes[0].point_ids==ids and shapes[1].point_ids==second.point_ids)
	assert(shapes[0].stroke.is_equal_approx(color) and shapes[0].width==6.5)
	copy.free()
	print("PASS Pencil saved paths reopen with original IDs and material")
	await fitted_stroke(tree,h,w,c,art,history)
	await brush_proof(tree,h,w,c,art,history)
	await erase_proof(tree,h,w,c,art,history)
	await brush_taps(tree,h,w,c,art,history)
	tree.quit()

static func fitted_stroke(tree,h,w,c,art,history):
	var options=h.workspace.layers.pencil_options
	var settings=EditorInterface.get_editor_settings()
	var prior=settings.get_project_metadata("atelier_pen","pencil_options",{})
	h.focus(art)
	await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	await Buttons.click_button(tree,w.toolbar_view.pencil_options,w.toolbar_view.scroll)
	assert(options.dialog.visible)
	options.modes.select(1)
	options.modes.item_selected.emit(1)
	options.tolerance.value=1.25
	options.amount.value=90
	options.corners.button_pressed=true
	if not options.pressure.button_pressed:await Buttons.click_button(tree,options.pressure)
	await Buttons.click_button(tree,options.dialog.get_ok_button())
	await UI.frames(tree,8)
	settings.set_project_metadata("atelier_pen","pencil_options",prior)
	assert(not options.dialog.visible and options.smoothing==90 and options.simplicity==1.25)
	var arc=PackedVector2Array()
	var start=c.get_global_rect().get_center()-Vector2(115,10)
	for i in 121:arc.append(start+Vector2(i*2,-75*sin(PI*i/120.0)))
	arc.append(arc[-1]+Vector2(65,0))
	var before=history.get_version()
	UI.mouse(tree,arc[0],true)
	for i in range(1,121):Drawing.move(tree,arc[i])
	await UI.frames(tree,2)
	assert(h.workspace.layers.samples.size()==121 and history.get_version()==before)
	# Preview now uses the same detached Art representation as the final stroke.
	# In graphical runs inspect the actual rendered draft, never generate a substitute.
	var preview_layers=h.workspace.layers
	var preview_shape
	if DisplayServer.get_name()=="headless":
		preview_shape=preview_layers._pencil_shape({})
	else:
		assert(is_instance_valid(preview_layers.ink_preview))
		assert(preview_layers.preview_samples==preview_layers.samples.size())
		preview_shape=preview_layers.ink_preview.document.shapes[0]
	assert(preview_shape and preview_shape.curve.point_count>=2)
	var preview_curve=preview_shape.curve
	var preview_xf=preview_layers.ink_frame
	assert((preview_xf*preview_curve.get_point_position(0)).distance_to(preview_layers.samples[0])<0.01)
	assert((preview_xf*preview_curve.get_point_position(preview_curve.point_count-1)).distance_to(preview_layers.samples[-1])<0.01)
	assert(preview_curve.point_count<16 and preview_curve.get_point_out(0)!=Vector2.ZERO)
	verify_error(preview_curve,preview_xf,preview_layers.samples,1.25)
	UI.mouse(tree,arc[-1],false)
	await UI.frames(tree,6)
	assert(art.document.shapes.size()==3 and history.get_version()==before+1)
	var shape=art.document.shapes[2]
	var curve=shape.curve
	var xf=c.camera()*art.global_transform
	xf.origin+=c.global_position
	assert(options.pressure_enabled and not shape.line_style.has("profile"))
	assert(curve.point_count<16 and curve.point_count>=3,str(curve.point_count))
	assert(curve.get_point_out(0)!=Vector2.ZERO)
	assert((xf*curve.get_point_position(curve.point_count-2)).distance_to(arc[120])<0.01)
	assert((xf*curve.get_point_position(0)).distance_to(arc[0])<0.01)
	assert((xf*curve.get_point_position(curve.point_count-1)).distance_to(arc[-1])<0.01)
	verify_error(curve,xf,arc,1.25)
	assert(History.native(w) and art.document.shapes.size()==2)
	assert(History.native(w,true) and art.document.shapes[2].point_ids==shape.point_ids)
	var packed=PackedScene.new()
	var root=EditorInterface.get_edited_scene_root()
	assert(packed.pack(root)==OK)
	var file="res://tests/proof/FittedInk.tscn"
	assert(ResourceSaver.save(packed,file)==OK)
	var copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var restored=copy.get_node(root.get_path_to(art)).document.shapes[2]
	assert(restored.point_ids==shape.point_ids and restored.curve.get_point_out(0)==curve.get_point_out(0))
	copy.free()
	print("PASS fitted Pencil 122 samples to ",curve.point_count," anchors, corner, visible error, Undo/Redo and reload")
	var x=Transform2D(0.72,Vector2(-21.0,8.5),0,Vector2(-320,90))
	var probe=Curve2D.new()
	options.build(probe,options.simplify(arc),x.affine_inverse())
	verify_error(probe,x,arc,1.25)
	options.preset=0
	var exact=Curve2D.new()
	options.build(exact,options.simplify(arc),Transform2D.IDENTITY)
	assert(exact.point_count==arc.size())
	for i in arc.size():assert(exact.get_point_position(i)==arc[i])
	options.preset=2
	var straight=Curve2D.new()
	options.build(straight,options.simplify(arc),Transform2D.IDENTITY)
	assert(straight.point_count==2 and straight.get_point_position(0)==arc[0] and straight.get_point_position(1)==arc[-1])
	print("PASS fitted Pencil mirrored affine error, Precise samples and Straight endpoints")
	options.preset=1
	var origin=start+Vector2(0,75)
	var old=history.get_version()
	UI.mouse(tree,origin,true)
	for i in range(1,61):
		var motion=InputEventMouseMotion.new()
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.position=origin+Vector2(i*3,0)
		motion.global_position=motion.position
		motion.relative=Vector2(3,0)
		motion.pressure=1.0-absf(i-30.0)/30.0
		tree.root.push_input(motion,true)
	await UI.frames(tree,4)
	assert(options.varying and history.get_version()==old)
	UI.mouse(tree,origin+Vector2(180,0),false)
	await UI.frames(tree,5)
	var pen=art.document.shapes[3]
	var P=preload("res://addons/atelier/runtime/ink_profile.gd")
	var map=P.prepare(pen)
	assert(pen.curve.point_count==2 and pen.point_ids.size()==2 and pen.line_style.profile.size()<=6)
	assert(P.sample(map,0.0).x<0.15 and P.sample(map,0.5).x>0.98 and P.sample(map,1.0).x<0.15)
	assert(history.get_version()==old+1 and History.native(w) and art.document.shapes.size()==3)
	assert(History.native(w,true))
	packed=PackedScene.new()
	assert(packed.pack(root)==OK and ResourceSaver.save(packed,file)==OK)
	copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	restored=copy.get_node(root.get_path_to(art)).document.shapes[3]
	assert(restored.point_ids==pen.point_ids and restored.line_style.profile.size()==pen.line_style.profile.size())
	for i in pen.line_style.profile.size():
		var pin=pen.line_style.profile[i]
		var saved=restored.line_style.profile[i]
		assert(pin.id==saved.id and pin.anchor==saved.anchor)
		for field in ["left","right","alpha","u"]:assert(is_equal_approx(pin[field],saved[field]))
	assert(P.sample(P.prepare(restored),0.5).x>0.98)
	copy.free()
	print("PASS simulated pressure peak preserved on two anchors via editable Ink profile, Undo, Redo and reload")

static func verify_error(curve,xf,raw,limit):
	# Independent dense polyline oracle in original screen coordinates.
	var outline=PackedVector2Array([xf*curve.get_point_position(0)])
	for i in range(curve.point_count-1):
		for j in range(1,129):outline.append(xf*curve.sample(i,j/128.0))
	for p in raw:
		var d=INF
		for i in range(1,outline.size()):
			d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,outline[i-1],outline[i])))
		assert(d<=limit+0.01,str(d))

static func brush_proof(tree,h,w,c,art,history):
	var bar=w.toolbar_view
	await Buttons.click_button(tree,bar.ink_kind,bar.scroll)
	await Buttons.select_item(tree,bar.ink_kind.get_popup(),1)
	await Buttons.click_button(tree,bar.ink_fit,bar.scroll)
	await Buttons.select_item(tree,bar.ink_fit.get_popup(),0)
	var layers=h.workspace.layers
	assert(layers.pencil_options.draw_fill and layers.pencil_options.preset==0)
	h.pen.width.value=24
	h.pen.stroke.color=Color(0.1,0.25,0.8,0.5)
	var start=c.get_global_rect().get_center().round()+Vector2(-145,165)
	var raw=[start,start+Vector2(260,0),start+Vector2(130,110),start+Vector2(0,-25)]
	var stamp=history.get_version()
	var count=art.document.shapes.size()
	var gpu=DisplayServer.get_name()!="headless"
	var prior
	await UI.frames(tree,5)
	if gpu:prior=tree.root.get_texture().get_image()
	UI.mouse(tree,start,true)
	for p in raw.slice(1):Drawing.move(tree,p)
	await UI.frames(tree,6)
	var preview=layers.ink_preview.document.shapes[0] if gpu else layers._pencil_shape({})
	assert(preview and preview.closed and preview.compound_curves.size()==1,layers.status.text)
	var draft
	if gpu:draft=tree.root.get_texture().get_image()
	UI.mouse(tree,raw[-1],false)
	await UI.frames(tree,10)
	assert(art.document.shapes.size()==count+1 and history.get_version()==stamp+1,layers.status.text)
	var fill=art.document.shapes[-1]
	assert(fill.fill.is_equal_approx(Color(0.1,0.25,0.8,0.5)) and fill.width==0 and fill.stroke.a==0)
	assert(fill.even_odd and fill.curve.tessellate()==preview.curve.tessellate())
	assert(fill.compound_curves[0].tessellate()==preview.compound_curves[0].tessellate())
	if gpu:
		var final=tree.root.get_texture().get_image()
		var inside=Vector2i(start+Vector2(110,0))
		var crossing=Vector2i(start+Vector2(24,0))
		var hole=Vector2i(start+Vector2(130,45))
		var color=final.get_pixelv(inside)
		print("GPU Brush ",color," crossing ",final.get_pixelv(crossing)," background ",prior.get_pixelv(inside))
		assert(absf(color.r-final.get_pixelv(crossing).r)<0.02 and absf(color.r-prior.get_pixelv(inside).blend(fill.fill).r)<0.02)
		assert(final.get_pixelv(hole)==prior.get_pixelv(hole))
		var changed=0
		for y in range(-40,128):
			for x in range(-20,280):
				var pixel=Vector2i(start)+Vector2i(x,y)
				if absf(final.get_pixelv(pixel).r-draft.get_pixelv(pixel).r)>0.04:changed+=1
		print("GPU Brush preview delta ",changed)
		await preload("artist_region_check.gd").shot(tree,"brush")
		assert(changed<100)
	assert(History.native(w) and art.document.shapes.size()==count)
	assert(History.native(w,true) and art.document.shapes[-1]==fill)
	var file="res://tests/proof/Brush.tscn"
	EditorInterface.save_scene_as(file,false)
	await UI.frames(tree,10)
	var loaded=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var saved=loaded.get_node(EditorInterface.get_edited_scene_root().get_path_to(art)).document.shapes[-1]
	assert(saved.point_ids==fill.point_ids and saved.compound_closed==PackedByteArray([1]) and saved.fill==fill.fill)
	loaded.free()
	print("PASS round Brush union with hole, same preview, independent color, Undo, Redo and saved IDs")

static func erase_proof(tree,h,w,c,art,history):
	var layers=h.workspace.layers
	var bar=w.toolbar_view
	var before=art.document
	var first=before.shapes[0]
	var ids=first.point_ids.duplicate()
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	await Buttons.click_button(tree,h.pen.style_path,bar.scroll)
	await Buttons.select_item(tree,h.pen.style_path.get_popup(),1)
	assert(layers.erase_target()==first,layers.erase_reason())
	assert(h.picking.select_path_targets([{"art":art,"id":before.shapes[-1].svg_id}]))
	await UI.frames(tree,6)
	assert(w.draw_buttons.erase_path.disabled)
	var profile=before.shapes[3]
	assert(h.picking.select_path_targets([{"art":art,"id":profile.svg_id}]))
	await UI.frames(tree,5)
	await Buttons.click_button(tree,w.draw_buttons.erase_path,w.palette_scroll)
	assert(layers.erase_target()==profile and not bar.erase_size.editable and not bar.erase_whole.disabled)
	assert(not layers.erase_section_warning.is_empty() and layers.status.text==layers.erase_section_warning)
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	assert(art.document.shapes==before.shapes)
	print("PASS Eraser rejects profile section before mouse-down without touching its pins")
	assert(h.picking.select_path_targets([{"art":art,"id":first.svg_id}]))
	await UI.frames(tree,8)
	await Buttons.click_button(tree,w.draw_buttons.erase_path,w.palette_scroll)
	assert(w.mode=="erase_path" and layers.erase_target()==first and bar.erase_size.is_visible_in_tree())
	bar.erase_size.value=8
	var pivot=first.curve.get_point_position(1)
	var stamp=history.get_version()
	for zoom in [0.5,1.0,4.0]:
		c.zoom_at(c.camera()*art.global_transform*pivot,zoom/c.zoom)
		await UI.frames(tree,4)
		var xf=c.camera()*art.global_transform
		var center=c.global_position+xf*pivot
		var top=center+Vector2(0,-45)
		var bottom=center+Vector2(0,45)
		UI.mouse(tree,top,true)
		UI.mouse(tree,top+Vector2(10,0),false)
		assert(history.get_version()==stamp and art.document.shapes[0]==first)
		UI.mouse(tree,top,true)
		Drawing.move(tree,bottom)
		await UI.frames(tree,4)
		assert(layers.primitive_drag)
		if zoom==1.0:await preload("artist_region_check.gd").shot(tree,"eraser")
		await Buttons.menu_key(tree,KEY_ESCAPE)
		UI.mouse(tree,bottom,false)
		assert(not layers.primitive_drag and history.get_version()==stamp)
		UI.mouse(tree,top,true)
		UI.mouse(tree,bottom,false)
		await UI.frames(tree,6)
		assert(history.get_version()==stamp+1 and art.document.shapes.size()==before.shapes.size()+1,layers.status.text)
		var left=art.document.shapes[0]
		var right=art.document.shapes[1]
		assert(left.svg_id==first.svg_id and left.point_ids[0]==ids[0] and right.point_ids[-1]==ids[-1])
		assert(right.svg_id!=first.svg_id and left.point_ids[-1]!=right.point_ids[0] and art.document.shapes.slice(2)==before.shapes.slice(1))
		if zoom==1.0:await preload("artist_region_check.gd").shot(tree,"cut")
		var cut=xf*left.curve.get_point_position(left.curve.point_count-1)
		assert(absf(cut.distance_to(xf*pivot)-8.0)<0.03,str(cut))
		assert(History.native(w) and art.document.shapes==before.shapes)
		assert(History.native(w,true) and art.document.shapes[1]==right)
		assert(History.native(w) and first.point_ids==ids)
		await UI.frames(tree,6)
		print("PASS swept Eraser across corner, miss, Esc, exact screen radius, Undo/Redo at ",zoom)
	assert(History.native(w,true))
	var saved_parts=art.document.shapes.slice(0,2)
	var file="res://tests/proof/Erased.tscn"
	EditorInterface.save_scene_as(file,false)
	await UI.frames(tree,10)
	var copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var loaded=copy.get_node(EditorInterface.get_edited_scene_root().get_path_to(art)).document.shapes
	for i in 2:
		assert(loaded[i].svg_id==saved_parts[i].svg_id and loaded[i].point_ids==saved_parts[i].point_ids)
		for j in loaded[i].curve.point_count:assert(loaded[i].curve.get_point_position(j).is_equal_approx(saved_parts[i].curve.get_point_position(j)))
	copy.free()
	assert(History.native(w))
	print("PASS both erased pieces keep geometry and IDs on uncached reload")
	var ops=preload("res://addons/atelier/editor/path_ops.gd")
	var arc=before.shapes[2]
	assert(ops.gap_reason(h,art,before.shapes[3])!="" and ops.gap_reason(h,art,before.shapes[4])!="")
	var xf=c.camera()*art.global_transform
	var a=xf*arc.curve.get_point_position(0)
	var b=xf*arc.curve.get_point_position(arc.curve.point_count-1)
	var trail=PackedVector2Array([a])
	assert(ops.swept_parts(before,arc,xf,trail,5000) is String)
	assert(ops.swept_parts(before,arc,xf,trail,NAN) is String)
	var tip=ops.swept_parts(before,arc,xf,trail,10)
	assert(tip is Array and tip.size()==1 and tip[0].point_ids[0]!=arc.point_ids[0] and tip[0].point_ids.slice(1)==arc.point_ids.slice(1))
	assert(absf(a.distance_to(xf*tip[0].curve.get_point_position(0))-10)<0.03)
	for i in 30:
		var t=i/29.0
		var p=tip[0].curve.sample(0,t)
		var nearest=INF
		for j in 1001:nearest=minf(nearest,p.distance_to(arc.curve.sample(0,j/1000.0)))
		assert(nearest<0.12)
	var up=Vector2(0,600)
	var x=a.lerp(b,0.2)
	var y=a.lerp(b,0.65)
	var pieces=ops.swept_parts(before,arc,xf,PackedVector2Array([x-up,x+up,y+up,y-up]),10)
	assert(pieces is Array and pieces.size()==3,str(pieces))
	assert(pieces[0].svg_id==arc.svg_id and pieces[1].svg_id!=pieces[2].svg_id)
	print("PASS Eraser on fitted cubic endpoint and two crossings, unchanged source and guarded profile/fill")

static func check_brush_labels(h,w,history):
	var tree=h.get_tree()
	var bar=w.toolbar_view
	var stamp=history.get_version()
	var color=h.pen.stroke.color
	for i in [1,0]:
		await Buttons.click_button(tree,bar.ink_kind,bar.scroll)
		await Buttons.select_item(tree,bar.ink_kind.get_popup(),i)
		var expected=Buttons.LocaleText.pair("Цвет кисти","Brush color") if i else Buttons.LocaleText.t("Штрих")
		assert(h.pen.stroke_switch.text==expected and w.strip.channel.get_item_text(1)==expected)
		assert(w.strip.channel.selected==1 and color==h.pen.stroke.color and history.get_version()==stamp)
		assert(bar.modifiers.visible==(i==0))
		await Buttons.click_button(tree,bar.more)
		assert(bar.popup.visible and bar.stroke_code_label.is_visible_in_tree())
		assert(bar.stroke_code_label.text==expected)
		await Buttons.menu_key(tree,KEY_ESCAPE)
		await UI.frames(tree,4)
		for control in [bar.ink_kind,bar.ink_fit,bar.pencil_options,h.pen.stroke_switch,h.pen.width]:
			assert(control.is_visible_in_tree() and bar.scroll.get_global_rect().encloses(control.get_global_rect()),control.name)
		if i==1:await preload("artist_region_check.gd").shot(tree,"brush-color")
	print("PASS freehand stroke and brush labels, visible modifiers, unchanged color and history")
	var options=h.workspace.layers.pencil_options
	var settings=EditorInterface.get_editor_settings()
	var prior=settings.get_project_metadata("atelier_pen","pencil_options",{})
	await Buttons.click_button(tree,bar.pencil_options,bar.scroll)
	options.tolerance.value=1.25
	options.amount.value=83
	await Buttons.click_button(tree,options.dialog.get_ok_button())
	for index in [0,2,1]:
		await Buttons.click_button(tree,bar.ink_fit,bar.scroll)
		await Buttons.select_item(tree,bar.ink_fit.get_popup(),index)
		assert(options.preset==index)
	assert(options.smoothing==83 and options.simplicity==1.25 and history.get_version()==stamp)
	await Buttons.click_button(tree,bar.pencil_options,bar.scroll)
	assert(options.tolerance.value==1.25 and options.amount.value==83)
	options.amount.value=55
	options.tolerance.value=0.75
	await Buttons.click_button(tree,options.dialog.get_ok_button())
	settings.set_project_metadata("atelier_pen","pencil_options",prior)
	print("PASS Smooth 83 percent and 1.25 px restored after Precise and Straight, no art Undo")

static func brush_taps(tree,h,w,c,art,history):
	var bar=w.toolbar_view
	var layers=h.workspace.layers
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	h.focus(art)
	await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	assert(layers.pencil_options.draw_fill and layers.primitive_target==art)
	h.pen.width.value=24
	h.pen.stroke.color=Color(0.9,0.05,0.05,0.5)
	var gpu=DisplayServer.get_name()!="headless"
	var p=c.get_global_rect().get_center().round()
	var at=p-c.global_position
	var count=art.document.shapes.size()
	var before_tap=history.get_version()
	UI.mouse(tree,p,true)
	await Buttons.menu_key(tree,KEY_ESCAPE)
	UI.mouse(tree,p,false)
	assert(art.document.shapes.size()==count and history.get_version()==before_tap)
	if w.mode!="pencil":await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	h.pen.width.value=24
	h.pen.stroke.color=Color(0.9,0.05,0.05,0.5)
	for zoom in [0.5,1.0,4.0]:
		c.zoom=zoom
		c.offset=at-Vector2(1800,1200)*zoom
		c.queue_redraw()
		await UI.frames(tree,3)
		var stamp=history.get_version()
		UI.mouse(tree,p,true)
		await UI.frames(tree,3)
		assert(layers.samples.size()==1 and history.get_version()==stamp)
		if gpu:
			var image=tree.root.get_texture().get_image()
			var span=0
			for dx in range(-60,61):
				var col=image.get_pixelv(Vector2i(p)+Vector2i(dx,0))
				if col.r-col.g>0.2:span+=1
			print("GPU tap ",zoom," preview diameter ",span)
			assert(absf(span-24*zoom)<=1)
		UI.mouse(tree,p,false)
		await UI.frames(tree,4)
		assert(art.document.shapes.size()==count+1 and history.get_version()==stamp+1)
		var dot=art.document.shapes[-1]
		assert(dot.closed and dot.fill.a==0.5 and dot.stroke.a==0 and dot.curve.point_count==5)
		assert(dot.svg_id!=art.document.shapes[-2].svg_id and dot.point_ids.size()==5)
		assert(dot.curve.get_point_position(0).is_equal_approx(Vector2(1812,1200)))
		assert(dot.curve.get_point_position(2).is_equal_approx(Vector2(1788,1200)))
		if gpu:
			var color=tree.root.get_texture().get_image().get_pixelv(Vector2i(p))
			assert(absf(color.g-0.525)<0.02)
		assert(History.native(w) and art.document.shapes.size()==count)
		assert(History.native(w,true) and art.document.shapes[-1]==dot)
		assert(History.native(w) and art.document.shapes.size()==count)
		await UI.frames(tree,5)
	print("PASS Brush taps use a local 24 px nib at 50/100/400%, new IDs and one Undo")
	var events=preload("rotation_ux_check.gd")
	for delta in [Vector2(285,105),Vector2(105,285)]:
		var axis=Vector2.RIGHT if delta.x>delta.y else Vector2.DOWN
		var a=p-Vector2(140,140)
		events.send(tree,a,"press",true)
		events.send(tree,a+Vector2(0,1),"motion",true)
		events.send(tree,a+delta*0.5,"motion",true)
		events.send(tree,a+delta,"motion",true)
		assert(layers.samples[-1]==a+285*axis-c.global_position)
		events.send(tree,a+delta,"release")
		await UI.frames(tree,5)
		var shape=art.document.shapes[-1]
		var xf=c.camera()*art.global_transform
		var line_start=a-c.global_position
		var line_end=line_start+285*axis
		assert(shape.closed and shape.curve.point_count>20)
		var error=0.0
		for i in range(1,shape.curve.point_count):
			var mid=xf*shape.curve.sample(i-1,0.5)
			var rim=mid.distance_to(Geometry2D.get_closest_point_to_segment(mid,line_start,line_end))
			error=maxf(error,absf(rim-48))
		assert(error<0.27,str(error))
		print("PASS Shift Brush axis ",axis," retained through release. 400% cap error ",error)
		if axis==Vector2.RIGHT:await preload("artist_region_check.gd").shot(tree,"round-cap")
	var target=art.document.shapes[-1]
	await Buttons.click_button(tree,w.draw_buttons.erase_path,w.palette_scroll)
	assert(w.mode=="erase_path" and layers.erase_target()==target)
	assert(not bar.erase_size.editable and not bar.erase_whole.disabled)
	assert(not layers.erase_section_warning.is_empty() and layers.status.text==layers.erase_section_warning)
	var stamp=history.get_version()
	UI.mouse(tree,p,true)
	Drawing.move(tree,p+Vector2(75,0))
	UI.mouse(tree,p+Vector2(75,0),false)
	assert(history.get_version()==stamp and art.document.shapes[-1]==target and not layers.primitive_drag)
	await preload("artist_region_check.gd").shot(tree,"erase-blocked")
	await Buttons.click_button(tree,bar.erase_whole,bar.scroll)
	assert(history.get_version()==stamp+1 and target not in art.document.shapes)
	assert(History.native(w) and art.document.shapes[-1]==target)
	print("PASS Eraser rejects filled sections before press, permits only explicit whole-path removal")
