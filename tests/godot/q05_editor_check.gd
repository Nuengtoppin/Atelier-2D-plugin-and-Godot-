@tool
extends RefCounted

const I=preload("edit09_check.gd")
const Links=preload("edit13_links_check.gd")
const UI=preload("effect_context_check.gd")
const H=preload("native_history_check_helper.gd")
const L=preload("res://addons/atelier/editor/localization.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const P=preload("q05_probe.gd")

static func frames(tree,count=4):
	for i in count:await tree.process_frame

static func screen(c):
	return c.get_global_transform_with_canvas()*c.camera()

static func shot(tree,name):
	if DisplayServer.get_name()=="headless":return null
	var image=tree.root.get_texture().get_image()
	assert(image and not image.is_empty())
	assert(image.save_png("res://tests/proof/q05-"+name+".png")==OK)
	return image

static func make(h,fig,title,points,ink,width,fill=""):
	var w=h.edit_screen
	var c=w.canvas
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var a=h.chosen
	a.name=title
	var xf=h.canvas_for(a)
	for p in points:I.click(c,xf*p)
	if fill!="":I.click(c,xf*points[0])
	else:w.pen_finish.pressed.emit()
	var doc=a.document.duplicate()
	assert(doc.shapes.size()==1,title)
	var s=doc.shapes[0].duplicate()
	assert(s.closed==(fill!="") and s.curve.point_count>=points.size(),title)
	s.stroke=Color(ink)
	s.fill=Color(fill) if fill!="" else Color.TRANSPARENT
	s.width=width
	s.contour_name=title
	s.line_style={"join":"round"}
	if not s.closed:s.line_style.end={"cap":"taper","length":85.0,"curve":"smooth"}
	doc.shapes=[s]
	h.change(a,"document",a.document,doc,"Q05 · "+title)
	return a

static func focus(h,a,tool):
	var w=h.edit_screen
	w.choose("pick")
	h.focus(a)
	w.modes[tool].pressed.emit()
	assert(w.mode==tool,str([w.mode,tool]))

static func bind(h,a,stem,mode,dest):
	focus(h,a,"nodes")
	var n=h.nodes
	Links.point_menu(h,0,mode)
	assert(not n.links.pending.is_empty(),n.info.text)
	var p=h.canvas_for(stem)*dest
	assert(n.links.target_at(p).get("node")==stem,str([a.name,n.info.text,n.links.target_at(p)]))
	Links.drag(h.edit_screen.canvas,n.matrix()*a.document.shapes[0].curve.get_point_position(0),p)
	assert(a.slide_guide==stem,str([a.name,n.info.text]))

static func edge(h,a,stem):
	focus(h,a,"joins")
	var j=h.joins
	var c=h.edit_screen.canvas
	assert(j.art==a and not j.edge_pick.disabled and j.edge_pick.is_visible_in_tree())
	j.edge_pick.button_pressed=true
	for p in [Vector2(409,303),Vector2(460,302)]:
		I.motion(c,c.camera()*p,0)
		assert(not j.hover.is_empty())
		I.click(c,c.camera()*p)
	assert(j.preview_ready() and j.pair(1)[0]==stem and j.flip.button_pressed,j.status.text)

static func guide(h,a,stem,mode):
	focus(h,a,"fx")
	h.workspace.desk.change_part(1)
	var f=h.influences
	Links.pick_pair(f.guide,stem)
	UI.choose(f.mode,mode)
	f.index=0
	f.lo.value=0.0
	f.hi.value=100.0
	UI.press(f.panel,L.t("Назначить шов"))
	assert(a.slide_guide==stem and a.effects.slide.mode==mode,f.hint.text)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,45)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,14)
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	await frames(tree)
	c.zoom=1.0
	c.offset=Vector2(56,58)
	w.update_view_label()
	var stem=make(h,fig,"Trunk",[Vector2(460,128),Vector2(500,70),Vector2(580,70),Vector2(620,128),Vector2(620,425),Vector2(460,425),Vector2(460,352),Vector2(460,265),Vector2(460,195)],"283d58",10,"d1e5eb")
	var fixed=make(h,fig,"Fixed",[Vector2(424,180),Vector2(303,123),Vector2(198,88),Vector2(92,109)],"a82f42",15)
	var ribbon=make(h,fig,"Ribbon",[Vector2(144,188),Vector2(276,199),Vector2(409,273),Vector2(409,347),Vector2(268,276),Vector2(169,292),Vector2(93,226)],"00675b",9,"9edfc1")
	var travel=make(h,fig,"Travel",[Vector2(676,174),Vector2(742,122),Vector2(844,118),Vector2(950,175)],"c12b82",14)
	var zone=make(h,fig,"Zone",[Vector2(550,373),Vector2(702,398),Vector2(793,382),Vector2(923,320)],"c7560c",13)
	var nearest=make(h,fig,"Nearest",[Vector2(417,402),Vector2(304,361),Vector2(208,396),Vector2(117,374)],"6863ac",12)
	var triangle=make(h,fig,"Triangle",[Vector2(629,301),Vector2(771,288),Vector2(862,251),Vector2(965,290)],"087ab0",13)
	var bud=make(h,fig,"Bud",[Vector2(510,20),Vector2(535,3),Vector2(560,20),Vector2(535,45)],"267944",9,"c8dd71")
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	shot(tree,"01-before")
	bind(h,fixed,stem,30,Vector2(460,195))
	assert(fixed.effects.slide.mode==FX.POINT)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(P.check(fixed,stem,shot(tree,"02-point"),screen(c),"fixed"))
	print("PASS Q05 point-to-point assignment from node menu, real authored endpoint")
	var j=h.joins
	edge(h,ribbon,stem)
	await frames(tree)
	assert(ribbon.seam_warning=="" and ribbon.seam_rules.is_empty())
	assert(P.check(ribbon,stem,null,screen(c),"preview"))
	shot(tree,"03-preview")
	j.flip.button_pressed=false
	w.done_button.pressed.emit()
	assert(w.mode=="joins" and j.preview and ribbon.seam_rules.is_empty(),j.status.text)
	await frames(tree)
	shot(tree,"04-crossed")
	w.cancel_button.pressed.emit()
	assert(w.mode=="pick" and not j.preview and ribbon.seam_rules.is_empty() and not stem.has_meta(j.Art.JOIN_ID))
	edge(h,ribbon,stem)
	j.flip.button_pressed=false
	j.flip.button_pressed=true
	await frames(tree)
	w.done_button.pressed.emit()
	assert(w.mode=="pick" and ribbon.seam_rules.size()==1 and ribbon.seam_rules[0].reverse,j.status.text)
	assert(H.native(w) and not ribbon.seam_rules and not stem.has_meta(j.Art.JOIN_ID))
	assert(H.native(w,true) and ribbon.seam_guides[0]==stem)
	h.focus(fig)
	await frames(tree)
	assert(P.check(ribbon,stem,shot(tree,"05-segment"),screen(c),"segment"))
	print("PASS Q05 two canvas edges, Reverse, invalid direction refused, Cancel, Done, Undo and Redo")
	bind(h,travel,stem,31,Vector2(620,167))
	Links.point_menu(h,0,36)
	await frames(tree)
	var f=h.influences
	assert(f.editing() and f.art==travel and f.travel.editable)
	var start=f.anchor_pixels()[0]
	I.mouse(c,start,1,true)
	var dest=start
	for y in [160,211,242]:
		dest=h.canvas_for(stem)*Vector2(620,y)
		I.motion(c,dest,1)
		await frames(tree)
		var proof=f.travel_probe
		assert(f.dragging and proof.held and proof.gap<P.EPS and absf(proof.value-travel.slide_position)<P.EPS,str(proof))
		assert(P.path(travel)[0].distance_to(Vector2(620,y))<P.EPS)
		assert(P.check(travel,stem,shot(tree,"06-held-%d"%y),screen(c),"held %.4f%%"%travel.slide_position))
	I.mouse(c,dest,1,false)
	assert(not f.dragging)
	w.done_button.pressed.emit()
	assert(w.mode=="pick")
	print("PASS Q05 three held Travel frames with percentage, contact and final stroke")
	bind(h,zone,stem,32,Vector2(564,365))
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(P.check(zone,stem,shot(tree,"07-zone-free"),screen(c),"zone free"))
	assert(not FX.solve(zone,zone.document.shapes[0]).contact)
	focus(h,zone,"nodes")
	var pos=h.nodes.matrix()*zone.document.shapes[0].curve.get_point_position(0)
	var outside=c.camera()*Vector2(687,366)
	I.mouse(c,pos,1,true)
	I.motion(c,outside,1)
	await frames(tree)
	assert(P.path(zone)[0].distance_to(Vector2(620,366))<P.EPS,str(P.path(zone)[0]))
	shot(tree,"08-zone-held")
	I.mouse(c,outside,1,false)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(FX.solve(zone,zone.document.shapes[0]).contact)
	assert(P.check(zone,stem,shot(tree,"09-zone-contact"),screen(c),"zone contact"))
	print("PASS Q05 zone interior stays free, outside projects onto boundary during drag and after release")
	guide(h,nearest,stem,0)
	guide(h,bud,stem,2)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	var image=shot(tree,"10-nearest-convex")
	for a in [nearest,bud]:assert(P.check(a,stem,image,screen(c),"additional"))
	focus(h,stem,"weights")
	var wt=h.weights
	wt.density.value=10
	wt.build(false)
	assert(stem.field and not stem.field.rings.is_empty(),wt.hint.text)
	bind(h,triangle,stem,35,Vector2(554,298))
	await frames(tree)
	print("PASS Q05 nearest segment, whole convex body and barycentric attachment on the trunk")
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	image=shot(tree,"11-willow")
	for title in P.ROLES:
		var a=fig.get_node(title)
		assert(P.check(a,stem,image,screen(c),"saved"))
	EditorInterface.save_scene_as(P.FILE,false)
	assert(FileAccess.file_exists(P.FILE))
	var packed=ResourceLoader.load(P.FILE,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	var reopened=packed.instantiate()
	tree.root.add_child(reopened)
	var after=reopened.get_node(root.get_path_to(fig))
	for title in P.ROLES:
		var a=fig.get_node(title)
		var b=after.get_node(title)
		var s=a.document.shapes[0]
		var t=b.document.shapes[0]
		assert(s.point_ids==t.point_ids and s.line_style==t.line_style)
		var old=a.contour(s)
		var loaded=b.contour(t)
		assert(old.size()==loaded.size())
		for i in old.size():assert(old[i].distance_to(loaded[i])<P.EPS)
	reopened.free()
	print("PASS Q05 seven assignments in a single scene, native save and fresh PackedScene parity")
	tree.quit(0)
