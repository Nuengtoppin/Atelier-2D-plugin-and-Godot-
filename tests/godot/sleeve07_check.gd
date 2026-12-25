@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Art=preload("res://addons/atelier/runtime/art.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const T=preload("tie_workflow_integrated_check.gd")
const Click=preload("workshop_check.gd")
const Links=preload("links_check.gd")
const CASES=[0,20,40]

static func drawing(fig,name):
	for a in fig.find_children("*","Node2D",true,false):
		if a is Art and a.name==name:return a
	assert(false,"drawing missing "+name)
	return null

static func art_list(fig):
	return fig.find_children("*","Node2D",true,false).filter(func(n):return n is Art)

static func snapshot(fig):
	var items={}
	for a in art_list(fig):
		var s=a.document.shapes[0]
		items[s.svg_id]={
			"contour":a.contour(s),"anchors":a.anchors(s),"ids":s.point_ids.duplicate(),
			"matrix":fig.global_transform.affine_inverse()*a.global_transform,
			"fill":s.fill,"stroke":s.stroke,"width":s.width
		}
	return items

static func assert_snap(before,after,tolerance=0.03):
	assert(before.size()==after.size())
	for id in before:
		assert(after.has(id),"missing "+id)
		for field in ["contour","anchors"]:
			assert(before[id][field].size()==after[id][field].size(),id+" "+field+" count")
			var err=0.0
			for i in before[id][field].size():err=maxf(err,before[id][field][i].distance_to(after[id][field][i]))
			assert(err<=tolerance,id+" "+field+" error "+str(err))
		for field in ["ids","fill","stroke","width"]:assert(before[id][field]==after[id][field],id+" "+field)
		assert(before[id].matrix.is_equal_approx(after[id].matrix),id+" relative transform")

static func set_pose(host,fig,bone,angle):
	host.focus(fig)
	T.bone_pose(host,bone,angle)
	assert(is_equal_approx(Param.angle(bone),angle))
	for i in 8:await host.get_tree().process_frame

static func guide_error(fold):
	var s=fold.document.shapes[0]
	var rule=fold.effects.slide
	var plan=FX.solve(fold,s,rule.index)
	assert(not plan.is_empty() and plan.has("end"),"missing solved seam")
	var point=FX.guide_data(fold).point
	return point.distance_to(plan.end)

static func bend_key(host,selected,bone,angle,extra):
	host.picking.select_nodes(selected)
	host.workspace.layers.run("group_keys")
	var g=host.group_keys
	assert(g.members.size()==selected.size(),g.notice)
	T.select_item(g.source,g.bones.find(bone))
	g.begin_button.pressed.emit()
	assert(g.active,g.notice)
	g.pose.value=angle
	assert(g.coordinate==angle)
	for i in selected.size():
		T.shared_draw(host,selected[i],extra[i])
	assert(g.pending())
	g.commit_button.pressed.emit()
	assert(not g.pending())
	var token=g.token
	g.pose.value=0
	g.finish_button.pressed.emit()
	assert(not g.active)
	host.workspace.run("pick")
	return token

static func check(host):
	var tree=host.get_tree()
	OS.low_processor_usage_mode=false
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 20:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	w.layers.show()
	for i in 5:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	T.select_item(lib.source,0)
	lib.search.text="sleeve.svg"
	lib.search.text_changed.emit("sleeve.svg")
	var ai=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/sleeve.svg":ai=i
	assert(ai>=0,"SVG omitted from library")
	lib.list.select(ai)
	lib.insert.pressed.emit()
	for i in 4:await tree.process_frame
	var orig=root.get_node("Figure")
	var unit=orig.get_node("sleeve")
	var sleeve=unit.get_node("Sleeve")
	var panel=drawing(orig,"Panel")
	var motif=drawing(orig,"Motif")
	var fold=drawing(orig,"Fold")
	var cuff=drawing(orig,"Band")
	assert(art_list(orig).size()==8 and unit.svg_source.items.size()==8)
	assert(motif.document.shapes[0].svg_id=="Motif")
	print("PASS S01 artist imports a neutral eight-layer sleeve SVG from library")

	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(orig)
	w.run("chain")
	var r=host.rig
	T.drag(host,r.canvas()*Vector2(120,34),r.canvas()*Vector2(120,177))
	Click.click(host,r.canvas()*Vector2(120,318))
	assert(T.key(host,KEY_ENTER) and r.bones().size()==2)
	var elbow=r.bones()[1]
	var token=bend_key(host,[panel,motif],elbow,40,[Vector2(-6,4),Vector2(5,-3)])
	assert(panel.parameters[token].tracks["Panel"].has(40) and motif.parameters[token].tracks["Motif"].has(40))
	var old_key=motif.parameters.duplicate(true)
	var old_panel_key=panel.parameters.duplicate(true)
	host.focus(sleeve)
	w.run("weights")
	var m=host.weights
	m.density.value=16
	T.press(m.panel,LocaleText.t("Автовеса"))
	assert(sleeve.field and sleeve.field.maps.size()==2 and sleeve.field.triangles.size()>0)
	assert(panel.skin_owner()==sleeve and cuff.skin_owner()==sleeve and fold.skin_owner()==sleeve)
	var skin=sleeve.skin_data.duplicate(true)
	w.run("pick")
	print("PASS S02 two bones, corrective bend key and shared silhouette weights authored through tools")

	host.focus(fold)
	w.run("nodes")
	var n=host.nodes
	Links.point_menu(host,n,0,30)
	assert(n.links.pending.mode==FX.POINT)
	var hit=Links.target(n,panel)
	# Exact target near Fold start on the left elbow.
	var cursor=hit.points[0]
	var distance=INF
	var start=n.matrix()*fold.document.shapes[0].curve.get_point_position(0)
	for p in hit.points:
		if p.point.distance_to(start)<distance:
			distance=p.point.distance_to(start)
			cursor=p
	var wanted=n.links.target_at(cursor.point)
	assert(wanted.node==panel,"Target overlap: "+str(wanted.node))
	T.drag(host,start,cursor.point)
	assert(fold.slide_guide==panel and fold.effects.slide.target_id==wanted.id)
	assert(guide_error(fold)<0.001)
	var seam=fold.effects.duplicate(true)
	w.run("pick")
	print("PASS S03 point seam authored directly between sleeve fold and shaped panel")

	# Shared Warp remains independent even if a future artist changes its handles.
	host.focus(sleeve)
	w.layers.run("warp")
	var wt=host.warp_tool
	assert(wt.active and wt.valid() and wt.members.size()==8)
	var pts=wt.points()
	var center=int(pts.size()/2)
	T.drag(host,pts[center],pts[center]+Vector2(4,2))
	assert(panel.warp==motif.warp and fold.warp==panel.warp and panel.warp.active)
	var old_grid=panel.warp.grid.duplicate(true)
	w.run("pick")
	var origs={}
	for angle in CASES:
		await set_pose(host,orig,elbow,angle)
		assert(guide_error(fold)<0.001)
		origs[angle]=snapshot(orig)
	assert(origs[0].Band.contour!=origs[40].Band.contour and origs[0].Fold.contour!=origs[40].Fold.contour)
	await set_pose(host,orig,elbow,0)
	w.run("pick")
	host.focus(orig)
	lib.sync()
	assert(not lib.copy_template.disabled)
	T.stage_save(root,"res://examples/Sleeve/SleeveTemplate07.tscn")

	# Press the visible command, not the helper. Original remains to the left.
	lib.copy_template.pressed.emit()
	var copy=host.chosen
	assert(copy!=orig and copy.has_meta("atelier_group") and copy.owner==root and root.get_child_count()==2,lib.info.text)
	assert(copy.position.x>orig.position.x)
	var copy_unit=copy.get_node("sleeve")
	var copy_sleeve=copy_unit.get_node("Sleeve")
	var copy_elbow=copy.get_node(str(orig.get_path_to(elbow)))
	var copy_panel=drawing(copy,"Panel")
	var copy_motif=drawing(copy,"Motif")
	var copy_fold=drawing(copy,"Fold")
	var copy_cuff=drawing(copy,"Band")
	assert(copy_panel.warp!=panel.warp and copy_panel.warp==copy_motif.warp and copy_panel.warp.grid==old_grid)
	assert(copy_fold.slide_guide==copy_panel and copy_fold.effects==seam and copy_fold.warp_space==copy_sleeve)
	assert(copy_motif.document.shapes[0]!=motif.document.shapes[0] and copy_motif.document.shapes[0].curve!=motif.document.shapes[0].curve)
	assert(copy_sleeve.skin_data==skin and copy_sleeve.field!=sleeve.field and copy_cuff.skin_owner()==copy_sleeve)
	assert(copy_unit.svg_source.id!=unit.svg_source.id and copy_motif.document.source_id==copy_unit.svg_source.id and copy_motif.document.item_id!=motif.document.item_id)
	assert(Param.find_source(copy,token)==copy_elbow and Param.find_source(orig,token)==elbow)
	assert_snap(origs[0],snapshot(copy))
	history.undo()
	assert(root.get_child_count()==1 and not copy.is_inside_tree())
	history.redo()
	assert(root.get_child_count()==2 and copy.is_inside_tree() and copy_fold.slide_guide==copy_panel)
	print("PASS S04 independent Figure copy via library button: internal rig/Warp/seam refs remapped, independent geometry, fresh SVG IDs, exact neutral and one Undo/Redo")

	# Deliberately corrupt only the disposable duplicate, to exercise refusal
	# without including any invalid state in the authored demonstration.
	host.focus(copy)
	lib.sync()
	copy_fold.slide_guide=panel
	lib.copy_template.pressed.emit()
	assert(root.get_child_count()==2 and lib.info.text.contains(LocaleText.pair("вне Figure", "outside the Figure")),lib.info.text)
	copy_fold.slide_guide=copy_panel
	copy.material=CanvasItemMaterial.new()
	lib.copy_template.pressed.emit()
	assert(root.get_child_count()==2 and lib.info.text.contains(LocaleText.pair("Нативный ресурс", "Non-Atelier resource")),lib.info.text)
	copy.material=null
	var foreign=Sprite2D.new()
	foreign.name="ForeignGuardFixture"
	copy.add_child(foreign)
	foreign.owner=root
	lib.copy_template.pressed.emit()
	assert(root.get_child_count()==2 and lib.info.text.contains(LocaleText.pair("без чужих сцен", "External scenes and scripts are unsupported")),lib.info.text)
	copy.remove_child(foreign)
	foreign.free()
	assert(copy_fold.slide_guide==copy_panel and copy.material==null and art_list(copy).size()==8)
	assert_snap(origs[0],snapshot(copy))
	print("PASS S04c external Node reference, native material and unsupported foreign node reject copy without partial creation; restore disposable guard fixture")

	# Move an existing cage handle in the copy and confirm original grid unchanged.
	host.focus(copy_sleeve)
	w.layers.run("warp")
	var copy_pts=wt.points()
	T.drag(host,copy_pts[center],copy_pts[center]+Vector2(4,-3))
	assert(copy_panel.warp.grid!=old_grid and panel.warp.grid==old_grid)
	history.undo()
	assert(copy_panel.warp.grid==old_grid and panel.warp.grid==old_grid)
	w.run("pick")
	print("PASS S04b copy cage drag leaves original cage unchanged; Undo recovers copy")

	# Existing reimport workflow: select independent copy's SVG source and load
	# revised ordinary SVG with all stable explicit IDs, only motif changed.
	var motif_ids=copy_motif.document.shapes[0].point_ids.duplicate()
	var copy_item=copy_motif.document.item_id
	var before_color=copy_motif.document.shapes[0].fill
	var before_geometry=copy_motif.document.shapes[0].curve.get_point_position(0)
	host.focus(copy_unit)
	w.run("import")
	var re=host.reimporter
	re.refresh()
	assert(re.current()==copy_unit)
	re.dialog.file_selected.emit("res://samples/sleeve_motif.svg")
	assert(not re.accept.disabled,re.report.text)
	assert(re.tasks.is_empty(),re.report.text)
	re.accept.pressed.emit()
	assert(copy_motif.document.shapes[0].fill.is_equal_approx(Color("#91d39c")) and copy_motif.document.shapes[0].curve.get_point_position(0)!=before_geometry)
	assert(copy_motif.document.shapes[0].point_ids==motif_ids and copy_motif.document.item_id==copy_item and copy_motif.parameters==old_key)
	assert(copy_unit.svg_source.file=="res://samples/sleeve_motif.svg" and unit.svg_source.file=="res://samples/sleeve.svg")
	assert(motif.document.shapes[0].fill==before_color and motif.document.shapes[0].curve.get_point_position(0)==before_geometry)
	assert(copy_fold.slide_guide==copy_panel and copy_fold.effects==seam and copy_sleeve.skin_data==skin and copy_panel.warp.grid==old_grid)
	history.undo()
	assert(copy_motif.document.shapes[0].fill==before_color)
	history.redo()
	assert(copy_motif.document.shapes[0].fill.is_equal_approx(Color("#91d39c")))
	print("PASS S05 ordinary revised SVG applied only to independent copy; one changed motif, exact stable IDs, key/skin/seam retained; source original untouched, Undo/Redo")

	# Artist changes the existing bend key only, with the duplicate's own bone.
	var copy_token=bend_key(host,[copy_motif],copy_elbow,40,[Vector2(-7,10)])
	assert(copy_token==token and copy_motif.parameters!=old_key and motif.parameters==old_key and panel.parameters==old_panel_key)
	assert(copy_motif.parameters[token].tracks["Motif"].keys()==old_key[token].tracks["Motif"].keys())
	assert(copy_motif.document.shapes[0].point_ids==motif_ids)
	print("PASS S06 edit existing 40-degree bend key by handle on duplicate, not a new rig or key")

	var paired={}
	for angle in CASES:
		await set_pose(host,orig,elbow,angle)
		await set_pose(host,copy,copy_elbow,angle)
		assert(guide_error(fold)<0.001 and guide_error(copy_fold)<0.001)
		assert_snap(origs[angle],snapshot(orig))
		var a=snapshot(orig)
		var b=snapshot(copy)
		for name in a:
			if name=="Motif":continue
			assert_snap({name:a[name]},{name:b[name]})
		assert(a.Motif.contour!=b.Motif.contour and a.Motif.fill!=b.Motif.fill)
		paired[angle]=[a,b]
		print("PASS S07 neutral/mid/bent ",angle," original untouched; cuff, folds, panel and non-motif artwork match")
	# Show the two sleeves bent at 20 degrees in proof scene for comparison.
	await set_pose(host,orig,elbow,20)
	await set_pose(host,copy,copy_elbow,20)
	w.run("pick")
	host.focus(copy)
	# A second duplication at a nonzero pose, then Undo before saving final
	# pair. This catches accidental dependence on the original's bone state.
	host.focus(orig)
	lib.sync()
	lib.copy_template.pressed.emit()
	var posed_copy=host.chosen
	assert(posed_copy!=orig and posed_copy!=copy and root.get_child_count()==3)
	for i in 12:await tree.process_frame
	assert(Param.angle(posed_copy.get_node(str(orig.get_path_to(elbow))))==20 and drawing(posed_copy,"Panel").skin_owner().field.valid)
	assert_snap(paired[20][0],snapshot(posed_copy))
	assert(drawing(posed_copy,"Fold").slide_guide==drawing(posed_copy,"Panel"))
	history.undo()
	assert(root.get_child_count()==2 and not posed_copy.is_inside_tree())
	assert_snap(paired[20][0],snapshot(orig))
	assert_snap(paired[20][1],snapshot(copy))
	print("PASS S07b duplicate at nonzero pose preserves exact figure-local geometry and internal seam; Undo leaves pair intact")

	host.focus(copy)
	var proof="res://examples/Sleeve/SleeveStudio07.tscn"
	EditorInterface.save_scene_as(proof,false)
	for i in 12:await tree.process_frame
	assert(root.scene_file_path==proof)
	var paths=[str(root.get_path_to(orig)),str(root.get_path_to(copy))]
	var expected=FileAccess.open("res://tests/proof/Sleeve07Parity.bin",FileAccess.WRITE)
	expected.store_var({"scene":proof,"fixtures":[str(root.get_path_to(orig)),str(root.get_path_to(copy))],"bones":[str(root.get_path_to(elbow)),str(root.get_path_to(copy_elbow))],"cases":paired,"token":token})
	expected.close()
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 15:await tree.process_frame
	EditorInterface.open_scene_from_path(proof)
	for i in 15:await tree.process_frame
	var after=EditorInterface.get_edited_scene_root()
	assert(after.scene_file_path==proof)
	for i in 2:
		var fixture=after.get_node(paths[i])
		# Godot may have freed the original scene root after switching. The
		# persistent expected file supplies the paths instead in that case.
		assert_snap(paired[20][i],snapshot(fixture))
	print("PASS S08 actual Save As and reopen authored pair with exact data")
	tree.quit(0)
