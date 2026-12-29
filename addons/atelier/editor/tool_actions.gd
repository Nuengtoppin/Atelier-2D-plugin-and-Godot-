@tool
extends RefCounted

## Adapters for palette items that open an existing sub-tool or act once.
## They keep no selection, brush, preview or transaction of their own.
const L = preload("localization.gd")
const Art = preload("../runtime/art.gd")
const SHARP := 40
const SMOOTH := 41
const TAPER := 42
const EDGES := 43
const FADE := 44
var screen
var host


func setup(owner):
	screen = owner
	host = owner.host


func begin_path(id: String):
	var layers = host.workspace.layers
	if not layers.guard(id):
		return
	if not host.chosen is Art:
		layers.run(id)
		return
	# The Layers menu still has its explicit new-layer presets. Here, Pen
	# starts a new path in the selected layer, like its own + Path button.
	if host.pen.target != host.chosen or not host.picking.allowed(host.chosen):
		screen.report_unavailable(L.pair("Выберите один доступный слой", "Choose one editable layer"))
		return
	host.workspace.run("pen")
	if host.pen.enabled.button_pressed:
		host.pen._new()
		host.pen.begin_creation(id)


func toggle_width():
	if screen.mode == "nodes" and host.line_style.canvas_mode:
		host.line_style.close_canvas()
	else:
		if screen.mode != "nodes":
			screen.choose("nodes")
		if screen.mode == "nodes":
			host.line_style.open_canvas()
	screen.refresh()
	screen.canvas.grab_focus()


func _selected_point():
	var nodes = host.nodes
	if screen.mode != "nodes" or nodes.art != host.chosen or not is_instance_valid(nodes.art):
		return null
	if nodes.in_pose() or nodes.selection.size() != 2 or nodes.selection[1] != nodes.Part.ANCHOR:
		return null
	var paths: Array = nodes.art.document.get("shapes", [])
	if nodes.active < 0 or nodes.active >= paths.size():
		return null
	var path = paths[nodes.active]
	var index: int = nodes.selection[0]
	if not path.curve or index < 0 or index >= path.curve.point_count:
		return null
	return path


func _end_side(path) -> String:
	if not path or path.closed or path.curve.point_count < 2 or host.nodes.points_selected().size() != 1:
		return ""
	var index: int = host.nodes.selection[0]
	if index == 0: return "start"
	if index == path.curve.point_count - 1: return "end"
	return ""


# The tangent selector changes a constraint. These commands reuse the
# node and line editors for a single handle, width or opacity edit.
func _can_modify(id: int, path) -> bool:
	if screen.mode != "nodes" or screen.locked or screen.gesture_active() or host.nodes.in_pose() or host.pen.editing_line_key():
		return false
	if id == EDGES:
		return not host.line_style.button.disabled
	if not path or host.nodes.points_selected().size() != 1:
		return false
	var index: int = host.nodes.selection[0]
	match id:
		SHARP: return true
		SMOOTH: return path.closed or index not in [0, path.curve.point_count - 1]
		TAPER: return not screen.commands.taper.disabled
		FADE: return not host.line_style.button.disabled and _end_side(path) != "" and path.stroke.a > 0 and path.width > 0
	return false


func node_menu(menu: PopupMenu):
	var path = _selected_point()
	menu.add_separator(L.pair("Геометрия узла", "Node geometry"))
	menu.add_item(L.pair("Заострить · убрать ручки", "Sharpen · clear handles"), SHARP)
	menu.add_item(L.pair("Сгладить · создать ручки", "Smooth · create handles"), SMOOTH)
	menu.add_separator(L.pair("Штрих", "Stroke"))
	menu.add_item(screen.commands.taper.hint, TAPER)
	menu.add_check_item(L.pair("Прозрачный кончик", "Fade tip"), FADE)
	var side := _end_side(path)
	if side != "":
		menu.set_item_checked(menu.get_item_index(FADE), path.line_style.get(side, {}).get("alpha", false))
	menu.add_item(L.pair("Концы и стыки…", "Caps and joins…"), EDGES)
	for id in [SHARP, SMOOTH, TAPER, FADE, EDGES]:
		menu.set_item_disabled(menu.get_item_index(id), not _can_modify(id, path))


