@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const UI=preload("effect_context_check.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")

static func modifier(tree,canvas,joins,id):
	I.mouse(canvas,Vector2(180,142),MOUSE_BUTTON_RIGHT,true)
	I.mouse(canvas,Vector2(180,142),MOUSE_BUTTON_RIGHT,false)
	await preload("edit20_palette_check.gd").frames(tree,4)
	await preload("edit20_palette_check.gd").select_item(tree,joins.modifiers,id)

static func point_menu(h,index,id):
	var n=h.nodes
	var s=n.art.document.shapes[n.active]
	I.mouse(h.edit_screen.canvas,n.matrix()*s.curve.get_point_position(index),MOUSE_BUTTON_RIGHT,true)
	assert(n.node_menu.get_item_index(id)>=0)
	n.node_menu.hide()
	n.node_menu.id_pressed.emit(id)

static func drag(c,p,q,button=MOUSE_BUTTON_LEFT):
	I.mouse(c,p,button,true)
	I.motion(c,q,1<<(button-1))
	I.mouse(c,q,button,false)

static func show_point(c,p):
	var area=c.drawable_rect().grow(-5)
	if not area.has_point(p):
		var delta=area.get_center()-p
		c.offset+=delta
		p+=delta
	assert(area.has_point(p))
	return p

static func candidate(n,target):
	for c in n.links.candidates:
		if c.node==target:return c
	assert(false,"Missing eligible target")
	return {}

