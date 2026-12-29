@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Check=preload("workshop_check.gd")
const Polish=preload("workshop_polish_check.gd")

static func check(host):
	var tree=host.get_tree()
	for f in 180:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for f in 18:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn")
	var w=host.workspace
	var l=w.layers
	var quick=w.draw_quick
	l.show()
	var a=Polish.rectangle(host,Vector2(100,100),Vector2(220,210))
	var b=Polish.rectangle(host,Vector2(400,100),Vector2(520,210))
	var history=host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	host.focus(a)
	w.run("pen")
	w.refresh()
	assert(quick.row.visible and quick.path_source==host.pen.list and quick.new_path.visible and not w.pages.is_visible_in_tree())
	assert(not quick.new_path.disabled)
	quick.new_path.pressed.emit()
	Check.click(host,Vector2(300,280))
	Check.click(host,Vector2(355,340))
	w.refresh()
	assert(a.document.shapes.size()==2 and not quick.finish.disabled and not a.document.shapes[1].closed)
	var path_id=a.document.shapes[1].svg_id
	quick.finish.pressed.emit()
	assert(host.pen.enabled.button_pressed and not host.pen.extending)
	print("PASS artist07: compact pen creates second path with actual canvas gestures; finish uses canonical state")

	w.run("nodes")
	w.refresh()
	assert(quick.row.visible and not w.pages.is_visible_in_tree() and quick.path_source==host.nodes.picker and quick.path.item_count==2)
	quick.path.select(1)
	quick.path.item_selected.emit(1)
	assert(host.nodes.active==1 and a.document.shapes[host.nodes.active].svg_id==path_id)
	quick.tangents.select(2)
	quick.tangents.item_selected.emit(2)
	assert(host.nodes.tangents.selected==2)
	var point=host.nodes.matrix()*a.document.shapes[1].curve.get_point_position(0)
	assert(Check.mouse(host,point,MOUSE_BUTTON_LEFT,true))
	assert(Check.mouse(host,point,MOUSE_BUTTON_LEFT,false))
	assert(quick.sharp.visible and not quick.sharp.disabled and not quick.remove.disabled)
	var saved_point=a.document.shapes[1].point_ids[0]
	quick.details.pressed.emit()
	assert(w.pages.is_visible_in_tree() and w.pages.get_current_tab_control()==host.pen.panel and not quick.path.visible and host.nodes.toggle.button_pressed)
	quick.details.pressed.emit()
	assert(not w.pages.is_visible_in_tree() and quick.path.visible and host.nodes.toggle.button_pressed and host.nodes.active==1)
	print("PASS artist07: canonical path/tangent/node controls, explicit Details expansion/collapse retains selection and mode")

	# The last pen action was the second point. Undo makes that path too short
	# for Nodes. The list and selected path must already be safe, no next click.
	history.undo()
	assert(host.nodes.toggle.button_pressed and host.nodes.active==0 and host.nodes.picker.item_count==1 and quick.path.item_count==1)
	history.redo()
	assert(host.nodes.toggle.button_pressed and host.nodes.active>=0 and host.nodes.picker.item_count==2 and quick.path.item_count==2)
	quick.path.select(1)
	quick.path.item_selected.emit(1)
	point=host.nodes.matrix()*a.document.shapes[1].curve.get_point_position(0)
	assert(Check.mouse(host,point,MOUSE_BUTTON_LEFT,true))
	var move=InputEventMouseMotion.new()
	move.position=point+Vector2(-13,15)
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(move))
	assert(Check.mouse(host,move.position,MOUSE_BUTTON_LEFT,false))
	assert(a.document.shapes[1].point_ids[0]==saved_point)
	history.undo()
	assert(host.nodes.toggle.button_pressed and host.nodes.active==1 and host.nodes.selection[0]==0 and a.document.shapes[1].point_ids[0]==saved_point)
	print("PASS artist07: undo/redo refreshes removed/restored path immediately, valid anchor/contour IDs survive geometry undo")

	# Native artist tree selection route (same dedicated callback as the dock).
	l.refresh()
	l.list.deselect_all()
	l.items[b].select(0)
	l.pending_selection=true
	l.apply_selection()
	assert(host.chosen==b and host.nodes.art==b and host.nodes.toggle.button_pressed and quick.path.item_count==1)
	l.refresh()
	l.list.deselect_all()
	l.items[a].select(0)
	l.pending_selection=true
	l.apply_selection()
	assert(host.chosen==a and host.nodes.art==a and host.nodes.toggle.button_pressed and host.nodes.active==1)
	assert(host.nodes.selection[0]==0 and a.document.shapes[1].point_ids[host.nodes.selection[0]]==saved_point)
	# Capture loss / hidden selection never keeps a writable node panel.
	host.focus(a.get_parent())
	assert(not host.nodes.toggle.button_pressed and not quick.row.visible)
	print("PASS artist07: actual artist tree selection preserves Nodes across drawings and remembers per-Art path/anchor; group exits safely")

	host.focus(a)
	w.run("pen")
	quick.new_path.pressed.emit()
	var before_a=a.document
	var before_b=b.document
	assert(Check.mouse(host,Vector2(350,380),MOUSE_BUTTON_LEFT,true))
	assert(host.pen.draft!=null)
	l.refresh()
	l.list.deselect_all()
	l.items[b].select(0)
	l.pending_selection=true
	l.apply_selection()
	assert(host.pen.target==b and host.pen.enabled.button_pressed and host.pen.draft==null and host.pen.active=="")
	assert(a.document==before_a and b.document==before_b and quick.row.visible)
	print("PASS artist07: explicit artist-layer change while Pen is active cancels the unsaved stroke, keeps tool and no cross-write")

	w.run("pick")
	host.focus(a)
	assert(Check.mouse(host,Vector2(160,150),MOUSE_BUTTON_RIGHT,true))
	assert(l.context.item_count<=12 and l.context_groups.size()==4)
	for id in ["nodes","warp","effects_context"]:assert(l.context.get_item_index(1000+l.commands.find(id))>=0)
	var creation=l.context_groups.ArtistCreate
	assert(creation.get_item_index(1000+l.commands.find("pen"))>=0)
	var line_id=1000+l.commands.find("line")
	assert(creation.get_item_index(line_id)>=0 and not creation.is_item_disabled(creation.get_item_index(line_id)))
	l.context.hide()
	creation.id_pressed.emit(line_id)
	assert(host.pen.creation_kind=="line" and quick.row.visible and quick.new_path.disabled and not host.pen.fill_switch.button_pressed)
	var line=host.chosen
	assert(Check.mouse(host,Vector2(570,250),MOUSE_BUTTON_LEFT,true))
	move.position=Vector2(640,300)
	assert(host._forward_canvas_gui_input(move))
	assert(Check.mouse(host,move.position,MOUSE_BUTTON_LEFT,false))
	assert(host.pen.creation_kind=="line" and line.document.shapes.size()==1)
	var segment=line.document.shapes[0]
	assert(not segment.closed and segment.fill.a==0 and segment.curve.point_count==2)
	assert(segment.curve.get_point_out(0)==Vector2.ZERO and segment.curve.get_point_in(1)==Vector2.ZERO)
	Check.click(host,Vector2(570,250))
	Check.click(host,Vector2(640,300))
	quick.finish.pressed.emit()
	assert(line.document.shapes.size()==2 and not line.document.shapes[1].closed and line.document.shapes[1].fill.a==0 and host.picking.mode=="pick")
	print("PASS artist07: grouped Art menu routes actual no-fill line creation; frequent nodes/Warp/effects stay in root")

	# Canonical node menu still owns point RMB; group menu never shadows it.
	host.focus(line)
	w.run("nodes")
	point=host.nodes.matrix()*line.document.shapes[0].curve.get_point_position(0)
	assert(Check.mouse(host,point,MOUSE_BUTTON_RIGHT,true))
	assert(host.nodes.node_menu.get_item_index(30)>=0 and host.nodes.node_menu.get_item_index(35)>=0)
	host.nodes.node_menu.hide()
	var routes=l.help_button.get_popup()
	assert(routes.item_count==4)
	var help=routes.get_node("HelpLinks")
	help.index_pressed.emit(0)
	assert(host.influences.panel.is_visible_in_tree() and host.chosen==line)
	print("PASS artist07: RMB node links remain independent; grouped quick routes open canonical effects panel")

	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for f in 18:await tree.process_frame
	var ribbon=EditorInterface.get_edited_scene_root().get_node("Figure/Bend/Ribbon")
	host.focus(ribbon)
	w.run("weights")
	host.weights.paint.button_pressed=true
	w.refresh()
	var brush=host.brush_quick
	assert(brush.bar.visible and brush.title.text==LocaleText.pair("Кисть · Веса", "Brush · Weights") and not quick.row.visible)
	brush.radius.value=69
	host.weights.power.value=64
	assert(host.weights.radius.value==69 and brush.power.value==64)
	host.weights.stop()
	w.refresh()
	assert(not brush.bar.visible)
	brush.radius.value=20
	assert(host.weights.radius.value==69)
	w.run("keys")
	assert(host.keys.bound())
	host.keys.edit.button_pressed=true
	w.refresh()
	assert(not quick.row.visible and not host.pen.style_row.visible and not brush.bar.visible)
	var before=ribbon.document
	quick.sharp.pressed.emit()
	assert(ribbon.document==before and host.keys.editing())
	w.release_key()
	print("PASS artist07: quick brush shares canonical ranges; contextual drawing controls cannot edit during key transaction")
