@tool
extends RefCounted

const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const E=preload("edit14_surface_check.gd")
const Ink=preload("live_ink_check.gd")
const UI=preload("xy_pin_check.gd")
const Buttons=preload("effect_context_check.gd")
const Palette = preload("edit20_palette_check.gd")
const H=preload("native_history_check_helper.gd")
const L=preload("res://addons/atelier/editor/localization.gd")
const T=preload("res://addons/atelier/editor/topology.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")
const Motion=preload("res://addons/atelier/runtime/line_motion.gd")
const Game=preload("q07_runtime_check.gd")
const Scene=Game.SCENE

static func shot(h,name):
	if DisplayServer.get_name()=="headless":return
	await UI.frames(h.get_tree(),5)
	assert(h.get_tree().root.get_texture().get_image().save_png("res://tests/proof/Q07-"+name+".png")==OK)

static func path(a,i=0):
	var s=a.document.shapes[i]
	return a.global_transform*s.matrix*a.contour(s,[])

static func pose(h,bone,degrees):
	var w=h.edit_screen
	w.modes.pose.pressed.emit()
	R.bone(w,h.rig,bone)
	w.rig_angle.value=degrees
	w.rig_numeric.pressed.emit()
	assert(h.rig.has_preview())

static func select(h,a,which="pick"):
	h.edit_screen.choose("pick")
	h.focus(a)
	if which!="pick":h.edit_screen.modes[which].pressed.emit()

static func bind_surface(h,cloth,thread):
	select(h,cloth,"surface")
	var f=h.surface
	var w=h.edit_screen
	var s=cloth.document.shapes[0]
	assert(f.leader==cloth and f.shape==s,str(f.status.text))
	await Palette.frames(h.get_tree(),8)
	await Palette.click_button(h.get_tree(),f.create_button,w.toolbar_view.scroll)
	assert(f.mesh.button_pressed and cloth.surface_field().prepare(cloth))
	var tree = h.get_tree()
	var bar = w.toolbar_view
	var selected = E.find_decal(f, thread)
	await Palette.click_button(tree, bar.more)
	await Palette.click_button(tree, f.decals, bar.page_details[f])
	await Palette.select_item(tree, f.decals.get_popup(), selected)
	if bar.popup.visible:
		await Palette.menu_key(tree, KEY_ESCAPE)
	await UI.frames(tree, 5)
	assert(f.decals.selected == selected and not bar.popup.visible)
	assert(f.decal==thread)
	await Palette.more_action(h.get_tree(), w, f, L.t("Наложить"))
	assert(thread.surface_target==cloth and thread.has_surface())
	var line=path(thread)
	f.amount.value=64
	f.view.value=25
	f.pitch.value=-28
	var raised=path(thread)
	assert(line!=raised and cloth.relief.height==64)
	f.lighting.button_pressed=false
	assert(path(thread)==raised)
	f.lighting.button_pressed=true
	f.brush.button_pressed=true
	f.radius.value=52
	f.strength.value=48
	var field=cloth.surface_field()
	var q=f.xf()*field.field.map(Vector2(496,307))
	UI.drag(h.get_tree(),w.canvas.global_position+q,w.canvas.global_position+q+Vector2(7,0))
	assert(cloth.relief.stamps and path(thread)!=raised,f.status.text)
	await shot(h,"02-surface")
	f.brush.button_pressed=false
	f.amount.value=0
	f.view.value=0
	f.pitch.value=0
	select(h,cloth)
	print("PASS Q07 flat Ink, relief, two-axis tilt and local height brush move an attached vector stripe")

static func rig(h,figure,folder,pin):
	var w=h.edit_screen
	var r=h.rig
	select(h,figure,"chain")
	await UI.frames(h.get_tree(),3)
	var origin=w.canvas.global_position
	UI.drag(h.get_tree(),origin+r.canvas()*Vector2(174,309),origin+r.canvas()*Vector2(470,309))
	UI.click(h.get_tree(),origin+r.canvas()*Vector2(786,309))
	R.key(w.canvas,KEY_ENTER)
	var bones=r.bones()
	assert(bones.size()==2 and bones[1].get_parent()==bones[0])
	select(h,pin,"bind")
	R.click(h,R.middle(r,bones[0]))
	assert(pin.driver==bones[0] and not folder.driver)
	var anchor=path(pin)
	var rest=bones[0].rest
	pose(h,bones[0],13)
	await UI.frames(h.get_tree(),4)
	assert(path(pin)!=anchor and bones[0].rest==rest)
	w.rig_reset.pressed.emit()
	assert(path(pin)==anchor)
	select(h,pin,"weights")
	var wt=h.weights
	wt.build(true)
	assert(not pin.skin_data and pin.driver==bones[0] and wt.hint.text==L.t("Уберите жёсткую привязку или вложенную сетку перед назначением."),wt.hint.text)
	print("PASS Q07 native two-bone chain, rigid FK, reset and explained refusal to put a mesh over a rigid binding")
	return bones