func node_choice(id: int):
	var path = _selected_point()
	if not _can_modify(id, path) or not host.nodes.usable() or not host.workspace.layers.guard("nodes"):
		return
	match id:
		SHARP, SMOOTH:
			var nodes = host.nodes
			var index: int = nodes.selection[0]
			nodes.context_data = {"art": nodes.art, "shape": path, "index": index}
			nodes.point_command(5 if id == SHARP else 4)
			var mode: int = preload("contour.gd").node_mode(nodes.art.document.shapes[nodes.active], index)
			if mode >= 0: nodes.tangents.select(mode)
		TAPER: screen.invoke("taper")
		EDGES, FADE:
			var line = host.line_style
			var side := _end_side(path)
			if side != "": line.endpoint = side
			line.open(host.nodes.selection[0] if path else -1)
			if not path: line.show_page(1)
			if id == FADE:
				line.change("fade", not path.line_style.get(side, {}).get("alpha", false))
	screen.refresh()
	screen.canvas.grab_focus()


func node_action(id: String):
	var nodes = host.nodes
	if not nodes.usable():
		return
	var path = _selected_point()
	if not path or path.closed:
		return
	var index: int = nodes.selection[0]
	# Same node-menu operation, topology checks and history as right-click.
	nodes.context_data = {"art": nodes.art, "shape": path, "index": index}
	if id == "join" and index in [0, path.curve.point_count - 1]:
		nodes.point_command(16)
	elif id == "taper" and path.stroke.a > 0 and path.width > 0:
		nodes.point_command(9)
	screen.canvas.grab_focus()


func toggle_magnet():
	var magnet = host.snap.magnet
	magnet.button_pressed = not magnet.button_pressed
	screen.canvas.grab_focus()


func toggle_bones():
	screen.bones_visible = screen.bones_button.button_pressed
	screen.refresh()
	screen.canvas.grab_focus()


func choose_branch():
	screen.choose("chain")
	if screen.mode == "chain":
		_reveal_picker(screen.rig_branch, screen.toolbar_view.scroll)


func paint_channel(index: int):
	var strip = screen.strip
	strip.channel.select(index)
	strip.channel.item_selected.emit(index)
	screen.toolbar_view.palette.ensure_control_visible(strip.channel)
	screen.canvas.grab_focus()


func open_gradient():
	_reveal_picker(screen.strip.kind, screen.toolbar_view.palette)


func _reveal_picker(picker: OptionButton, scroll: ScrollContainer) -> bool:
	# A menu click can change the context row. Let its new controls lay out
	# before scrolling and anchoring a popup, and recheck after the frame.
	await screen.get_tree().process_frame
	if not picker.is_visible_in_tree() or picker.disabled:
		return false
	scroll.ensure_control_visible(picker)
	await screen.get_tree().process_frame
	if not picker.is_visible_in_tree() or picker.disabled:
		return false
	picker.show_popup()
	return picker.get_popup().visible


func open_influence(part: int):
	screen.choose("fx")
	if screen.mode == "fx":
		host.workspace.desk.change_part(part)
		screen.refresh()


func open_stitch(picker: Button):
	if screen.mode != "joins":
		screen.choose("joins")
	var joins = host.joins
	if screen.mode != "joins" or not joins.writable():
		screen.refresh()
		return
	if picker == joins.pick and picker.disabled and joins.sources.selected >= 0 and joins.guides.selected < 0:
		# Only this explicit command continues into picking. Dismissing the
		# popup, changing layer or leaving the tool must not arm a later click.
		var source = joins.pair(0)[1]
		if not await _reveal_picker(joins.guides, screen.toolbar_view.scroll):
			screen.refresh()
			return
		await joins.guides.get_popup().popup_hide
		if not is_instance_valid(screen) or not screen.is_inside_tree():
			return
		await screen.get_tree().process_frame
		if (not screen.active or screen.mode != "joins" or not joins.writable()
				or not joins.valid() or joins.pair(0)[1] != source or screen.gesture_active()):
			screen.refresh()
			return
	if picker.disabled:
		screen.refresh()
		screen.report_unavailable(L.pair("Укажите обе стороны стыка", "Choose both sides of the stitch"))
		return
	host.effect_context.effects.overlay.button_pressed = true
	picker.button_pressed = true
	screen.refresh()
	screen.canvas.grab_focus()

