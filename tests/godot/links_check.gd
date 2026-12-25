@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Check=preload("workshop_check.gd")
const UI=preload("effect_context_check.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Topology=preload("res://addons/atelier/editor/topology.gd")

static func point_menu(host,n,index,cmd):
	assert(n.usable())
	var s=n.art.document.shapes[n.active]
	assert(Check.mouse(host,n.matrix()*s.curve.get_point_position(index),MOUSE_BUTTON_RIGHT,true))
	assert(n.node_menu.get_item_index(cmd)>=0,"Missing context command "+str(cmd))
	n.node_menu.hide()
	n.node_menu.id_pressed.emit(cmd)

static func drag(host,a,b):
	assert(Check.mouse(host,a,MOUSE_BUTTON_LEFT,true))
	var e=InputEventMouseMotion.new()
	e.position=b
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(e))
	assert(Check.mouse(host,b,MOUSE_BUTTON_LEFT,false))

static func target(n,node):
	for c in n.links.candidates:
		if c.node==node:return c
	assert(false,"Missing eligible target "+str(node))
	return {}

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
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(thread)
	w.run("nodes")
	var n=host.nodes
	assert(n.art==thread)
	var ids=s.point_ids.duplicate()
	point_menu(host,n,1,30)
	assert(n.links.pending.mode==FX.POINT)
	var hit=target(n,silk)
	var dest=hit.points[1]
	var expected=n.links.target_at(dest.point)
	assert(expected.node==silk)
	drag(host,n.matrix()*s.curve.get_point_position(1),dest.point)
	assert(thread.slide_guide==silk and thread.effects.slide.mode==FX.POINT and thread.effects.slide.target_id==expected.id)
	assert(s.point_ids==ids and FX.solve(thread,s,1).end.is_equal_approx(FX.guide_data(thread).point))
	var rule=thread.effects.duplicate(true)
	history.undo()
	assert(thread.effects.is_empty() and thread.slide_guide==null)
	history.redo()
	assert(thread.effects==rule and thread.slide_guide==silk)
	assert(silk.references_anchor(silk.document.shapes[0],expected.id))
	print("PASS links: actual point RMB / drag across groups, exact stable target ID, one Undo/Redo, source topology unchanged")
	host.focus(silk)
	w.run("nodes")
	var ts=silk.document.shapes[0]
	var ti=ts.point_ids.find(expected.id)
	var base=FX.guide_data(thread).point
	var pos=n.matrix()*ts.curve.get_point_position(ti)
	drag(host,pos,pos+Vector2(12,-5))
	assert(not FX.guide_data(thread).point.is_equal_approx(base))
	assert(FX.solve(thread,s,1).end.is_equal_approx(FX.guide_data(thread).point))
	history.undo()
	assert(FX.guide_data(thread).point.is_equal_approx(base))
	# Existing target ID protects topology; no reciprocal cycles.
	point_menu(host,n,ti,2)
	assert(silk.document.shapes[0].point_ids.has(expected.id))
	point_menu(host,n,ti,30)
	assert(n.links.pending.mode==FX.POINT)
	for c in n.links.candidates:assert(c.node!=thread)
	assert(UI.key(host,KEY_ESCAPE))
	host.focus(thread)
	w.run("nodes")
	print("PASS links: actual target knot edit follows link; referenced knot deletion and reciprocal cycle rejected")

	# Source's existing link disallows silent replacement; explicit remove.
	point_menu(host,n,1,34)
	assert(thread.effects.get("slide",{}).is_empty())
	point_menu(host,n,1,31)
	var edge=target(n,silk)
	var q=edge.path[5].lerp(edge.path[6],0.5)
	var selected=n.links.target_at(q)
	assert(selected.node==silk)
	drag(host,n.matrix()*s.curve.get_point_position(1),q)
	assert(thread.effects.slide.mode==1 and thread.slide_guide==silk)
	assert(absf(thread.slide_position-selected.travel*100)<0.001)
	print("PASS links: explicit unlink plus edge pick stores arc travel and preserves existing slider semantics")
	point_menu(host,n,1,33)
	assert(host.influences.panel.is_visible_in_tree() and host.influences.art==thread and host.influences.index==1)
	w.run("nodes")
	point_menu(host,n,1,34)
	point_menu(host,n,1,32)
	var region=target(n,silk)
	var p=xf*Vector2(215,142)
	var chosen=n.links.target_at(p)
	assert(chosen.node==silk)
	drag(host,n.matrix()*s.curve.get_point_position(1),p)
	assert(thread.effects.slide.mode==FX.ZONE)
	var inside=FX.solve(thread,s,1)
	assert(not inside.get("contact",false) and inside.delta[1].is_zero_approx())
	# Move authored source outside using the actual knot tool.
	var start=n.matrix()*s.curve.get_point_position(1)
	drag(host,start,start+Vector2(-320,0))
	s=thread.document.shapes[0]
	var outside=FX.solve(thread,s,1)
	assert(outside.contact and outside.delta[1].length()>1)
	assert(Geometry2D.is_point_in_polygon(outside.end,FX.zone_polygon(outside.path)) or FX.project(outside.path,outside.end,-1).point.distance_to(outside.end)<0.01)
	assert(s.point_ids==ids)
	var max_delta=outside.delta[1]
	point_menu(host,n,1,33)
	var f=host.influences
	f.strength.value=50
	UI.press(f.panel,LocaleText.t("Применить"))
	assert(FX.solve(thread,s,1).delta[1].is_equal_approx(max_delta*0.5))
	assert(thread.effects.slide.strength==50)
	print("PASS links: zone free inside, boundary projection outside, existing strength control scales correction, same point IDs")
	assert(FX.zone_polygon(PackedVector2Array([Vector2(0,0),Vector2(20,0),Vector2(5,5),Vector2(20,20),Vector2(0,20)])).is_empty())
	assert(FX.zone_polygon(PackedVector2Array([Vector2(0,0),Vector2(20,20),Vector2(0,20),Vector2(20,0)])).is_empty())
	var square=PackedVector2Array([Vector2(0,0),Vector2(20,0),Vector2(20,20),Vector2(0,20)])
	assert(not FX.zone_contact(square,Vector2(10,10)).contact)
	assert(FX.zone_contact(square,Vector2(30,10)).point==Vector2(20,10))
	print("PASS links: invalid nonconvex/self-crossing zones rejected; deterministic unilateral boundary projection")
	# The source is not edited if a target pick cancels.
	w.run("nodes")
	point_menu(host,n,1,34)
	point_menu(host,n,1,30)
	assert(UI.key(host,KEY_ESCAPE))
	assert(n.links.pending.is_empty() and not thread.effects.has("slide"))
	point_menu(host,n,1,32)
	region=target(n,silk)
	p=xf*Vector2(215,142)
	drag(host,n.matrix()*s.curve.get_point_position(1),p)
	assert(thread.effects.slide.mode==FX.ZONE)
	w.run("pick")
	var saved=thread.effects.duplicate(true)
	var old=thread.contour(s)
	var expected_file=FileAccess.open("res://tests/proof/LinksExpected.bin",FileAccess.WRITE)
	expected_file.store_var(old)
	expected_file.close()
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK and ResourceSaver.save(scene,"res://tests/proof/LinksTieReopen.tscn")==OK)
	var copy=load("res://tests/proof/LinksTieReopen.tscn").instantiate()
	root.add_child(copy)
	var restored=copy.get_node(root.get_path_to(thread))
	assert(restored.effects==saved and restored.slide_guide==copy.get_node(root.get_path_to(silk)))
	assert(restored.contour(restored.document.shapes[0])==old)
	copy.free()
	print("PASS links: Esc cancels pending, packed scene reopens exact effect and contour")
	tree.quit()