static func mesh(h,folder,cloth,bones):
	var w=h.edit_screen
	var c=w.canvas
	select(h,folder,"weights")
	await UI.frames(h.get_tree(),4)
	var wt=h.weights
	assert(wt.target==folder and wt.bones.size()==2,str(wt.target))
	wt.density.value=11
	for i in 2:wt.pick.get_popup().set_item_checked(i,true)
	wt.build(true)
	assert(folder.field and folder.field.valid and folder.field.maps.size()==2,wt.hint.text)
	var data=folder.skin_data.duplicate(true)
	var x=wt.exact
	x.mode.button_pressed=true
	await UI.frames(h.get_tree(),3)
	var id=wt.active_id
	var other=folder.field.order.filter(func(k):return k!=id)[0]
	var points=folder.field.posed
	var p=0
	for i in points.size():
		if points[i].distance_to(Vector2(474,306))<points[p].distance_to(Vector2(474,306)):p=i
	var q=0
	for i in points.size():
		if points[i].distance_to(Vector2(517,350))<points[q].distance_to(Vector2(517,350)):q=i
	assert(p!=q and x.valid(wt))
	I.click(c,wt.xf()*points[p])
	I.click(c,wt.xf()*points[q],true)
	assert(x.selected.has(p) and x.selected.has(q) and x.selected.size()==2,str(x.selected))
	x.amount.value=43.5
	x.set_button.pressed.emit()
	for i in points.size():
		var a=folder.field.maps[id][i]
		var b=folder.field.maps[other][i]
		assert(is_equal_approx(a+b,1.0))
		if i in [p,q]:assert(is_equal_approx(a,0.435) and is_equal_approx(b,0.565))
		else:assert(a==data.maps[id][i])
	var edited=folder.skin_data.duplicate(true)
	assert(H.native(w) and folder.skin_data==data)
	assert(H.native(w,true) and folder.skin_data==edited)
	await shot(h,"03-weights")
	select(h,folder,"bind")
	R.click(h,R.middle(h.rig,bones[0]))
	assert(not folder.driver and folder.skin_data==edited and h.rig.hint.text==L.t("Сначала снимите сетку в панели «Веса»"),h.rig.hint.text)
	select(h,cloth)
	var flat=path(cloth)
	pose(h,bones[1],11)
	await UI.frames(h.get_tree(),3)
	assert(path(cloth)!=flat)
	w.rig_reset.pressed.emit()
	assert(path(cloth)==flat)
	print("PASS Q07 two-bone mesh, exact normalized weights on two vertices, native Undo/Redo, FK and reverse binding conflict")

static func warp(h,folder,cloth,hem,thread):
	var w=h.edit_screen
	var before=[path(cloth),path(hem),path(thread)]
	select(h,folder,"warp")
	await UI.frames(h.get_tree(),4)
	var wt=h.warp_tool
	assert(cloth.warp and cloth.warp==hem.warp and cloth.warp_space==folder and not thread.warp,wt.hint.text)
	var p=wt.points()[4]
	var old=cloth.warp.grid.duplicate(true)
	var tree=h.get_tree()
	var start=w.canvas.global_position+p
	UI.mouse(tree,start,true)
	var e=InputEventMouseMotion.new()
	e.position=start+Vector2(6,-15)
	e.global_position=e.position
	e.relative=e.position-start
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)
	assert(wt.index==4 and path(thread)!=before[2])
	await shot(h,"04-warp-held")
	# The final cursor sample can arrive only on button-up.
	var delta=Vector2(12,-29)
	UI.mouse(tree,start+delta,false)
	assert(wt.points()[4].distance_to(p+delta)<0.01,str([wt.points()[4]-p,delta]))
	assert(cloth.warp.grid!=old and not cloth.warp.limited)
	var now=[path(cloth),path(hem),path(thread)]
	for i in 3:assert(now[i]!=before[i],str(i))
	await shot(h,"04-warp")
	assert(h.effect_context.finish_context(false))
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(folder))
	history.undo()
	assert(cloth.warp.grid==old)
	history.redo()
	assert([path(cloth),path(hem),path(thread)]==now)
	print("PASS Q07 shared Warp follows the final release, both layers and Surface move together, Undo/Redo exact")

