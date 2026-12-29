@tool
extends RefCounted

const C=preload("res://addons/atelier/editor/contour.gd")
const Topology=preload("res://addons/atelier/editor/topology.gd")
const InputCheck=preload("edit09_check.gd")

static func path(doc:Dictionary,points:Array,closed:bool,fill:Color)->Dictionary:
	var s=C.fresh(doc)
	for p in points:s.curve.add_point(p)
	s.stroke=Color.BLACK
	s.width=2
	s.fill=fill if closed else Color.TRANSPARENT
	if closed:C.connect_ends(s)
	s.ensure_ids()
	return C.replace(doc,s)

static func frames(tree,n=10):
	for i in n:await tree.process_frame

static func layer(h,figure,title,doc):
	var art=h.item(title,null,true)
	art.document=doc
	h.insert_layer(figure,art,title)
	h.focus(art)
	return art

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,20)
	var w=h.edit_screen
	var p=h.pen
	h.workspace.run("group")
	var fig=h.chosen
	h.workspace.run("pick")
	var doc=path({},[Vector2(40,40),Vector2(100,40),Vector2(100,100),Vector2(40,100)],true,Color.RED)
	doc=path(doc,[Vector2(140,40),Vector2(200,40),Vector2(200,100),Vector2(140,100)],true,Color.BLUE)
	var art=layer(h,fig,"TwoPaths",doc)
	await frames(tree)
	var a=art.document.shapes[0]
	var b=art.document.shapes[1]
	var a_id=a.svg_id
	var b_id=b.svg_id
	assert(h.picking.select_path_targets([{"art":art,"id":a_id}]))
	p.style_sync()
	assert(p.style_target()==a and not p.fill.disabled)
	p.fill.color=Color.GREEN
	p.fill.color_changed.emit(Color.GREEN)
	await frames(tree)
	assert(art.document.shapes[0].svg_id==a_id and art.document.shapes[0].fill==Color.GREEN)
	assert(art.document.shapes[1]==b and b.fill==Color.BLUE)
	a=art.document.shapes[0]
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	assert(h.picking.select_path_targets([{"art":art,"id":a_id},{"art":art,"id":b_id}]))
	p.style_sync()
	assert(p.style_target()==null and p.stroke.disabled)
	var before=art.document
	var version=history.get_version()
	var draft=C.copy_shape(a)
	draft.stroke=Color.WHITE
	assert(p._save_style(a,draft)!="")
	assert(is_same(art.document,before) and history.get_version()==version)
	assert(h.picking.select_path_targets([{"art":art,"id":a_id}]))
	var hidden=C.copy_shape(a)
	hidden.ink_visible=false
	assert(Topology.new().commit(h,art,hidden,"Hide path")=="")
	await frames(tree)
	assert(p.style_target()==null and h.picking.path_intent())
	history.undo()
	await frames(tree)
	assert(p.style_target()!=null and p.style_target().svg_id==a_id)
	print("PASS A1 stable path paint, hidden target refusal, multi-path protection and Undo")

	doc=path({},[Vector2(260,40),Vector2(360,40),Vector2(360,140),Vector2(260,140)],true,Color.GOLD)
	doc=path(doc,[Vector2(285,65),Vector2(335,65),Vector2(335,115),Vector2(285,115)],true,Color.TRANSPARENT)
	doc.shapes[0].compound_owner=doc.shapes[0].svg_id
	doc.shapes[0].even_odd=true
	doc.shapes[1].compound_owner=doc.shapes[0].svg_id
	var compound=layer(h,fig,"Compound",doc)
	w.choose("nodes")
	await frames(tree)
	var outer=compound.document.shapes[0]
	var hole=compound.document.shapes[1]
	assert(h.picking.select_path_targets([{"art":compound,"id":hole.svg_id}]))
	await frames(tree)
	assert(p.style_target()==outer)
	var context=h.context_inspector.context(compound)
	assert(context.shape==hole and context.reason=="" and context.style_reason!="")
	before=compound.document
	assert(h.context_inspector.commit(compound,context,[Color.WHITE,Color.WHITE,7.0],"style")!="")
	assert(is_same(compound.document,before))
	print("PASS A1 compound hole retains geometry while its paint belongs to the outer path")

	w.choose("pick")
	var points=[Vector2(40,180),Vector2(160,180),Vector2(160,280),Vector2(40,280)]
	doc={}
	for i in 4:doc=path(doc,[points[i],points[(i+1)%4]],false,Color.TRANSPARENT)
	var region=layer(h,fig,"FourEdges",doc)
	region.position=Vector2(13,17)
	await frames(tree)
	h.picking.select_nodes([region])
	w.color_tools.toggle(w,"bucket")
	p.fill.color=Color.CORNFLOWER_BLUE
	p.fill.color_changed.emit(p.fill.color)
	var click=h.picking.art_canvas(region)*Vector2(100,230)
	before=region.document
	version=history.get_version()
	assert(w.color_tools.active=="bucket")
	var message=w.color_tools.paint_at(w,click)
	assert(region.document.shapes.size()==5,str(message))
	var fill=region.document.shapes[0]
	assert(fill.closed and fill.fill==Color.CORNFLOWER_BLUE and fill.stroke.a==0 and fill.width==0)
	assert(fill.svg_id not in before.shapes.map(func(s):return s.svg_id))
	for i in 4:assert(region.document.shapes[i+1]==before.shapes[i])
	assert(history.get_version()==version+1)
	# MAN-20: changing the Bucket's brush after a committed region must neither
	# recolor that fill nor erase or mutate any source stroke. Only the next
	# explicit Bucket click may repaint.
	var painted_doc=region.document
	w.refresh()
	assert(w.color_tools.active=="bucket")
	# A signal alone misses the canvas focus change on the first toolbar click.
	var ui=preload("edit20_palette_check.gd")
	assert(w.canvas.has_focus())
	await ui.click_button(tree,p.fill,w.toolbar_view.scroll)
	assert(p.fill.get_popup().visible and w.color_tools.active=="bucket")
	p.fill.color=Color.ORANGE_RED
	p.fill.color_changed.emit(p.fill.color)
	p.fill.get_popup().hide()
	await frames(tree)
	assert(w.color_tools.active=="bucket" and p.fill.color==Color.ORANGE_RED)
	w.refresh()
	assert(is_same(region.document,painted_doc) and region.document.shapes[0].fill==Color.CORNFLOWER_BLUE)
	for i in 4:assert(region.document.shapes[i+1]==before.shapes[i] and before.shapes[i].stroke==Color.BLACK and before.shapes[i].width==2)
	assert(history.get_version()==version+1)
	print("PASS MAN-20 changing Bucket brush leaves prior region and open boundary strokes untouched")
	history.undo()
	await frames(tree)
	assert(is_same(region.document,before) and history.get_version()==version)
	history.redo()
	await frames(tree)
	assert(region.document.shapes[0].svg_id==fill.svg_id)
	history.undo()
	await frames(tree)
	assert(h.picking.select_path_targets([{"art":region,"id":before.shapes[0].svg_id}]))
	version=history.get_version()
	message=w.color_tools.paint_at(w,click)
	assert(is_same(region.document,before) and history.get_version()==version,str(message))
	print("PASS A1 region fill from independent edges is one Undo, behind its strokes, and refuses partial selection")

	h.picking.select_nodes([region])
	w.choose("rectangle")
	await frames(tree)
	var layers=h.workspace.layers
	assert(layers.primitive_mode=="rectangle" and not layers.primitive_append and p.primitive_destination.is_visible_in_tree())
	p.primitive_destination.select(1)
	p.primitive_destination.item_selected.emit(1)
	assert(layers.primitive_append and layers.primitive_target==region)
	before=region.document
	var children=fig.get_child_count()
	version=history.get_version()
	var a_pos=w.canvas.drawable_rect().get_center()-Vector2(50,30)
	var b_pos=a_pos+Vector2(80,60)
	InputCheck.mouse(w.canvas,a_pos,MOUSE_BUTTON_LEFT,true)
	InputCheck.motion(w.canvas,b_pos,MOUSE_BUTTON_MASK_LEFT)
	InputCheck.mouse(w.canvas,b_pos,MOUSE_BUTTON_LEFT,false)
	await frames(tree)
	assert(fig.get_child_count()==children and region.document.shapes.size()==before.shapes.size()+1)
	var added=region.document.shapes[-1]
	assert(added.closed and added.svg_id not in before.shapes.map(func(s):return s.svg_id))
	for i in before.shapes.size():assert(region.document.shapes[i]==before.shapes[i])
	assert(history.get_version()!=version)
	history.undo()
	await frames(tree)
	assert(is_same(region.document,before) and history.get_version()==version)
	history.redo()
	await frames(tree)
	assert(region.document.shapes[-1].svg_id==added.svg_id and region.document.shapes[-1].point_ids==added.point_ids)
	print("PASS A1 explicit primitive append retains the selected layer, fresh contour and exact Undo IDs")
	tree.quit()
