@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Check=preload("workshop_check.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Patch=preload("res://addons/atelier/runtime/autopatch.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

static func press(parent,text):
	for n in parent.find_children("*","Button",true,false):
		if n.text==text:
			assert(not n.disabled,"Disabled: "+text)
			n.pressed.emit()
			return
	assert(false,"Missing: "+text)

static func choose(p,i):
	assert(i>=0)
	p.select(i)
	p.item_selected.emit(i)

static func index_of(p,a):
	for i in p.item_count:
		if p.get_item_metadata(i)==a:return i
	return -1

static func button_data(c,action):
	for i in c.data.size():
		if c.data[i].action==action:return c.widgets[i]
	return null

static func diagnostic(c,action):
	for r in c.data:
		if r.action==action:return r
	return {}

static func click_action(c,action):
	assert(c.actions.has(action) and not c.actions[action].disabled,"Disabled context action "+action+": "+c.notice.text)
	c.actions[action].pressed.emit()

static func point(a,index):
	var s=a.document.shapes[0]
	return a.get_viewport_transform()*a.global_transform*s.matrix*a.anchors(s)[index]

static func drag(host,a,b):
	assert(Check.mouse(host,a,MOUSE_BUTTON_LEFT,true))
	var e=InputEventMouseMotion.new()
	e.position=b
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(e))
	assert(Check.mouse(host,b,MOUSE_BUTTON_LEFT,false))

