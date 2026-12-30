@tool
extends RefCounted

const UI = preload("edit20_palette_check.gd")
const E = preload("window_gesture_check.gd")
const A = preload("workspace_actions_check.gd")
const History = preload("native_history_check_helper.gd")
const Profile = preload("res://addons/atelier/runtime/ink_profile.gd")
const OUT := "res://tests/proof/Scissors.tscn"


static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	tree.root.size = Vector2i(1920, 1080)
	Input.use_accumulated_input = false
	await UI.frames(tree, 50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree, 24)
	var w = h.edit_screen
	var root = EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path == "res://Workshop.tscn" and root.get_child_count() == 0)
	var manager = h.get_undo_redo()
	var history: UndoRedo = manager.get_history_undo_redo(manager.get_object_history_id(root))
	var origin: Vector2 = w.canvas.global_position + ((w.canvas.size-Vector2(740,360))*0.5).floor()
	await UI.click_button(tree, h.workspace.layers.edit_new)
	var line = h.chosen
	await A.tool(h, "line")
	A.drag(origin, origin + Vector2(340, 0))
	await UI.frames(tree, 6)
	E.key(KEY_V)
	await UI.frames(tree, 6)
	var middle := origin + Vector2(170, 0)
	assert(w.mode == "pick" and line.document.shapes.size() == 1)
	var original = line.document
	var version := history.get_version()
	await A.tool(h, "scissors")
	assert(w.mode == "scissors" and w.commands.scissors.family == "select")
	assert("Ctrl" not in w.notice.text and w.notice.text == h.picking.scissors.hint(h))
	A.click(origin)
	A.click(middle + Vector2(0, 36))
	A.drag(middle,middle+Vector2(23,13))
	var style = original.shapes[0].line_style
	original.shapes[0].line_style = {"start":{"cap":"taper","alpha":true}}
	A.click(middle)
	assert(history.get_version() == version and not h.picking.scissors.message.is_empty())
	original.shapes[0].line_style = style
	A.click(middle)
	await UI.frames(tree, 6)
	assert(line.document.shapes.size() == 2, w.notice.text)
	assert(A.point(h, line, 0, 1).distance_to(middle) < 0.01)
	assert(A.point(h, line, 1, 0).distance_to(middle) < 0.01)
	assert(History.native(w) and history.get_version() == version and is_same(original, line.document))
	assert(History.native(w, true) and line.document.shapes.size() == 2 and History.native(w))
	await UI.frames(tree, 6)
	print("PASS Select menu, missed click, endpoint guard, split single Line, one native Undo and Redo")
	E.key(KEY_V)
	await UI.frames(tree, 5)
	A.drag(middle, middle + Vector2(0, 110))
	await UI.frames(tree, 5)
	var source = line.document.shapes[0]
	assert(source.curve.get_point_out(0) != Vector2.ZERO)
	# Fixture includes asymmetric width, opacity and both implicit endpoints.
	source.line_style.profile = [Profile.new_pin(source, 0.28, Vector3(0.45, 1.32, 0.46)), Profile.new_pin(source, 0.82, Vector3(1.5, 0.6, 0.94))]
	source.width = 12
	source.stroke = Color(0.16,0.53,0.78,0.78)
	line.queue_redraw()
	await UI.frames(tree, 4)
	var before = E.snapshot(line)
	await A.tool(h, "scissors")
	var at: Vector2 = w.canvas.global_position + h.canvas_for(line)*source.matrix*source.curve.sample(0, 0.5)
	A.click(at)
	await UI.frames(tree, 6)
	assert(line.document.shapes.size() == 2, w.notice.text)
	var pieces = line.document.shapes
	assert(pieces[0].svg_id == source.svg_id and pieces[1].svg_id != source.svg_id)
	assert(pieces[0].point_ids[0] == source.point_ids[0] and pieces[1].point_ids[-1] == source.point_ids[-1])
	assert(pieces[0].point_ids[-1] != pieces[1].point_ids[0])
	var peak := 0.0
	var paint := 0.0
	var profile = Profile.prepare(source)
	for k in 2:
		var piece = pieces[k]
		assert(piece.stroke == source.stroke and piece.width == source.width and piece.matrix == source.matrix)
		var split = Profile.prepare(piece)
		for i in 101:
			var u := float(i)/100.0
			var t := (u+k)*0.5
			peak = maxf(peak, source.curve.sample(0,t).distance_to(piece.curve.sample(0,u)))
			paint = maxf(paint, Profile.sample(profile,t).distance_to(Profile.sample(split,u)))
	print("TRACE split max position ", peak, " max width/alpha ", paint)
	assert(peak < 0.002 and paint < 0.0001)
	assert(History.native(w) and E.snapshot(line) == before and History.native(w, true))
	await UI.frames(tree, 4)
	E.key(KEY_N)
	await UI.frames(tree, 8)
	assert(w.mode == "nodes")
	if h.nodes.active != 1:
		await A.option(h, w.paths, 1, w.toolbar_view.scroll)
	assert(h.nodes.active == 1)
	var left_before = E.snapshot(line)[0]
	var tip = A.point(h, line, 1, 1)
	A.drag(tip, tip + Vector2(20, 38))
	await UI.frames(tree, 6)
	assert(E.snapshot(line)[0] == left_before and A.point(h, line, 1, 1).distance_to(tip + Vector2(20,38)) < 0.1)
	print("PASS V-bent cubic cut with independently editable Nodes, original endpoints and stable material IDs")
	await cut_again(h, line, history)
	await fills(h, line, origin, history)
	tree.quit()


