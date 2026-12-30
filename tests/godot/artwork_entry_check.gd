@tool
extends RefCounted

## The launcher and the portable-project command use Add File's activation
## path. A plain scene wrapper must not steal focus from its single Figure.
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const History=preload("native_history_check_helper.gd")
const STUDIO="res://examples/Willow/Studio.tscn"
const RESULT="res://tests/proof/StudioEdited.tscn"

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await UI.frames(tree,40)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var files=w.add_file
	assert(root.scene_file_path==STUDIO)
	var figure=root.get_node("Figure")
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=undo.get_version()
	# Exercise the exact same entry as --atelier-open-artwork, without
	# overriding the artist project's main scene.
	await files.activate(STUDIO,"","")
	await UI.frames(tree)
	assert(w.active and w.canvas.scene==root and files.loading=="")
	assert(h.chosen==figure and h.rig.root==figure and h.destination()==figure,"Opening Willow would create an unrelated Figure")
	assert(h.sole_figure(root)==figure and undo.get_version()==version)
	print("PASS Open artwork starts Willow with the existing Figure and its parameters, no undo step")

	figure.set_meta("_edit_lock_",true)
	await files.activate(STUDIO,"","")
	assert(h.chosen==root and h.rig.root==null)
	figure.remove_meta("_edit_lock_")
	figure.visible=false
	await files.activate(STUDIO,"","")
	assert(h.chosen==root and h.rig.root==null)
	figure.visible=true
	var other=h.make_figure()
	root.add_child(other,true)
	other.owner=root
	await files.activate(STUDIO,"","")
	assert(h.chosen==root and h.rig.root==null)
	other.free()
	await files.activate(STUDIO,"","")
	await UI.frames(tree)
	assert(h.chosen==figure and undo.get_version()==version)
	print("PASS No implicit Figure selection when locked, hidden or ambiguous")

	var prior=figure.get_child_count()
	await Buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var ink=h.chosen
	assert(ink==h.pen.target and ink.get_parent()==figure and figure.get_child_count()==prior+1)
	# Carry the tangent into the next segment through the actual Pen menu.
	await preload("curve_ux_check.gd").continuation(tree,w,true)
	var path=figure.get_path_to(ink)
	var c=w.canvas
	var xf=h.canvas_for(ink)
	for point in [Vector2(50,90),Vector2(120,50),Vector2(210,80)]:
		var at=c.global_position+xf*point
		assert(c.get_global_rect().has_point(at))
		if point.x==120:UI.drag(tree,at,at+Vector2(32,-10))
		else:UI.click(tree,at)
		await UI.frames(tree,3)
	await Buttons.click_button(tree,w.pen_finish)
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	assert(ink.document.shapes.size()==1)
	var shape=ink.document.shapes[0]
	assert(shape.curve.point_count==3 and shape.curve.get_point_out(1).length()>1)
	assert(shape.curve.get_point_in(1).length()>1)
	assert(root.get_child_count()==1 and h.sole_figure(root)==figure)
	assert(History.native(w) and History.native(w,true))
	await UI.frames(tree)
	assert(ink.document.shapes.size()==1 and ink.document.shapes[0].point_ids==shape.point_ids)
	EditorInterface.save_scene_as(RESULT,false)
	await UI.frames(tree)
	var saved=ResourceLoader.load(RESULT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(saved.get_child_count()==1 and saved.get_node("Figure").get_child_count()==prior+1)
	assert(saved.get_node("Figure").get_node(path).document.shapes[0].point_ids==shape.point_ids)
	assert(saved.get_node("Figure/Willow").parameters.has("wind-axis"))
	saved.free()
	print("PASS First Pen path lands in Willow, Undo/Redo and native save keep a single Figure with Wind")
	tree.quit()