static func key(host,code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	return host._forward_canvas_gui_input(e)

static func select_pair(host,c,a,b):
	host.workspace.run("pick")
	host.picking.select_nodes([a,b])
	c.show()
	c.refresh()
	choose(c.art_pick,index_of(c.art_pick,a))
	assert(c.art==a)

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
	choose(lib.source,0)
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
	var blade=tie.get_node("Blade")
	var silk=blade.get_node("Silk")
	var edge=tie.get_node("Knot/Edge")
	var c=host.effect_context
	w.run("pick")
	host.focus(tie)
	c.menu_button.pressed.emit()
	c.refresh()
	assert(c.scope.size()==5 and c.art_pick.item_count==5)
	assert(c.assignment_toggle and not c.assignment_toggle.button_pressed)
	c.assignment_toggle.button_pressed=true
	assert(c.actions.mesh.get_parent().visible)
	c.assignment_toggle.button_pressed=false
	assert(not c.actions.mesh.get_parent().visible)
	var before_selection=EditorInterface.get_selection().get_selected_nodes()
	choose(c.art_pick,index_of(c.art_pick,silk))
	assert(c.art==silk and EditorInterface.get_selection().get_selected_nodes()==before_selection and c.data.is_empty())
	host.focus(silk)
	c.dock.close()
	for i in 3:await tree.process_frame
	assert(not c.dock.is_visible_in_tree())
	var old_mode=host.picking.mode
	assert(Check.mouse(host,point(silk,2),MOUSE_BUTTON_RIGHT,true))
	var menu_id=1000+l.commands.find("effects_context")
	assert(menu_id>=1000 and not l.context.is_item_disabled(l.context.get_item_index(menu_id)))
	l.context.hide()
	l.context.id_pressed.emit(menu_id)
	for i in 3:await tree.process_frame
	c.refresh()
	assert(c.dock.is_visible_in_tree() and c.art is Art and host.picking.mode==old_mode and host.chosen==silk)
	print("PASS effects: one tie imported by Library; actual RMB opens context and inspecting a group member does not change scene selection")

	host.focus(tie)
	w.run("folder")
	var other=host.chosen
	l.run("line")
	var thread=host.chosen
	var xf=silk.get_viewport_transform()*silk.global_transform
	for p in [Vector2(205,32),Vector2(215,142),Vector2(218,265),Vector2(205,398)]:
		Check.click(host,xf*p)
	assert(key(host,KEY_ENTER))
	var s=thread.document.shapes[0]
	assert(not s.closed and thread.figure==silk.figure and thread.get_parent()==other)
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(thread)
	c.show()
	click_action(c,"keys")
	var k=host.keys
	choose(k.source,k.source.item_count-1)
	k.title.text="Подъём нити"
	press(k.panel,LocaleText.t("Назначить"))
	k.number.value=70
	drag(host,point(thread,0),point(thread,0)+Vector2(12,-5))
	assert(k.keys().has(70))
	c.show()
	c.refresh()
	assert(c.actions.patch.disabled and c.reason().contains(LocaleText.pair("поза", "pose")))
	assert(c.notice.visible and c.notice.text.contains(LocaleText.pair("чтения", "read-only")))
	k.edit.button_pressed=false
	w.run("pick")

	select_pair(host,c,thread,edge)
	var old=thread.effects.duplicate(true)
	assert(c.actions.joins.disabled)
	click_action(c,"slide")
	var f=host.influences
	assert(f.art==thread and f.shape==s and f.guide.get_item_metadata(f.guide.selected)[0]==edge and thread.effects==old)
	f.mode.select(1)
	press(f.panel,LocaleText.t("Назначить шов"))
	assert(thread.slide_guide==edge and thread.effects.slide.source==s.svg_id and thread.effects.slide.anchor_id==s.point_ids[0])
	# Interrupted live scrub must restore the prior raw value, not leak a pose
	# outside Undo. Lock is a real layer-tree action, no forged final state.
	c.refresh()
	assert(button_data(c,"slide")!=null)
	var start_raw=thread.slide_position
	f.travel.drag_started.emit()
	f.travel.value=65
	assert(thread.slide_position!=start_raw and f.scrub)
	var scrub_card=button_data(c,"slide")
	var scrub_epoch=c.row_epoch
	c.on_art_draw()
	c.poll()
	assert(diagnostic(c,"slide").detail.contains("65.0%") and c.row_epoch==scrub_epoch and button_data(c,"slide")==scrub_card)
	l.refresh()
	l.list.button_clicked.emit(l.items[thread],1,1,MOUSE_BUTTON_LEFT)
	f.stop()
	assert(is_equal_approx(thread.slide_position,start_raw) and l.protected(thread))
	history.undo()
	assert(not l.protected(thread))
	host.focus(thread)
	c.show()
	c.refresh()
	click_action(c,"slide")
	var start=thread.anchors(s)[0]
	f.travel.value=80
	assert(not thread.anchors(s)[0].is_equal_approx(start))
	history.undo()
	assert(thread.anchors(s)[0].is_equal_approx(start))
	c.show()
	c.refresh()
	assert(c.assigned_indices()==[0] and button_data(c,"slide")!=null)
	# External malformed ID fixture only: never a user-authored final scene.
	var ids=s.point_ids.duplicate()
	s.point_ids=PackedStringArray()
	c.refresh()
	assert(c.assigned_indices().is_empty())
	s.point_ids=ids
	c.refresh()
	print("PASS effects: explicit two-Art context picks cross-folder guide; only confirm creates slide, travel moves endpoint, undo; true assignment ring index")
	# The key and the slide both affect this point. Use the existing priority
	# controls exposed by the context, not a crafted effect dictionary.
	assert(button_data(c,"fx")!=null and not Art.FX.solve(thread,s,0).blocked)
	button_data(c,"fx").pressed.emit()
	assert(f.token==Art.Param.MANUAL)
	f.priority.value=80
	f.blend.select(1)
	press(f.panel,LocaleText.t("Применить"))
	assert(Art.FX.solve(thread,s,0).blocked)
	c.show()
	c.refresh()
	assert(c.trace.text.contains(LocaleText.t("уступил")) or c.trace.text.contains(LocaleText.pair("уступ", "overrid")))
	var blocked=diagnostic(c,"slide")
	assert(blocked.state==c.LIMITED and blocked.why.contains(LocaleText.pair("приоритет", "priority")))
	assert(diagnostic(c,"fx").state==c.ACTIVE)
	var live_card=button_data(c,"slide")
	var live_epoch=c.row_epoch
	# Live refresh changes diagnostics in place rather than replacing cards.
	c.on_art_draw()
	c.poll()
	assert(c.row_epoch==live_epoch and button_data(c,"slide")==live_card)
	press(c.rows,LocaleText.t("Приоритет и сила"))
	assert(f.token==Art.FX.SEAM)
	f.priority.value=90
	press(f.panel,LocaleText.t("Применить"))
	assert(not Art.FX.solve(thread,s,0).blocked)
	c.show()
	c.refresh()
	assert(diagnostic(c,"slide").state in [c.ACTIVE,c.QUIET] and diagnostic(c,"slide").why!="")
	# Disabled and zero strength are different states. Use existing controls,
	# and restore the authored rule through Undo.
	press(c.rows,LocaleText.t("Приоритет и сила"))
	f.enabled.button_pressed=false
	press(f.panel,LocaleText.t("Применить"))
	c.refresh()
	assert(diagnostic(c,"slide").state==c.OFF)
	history.undo()
	assert(thread.effects.slide.enabled)
	press(c.rows,LocaleText.t("Приоритет и сила"))
	f.strength.value=0.0
	press(f.panel,LocaleText.t("Применить"))
	c.refresh()
	assert(diagnostic(c,"slide").state==c.QUIET and diagnostic(c,"slide").why.contains("0%"))
	history.undo()
	c.refresh()
	assert(thread.effects.slide.strength>0.0)
	for state_label in c.card_states:
		assert(not state_label.clip_text and state_label.get_combined_minimum_size().x>0)
	print("PASS diagnostics07: priority warning, disabled vs zero strength, card identity through refresh, Undo")
	print("PASS effects: context exposes actual competing key and seam priority/strength controls; higher priority blocks and releases seam, read-only while key edited")

	click_action(c,"seam")
	assert(f.art==thread and f.heat.channel=="seam" and f.heat.button.button_pressed)
	var previous=thread.effects.duplicate(true)
	f.heat.mode.select(0)
	f.heat.radius.value=45
	f.heat.power.value=100
	drag(host,point(thread,2),point(thread,2)+Vector2(0,1))
	assert(not Heat.get_map(thread,s).is_empty() and thread.effects!=previous)
	c.show()
	c.anchor.value=3
	c.refresh()
	assert(button_data(c,"seam")!=null and c.map_detail("seam",2).contains("%"))
	var map=thread.effects.duplicate(true)
	history.undo()
	assert(thread.effects==previous)
	history.redo()
	assert(thread.effects==map)
	print("PASS effects: route to independent temperature, actual brush creates map, selected knot weight shown; Undo/Redo")

	host.focus(silk)
	c.show()
	click_action(c,"warp")
	assert(silk.warp!=null and host.warp_tool.active)
	var warp=host.warp_tool
	var points=warp.points()
	# Use the actual canvas cage handle, not a crafted grid.
	var mid=points.size()/2
	drag(host,points[mid],points[mid]+Vector2(5,-3))
	assert(silk.warp.active)
	w.run("pick")
	host.focus(silk)
	c.show()
	c.refresh()
	assert(button_data(c,"warp")!=null)
	assert(diagnostic(c,"warp").state in [c.ACTIVE,c.LIMITED])
	# Switch the noninteractive comparison through its actual picker; the
	# renderer's own cached visible polygons are the truth for final form.
	var ss_preview=silk.document.shapes[0]
	var undo_version=history.get_version()
	var old_ids=ss_preview.point_ids.duplicate()
	var old_doc=silk.document
	var old_grid=silk.warp.grid.duplicate(true)
	var sink=preload("res://tests/godot/curve_hit_checks.gd").Sink.new()
	silk.render_to(sink,true)
	choose(c.preview,1)
	var raw=c.preview_geometry()
	# At extreme zoom screen clipping limits dashed-line work to the viewport.
	var visible=c.visible_interval(Vector2(-10000000,30),Vector2(10000000,30),Rect2(0,0,100,100))
	assert(visible.x>=0 and visible.y>visible.x and visible.y-visible.x<0.00001)
	assert(c.visible_interval(Vector2(-1,-1),Vector2(-1,500),Rect2(0,0,100,100)).x<0)
	assert(raw.source.size()>2 and raw.source[0]==raw.source[-1] and raw.result.is_empty())
	choose(c.preview,2)
	var final=c.preview_geometry()
	assert(final.source.is_empty() and not final.result.is_empty())
	assert(final.result==host.picking.visible_geometry(silk).filter(func(it):return it[3]==0))
	choose(c.preview,3)
	assert(c.preview_geometry().source==raw.source and c.preview_geometry().result==final.result)
	assert(final.result[0][0]!=raw.source)
	choose(c.preview,0)
	assert(c.preview_geometry().source.is_empty() and c.preview_geometry().result.is_empty())
	assert(history.get_version()==undo_version and ss_preview.point_ids==old_ids and silk.document==old_doc and silk.warp.grid==old_grid)
	print("PASS diagnostics07: actual comparison selector raw closed outline versus emitted Warp geometry, no Undo or resource change")
	click_action(c,"linewarp")
	assert(host.influences.heat.channel=="warp" and host.influences.heat.button.button_pressed)
	f.heat.mode.select(1)
	f.heat.radius.value=45
	f.heat.power.value=100
	var ss=silk.document.shapes[0]
	var pm=[]
	var pp=silk.get_viewport_transform()*silk.global_transform*ss.matrix*silk.contour(ss,pm)
	drag(host,pp[pp.size()/2],pp[pp.size()/2]+Vector2(0,1))
	assert(not Heat.get_map(silk,ss,"warp").is_empty())
	c.show()
	c.refresh()
	assert(button_data(c,"linewarp")!=null)
	var stored=silk.effects
	var settings=silk.soft_settings
	var warp_mask=Heat.create(ss,{})
	warp_mask.whole_path=true
	warp_mask.path_value=0.0
	var masked=stored.duplicate(true)
	masked.line_warp[ss.svg_id]=warp_mask
	silk.effects=masked
	silk.soft_settings={ss.svg_id:{"enabled":false}}
	c.refresh()
	assert(diagnostic(c,"soft").state==c.OFF and diagnostic(c,"linewarp").state==c.MASKED)
	assert(diagnostic(c,"linewarp").why!="" and diagnostic(c,"warp").state in [c.ACTIVE,c.LIMITED])
	silk.effects=stored
	silk.soft_settings=settings
	c.refresh()
	print("PASS Inspector: disabled soft contour, active Warp and zero mask are distinct")
	print("PASS effects: Warp actual shared cage edit, independent Warp temperature paint, card shows real active state")

	select_pair(host,c,silk,thread)
	click_action(c,"joins")
	var j=host.joins
	assert(j.art==silk and j.pair(1)[0]==thread)
	j.pick.button_pressed=true
	for p in [j.points(0)[1],j.points(0)[2],j.points(1)[0],j.points(1)[2]]:Check.click(host,p)
	assert(not j.pick.button_pressed)
	press(j,LocaleText.t("Сохранить стык"))
	assert(silk.seam_rules.size()==1 and silk.seam_guides[0]==thread)
	c.show()
	c.refresh()
	assert(button_data(c,"joins")!=null and c.assigned_indices().size()==2)
	button_data(c,"joins").pressed.emit()
	assert(j.rules.selected==1)
	var original_joins=silk.seam_rules.duplicate(true)
	l.refresh()
	l.list.button_clicked.emit(l.items[silk],1,1,MOUSE_BUTTON_LEFT)
	j.commit([],[])
	j.save()
	assert(l.protected(silk) and silk.seam_rules==original_joins)
	history.undo()
	assert(not l.protected(silk))
	c.show()
	c.refresh()
	var old_card=button_data(c,"joins")
	host.focus(thread)
	old_card.pressed.emit()
	assert(host.chosen==thread and silk.seam_rules==original_joins)
	print("PASS effects: four real canvas picks commit one contour join; exact rule revisit, stale card and locked source commit rejected")

	select_pair(host,c,thread,silk)
	click_action(c,"patch")
	var pat=host.patch_tool
	assert(pat.ink==thread and pat.target==silk)
	var patch_marks=[]
	var path=thread.contour(s,patch_marks)
	var mask=Patch.mask_path(thread,s,silk,silk.document.shapes[0].svg_id)
	# Geometry2D may count a boundary as inside; brush an actual strict hidden interval.
	var hit=Vector2.INF
	var longest=0.0
	for pair in Patch.cut(path,patch_marks,[Vector3(0,patch_marks[-1],Patch.HIDE)],mask).pieces:
		if pair[3] and pair[0].distance_to(pair[1])>longest:
			longest=pair[0].distance_to(pair[1])
			hit=pair[0].lerp(pair[1],0.5)
	assert(hit.is_finite(),"Tie seam source does not cross target mask")
	pat.brush.button_pressed=true
	pat.size.value=25
	drag(host,pat.xf()*hit,pat.xf()*hit+Vector2(1,1))
	assert(thread.patch_rule.enabled and thread.patch_mask==silk and not thread.patch_rule.spans.is_empty())
	assert(Patch.cut(path,patch_marks,thread.patch_rule.spans,mask).removed>0)
	c.show()
	c.refresh()
	assert(button_data(c,"patch")!=null)
	var patch=thread.patch_rule.duplicate(true)
	history.undo()
	assert(thread.patch_rule.is_empty())
	history.redo()
	assert(thread.patch_rule==patch)
	# Exercise comparison against exact clipped variable-width ink. Taper
	# through real point RMB, not a crafted resource.
	w.run("pick")
	host.focus(thread)
	w.run("nodes")
	var tip_id=s.point_ids[-1]
	var tip_position=host.nodes.matrix()*s.curve.get_point_position(s.curve.point_count-1)
	assert(Check.mouse(host,tip_position,MOUSE_BUTTON_RIGHT,true))
	assert(host.nodes.node_menu.get_item_index(9)>=0)
	host.nodes.node_menu.hide()
	host.nodes.node_menu.id_pressed.emit(9)
	var taper=thread.document.shapes[0]
	assert(taper.width_profile.get(tip_id,-1)==0)
	w.run("pick")
	c.show()
	c.refresh()
	choose(c.preview,3)
	thread.render_to(preload("res://tests/godot/curve_hit_checks.gd").Sink.new(),true)
	var compare=c.preview_geometry()
	assert(compare.result==host.picking.visible_geometry(thread).filter(func(it):return it[3]==0))
	assert(compare.result.any(func(it):return it.size()>4))
	assert(compare.source.size()>1 and compare.source[0]!=compare.source[-1])
	preload("res://tests/godot/curve_hit_checks.gd").check_taper(host,thread) # actual cut and taper parity
	choose(c.preview,0)
	history.undo()
	s=thread.document.shapes[0]
	assert(s.width_profile.is_empty() and thread.patch_rule==patch)
	print("PASS diagnostics07: preview result reuses actual visible AutoPatch/taper runs; raw outline stays authored")
	print("PASS effects: AutoPatch routes exact source and fill, real brush removes stroke inside mask, context + Undo/Redo")

	w.run("pick")
	host.focus(thread)
	c.show()
	c.refresh()
	var saved=thread.effects.duplicate(true)
	var saved_patch=thread.patch_rule.duplicate(true)
	l.refresh()
	l.list.button_clicked.emit(l.items[thread],1,1,MOUSE_BUTTON_LEFT)
	assert(l.protected(thread))
	c.refresh()
	assert(c.actions.slide.disabled and c.actions.patch.disabled)
	var locked_before=history.get_version()
	choose(c.preview,1)
	assert(c.preview_geometry().source.size()>1 and c.reason().contains(LocaleText.pair("защищён", "locked")))
	choose(c.preview,0)
	assert(history.get_version()==locked_before)
	f.link({},null)
	pat.clear()
	assert(thread.effects==saved and thread.patch_rule==saved_patch)
	history.undo()
	assert(not l.protected(thread))
	print("PASS effects: lock and stale old effect callbacks cannot alter selected Art")

	var book=PackedScene.new()
	assert(book.pack(root)==OK and ResourceSaver.save(book,"res://tests/proof/EffectsTieReopen.tscn")==OK)
	var copy=load("res://tests/proof/EffectsTieReopen.tscn").instantiate()
	var reread=copy.get_node(root.get_path_to(thread))
	assert(reread.effects==thread.effects and reread.patch_rule==thread.patch_rule)
	copy.free()
	print("PASS effects: one tie document packs and reopens actual authored effects")
