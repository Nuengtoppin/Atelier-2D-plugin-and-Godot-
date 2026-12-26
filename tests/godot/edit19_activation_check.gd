@tool
extends RefCounted
const I=preload("edit09_check.gd")

static func frames(tree,n=12):
	for i in n:await tree.process_frame

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sleeve/SleeveStudio07.tscn")
	var w=h.edit_screen
	var c=w.canvas
	var art=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var v=undo.get_version()
	assert(h.main_screen_changed.is_connected(h._on_main_screen_changed))
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	assert(not w.active and not c.is_processing())
	var ui=h.workspace
	var native_tabs=ui.current_tabs()
	var first_edit=ui.edit_tabs.is_empty()
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,40)
	assert(w.active and c.is_processing() and c.scene==root and c.rendered_ids.has(art.get_instance_id()))
	assert(h.edit_screen_requested and h.edit_screen_ready)
	if first_edit:
		for dock in [ui.layers.dock,ui.library.dock,ui.desk.dock]:assert(dock.is_visible_in_tree())
	EditorInterface.get_file_system_dock().make_visible()
	await frames(tree)
	var edit_tabs=ui.current_tabs()
	assert(EditorInterface.get_file_system_dock().is_visible_in_tree())
	print("PASS Edit19.2: real native main-screen transition reaches an active canvas, source scene and artwork")
	# Reproduce the reported legacy-dock state without patching Godot: its
	# child may already be visible but Atelier's active flag/canvas are false.
	# The public signal alone must restore the correct initialized state.
	h._make_visible(false)
	w.show()
	assert(not w.active and w.visible and not c.is_processing())
	assert(ui.current_tabs()==native_tabs)
	var preceding=c.draw_pass
	h.main_screen_changed.emit("Edit")
	await frames(tree,40)
	assert(w.active and c.is_processing() and c.scene==root and c.draw_pass>preceding and c.rendered_ids.has(art.get_instance_id()))
	assert(undo.get_version()==v and w.is_visible_in_tree())
	assert(ui.current_tabs()==edit_tabs)
	print("PASS Edit: restore native tabs on exit and retain custom FileSystem selection on re-entry")
	print("PASS Edit19.2: simulated missing legacy visibility callback recovers through the public screen signal only")
	c.fit()
	I.select_and_compare(h,c,art)
	w.modes.nodes.pressed.emit()
	assert(w.mode=="nodes" and h.nodes.art==art)
	# Let contextual node rows settle, independent of activation.
	await frames(tree,20)
	var camera=c.camera()
	h.main_screen_changed.emit("Edit")
	h._make_visible(true)
	await frames(tree)
	assert(w.mode=="nodes" and h.chosen==art and c.camera().is_equal_approx(camera) and undo.get_version()==v)
	print("PASS Edit19.2: duplicate signal plus legacy callback do not reset mode, selection, camera, or history")
	# A signal-only exit must restore committed geometry and native tool
	# ownership using the same cleanup logic as the legacy 4.7 callback.
	var doc=art.document
	var p=art.document.shapes[0].curve.get_point_position(0)
	var start=h.nodes.matrix()*p
	h.snap.magnet.button_pressed=false
	I.mouse(c,start,MOUSE_BUTTON_LEFT,true)
	assert(h.nodes.drag!=null)
	I.motion(c,start+Vector2(12,7),MOUSE_BUTTON_MASK_LEFT)
	assert(art.document!=doc)
	h.main_screen_changed.emit("2D")
	assert(not w.active and h.nodes.drag==null and not c.is_processing())
	assert(art.document==doc and h.chosen==art and undo.get_version()==v)
	assert(h.pen.style_row.get_parent()!=w.style_slot and h.brush_quick.bar.get_parent()!=w.brush_slot)
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	print("PASS Edit19.2: signal-only exit cancels uncommitted point change, restores native controls, preserves history")
	# Both native destinations must stay independent of Atelier after repeated
	# changes, and opening Edit again retains the real scene selection.
	EditorInterface.set_main_screen_editor("3D")
	await frames(tree)
	assert(not w.active and not w.visible and not h.edit_screen_requested)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,30)
	assert(w.active and c.scene==root and h.chosen==art and art.document==doc)
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	assert(not w.active and not w.visible and undo.get_version()==v)
	print("PASS Edit19.2: native 3D/2D stay inactive, returning to Edit preserves the original resource and selection")
