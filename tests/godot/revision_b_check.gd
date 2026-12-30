@tool
extends RefCounted
const R=preload("edit10_rig_check.gd")
const D=preload("edit12_deform_check.gd")
const I=preload("edit09_check.gd")
const UI=preload("edit20_palette_check.gd")

static func find(c,action):
	var i=c.data.find_custom(func(r):return r.action==action)
	assert(i>=0,action)
	return c.effects.entries[i]

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await UI.frames(tree,60)
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and not scene.get_child_count())
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,22)
	var w=h.edit_screen
	var canvas=w.canvas
	var c=h.effect_context
	var t=c.effects
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	var arts=[]
	for i in 9:
		w.draw_buttons.ellipse.pressed.emit()
		var p=h.canvas_for(fig)*Vector2(210+i%3*95,140+int(i/3)*85)
		D.drag(canvas,p,p+Vector2(68,58))
		arts.append(h.chosen)
	var a=arts[0]
	var ids=a.document.shapes[0].point_ids.duplicate()
	h.picking.select_nodes([a,arts[1]])
	w.modes.warp.pressed.emit()
	await UI.frames(tree)
	c.show()
	await UI.frames(tree)
	var wt=h.warp_tool
	var warp=a.warp
	assert(warp!=null and warp==arts[1].warp)
	var item=find(c,"warp")
	item.select(0)
	assert(t.remove.disabled)
	t.remove.pressed.emit()
	assert(a.warp==warp and arts[1].warp==warp)
	assert(item.get_text(0).contains("× 2"),item.get_text(0))
	var p=wt.points()[4]
	var grid=warp.grid.duplicate(true)
	t.overlay.button_pressed=false
	D.drag(canvas,p,p+Vector2(10,4))
	assert(warp.grid==grid)
	t.overlay.button_pressed=true
	D.mouse(canvas,p,true)
	I.motion(canvas,p+Vector2(10,4),MOUSE_BUTTON_MASK_LEFT)
	assert(warp.grid!=grid)
	t.cancel.pressed.emit()
	assert(w.mode=="pick" and warp.grid==grid and a.warp==warp)
	c.refresh()
	find(c,"warp").select(0)
	t.tree.item_activated.emit()
	await UI.frames(tree) # The Inspector revalidates the Layers row after the Tree callback.
	assert(w.mode=="warp" and wt.warp==warp and h.picking.roots==[a,arts[1]])
	D.drag(canvas,p,p+Vector2(9,4))
	t.done.pressed.emit()
	assert(w.mode=="pick" and a.warp==warp and warp.grid!=grid)
	undo.undo()
	assert(warp.grid==grid)
	undo.redo()
	assert(warp.grid!=grid)
	print("PASS B01 shared Effects tree, Edit, Handles, Cancel, Done, Undo/Redo")
	assert(h.picking.select_path_targets([{"art": a, "id": a.document.shapes[0].svg_id}]))
	await UI.frames(tree)
	c.refresh()
	var saved_version = undo.get_version()
	assert(h.picking.path_intent() and not h.workspace.path_scope_reason("warp").is_empty())
	assert(h.workspace.path_scope_reason("warp", true).is_empty())
	find(c, "warp").select(0)
	t.tree.item_activated.emit()
	await UI.frames(tree)
	assert(w.mode == "warp" and wt.warp == warp and wt.members.size() == 2)
	assert(a in wt.members and arts[1] in wt.members and h.picking.roots == [a])
	assert(h.picking.path_primary().get("art")==a and h.picking.path_primary().get("id")==a.document.shapes[0].svg_id)
	assert(undo.get_version() == saved_version and a.warp == warp and arts[1].warp == warp)
	# A is selected. B alone owns keys, even if its driver went missing.
	var peer=arts[1]
	var original=peer.parameters
	var keyed={"absent_driver":{"tracks":{},"channels":{"warp":{"base":100.0,"samples":{50:50.0,100:0.0}}}}}
	peer.parameters=keyed.duplicate(true)
	wt.controls[4].pressed.emit() # stale menu command must recheck
	wt.sync()
	assert(wt.controls[4].disabled and wt.controls[4].tooltip_text.contains(str(peer.name)))
	c.refresh()
	find(c,"warp").select(0)
	assert(t.remove.disabled and t.remove.tooltip_text.contains(str(peer.name)))
	t.remove.pressed.emit()
	assert(peer.parameters==keyed and a.warp==warp and peer.warp==warp and undo.get_version()==saved_version)
	peer.parameters=original
	wt.sync()
	assert(not wt.controls[4].disabled)
	print("PASS B01 Warp tool and Inspector both protect a keyed peer outside the current selection")
	t.done.pressed.emit()
	h.picking.clear_path_targets()
	assert(w.mode == "pick" and undo.get_version() == saved_version)
	print("PASS an existing shared cage opens from Effects without changing its members or history")
	h.focus(a)
	await UI.frames(tree)
	c.show()
	c.assignment_toggle.button_pressed=true
	c.actions.soft.pressed.emit()
	await UI.frames(tree)
	var f=h.influences
	assert(w.mode=="fx" and f.art==a and h.workspace.desk.fx_mode==3)
	f.soft.materials.get_popup().id_pressed.emit(0)
	assert(f.soft.gravity.value==460 and f.soft.grab.button_pressed)
	undo.undo()
	assert(a.soft_settings.is_empty())
	undo.redo()
	f.soft.materials.get_popup().id_pressed.emit(2)
	assert(a.soft_settings[f.shape.svg_id].area>0.97)
	f.soft.pin.pressed.emit()
	assert(f.heat.channel=="physics" and f.heat.mode.selected==3 and f.heat.button.button_pressed)
	h.workspace.desk.change_part(3)
	print("PASS B05 Soft material one transaction and independent physics pin brush")
	c.refresh()
	find(c,"soft").select(0)
	assert(not t.remove.disabled)
	t.remove.pressed.emit()
	assert(a.soft_settings.is_empty())
	undo.undo()
	assert(not a.soft_settings.is_empty())
	undo.redo()
	assert(a.soft_settings.is_empty())
	t.done.pressed.emit()
	assert(w.mode=="pick" and a.document.shapes[0].point_ids==ids)
	print("PASS B01 explicit Soft route and reversible removal")
	h.focus(fig)
	await UI.frames(tree)
	var r=h.rig
	w.modes.chain.pressed.emit()
	R.drag(h,Vector2(100,100),Vector2(200,100))
	R.click(h,Vector2(300,100))
	R.key(canvas,KEY_ENTER)
	var b=r.bones()[0]
	var rest=b.rest
	w.modes.bind.pressed.emit()
	R.click(h,R.middle(r,b))
	assert(arts.all(func(n):return n.driver==b))
	undo.undo()
	assert(arts.all(func(n):return n.driver==null))
	undo.redo()
	assert(arts.all(func(n):return n.driver==b))
	print("PASS B02 single Undo/Redo for all nine bindings")
	c.show()
	await UI.frames(tree)
	var bone_item=t.tree.get_root().get_children()[-1].get_first_child()
	assert(bone_item.get_metadata(0)==b and bone_item.get_text(0)=="%s · 9 → 9 · +0.0°" % b.name,bone_item.get_text(0))
	bone_item.select(0)
	t.tree.item_activated.emit()
	w.refresh()
	assert(w.mode=="pose" and r.numeric_bone==b and h.chosen==fig)
	w.rig_angle.value=45
	w.rig_numeric.pressed.emit()
	assert(r.has_preview() and b.rest==rest)
	for n in arts:assert(absf(rad_to_deg(n.rotation)-45)<0.001)
	assert(not c.finish_context(false))
	assert(c.finish_context(true) and b.rest==rest and b.transform==rest)
	assert(arts.all(func(n):return absf(n.rotation)<0.001))
	print("PASS B02 skeleton selection, bind nine, FK 45, explicit cancel preserves rest")
	var file="res://tests/proof/RevisionB.tscn"
	EditorInterface.save_scene_as(file,false)
	var packed=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	for i in 2:
		var inst=packed.instantiate()
		var layer=inst.get_node(scene.get_path_to(a))
		assert(layer.driver==inst.get_node(scene.get_path_to(b)) and layer.document.shapes[0].point_ids==ids)
		assert(layer.warp.grid==warp.grid and layer.warp!=warp)
		inst.free()
	print("PASS B02 reopened native scene, two isolated rigs and Warp resources")
	var source=arts[5]
	var guide=arts[6]
	var links=preload("edit13_links_check.gd")
	h.focus(source)
	w.modes.nodes.pressed.emit()
	await UI.frames(tree)
	links.point_menu(h,1,30)
	var target=links.candidate(h.nodes,guide).points[1]
	var s=source.document.shapes[0]
	var g=guide.document.shapes[0]
	links.drag(canvas,h.nodes.matrix()*s.curve.get_point_position(1),target.point)
	assert(source.slide_guide==guide)
	assert(final_point(source,s).distance_to(final_point(guide,g))<0.01)
	for art in [guide,source]:
		w.choose("pick")
		h.focus(art)
		w.modes.warp.pressed.emit()
		wt.lock.button_pressed=false
		wt.handles.level.select(2)
		wt.handles.level.item_selected.emit(2)
		var center=wt.points()[4]
		D.drag(canvas,center,center+Vector2(12 if art==guide else -12,0))
		assert(art.warp.active)
	w.choose("pick")
	h.focus(source)
	await UI.frames(tree)
	c.show()
	c.refresh()
	var gap=final_point(source,s).distance_to(final_point(guide,g))
	assert(gap<0.01 and find(c,"slide").get_text(0).contains(c.ACTIVE),str(gap))
	print("PASS B04 separate Warp final anchor gap corrected · ",gap)

	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.ellipse.pressed.emit()
	var small=h.canvas_for(fig)*Vector2(333,245)
	D.drag(canvas,small,small+Vector2(14,14))
	var inner=h.chosen
	w.choose("pick")
	h.focus(arts[4])
	w.choose("patch")
	var patch=h.patch_tool
	links.pick_pair(patch.mask,inner)
	assert(patch.valid() and not patch.band.disabled)
	patch.band.button_pressed=true
	assert(not patch.band.button_pressed and arts[4].patch_rule.is_empty(),patch.hint.text)
	w.choose("pick")
	h.focus(inner)
	w.choose("patch")
	links.pick_pair(patch.mask,arts[4])
	patch.band.button_pressed=true
	assert(inner.patch_rule.band)
	undo.undo()
	assert(inner.patch_rule.is_empty())
	print("PASS B04 prevent a hole in Edit, allow full coverage, Undo")

	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.ellipse.pressed.emit()
	var start=h.canvas_for(fig)*Vector2(215,160)
	D.drag(canvas,start,start+Vector2(230,180))
	var art=h.chosen
	w.modes.warp.pressed.emit()
	var handles=wt.handles
	handles.level.select(1)
	handles.level.item_selected.emit(1)
	handles.strength.value=50
	handles.falloff.select(1)
	handles.radius.value=100
	wt.density(9)
	var center=wt.points()[40]
	D.drag(canvas,center,center+Vector2(4,0))
	var before=art.warp.grid.duplicate(true)
	var pts=wt.points()
	var extent=Rect2(pts[0],Vector2.ZERO)
	for v in pts:extent=extent.expand(v)
	var neighbor=1.0-pts[40].distance_to(pts[41])/maxf(extent.size.x,extent.size.y)
	handles.dx.value=2
	handles.move_button.pressed.emit()
	assert(absf(art.warp.grid.delta[40].x-before.delta[40].x-2)<0.001)
	assert(absf(art.warp.grid.delta[41].x-before.delta[41].x-neighbor)<0.001)
	undo.undo()
	assert(art.warp.grid==before)
	handles.strength.value=100
	handles.falloff.select(0)
	w.modes.weights.pressed.emit()
	await UI.frames(tree)
	var weights=h.weights
	weights.density.value=22
	weights.build(false)
	weights.cage_pose.button.button_pressed=true
	var mh=weights.cage_pose.handles
	mh.level.select(2)
	mh.level.item_selected.emit(2)
	mh.dy.value=2
	var skin=art.skin_data.duplicate(true)
	mh.move_button.pressed.emit()
	assert(art.skin_data.maps==skin.maps and art.skin_data.faces==skin.faces)
	for offset in art.skin_data.pose_offsets:assert(offset.distance_to(Vector2(0,2))<0.001)
	undo.undo()
	assert(art.skin_data==skin)
	print("PASS B03 numeric Warp with linear half-strength falloff, Mesh pose keeps faces and weights")

	w.choose("pick")
	h.focus(art)
	w.modes.surface.pressed.emit()
	var surf=h.surface
	surf.create()
	surf.amount.value=65
	surf.lighting.button_pressed=false
	var relief=art.relief.duplicate(true)
	surf.mesh.button_pressed=false
	surf.markers.button_pressed=false
	assert(art.relief==relief and art.surface_field().prepare(art))
	w.choose("warp")
	center=wt.points()[40]
	D.drag(canvas,center,center+Vector2(7,3))
	w.choose("surface")
	await UI.frames(tree)
	surf.rebind(true)
	assert(surf.preview_valid() and art.relief==relief and art.relief_preview.loop!=relief.loop)
	R.key(canvas,KEY_ESCAPE)
	assert(art.relief==relief and art.relief_preview.is_empty())
	w.choose("surface")
	surf.rebind(true)
	surf.accept.pressed.emit()
	assert(art.relief.loop!=relief.loop and not art.relief.light and art.relief.height==65)
	undo.undo()
	assert(art.relief==relief and art.relief_preview.is_empty())
	print("PASS B06 height overlay only, rebind after Warp, Escape, Apply and Undo")

	surf.rebind(true)
	assert(not c.finish_context(false) and surf.preview_valid())
	assert(c.finish_context(true) and art.relief_preview.is_empty() and art.relief==relief)
	c.show()
	await UI.frames(tree)
	c.refresh()
	find(c,"surface").select(0)
	assert(not t.remove.disabled)
	t.remove.pressed.emit()
	assert(art.relief.is_empty())
	undo.undo()
	assert(art.relief==relief)
	var single=art.warp
	c.refresh()
	find(c,"warp").select(0)
	assert(not t.remove.disabled)
	t.remove.pressed.emit()
	assert(art.warp==null and art.warp_space==null)
	undo.undo()
	assert(art.warp==single and art.warp_space!=null)
	verify_splits(art.warp)
	print("PASS B03 repeat Warp split cache matches marked paths after grid, gain and space changes")

	await check_links(h,fig,scene,undo)