static func insert_at(h,a,i,j,t):
	select(h,a,"nodes")
	assert(h.picking.select_path_targets([h.picking.path_ref([a,i])]))
	assert(h.picking.path_primary().art==a and h.picking.path_primary().index==i)
	await UI.frames(h.get_tree(),5)
	var node=h.nodes
	assert(node.usable() and node.art==a and node.active==i)
	var s=a.document.shapes[i]
	var p=node.matrix()*s.curve.sample(j,t)
	assert(Rect2(Vector2.ZERO,h.edit_screen.canvas.size).has_point(p),str(p))
	UI.click(h.get_tree(),h.edit_screen.canvas.global_position+p,true)
	await UI.frames(h.get_tree(),4)
	var result=a.document.shapes[i]
	assert(result.curve.point_count==s.curve.point_count+1,node.info.text)
	return result

static func key_ribbon(h,figure,cloth,thread):
	var w=h.edit_screen
	select(h,cloth,"surface")
	var f=h.surface
	assert(f.leader==cloth and f.shape==cloth.document.shapes[0])
	f.amount.value=48
	f.view.value=22
	f.pitch.value=-16
	assert(cloth.relief.height==48 and cloth.relief.stamps)
	select(h,cloth)
	var axis=Ink.Param.Shared.new()
	axis.name="Wave"
	axis.parameter_title="Wave"
	axis.set_meta(Ink.Param.ID,"ribbon-wave")
	h.add_tree(figure,axis,"Wave")
	w.choose("nodes")
	assert(h.picking.select_path_targets([h.picking.path_ref([cloth,1])]))
	assert(h.picking.path_primary().art==cloth and h.picking.path_primary().index==1)
	await UI.frames(h.get_tree(),5)
	var key=h.line_keys
	var style=h.line_style
	style.open()
	style.show_page(3)
	await UI.frames(h.get_tree(),6)
	key.refresh()
	for i in key.picker.item_count:
		if key.picker.get_item_metadata(i)=="ribbon-wave":Buttons.choose(key.picker,i)
	assert(key.token()=="ribbon-wave" and key.art==cloth and key.path==cloth.document.shapes[1].svg_id)
	key.move(100)
	style.record()
	assert(key.arm.button_pressed,key.note.text)
	style.show_page(0)
	style.fields.width.value=15
	Buttons.choose(style.marker_list,1)
	style.fields.left.value=168
	style.fields.alpha.value=38
	await shot(h,"05-key")
	key.arm.button_pressed=false
	key.move(0)
	style.hide()
	var stripe=path(thread)
	for i in 2:
		var s=cloth.document.shapes[i]
		var delta={1:Vector2(-2,-18),2:Vector2(7,-6)} if i==0 else {1:Vector2(0,-16),2:Vector2(5,-9)}
		var params=cloth.PoseTangents.write(cloth,s,"ribbon-wave",100,delta,{})
		h.change(cloth,"parameters",cloth.parameters,params,"Shape key")
	axis.value=50
	cloth.refresh_values()
	var mid=cloth.styled_shape(cloth.document.shapes[1])
	assert(is_equal_approx(mid.width,12) and is_equal_approx(mid.line_style.profile[1].alpha,0.69))
	assert(path(thread)!=stripe)
	axis.value=0
	cloth.refresh_values()
	assert(path(thread)==stripe)
	print("PASS Q07 shared Wave drives both contour keys, projected stripe and animated width and opacity")
	return axis

static func compare_stripe(before,after):
	assert(before.size()==after.size())
	var error=0.0
	for i in before.size():error=maxf(error,before[i].distance_to(after[i]))
	return error

