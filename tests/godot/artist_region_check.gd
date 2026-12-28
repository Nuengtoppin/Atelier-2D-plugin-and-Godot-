@tool
extends RefCounted

## Author the four boundary strokes through the actual grouped palette and
## Window mouse events. No tool handler builds the source geometry.
const UI = preload("edit20_palette_check.gd")
const Events = preload("window_gesture_check.gd")
const Actions = preload("workspace_actions_check.gd")
const C = preload("res://addons/atelier/editor/contour.gd")
const OUT = "res://tests/proof/ArtistRegion.tscn"

static func shot(tree, name: String):
	if DisplayServer.get_name() == "headless":
		return
	await UI.frames(tree, 8)
	var path := "user://artist_region_" + TranslationServer.get_tool_locale() + "_" + name + ".png"
	assert(tree.root.get_texture().get_image().save_png(path) == OK)
	print("SHOT ", ProjectSettings.globalize_path(path))

static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920,1080)
	Input.use_accumulated_input = false
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,24)
	var root = EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path == "res://Workshop.tscn" and root.get_child_count() == 0)
	var w = h.edit_screen
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	await UI.click_button(tree,h.workspace.layers.edit_new)
	var art = h.chosen
	assert(w.active and art.document.shapes.is_empty())
	var figure = art.figure
	var children: int = figure.get_child_count()
	# The canvas is framed around an ordinary 960x640 scene. Keep these
	# points inside the drawable area and away from any rulers or borders.
	var origin: Vector2 = w.canvas.global_position + Vector2(148,106)
	var points := [origin+Vector2(165,24),origin+Vector2(322,130),origin+Vector2(207,271),origin+Vector2(29,154)]
	for i in 4:
		await Actions.tool(h,"line")
		assert(w.mode == "pen" and h.pen.target == art)
		Actions.click(points[i])
		await UI.frames(tree,3)
		Actions.click(points[(i+1)%4])
		await UI.frames(tree,3)
		await UI.click_button(tree,w.pen_finish,w.exit_scroll)
		assert(w.mode == "pick" and h.chosen == art and art.document.shapes.size() == i+1)
		var s = art.document.shapes.back()
		assert(not s.closed and C.count(s) == 2 and s.stroke.a > 0)
	assert(figure.get_child_count() == children)
	var boundary := Events.snapshot(art)
	var paint := Actions.paths(art)
	var inside: Vector2 = (points[0]+points[1]+points[2]+points[3])/4.0
	print("PASS four separate visible Line commands produce one layer with exact distinct open boundaries")
	await shot(tree,"01-boundary")
	# The last authored curve remains selected. Explicitly choose its layer.
	if w.targets.selected!=0:
		await Actions.option(h,w.targets,0,w.toolbar_view.scroll)
	Actions.click(points[2].lerp(points[3],0.5))
	await UI.frames(tree,6)
	assert(h.chosen==art and not h.picking.path_intent())
	await Actions.tool(h,"bucket")
	assert(w.bucket.button_pressed)
	await UI.click_button(tree,w.strip.colors[13],w.toolbar_view.palette)
	var color := Color("3478df")
	var version := history.get_version()
	Actions.click(inside)
	await UI.frames(tree,10)
	assert(art.document.shapes.size()==5, str(w.color_tools.feedback))
	var fill = art.document.shapes[0]
	assert(fill.closed and fill.fill == color and fill.stroke.a == 0 and fill.width == 0)
	assert(Events.snapshot(art).slice(1) == boundary and Actions.paths(art).slice(1) == paint)
	assert(history.get_version() == version+1)
	await shot(tree,"02-filled")
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	await UI.frames(tree,8)
	assert(history.get_version()==version and Events.snapshot(art)==boundary and Actions.paths(art)==paint)
	print("PASS bucket creates an independent fill behind four unchanged paths, and one visible Undo removes it")
	# Introduce a real gap with Nodes on just one of the selected paths.
	await Actions.tool(h,"pick")
	await Actions.option(h,w.targets,1,w.toolbar_view.scroll)
	Actions.click(points[0].lerp(points[1],0.5))
	await UI.frames(tree,8)
	assert(h.picking.path_primary().id == boundary[0][0])
	await Actions.tool(h,"nodes")
	assert(h.nodes.active == 0 and h.nodes.art == art)
	if h.snap.magnet.button_pressed:
		await Actions.tool(h,"magnet")
	var endpoint := Actions.point(h,art,0,1)
	Actions.drag(endpoint, endpoint+Vector2(-30,20))
	await UI.frames(tree,8)
	var broken := Events.snapshot(art)
	assert(broken != boundary and broken.slice(1) == boundary.slice(1))
	await Actions.tool(h,"pick")
	await Actions.option(h,w.targets,0,w.toolbar_view.scroll)
	Actions.click(points[2].lerp(points[3],0.5))
	await UI.frames(tree,6)
	assert(h.chosen == art and not h.picking.path_intent())
	await Actions.tool(h,"bucket")
	var gap_version := history.get_version()
	Actions.click(inside)
	await UI.frames(tree,8)
	assert(history.get_version() == gap_version and art.document.shapes.size() == 4 and Events.snapshot(art)==broken)
	assert(not w.color_tools.feedback.is_empty())
	await shot(tree,"03-gap-refused")
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	await UI.frames(tree,8)
	assert(Events.snapshot(art)==boundary and Actions.paths(art)==paint)
	# Undo restores the previous edit's path selection as well as geometry.
	await Actions.tool(h,"pick")
	if w.targets.selected!=0:
		await Actions.option(h,w.targets,0,w.toolbar_view.scroll)
	Actions.click(points[2].lerp(points[3],0.5))
	await UI.frames(tree,6)
	assert(h.chosen==art and not h.picking.path_intent())
	await Actions.tool(h,"bucket")
	await UI.click_button(tree,w.strip.colors[13],w.toolbar_view.palette)
	Actions.click(inside)
	await UI.frames(tree,8)
	assert(art.document.shapes.size()==5 and art.document.shapes[0].fill==color,str([w.color_tools.feedback,art.document.shapes.size(),h.pen.fill.color]))
	assert(Events.snapshot(art).slice(1)==boundary and Actions.paths(art).slice(1)==paint)
	print("PASS visible Nodes gap refuses fill without history; Undo restores the boundary and the bucket succeeds")
	var complete := Events.snapshot(art)
	var complete_paint := Actions.paths(art)
	var art_path := root.get_path_to(art)
	EditorInterface.save_scene_as(OUT,false)
	await UI.frames(tree,18)
	assert(root.scene_file_path == OUT and EditorInterface.get_unsaved_scenes().is_empty())
	var saved = ResourceLoader.load(OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored = saved.get_node(art_path)
	assert(Events.snapshot(stored)==complete and Actions.paths(stored)==complete_paint)
	saved.free()
	await shot(tree,"04-saved")
	print("PASS Save As and uncached reload preserve all five vector paths, position, paint and stable IDs")
	tree.quit()

