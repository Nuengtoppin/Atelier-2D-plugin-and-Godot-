@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Art=preload("res://addons/atelier/runtime/art.gd")

static func mouse(host,point,button,pressed,shift=false):
	var e=InputEventMouseButton.new()
	e.position=point
	e.button_index=button
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and button==MOUSE_BUTTON_LEFT else 0
	e.pressed=pressed
	e.shift_pressed=shift
	return host._forward_canvas_gui_input(e)

static func click(host,point,shift=false):
	assert(mouse(host,point,MOUSE_BUTTON_LEFT,true,shift))
	assert(mouse(host,point,MOUSE_BUTTON_LEFT,false,shift))

static func local_point(art,p):
	return art.get_viewport_transform()*art.global_transform*p

static func check(host):
	var tree=host.get_tree()
	for _i in 300:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 45:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	for i in 5:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn")
	assert(l.rows.is_empty())
	l.run("form")
	var fill=host.chosen
	assert(fill is Art and host.pen.enabled.button_pressed)
	for pos in [Vector2(120,100),Vector2(260,105),Vector2(275,230),Vector2(110,220)]:
		click(host,local_point(fill,pos))
	# Closing can drag the incoming tangent. The path commits on release.
	click(host,local_point(fill,Vector2(120,100)))
	assert(fill.document.shapes[0].closed and fill.document.shapes[0].fill.a>0)
	var parent=fill.get_parent()
	l.run("line")
	var line=host.chosen
	assert(line is Art and line!=fill)
	for pos in [Vector2(285,115),Vector2(385,150),Vector2(335,245)]:
		click(host,local_point(line,pos))
	var end=InputEventKey.new()
	end.keycode=KEY_ENTER
	end.pressed=true
	assert(host._forward_canvas_gui_input(end))
	assert(not line.document.shapes[0].closed and line.document.shapes[0].fill.a==0.0)
	var line_name=line.name
	var fill_name=fill.name
	for i in 4:await tree.process_frame
	assert(l.items.has(fill) and l.items.has(line) and l.order==[line,fill])
	print("PASS workshop: native canvas draws closed fill and open stroke from blank")
	w.run("pick")
	click(host,local_point(fill,Vector2(185,165)))
	click(host,local_point(line,Vector2(285,115)),true)
	assert(host.picking.roots.has(fill) and host.picking.roots.has(line))
	assert(mouse(host,local_point(fill,Vector2(185,165)),MOUSE_BUTTON_RIGHT,true))
	var warp_id=l.commands.find("warp")
	assert(warp_id>=0)
	var warp_row=l.context.get_item_index(1000+warp_id)
	assert(warp_row>=0 and not l.context.is_item_disabled(warp_row))
	l.context.hide()
	l.context.id_pressed.emit(1000+warp_id)
	assert(fill.warp!=null and fill.warp==line.warp and host.picking.roots.size()==2)
	assert(fill.get_parent()==parent and line.get_parent()==parent)
	print("PASS workshop: shift selection and canvas right-click create shared real Warp")
	w.run("pick")
	host.picking.select_nodes([fill])
	l.refresh()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	var before_fill=fill.transform
	var before_line=line.transform
	var fill_shape=fill.document.shapes[0]
	var line_shape=line.document.shapes[0]
	var rig=parent.get_node("Skeleton2D")
	l.shift_layer(-1)
	l.refresh()
	assert(l.order==[fill,line] and fill.get_parent()==parent and line.get_parent()==parent and parent.get_node("Skeleton2D")==rig)
	assert(fill.transform==before_fill and line.transform==before_line and fill.document.shapes[0]==fill_shape and line.document.shapes[0]==line_shape)
	history.undo()
	l.refresh()
	assert(l.order==[line,fill])
	history.redo()
	l.refresh()
	assert(l.order==[fill,line])
	var book=PackedScene.new()
	assert(book.pack(root)==OK)
	assert(ResourceSaver.save(book,"res://tests/proof/WorkshopReopen.tscn")==OK)
	var copy=load("res://tests/proof/WorkshopReopen.tscn").instantiate()
	var re_fill=copy.get_node("Figure/"+str(fill_name))
	var re_line=copy.get_node("Figure/"+str(line_name))
	assert(re_fill.z_index==fill.z_index and re_line.z_index==line.z_index and re_fill.warp==re_line.warp and re_fill.document.shapes[0].closed and not re_line.document.shapes[0].closed)
	copy.free()
	print("PASS workshop: visual order, unchanged parent/shape/rig, Undo/Redo, packed reload")
	# Two overlapping closed polygons. Both hit tests use the real renderer's contour.
	host.focus(parent)
	l.run("form")
	var swatch=host.chosen
	assert(swatch is Art and swatch!=fill and swatch.get_parent()==parent)
	for q in [Vector2(165,125),Vector2(240,130),Vector2(245,195),Vector2(170,195)]:
		click(host,local_point(swatch,q))
	click(host,local_point(swatch,Vector2(165,125)))
	assert(swatch.document.shapes[0].closed)
	w.run("pick")
	l.refresh()
	var overlap=local_point(swatch,Vector2(205,160))
	var first=l.order[0]
	assert(first==swatch or first==fill)
	var second=fill if first==swatch else swatch
	assert(l.order[1]==second)
	assert(host.picking.hits(overlap,[],false)==[first])
	host.picking.select_nodes([second])
	l.shift_layer(-1)
	l.refresh()
	assert(l.order[0]==second and host.picking.hits(overlap,[],false)==[second])
	history.undo()
	l.refresh()
	assert(l.order[0]==first and host.picking.hits(overlap,[],false)==[first])
	print("PASS workshop QA: overlapping closed swatches pick frontmost before swap, after swap and Undo")
	# Native Godot drawables are outside the verified artist order domain.
	var foreign=Polygon2D.new()
	foreign.name="NativePolygon"
	foreign.polygon=PackedVector2Array([Vector2(190,145),Vector2(230,150),Vector2(200,190)])
	parent.add_child(foreign)
	foreign.owner=root
	l.refresh()
	var prior_z=second.z_index
	var refused=l.stack_plan(second,-1)
	assert(not refused.has("changes") and refused.why.contains("NativePolygon"))
	l.shift_layer(-1)
	assert(second.z_index==prior_z and host.picking.hits(overlap,[],false)==[first])
	parent.remove_child(foreign)
	foreign.free()
	l.refresh()
	assert(l.stack_plan(second,-1).has("changes"))
	print("PASS workshop QA: foreign Godot Polygon2D blocks layer order changes until removed")
	# Native viewport input for Tree selection. Scroll to the actual visible
	# rows and recompute after each focus/selection change; the clipped dock
	# viewport is not the (possibly larger) content rectangle.
	var dock_scroll=l.box.get_parent() as ScrollContainer
	assert(dock_scroll!=null)
	var prior_window=tree.root.size
	for viewport in [Vector2i(1920,1080),Vector2i(1024,600)]:
		tree.root.size=viewport
		for f in 20:await tree.process_frame
		assert(l.list.size.x<=dock_scroll.size.x+1.0)
		host.picking.select_nodes([first,second])
		l.refresh()
		dock_scroll.ensure_control_visible(l.list)
		for f in 3:await tree.process_frame
		assert(l.list.is_visible_in_tree() and dock_scroll.scroll_horizontal==0)
		for item in [first,second]:
			l.list.scroll_to_item(l.items[item])
			for f in 2:await tree.process_frame
			var area=l.list.get_item_area_rect(l.items[item],0)
			var row=Rect2(l.list.get_global_transform_with_canvas()*area.position,area.size)
			var visible=row.intersection(l.list.get_global_rect()).intersection(dock_scroll.get_global_rect())
			assert(visible.size.x>4 and visible.size.y>4)
			var q=visible.get_center()
			var local_row=l.list.get_global_transform_with_canvas().affine_inverse()*q
			assert(l.list.get_item_at_position(local_row)==l.items[item])
			var e=InputEventMouseButton.new()
			e.position=q
			e.button_index=MOUSE_BUTTON_LEFT
			e.ctrl_pressed=item==second
			e.pressed=true
			e.button_mask=MOUSE_BUTTON_MASK_LEFT
			tree.root.push_input(e,true)
			await tree.process_frame
			e.pressed=false
			e.button_mask=0
			tree.root.push_input(e,true)
			for f in 2:await tree.process_frame
			assert(dock_scroll.scroll_horizontal==0)
			var sel=EditorInterface.get_selection().get_selected_nodes()
			assert((sel.size()==1 and first in sel) if item==first else (sel.size()==2 and first in sel and second in sel))
			if item==second:
				# Right-click the selected second row through the viewport. Layers
				# consumes gui_input even when Tree emits no item_mouse_selected.
				assert(l.items[first].is_selected(0) and l.items[second].is_selected(0))
				assert(not l.context.visible and l.list.get_item_at_position(local_row)==l.items[second])
				var right=InputEventMouseButton.new()
				right.position=q
				right.button_index=MOUSE_BUTTON_RIGHT
				right.button_mask=MOUSE_BUTTON_MASK_RIGHT
				right.pressed=true
				tree.root.push_input(right,true)
				await tree.process_frame
				right.pressed=false
				right.button_mask=0
				tree.root.push_input(right,true)
				assert(l.context.visible and l.context_from_layers and l.commands.has("warp"))
				assert(host.picking.roots.has(first) and host.picking.roots.has(second))
				l.context.hide()
				await tree.process_frame
		print("LAYOUT Layers tree ",viewport," viewport ",dock_scroll.size," tree ",l.list.size)
	tree.root.size=prior_window
	for f in 10:await tree.process_frame
	print("PASS workshop QA: RMB on a selected Tree row opens Layers commands and preserves both layers")
	print("PASS workshop QA: native viewport Tree click/Ctrl-click synchronizes multi-selection in clipped dock")
	host.picking.select_nodes([swatch])
	w.run("nodes")
	var node_editor=host.nodes
	var original_point=swatch.document.shapes[0].curve.get_point_position(0)
	assert(mouse(host,node_editor.matrix()*original_point,MOUSE_BUTTON_RIGHT,true))
	assert(node_editor.node_menu.get_item_index(1)>=0 and node_editor.node_menu.get_item_index(2)>=0)
	node_editor.node_menu.hide()
	node_editor.node_menu.id_pressed.emit(1)
	node_editor.coordinate_x.value=original_point.x+9
	node_editor.coordinate_y.value=original_point.y+4
	node_editor.coordinate_dialog.hide()
	node_editor.coordinate_dialog.confirmed.emit()
	assert(swatch.document.shapes[0].curve.get_point_position(0)==original_point+Vector2(9,4))
	history.undo()
	assert(swatch.document.shapes[0].curve.get_point_position(0)==original_point)
	var old_count=swatch.document.shapes[0].curve.point_count
	var midpoint=swatch.document.shapes[0].curve.get_point_position(0).lerp(swatch.document.shapes[0].curve.get_point_position(1),0.5)
	assert(mouse(host,node_editor.matrix()*midpoint,MOUSE_BUTTON_RIGHT,true))
	assert(node_editor.node_menu.get_item_index(3)>=0)
	node_editor.node_menu.hide()
	node_editor.node_menu.id_pressed.emit(3)
	assert(swatch.document.shapes[0].curve.point_count==old_count+1)
	var inserted=swatch.document.shapes[0].curve.get_point_position(1)
	assert(mouse(host,node_editor.matrix()*inserted,MOUSE_BUTTON_RIGHT,true))
	node_editor.node_menu.hide()
	node_editor.node_menu.id_pressed.emit(2)
	assert(swatch.document.shapes[0].curve.point_count==old_count)
	history.undo()
	assert(swatch.document.shapes[0].curve.point_count==old_count+1)
	history.undo()
	assert(swatch.document.shapes[0].curve.point_count==old_count)
	w.run("pick")
	print("PASS workshop tools: actual RMB anchor coordinates, segment insert, delete, Undo")
	host.focus(parent)
	var before_children=parent.get_child_count()
	for mode in ["rectangle","ellipse"]:
		l.run(mode)
		assert(l.primitive_mode==mode)
		var a=local_point(fill,Vector2(400,110))
		var b=local_point(fill,Vector2(490,200))
		assert(mouse(host,a,MOUSE_BUTTON_LEFT,true))
		var drag_event=InputEventMouseMotion.new()
		drag_event.position=b
		drag_event.button_mask=MOUSE_BUTTON_MASK_LEFT
		assert(host._forward_canvas_gui_input(drag_event))
		assert(mouse(host,b,MOUSE_BUTTON_LEFT,false))
		assert(parent.get_child_count()==before_children+1)
		var made=host.chosen
		assert(made is Art and made.document.shapes[0].closed and made.document.shapes[0].curve.point_count==5)
		var made_shape=made.document.shapes[0]
		assert(made_shape.point_ids.size()==5)
		assert((made_shape.curve.get_point_out(0).length()>0)==(mode=="ellipse"))
		history.undo()
		assert(parent.get_child_count()==before_children)
		host.focus(parent)
	l.run("rectangle")
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	assert(host._forward_canvas_gui_input(esc))
	assert(l.primitive_mode=="" and parent.get_child_count()==before_children)
	print("PASS workshop tools: rectangle and cubic ellipse via actual drag, editable Curve2D, Undo and Esc")
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 10:await tree.process_frame
	var ribbon=EditorInterface.get_edited_scene_root().get_node("Figure/Bend/Ribbon")
	host.focus(ribbon)
	var bend=ribbon.get_parent()
	var ribbon_xf=ribbon.transform
	var band=bend.get_node("Band")
	var band_xf=band.transform
	var weights=bend.skin_data.duplicate(true)
	var initial_path=ribbon.contour(ribbon.document.shapes[0])
	l.refresh()
	var bound_order=l.order.duplicate()
	assert(ribbon.skin_owner()==bend and not weights.maps.is_empty() and bend.field.sources.size()==2 and bend.field.sources.all(func(b):return b is Bone2D))
	var stage=EditorInterface.get_edited_scene_root()
	var bound_history=h.get_history_undo_redo(h.get_object_history_id(stage))
	l.shift_layer(-1)
	l.refresh()
	assert(l.order!=bound_order and l.order.find(ribbon)==bound_order.find(ribbon)-1)
	assert(ribbon.get_parent()==bend and band.get_parent()==bend and ribbon.transform==ribbon_xf and band.transform==band_xf)
	assert(ribbon.skin_owner()==bend and bend.skin_data==weights and ribbon.contour(ribbon.document.shapes[0])==initial_path)
	bound_history.undo()
	l.refresh()
	assert(l.order==bound_order and bend.skin_data==weights)
	bound_history.redo()
	l.refresh()
	assert(l.order!=bound_order and bend.skin_data==weights)
	var bound_book=PackedScene.new()
	assert(bound_book.pack(stage)==OK)
	assert(ResourceSaver.save(bound_book,"res://tests/proof/WorkshopBoundReopen.tscn")==OK)
	var bound_copy=load("res://tests/proof/WorkshopBoundReopen.tscn").instantiate()
	var re_ribbon=bound_copy.get_node("Figure/Bend/Ribbon")
	assert(re_ribbon.get_parent().skin_data==weights and re_ribbon.transform==ribbon_xf and re_ribbon.z_index==ribbon.z_index)
	bound_copy.free()
	print("PASS workshop: weighted rig, contour and transforms unchanged by reorder and reload")
	w.desk.show_dock()
	for i in 4:await tree.process_frame
	var d=w.desk
	assert(d.visible_tracks.size()>0)
	d.adjust(90,d.visible_tracks[0])
	assert(host.keys.editing() and host.keys.current()==90)
	var previous=ribbon.document
	assert(not l.guard("nodes") and not l.guard("warp"))
	w.run("nodes")
	assert(ribbon.document==previous and host.keys.editing() and not host.nodes.toggle.button_pressed)
	host.keys.edit.button_pressed=false
	assert(l.guard("nodes"))
	print("PASS workshop: key editing blocks base nodes/warp instead of switching silently")


	# The real editor callback path, including a key drag on the existing weighted ribbon.
	host.keys.edit.button_pressed=true
	var k=host.keys
	k.set_angle(45)
	assert(k.editing() and k.bound() and is_equal_approx(k.current(),45))
	var before_key=ribbon.parameters.duplicate(true)
	var shape=k.shape
	var token=k.id
	var curve_points=[]
	for i in shape.curve.point_count:curve_points.append([shape.curve.get_point_position(i),shape.curve.get_point_in(i),shape.curve.get_point_out(i)])
	var at=k.xf()*ribbon.anchors(shape)[1]
	assert(mouse(host,at,MOUSE_BUTTON_LEFT,true))
	assert(k.moving>=0)
	var motion=InputEventMouseMotion.new()
	motion.position=at+Vector2(12,9)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(motion))
	assert(mouse(host,motion.position,MOUSE_BUTTON_LEFT,false))
	assert(k.keys().has(45))
	var after_key=ribbon.parameters.duplicate(true)
	assert(after_key!=before_key and after_key[token].tracks[shape.svg_id][90]==before_key[token].tracks[shape.svg_id][90])
	for i in shape.curve.point_count:assert(curve_points[i]==[shape.curve.get_point_position(i),shape.curve.get_point_in(i),shape.curve.get_point_out(i)])
	assert(ribbon.document==previous)
	print("PASS workshop key: native 45-degree anchor gesture records correction, base and 90 unchanged")
	w.run("pick")
	assert(w.key_held() and not k.editing() and is_equal_approx(w.key_context.coordinate,45))
	assert(w.key_context.token==token and w.key_context.shape==shape.svg_id and w.key_context.art==ribbon)
	assert(not l.guard("nodes") and not l.guard("warp") and not l.guard("new") and not l.guard("rectangle") and not l.guard("ellipse"))
	host.picking.select_nodes([band])
	assert(w.key_held() and w.key_context.art==ribbon)
	# Test actual right-click on the held pose. Base actions remain grey and
	# even a stale popup callback cannot write to the scene.
	var hitpaths=host.picking.geometry(band)
	assert(not hitpaths.is_empty())
	var hitpoint=hitpaths[0][0][0]
	assert(mouse(host,hitpoint,MOUSE_BUTTON_RIGHT,true))
	var forbidden_id=l.commands.find("nodes")+1000
	assert(l.context.is_item_disabled(l.context.get_item_index(forbidden_id)))
	l.context.hide()
	l.context.id_pressed.emit(forbidden_id)
	assert(w.key_held() and ribbon.parameters==after_key and ribbon.document==previous)
	print("PASS workshop QA: held key RMB marks base actions disabled; stale callback guarded")
	var before_ribbon=ribbon.transform
	var before_band=band.transform
	# Selected read-only layer cannot be moved by the selection frame.
	var pos=local_point(band,Vector2(0,0))
	mouse(host,pos,MOUSE_BUTTON_LEFT,true)
	motion.position=pos+Vector2(28,15)
	host._forward_canvas_gui_input(motion)
	mouse(host,motion.position,MOUSE_BUTTON_LEFT,false)
	assert(ribbon.transform==before_ribbon and band.transform==before_band and ribbon.parameters==after_key)
	w.run("fx")
	assert(w.key_held() and not host.influences.editing() and l.status.text.begins_with(LocaleText.t("Влияния")))
	w.library.place(ribbon,false)
	w.library.symbol_action()
	assert(w.key_held() and ribbon.parameters==after_key and ribbon.document==previous)
	d.adjust(30,d.visible_tracks[0])
	assert(w.key_held())
	w.return_button.pressed.emit()
	assert(not w.key_held() and k.editing() and k.art==ribbon and k.id==token and k.shape.svg_id==shape.svg_id and is_equal_approx(k.current(),45))
	assert(ribbon.parameters==after_key and ribbon.document==previous)
	bound_history.undo()
	assert(ribbon.parameters==before_key)
	bound_history.redo()
	assert(ribbon.parameters==after_key)
	print("PASS workshop key: held selection/influence inspection, return same 45 key, Undo/Redo, no base change")
	w.run("pick")
	assert(w.key_held())
	var save=PackedScene.new()
	assert(save.pack(stage)==OK)
	assert(ResourceSaver.save(save,"res://tests/proof/WorkshopKeyReopen.tscn")==OK)
	EditorInterface.open_scene_from_path("res://tests/proof/WorkshopKeyReopen.tscn")
	for i in 12:await tree.process_frame
	assert(not w.key_held())
	var restored=EditorInterface.get_edited_scene_root().get_node("Figure/Bend/Ribbon")
	assert(restored.parameters==after_key)
	host.focus(restored)
	w.run("keys")
	var rk=host.keys
	assert(rk.bound() and rk.keys().has(45) and rk.keys().has(90))
	assert(rk.keys()[90]==before_key[token].tracks[shape.svg_id][90])
	print("PASS workshop key: scene switch clears held context, saved 45 and 90 reload")

	rk.edit.button_pressed=true
	host.focus(restored.get_parent().get_node("Band"))
	assert(w.key_held() and w.key_context.art==restored)
	var nodes_before=restored.figure.get_child_count()
	host.new_folder()
	host.draw_new()
	assert(w.key_held() and restored.figure.get_child_count()==nodes_before and restored.parameters==after_key)
	w.resume_key()
	assert(host.keys.editing() and host.keys.art==restored and is_equal_approx(host.keys.current(),45))
	var cancel_at=host.keys.xf()*restored.anchors(host.keys.shape)[1]
	assert(mouse(host,cancel_at,MOUSE_BUTTON_LEFT,true))
	motion.position=cancel_at+Vector2(7,4)
	assert(host._forward_canvas_gui_input(motion))
	var cancel=InputEventKey.new()
	cancel.pressed=true
	cancel.keycode=KEY_ESCAPE
	assert(host._forward_canvas_gui_input(cancel))
	assert(restored.preview_key.is_empty() and restored.parameters==after_key)
	w.run("pick")
	assert(w.key_held())
	w.release_key()
	assert(not w.key_held() and l.guard("nodes"))
	print("PASS workshop key: direct artist selection preserves context, new folder/drawing guard, Esc cancels gesture, explicit exit unlocks base")
