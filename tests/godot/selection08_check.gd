@tool
extends RefCounted

const InputProof=preload("tie_input_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

static func bounds(host,n):
	var rect=Rect2()
	var started=false
	for art in n.find_children("*","Node2D",true,false):
		if not art is Art:continue
		for path in host.picking.geometry(art):
			for p in path[0]:
				if not started:
					rect=Rect2(p,Vector2.ZERO)
					started=true
				else:rect=rect.expand(p)
	assert(started)
	return rect.grow(10)

static func lasso(host,rect,shift=false,ctrl=false):
	var a=rect.position
	var b=rect.end
	assert(InputProof.mouse(host,a,true,shift,ctrl))
	assert(InputProof.motion(host,Vector2(b.x,a.y)))
	assert(InputProof.motion(host,b))
	assert(InputProof.motion(host,Vector2(a.x,b.y)))
	assert(InputProof.mouse(host,a,false,shift,ctrl))

static func same_roots(host,expected):
	return host.picking.roots.size()==expected.size() and expected.all(func(n):return n in host.picking.roots)

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 55:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var orig=root.get_node("Figure")
	var copy=root.get_node("Figure_Copy")
	var sleeve=orig.get_node("sleeve/Sleeve")
	var other_sleeve=copy.get_node("sleeve/Sleeve")
	var cloth=sleeve.get_node("Cloth")
	var cuff=sleeve.get_node("Cuff")
	var other_cloth=other_sleeve.get_node("Cloth")
	var other_cuff=other_sleeve.get_node("Cuff")
	var panel=cloth.get_node("Panel")
	var fold=cloth.get_node("Fold")
	var other_panel=other_cloth.get_node("Panel")
	# Bent sleeve bounds overlap slightly in the delivered preview. Separate
	# only this QA copy so area gestures have independent test regions.
	copy.position.x+=400
	var w=host.workspace
	var layers=w.layers
	layers.show()
	var sel=EditorInterface.get_selection()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	var version=history.get_version()
	var old_doc=panel.document
	var old_curve=panel.document.shapes[0].curve
	var old_ids=panel.document.shapes[0].point_ids.duplicate()
	var old_transform=panel.transform
	var old_skin=sleeve.skin_data.duplicate(true)
	var old_links=fold.effects.duplicate(true)
	var old_grid=panel.warp.grid.duplicate(true)
	var other_grid=other_panel.warp.grid.duplicate(true)
	var read_only_path="res://tests/proof/Selection08ReadOnly.tscn"
	var book=PackedScene.new()
	assert(book.pack(root)==OK and ResourceSaver.save(book,read_only_path)==OK)
	var serialized=FileAccess.get_sha256(read_only_path)

	# Cold explicit lasso with no native tree row: delayed anchor must not
	# re-enter Pick or select an arbitrary Figure. First blank-start gesture
	# works without touching a native node or hidden/locked Art.
	w.run("select")
	sel.clear()
	host.sync()
	w.run("lasso")
	w.target_choice.select(4)
	w.target_choice.item_selected.emit(4)
	for i in 5:await tree.process_frame
	assert(sel.get_selected_nodes()==[root] and host.rig.root==null and host.picking.roots.is_empty())
	assert(host.picking.mode=="lasso" and w.buttons.lasso.button_pressed and w.selection_actions.visible)
	var a=bounds(host,orig)
	var b=bounds(host,copy)
	assert(not a.intersects(b))
	assert(host.picking.detail(a.position).is_empty() and host.picking.detail(b.position).is_empty())
	lasso(host,a)
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso" and w.buttons.lasso.button_pressed)
	print("PASS O08 cold native-empty lasso starts outside artwork and remains active after the first two-group selection")

	lasso(host,b,true)
	assert(same_roots(host,[cloth,cuff,other_cloth,other_cuff]) and host.picking.mode=="lasso")
	lasso(host,b,false,true)
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso")
	var blank=a.position-Vector2(350,350)
	assert(host.picking.detail(blank).is_empty())
	InputProof.click(host,blank)
	assert(sel.get_selected_nodes()==[root] and host.picking.roots.is_empty() and host.picking.mode=="lasso")
	lasso(host,a)
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso")
	# Clear native selection again while lasso is already active. The
	# forwarding anchor must come back without manually selecting a tree row.
	sel.clear()
	host.sync()
	for i in 5:await tree.process_frame
	assert(sel.get_selected_nodes()==[root] and host.picking.mode=="lasso")
	lasso(host,a)
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso")
	print("PASS O08 repeat lasso, Shift adds, Ctrl subtracts, blank and explicit native clear return neutral root without changing gesture")

	# Interruption must not accidentally apply a lost-release selection.
	assert(InputProof.mouse(host,b.position,true))
	assert(InputProof.motion(host,b.position+Vector2(50,0)))
	var lost=InputEventMouseMotion.new()
	lost.position=b.end
	lost.button_mask=0
	assert(host._forward_canvas_gui_input(lost) and host.picking.trace.is_empty())
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso")
	assert(InputProof.mouse(host,b.position,true))
	assert(InputProof.motion(host,b.end))
	assert(InputProof.key(host,KEY_ESCAPE) and host.picking.trace.is_empty())
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="lasso")
	print("PASS O08 lost pointer release / Escape cancels only the selection gesture")

	# An explicit area tool from a native-only row moves to the neutral
	# anchor; target type is independent of gesture. Rectangle uses only
	# endpoints and still stays active; no frame transforms.
	w.run("select")
	var bone=orig.get_node("Skeleton2D/Bone_1")
	host.focus(bone)
	assert(not InputProof.mouse(host,a.position,true))
	assert(InputProof.key(host,KEY_R,true))
	assert(host.picking.mode=="marquee" and sel.get_selected_nodes()==[root] and host.picking.roots.is_empty())
	w.target_choice.select(0)
	w.target_choice.item_selected.emit(0)
	assert(host.picking.mode=="marquee" and w.buttons.marquee.button_pressed)
	assert(InputProof.mouse(host,a.position,true))
	assert(InputProof.mouse(host,a.end,false))
	assert(host.picking.roots.size()==8 and host.picking.roots.all(func(n):return n is Art and orig.is_ancestor_of(n)) and host.picking.mode=="marquee")
	w.target_choice.select(4)
	w.target_choice.item_selected.emit(4)
	assert(host.picking.mode=="marquee")
	assert(InputProof.mouse(host,a.position,true))
	assert(InputProof.mouse(host,a.end,false))
	assert(same_roots(host,[cloth,cuff]) and host.picking.mode=="marquee")
	print("PASS O08 native selection remains native, explicit rectangle has its own persistent tool and independent target, endpoints select actual Art/groups")

	# Existing context routes without duplicating effects or geometry.
	assert(not w.selection_actions.disabled)
	w.selection_actions.pressed.emit()
	assert(layers.context.visible and same_roots(host,[cloth,cuff]))
	var mesh_id=1000+layers.commands.find("weights")
	var mesh_row=layers.context_groups.ArtistRig.get_item_index(mesh_id)
	var warp_id=1000+layers.commands.find("warp")
	assert(mesh_row>=0 and not layers.context_groups.ArtistRig.is_item_disabled(mesh_row))
	assert(layers.context.get_item_index(warp_id)>=0 and not layers.context.is_item_disabled(layers.context.get_item_index(warp_id)))
	layers.context.hide()
	assert(InputProof.mouse(host,blank,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
	assert(layers.context.visible and same_roots(host,[cloth,cuff]))
	layers.context.hide()
	assert(history.get_version()==version and panel.document==old_doc and panel.document.shapes[0].curve==old_curve and panel.document.shapes[0].point_ids==old_ids and panel.transform==old_transform)
	assert(sleeve.skin_data==old_skin and fold.effects==old_links and panel.warp.grid==old_grid)
	assert(book.pack(root)==OK and ResourceSaver.save(book,read_only_path)==OK)
	assert(FileAccess.get_sha256(read_only_path)==serialized)
	print("PASS O08 selection Actions and blank RMB expose existing legal Warp / mesh commands with selection and Undo untouched; identical saved scene hash")

	layers.context.id_pressed.emit(warp_id)
	for i in 3:await tree.process_frame
	var wt=host.warp_tool
	assert(wt.active and wt.valid() and wt.warp==panel.warp and wt.members.size()==8 and wt.members.all(func(n):return orig.is_ancestor_of(n)))
	assert(same_roots(host,[cloth,cuff]))
	var points=wt.points()
	var center=int(points.size()/2)
	assert(InputProof.mouse(host,points[center],true))
	assert(InputProof.motion(host,points[center]+Vector2(3,2)))
	assert(InputProof.mouse(host,points[center]+Vector2(3,2),false))
	assert(panel.warp.grid!=old_grid and other_panel.warp.grid==other_grid and history.get_version()!=version)
	var moved=panel.warp.grid.duplicate(true)
	history.undo()
	assert(panel.warp.grid==old_grid and other_panel.warp.grid==other_grid)
	history.redo()
	assert(panel.warp.grid==moved and other_panel.warp.grid==other_grid)
	history.undo()
	assert(panel.warp.grid==old_grid and panel.document==old_doc and sleeve.skin_data==old_skin and fold.effects==old_links)
	print("PASS O08 context routes existing shared Warp, handle changes one original sleeve only, Undo/Redo preserve other sleeve, source and mesh")
	tree.quit(0)
