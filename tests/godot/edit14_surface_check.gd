@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const UI=preload("effect_context_check.gd")
const Buttons = preload("edit20_palette_check.gd")
const Events = preload("window_gesture_check.gd")

static func set_height(tree,w,box):
	w.toolbar_view.scroll.ensure_control_visible(box)
	await Buttons.frames(tree,5)
	var field=box.get_line_edit()
	var at=field.get_global_rect().get_center()
	Events.button(at,true)
	Events.button(at,false)
	await Buttons.frames(tree,4)
	assert(field.has_focus())
	Events.key(KEY_A,true)
	for code in [KEY_8,KEY_0]:
		for down in [true,false]:
			var e=InputEventKey.new()
			e.keycode=code
			e.unicode=code
			e.pressed=down
			Input.parse_input_event(e)
	await Buttons.frames(tree,3)
	assert(field.text=="80")
	Events.key(KEY_ENTER)
	await Buttons.frames(tree,5)
	assert(box.value==80)

# A distinct synthetic magenta PNG makes it possible to measure the actual
# composited GPU pixels against the separately queried projected outline.
static func raster_pixels(tree,w,h,bitmap,name):
	await Buttons.frames(tree,3)
	# Low-processor editor mode will not emit a new frame for a static scene.
	w.canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	var image=tree.root.get_texture().get_image()
	var xf=w.canvas.get_global_transform_with_canvas()*h.canvas_for(bitmap)
	var polygon=xf*bitmap.image_outline()
	var expected=Rect2(polygon[0],Vector2.ZERO)
	for point in polygon:expected=expected.expand(point)
	var scan=expected.grow(4).intersection(Rect2(Vector2.ZERO,Vector2(image.get_size())))
	var minimum=Vector2i(image.get_size())
	var maximum=Vector2i(-1,-1)
	var count=0
	for y in range(floori(scan.position.y),ceili(scan.end.y)):
		for x in range(floori(scan.position.x),ceili(scan.end.x)):
			var pixel=image.get_pixel(x,y)
			if pixel.r<0.58 or pixel.b<0.58 or pixel.g>0.48 or minf(pixel.r,pixel.b)<pixel.g+0.15:continue
			minimum=minimum.min(Vector2i(x,y))
			maximum=maximum.max(Vector2i(x,y))
			count+=1
	assert(count>40,str([name,count,expected]))
	var actual=Rect2(Vector2(minimum),Vector2(maximum-minimum+Vector2i.ONE))
	assert(actual.position.distance_to(expected.position)<6 and actual.end.distance_to(expected.end)<6,str([name,actual,expected,count]))
	assert(image.save_png("res://tests/proof/"+name+".png")==OK)
	print("MEASURE Surface raster ",name," colored pixels=",count," actual=",actual," expected=",expected)
	return actual

static func find_decal(panel,node):
	for i in panel.decals.item_count:
		if panel.decals.get_item_metadata(i)==node:return i
	return -1

