@tool
extends RefCounted

## Compatibility fixture for the explicit old native-canvas checks listed
## in atelier_dev_harness.gd. Normal editing happens only in EditScreen.

static func draw_top(host, overlay: Control):
	if host.group_keys.active or not host.workspace.enabled.button_pressed or not host.menu.visible:
		return
	host.surface.draw(overlay)
	host.joins.draw(overlay)
	host.picking.paint(overlay)
	host.warp_tool.paint(overlay)
	host.clips.pad.draw(overlay)
	host.snap.paint(overlay)
	host.effect_context.draw(overlay)

static func draw(host, overlay: Control):
	if not host.workspace.enabled.button_pressed or host.warp_tool.active:
		return
	if host.group_keys.active:
		host.group_keys.draw(overlay)
		return
	if host.workspace.layers.draw_primitive(overlay):
		return
	for tool in [host.influences, host.patch_tool, host.keys]:
		if tool.editing():
			tool.draw(overlay)
			return
	host.weights.draw(overlay)
	if host.weights.editing():
		return
	if host.pen.enabled.button_pressed:
		host.pen._forward_canvas_draw_over_viewport(overlay)
		return
	if host.nodes.toggle.button_pressed:
		host.nodes._forward_canvas_draw_over_viewport(overlay)
		return
	var rig = host.rig
	if host.picking.mode != "" or not is_instance_valid(rig.root):
		return
	rig.draw_tools(overlay)
	var node = host.subject if host.move_tool.button_pressed else host.chosen
	if rig.mode.selected == rig.BIND and rig.layer.selected >= 0:
		node = rig.targets[rig.layer.selected]
	elif rig.mode.selected != rig.OFF:
		return
	if is_instance_valid(node) and node.is_inside_tree() and not node is Bone2D:
		host.frame.paint(overlay, node, host.move_tool.button_pressed)

static func _shortcut(host, event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.is_command_or_control_pressed() or not event.alt_pressed or event.shift_pressed:
		return false
	var actions := {KEY_N: "nodes", KEY_V: "pick", KEY_L: "lasso", KEY_R: "marquee", KEY_G: "frame"}
	if actions.has(event.keycode):
		host.workspace.run(actions[event.keycode])
		return true
	if event.keycode == KEY_UP:
		if host.workspace.layers.pose_lock_reason().is_empty():
			host.picking.parent_choice()
		return true
	if event.keycode == KEY_M and host.pen.style_row.visible and host.workspace.layers.pose_lock_reason().is_empty():
		host.snap.magnet.button_pressed = not host.snap.magnet.button_pressed
		return true
	return false

static func _select(host, event: InputEvent) -> bool:
	if host.workspace.layers.canvas_input(event):
		return true
	if not host.picking.handle(event):
		return false
	host.update_overlays()
	return true

static func input(host, event: InputEvent) -> bool:
	var workspace = host.workspace
	if not workspace.enabled.button_pressed:
		return false
	if host.picking.canvas_scene != EditorInterface.get_edited_scene_root():
		host.sync()
	if host.group_keys.active:
		return host.group_keys.input(event)
	if host.menu.visible and event is InputEventKey and _shortcut(host, event):
		return true
	if workspace.key_held() and not workspace.returning:
		return _select(host, event) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if host.menu.visible and host.clips.pad.input(event):
		host.update_overlays()
		return true
	if host.dev_harness.input_before(event):
		return true
	if host.warp_tool.active:
		var used = host.warp_tool.input(event)
		if used:
			host.update_overlays()
		return used
	if host.surface.input(event) or host.joins.input(event) or _select(host, event):
		return true
	for tool in [host.influences, host.patch_tool, host.keys, host.weights]:
		if tool.editing():
			return tool.input(event)
	if host.pen.enabled.button_pressed:
		return host.pen._forward_canvas_gui_input(event)
	if host.nodes.toggle.button_pressed:
		if host.nodes._forward_canvas_gui_input(event) or host.picking.passive(event, true):
			return true
		return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if host.dev_harness.has_after_input():
		return host.dev_harness.input_after(event)
	return _rig_input(host, event)

static func _rig_input(host, event: InputEvent) -> bool:
	var rig = host.rig
	if not host.move_tool.button_pressed and rig.mode.selected == rig.OFF and not host.workspace.native_selection:
		if host.picking.passive(event):
			return true
	if not is_instance_valid(rig.root):
		return false
	if host.move_tool.button_pressed:
		if not is_instance_valid(host.subject):
			return false
		var handled = host.frame.input(host, host.subject, event)
		if handled:
			host.update_overlays()
		return handled
	if rig.mode.selected == rig.OFF:
		return false
	var used = rig.input(event)
	host.update_overlays()
	return used
