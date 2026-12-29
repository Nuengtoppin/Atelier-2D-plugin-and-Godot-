@tool
extends RefCounted

const I=preload("edit09_check.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const T=preload("edit20_palette_check.gd")

static func frames(tree,n=12):
	for i in n:await tree.process_frame

static func panel(h,art):
	for r in h.context_inspector.panels:
		var candidate=r.get_ref()
		if is_instance_valid(candidate) and candidate.art==art and candidate.visible and not candidate.is_queued_for_deletion():return candidate
	return null

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	var art=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var other=root.get_node("Figure/sleeve/Sleeve/Cloth/Motif")
	var w=h.edit_screen
	var canvas=w.canvas
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,40)
	canvas.fit()
	I.select_and_compare(h,canvas,art)
	await frames(tree,30)
	assert(EditorInterface.get_inspector().get_edited_object()==art)
	# Edit can show the Parameters dock in the same tab group as Inspector.
	# Select the native tab as an artist would before editing numeric fields.
	var dock:Node=EditorInterface.get_inspector()
	while dock and not dock is EditorDock:dock=dock.get_parent()
	assert(dock is EditorDock)
	dock.make_visible()
	await frames(tree)
	assert(EditorInterface.get_inspector().is_visible_in_tree())
	var p=panel(h,art)
	assert(p!=null and p.state.shape!=null and p.state.point==-1 and not p.style_apply.disabled)
	print("PASS Edit21: native Inspector parsed Art, Pick exposes selected path with no invented properties")
	var player=AnimationPlayer.new()
	root.add_child(player)
	var clip=Animation.new()
	var track=clip.add_track(Animation.TYPE_VALUE)
	clip.track_set_path(track,NodePath(str(root.get_path_to(art))+":manual_value"))
	clip.track_insert_key(track,0.0,0.0)
	var library=AnimationLibrary.new()
	library.add_animation("ScopeProbe",clip)
	player.add_animation_library("",library)
	await frames(tree)
	await T.click_button(tree,p.scope_button,EditorInterface.get_inspector())
	var menu=p.scope_button.get_popup()
	assert(menu.visible)
	var captions=range(menu.item_count).map(func(i):return menu.get_item_text(i))
	assert(captions.any(func(text):return text.contains("ScopeProbe")),str(captions))
	assert(menu.get_item_metadata(menu.item_count-1)=="preserve_stroke_width")
	await T.select_item(tree,menu,menu.item_count-1)
	await frames(tree)
	assert(EditorInterface.get_inspector().get_edited_object()==art and p.message.text=="",p.message.text)
	player.free()
	print("PASS Edit21: native Inspector lists a real animation track and reveals the existing Godot property")
	w.modes.nodes.pressed.emit()
	await frames(tree)
	var s=art.document.shapes[0]
	var pos=s.curve.get_point_position(0)
	var ids=s.point_ids.duplicate()
	I.click(canvas,h.nodes.matrix()*pos)
	await frames(tree)
	p=panel(h,art)
	assert(p!=null and p.state.point==0 and p.point_box.visible and not p.point_apply.disabled)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=undo.get_version()
	p.coords[0].value=pos.x+12
	p.coords[1].value=pos.y-3
	p.coords[4].value=8
	p.coords[5].value=4
	await T.click_button(tree,p.point_apply)
	await frames(tree)
	s=art.document.shapes[0]
	assert(s.curve.get_point_position(0).is_equal_approx(pos+Vector2(12,-3)) and s.point_ids==ids)
	assert(s.curve.get_point_out(0).is_equal_approx(Vector2(8,4)))
	if C.joined(s):assert(s.curve.get_point_position(s.curve.point_count-1)==s.curve.get_point_position(0))
	assert(undo.get_version()!=version)
	undo.undo()
	await frames(tree)
	assert(art.document.shapes[0].curve.get_point_position(0)==pos and undo.get_version()==version)
	undo.redo()
	await frames(tree)
	assert(art.document.shapes[0].curve.get_point_position(0).is_equal_approx(pos+Vector2(12,-3)))
	print("PASS Edit21: actual canvas anchor, real Inspector button writes one native Undo action; handles, closure and IDs preserved")
	p=panel(h,art)
	p.width.value=7.5
	await T.click_button(tree,p.style_apply)
	await frames(tree)
	assert(is_equal_approx(art.document.shapes[0].width,7.5) and is_equal_approx(h.pen.width.value,7.5))
	h.pen.width.value=9.5
	h.pen.apply_style.pressed.emit()
	await frames(tree)
	p=panel(h,art)
	assert(is_equal_approx(p.width.value,9.5))
	var style_before=art.document
	await T.click_button(tree,p.stroke)
	assert(p.stroke.get_popup().visible)
	for k in 10:
		p.stroke.color=Color(0.2,0.1,k*0.085)
		p.stroke.color_changed.emit(p.stroke.color)
	assert(art.pen_preview and art.pen_preview.stroke==p.stroke.color and is_same(style_before,art.document))
	var selected_color=p.stroke.color
	p.stroke.get_popup().hide()
	await frames(tree)
	assert(art.document.shapes[h.nodes.active].stroke==selected_color and not art.pen_preview)
	undo.undo()
	await frames(tree)
	assert(is_same(art.document,style_before))
	p=panel(h,art)
	print("PASS Edit21: native path style and canonical canvas quick controls follow each other")
	var obsolete=p.state.duplicate()
	var doc=art.document
	h.focus(other)
	await frames(tree)
	assert(h.context_inspector.commit(art,obsolete,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],"point")!="" and art.document==doc)
	h.focus(art)
	await frames(tree)
	p=panel(h,art)
	var locked=p.state.duplicate()
	art.set_meta("_edit_lock_",true)
	h.sync()
	await frames(tree)
	assert(h.context_inspector.commit(art,locked,[Color.RED,Color.BLUE,5.0],"style")!="" and art.document==doc)
	art.remove_meta("_edit_lock_")
	h.sync()
	await frames(tree)
	var stable=h.context_inspector.context(art)
	var selection=EditorInterface.get_selection()
	selection.add_node(other)
	assert(h.context_inspector.commit(art,stable,[Color.RED,Color.BLUE,5.0],"style")!="" and art.document==doc)
	h.focus(art)
	await frames(tree)
	var stable2=h.context_inspector.context(art)
	h.workspace.layers.primitive_drag=true
	assert(h.context_inspector.commit(art,stable2,[Color.RED,Color.BLUE,5.0],"style")!="" and art.document==doc)
	h.workspace.layers.primitive_drag=false
	await frames(tree)
	print("PASS Edit21: stale selection, multiple selection, active gesture and protected Art reject edit without touching document")
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	assert(not w.active and EditorInterface.get_inspector().get_edited_object()==art and panel(h,art)==null)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree)
	p=panel(h,art)
	assert(p!=null and p.state.shape!=null)
	tree.root.size=Vector2i(1366,768)
	await frames(tree)
	assert(p.is_visible_in_tree() and w.canvas.size.x>100 and w.canvas.size.y>100)
	print("PASS Edit21: 2D/Edit preserves native inspector object and narrow viewport; context alone is hidden in 2D")
