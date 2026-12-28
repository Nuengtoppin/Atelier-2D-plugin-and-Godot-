@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const R=preload("res://addons/atelier/runtime/screen_renderer.gd")

static func move(tree,pos):
	var e=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(2050,1400)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var w=h.edit_screen
	var c=w.canvas
	var buttons=preload("edit20_palette_check.gd")
	var p=h.pen
	if "--reopen" in OS.get_cmdline_user_args():
		assert(c.show_grid and c.paper.is_equal_approx(Color("232a35")) and c.spacing==24)
		w.strip.grid.button_pressed=false
		w.strip.step.value=32
		w.strip.set_paper(Color.WHITE)
		print("PASS paper and grid preferences survive restarting the editor independently of artwork")
		tree.quit()
		return
	assert(c.stage_rect()==Rect2(0,0,960,640))
	assert(Rect2(Vector2.ZERO,c.size).encloses(c.camera()*c.stage_rect()))
	var view=c.camera()
	for i in c.guides.size():
		var flag=c.guides.values()[i]
		c.view_menu.get_popup().id_pressed.emit(i)
		assert(c.guides.values()[i]!=flag)
		c.view_menu.get_popup().id_pressed.emit(i)
	assert(view==c.camera() and not root.find_children("*","Camera2D",true,false))
	c.view_menu.get_popup().id_pressed.emit(14)
	assert(c.frame_options.visible)
	c.inherited_frame.button_pressed=false
	for i in 4:c.frame_fields[i].value=[-45,35,720,450][i]
	c.frame_options.confirmed.emit()
	c.frame_options.hide()
	assert(c.document_rect()==Rect2(-45,35,720,450) and c.stage_rect()==Rect2(0,0,960,640))
	assert(History.native(w) and c.document_rect()==c.stage_rect())
	assert(History.native(w,true) and c.document_rect().position==Vector2(-45,35))
	assert(c.paper==Color.WHITE and not c.show_grid)
	await buttons.click_button(tree,w.category_buttons.draw)
	await buttons.click_button(tree,w.draw_buttons.rectangle,w.palette_scroll)
	c.offset=Vector2(120,100)
	c.zoom=1.0
	var a=c.global_position+c.offset+Vector2(90,70)
	UI.drag(tree,a,a+Vector2(120,120))
	await UI.frames(tree,6)
	var first=h.chosen
	var b=a+Vector2(190,0)
	UI.drag(tree,b,b+Vector2(120,120))
	await UI.frames(tree,6)
	var second=h.chosen
	print("TARGET ",second.name," mode=",w.mode," title=",p.style_title.text," target=",p.style_target())
	assert(second!=first and p.style_target()==second.document.shapes[0])
	c.view_menu.get_popup().id_pressed.emit(12)
	assert((c.camera()*h.frame.bounds(second,true).get_center()).distance_to(c.size*0.5)<0.01)
	c.view_menu.get_popup().id_pressed.emit(11)
	assert((c.camera()*Vector2(480,320)).distance_to(c.size*0.5)<0.01)
	c.offset=Vector2(120,100)
	c.zoom=1.0
	var strip=w.strip
	var defaults=p.brush.duplicate()
	var original=first.document
	await buttons.click_button(tree,strip.colors[5])
	assert(second.document.shapes[0].fill==Color("ce3548") and is_same(first.document,original))
	var before=second.document
	await buttons.click_button(tree,p.fill)
	assert(p.preview and p.fill.get_popup().visible)
	var version=history.get_version()
	for k in 20:
		p.fill.color=Color(0.1,k*0.03,0.4)
		p.fill.color_changed.emit(p.fill.color)
	assert(is_same(second.document,before) and second.pen_preview.fill==p.fill.color and history.get_version()==version)
	p.fill.get_popup().hide()
	await UI.frames(tree,4)
	assert(not second.pen_preview and second.document.shapes[0].fill==p.fill.color)
	assert(History.native(w) and is_same(second.document,before))
	assert(History.native(w,true))
	strip.channel.select(1)
	strip.channel.item_selected.emit(1)
	await buttons.click_button(tree,strip.colors[13])
	assert(strip.width_policy.visible and not second.preserve_stroke_width)
	strip.width_policy.select(1)
	strip.width_policy.item_selected.emit(1)
	assert(second.preserve_stroke_width and not first.preserve_stroke_width)
	assert(History.native(w) and not second.preserve_stroke_width)
	assert(History.native(w,true) and second.preserve_stroke_width)
	p.width.value=8
	assert(second.document.shapes[0].stroke==Color("3478df") and second.document.shapes[0].width==8)
	print("PASS two consecutive rectangles, visible swatches, live color popup, one undo and width")
	strip.channel.select(0)
	strip.channel.item_selected.emit(0)
	strip.kind.select(1)
	strip.kind.item_selected.emit(1)
	await UI.frames(tree,8)
	assert(strip.bar.is_visible_in_tree() and strip.handles.button_pressed)
	var tip=strip.geometry().pts[1]+c.global_position
	UI.drag(tree,tip,tip+Vector2(0,24))
	var gradient=second.document.shapes[0].fill_gradient
	assert(gradient and absf(gradient.end.y-0.7)<0.002)
	strip.change_stop(1)
	assert(second.document.shapes[0].fill_gradient.stops.get_point_count()==3 and gradient.stops.get_point_count()==2)
	strip.kind.select(2)
	strip.kind.item_selected.emit(2)
	assert(second.document.shapes[0].fill_gradient.kind==1)
	strip.handles.button_pressed=false
	print("PASS linear and radial gradient, handle drag and independent stops")
	await buttons.click_button(tree,w.draw_buttons.ellipse,w.palette_scroll)
	UI.drag(tree,a+Vector2(0,170),a+Vector2(120,285))
	await UI.frames(tree,6)
	var ellipse=h.chosen
	assert(ellipse!=second and p.style_target()==ellipse.document.shapes[0])
	assert(p.brush==defaults and ellipse.document.shapes[0].fill==defaults[0])
	var saved=history.get_version()
	strip.set_paper(Color("232a35"))
	strip.grid.button_pressed=true
	strip.step.value=24
	await UI.frames(tree,3)
	assert(c.show_grid and c.spacing==24 and c.paper==Color("232a35") and history.get_version()==saved)
	strip.set_paper(Color.WHITE)
	strip.grid.button_pressed=false
	strip.step.value=32
	print("PASS ellipse, independent paper and grid, no document history")
	await buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var q=a+Vector2(420,150)
	UI.click(tree,q)
	await buttons.click_button(tree,w.category_buttons.deform)
	assert(w.category=="deform")
	await buttons.click_button(tree,w.category_buttons.draw)
	UI.click(tree,q+Vector2(140,60))
	await buttons.click_button(tree,w.pen_finish)
	await buttons.click_button(tree,w.category_buttons.deform)
	assert(w.category=="deform")
	await buttons.click_button(tree,w.modes.joins,w.palette_scroll)
	assert(w.mode=="joins" and h.joins.is_visible_in_tree())
	if not h.joins.pick.disabled:h.joins.pick.button_pressed=true
	await buttons.click_button(tree,w.category_buttons.draw)
	await buttons.click_button(tree,w.modes.pick)
	assert(not h.joins.pick.button_pressed and w.mode=="pick")
	await buttons.click_button(tree,w.category_buttons.deform)
	assert(w.category=="deform")
	await buttons.click_button(tree,w.category_buttons.draw)
	assert(w.category=="draw")
	print("PASS Pen finished and unfinished, Stitches and Draw/Deform navigation")
	# Explicit layer focus clears contour intent, even for the same owner.
	# Multiple paths must stay ambiguous until the picker chooses one.
	h.focus(ellipse)
	await UI.frames(tree,5)
	assert(not h.picking.path_intent() and p.style_path.visible and p.stroke.disabled)
	p.style_path.select(2)
	p.style_path.item_selected.emit(2)
	assert(not p.stroke.disabled and p.fill.disabled)
	var saved_doc=ellipse.document
	strip.refresh_layers()
	var index=strip.last.find([second.get_instance_id(),str(second.name)])
	assert(index>=0)
	strip.layers.select(index+1)
	strip.layers.item_selected.emit(index+1)
	await UI.frames(tree,5)
	assert(h.chosen==second and p.style_target()==second.document.shapes[0])
	h.focus(ellipse)
	await UI.frames(tree,4)
	ellipse.set_meta("_edit_lock_",true)
	h.sync()
	await UI.frames(tree,5)
	assert(p.stroke.disabled and not p.width.editable)
	ellipse.remove_meta("_edit_lock_")
	h.picking.select_nodes([first,ellipse])
	await UI.frames(tree,5)
	assert(not p.width.editable and ellipse.document==saved_doc)
	h.focus(ellipse)
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK)
	var file="res://tests/proof/DrawingHierarchy.tscn"
	assert(ResourceSaver.save(packed,file)==OK)
	var copy=ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(copy.get_meta(c.FRAME_KEY)==Rect2(-45,35,720,450))
	assert(copy.get_node(root.get_path_to(second)).preserve_stroke_width)
	assert(copy.get_node(root.get_path_to(second)).document.shapes[0].fill_gradient.kind==1)
	assert(copy.get_node(root.get_path_to(ellipse)).document.shapes.size()==2)
	copy.free()
	var lib=h.workspace.library
	var revision=lib.thumbnail_key(second)
	var old_stop=second.document.shapes[0].fill_gradient.stops.get_color(0)
	second.document.shapes[0].fill_gradient.stops.set_color(0,Color.LIME)
	assert(lib.thumbnail_key(second)!=revision)
	second.document.shapes[0].fill_gradient.stops.set_color(0,old_stop)
	assert(lib.thumbnail_key(second)==revision)
	if DisplayServer.get_name()!="headless":
		lib.source.select(1)
		lib.dock.make_visible()
		lib.rebuild()
		await UI.frames(tree,40)
		assert(lib.icon_cache.has(revision))
		var image=lib.icon_cache[revision].get_image()
		assert(image.get_pixel(48,48).a>0.1 and image.get_pixel(48,48)!=image.get_pixel(20,22))
		image.save_png("user://library_gradient.png")
		tree.root.get_texture().get_image().save_png("user://studio.png")
		print("PASS Library rest-pose gradient revision and GPU thumbnail")
	var svg="user://HierarchyGradient.svg"
	var source=FileAccess.open(svg,FileAccess.WRITE)
	source.store_string('<svg width="200" height="140"><defs><linearGradient id="g" gradientTransform="translate(0.1 0)"><stop stop-color="blue"/><stop offset="1" stop-color="red"/></linearGradient><radialGradient id="r" href="#g" cx="0.5" cy="0.5" r="0.5"/></defs><rect id="Band" x="10" y="12" width="180" height="100" fill="url(#g)" stroke="url(#r)" stroke-width="2.375"/></svg>')
	source.close()
	var doc=await preload("open_file_check.gd").open(w.add_file,svg)
	var band=doc.find_child("Band",true,false)
	h.focus(band)
	await UI.frames(tree,8)
	strip.channel.select(0)
	strip.channel.item_selected.emit(0)
	assert(strip.bar.is_visible_in_tree() and strip.kind.selected==1)
	var initial=band.document.shapes[0]
	var paint=initial.fill_gradient
	var stroke=initial.stroke_gradient.signature()
	await buttons.click_button(tree,strip.stop_color)
	strip.stop_color.color=Color.GREEN
	strip.stop_color.color_changed.emit(Color.GREEN)
	assert(band.pen_preview and paint.stops.get_color(0)!=Color.GREEN)
	strip.stop_color.get_popup().hide()
	await UI.frames(tree,5)
	var result=band.document.shapes[0]
	assert(result.fill_gradient.stops.get_color(0)==Color.GREEN and result.fill_gradient.transform==paint.transform)
	assert(result.stroke_gradient.signature()==stroke and result.width==initial.width)
	assert(History.native(w) and band.document.shapes[0]==initial)
	print("PASS imported SVG gradient stop edits retain transforms, independent radial stroke and fractional width")
	strip.set_paper(Color("232a35"))
	strip.grid.button_pressed=true
	strip.step.value=24
	print("PASS open stroke, target path, protected and mixed selection, gradient save/reopen")
	tree.quit()
