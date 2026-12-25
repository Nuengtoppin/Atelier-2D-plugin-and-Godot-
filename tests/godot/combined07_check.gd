@tool
extends RefCounted

const InputProof=preload("tie_input_check.gd")
const Choice=preload("overlap_check.gd")

static func compare(c,mode):
	c.preview.select(mode)
	c.preview.item_selected.emit(mode)
	c.refresh()

static func check(host):
	var tree=host.get_tree()
	for i in 300:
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
	var cap=unit.get_node("Tie/Knot/Cap")
	var p=InputProof.at(stripe,Vector2(218,220))
	var h=host.get_undo_redo()
	var undo=h.get_history_undo_redo(h.get_object_history_id(root))
	var version=undo.get_version()
	var old_stripe=stripe.document
	var old_silk=silk.document
	InputProof.click(host,p)
	assert(host.chosen==stripe)
	var c=host.effect_context
	c.show()
	compare(c,3)
	assert(c.art==stripe and c.preview.selected==3 and c.preview_geometry().source.size()>2)
	var menu=Choice.open_menu(host,p)
	var lower=Choice.find_row(host,silk)
	assert(lower>0)
	assert(l.context_groups.size()==4 and l.context_groups.ArtistCreate.item_count>0)
	assert(l.context.get_item_index(1000+l.commands.find("nodes"))>=0)
	menu.id_focused.emit(lower)
	assert(host.picking.overlap_hover==lower and c.art==stripe)
	menu.id_pressed.emit(lower)
	l.context.hide()
	for i in 5:await tree.process_frame
	c.refresh()
	assert(host.chosen==silk and c.art==silk and c.preview.selected==3)
	assert(c.preview_geometry().source.size()>2 and not c.preview_geometry().result.is_empty())
	assert(c.preview_geometry().result==host.picking.visible_geometry(silk).filter(func(it):return it[3]==0))
	assert(stripe.document==old_stripe and silk.document==old_silk and undo.get_version()==version)
	print("PASS I07: grouped menu + overlap selection changes diagnostic contour context without edits")

	w.run("nodes")
	w.refresh()
	var quick=w.draw_quick
	assert(host.nodes.toggle.button_pressed and host.nodes.art==silk and quick.row.visible)
	var point=host.nodes.matrix()*silk.document.shapes[0].curve.get_point_position(0)
	assert(InputProof.mouse(host,point,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
	assert(host.nodes.node_menu.get_item_index(30)>=0 and host.nodes.node_menu.get_item_index(35)>=0)
	host.nodes.node_menu.hide()
	quick.details.pressed.emit()
	w.refresh()
	assert(host.nodes.toggle.button_pressed and host.nodes.art==silk)
	quick.details.pressed.emit()
	w.refresh()
	assert(host.nodes.toggle.button_pressed and quick.row.visible)
	w.run("pick")
	InputProof.click(host,InputProof.at(stripe,Vector2(470,330)))
	var pos=InputProof.at(cap,Vector2(230,70))
	InputProof.click(host,pos)
	assert(host.chosen==cap)
	for i in 4:await tree.process_frame
	c.refresh()
	assert(c.art==cap and c.dock.is_visible_in_tree() and c.preview.selected==3)
	assert(undo.get_version()==version and stripe.document==old_stripe and silk.document==old_silk)
	print("PASS I07: compact Nodes and point RMB remain separate; empty click recovers and comparison follows next Art")
	EditorInterface.open_scene_from_path("res://examples/Sleeve/SleeveStudio07.tscn")
	for i in 50:await tree.process_frame
	var studio=EditorInterface.get_edited_scene_root()
	assert(studio.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var original=studio.get_node("Figure")
	var copy=studio.get_node("Figure_Copy")
	var motif=copy.get_node("sleeve/Sleeve/Cloth/Motif")
	var sel=EditorInterface.get_selection()
	sel.clear()
	host.sync()
	assert(host.rig.root==null and host.sole_figure(studio)==null)
	await host.bootstrap_scene_selection(studio)
	assert(sel.get_selected_nodes()==[studio] and host.rig.root==null and host.picking.roots.is_empty() and host.picking.mode=="pick")
	InputProof.click(host,InputProof.at(studio,Vector2(-1000,-1000)))
	assert(sel.get_selected_nodes()==[studio] and host.rig.root==null)
	var point_on_copy=Vector2.INF
	for path in host.picking.geometry(motif):
		if not path[1]:continue
		var tri=Geometry2D.triangulate_polygon(path[0])
		for j in range(0,tri.size(),3):
			var candidate=(path[0][tri[j]]+path[0][tri[j+1]]+path[0][tri[j+2]])/3.0
			var hit=host.picking.detail(candidate)
			if not hit.is_empty() and hit[0]==motif:
				point_on_copy=candidate
				break
		if point_on_copy!=Vector2.INF:break
	assert(point_on_copy!=Vector2.INF)
	InputProof.click(host,point_on_copy)
	assert(host.chosen==motif and host.rig.root==copy)
	await host.bootstrap_scene_selection(studio)
	assert(host.chosen==motif and host.rig.root==copy and original!=copy)
	print("PASS I07: multiple Figures cold anchor leaves rig neutral, blank preserves it, actual motif picks copy and bootstrap honors restored selection")
	tree.quit(0)
