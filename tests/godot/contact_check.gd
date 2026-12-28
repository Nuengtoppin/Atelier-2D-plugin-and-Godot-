@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Check=preload("workshop_check.gd")
const UI=preload("effect_context_check.gd")
const Links=preload("links_check.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Patch=preload("res://addons/atelier/runtime/autopatch.gd")

static func set_pair(f,source,target,enabled=true):
	f.paired.button_pressed=enabled
	f.source_mobility.value=source
	f.target_mobility.value=target
	UI.press(f.panel,LocaleText.t("Применить"))

static func nonzero(points):
	for p in points:
		if p.length()>0.0001:return true
	return false

static func check(host):
	var tree=host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 20:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	for i in 5:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	UI.choose(lib.source,0)
	lib.search.text="tie.svg"
	lib.search.text_changed.emit("tie.svg")
	var entry=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":entry=i
	assert(entry>=0)
	lib.list.select(entry)
	lib.insert.pressed.emit()
	for i in 4:await tree.process_frame
	var fig=root.get_node("Figure")
	var tie=fig.get_node("tie/Tie")
	var silk=tie.get_node("Blade/Silk")
	host.focus(tie)
	w.run("folder")
	var other=host.chosen
	l.run("line")
	var thread=host.chosen
	var xf=silk.get_viewport_transform()*silk.global_transform
	for p in [Vector2(205,32),Vector2(215,142),Vector2(218,265),Vector2(205,398)]:
		Check.click(host,xf*p)
	assert(UI.key(host,KEY_ENTER))
	var s=thread.document.shapes[0]
	var t=silk.document.shapes[0]
	var source_ids=s.point_ids.duplicate()
	var target_ids=t.point_ids.duplicate()
	var history=host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	host.focus(thread)
	w.run("nodes")
	var n=host.nodes
	Links.point_menu(host,n,1,32)
	assert(n.links.pending.mode==FX.ZONE)
	Links.drag(host,n.matrix()*s.curve.get_point_position(1),xf*Vector2(215,142))
	assert(thread.effects.slide.mode==FX.ZONE and not thread.effects.slide.get("paired",false))
	Links.point_menu(host,n,1,33)
	var f=host.influences
	assert(f.pair_bar.visible)
	set_pair(f,100,100)
	assert(thread.effects.slide.get("paired",false),f.hint.text)
	assert(thread.effects.slide.target_points==target_ids)
	var plan=FX.contact_plan(thread)
	assert(plan.warning=="" and not plan.contact and not nonzero(plan.target_delta))
	assert(FX.solve(thread,s,1).delta[1].is_zero_approx())
	var diag=host.effect_context
	diag.show()
	diag.refresh()
	assert(UI.diagnostic(diag,"slide").state==diag.QUIET and UI.diagnostic(diag,"slide").why.contains(LocaleText.pair("внутри зоны", "inside zone")))
	print("PASS diagnostics07 contact: valid inside-zone is quiet, not broken")
	print("PASS contact: actual UI pairing, source inside zone, zero correction both sides")
	w.run("nodes")
	var start=n.matrix()*s.curve.get_point_position(1)
	Links.drag(host,start,start+Vector2(-55,0))
	s=thread.document.shapes[0]
	plan=FX.contact_plan(thread)
	print("INFO plan ",plan.get("warning")," contact=",plan.get("contact")," source=",plan.get("source_shift"))
	assert(plan.warning=="" and plan.contact and plan.source_shift.length()>0.01 and nonzero(plan.target_delta),str(plan))
	var source_delta=thread.offsets(s)
	var target_delta=silk.offsets(t)
	assert(nonzero(source_delta) and nonzero(target_delta))
	var before_s=thread.contour(s)
	var before_t=silk.contour(t)
	var source_world=thread.global_transform*s.matrix*thread.anchors(s)[1]
	var target_world=silk.global_transform*t.matrix*before_t
	assert(FX.project(target_world,source_world,-1).point.distance_to(source_world)<0.01,"Both sides fail to touch")
	var va=thread.motion_version
	var vb=silk.motion_version
	for i in 12:
		if i%2==0:
			assert(silk.contour(t)==before_t and thread.contour(s)==before_s)
		else:
			assert(thread.contour(s)==before_s and silk.contour(t)==before_t)
	assert(thread.motion_version==va and silk.motion_version==vb)
	assert(s.point_ids==source_ids and t.point_ids==target_ids)
	print("PASS contact: actual knot pull makes both sides yield; repeated opposite query order no drift")
	Links.point_menu(host,n,1,33)
	set_pair(f,100,0)
	plan=FX.contact_plan(thread)
	assert(plan.warning=="" and plan.source_shift.length()>0.001 and not nonzero(plan.target_delta),str(plan))
	assert(not nonzero(silk.offsets(t)))
	set_pair(f,0,100)
	plan=FX.contact_plan(thread)
	assert(plan.warning=="" and plan.source_shift.is_zero_approx() and nonzero(plan.target_delta),str(plan))
	assert(thread.offsets(s)[1].is_zero_approx())
	set_pair(f,0,0)
	plan=FX.contact_plan(thread)
	assert(plan.warning=="" and plan.blocked and plan.source_shift.is_zero_approx() and not nonzero(plan.target_delta))
	set_pair(f,100,100)
	var saved=thread.effects.duplicate(true)
	history.undo()
	assert(thread.effects.slide.source_mobility==0 and thread.effects.slide.target_mobility==0)
	history.redo()
	assert(thread.effects==saved and FX.contact_plan(thread).contact)
	print("PASS contact: source zero, guide zero, both zero, independent controls + Undo/Redo")
	# Guide's own temperature map, created through actual brush, holds support.
	host.focus(silk)
	w.run("fx")
	f=host.influences
	f.heat.mode.select(3)
	f.heat.radius.value=30
	f.heat.button.button_pressed=true
	var ti=t.point_ids.find(FX.contact_plan(thread).support[0])
	var q=f.xf()*silk.anchors(t)[ti]
	UI.drag(host,q,q+Vector2(0,1))
	assert(not Heat.get_map(silk,t).is_empty())
	var held=FX.contact_plan(thread)
	assert(held.warning=="" and held.contact and not nonzero(held.target_delta) and held.source_shift.length()>0.001)
	f.heat.reset_button.pressed.emit()
	assert(Heat.get_map(silk,t).is_empty() and nonzero(FX.contact_plan(thread).target_delta))
	print("PASS contact: guide temperature/pin gesture holds target, reset restores both-side movement")
	# Live guide topology cannot be changed while bound; coordinates remain editable.
	w.run("nodes")
	var mid=n.matrix()*t.curve.get_point_position(1).lerp(t.curve.get_point_position(2),0.5)
	assert(Check.mouse(host,mid,MOUSE_BUTTON_RIGHT,true))
	assert(n.node_menu.get_item_index(3)>=0)
	n.node_menu.hide()
	n.node_menu.id_pressed.emit(3)
	assert(silk.document.shapes[0].point_ids==target_ids and n.info.text.contains(LocaleText.pair("парной зоны", "paired mode")))
	var path_before=FX.contact_plan(thread).path
	var knot=n.matrix()*t.curve.get_point_position(1)
	Links.drag(host,knot,knot+Vector2(3,0))
	t=silk.document.shapes[0]
	assert(FX.contact_plan(thread).warning=="" and FX.contact_plan(thread).path!=path_before)
	history.undo()
	t=silk.document.shapes[0]
	assert(FX.contact_plan(thread).path==path_before)
	print("PASS contact: target topology guarded; actual target-coordinate edit and undo invalidate pair snapshot")
	# A third artwork uses the moving target as AutoPatch mask.
	var cap=tie.get_node("Knot/Cap")
	var cs=cap.document.shapes[0]
	var c=host.effect_context
	UI.select_pair(host,c,cap,silk)
	UI.click_action(c,"patch")
	var pat=host.patch_tool
	assert(pat.ink==cap and pat.target==silk)
	var path=cap.contour(cs)
	var mask=Patch.mask_path(cap,cs,silk,t.svg_id)
	var hit=Vector2.INF
	for j in range(1,path.size()):
		var pt=path[j-1].lerp(path[j],0.5)
		if Geometry2D.is_point_in_polygon(pt,mask):
			hit=pt
			break
	assert(hit.is_finite())
	pat.brush.button_pressed=true
	pat.size.value=25
	UI.drag(host,pat.xf()*hit,pat.xf()*hit+Vector2(1,1))
	assert(cap.patch_rule.enabled and cap.patch_mask==silk)
	for i in 3:await tree.process_frame
	# A rendered patch already sampled its live plan. Legacy probes should
	# only build the inspection polygon when asked, once per changed pose.
	assert(cap._mask_pending)
	var old_stamp = cap.mask_stamp
	var old_mask = cap.mask_cache.duplicate()
	assert(not cap._mask_pending and not old_mask.is_empty())
	assert(cap.mask_cache == old_mask and old_mask == cap.mask_for(cs))
	host.focus(thread)
	w.run("nodes")
	start=n.matrix()*s.curve.get_point_position(1)
	Links.drag(host,start,start+Vector2(-3,0))
	s=thread.document.shapes[0]
	assert(FX.contact_plan(thread).warning=="")
	for i in 4:await tree.process_frame
	assert(cap.mask_stamp != old_stamp and cap._mask_pending)
	assert(cap.mask_cache != old_mask and cap.mask_cache == cap.mask_for(cs))
	assert(not cap._mask_pending)
	# Disabling pair removes target correction and invalidates dependent mask.
	Links.point_menu(host,n,1,33)
	var target_version=silk.motion_version
	old_stamp=cap.mask_stamp
	f.enabled.button_pressed=false
	UI.press(f.panel,LocaleText.t("Применить"))
	assert(not thread.effects.slide.enabled and not FX.has_contact(silk) and silk.motion_version>target_version)
	for i in 4:await tree.process_frame
	assert(cap.mask_stamp!=old_stamp)
	f.enabled.button_pressed=true
	UI.press(f.panel,LocaleText.t("Применить"))
	assert(thread.effects.slide.enabled and FX.contact_plan(thread).contact)
	print("PASS contact: actual third-party AutoPatch refreshes on target yielding and pair disable/reenable")
	# A real corrective key changes the pre-constraint source snapshot.
	host.focus(thread)
	w.run("keys")
	var k=host.keys
	UI.choose(k.source,k.source.item_count-1)
	k.title.text="Парная проверка"
	UI.press(k.panel,LocaleText.t("Назначить"))
	k.number.value=70
	var old_shift=FX.contact_plan(thread).source_shift
	UI.drag(host,UI.point(thread,1),UI.point(thread,1)+Vector2(-4,0))
	assert(k.keys().has(70))
	var keyed=FX.contact_plan(thread)
	assert(keyed.warning=="" and keyed.contact and not keyed.source_shift.is_equal_approx(old_shift))
	k.number.value=0
	assert(FX.contact_plan(thread).source_shift.is_equal_approx(old_shift))
	k.edit.button_pressed=false
	w.run("pick")
	print("PASS contact: real keyed source change invalidates both fields and neutral parameter restores original correction")
	# Adding unsupported target Warp safely removes paired correction; undo restores.
	host.focus(silk)
	c.show()
	c.refresh()
	UI.click_action(c,"warp")
	assert(silk.warp!=null and host.warp_tool.active)
	var points=host.warp_tool.points()
	UI.drag(host,points[points.size()/2],points[points.size()/2]+Vector2(3,0))
	assert(silk.has_warp())
	var conflict=FX.contact_plan(thread)
	assert(conflict.warning.contains("Warp") and not nonzero(silk.offsets(t)))
	w.run("pick")
	host.focus(thread)
	diag.show()
	diag.refresh()
	var warning=UI.diagnostic(diag,"slide")
	assert(warning.state==diag.WARN and warning.why.contains("Warp"))
	history.undo()
	assert(not silk.has_warp() and FX.contact_plan(thread).warning=="" and nonzero(FX.contact_plan(thread).target_delta))
	diag.refresh()
	assert(UI.diagnostic(diag,"slide").state==diag.ACTIVE and not UI.diagnostic(diag,"slide").why.contains(LocaleText.pair("отключите Warp", "disable Warp")))
	print("PASS diagnostics07 contact: actual incompatible Warp warning and undo restore active contact")
	print("PASS contact: unsupported subsequent Warp explicitly disables pair; undo restores it")
	saved=thread.effects.duplicate(true)
	w.run("pick")
	var pack=PackedScene.new()
	assert(pack.pack(root)==OK and ResourceSaver.save(pack,"res://tests/proof/ContactTieReopen.tscn")==OK)
	var expected=FileAccess.open("res://tests/proof/ContactExpected.bin",FileAccess.WRITE)
	expected.store_var([thread.contour(s),silk.contour(t)])
	expected.close()
	var copy=load("res://tests/proof/ContactTieReopen.tscn").instantiate()
	root.add_child(copy)
	var a=copy.get_node(root.get_path_to(thread))
	var b=copy.get_node(root.get_path_to(silk))
	assert(a.effects==saved and FX.contact_plan(a).contact)
	assert(a.contour(a.document.shapes[0])==thread.contour(s))
	assert(b.contour(b.document.shapes[0])==silk.contour(t))
	copy.free()
	print("PASS contact: source and target reopen with exact shared geometry")
	tree.quit()
