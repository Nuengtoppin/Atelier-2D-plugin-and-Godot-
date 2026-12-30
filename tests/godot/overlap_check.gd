@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const InputProof=preload("tie_input_check.gd")
const Contour=preload("res://addons/atelier/editor/contour.gd")

static func open_menu(host,p,alt=false):
	assert(InputProof.mouse(host,p,true,false,false,alt,false,MOUSE_BUTTON_RIGHT))
	var l=host.workspace.layers
	assert(l.context.visible)
	var row=-1
	for i in l.context.item_count:
		if l.context.get_item_text(i).begins_with(LocaleText.pair("Под курсором ·", "Under cursor ·")):row=i
	assert(row>=0 and host.picking.overlap_menu.item_count==host.picking.overlap_rows.size())
	return host.picking.overlap_menu

static func find_row(host,node,shape=-1):
	for i in host.picking.overlap_rows.size():
		var row=host.picking.overlap_rows[i]
		if row.node==node and (shape<0 or row.hit[1]==shape):return i
	return -1

static func mode(host,kind):
	var w=host.workspace
	w.target_choice.select(kind)
	w.target_choice.item_selected.emit(kind)
	assert(host.picking.target_kind==kind and host.picking.mode=="pick")

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 55:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	var wanted=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":wanted=i
	assert(wanted>=0)
	lib.list.select(wanted)
	lib.insert.pressed.emit()
	var unit=host.chosen
	var stripe=unit.get_node("Tie/Blade/Stripe")
	var silk=unit.get_node("Tie/Blade/Silk")
	var light=unit.get_node("Tie/Blade/Light")
	var cap=unit.get_node("Tie/Knot/Cap")
	var blade=stripe.get_parent()
	var knot=cap.get_parent()
	var pos=Vector2(218,220)
	var p=InputProof.at(stripe,pos)
	var rows=host.picking.overlap_candidates(p)
	assert(rows[0].node==stripe and rows.any(func(row):return row.node==silk))
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	var version=history.get_version()
	var old_transform=stripe.transform
	var old_curve=stripe.document.shapes[0].curve
	var old_ids=stripe.document.shapes[0].point_ids.duplicate()
	var book=PackedScene.new()
	var read_only_path="res://tests/proof/OverlapSelectionReadOnly.tscn"
	assert(book.pack(root)==OK and ResourceSaver.save(book,read_only_path)==OK)
	var serialized=FileAccess.get_sha256(read_only_path)
	InputProof.click(host,p)
	assert(host.chosen==stripe)
	host.effect_context.show()
	var menu=open_menu(host,p)
	assert(menu.get_item_text(0).begins_with("Stripe") and menu.get_item_tooltip(0).contains("Blade"))
	var lower=find_row(host,silk)
	assert(lower>0 and menu.get_item_text(lower).begins_with("Silk"))
	menu.id_focused.emit(lower)
	assert(host.picking.overlap_hover==lower and host.chosen==stripe)
	menu.id_pressed.emit(lower)
	l.context.hide()
	assert(host.chosen==silk and host.picking.overlap_hover==-1 and w.layers.pose_lock_reason().is_empty())
	assert(host.effect_context.dock.is_visible_in_tree() and history.get_version()==version)
	assert(stripe.transform==old_transform and stripe.document.shapes[0].curve==old_curve and stripe.document.shapes[0].point_ids==old_ids)
	assert(book.pack(root)==OK and ResourceSaver.save(book,read_only_path)==OK)
	assert(serialized==FileAccess.get_sha256(read_only_path))
	print("PASS O07 overlap: ordinary pick remains topmost, actual RMB submenu Lower Art selects Silk, hover is read-only, effects dock and Undo untouched, saved scene hash identical")

	# Popup can be repeatedly rebuilt; a stale, hidden target cannot be selected.
	InputProof.click(host,p)
	menu=open_menu(host,p)
	lower=find_row(host,silk)
	assert(lower>0)
	silk.visible=false
	menu.id_pressed.emit(lower)
	l.context.hide()
	assert(host.chosen==stripe and not host.picking.overlap_candidates(p).any(func(row):return row.node==silk))
	silk.visible=true
	silk.set_meta("_edit_lock_",true)
	assert(not host.picking.overlap_candidates(p).any(func(row):return row.node==silk))
	silk.remove_meta("_edit_lock_")
	assert(host.picking.overlap_candidates(p).any(func(row):return row.node==silk))
	print("PASS O07 overlap: hidden/locked artwork excluded, stale submenu refuses hidden candidate, reopening yields valid current list")

	# Folder target: Stripe / Light / Silk collapse to Blade. Move the Knot
	# fixture only in QA to overlap the stripe and get two distinct groups.
	var folders=host.picking.overlap_candidates(p,4)
	assert(folders.size()==1 and folders[0].node==blade)
	var knot_pos=knot.position
	knot.position+=pos-Vector2(208,70)
	folders=host.picking.overlap_candidates(p,4)
	assert(folders.size()==2 and folders.any(func(row):return row.node==knot) and folders.any(func(row):return row.node==blade))
	mode(host,4)
	menu=open_menu(host,p)
	var choice=find_row(host,blade)
	assert(choice>=0 and menu.item_count==2)
	menu.id_pressed.emit(choice)
	l.context.hide()
	assert(host.chosen==blade)
	mode(host,0)
	menu=open_menu(host,p,true)
	assert(menu.item_count==2)
	choice=find_row(host,knot)
	assert(choice>=0)
	menu.id_pressed.emit(choice)
	l.context.hide()
	assert(host.chosen==knot)
	knot.position=knot_pos
	mode(host,4)
	assert(InputProof.mouse(host,p,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
	assert(l.context.visible and host.picking.overlap_rows.size()==1)
	for i in l.context.item_count:assert(not l.context.get_item_text(i).begins_with(LocaleText.pair("Под курсором ·", "Under cursor ·")))
	l.context.hide()
	mode(host,0)
	print("PASS O07 overlap: folder and Alt folder use same rendered hits, deduplicate siblings; selecting either group does not reparent; no unnecessary one-candidate menu")

	# Two coincident paths in one Art must remain independently selectable.
	var original=stripe.document
	var shape=Contour.copy_shape(original.shapes[0])
	shape.svg_id="overlap-second"
	shape.stroke=Color("702d29")
	shape.width=8.0
	host.change(stripe,"document",original,Contour.replace(original,shape),"QA coincident paths")
	for i in 3:await tree.process_frame
	mode(host,1)
	assert(host.picking.roots==[blade] and host.picking.frame_allowed())
	menu=open_menu(host,p)
	assert(host.picking.roots==[blade])
	var indices=[]
	for row in host.picking.overlap_rows:
		if row.node==stripe:indices.append(row.hit[1])
	assert(indices==[1,0])
	choice=find_row(host,stripe,0)
	assert(choice>0)
	menu.id_pressed.emit(choice)
	l.context.hide()
	assert(host.chosen==stripe and host.nodes.active==0)
	mode(host,2)
	menu=open_menu(host,p)
	choice=find_row(host,stripe,1)
	assert(choice>=0 and host.picking.overlap_rows.all(func(row):return row.hit[2]))
	menu.id_pressed.emit(choice)
	l.context.hide()
	assert(host.nodes.active==1)
	var vertex=InputProof.at(stripe,shape.matrix*shape.curve.get_point_position(0))
	var stroke=host.picking.overlap_candidates(vertex,3)
	assert(not stroke.is_empty() and stroke.all(func(row):return not row.hit[2]) and stroke.any(func(row):return row.node==stripe and row.hit[1]==1))
	mode(host,0)
	host.change(stripe,"document",stripe.document,original,"QA restore paths")
	print("PASS O07 overlap: Curve/Fill select separate overlapping shape indices inside one Art; Stroke list excludes fills")

	# AutoPatch: a legally masked complete fill is not a candidate.
	var patch=InputProof.choose_patch(host,stripe,silk)
	patch.band.button_pressed=true
	assert(stripe.patch_rule.band and stripe.patch_rule.enabled)
	w.run("pick")
	assert(not host.picking.overlap_candidates(p,2).any(func(row):return row.node==stripe))
	history.undo()
	assert(host.picking.overlap_candidates(p,2).any(func(row):return row.node==stripe))
	print("PASS O07 overlap: AutoPatch band removes the hit from chooser, Undo restores it")

	# Native selection and Bezier-node RMB are deliberately separate.
	w.run("select")
	assert(not InputProof.mouse(host,p,true,false,false,false,false,MOUSE_BUTTON_RIGHT) and not l.context.visible)
	mode(host,1)
	InputProof.click(host,p)
	assert(host.nodes.active==0)
	w.run("nodes")
	var ns=host.nodes.art.document.shapes[host.nodes.active]
	var node_pos=host.nodes.matrix()*ns.curve.get_point_position(0)
	assert(InputProof.mouse(host,node_pos,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
	assert(host.nodes.node_menu.visible and not l.context.visible)
	host.nodes.node_menu.hide()
	w.run("pick")
	InputProof.click(host,InputProof.at(stripe,Vector2(1200,900)))
	InputProof.click(host,p)
	assert(host.chosen==stripe)
	print("PASS O07 overlap: native Godot RMB and separate Bezier-node menu stay untouched, blank→next pick works")
	tree.quit()
