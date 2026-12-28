@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const Buttons = preload("edit20_palette_check.gd")
const Hit=preload("curve_hit_checks.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Studies/GlobeXY.tscn")
	var leader=root.get_node("Figure/Globe/Globe")
	var decal=root.get_node("Figure/Globe/Shine")
	var second=root.get_node("Figure/Globe/Stripe")
	var data=leader.relief.duplicate(true)
	var src=leader.document.shapes[0]
	var ids=src.point_ids.duplicate()
	var base_decal=decal.document
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=undo.get_version()
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	c.fit()
	w.choose("pick")
	I.select_and_compare(h,c,decal)
	w.choose("surface")
	var surf=h.surface
	assert(w.mode=="surface" and surf.leader==leader and surf.decal==decal and second.surface_target==leader)
	var lit=Hit.Sink.new()
	leader.render_to(lit,true)
	assert(not lit.ink.is_empty() and not lit.ink[0].colors.is_empty())
	var colors=lit.ink[0].colors
	assert(Array(colors).any(func(color):return not color.is_equal_approx(colors[0])))
	assert(c.rendered_ids.has(leader.get_instance_id()) and c.rendered_ids.has(decal.get_instance_id()))
	assert(leader.relief==data and undo.get_version()==version)
	surf.lighting.button_pressed=false
	var flat=Hit.Sink.new()
	leader.render_to(flat,true)
	assert(flat.ink.size()<lit.ink.size() and not flat.fills.is_empty())
	NativeHistory.run(w)
	assert(leader.relief==data and decal.document==base_decal)
	print("PASS Edit14 Globe: existing layered fixture opens bound decal, canonical renderer emits shaded triangles, light toggle and Undo")
	w.choose("pick")
	h.focus(leader)
	w.choose("nodes")
	var p=h.nodes.matrix()*src.curve.get_point_position(1)
	var q=p+Vector2(7,-3)
	I.mouse(c,p,MOUSE_BUTTON_LEFT,true)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,q,MOUSE_BUTTON_LEFT,false)
	assert(leader.document.shapes[0].curve.get_point_position(1)!=src.curve.get_point_position(1))
	var before_rebind=leader.relief.duplicate(true)
	w.choose("surface")
	assert(surf.leader==leader)
	await Buttons.more_action(tree, w, surf, LocaleText.t("Перепривязать контур"))
	assert(leader.relief.loop!=before_rebind.loop and leader.relief.stamps==data.stamps and leader.relief.ids==ids and decal.surface_target==leader)
	NativeHistory.run(w)
	assert(leader.relief==before_rebind)
	NativeHistory.run(w)
	assert(leader.relief==data and leader.document.shapes[0].point_ids==ids and decal.document==base_decal)
	print("PASS Edit14 Globe: rebind existing relief after ordinary node edit; stamps, linked decals, identities and exact undo retained")