static func pick_pair(p,a):
	for i in p.item_count:
		if p.get_item_metadata(i)[0]==a:
			UI.choose(p,i)
			return
	assert(false,"Missing target "+str(a))

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	tree.root.size=Vector2i(1920,1080)
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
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
	var tie=h.chosen.get_node("Tie")
	var silk=tie.get_node("Blade/Silk")
	var stripe=tie.get_node("Blade/Stripe")
	var cap=tie.get_node("Knot/Cap")
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.09,0.93),0.0,Vector2(27,18)),"Transformed parent")
	c.fit()
	c.zoom_at(c.size*0.5,1.15)
	h.focus(tie)
	h.workspace.run("folder")
	w.draw_buttons.line.pressed.emit()
	var thread=h.chosen
	var samples=[Vector2(205,32),Vector2(215,142),Vector2(218,265),Vector2(205,398)]
	var xf=h.canvas_for(silk)
	var bounds=Rect2(xf*samples[0],Vector2.ZERO)
	for sample in samples:bounds=bounds.expand(xf*sample)
	var view=c.drawable_rect().grow(-8)
	if not view.encloses(bounds):
		var ratio=minf(view.size.x/maxf(1.0,bounds.size.x),view.size.y/maxf(1.0,bounds.size.y))
		if ratio<1.0:c.zoom_at(view.get_center(),ratio*0.95)
		xf=h.canvas_for(silk)
		bounds=Rect2(xf*samples[0],Vector2.ZERO)
		for sample in samples:bounds=bounds.expand(xf*sample)
		c.offset+=view.get_center()-bounds.get_center()
		xf=h.canvas_for(silk)
	for p in samples:
		assert(c.drawable_rect().has_point(xf*p))
		I.click(c,xf*p)
	w.pen_finish.pressed.emit()
	var s=thread.document.shapes[0]
	assert(s.curve.point_count==4,"Fixture must draw all four intended knots")
	var ids=s.point_ids.duplicate()
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	w.modes.nodes.pressed.emit()
	var n=h.nodes
	point_menu(h,1,31)
	var edge=candidate(n,silk)
	var dest=edge.path[5].lerp(edge.path[6],0.5)
	var expected=n.links.target_at(dest)
	assert(expected.node==silk)
	I.mouse(c,n.matrix()*s.curve.get_point_position(1),MOUSE_BUTTON_LEFT,true)
	I.motion(c,dest,MOUSE_BUTTON_MASK_LEFT)
	assert(n.links.hover.node==silk)
	silk.set_meta("_edit_lock_",true)
	I.mouse(c,dest,MOUSE_BUTTON_LEFT,false)
	assert(not thread.effects.has("slide"))
	silk.remove_meta("_edit_lock_")
	h.sync()
	point_menu(h,1,31)
	drag(c,n.matrix()*s.curve.get_point_position(1),dest)
	assert(thread.slide_guide==silk and thread.effects.slide.mode==1 and absf(thread.slide_position-expected.travel*100)<0.001)
	assert(s.point_ids==ids and FX.solve(thread,s,1).end.distance_to(FX.project(FX.guide_path(thread),Vector2.ZERO,thread.slide_position*0.01).point)<0.001)
	var rule=thread.effects.duplicate(true)
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	NativeHistory.native(w)
	assert(not thread.effects.has("slide"))
	EditorInterface.set_main_screen_editor("Edit")
	for i in 6:await tree.process_frame
	NativeHistory.run(w,true)
	assert(thread.effects==rule)
	print("PASS Edit13: actual context slide, target preview/arc travel, shared native Undo and Edit Redo")
	h.focus(thread)
	w.modes.nodes.pressed.emit()
	var desk=h.workspace.desk
	point_menu(h,1,36)
	for i in 4:await tree.process_frame
	var fx=h.influences
	assert(fx.editing() and fx.index==1 and fx.travel.editable and fx.travel.is_visible_in_tree())
	var initial_x=thread.slide_position
	fx.travel.value=40.0 if initial_x<20 else 10.0
	assert(thread.slide_position!=initial_x)
	NativeHistory.run(w)
	assert(is_equal_approx(thread.slide_position,initial_x))
	var ctx=h.effect_context
	assert(ctx.finish_context(false) and w.mode=="pick")
	ctx.show()
	for i in 4:await tree.process_frame
	ctx.refresh()
	var slide_index=ctx.data.find_custom(func(r):return r.action=="slide")
	assert(slide_index>=0)
	ctx.effects.entries[slide_index].select(0)
	assert(not ctx.effects.remove.disabled)
	thread.set_meta("_edit_lock_",true)
	ctx.effects.remove.pressed.emit()
	assert(thread.effects==rule)
	thread.remove_meta("_edit_lock_")
	ctx.effects.remove.pressed.emit()
	assert(not thread.effects.has("slide") and thread.slide_guide==null)
	NativeHistory.run(w)
	assert(thread.effects==rule and thread.slide_guide==silk)
	NativeHistory.run(w,true)
	assert(thread.slide_guide==null)
	NativeHistory.run(w)
	assert(thread.effects==rule and thread.slide_guide==silk)
	w.modes.nodes.pressed.emit()
	desk.change_part(0)
	point_menu(h,1,33)
	var f=h.influences
	assert(w.mode=="fx" and f.panel.is_visible_in_tree() and f.art==thread and f.index==1)
	for i in 4:await tree.process_frame
	assert(desk.fx_mode==1 and desk.part[1].button_pressed and f.travel.is_visible_in_tree() and f.travel.editable,str([desk.fx_mode,f.travel.is_visible_in_tree(),f.travel.editable]))
	assert(f.shape==s and f.token==FX.SEAM and thread.effects==rule)
	print("PASS Edit13: Link properties opens Seam with visible Travel on the selected anchor")
	assert(not f.soft.active.disabled and f.soft.grab.disabled)
	desk.change_part(3)
	f.soft.active.button_pressed=true
	assert(f.soft.grab.button_pressed and thread.dynamic(s))
	f.soft.elastic.value=44
	f.soft.damping.value=7
	f.soft.gravity.value=15
	var body=thread.body_for(s)
	assert(body and body.config.damping==7 and body.config.gravity==15)
	var pin=body.mobility.find(0.0)
	var free=body.mobility.find(Array(body.mobility).max())
	assert(pin>=0 and free>=0 and free!=pin)
	var pin_at=body.p[pin]
	var before_pull=body.p[free]
	var grab_at=f.xf()*before_pull
	I.mouse(c,grab_at,1,true)
	assert(body.held>=0)
	I.motion(c,grab_at+Vector2(28,25),1)
	for frame in 8:await tree.process_frame
	assert(body.p[free].distance_to(before_pull)>0.01 and body.p[pin].is_equal_approx(pin_at))
	I.mouse(c,grab_at+Vector2(28,25),1,false)
	assert(body.held==-1 and f.soft.held_art==null)
	var soft_scene=PackedScene.new()
	assert(soft_scene.pack(root)==OK and ResourceSaver.save(soft_scene,"res://tests/proof/SoftEdit.tscn")==OK)
	f.soft.active.button_pressed=false
	for step in 5:NativeHistory.run(w)
	assert(thread.soft_settings.is_empty())
	desk.change_part(1)
	print("PASS Edit Soft path, transformed pointer, live solver, fixed seam, release and undo")
	var old_travel=thread.slide_position
	var anchor=f.xf()*thread.anchors(s)[1]
	var raw_path=thread.contour(s)
	I.mouse(c,anchor,1,true)
	assert(f.dragging)
	var travel_path=h.viewport_for(thread)*FX.solve(thread,s,1).path
	var toward=travel_path[travel_path.size()/3]
	I.motion(c,toward,1)
	assert(f.dragging and thread.contour(s)!=raw_path)
	I.mouse(c,toward,1,false)
	NativeHistory.run(w)
	assert(is_equal_approx(thread.slide_position,old_travel))
	print("PASS live seam node moves the actual contour before release")
	f.travel.value=clampf(old_travel+20,0,100)
	assert(thread.slide_position!=old_travel)
	NativeHistory.run(w)
	assert(is_equal_approx(thread.slide_position,old_travel))
	h.effect_context.show()
	h.effect_context.refresh()
	assert(h.effect_context.actions.seam.disabled==false)
	h.effect_context.actions.seam.pressed.emit()
	assert(f.heat.button.button_pressed and f.heat.channel=="seam" and w.mode=="fx")
	var before=thread.effects.duplicate(true)
	f.heat.mode.select(0)
	f.heat.radius.value=45
	f.heat.power.value=100
	var p=f.xf()*thread.contour(s)[thread.contour(s).size()/2]
	drag(c,p,p+Vector2(0,3))
	assert(not Heat.get_map(thread,s).is_empty() and thread.effects!=before)
	var painted=thread.effects.duplicate(true)
	NativeHistory.run(w)
	assert(thread.effects==before)
	NativeHistory.run(w,true)
	assert(thread.effects==painted)
	print("PASS Edit13: shared link properties, travel edit and seam temperature brush; one Undo/Redo per operation")
	f.heat.button.button_pressed=true
	p=f.xf()*thread.contour(s)[thread.contour(s).size()/2]
	I.mouse(c,p,MOUSE_BUTTON_RIGHT,true)
	I.motion(c,p+Vector2(2,1),MOUSE_BUTTON_MASK_RIGHT)
	I.motion(c,p+Vector2(2,1),0)
	assert(thread.effects==painted and thread.line_preview.is_empty())
	I.mouse(c,p,MOUSE_BUTTON_RIGHT,true)
	I.motion(c,p+Vector2(2,1),MOUSE_BUTTON_MASK_RIGHT)
	thread.set_meta("_edit_lock_",true)
	h.sync()
	assert(thread.effects==painted and thread.line_preview.is_empty())
	thread.remove_meta("_edit_lock_")
	h.sync()
	print("PASS Edit13: temperature brush loss of release/protection cancel without map writes")
	w.choose("pick")
	h.focus(thread)
	w.choose("nodes")
	point_menu(h,1,34)
	point_menu(h,1,32)
	assert(n.links.pending.mode==FX.ZONE)
	dest=h.canvas_for(silk)*Vector2(215,142)
	assert(n.links.target_at(dest).node==silk)
	drag(c,n.matrix()*s.curve.get_point_position(1),dest)
	assert(thread.effects.slide.mode==FX.ZONE and FX.solve(thread,s,1).delta[1].is_zero_approx())
	var start=n.matrix()*s.curve.get_point_position(1)
	drag(c,start,start+n.matrix().basis_xform(Vector2(-150,0)))
	s=thread.document.shapes[0]
	assert(FX.solve(thread,s,1).contact and FX.solve(thread,s,1).delta[1].length()>1)
	NativeHistory.run(w)
	assert(FX.solve(thread,thread.document.shapes[0],1).delta[1].is_zero_approx())
	print("PASS Edit13: free convex zone stays quiet inside, projects outside, Undo restores original source")
	# Existing opt-in paired mode uses the same restricted convex rule.
	w.choose("nodes")
	point_menu(h,1,33)
	assert(f.pair_bar.visible)
	f.paired.button_pressed=true
	f.source_mobility.value=100
	f.target_mobility.value=100
	UI.press(f.panel,LocaleText.t("Применить"))
	assert(thread.effects.slide.get("paired",false) and FX.contact_plan(thread).warning=="")
	w.choose("nodes")
	start=n.matrix()*thread.document.shapes[0].curve.get_point_position(1)
	drag(c,start,start+n.matrix().basis_xform(Vector2(-55,0)))
	var pair=FX.contact_plan(thread)
	assert(pair.warning=="" and pair.contact and pair.source_shift.length()>0.001)
	assert(Array(pair.target_delta).any(func(v):return v.length()>0.001))
	NativeHistory.run(w)
	assert(not FX.contact_plan(thread).contact)
	print("PASS Edit13: explicit paired convex projection yields both sides; no new solver")
	# Separate triangle attachment on existing canonical weighted mesh.
	w.choose("nodes")
	point_menu(h,1,34)
	w.choose("pick")
	h.focus(tie)
	w.choose("chain")
	# The ruler-safe canvas rejects new gestures outside the artist viewport.
	# Panel changes can reduce its height; pan the fixture's chain into view
	# while preserving the original bone coordinates and angles.
	if not c.drawable_rect().has_point(h.rig.canvas()*Vector2(230,70)) or not c.drawable_rect().has_point(h.rig.canvas()*Vector2(220,245)):
		c.offset+=c.drawable_rect().get_center()-h.rig.canvas()*Vector2(225,157.5)
	for sample in [Vector2(230,70),Vector2(230,145),Vector2(220,245)]:assert(c.drawable_rect().has_point(h.rig.canvas()*sample))
	R.drag(h,Vector2(230,70),Vector2(230,145))
	R.click(h,Vector2(220,245))
	R.key(c,KEY_ENTER)
	assert(h.rig.bones().size()==2)
	w.choose("pick")
	h.focus(tie.get_node("Blade"))
	w.choose("weights")
	var wt=h.weights
	wt.density.value=10
	wt.build(true)
	assert(wt.target.field.maps.size()==2 and wt.target.field and wt.target.field.triangles.size()>0)
	var mesh=wt.target
	w.choose("pick")
	h.focus(thread)
	w.choose("nodes")
	point_menu(h,1,35)
	assert(n.links.pending.mode==FX.MESH)
	var m=mesh.field
	var t=m.triangles
	var at=int(t.size()/2)
	at-=at%3
	dest=h.canvas_for(mesh)*((m.posed[t[at]]+m.posed[t[at+1]]+m.posed[t[at+2]])/3.0)
	var mesh_hit=n.links.target_at(dest)

	assert(not mesh_hit.is_empty() and mesh_hit.mesh==mesh,"No triangle hit; eligible "+str(n.links.candidates.size()))
	s=thread.document.shapes[0]
	drag(c,n.matrix()*s.curve.get_point_position(1),dest)
	assert(thread.effects.slide.mode==FX.MESH and not FX.guide_data(thread).is_empty())
	var point_before=FX.guide_data(thread).point
	w.choose("pick")
	h.focus(mesh)
	w.choose("weights")
	wt.cage_pose.button.button_pressed=true
	var moved=false
	for i in thread.effects.slide.mesh_anchor.face:
		var k=wt.xf()*mesh.field.posed[i]
		drag(c,k,k+Vector2(2,1))
		if not FX.guide_data(thread).point.is_equal_approx(point_before):moved=true;break
	assert(moved)
	NativeHistory.run(w)
	assert(FX.guide_data(thread).point.is_equal_approx(point_before))
	print("PASS Edit13: existing silhouette triangular material anchor assigned and follows real cage pose, Undo")
	w.choose("pick")
	h.focus(silk)
	w.choose("linebone")
	assert(f.heat.channel=="bones" and f.heat.button.button_pressed)
	var t_shape=silk.document.shapes[0]
	f.heat.mode.select(0)
	f.heat.radius.value=45
	f.heat.power.value=100
	p=show_point(c,f.xf()*silk.contour(t_shape)[silk.contour(t_shape).size()/2])
	drag(c,p,p+Vector2(1,2))
	assert(not Heat.get_map(silk,t_shape,"bones").is_empty())
	w.choose("pick")
	h.focus(silk)
	w.choose("warp")
	p=h.warp_tool.points()[4]
	drag(c,p,p+Vector2(3,2))
	w.choose("linewarp")
	assert(f.heat.channel=="warp" and f.heat.button.button_pressed)
	f.heat.mode.select(1)
	p=f.xf()*silk.contour(t_shape)[silk.contour(t_shape).size()/2]
	# Pan the same evaluated material sample onto visible ink, never
	# synthesise a brush stroke below the shortened Influences canvas.
	p=show_point(c,p)
	assert(f.heat.nearest(f.heat.geometry(f,f.heat.profile(f)),p)>=0)
	drag(c,p,p+Vector2(1,2))
	assert(not Heat.get_map(silk,t_shape,"warp").is_empty())
	w.choose("pick")
	h.focus(thread)
	w.choose("physics")
	assert(f.heat.channel=="physics" and f.heat.button.button_pressed and not f.soft.active.disabled)
	f.heat.mode.select(0)
	p=show_point(c,f.xf()*thread.contour(s)[thread.contour(s).size()/2])
	drag(c,p,p+Vector2(1,2))
	assert(not Heat.get_map(thread,s,"physics").is_empty() and thread.soft_settings.is_empty())
	print("PASS Edit13: independent bone, Warp and physics line maps, soft executor not activated")
	# Join two actual drawing paths with explicit target and four canvas knots.
	w.choose("pick")
	h.focus(silk)
	w.choose("joins")
	var j=h.joins
	assert(w.mode=="joins" and j.is_visible_in_tree() and j.guides.selected<0)
	w.choose("pick")
	h.picking.select_nodes([silk,thread])
	w.actions_button.pressed.emit()
	var actions=h.workspace.layers
	assert(actions.context.visible and actions.commands.has("effects_context"))
	actions.context.id_pressed.emit(1000+actions.commands.find("effects_context"))
	actions.context.hide()
	h.effect_context.refresh()
	for i in h.effect_context.art_pick.item_count:
		if h.effect_context.art_pick.get_item_text(i)==str(silk.name):UI.choose(h.effect_context.art_pick,i);break
	h.effect_context.actions.joins.pressed.emit()
	assert(j.valid() and j.pair(1)[0]==thread)
	j.pick.button_pressed=true
	for sample in [[0,1],[0,2],[1,0],[1,2]]:I.click(c,show_point(c,j.points(sample[0])[sample[1]]))
	assert(not j.pick.button_pressed and int(j.nums[0].value)==2 and int(j.nums[1].value)==3 and int(j.nums[2].value)==1 and int(j.nums[3].value)==3)
	# Thread exits above the top of Silk. Its first span crosses the
	# neighbouring edge of the closed silhouette in either direction.
	var before_join=undo.get_version()
	var rejection=LocaleText.pair("Края не совмещаются. Проверьте направление и выбранные участки.","The edges do not match. Check Reverse and the selected spans.")
	for reversed in [false,true]:
		j.flip.button_pressed=reversed
		UI.press(j,LocaleText.t("Сохранить стык"))
		assert(j.status.text==rejection and j.preview_ready(),j.status.text)
		assert(undo.get_version()==before_join and silk.seam_rules.is_empty() and not thread.has_meta(j.Art.JOIN_ID))
	j.cancel_button.pressed.emit()
	assert(not j.preview and silk.seam_warning=="")
	pick_pair(j.guides,thread)
	# Entering the same crossing manually must be rejected as well.
	for k in 4:j.nums[k].value=[2,3,1,3][k]
	UI.press(j,LocaleText.t("Сохранить стык"))
	assert(j.status.text==rejection and undo.get_version()==before_join and silk.seam_rules.is_empty(),j.status.text)
	j.pick.button_pressed=true
	for sample in [[0,1],[0,2],[1,1],[1,2]]:I.click(c,show_point(c,j.points(sample[0])[sample[1]]))
	assert(j.preview_ready() and j.nums.map(func(field):return int(field.value))==[2,3,2,3])
	UI.press(j,LocaleText.t("Сохранить стык"))
	assert(silk.seam_rules.size()==1)
	assert(silk.contour(silk.document.shapes[0]).size()>0 and silk.seam_warning=="",silk.seam_warning)
	var seam=silk.seam_rules.duplicate(true)
	NativeHistory.run(w)
	assert(silk.seam_rules.is_empty())
	NativeHistory.run(w,true)
	assert(silk.seam_rules==seam)
	print("PASS Edit13: explicit four-point contour join and shared Undo/Redo")
	# Patch existing line against designated closed mask.
	w.choose("pick")
	h.focus(thread)
	w.choose("patch")
	var patch=h.patch_tool
	assert(w.mode=="patch" and patch.ink==thread and patch.mask.selected<0)
	pick_pair(patch.mask,silk)
	assert(patch.valid())
	patch.brush.button_pressed=true
	p=patch.xf()*thread.contour(s)[thread.contour(s).size()/2]
	drag(c,p,p+Vector2(0,3))
	assert(thread.patch_mask==silk and not thread.patch_rule.spans.is_empty())
	var mask_rule=thread.patch_rule.duplicate(true)
	NativeHistory.run(w)
	assert(thread.patch_rule.is_empty())
	NativeHistory.run(w,true)
	assert(thread.patch_rule==mask_rule)
	w.choose("pick")
	for action in ["patch","joins"]:
		h.focus(thread if action=="patch" else silk)
		for i in 3:await tree.process_frame
		ctx.refresh()
		var row_index=ctx.data.find_custom(func(r):return r.action==action)
		assert(row_index>=0)
		ctx.effects.entries[row_index].select(0)
		assert(not ctx.effects.remove.disabled)
		ctx.effects.remove.pressed.emit()
		if action=="patch":assert(thread.patch_mask==null and not thread.patch_rule and silk.seam_rules==seam)
		else:assert(not silk.seam_rules and thread.patch_rule==mask_rule)
		NativeHistory.run(w)
		assert(thread.patch_mask==silk and thread.patch_rule==mask_rule and silk.seam_rules==seam)
	var saved=PackedScene.new()
	assert(saved.pack(root)==OK and ResourceSaver.save(saved,"res://tests/proof/Edit13Links.tscn")==OK)
	var copy=ResourceLoader.load("res://tests/proof/Edit13Links.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var copy_thread=copy.get_node(str(root.get_path_to(thread)))
	var copy_silk=copy.get_node(str(root.get_path_to(silk)))
	assert(copy_thread.effects==thread.effects and copy_thread.patch_rule==mask_rule and copy_silk.seam_rules==seam)
	copy.free()
	print("PASS Edit13: explicit AutoPatch mask brush, Undo/Redo, save/reopen links, stitch and mask")
	# Two independent new rectangles, only the selected edges should be joined.
	h.focus(fig)
	w.choose("rectangle")
	drag(c,Vector2(90,95),Vector2(180,195))
	var left=h.chosen
	# The primitive tool now keeps its active transform frame. Explicitly
	# finish the first tool and select the parent before a fresh rectangle.
	w.choose("pick")
	h.focus(fig)
	w.choose("rectangle")
	drag(c,Vector2(200,95),Vector2(290,195))
	var right=h.chosen
	assert(left!=right and left.get_parent()==right.get_parent())
	w.choose("pick")
	h.focus(left)
	w.choose("joins")
	assert(j.art==left and not j.edge_pick.disabled)
	# Independently verify the authored screen-space corners, not the join hit test.
	for item in [[left,Vector2(90,95),Vector2(180,195)],[right,Vector2(200,95),Vector2(290,195)]]:
		var shape=item[0].document.shapes[0]
		var fixture_xf=h.canvas_for(item[0])*shape.matrix
		assert((fixture_xf*shape.curve.get_point_position(0)).distance_to(item[1])<0.05)
		assert((fixture_xf*shape.curve.get_point_position(2)).distance_to(item[2])<0.05)
	var unstitched=left.contour(left.document.shapes[0])
	await modifier(tree,c,j,j.POINT)
	I.click(c,Vector2(180,104))
	assert(j.stage==1 and j.nums[0].value==j.nums[1].value)
	I.click(c,Vector2(200,116))
	assert(j.preview_ready() and absf(j.travel.value-50)>10)
	j.cancel_button.pressed.emit()
	assert(left.seam_rules.is_empty() and left.contour(left.document.shapes[0])==unstitched)
	I.mouse(c,Vector2(180,142),1,true,true,true)
	I.mouse(c,Vector2(180,142),1,false,true,true)
	assert(j.stage==1 and j.nums[0].value==j.nums[1].value)
	I.click(c,Vector2(200,142))
	assert(j.preview_ready() and j.pair(1)[0]==right)
	j.cancel_button.pressed.emit()
	assert(left.seam_rules.is_empty() and left.contour(left.document.shapes[0])==unstitched)
	for pass_index in 2:
		if pass_index==0:
			await modifier(tree,c,j,j.SPAN)
			I.motion(c,Vector2(180,142),0)
			assert(not j.hover.is_empty())
		I.click(c,Vector2(180,142),pass_index==1)
		assert(j.stage==1)
		I.click(c,Vector2(200,142))
		assert(j.preview_ready() and j.pair(1)[0]==right)
		var opacity=h.workspace.layers.opacity
		opacity.sync(left)
		assert(opacity.slider.editable and opacity.writable())
		opacity.slider.drag_started.emit()
		opacity.slider.value=55
		assert(is_equal_approx(left.modulate.a,0.55) and j.preview_ready())
		opacity.cancel()
		assert(is_equal_approx(left.modulate.a,1.0))
		assert(left.seam_rules.is_empty() and not right.has_meta(j.Art.JOIN_ID))
		left.seam_preview=j.draft()
		var preview_path=left.contour(left.document.shapes[0])
		left.seam_preview={}
		assert(preview_path!=unstitched and left.seam_warning=="",str(left.seam_warning))
		if pass_index==0:
			j.cancel_button.pressed.emit()
			assert(not j.preview and left.contour(left.document.shapes[0])==unstitched)
		else:
			UI.press(j,LocaleText.t("Сохранить стык"))
			assert(left.contour(left.document.shapes[0])==preview_path and left.seam_guides[0]==right)
			NativeHistory.run(w)
			assert(left.seam_rules.is_empty() and left.contour(left.document.shapes[0])==unstitched)
	print("PASS two edges, direction, live stitch preview, cancel, apply and Undo")
	NativeHistory.run(w,true)
	assert(left.seam_rules.size()==1 and left.seam_guides[0]==right)
	w.choose("pick")
	h.focus(left)
	w.choose("joins")
	await modifier(tree,c,j,j.SLIDE)
	assert(h.influences.art==left and h.influences.mode.selected==1 and desk.fx_mode==1 and left.effects.is_empty())
	w.choose("pick")
	h.focus(left)
	w.choose("joins")
	await modifier(tree,c,j,j.ELASTIC)
	assert(h.influences.art==left and desk.fx_mode==3 and left.soft_settings.is_empty())
	print("PASS canvas stitch menu selects point, span, slide and elastic source without writing an effect")
	f.soft.active.button_pressed=true
	var sheet=left.document.shapes[0]
	var baseline_sheet=left.contour(sheet)
	var sheet_body=left.body_for(sheet)
	assert(sheet_body and f.soft.grab.button_pressed)
	I.mouse(c,Vector2(90,142),1,true)
	assert(sheet_body.held>=0)
	I.motion(c,Vector2(77,151),1)
	for frame in 12:await tree.process_frame
	var held_sheet=left.contour(sheet)
	assert(held_sheet!=baseline_sheet and left.seam_warning=="",str(left.seam_warning))
	var sheet_xf=h.canvas_for(left)*sheet.matrix
	for anchor_at in [Vector2(200,95),Vector2(200,195)]:
		var gap=INF
		for point in held_sheet:gap=minf(gap,(sheet_xf*point).distance_to(anchor_at))
		assert(gap<0.05,str([anchor_at,gap]))
	I.mouse(c,Vector2(77,151),1,false)
	assert(sheet_body.held==-1)
	var packed_sheet=PackedScene.new()
	assert(packed_sheet.pack(root)==OK and ResourceSaver.save(packed_sheet,"res://tests/proof/ElasticSpan.tscn")==OK)
	var reopened=ResourceLoader.load("res://tests/proof/ElasticSpan.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(reopened)
	var copy_left=reopened.get_node(root.get_path_to(left))
	assert(copy_left.seam_guides[0]==reopened.get_node(root.get_path_to(right)))
	assert(copy_left.dynamic(copy_left.document.shapes[0]) and copy_left.body_for(copy_left.document.shapes[0]).held<0)
	reopened.free()
	print("PASS saved elastic contour moves with held pointer, stitched ends stay within 0.05 px, guide and physics reload")
	w.choose("pick")
	h.focus(fig)
	w.choose("ellipse")
	drag(c,Vector2(90,240),Vector2(190,340))
	var oval=h.chosen
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var strand=h.chosen
	for q in [Vector2(100,360),Vector2(140,345),Vector2(215,360)]:I.click(c,q)
	w.pen_finish.pressed.emit()
	w.modes.nodes.pressed.emit()
	point_menu(h,1,31)
	var oval_path=candidate(n,oval).path
	var ink=strand.document.shapes[0]
	drag(c,n.matrix()*ink.curve.get_point_position(1),oval_path[oval_path.size()/8])
	assert(strand.slide_guide==oval)
	point_menu(h,1,33)
	assert(f.art==strand and f.travel.editable)
	var initial=strand.contour(ink)
	f.travel.drag_started.emit()
	f.travel.value=65 if f.travel.value<50 else 25
	assert(strand.contour(ink)!=initial)
	f.travel.drag_ended.emit(true)
	NativeHistory.run(w)
	assert(strand.contour(ink)==initial)
	print("PASS Ink on Ellipse via Nodes context, live Travel before release and Undo")
	# Let the final Undo settle, then finish the suite instead of idling
	# with the simulation running until the safety frame limit.
	for i in 12:await tree.process_frame
	tree.quit()