static func cut_again(h, line, history):
	var w = h.edit_screen
	var tree = h.get_tree()
	await A.tool(h, "pick")
	if w.targets.selected != 0:
		await A.option(h, w.targets, 0, w.toolbar_view.scroll)
	var s = line.document.shapes[1]
	var at = w.canvas.global_position + h.canvas_for(line)*s.matrix*s.curve.sample(0,0.5)
	A.click(at)
	await UI.frames(tree, 5)
	assert(not h.picking.path_intent())
	var old = line.document
	var version = history.get_version()
	await A.tool(h, "scissors")
	A.click(at)
	await UI.frames(tree, 4)
	assert(history.get_version() == version and is_same(old, line.document))
	assert(h.picking.scissors.message != "" and w.notice.text == h.picking.scissors.message)
	assert(w.targets.get_item_text(1) in w.notice.text)
	E.key(KEY_V)
	await UI.frames(tree, 4)
	await A.option(h, w.targets, 1, w.toolbar_view.scroll)
	A.click(at)
	await UI.frames(tree, 4)
	assert(h.picking.path_primary().shape == s)
	await A.tool(h, "scissors")
	A.click(at)
	await UI.frames(tree, 4)
	assert(line.document.shapes.size() == 3 and line.document.shapes[0] == old.shapes[0], w.notice.text)
	assert(line.document.shapes[1].svg_id == s.svg_id and line.document.shapes[2].svg_id != s.svg_id)
	assert(History.native(w) and is_same(line.document, old))
	E.key(KEY_V)
	await UI.frames(tree, 5)
	await A.option(h, w.targets, 0, w.toolbar_view.scroll)
	print("PASS multi-path needs explicit V / Curve, one selected piece splits and undoes independently")


static func cut_box(a: Vector2, b: Vector2, ellipse := false, equal := false):
	E.button(a, true, MOUSE_BUTTON_LEFT, 0, equal, ellipse)
	E.motion(a,b)
	E.button(b, false, MOUSE_BUTTON_LEFT, 0, equal, ellipse)


static func protect(h, art, peer, a: Vector2, b: Vector2, history):
	var w = h.edit_screen
	var root = EditorInterface.get_edited_scene_root()
	var old = art.document
	var version = history.get_version()
	var refuse = func():
		cut_box(a,b)
		assert(is_same(art.document, old) and history.get_version() == version)
		assert(h.picking.scissors.drag.is_empty() and not h.picking.scissors.message.is_empty())
	art.set_meta("animate_slot", 1)
	refuse.call()
	art.remove_meta("animate_slot")
	var id = old.shapes[0].svg_id
	art.parameters["@test"] = {"tracks": {id: {}}}
	refuse.call()
	art.parameters.erase("@test")
	var peer_doc = peer.document
	peer.document = {"shapes": [old.shapes[0]]}
	refuse.call()
	peer.document = peer_doc
	var bone := Bone2D.new()
	bone.set_autocalculate_length_and_angle(false)
	art.figure.get_node("Skeleton2D").add_child(bone)
	art.driver = bone
	refuse.call()
	art.driver = null
	bone.free()
	var player := AnimationPlayer.new()
	root.add_child(player)
	var library := AnimationLibrary.new()
	var animation := Animation.new()
	var track := animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, NodePath(str(root.get_path_to(art))+":position"))
	animation.track_insert_key(track, 0, art.position)
	library.add_animation("Move",animation)
	player.add_animation_library("",library)
	refuse.call()
	assert(animation.track_get_key_value(track,0) == art.position)
	player.free()
	E.button(a,true)
	E.motion(a,b)
	assert(not h.picking.scissors.drag.is_empty())
	art.set_meta("_edit_lock_",true)
	E.button(b,false)
	art.remove_meta("_edit_lock_")
	assert(is_same(old,art.document) and history.get_version() == version)
	assert(h.picking.scissors.drag.is_empty())
	for esc in [true,false]:
		E.button(a,true)
		E.motion(a,b)
		assert(not h.picking.scissors.drag.is_empty())
		if esc:
			E.key(KEY_ESCAPE)
		else:
			E.button(b,true,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MASK_LEFT)
			E.button(b,false,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MASK_LEFT)
		E.button(b,false)
		assert(w.mode == "scissors" and h.picking.scissors.drag.is_empty() and is_same(old, art.document))
	cut_box(a, a+Vector2(1,2))
	cut_box(a-Vector2(151,0), a-Vector2(110,-56))
	assert(history.get_version() == version and is_same(old, art.document))
	print("PASS protected shared/rigged/animated artwork, lock mid-drag, cancellation, tiny and missed cutters")