static func drag(c,p,q,button=MOUSE_BUTTON_LEFT):
	I.mouse(c,p,button,true)
	I.motion(c,q,1<<(button-1))
	I.mouse(c,q,button,false)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	var lib=h.workspace.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":lib.list.select(i);break
	lib.insert.pressed.emit()
	var fig=h.rig.root
	var art=h.chosen.get_node("Tie/Blade/Silk")
	var decal=h.chosen.get_node("Tie/Blade/Stripe")
	var other=h.chosen.get_node("Tie/Blade/Light")
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.09,0.93),0.0,Vector2(27,18)),"Transformed parent")
	c.fit()
	c.zoom_at(c.size*0.5,1.15)
	w.modes.pick.pressed.emit()
	I.select_and_compare(h,c,art)
	var ids=art.document.shapes[0].point_ids.duplicate()
	var base_art=art.document
	var base_decal=decal.document
	var source=art.document.shapes[0]
	var ds=decal.document.shapes[0]
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	await Buttons.frames(tree)
	await Buttons.click_button(tree,w.commands.surface,w.palette_scroll)
	var surf=h.surface
	assert(w.mode=="surface" and surf.is_visible_in_tree() and surf.leader==art and surf.shape==source and surf.decals.selected<0)
	assert(w.toolbar_view.row.is_ancestor_of(surf.create_button) and not surf.amount.visible)
	if DisplayServer.get_name()!="headless":
		w.canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		assert(tree.root.get_texture().get_image().save_png("res://tests/proof/SurfaceCreate.png")==OK)
	await Buttons.click_button(tree,surf.create_button,w.toolbar_view.scroll)
	assert(not surf.create_button.visible and surf.amount.is_visible_in_tree() and surf.amount.editable)
	assert(w.toolbar_view.row.is_ancestor_of(surf.amount) and "0" in surf.status.text)
	if DisplayServer.get_name()!="headless":
		w.canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		assert(tree.root.get_texture().get_image().save_png("res://tests/proof/SurfaceHeight.png")==OK)
	print("PASS Create and Height in the active Surface toolbar explain the flat initial projection")
	assert(not art.relief.is_empty() and art.relief.height==0.0 and art.relief.enabled)
	var layers = h.workspace.layers
	var bare = preload("deformer_layers_check.gd").find(layers, "surface", art)
	assert(layers.deformers.entries[bare].members.is_empty())
	assert(surf.mesh.button_pressed and art.surface_field().prepare(art))
	assert(art.surface_field().field.triangles.size()>0)
	var surface=art.surface_field()
	var edge_samples=surf.clipped_mesh_edges(surface,art.relief.loop)
	assert(not edge_samples.is_empty())
	assert(edge_samples.any(func(edge):return edge[2]>0.0001 or edge[3]<0.9999),"Surface boundary edges must meet contour rather than positive-height sample boundary")
	for edge in edge_samples:
		var a=surface.field.rest[edge[0]]
		var b=surface.field.rest[edge[1]]
		assert(Geometry2D.is_point_in_polygon(a.lerp(b,(edge[2]+edge[3])*0.5),art.relief.loop))
	print("PASS Surface: clipped material edge intervals reach actual brush boundary")
	surf.pick_decal.button_pressed=true
	var line=h.canvas_for(decal)*ds.matrix*decal.contour(ds)
	I.click(c,line[line.size()/2])
	assert(surf.decal==decal and not surf.pick_decal.button_pressed and not decal.has_surface())
	surf.decals.select(-1)
	surf.select_decal(-1)
	print("PASS height mesh and explicit canvas decal selection without implicit attachment")
	var v=undo.get_version()
	await Buttons.more_action(tree, w, surf, LocaleText.t("Наложить"))
	assert(undo.get_version()==v and not decal.has_surface() and not other.has_surface())
	print("PASS Edit14: actual canvas selection creates existing flat relief, no implicit decal assignment")
	# Explicit pair through the same Actions → effects scope route.
	w.choose("pick")
	h.picking.select_nodes([art,decal])
	w.actions_button.pressed.emit()
	var actions=h.workspace.layers
	assert(actions.context.visible and actions.commands.has("effects_context"))
	actions.context.id_pressed.emit(1000+actions.commands.find("effects_context"))
	actions.context.hide()
	h.effect_context.refresh()
	for i in h.effect_context.art_pick.item_count:
		if h.effect_context.art_pick.get_item_text(i)==str(art.name):UI.choose(h.effect_context.art_pick,i);break
	h.effect_context.actions.surface.pressed.emit()
	assert(surf.leader==art and surf.decal==decal)
	await Buttons.more_action(tree, w, surf, LocaleText.t("Наложить"))
	assert(decal.surface_target==art and decal.has_surface() and not other.has_surface())
	var flat_path=decal.contour(ds)
	await set_height(tree,w,surf.amount)
	assert(art.relief.height==80 and art.surface_field().prepare(art))
	var volume_path=decal.contour(ds)
	assert(volume_path!=flat_path)
	surf.view.value=35
	assert(art.relief.view==35 and decal.contour(ds)!=volume_path)
	var rotated=decal.contour(ds)
	surf.sx.value=13
	surf.sy.value=-7
	assert(decal.surface_x==13 and decal.surface_y==-7 and decal.contour(ds)!=rotated)
	surf.lighting.button_pressed=false
	assert(not art.relief.light)
	var dark_path=decal.contour(ds)
	surf.view.value=-35
	assert(decal.contour(ds)!=dark_path)
	surf.view.value=35
	assert(decal.contour(ds)==dark_path and surf.binding.text.contains(str(decal.name)))
	surf.lighting.button_pressed=true
	assert(art.relief.light)
	assert(art.surface_field().prepare(art) and art.surface_field().light.size()>0)
	assert(art.document==base_art and decal.document==base_decal and source.point_ids==ids)
	print("PASS Edit14: group context explicit decal, height, existing view, offsets and light change geometry without source modifications")
	# Attach a fresh open stroke. Disable lighting to check projected geometry alone.
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var ink=h.chosen
	for q_local in [Vector2(205,125),Vector2(210,175),Vector2(219,245)]:
		I.click(c,h.canvas_for(art)*q_local)
	w.pen_finish.pressed.emit()
	var line_shape=ink.document.shapes[0]
	assert(not line_shape.closed)
	w.choose("pick")
	h.focus(art)
	w.choose("surface")
	surf.pick_decal.button_pressed=true
	I.click(c,h.canvas_for(ink)*line_shape.matrix*ink.contour(line_shape)[0])
	assert(surf.decal==ink)
	await Buttons.more_action(tree, w, surf, LocaleText.t("Наложить"))
	assert(ink.surface_target==art)
	surf.lighting.button_pressed=false
	var line_before=ink.contour(line_shape)
	surf.view.value=-35
	assert(ink.contour(line_shape)!=line_before)
	surf.view.value=35
	assert(ink.contour(line_shape)==line_before)
	for rotation in [-100,100]:
		for tilt in [-100,100]:
			surf.view.value=rotation
			surf.pitch.value=tilt
			assert(surface.prepare(art) and surface.positive())
			for point in ink.contour(line_shape):assert(point.is_finite())
	surf.view.value=35
	surf.pitch.value=0
	assert(ink.contour(line_shape)==line_before)
	print("PASS Surface rotation and tilt extremes preserve a finite, non-folded field without Light")
	surf.lighting.button_pressed=true
	UI.choose(surf.decals,find_decal(surf,decal))
	print("PASS open Ink attached to relief follows rotation with lighting disabled")
	var bitmap=preload("res://addons/atelier/runtime/image_layer.gd").new()
	bitmap.name="SurfaceBitmap"
	bitmap.source=bitmap.ImageSource.new()
	var photo=Image.create(16,16,false,Image.FORMAT_RGBA8)
	photo.fill(Color(1.0,0.0,1.0,0.65))
	assert(bitmap.source.encode(photo,Rect2(185,140,42,74),"qa.png"))
	art.get_parent().add_child(bitmap)
	bitmap.owner=root
	bitmap.transform=art.transform
	var raster_rest=bitmap.image_outline(true)
	var raster_base=bitmap.transform
	surf.sync()
	assert(find_decal(surf,bitmap)>=0 and not bitmap.has_surface())
	await Buttons.click_button(tree,surf.pick_decal,w.toolbar_view.scroll)
	var pick_at=h.canvas_for(bitmap)*raster_rest[0].lerp(raster_rest[1],0.48)
	Events.button(c.global_position+pick_at,true)
	Events.button(c.global_position+pick_at,false)
	await Buttons.frames(tree,5)
	assert(surf.decal==bitmap and not bitmap.has_surface())
	await Buttons.more_action(tree,w,surf,LocaleText.t("Наложить"))
	assert(bitmap.surface_target==art and bitmap.has_surface())
	assert(NativeHistory.native(w) and not bitmap.has_surface() and bitmap.image_outline()==raster_rest)
	assert(NativeHistory.native(w,true) and bitmap.has_surface())
	surf.lighting.button_pressed=false
	var before_raster=bitmap.image_outline()
	assert(before_raster.size()==bitmap.GRID*4)
	var raster_pixels_before=Rect2()
	if DisplayServer.get_name()!="headless":raster_pixels_before=await raster_pixels(tree,w,h,bitmap,"SurfaceRasterBefore")
	surf.view.value=-35
	assert(bitmap.image_outline()!=before_raster and not art.relief.light)
	if DisplayServer.get_name()!="headless":
		var turned=await raster_pixels(tree,w,h,bitmap,"SurfaceRasterTurn")
		assert(raster_pixels_before.get_center().distance_to(turned.get_center())>1.0)
	surf.view.value=35
	assert(bitmap.image_outline()==before_raster)
	surf.sx.value=8
	assert(bitmap.surface_x==8 and bitmap.image_outline()!=before_raster)
	var shifted=bitmap.image_outline()
	## Each committed relief property invalidates the cached field, so the
	# independent relative-transform check must use the current field.
	var live_surface=art.surface_field()
	assert(live_surface.prepare(art))
	var to_surface=art.global_transform.affine_inverse()*bitmap.global_transform
	var corner=to_surface.affine_inverse()*live_surface.map(to_surface*raster_rest[0]+live_surface.offset_for(bitmap))
	assert(shifted[0].distance_to(corner)<0.001,str([shifted[0],corner]))
	assert(bitmap.image_outline(true)==raster_rest and bitmap.transform==raster_base)
	assert(not other.has_surface() and decal.surface_x==13)
	if DisplayServer.get_name()!="headless":
		await raster_pixels(tree,w,h,bitmap,"SurfaceRaster")
		print("PASS Surface raster GPU compositing bounds and turn match projected outline")
	surf.lighting.button_pressed=true
	UI.choose(surf.decals,find_decal(surf,decal))
	print("PASS Surface raster pick, explicit attach, Undo and Redo, live rotation and offset with Light off")
	var surface_before=art.relief.duplicate(true)
	var decal_before=decal.contour(ds)
	await Buttons.click_button(tree,surf.brush,w.toolbar_view.scroll)
	surf.radius.value=30
	surf.strength.value=65
	var field=art.surface_field()
	assert(field.prepare(art))
	var q=surf.xf()*field.field.map(field.center)
	var p=q+Vector2(6,4)
	drag(c,q,p)
	assert(art.relief.stamps.size()>0 and art.relief!=surface_before and art.relief_preview.is_empty())
	var raised=art.relief.duplicate(true)
	var raised_path=decal.contour(ds)
	assert(raised_path!=decal_before and ink.contour(line_shape)!=line_before)
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	NativeHistory.native(w)
	assert(art.relief==surface_before and decal.contour(ds)==decal_before)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 6:await tree.process_frame
	NativeHistory.run(w,true)
	assert(art.relief==raised and decal.contour(ds)==raised_path)
	print("PASS Edit14: height brush actual transformed Edit input commits one action; native Undo/Edit Redo exact")
	h.focus(art)
	w.choose("surface")
	surf.brush.button_pressed=true
	field=art.surface_field()
	assert(field.prepare(art))
	q=surf.xf()*field.field.map(field.center)
	v=undo.get_version()
	I.mouse(c,q,MOUSE_BUTTON_RIGHT,true)
	assert(not art.relief_preview.is_empty())
	I.motion(c,q+Vector2(3,3),0)
	assert(art.relief==raised and art.relief_preview.is_empty() and undo.get_version()==v)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,true)
	assert(not art.relief_preview.is_empty())
	R.key(c,KEY_ESCAPE)
	assert(art.relief==raised and art.relief_preview.is_empty() and undo.get_version()==v)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,true)
	assert(not art.relief_preview.is_empty())
	decal.set_meta("_edit_lock_",true)
	h.sync()
	assert(art.relief==raised and art.relief_preview.is_empty() and not surf.active())
	surf.amount.value=90
	assert(art.relief==raised and undo.get_version()==v)
	decal.remove_meta("_edit_lock_")
	h.sync()
	other.visible=false
	h.sync()
	assert(find_decal(surf,other)<0)
	other.visible=true
	h.sync()
	assert(find_decal(surf,other)>=0)
	print("PASS Edit14: lost release, Escape, locked dependent and hidden candidate reject writes")
	# Existing link can be explicitly detached or restored without source overwrite.
	UI.choose(surf.decals,find_decal(surf,decal))
	assert(surf.decal==decal)
	await Buttons.more_action(tree, w, surf, LocaleText.t("Отвязать"))
	assert(not decal.has_surface())
	NativeHistory.run(w)
	assert(decal.surface_target==art and decal.contour(ds)==raised_path)
	await Buttons.more_action(tree, w, surf, LocaleText.t("Сброс высоты"))
	assert(art.relief.stamps.is_empty())
	NativeHistory.run(w)
	assert(art.relief==raised)
	print("PASS Edit14: detach and reset preserve source; Undo restores the same surface and decal")
	# Start directly on an already rotated and painted surface.
	h.focus(art)
	w.choose("surface")
	await Buttons.frames(tree)
	await Buttons.click_button(tree,surf.ink,w.toolbar_view.scroll)
	assert(not surf.ink.disabled and not surf.brush.button_pressed)
	field=art.surface_field()
	assert(field.prepare(art))
	var count=art.get_parent().get_child_count()
	var start=surf.xf()*field.field.map(Vector2(201,120))
	var middle=surf.xf()*field.field.map(Vector2(222,150))
	var end=surf.xf()*field.field.map(Vector2(202,180))
	drag(c,start-Vector2(500,0),start)
	assert(art.get_parent().get_child_count()==count)
	I.mouse(c,start,1,true)
	I.motion(c,middle,1)
	assert(surf.drag.screen.size()>1)
	I.motion(c,end,0)
	assert(surf.drag.is_empty() and art.get_parent().get_child_count()==count)
	I.mouse(c,start,1,true)
	I.motion(c,middle,1)
	var previous_zoom=c.zoom
	var previous_offset=c.offset
	var shift=Vector2(21,-17)
	I.mouse(c,middle,MOUSE_BUTTON_WHEEL_UP,true)
	I.mouse(c,middle,MOUSE_BUTTON_MIDDLE,true)
	I.motion(c,middle+shift,MOUSE_BUTTON_MASK_MIDDLE|MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,middle+shift,MOUSE_BUTTON_MIDDLE,false)
	assert(c.held and c.zoom>previous_zoom and not surf.drag.is_empty())
	var display=c.gesture_view()
	assert((display*surf.drag.screen[-1]).distance_to(middle+shift)<0.2)
	var finish=surf.xf()*field.field.map(Vector2(202,180))
	for frame in 3:await tree.process_frame
	assert(c.held and surf.drag.has("screen") and surf.ink.button_pressed)
	I.mouse(c,finish,1,false)
	assert(not c.held and surf.drag.is_empty())
	c.zoom=previous_zoom
	c.offset=previous_offset
	var direct=surf.decal
	assert(direct and direct.surface_target==art and direct.document.surface_local)
	assert(direct.get_parent()==art.get_parent() and direct in c.visible_art())
	var path=direct.document.shapes[0]
	var result=direct.contour(path)
	assert((h.canvas_for(direct)*result[0]).distance_to(start)<0.2)
	assert((h.canvas_for(direct)*result[-1]).distance_to(end)<0.2)
	NativeHistory.run(w)
	assert(not direct.is_inside_tree())
	NativeHistory.run(w,true)
	assert(direct.has_surface() and direct.contour(path)==result)
	surf.view.value=-35
	assert(direct.contour(path)!=result)
	surf.view.value=35
	var proof=PackedScene.new()
	assert(proof.pack(root)==OK and ResourceSaver.save(proof,"res://tests/proof/SurfaceInk.tscn")==OK)
	print("PASS Surface Ink follows the cursor in current pose, cancels cleanly and binds in one Undo")
	NativeHistory.run(w) # Undo restoring view
	NativeHistory.run(w) # Undo turning
	NativeHistory.run(w) # Undo Ink
	assert(not direct.is_inside_tree())
	# Draw a closed stroke in material space, then tilt it independently.
	h.focus(art)
	w.choose("surface")
	surf.ink.button_pressed=true
	assert(surf.closed_ink.is_visible_in_tree() and surf.pitch.is_visible_in_tree())
	surf.closed_ink.button_pressed=true
	assert(not surf.can_close(PackedVector2Array([Vector2(200,100),Vector2(220,130),Vector2(200,130),Vector2(220,100)])))
	I.mouse(c,start,1,true)
	I.motion(c,middle,1)
	I.mouse(c,end,1,false)
	var loop_layer=surf.decal
	assert(loop_layer!=direct and loop_layer.surface_target==art)
	var outline=loop_layer.document.shapes[0]
	var contour_before=loop_layer.contour(outline)
	assert(outline.closed and contour_before[0].distance_to(contour_before[-1])<0.01)
	surf.pitch.value=45
	assert(art.relief.pitch==45 and loop_layer.contour(outline)!=contour_before)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png("res://tests/proof/SurfaceTilt.png")
	assert(proof.pack(root)==OK and ResourceSaver.save(proof,"res://tests/proof/SurfaceClosed.tscn")==OK)
	NativeHistory.run(w)
	assert(art.relief==raised)
	NativeHistory.run(w)
	assert(not loop_layer.is_inside_tree())
	surf.closed_ink.button_pressed=false
	# Saving during a draft must cancel it rather than serialize an unsaved stroke.
	h.focus(art)
	w.choose("surface")
	surf.brush.button_pressed=true
	field=art.surface_field()
	q=surf.xf()*field.field.map(field.center)
	var raster_saved=bitmap.image_outline()
	I.mouse(c,q,MOUSE_BUTTON_RIGHT,true)
	assert(not art.relief_preview.is_empty())
	var rel_art=str(root.get_path_to(art))
	var rel_decal=str(root.get_path_to(decal))
	var rel_raster=root.get_path_to(bitmap)
	EditorInterface.save_scene_as("res://tests/proof/Edit14Surface.tscn",false)
	for i in 15:await tree.process_frame
	assert(art.relief_preview.is_empty() and art.relief==raised)
	var copy=ResourceLoader.load("res://tests/proof/Edit14Surface.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var cp_art=copy.get_node(rel_art)
	var cp_decal=copy.get_node(rel_decal)
	assert(cp_art.relief==raised and cp_decal.surface_target==cp_art and cp_decal.surface_x==13 and cp_decal.surface_y==-7)
	assert(cp_art.document.shapes[0].point_ids==ids)
	var cp_bitmap=copy.get_node(rel_raster)
	tree.root.add_child(copy)
	var raster_copy=cp_bitmap.image_outline()
	assert(cp_bitmap.has_surface() and cp_bitmap.surface_target==cp_art and cp_bitmap.surface_x==8)
	assert(raster_copy.size()==raster_saved.size() and cp_bitmap.image_outline(true)==raster_rest)
	for i in raster_saved.size():assert(raster_copy[i].distance_to(raster_saved[i])<0.01)
	copy.free()
	print("PASS Surface raster reload preserves the target, original UV rectangle and projected contour")
	w.choose("pick")
	await preload("deformer_layers_check.gd").open_owner(h, "surface", art, [decal, bitmap], [other], undo)
	h.focus(art)
	var ctx=h.effect_context
	ctx.show()
	for i in 5:await tree.process_frame
	ctx.refresh()
	var surface_row=ctx.data.find_custom(func(r):return r.action=="surface")
	assert(surface_row>=0)
	ctx.effects.entries[surface_row].select(0)
	assert(ctx.effects.remove.disabled)
	h.focus(decal)
	for i in 5:await tree.process_frame
	ctx.refresh()
	surface_row=ctx.data.find_custom(func(r):return r.action=="surface")
	assert(surface_row>=0)
	ctx.effects.entries[surface_row].select(0)
	assert(not ctx.effects.remove.disabled)
	ctx.effects.remove.pressed.emit()
	assert(decal.surface_target==null and art.relief==raised)
	NativeHistory.run(w)
	assert(decal.surface_target==art and decal.surface_x==13 and decal.surface_y==-7)
	print("PASS Edit14: real Save Scene As cancels uncommitted height stroke; reopen retains relief, attachment, offsets and source IDs")
