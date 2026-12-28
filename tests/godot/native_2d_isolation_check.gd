@tool
extends RefCounted

const SOURCE="res://examples/Sleeve/SleeveStudio07.tscn"
const UI=preload("edit20_palette_check.gd")

static func native_clean(h):
	assert(not h.legacy_canvas_enabled())
	assert(not h.edit_screen.active and not h.edit_screen.canvas.is_processing())
	assert(not h.menu.visible and not h.workspace.side.visible)
	assert(not h.pen.style_row.visible and not h.brush_quick.bar.visible)
	assert(not h.workspace.draw_quick.row.visible and not h.rig.bar.visible)
	assert(not h.workspace.pages.is_visible_in_tree())
	for row in h.workspace.layers.legacy_rows:assert(not row.visible)
	assert(not h.workspace.library.drop.accepts({}))
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=Vector2(180,120)
	assert(not h._forward_canvas_gui_input(click))
	var key=InputEventKey.new()
	key.keycode=KEY_N
	key.pressed=true
	key.alt_pressed=true
	assert(not h._forward_canvas_gui_input(key))
	# Null overlay would be invalid for an actual drawing operation.
	h._forward_canvas_draw_over_viewport(null)
	h._forward_canvas_force_draw_over_viewport(null)

static func check(h):
	var tree=h.get_tree()
	var scene=await preload("edit22_library_check.gd").wait_scene(tree,SOURCE)
	var art=scene.get_node("Figure/sleeve/Sleeve/Cloth/Motif")
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var version=history.get_version()
	var before=art.document.shapes[0].curve.get_point_position(0)
	var ids=art.document.shapes[0].point_ids.duplicate()
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree,20)
	EditorInterface.get_selection().clear()
	h.sync()
	await UI.frames(tree,12)
	assert(EditorInterface.get_selection().get_selected_nodes().is_empty())
	native_clean(h)
	print("PASS native 2D no legacy UI, canvas input, overlay or forced selection")
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,30)
	assert(h.edit_screen.active and h.edit_screen.canvas.is_processing())
	h.focus(art)
	h.edit_screen.choose("nodes")
	await UI.frames(tree,10)
	assert(h.nodes.toggle.button_pressed and h.pen.style_row.is_visible_in_tree())
	assert(not h.menu.visible and not h.workspace.side.visible)
	assert(EditorInterface.get_selection().get_selected_nodes()==[art])
	var w=h.edit_screen
	var c=w.canvas
	c.zoom=0.83
	c.offset=c.drawable_rect().get_center()-Vector2(148,274)*c.zoom
	c.queue_redraw()
	var edit_zoom=c.zoom
	var edit_center=c.camera().affine_inverse()*c.drawable_rect().get_center()
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree,20)
	native_clean(h)
	assert(not h.nodes.toggle.button_pressed and not h.pen.enabled.button_pressed)
	assert(h.picking.mode=="" and h.workspace.native_selection)
	assert(EditorInterface.get_selection().get_selected_nodes()==[art])
	assert(history.get_version()==version)
	assert(art.document.shapes[0].curve.get_point_position(0)==before and art.document.shapes[0].point_ids==ids)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,25)
	assert(h.edit_screen.active and not h.workspace.native_selection)
	assert(EditorInterface.get_selection().get_selected_nodes()==[art])
	assert(not h.nodes.toggle.button_pressed and h.picking.mode=="pick")
	assert(history.get_version()==version)
	var restored_center=c.camera().affine_inverse()*c.drawable_rect().get_center()
	assert(absf(c.zoom-edit_zoom)<0.0001)
	assert(restored_center.distance_to(edit_center)*c.zoom<=1.0)
	print("PASS 2D > Edit > 2D > Edit releases tool and restores same native selection/document/history and view")
	# Inject an observed native frame into the same bounded view state object;
	# never mutate Godot's internal viewport or camera/offset settings.
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree,20)
	var viewport=EditorInterface.get_editor_viewport_2d()
	var actual_native=viewport.global_canvas_transform
	var desired_zoom=1.25
	var desired_center=Vector2(210,-87)
	var sample_size=Vector2(800,600)
	var sample_transform=Transform2D(Vector2(desired_zoom,0),Vector2(0,desired_zoom),sample_size*0.5-desired_center*desired_zoom)
	# The production callback observes a native camera gesture without consuming it.
	var wheel=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	wheel.pressed=true
	wheel.position=Vector2(180,120)
	assert(not h._forward_canvas_gui_input(wheel))
	assert(w.view_state.entry(scene).native_intent)
	w.view_state.remember_native(scene,sample_transform,sample_size)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,25)
	assert(absf(c.zoom-desired_zoom)<0.0001)
	assert((c.camera().affine_inverse()*c.drawable_rect().get_center()).distance_to(desired_center)*c.zoom<=1.0)
	assert(viewport.global_canvas_transform.is_equal_approx(actual_native))
	assert(history.get_version()==version)
	print("PASS observed native camera center/scale transfer into Edit; no native viewport transform mutation")