static func new_fill(h, kind: String, corner: Vector2, size: Vector2, color: Color):
	var tree = h.get_tree()
	var w = h.edit_screen
	await A.tool(h, kind)
	if not h.pen.fill_switch.button_pressed:
		await UI.click_button(tree, h.pen.fill_switch, w.toolbar_view.scroll)
	A.drag(corner, corner + size)
	await UI.frames(tree, 7)
	var art = h.chosen
	assert(art.document.shapes.size() == 1)
	var s = art.document.shapes[0]
	assert(s.closed and s.fill.a > 0)
	# Swatches as fixtures, all path creation and changes through Window events.
	s.fill = color
	s.stroke = Color(color.lightened(0.43), 0.96)
	s.width = 4
	art.queue_redraw()
	await A.tool(h, "scissors")
	return art


static func fills(h, line, origin, history):
	var w = h.edit_screen
	var tree = h.get_tree()
	print("TRACE canvas ", w.canvas.size, " origin ", origin)
	var corner = origin + Vector2(0, 180)
	var art = await new_fill(h, "rectangle", corner, Vector2(320,200), Color(0.15,0.66,0.72,0.72))
	var first = corner + Vector2(90, 30)
	var end = first + Vector2(140, 105)
	assert("Ctrl" in w.notice.text and "Shift" in w.notice.text, w.notice.text)
	var old = art.document
	var before := E.snapshot(art)
	var version = history.get_version()
	protect(h, art, line, first, end, history)
	assert(history.get_version() == version)
	# Hold long enough to actually render the cutter and navigate during it.
	E.button(first,true,MOUSE_BUTTON_LEFT,0,true,true)
	var move := InputEventMouseMotion.new()
	move.position = end
	move.global_position = end
	move.relative = end-first
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.shift_pressed = true
	move.ctrl_pressed = true
	Input.parse_input_event(move)
	await UI.frames(tree, 4)
	assert(h.picking.scissors.drag.ellipse and h.picking.scissors.drag.rect.size.is_equal_approx(Vector2(140,140)))
	assert(history.get_version()==version and is_same(art.document,old))
	E.wheel(w.canvas,end,MOUSE_BUTTON_WHEEL_UP)
	await UI.frames(tree,3)
	E.wheel(w.canvas,end,MOUSE_BUTTON_WHEEL_DOWN)
	E.button(end,false,MOUSE_BUTTON_LEFT,0,true,true)
	await UI.frames(tree, 8)
	assert(art.document.shapes.size() == 2, w.notice.text)
	var s = art.document.shapes[0]
	var inner = art.document.shapes[1]
	assert(s.even_odd and inner.compound_owner == s.svg_id and E.snapshot(art)[0] == before[0])
	assert(s.fill == old.shapes[0].fill and s.stroke == old.shapes[0].stroke)
	assert(A.point(h,art,1,0).distance_to(first+Vector2(140,70)) < 0.01)
	assert(A.point(h,art,1,1).distance_to(first+Vector2(70,140)) < 0.01)
	var center = corner + Vector2(160,100)
	var hole = h.picking.geometry(art).filter(func(entry):return entry[3] == 0)
	assert(not hole.is_empty())
	assert(not h.picking.touches(hole[0],center-w.canvas.global_position,[]))
	assert(h.picking.touches(hole[0],center-Vector2(130,0)-w.canvas.global_position,[]))
	var after = art.document
	await UI.click_button(tree,w.undo_button,w.category_scroll)
	assert(history.get_version()==version and is_same(art.document,old))
	await UI.click_button(tree,w.redo_button,w.category_scroll)
	assert(is_same(art.document,after))
	E.key(KEY_N)
	await UI.frames(tree, 6)
	if h.nodes.active != 1:
		await A.option(h,w.paths,1,w.toolbar_view.scroll)
	var anchor = A.point(h,art,1,0)
	A.drag(anchor, anchor+Vector2(21,3))
	await UI.frames(tree, 6)
	assert(E.snapshot(art)[0] == before[0] and A.point(h,art,1,0).distance_to(anchor+Vector2(21,3)) < 0.1)
	assert(History.native(w) and is_same(art.document,after))
	print("PASS Ctrl+Shift disk cuts the fill and hit geometry, round-trips once, inner Nodes edit leaves outer intact")
	var upper = origin + Vector2(430,-20)
	var notch = await new_fill(h,"rectangle",upper,Vector2(310,158),Color(0.86,0.41,0.19,0.84))
	var initial = notch.document
	cut_box(upper+Vector2(251,22), upper+Vector2(369,136), true)
	await UI.frames(tree, 6)
	var edge = notch.document
	assert(edge.shapes.size()==1 and edge.shapes[0].curve.point_count==8, w.notice.text)
	assert(edge.shapes[0].compound_owner.is_empty())
	var mid = range(7).filter(func(j):return A.point(h,notch,0,j).distance_to(upper+Vector2(251,79))<0.01)
	assert(mid.size()==1 and not edge.shapes[0].curve.get_point_out(mid[0]).is_zero_approx())
	assert(not edge.shapes[0].curve.get_point_in(mid[0]).is_zero_approx())
	assert(History.native(w) and is_same(initial,notch.document) and History.native(w,true) and is_same(edge,notch.document))
	var lower = corner + Vector2(430,0)
	var oval = await new_fill(h,"ellipse",lower,Vector2(310,200), Color(0.57,0.43,0.92,0.8))
	cut_box(lower+Vector2(233,149),lower+Vector2(77,51))
	await UI.frames(tree, 6)
	assert(oval.document.shapes.size()==2 and oval.document.shapes[1].curve.get_point_out(0)==Vector2.ZERO, w.notice.text)
	print("PASS Ctrl ellipse rim notch, native history, reverse-drag rectangular hole in an ellipse")
	await save(h, [line, art, notch, oval])
	await move_cut_end(h,line)


