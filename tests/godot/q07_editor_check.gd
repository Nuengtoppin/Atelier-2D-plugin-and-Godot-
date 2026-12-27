@tool
extends RefCounted

const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const D=preload("edit12_deform_check.gd")
const E=preload("edit14_surface_check.gd")
const Ink=preload("live_ink_check.gd")
const UI=preload("xy_pin_check.gd")
const Buttons=preload("effect_context_check.gd")
const H=preload("native_history_check_helper.gd")
const L=preload("res://addons/atelier/editor/localization.gd")
const T=preload("res://addons/atelier/editor/topology.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")
const Motion=preload("res://addons/atelier/runtime/line_motion.gd")
const Scene="res://tests/proof/Q07Ribbon.tscn"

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
	Buttons.press(f,L.t("Создать"))
	assert(f.mesh.button_pressed and cloth.surface_field().prepare(cloth))
	Buttons.choose(f.decals,E.find_decal(f,thread))
	assert(f.decal==thread)
	Buttons.press(f,L.t("Наложить"))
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
	D.drag(w.canvas,q,q+Vector2(7,0))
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
	R.drag(h,Vector2(174,309),Vector2(470,309))
	R.click(h,Vector2(786,309))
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
	D.drag(w.canvas,p,p+Vector2(12,-29))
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
	print("PASS Q07 shared folder Warp bends both layers, Surface follower updates without a second Warp")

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
	assert(root.get_child_count()==0 and w.active)
	w.create_figure.pressed.emit()
	await UI.frames(tree,5)
	var figure=h.rig.root
	c.fit_rect(Rect2(10,45,940,530))
	h.snap.magnet.button_pressed=false
	var paper=Ink.layer(h,"Paper")
	Ink.path(h,paper,"Paper",[[Vector2(0,0)],[Vector2(960,0)],[Vector2(960,640)],[Vector2(0,640)]],"f5ebd6",0,"f5ebd6")
	var cloth=Ink.layer(h,"Silk")
	var body=Ink.path(h,cloth,"Ribbon",[[Vector2(161,247)],[Vector2(445,223),Vector2(110,4)],[Vector2(832,238)],[Vector2(747,305)],[Vector2(835,381)],[Vector2(462,391),Vector2(-126,6)],[Vector2(161,368)]],"153c4c",4,"117776")
	var gold=Ink.thread(h,cloth,"Taper",[[Vector2(180,265)],[Vector2(419,245),Vector2(92,2)],[Vector2(600,265),Vector2(80,0)],[Vector2(757,261)]],"facc61",9,85)
	var styled=T.Contour.copy_shape(gold)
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
	tree.quit()