static func move_frame(h,a,dx):
	var w=h.edit_screen
	w.choose("pick")
	h.focus(a)
	w.modes.warp.pressed.emit()
	var wt=h.warp_tool
	wt.lock.button_pressed=false
	wt.handles.level.select(2)
	wt.handles.level.item_selected.emit(2)
	var center=wt.points()[4]
	D.drag(w.canvas,center,center+Vector2(dx,0))
	assert(a.warp.active)

static func check_links(h,fig,scene,undo):
	var probe=preload("warp_links_b2_runtime.gd")
	var links=preload("edit13_links_check.gd")
	var w=h.edit_screen
	var canvas=w.canvas
	var sources=[]
	for i in 4:
		var pair=[]
		for j in 2:
			w.choose("pick")
			h.focus(fig)
			w.draw_buttons.ellipse.pressed.emit()
			var p=canvas.size*Vector2(0.57+j*0.17,0.13+i*0.19)
			D.drag(canvas,p,p+Vector2(65,52))
			pair.append(h.chosen)
		var a=pair[i%2]
		var b=pair[1-i%2]
		var s=a.document.shapes[0]
		var ids=s.point_ids.duplicate()
		move_frame(h,a,12)
		move_frame(h,b,12)
		w.choose("pick")
		h.focus(a)
		w.modes.nodes.pressed.emit()
		await UI.frames(h.get_tree())
		links.point_menu(h,1,30 if i<2 else 31)
		var candidate=links.candidate(h.nodes,b)
		var target=candidate.points[1].point if i<2 else candidate.path[5]
		links.drag(canvas,h.nodes.matrix()*s.curve.get_point_position(1),target)
		assert(a.slide_guide==b and probe.gap(a)<0.01,str([i,a.slide_guide,b]))
		undo.undo()
		assert(not a.effects.has("slide"))
		undo.redo()
		assert(a.slide_guide==b and probe.gap(a)<0.01)
		move_frame(h,b,-24)
		assert(probe.gap(a)<0.01,str([i,probe.gap(a)]))
		undo.undo()
		assert(probe.gap(a)<0.01)
		undo.redo()
		assert(probe.gap(a)<0.01 and s.point_ids==ids)
		if i>=2:
			w.choose("pick")
			h.focus(a)
			w.modes.nodes.pressed.emit()
			await UI.frames(h.get_tree())
			links.point_menu(h,1,33)
			await UI.frames(h.get_tree())
			var old=a.slide_position
			var dest=probe.anchor(b,2)
			links.drag(canvas,h.viewport_for(a)*probe.anchor(a,1),h.viewport_for(b)*dest)
			assert(absf(old-a.slide_position)>5 and probe.anchor(a,1).distance_to(dest)<0.01,str(["travel",old,a.slide_position]))
			undo.undo()
			assert(is_equal_approx(old,a.slide_position))
			undo.redo()
		sources.append(a)
		print("PASS B2 independent frames · case ",i," gap ",probe.gap(a))
	w.choose("pick")
	var file="res://tests/proof/WarpLinksB2.tscn"
	EditorInterface.save_scene_as(file,false)
	var inst=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	h.get_tree().root.add_child(inst)
	for a in sources:
		var copy=inst.get_node(scene.get_path_to(a))
		assert(copy.effects==a.effects and copy.warp!=a.warp and probe.gap(copy)<0.01)
	inst.free()
	print("PASS B2 reopened independent point and slide links")

static func verify_splits(warp):
	var origin=warp.grid.box.position
	var size=warp.grid.box.size
	var path=PackedVector2Array([origin-Vector2(7,3),origin+size,origin+Vector2(size.x,0),origin+size*0.5,origin])
	var probe=warp.duplicate(true)
	var xf=Transform2D.IDENTITY
	for n in [9,5,3]:
		var grid=warp.Cage.density(warp.grid,n)
		grid.smooth=true
		probe.grid=grid
		assert(probe.active and not probe.limited and probe.grid.smooth)
		for gain in [1.0,0.2,0.0,0.75]:
			var marks=range(path.size())
			var expected=probe.deform(path,marks,xf,{},gain)
			assert(probe.deform(path,null,xf,{},gain)==expected)
			assert(probe.deform(path,null,xf,{},gain)==expected)
		xf=Transform2D(0.13,Vector2(10,4))

static func final_point(a,s):
	var marks=[]
	var path=a.contour(s,marks)
	for i in marks.size():
		if absf(marks[i]-1.0)<0.00001:return a.global_transform*s.matrix*path[i]
	assert(false)
	return Vector2.INF
