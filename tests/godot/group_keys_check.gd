@tool
extends RefCounted

const Art=preload("res://addons/atelier/runtime/art.gd")
const Contour=preload("res://addons/atelier/editor/contour.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

static func mouse(host,p,pressed):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	return host._forward_canvas_gui_input(e)

static func motion(host,p):
	var e=InputEventMouseMotion.new()
	e.position=p
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	return host._forward_canvas_gui_input(e)

static func key(host,code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	return host._forward_canvas_gui_input(e)

static func draw(host,a,p,d):
	var g=host.group_keys
	var s=a.document.shapes[0]
	var t=g.xf(a,s)
	var start=t*a.anchors(s)[p]
	var finish=start+t.basis_xform(d)
	assert(mouse(host,start,true))
	assert(motion(host,finish))
	assert(mouse(host,finish,false))

static func add_art(host,parent,name,pos):
	var a=host.item(name,null,true)
	var s=Contour.fresh({})
	s.fill=Color("74b9ec")
	s.stroke=Color("18394f")
	s.width=3.0
	for p in [Vector2(0,0),Vector2(90,0),Vector2(90,60),Vector2(0,60)]:s.curve.add_point(p)
	Contour.connect_ends(s)
	s.ensure_ids()
	a.document=Contour.replace({},s)
	a.position=pos
	host.add_tree(parent,a,"Тестовый рисунок")
	return a

static func snapshot(a):
	var s=a.document.shapes[0]
	return [a.anchors(s),a.contour(s),s.point_ids.duplicate(),a.global_transform]

static func matches(a,b):
	if a[2]!=b[2] or not a[3].is_equal_approx(b[3]):return false
	for k in 2:
		if a[k].size()!=b[k].size():return false
		for i in a[k].size():
			if not a[k][i].is_equal_approx(b[k][i]):return false
	return true

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for f in 25:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	assert(w.desk.dock.default_slot==EditorDock.DOCK_SLOT_RIGHT_UL)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn")
	host.new_group()
	var figure=host.chosen
	assert(figure.has_meta("atelier_group"))
	host.rig.add_link(Vector2(0,0),Vector2(100,0))
	host.rig.select(host.rig.OFF)
	var b=host.rig.bones()[0]
	var a=add_art(host,figure,"PetalA",Vector2(155,95))
	var c=add_art(host,figure,"PetalB",Vector2(330,120))
	c.rotation=0.25
	c.scale=Vector2(1.3,0.8)
	host.change(c,"driver",null,b,"Жёсткая привязка тестового рисунка")
	var sa=a.document.shapes[0]
	var sc=c.document.shapes[0]
	var base_a=sa.curve.get_point_position(0)
	var base_c=sc.curve.get_point_position(1)
	var base_doc_a=a.document.duplicate(true)
	var base_doc_c=c.document.duplicate(true)
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(figure)
	w.layers.run("group_keys")
	var g=host.group_keys
	assert(g.panel.is_visible_in_tree() and g.members.size()==2)
	assert(g.begin())
	assert(g.active and a.parameters.has(g.token) and c.parameters.has(g.token))
	var id=g.token
	assert(b.get_meta(Param.ID)==id)
	assert(g.set_pose(45))
	host.snap.magnet.button_pressed=true
	host.snap.grid=true
	host.snap.grid_step.value=20
	host.snap.radius.value=48
	var before=a.parameters.duplicate(true)
	var before2=c.parameters.duplicate(true)
	draw(host,a,0,Vector2(16,-9))
	draw(host,c,1,Vector2(18,12))
	assert(g.drafts.size()==2 and a.preview_key.id==id and c.preview_key.id==id)
	assert(a.parameters==before and c.parameters==before2)
	assert(a.document==base_doc_a and c.document==base_doc_c)
	assert(a.anchors(sa)[0].is_equal_approx(base_a+Vector2(16,-9)))
	assert(c.anchors(sc)[1].is_equal_approx(base_c+Vector2(18,12)))
	assert(a.anchors(sa)[-1].is_equal_approx(a.anchors(sa)[0]))
	host.focus(c)
	assert(g.active and g.drafts.size()==2)
	host.hide_bottom_panel()
	assert(g.active and g.drafts.size()==2)
	w.layers.run("group_keys")
	assert(g.panel.is_visible_in_tree() and g.drafts.size()==2)
	var stable=a.anchors(sa)
	assert(not g.set_pose(90) and g.coordinate==45)
	w.run("nodes")
	assert(g.active and not host.nodes.toggle.button_pressed)
	print("PASS group keys: shared source, two actual canvas drags, staged previews, intact source and guarded angle/tools")
	assert(host.snap.magnet.button_pressed and not host.snap.marker.is_finite())
	# Simulate delayed callbacks retaining the previous individual Art/shape.
	var old_width=sc.width
	var old_fill=sc.fill
	host.pen.load_style(sc)
	host.pen.width.set_value_no_signal(old_width+7)
	host.pen._style()
	host.pen.style_toggle(true,false)
	w.layers.toggle_fill()
	var n=Contour.copy_shape(sa)
	n.width=50
	var why=preload("res://addons/atelier/editor/topology.gd").new().commit(host,a,n,"Запоздалый вызов")
	assert(why!="" and sc.width==old_width and sc.fill==old_fill and a.document.shapes[0]==sa and c.document.shapes[0]==sc)
	var key_ui=host.keys
	var old=[key_ui.art,key_ui.bone,key_ui.shape,key_ui.id]
	key_ui.art=a
	key_ui.bone=b
	key_ui.shape=sa
	key_ui.id=id
	key_ui.assign()
	key_ui.record({0:Vector2(333,333)})
	key_ui.set_angle(90)
	key_ui.move_key(45,90)
	key_ui.cancel()
	key_ui.art=old[0]
	key_ui.bone=old[1]
	key_ui.shape=old[2]
	key_ui.id=old[3]
	host.change(b,"rotation",b.rotation,0.0,"Запоздалый поворот")
	w.run("pen")
	w.desk.activate("keys")
	w.run("weights")
	host.rig.select(host.rig.JOINT)
	assert(g.active and g.coordinate==45 and Param.angle(b)==45 and g.drafts.size()==2)
	assert(not host.pen.enabled.button_pressed and not host.keys.editing() and host.rig.mode.selected==host.rig.OFF)
	assert(a.parameters==before and c.parameters==before2 and a.preview_key.id==id and c.preview_key.id==id)
	assert(a.document==base_doc_a and c.document==base_doc_c)
	assert(a.anchors(sa)==stable)
	print("PASS combined: magnet enabled never snaps group correction; stale style/pen/topology/key/transform/rig callbacks blocked, context stays")
	# The current drag can be cancelled without losing previous members.
	var p=g.xf(a,sa)*a.anchors(sa)[2]
	assert(mouse(host,p,true))
	assert(motion(host,p+Vector2(30,0)))
	assert(key(host,KEY_ESCAPE))
	assert(g.drafts.size()==2 and a.anchors(sa)==stable)
	print("PASS group keys: Esc cancels only latest gesture")
	var ref_a=snapshot(a)
	var ref_c=snapshot(c)
	assert(g.commit())
	assert(g.drafts.is_empty() and a.preview_key.is_empty() and c.preview_key.is_empty())
	assert(a.parameters[id].tracks[sa.svg_id].has(45) and c.parameters[id].tracks[sc.svg_id].has(45))
	assert(snapshot(a)==ref_a and snapshot(c)==ref_c)
	assert(a.document==base_doc_a and c.document==base_doc_c)
	history.undo()
	assert(a.parameters==before and c.parameters==before2 and g.active)
	history.redo()
	assert(snapshot(a)==ref_a and snapshot(c)==ref_c and g.active)
	print("PASS group keys: single Undo/Redo restores both curves, preview equals committed contour")
	# Cancel a new draft and verify both stored parameters and base are preserved.
	var committed=a.parameters.duplicate(true)
	draw(host,a,1,Vector2(8,5))
	assert(key(host,KEY_ESCAPE))
	assert(a.parameters==committed and g.drafts.is_empty() and a.preview_key.is_empty())
	assert(snapshot(a)==ref_a)
	print("PASS group keys: discard entire staged pose preserves recorded data")
	# Sample the actual renderer path over signed angle branches in editor.
	var cases={}
	for x in [-45,0,22,45,90]:
		assert(g.set_pose(x))
		var aa=a.anchors(sa)[0]
		var cc=c.anchors(sc)[1]
		var k=clampf(float(x)/45,0,1)
		assert(aa.is_equal_approx(base_a+Vector2(16,-9)*k))
		assert(cc.is_equal_approx(base_c+Vector2(18,12)*k))
		cases[x]=[snapshot(a),snapshot(c)]
	assert(g.set_pose(45))
	g.finish()
	assert(not g.active)
	var pscene=PackedScene.new()
	assert(pscene.pack(root)==OK)
	assert(ResourceSaver.save(pscene,"res://tests/proof/GroupKeysReopen.tscn")==OK)
	var file=FileAccess.open("res://tests/proof/GroupKeysParity.bin",FileAccess.WRITE)
	file.store_var({"cases":cases,"id":id,"paths":[str(root.get_path_to(a)),str(root.get_path_to(c)),str(root.get_path_to(b))]})
	file.close()
	print("PASS group keys: signed interpolation, closed contours, authored scene saved with stable IDs")
	# Fresh editor scene reopen, exact data and no draft.
	EditorInterface.open_scene_from_path("res://tests/proof/GroupKeysReopen.tscn")
	for f in 12:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path=="res://tests/proof/GroupKeysReopen.tscn")
	var ra=reopened.get_node(str(root.get_path_to(a))) if is_instance_valid(root) and is_instance_valid(a) else reopened.get_node("Figure/PetalA")
	var rc=reopened.get_node("Figure/PetalB")
	var rb=reopened.get_node("Figure/Skeleton2D/Bone_1")
	assert(rb.get_meta(Param.ID)==id and ra.preview_key.is_empty() and rc.preview_key.is_empty() and rc.driver==rb)
	assert(matches(snapshot(ra),ref_a) and matches(snapshot(rc),ref_c))
	print("PASS group keys: reopened editor scene retains both samples and exact 45 degree contour")
	# Protection at start and stale topology during pending session.
	host.focus(ra.figure)
	rc.set_meta("_edit_lock_",true)
	w.layers.run("group_keys")
	assert(not g.begin() and not g.active)
	rc.remove_meta("_edit_lock_")
	w.layers.run("group_keys")
	assert(g.begin() and g.coordinate==45)
	draw(host,ra,1,Vector2(6,5))
	assert(not g.drafts.is_empty())
	var old_id=ra.document.shapes[0].point_ids[1]
	ra.document.shapes[0].point_ids[1]="changed-id-same-count"
	assert(not g.commit() and not g.active and ra.preview_key.is_empty())
	ra.document.shapes[0].point_ids[1]=old_id
	assert(snapshot(ra)==ref_a)
	print("PASS group keys: inherited protection and same-count point-ID mutation reject stale commit")
	# Switching scene clears a draft, no source changes.
	host.focus(ra.figure)
	w.layers.run("group_keys")
	assert(g.begin())
	draw(host,ra,1,Vector2(4,3))
	assert(g.drafts.size()==1)
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for f in 10:await tree.process_frame
	assert(not g.active and g.drafts.is_empty())
	print("PASS group keys: scene switch drops transient draft")
	tree.quit(0)