static func move_cut_end(h,line):
	var tree = h.get_tree()
	var w = h.edit_screen
	E.key(KEY_V)
	await UI.frames(tree,5)
	await A.option(h,w.targets,1,w.toolbar_view.scroll)
	var s = line.document.shapes[1]
	var at = w.canvas.global_position + h.canvas_for(line)*s.matrix*s.curve.sample(0,0.6)
	A.click(at)
	await UI.frames(tree,6)
	assert(h.picking.path_primary().get("shape") == s)
	E.key(KEY_N)
	await UI.frames(tree,6)
	assert(h.nodes.active == 1)
	var old = line.document
	var left = E.snapshot(line)[0]
	var anchor = A.point(h,line,1,0)
	var target = anchor+Vector2(36,-9)
	A.drag(anchor,target)
	await UI.frames(tree,6)
	assert(A.point(h,line,1,0).distance_to(target)<0.1 and E.snapshot(line)[0] == left)
	await A.tool(h, "scissors")
	if DisplayServer.get_name() != "headless":
		await UI.frames(tree,10)
		var path = "user://scissors_" + TranslationServer.get_tool_locale() + ".png"
		assert(tree.root.get_texture().get_image().save_png(path) == OK)
		print("SHOT ", ProjectSettings.globalize_path(path))
	assert(History.native(w) and is_same(old,line.document))
	print("PASS V / Curve and N move the second coincident cut end independently, then Undo")


static func save(h, drawings):
	var root = EditorInterface.get_edited_scene_root()
	EditorInterface.save_scene_as(OUT,false)
	await UI.frames(h.get_tree(),15)
	assert(root.scene_file_path==OUT and EditorInterface.get_unsaved_scenes().is_empty())
	var saved = ResourceLoader.load(OUT, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	for art in drawings:
		var stored = saved.get_node(root.get_path_to(art))
		assert(stored.document.shapes.size()==art.document.shapes.size())
		assert(stored.transform.is_equal_approx(art.transform))
		for i in art.document.shapes.size():
			var a = art.document.shapes[i]
			var b = stored.document.shapes[i]
			assert(a.svg_id == b.svg_id and a.point_ids==b.point_ids and a.compound_owner==b.compound_owner)
			assert(a.fill.is_equal_approx(b.fill) and a.stroke.is_equal_approx(b.stroke) and a.width == b.width and a.matrix.is_equal_approx(b.matrix))
			for j in a.curve.point_count:
				assert(a.curve.get_point_position(j).distance_to(b.curve.get_point_position(j)) < 0.002)
				assert(a.curve.get_point_in(j).distance_to(b.curve.get_point_in(j)) < 0.002)
				assert(a.curve.get_point_out(j).distance_to(b.curve.get_point_out(j)) < 0.002)
			if not a.closed:
				var p = Profile.prepare(a)
				var q = Profile.prepare(b)
				for k in 51:
					assert(Profile.sample(p,k/50.0).distance_to(Profile.sample(q,k/50.0)) < 0.0001)
	saved.free()
	print("PASS saved and reopened 4 drawings without cache, control points, style, profile, alpha and ownership match")
