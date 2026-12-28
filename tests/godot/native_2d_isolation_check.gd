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

# Godot can handle pan/zoom before forwarding a canvas event to plugins.
# Exercise its own viewport with no selection on the first entry to Edit.
static func enter_from_native(host):
	var tree: SceneTree = host.get_tree()
	var screen = host.edit_screen
	var viewport := EditorInterface.get_editor_viewport_2d()
	var panel := viewport.get_parent() as Control
	assert(panel and panel.is_visible_in_tree())
	var center := panel.get_global_rect().get_center()
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var before := viewport.global_canvas_transform
	var events = preload("window_gesture_check.gd")
	var accumulated := Input.use_accumulated_input
	Input.use_accumulated_input = false
	events.motion(center - Vector2.ONE, center, 0)
	await UI.frames(tree, 4)
	for down in [true, false]:
		events.button(center, down, MOUSE_BUTTON_WHEEL_UP)
	await UI.frames(tree, 12)
	var zoomed := viewport.global_canvas_transform
	var offset := Vector2(63, -32)
	events.button(center, true, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_MASK_MIDDLE)
	await UI.frames(tree, 2)
	events.motion(center, center + offset, MOUSE_BUTTON_MASK_MIDDLE)
	events.button(center + offset, false, MOUSE_BUTTON_MIDDLE)
	Input.use_accumulated_input = accumulated
	await UI.frames(tree, 12)
	var moved := viewport.global_canvas_transform
	assert(zoomed.x.length() > before.x.length())
	assert((moved.origin - zoomed.origin).distance_to(offset) < 1.0)
	var world := moved.affine_inverse() * (Vector2(viewport.size) * 0.5)
	assert(screen.view_state.entry(EditorInterface.get_edited_scene_root()).native_intent)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 30)
	var canvas = screen.canvas
	assert(screen.active and is_equal_approx(canvas.zoom, moved.x.length()))
	assert((canvas.camera().affine_inverse() * canvas.drawable_rect().get_center()).distance_to(world) * canvas.zoom <= 1.0)
	assert(viewport.global_canvas_transform.is_equal_approx(moved))
	assert(EditorInterface.get_selection().get_selected_nodes() == selected)
	print("PASS native wheel and middle drag reach Godot and transfer the actual view into Edit with ", selected.size(), " selected")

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
	await enter_from_native(h)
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
	EditorInterface.set_main_screen_editor("2D")
	await UI.frames(tree, 20)
	await enter_from_native(h)
	assert(history.get_version() == version)
	assert(art.document.shapes[0].curve.get_point_position(0) == before)
	tree.quit()