func sync(state):
	var commands: Dictionary = screen.commands
	var art = host.chosen
	var drawing_blocked: bool = screen.locked or state.preview or state.linked
	var busy: bool = state.gesture or drawing_blocked
	var path = _selected_point()
	var open: bool = path != null and not path.closed
	commands.taper.disabled = busy or not open or path.stroke.a <= 0 or path.width <= 0
	commands.join.disabled = busy or not open or host.nodes.selection[0] not in [0, path.curve.point_count - 1]
	commands.magnet.disabled = screen.snap_button.disabled
	commands.stroke.disabled = busy or not screen.style_slot.visible or host.pen.stroke.disabled
	commands.gradient.disabled = busy or screen.strip.kind.disabled
	commands.fill.disabled = busy or commands.fill.disabled
	commands.width.disabled = busy or not state.can_edit or host.line_style.button.disabled
	commands.fit.disabled = state.gesture
	commands.hand.disabled = state.gesture and not screen.hand_tool.button_pressed
	commands.create_figure.disabled = busy
	commands.parameters.disabled = state.gesture
	commands.branch.disabled = commands.chain.disabled or host.rig.bones().is_empty()
	for id in ["soft", "heat", "slide"]:
		commands[id].disabled = commands.fx.disabled
	var joins = host.joins
	var stitch_art=joins.target_art()
	var pending: bool = screen.mode == "joins" and joins.has_preview()
	var blocked: bool = commands.joins.disabled or pending
	commands.stitch_fork.disabled = blocked or not joins.has_fork_pair(stitch_art)
	commands.stitch_edges.disabled = blocked or not joins.has_stitch_sides(stitch_art)
	commands.stitch_points.disabled = commands.stitch_edges.disabled or (host.picking.path_intent() and not joins.selected_source(stitch_art))
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var ancestors: Array = host.picking.ancestry(selected[0]) if selected.size() == 1 else []
	commands.parent.disabled = busy or ancestors.is_empty() or not host.picking.allowed(ancestors[0])
	commands.outer.disabled = busy or ancestors.is_empty() or not host.picking.allowed(ancestors[-1])
	for id in ["line", "outline", "form"]:
		commands[id].disabled = commands[id].disabled or (art is Art and (host.pen.target != art or not state.can_edit))


func disabled_hint(id: String) -> String:
	match id:
		"join":
			return L.pair("В Узлах выберите конец открытого контура", "Select an open endpoint in Nodes")
		"taper":
			return L.pair("Выберите узел открытого штриха", "Select a node on an open stroke")
		"width":
			if host.line_style.button.disabled:return L.pair("Выберите видимый контур в основе", "Choose a visible path in Base")
		"magnet":
			return L.pair("Включите Перо, Фигуру или Узлы в основе", "Use Pen, Shape or Nodes in Base")
		"branch":
			return L.pair("Сначала создайте кость", "Create a bone first")
		"stroke", "gradient", "fill":
			return L.pair("Выберите один подходящий контур", "Choose a single compatible path")
		"parent", "outer":
			return L.pair("Выберите слой внутри группы", "Choose a layer inside a group")
		"stitch_edges", "stitch_points", "stitch_fork":
			if screen.commands.joins.disabled:
				return ""
			if host.joins.has_preview():
				return L.pair("Запишите или отмените стык", "Save or cancel the stitch")
			if id == "stitch_fork":
				return L.pair("Нужны два открытых пути на одном слое", "Use two open paths on one layer")
			if id == "stitch_points" and not screen.commands.stitch_edges.disabled:
				return L.pair("Выберите один замкнутый контур", "Select one closed path")
			return L.pair("Нужны замкнутая форма и путь на другом слое", "Use a closed shape and a path on another layer")
	return ""


# Derive the icon from the owner. Never retain an active command across
# selection changes, cancellation, native undo or scene switches.
func active_id() -> String:
	if screen.color_tools.sampling:
		return "dropper"
	if screen.color_tools.active != "":
		return screen.color_tools.active
	if screen.hand_tool.button_pressed:
		return "hand"
	match screen.mode:
		"pen":
			if host.pen.creation_kind != "":
				return host.pen.creation_kind
		"nodes":
			if host.line_style.canvas_mode:
				return "width"
		"fx":
			match host.workspace.desk.fx_mode:
				1: return "slide"
				2: return "heat"
				3: return "soft"
		"joins":
			if host.joins.pick.button_pressed:
				return "stitch_points"
			if host.joins.edge_pick.button_pressed:
				return "stitch_edges"
			if host.joins.branch_pick.button_pressed:
				return "stitch_fork"
	return screen.mode