static func topology(h,cloth,thread,axis):
	var before=cloth.relief.duplicate(true)
	var params=cloth.parameters.duplicate(true)
	var stripe=path(thread)
	axis.value=100
	cloth.refresh_values()
	var posed=path(thread)
	axis.value=0
	cloth.refresh_values()
	var source=cloth.document.shapes[0]
	var result=await insert_at(h,cloth,0,1,0.37)
	var field=cloth.surface_field()
	assert(field.prepare(cloth) and cloth.relief.ids==result.point_ids,field.warning)
	assert(before.loop==cloth.relief.loop and before.controls==cloth.relief.controls and before.stamps==cloth.relief.stamps)
	var after=path(thread)
	var error=compare_stripe(stripe,after)
	axis.value=100
	cloth.refresh_values()
	error=maxf(error,compare_stripe(posed,path(thread)))
	axis.value=0
	cloth.refresh_values()
	assert(error<0.10,str(error))
	var binding=cloth.relief.duplicate(true)
	assert(binding.control_marks.size()==before.controls.size())
	var keys=cloth.parameters["ribbon-wave"].tracks[source.svg_id][100]
	assert(keys.size()==result.point_ids.size() and keys[3]==Vector2(7,-6))
	assert(H.native(h.edit_screen))
	assert(cloth.relief==before and cloth.document.shapes[0]==source and path(thread)==stripe and cloth.parameters==params)
	assert(H.native(h.edit_screen,true))
	assert(cloth.document.shapes[0]==result and path(thread)==after and cloth.relief==binding)
	await shot(h,"06-split")
	print("PASS Q07 double-click splits a keyed Surface edge, native Undo/Redo restores the binding and pose, max projection shift ",error)
	var s=cloth.document.shapes[1]
	var profile=s.line_style.profile
	var old_pin=profile[1]
	var d=P.arc(P.lengths(s),P.position(s,old_pin))
	var original=cloth.parameters.duplicate(true)
	var gold=await insert_at(h,cloth,1,1,0.35)
	var sample=gold.line_style.profile[1]
	assert(T.Contour.node_mode(gold,3)==0 and gold.line_style.end.cap=="taper")
	assert(sample.id==old_pin.id and sample.anchor==gold.point_ids[2])
	var mapped=P.arc(P.lengths(gold),P.position(gold,sample))
	assert(absf(d-mapped)<0.05,str([d,mapped]))
	var track=cloth.parameters["ribbon-wave"]
	var material=track.line_keys[gold.svg_id][100]
	var marker=material.line_style.profile[1]
	assert(marker.id==sample.id and marker.anchor==sample.anchor and is_equal_approx(marker.u,sample.u))
	assert(is_equal_approx(marker.left,1.68) and is_equal_approx(marker.alpha,0.38))
	assert(track.tracks[gold.svg_id][100].size()==gold.point_ids.size() and cloth.relief==binding)
	assert(H.native(h.edit_screen) and cloth.parameters==original and cloth.document.shapes[1]==s)
	assert(H.native(h.edit_screen,true) and cloth.document.shapes[1]==gold and cloth.parameters["ribbon-wave"]==track)
	print("PASS Q07 asymmetric taper and marker IDs, cusp, material length, width, opacity and shape keys survive subdivision")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,16)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	if root.scene_file_path==Scene:
		assert(Game.verify(root))
		var fig=root.get_node("Figure")
		var cloth=fig.get_node("Ribbon/Silk")
		var thread=fig.get_node("Thread")
		var binding=cloth.relief.duplicate(true)
		var rested=path(thread)
		c.fit_rect(Rect2(10,45,940,530))
		select(h,cloth)
		await shot(h,"08-reopen")
		print("PASS Q07 fresh editor restores original IDs, bindings, weights and keyed taper without a rebind")
		var split=await insert_at(h,cloth,0,3,0.46)
		assert(cloth.surface_field().prepare(cloth) and cloth.relief.ids==split.point_ids)
		assert(cloth.relief.controls==binding.controls and compare_stripe(rested,path(thread))<0.10)
		# This new point has inherited a nonzero animated displacement.
		# Removing that correction is explicitly blocked, and no Undo is consumed.
		h.nodes.erase_node()
		assert(cloth.document.shapes[0]==split and h.nodes.info.text==L.t("Узел участвует в ключе. Чтобы не потерять поправку, оставьте его."))
		assert(H.native(w) and cloth.relief==binding and rested==path(thread))
		print("PASS Q07 reopened Surface accepts another split, protects its animated point and undoes exactly")
		# The unkeyed closing segment can be subdivided and recombined.
		var original=cloth.document.shapes[0]
		var ending=await insert_at(h,cloth,0,T.Heat.count(original)-1,0.42)
		assert(cloth.relief.ids==ending.point_ids and cloth.surface_field().prepare(cloth))
		h.nodes.erase_node()
		assert(cloth.document.shapes[0].point_ids==original.point_ids and cloth.relief.ids==binding.ids,h.nodes.info.text)
		assert(cloth.surface_field().prepare(cloth) and compare_stripe(rested,path(thread))<0.10)
		assert(H.native(w) and cloth.document.shapes[0]==ending)
		assert(H.native(w) and cloth.document.shapes[0]==original and cloth.relief==binding)
		var changed=T.Contour.copy_shape(original)
		changed.point_ids[1]=changed.new_point_id()
		var reason=T.new().commit(h,cloth,changed,"Unmapped point")
		assert(reason!="" and cloth.document.shapes[0]==original and cloth.relief==binding)
		print("PASS Q07 closing edge split and removal restore material coordinates, unsupported replacement is rejected")
		tree.quit()
		return
	assert(root.get_child_count()==0 and w.active)
	w.create_figure.pressed.emit()
	await UI.frames(tree,5)
	var figure=h.rig.root
	c.fit_rect(Rect2(10,45,940,530))
	h.snap.magnet.button_pressed=false
	var paper=Ink.layer(h,"Paper")
	# Fit complete paper, including all four corners, before the tighter art view.
	# Ruler guards correctly reject any off-canvas anchor presses.
	c.fit_rect(Rect2(0,0,960,640))
	for v in [Vector2.ZERO,Vector2(960,0),Vector2(960,640),Vector2(0,640)]:
		assert(c.drawable_rect().has_point(h.canvas_for(paper)*v))
	var sheet=Ink.path(h,paper,"Paper",[[Vector2(0,0)],[Vector2(960,0)],[Vector2(960,640)],[Vector2(0,640)]],"f5ebd6",0,"f5ebd6")
	assert(sheet!=null and paper.document.shapes.size()==1 and T.Contour.count(sheet)==4 and sheet.closed)
	c.fit_rect(Rect2(10,45,940,530))
	var cloth=Ink.layer(h,"Silk")
	var body=Ink.path(h,cloth,"Ribbon",[[Vector2(161,247)],[Vector2(445,223),Vector2(110,4)],[Vector2(832,238)],[Vector2(747,305)],[Vector2(835,381)],[Vector2(462,391),Vector2(-126,6)],[Vector2(161,368)]],"153c4c",4,"117776")
	var gold=Ink.thread(h,cloth,"Taper",[[Vector2(180,265)],[Vector2(419,245),Vector2(92,2)],[Vector2(600,265),Vector2(80,0)],[Vector2(757,261)]],"facc61",9,85)
	var styled=T.Contour.copy_shape(gold)
	T.Contour.set_mode(styled,2,0)
	styled.line_style.profile=[P.new_pin(gold,0.6,Vector3(0.7,1.35,0.85)),P.new_pin(gold,1.62,Vector3(1.38,1.13,1.0))]
	assert(T.new().commit(h,cloth,styled,"Uneven width")=="")
	var hem=Ink.layer(h,"Hem")
	Ink.thread(h,hem,"Hem",[[Vector2(190,348)],[Vector2(432,367),Vector2(119,1)],[Vector2(751,355)]],"63cdc3",13,125)
	var thread=Ink.layer(h,"Thread")
	Ink.thread(h,thread,"Surface ink",[[Vector2(198,312)],[Vector2(323,295),Vector2(45,-25)],[Vector2(470,310),Vector2(55,20)],[Vector2(631,291),Vector2(50,-28)],[Vector2(716,300)]],"ffdda2",10,59)
	var pin=Ink.layer(h,"Clasp")
	for i in 8:
		var arm=Vector2(0,-95).rotated(TAU*i/8.0)
		Ink.leaf(h,pin,"Petal "+str(i),Vector2(174,309),Vector2(174,309)+arm,24,"c85236" if i%2 else "ef854b")
	Ink.path(h,pin,"Amber",[[Vector2(174,280),Vector2(17,0)],[Vector2(203,309),Vector2(0,17)],[Vector2(174,338),Vector2(-17,0)],[Vector2(145,309),Vector2(0,-17)]],"763627",4,"ffcd60")
	select(h,cloth)
	assert(h.tree_tools.relocate_layers([cloth,hem],null,true),h.workspace.layers.status.text)
	var folder=cloth.get_parent()
	assert(folder==hem.get_parent() and folder!=figure and thread.get_parent()==figure)
	folder.name="Ribbon"
	await UI.frames(tree,5)
	await shot(h,"01-drawing")
	print("PASS Q07 Pen starts a layered ribbon with body, profiled taper, hem, gold thread and rigid clasp")
	await bind_surface(h,cloth,thread)
	var bones=await rig(h,figure,folder,pin)
	await mesh(h,folder,cloth,bones)
	await warp(h,folder,cloth,hem,thread)
	var axis=await key_ribbon(h,figure,cloth,thread)
	await topology(h,cloth,thread,axis)
	select(h,cloth)
	var file=FileAccess.open(Game.IDS,FileAccess.WRITE)
	file.store_var(Game.identity(root))
	file.close()
	EditorInterface.save_scene_as(Scene,false)
	await UI.frames(tree,10)
	assert(ResourceLoader.exists(Scene))
	assert(Game.verify(root))
	await shot(h,"07-saved")
	print("PASS Q07 save preserves all paths, controls, exact weights and keys")
	tree.quit()
