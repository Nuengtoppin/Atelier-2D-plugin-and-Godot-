@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const UI=preload("effect_context_check.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

static func point(g,a):
	var m=g.member(a)
	for p in g.xf(a,m.shape)*g.pre_anchors(a,m.shape):
		var info=g.hit(p)
		if not info.is_empty() and info.art==a:return p
	assert(false,"Could not hit "+str(a.name))
	return Vector2.INF

static func drag(c,p,q):
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,false)

static func snapshot(a):
	a.refresh_values()
	var s=a.document.shapes[0]
	return [a.contour(s),a.anchors(s),s.point_ids.duplicate(),a.parameter_value("warp",100)]

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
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
	var blade=tie.get_node("Blade")
	var knot=tie.get_node("Knot")
	var silk=blade.get_node("Silk")
	var cap=knot.get_node("Cap")
	var light=blade.get_node("Light")
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.09,0.93),0.0,Vector2(27,18)),"Transformed parent")
	c.fit()
	w.choose("chain")
	R.drag(h,Vector2(230,70),Vector2(230,145))
	R.click(h,Vector2(220,245))
	R.key(c,KEY_ENTER)
	assert(h.rig.bones().size()==2)
	var bone=h.rig.bones()[1]
	var rest=bone.rest
	w.choose("pick")
	h.focus(blade)
	w.choose("warp")
	var warp=h.warp_tool
	drag(c,warp.points()[4],warp.points()[4]+Vector2(5,-3))
	var grid=silk.warp.grid.duplicate(true)
	w.choose("pick")
	w.targets.select(4)
	w.targets.item_selected.emit(4)
	I.click(c,I.find_hit(h,silk))
	I.click(c,I.find_hit(h,cap),true)
	assert(h.picking.roots.size()==2 and h.picking.roots.has(blade) and h.picking.roots.has(knot))
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var docs=[silk.document,cap.document,light.document]
	w.actions_button.pressed.emit()
	var actions=h.workspace.layers
	assert(actions.context.visible and actions.commands.has("group_keys"))
	actions.context.id_pressed.emit(1000+actions.commands.find("group_keys"))
	actions.context.hide()
	var g=h.group_keys
	assert(w.mode=="group_keys" and g.panel.is_visible_in_tree() and g.members.size()==5)
	UI.choose(g.source,g.source.item_count-1)
	g.title.text="Изгиб галстука"
	g.begin_button.pressed.emit()
	assert(g.active and g.bone is Param.Shared and w.locked)
	var control=g.bone
	var token=g.token
	assert(w.modes.nodes.disabled and w.modes.pen.disabled and w.create_figure.disabled)
	var p=point(g,silk)
	drag(c,p,p+Vector2(6,3))
	assert(not g.pending() and control.value==0)
	g.pose_slider.value=60
	assert(control.value==60 and g.coordinate==60)
	var version=undo.get_version()
	var a_before=silk.parameters.duplicate(true)
	var b_before=cap.parameters.duplicate(true)
	p=point(g,silk)
	drag(c,p,p+Vector2(8,3))
	p=point(g,cap)
	drag(c,p,p+Vector2(-4,7))
	assert(g.drafts.has(silk) and g.drafts.has(cap))
	assert(silk.parameters==a_before and cap.parameters==b_before and undo.get_version()==version)
	var before_zoom=c.zoom
	c.zoom_at(c.size*0.5,1.15)
	assert(c.zoom>before_zoom and g.pending())
	for i in g.channel_target.item_count:
		if g.channel_target.get_item_metadata(i)==silk:UI.choose(g.channel_target,i);break
	for i in g.channel_kind.item_count:
		if g.channel_kind.get_item_metadata(i)=="warp":UI.choose(g.channel_kind,i);break
	assert(g.channel_value.editable)
	g.channel_value.value=63
	g.channel_apply.pressed.emit()
	assert(g.channel_drafts[silk].warp==63)
	var expected=[snapshot(silk),snapshot(cap)]
	g.commit_button.pressed.emit()
	assert(not g.pending() and undo.get_version()==version+1 and silk.parameters[token].tracks[silk.document.shapes[0].svg_id].has(60) and cap.parameters[token].tracks[cap.document.shapes[0].svg_id].has(60))
	assert(snapshot(silk)==expected[0] and snapshot(cap)==expected[1] and silk.warp.grid==grid)
	assert(silk.document==docs[0] and cap.document==docs[1] and bone.rest==rest)
	print("PASS Edit15: actual two-folder selection, protected zero, two curve drafts and Warp property one commit, original source unchanged")
	var committed=[silk.parameters.duplicate(true),cap.parameters.duplicate(true)]
	NativeHistory.run(w)
	assert(silk.parameters==a_before and cap.parameters==b_before and g.active)
	NativeHistory.run(w,true)
	assert(silk.parameters==committed[0] and cap.parameters==committed[1] and g.active and snapshot(silk)==expected[0] and snapshot(cap)==expected[1])
	print("PASS Edit15: group commit one Undo/Redo within group editing")
	p=point(g,silk)
	drag(c,p,p+Vector2(3,2))
	var draft=g.drafts[silk].duplicate()
	p=point(g,cap)
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true)
	I.motion(c,p+Vector2(3,4),MOUSE_BUTTON_MASK_LEFT)
	I.motion(c,p+Vector2(3,4),0)
	assert(g.pending() and not g.drafts.has(cap) and g.drafts[silk]==draft)
	var redo=InputEventKey.new()
	redo.pressed=true
	redo.ctrl_pressed=true
	redo.keycode=KEY_Y
	c._gui_input(redo)
	assert(g.pending() and g.drafts[silk]==draft)
	var saved_version=undo.get_version()
	w.choose("nodes")
	assert(g.active and not h.nodes.toggle.button_pressed and undo.get_version()==saved_version)
	g.discard_button.pressed.emit()
	assert(not g.pending() and silk.parameters==committed[0] and cap.parameters==committed[1])
	print("PASS Edit15: lost release preserves prior draft; rest editing blocked; explicit discard leaves saved keys")
	p=point(g,silk)
	drag(c,p,p+Vector2(5,-3))
	assert(g.pending() and not silk.preview_key.is_empty())
	EditorInterface.save_scene_as("res://tests/proof/Edit15KeysDraft.tscn",false)
	for i in 10:await tree.process_frame
	assert(not g.pending() and silk.preview_key.is_empty() and silk.parameters==committed[0] and cap.parameters==committed[1])
	if g.active:g.finish_button.pressed.emit()
	w.choose("pick")
	h.focus(silk)
	var desk=h.workspace.desk
	desk.show_dock()
	desk.refresh_shared()
	assert(desk.shared_widgets.has(control))
	var row=desk.shared_widgets[control]
	row[1].value=35
	assert(control.value==35)
	row[0].pressed.emit()
	assert(g.active and g.bone==control and g.members.size()==5)
	p=point(g,silk)
	drag(c,p,p+Vector2(4,2))
	assert(g.pending())
	cap.set_meta("_edit_lock_",true)
	h.sync()
	assert(not g.active and silk.preview_key.is_empty() and silk.parameters==committed[0])
	cap.remove_meta("_edit_lock_")
	h.sync()
	w.choose("pick")
	h.focus(silk)
	desk.refresh_shared()
	desk.shared_widgets[control][0].pressed.emit()
	assert(g.active)
	p=point(g,silk)
	drag(c,p,p+Vector2(3,2))
	assert(g.pending())
	EditorInterface.set_main_screen_editor("2D")
	for i in 6:await tree.process_frame
	assert(not g.active and silk.preview_key.is_empty() and silk.parameters==committed[0])
	EditorInterface.set_main_screen_editor("Edit")
	for i in 6:await tree.process_frame
	w.choose("pick")
	print("PASS Edit15: Save Scene As discards group draft; right dock adjusts/reopens same source; stale lock and screen switch cancel safely")
	h.focus(light)
	w.choose("keys")
	var k=h.keys
	assert(k.panel.is_visible_in_tree() and w.mode=="keys")
	UI.choose(k.source,k.list.find(bone))
	k.title.text="Наклон блика"
	UI.press(k.panel,LocaleText.t("Назначить"))
	assert(k.bound() and k.editing() and w.locked)
	k.number.value=25
	assert(is_equal_approx(Param.angle(bone),25.0) and bone.rest==rest)
	var shp=light.document.shapes[0]
	p=k.xf()*light.anchors(shp)[0]
	var version_key=undo.get_version()
	drag(c,p,p+Vector2(6,2))
	assert(k.keys().has(25) and undo.get_version()==version_key+1 and light.document==docs[2])
	var key_data=light.parameters.duplicate(true)
	NativeHistory.run(w)
	assert(not k.keys().has(25) and k.editing())
	NativeHistory.run(w,true)
	assert(light.parameters==key_data and k.editing() and bone.rest==rest)
	print("PASS Edit15: actual individual bone-angle autokey, Undo/Redo, rest and authored vector unchanged")
	k.slider.drag_started.emit()
	k.slider.value=35
	assert(k.scrub and Param.angle(bone)==35.0)
	EditorInterface.save_scene_as("res://tests/proof/Edit15KeysScrub.tscn",false)
	for i in 8:await tree.process_frame
	assert(not k.scrub and Param.angle(bone)==25.0 and light.parameters==key_data)
	if not k.editing():
		if h.workspace.key_held():w.resume_key_button.pressed.emit()
		else:w.choose("keys")
	assert(k.editing())
	p=k.xf()*light.anchors(shp)[0]
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true)
	I.motion(c,p+Vector2(3,4),MOUSE_BUTTON_MASK_LEFT)
	assert(not light.preview_key.is_empty())
	EditorInterface.save_scene_as("res://tests/proof/Edit15Keys.tscn",false)
	for i in 15:await tree.process_frame
	assert(light.preview_key.is_empty() and light.parameters==key_data)
	if h.keys.editing() or h.workspace.key_held():w.end_key_button.pressed.emit()
	w.choose("pick")
	h.focus(silk)
	desk.show_dock()
	desk.refresh_shared()
	assert(desk.shared_widgets.has(control))
	var cases={}
	for val in [0,30,60,-40]:
		desk.shared_widgets[control][1].value=val
		assert(control.value==val)
		var values={}
		for a in [silk,cap,light]:values[str(root.get_path_to(a))]=snapshot(a)
		cases[val]=values
	var file=FileAccess.open("res://tests/proof/Edit15Parity.bin",FileAccess.WRITE)
	file.store_var({"scene":"res://tests/proof/Edit15Keys.tscn","control":str(root.get_path_to(control)),"bone":str(root.get_path_to(bone)),"cases":cases})
	file.close()
	var copy=ResourceLoader.load("res://tests/proof/Edit15Keys.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(copy.get_node(str(root.get_path_to(light))).parameters==key_data and copy.get_node(str(root.get_path_to(silk))).parameters==committed[0])
	copy.free()
	print("PASS Edit15: real save cancels individual in-progress gesture, saved keys reopen, parity fixture captured at four values")
