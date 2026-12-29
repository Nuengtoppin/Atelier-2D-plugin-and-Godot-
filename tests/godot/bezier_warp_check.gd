@tool
extends RefCounted
const UI=preload("edit20_palette_check.gd")
const I=preload("edit09_check.gd")
const R=preload("edit10_rig_check.gd")
const D=preload("edit12_deform_check.gd")
const Links=preload("edit13_links_check.gd")
const Pick=preload("effect_context_check.gd")
const B=preload("revision_b_check.gd")
const Probe=preload("bezier_warp_runtime.gd")
const NativeHistory=preload("native_history_check_helper.gd")

# Use the actual canvas input router and held wheel, not direct trial() calls.
static func check_all_bezier_controls(w,wt,warp,undo):
	var c=w.canvas
	var baseline=warp.grid.duplicate(true)
	var version=undo.get_version()
	var initial=wt.cubic_points()
	assert(initial.size()==12)
	for index in 12:
		var owners=wt.cubic_owners()
		var grips=wt.cubic_grips(initial,owners)
		var p=grips[index]
		assert(c.drawable_rect().has_point(p) and wt.cubic_hit(p,grips,owners)==index,str([index,p,initial[index],c.drawable_rect()]))
		D.mouse(c,p,true)
		assert(wt.index==index,str([index,wt.index]))
		for delta in [Vector2(7,-4),Vector2(-5,6),Vector2(2,1)]:
			I.motion(c,p+delta,MOUSE_BUTTON_MASK_LEFT)
			assert(wt.index==index and not warp.limited)
			var now=wt.cubic_points()
			assert(now[index].distance_to(initial[index]+delta)<0.02,str([index,delta,now[index]-initial[index]]))
			var affected=[index,(index+1)%12,(index+11)%12] if index%3==0 else [index]
			for j in 12:
				var want=initial[j]+(delta if j in affected else Vector2.ZERO)
				assert(now[j].distance_to(want)<0.02,str([index,j,now[j]-want]))
		R.key(c,KEY_ESCAPE)
		D.mouse(c,p,false)
		assert(wt.index<0 and warp.grid==baseline and undo.get_version()==version)
	print("PASS Willow §6.10 all four anchors and eight tangent handles reverse independently, Escape restores")

	# Push one tangent beyond the permitted fold, then reverse to a simple
	# legal point without releasing the capture. The contour must resume control.
	var p=wt.cubic_points()[1]
	D.mouse(c,p,true)
	I.motion(c,p+Vector2(0,2400),MOUSE_BUTTON_MASK_LEFT)
	assert(wt.index==1 and not warp.limited and wt.cubic_points()[1].distance_to(p)<2300)
	var q=p+Vector2(4,-8)
	I.motion(c,q,MOUSE_BUTTON_MASK_LEFT)
	assert(wt.index==1 and wt.cubic_points()[1].distance_to(q)<0.02)
	# Wheel at the held handle is cursor anchored. Resample after zoom and
	# then release with an additional movement not previously delivered.
	var zoom_before=c.zoom
	I.mouse(c,q,MOUSE_BUTTON_WHEEL_UP,true)
	assert(c.zoom>zoom_before and c.held and wt.index==1)
	assert(wt.cubic_points()[1].distance_to(q)<0.02)
	var r=q+Vector2(-3,4)
	I.motion(c,r,MOUSE_BUTTON_MASK_LEFT)
	assert(wt.cubic_points()[1].distance_to(r)<0.02)
	I.mouse(c,r,MOUSE_BUTTON_WHEEL_DOWN,true)
	assert(is_equal_approx(c.zoom,zoom_before) and wt.index==1 and wt.cubic_points()[1].distance_to(r)<0.02)
	var pan=Vector2(13,9)
	I.mouse(c,r,MOUSE_BUTTON_MIDDLE,true)
	I.motion(c,r+pan,MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE)
	I.mouse(c,r+pan,MOUSE_BUTTON_MIDDLE,false)
	assert(c.held and wt.index==1 and wt.cubic_points()[1].distance_to(r+pan)<0.02)
	I.mouse(c,r+pan,MOUSE_BUTTON_MIDDLE,true)
	I.motion(c,r,MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE)
	I.mouse(c,r,MOUSE_BUTTON_MIDDLE,false)
	assert(c.held and wt.cubic_points()[1].distance_to(r)<0.02)
	var final=r+Vector2(2,3)
	D.mouse(c,final,false)
	assert(wt.index<0 and not c.held and wt.cubic_points()[1].distance_to(final)<0.02)
	var edited=warp.grid.duplicate(true)
	assert(edited!=baseline and undo.get_version()==version+1)
	assert(NativeHistory.native(w) and warp.grid==baseline)
	assert(NativeHistory.native(w,true) and warp.grid==edited)
	assert(NativeHistory.native(w) and warp.grid==baseline)
	print("PASS Willow §6.10 fold bound reverses immediately, held wheel preserves handle, final sample commits one Undo/Redo")

static func pick_mode(tree, w, wt, id: int):
	# Let the toolbar settle after inserting/removing the Clear action.
	await UI.frames(tree,5)
	assert(not wt.cubic.visible and not wt.handles.level.visible and not wt.pick_button.visible)
	assert(w.toolbar_view.row.is_ancestor_of(wt.menu_button))
	await UI.click_button(tree, wt.menu_button, w.toolbar_view.scroll)
	var popup: PopupMenu = wt.menu_button.get_popup()
	await UI.select_item(tree, popup, popup.get_item_index(id))
	assert(wt.cubic.button_pressed == (id >= 10))
	if id < 10:
		assert(wt.handles.level.selected == id and wt.handles.radius.is_visible_in_tree())
		assert(w.toolbar_view.row.is_ancestor_of(wt.handles.strength))
	else:
		assert(not wt.handles.radius.visible and not wt.handles.bar.visible)


static func profile_single(tree,w,wt,art,undo):
	var mouse=preload("xy_pin_check.gd")
	var c=w.canvas
	w.choose("pick")
	await UI.frames(tree)
	await UI.click_button(tree,w.commands.warp,w.palette_scroll)
	assert(art.warp and wt.divisions==2 and wt.members==[art])
	var start=wt.cubic_grips(wt.cubic_points(),wt.cubic_owners())[9]+c.global_position
	var initial=art.warp.grid.duplicate(true)
	var version=undo.get_version()
	var dispatch=[]
	var frames=[]
	var last=0
	mouse.mouse(tree,start,true)
	assert(wt.index==9)
	for i in 44:
		var e=InputEventMouseMotion.new()
		e.position=start+Vector2(0,0.2*(i+1))
		e.global_position=e.position
		e.relative=Vector2(0,0.2)
		e.button_mask=MOUSE_BUTTON_MASK_LEFT
		var began=Time.get_ticks_usec()
		tree.root.push_input(e,true)
		var took=Time.get_ticks_usec()-began
		assert(wt.index==9 and wt.limited_dir==Vector2.ZERO)
		await RenderingServer.frame_post_draw
		var now=Time.get_ticks_usec()
		if i>=4:
			frames.append(now-last)
			dispatch.append(took)
		last=now
	frames.sort()
	dispatch.sort()
	print("PROFILE single rectangle, Window input median/p95 us ",dispatch[19],"/",dispatch[37]," frame median/p95 us ",frames[19],"/",frames[37])
	R.key(c,KEY_ESCAPE)
	mouse.mouse(tree,start+Vector2(0,8.8),false)
	assert(art.warp.grid==initial and undo.get_version()==version)
	await UI.click_button(tree,w.done_button,w.exit_scroll)
	assert(NativeHistory.native(w) and not art.warp)
	await UI.frames(tree,5)

static func profile_limit(tree,canvas,wt,n,k,points):
	var logical=points[k]
	var owners=wt.cubic_owners()
	var grips=wt.cubic_grips(points,owners)
	var start=grips[k]
	assert(canvas.drawable_rect().has_point(start) and wt.cubic_hit(start,grips,owners)==k,str([n,k,start,logical,canvas.drawable_rect()]))
	var inward=(points[0]-logical)*3.0
	for clipped in [false,true]:
		var inputs=[]
		var frames=[]
		var last=0
		D.mouse(canvas,start,true)
		for sample in 24:
			var movement=inward+Vector2(0,sample-12) if clipped else Vector2(0,sample*0.4)
			var tick=Time.get_ticks_usec()
			I.motion(canvas,start+movement,1)
			inputs.append(Time.get_ticks_usec()-tick)
			assert(wt.index==k and not wt.warp.limited)
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				var now=Time.get_ticks_usec()
				if sample>=4:frames.append(now-last)
				last=now
		if clipped:
			assert(not wt.limited_dir.is_zero_approx())
			# Independent full-field bisection at the last angle. A speedup
			# must not buy time by stopping noticeably short of the limit.
			var probe=wt.Warp.new()
			probe.grid=wt.prior.duplicate(true)
			var delta=inward+Vector2(0,11)
			var local=wt.matrix().affine_inverse().basis_xform(delta)
			var lo=0.0
			var hi=1.0
			for j in 14:
				var candidate=wt.prior.duplicate(true)
				var net=PackedVector2Array()
				net.resize(points.size())
				var mid=(lo+hi)*0.5
				net[k]=local*mid
				candidate[wt.Bezier.NET]=net
				candidate[wt.Bezier.KEY]=wt.Bezier.offsets(wt.prior)
				if probe.try_grid(candidate):lo=mid
				else:hi=mid
			var error=wt.cubic_points()[k].distance_to(logical+delta*lo)
			print("PROFILE Bezier ",n," limit deviation px ",error)
			assert(error<0.25)
		I.motion(canvas,start+Vector2(5,-4),1)
		assert(wt.cubic_points()[k].distance_to(logical+Vector2(5,-4))<0.02)
		R.key(canvas,KEY_ESCAPE)
		D.mouse(canvas,start,false)
		inputs.sort()
		frames.sort()
		print("PROFILE Bezier ",n," clipped=",clipped," input median/p95 us ",inputs[11],"/",inputs[22]," frame median/p95 us ",[frames[9],frames[18]] if frames else [])
	print("PASS Bezier ",n," constrained tangent tracks a new angle and reverses immediately")

static func repick_tangent(tree,w,wt,warp,undo,n,points,k):
	var mouse=preload("xy_pin_check.gd")
	var canvas=w.canvas
	var corner=points[0]
	var offset=canvas.global_position
	var version=undo.get_version()
	var base=warp.grid.duplicate(true)
	var start=wt.cubic_grips(points,wt.cubic_owners())[k]
	mouse.drag(tree,offset+start,offset+start+corner-points[k])
	await UI.frames(tree,4)
	var closed=wt.cubic_points()
	assert(closed[k].distance_to(corner)<0.01 and undo.get_version()==version+1)
	var net=warp.grid.duplicate(true)
	var owners=wt.cubic_owners()
	var grips=wt.cubic_grips(closed,owners)
	var grip=grips[k]
	assert(grip.distance_to(corner)>14*wt.Giz.scale_ui())
	var hover=InputEventMouseMotion.new()
	hover.global_position=offset+grip
	hover.position=hover.global_position
	tree.root.push_input(hover,true)
	await UI.frames(tree,3)
	assert(wt.cubic_hover==k)
	if DisplayServer.get_name()!="headless":
		assert(tree.root.get_texture().get_image().save_png("res://tests/proof/BezierRepick%d.png"%n)==OK)
	mouse.mouse(tree,offset+corner,true)
	assert(wt.index==0)
	mouse.mouse(tree,offset+corner,false)
	mouse.mouse(tree,offset+grip,true)
	assert(wt.index==k)
	var step=Vector2(8,-3)
	I.motion(canvas,grip+step,1)
	assert(wt.cubic_points()[k].distance_to(corner+step)<0.02)
	assert(wt.cubic_points()[0].distance_to(corner)<0.02)
	R.key(canvas,KEY_ESCAPE)
	mouse.mouse(tree,offset+grip+step,false)
	assert(warp.grid==net and undo.get_version()==version+1 and wt.index<0)
	mouse.drag(tree,offset+grip,offset+grip+step)
	assert(wt.cubic_points()[k].distance_to(corner+step)<0.02)
	assert(NativeHistory.native(w) and warp.grid==net)
	assert(NativeHistory.native(w) and warp.grid==base)
	var tied=PackedVector2Array([Vector2(2,0),Vector2(-2,0)])
	assert(wt.cubic_hit(Vector2.ZERO,tied,PackedInt32Array([1,1]))==1)
	print("PASS Bezier ",n," collapsed grip and anchor hover, independent repick, Escape and native Undo")

static func check_anchor_history(w, wt, warp, history):
	var c = w.canvas
	var base = warp.grid.duplicate(true)
	var version = history.get_version()
	var sample = base.box.position + base.box.size * Vector2(0.25, 0.5)
	var step = wt.matrix().basis_xform(Vector2(0, 24))
	var center = wt.cubic_points()[4]
	D.drag(c, center, center + step)
	assert((warp.map(sample) - sample).distance_to(Vector2(0, 15)) < 0.01)
	var direct = warp.field.posed.duplicate()
	var direct_grips = wt.cubic_points()
	assert(NativeHistory.native(w) and warp.grid == base)

	# Two releases leave an authored net even when the tangent is back at rest.
	var k = wt.Bezier.edge_index(2, 1, 0, false)
	var start = wt.cubic_grips(wt.cubic_points(), wt.cubic_owners())[k]
	var end = start - wt.matrix().basis_xform(Vector2(0, 8))
	D.drag(c, start, end)
	assert(warp.grid[wt.Bezier.NET][k].distance_to(Vector2(0, -8)) < 0.01)
	D.drag(c, end, start)
	assert(warp.grid[wt.Bezier.NET][k].length() < 0.01)
	var restored = warp.grid.duplicate(true)
	# A base move must still use the nonlinear fold guard with a net present.
	D.mouse(c, center, true)
	I.motion(c, center + step * 12, MOUSE_BUTTON_MASK_LEFT)
	assert(wt.index == 4 and not warp.limited and warp.grid != restored)
	assert(warp.grid.delta[4].length() < 24 * 12 and warp.grid[wt.Bezier.NET][4] == Vector2.ZERO)
	R.key(c, KEY_ESCAPE)
	D.mouse(c, center, false)
	assert(warp.grid == restored and history.get_version() == version + 2)
	D.drag(c, center, center + step)
	assert(not warp.limited and history.get_version() == version + 3)
	assert((warp.map(sample) - sample).distance_to(Vector2(0, 15)) < 0.01)
	var grips = wt.cubic_points()
	for i in direct_grips.size(): assert(direct_grips[i].distance_to(grips[i]) < 0.02)
	for i in direct.size(): assert(direct[i].distance_to(warp.field.posed[i]) < 0.02)
	var edited = warp.grid.duplicate(true)
	assert(NativeHistory.native(w) and warp.grid == restored)
	assert(NativeHistory.native(w, true) and warp.grid == edited)
	for i in 3: assert(NativeHistory.native(w))
	assert(warp.grid == base and history.get_version() == version)

	# A saved 2x2 net with a nonzero anchor uses the original Coons offset.
	var legacy = wt.Warp.new()
	var data = base.duplicate(true)
	var net = PackedVector2Array()
	net.resize(wt.Bezier.net_size(2))
	net[4] = Vector2(0, 24)
	data[wt.Bezier.KEY] = wt.Bezier.offsets(base)
	data[wt.Bezier.NET] = net
	legacy.grid = data
	var path = "res://tests/proof/LegacyWarpAnchor.tres"
	assert(ResourceSaver.save(legacy, path) == OK)
	var loaded = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert(loaded.grid == data and loaded.field.posed == legacy.field.posed)
	assert((loaded.map(sample) - sample).distance_to(Vector2(0, 12)) < 0.01)
	wt.apply(loaded.grid, "QA legacy Warp")
	var old_center = wt.cubic_points()[4]
	D.drag(c, old_center, old_center - wt.matrix().basis_xform(Vector2(0, 8)))
	assert(warp.grid.delta == base.delta and warp.grid[wt.Bezier.NET][4].distance_to(Vector2(0, 16)) < 0.01)
	assert(NativeHistory.native(w) and warp.grid == data and warp.field.posed == loaded.field.posed)
	assert(NativeHistory.native(w) and warp.grid == base and history.get_version() == version)
	print("PASS Warp 2x2 anchor independent of tangent history, dense field, grips, legacy reload and Undo")


static func paths_for_frame(h, wt):
	var paths = []
	for art in wt.members:
		var s = art.document.shapes[0]
		paths.append(h.canvas_for(art) * s.matrix * art.contour(s))
	return paths

# Verify both a flat base and a previously bent base, using the exact hit
# coordinates and the visible paths as well as all 65 x 65 field samples.
static func check_frame(h, warp, history, n, bend):
	var tree = h.get_tree()
	var wt = h.warp_tool
	var w = h.edit_screen
	var c = w.canvas
	var mouse = preload("xy_pin_check.gd")
	var base = warp.grid.duplicate(true)
	var version = history.get_version()
	var zoom = c.zoom
	var offset = c.offset
	var view = c.drawable_rect()
	var bounds = Rect2(wt.points()[0], Vector2.ZERO)
	for p in wt.points(): bounds = bounds.expand(p)
	c.offset += view.get_center() - bounds.get_center()
	c.zoom_at(view.get_center(), minf(1.0, 0.58 * minf(view.size.x, view.size.y) / bounds.size.length()))
	if n == 2: check_anchor_history(w, wt, warp, history)
	if bend != Vector2.ZERO:
		var start = wt.points()[4]
		D.drag(c, start, start + wt.matrix().basis_xform(bend))
		assert(warp.grid.delta[4].distance_to(bend) < 0.01)
		version += 1
	if n == 3: await pick_mode(tree, w, wt, 13)
	var tangent = wt.Bezier.edge_index(n, 1, 0, false)
	for k in [tangent, n + 2]:
		var point = wt.cubic_grips(wt.cubic_points(), wt.cubic_owners())[k]
		assert(view.has_point(point))
		var at = c.global_position + point
		var shift = Vector2(0, -20) if k == tangent else Vector2(5, 3)
		mouse.drag(tree, at, at + wt.matrix().basis_xform(shift))
		if n == 2 and k == 4:
			assert(warp.grid.delta[k].distance_to(bend + shift) < 0.01)
			assert(warp.grid[wt.Bezier.NET][k] == Vector2.ZERO)
		else:
			assert(warp.grid[wt.Bezier.NET][k].distance_to(shift) < 0.01)
	assert(history.get_version() == version + 2 and warp.grid.has(wt.Bezier.NET))
	await pick_mode(tree, w, wt, wt.handles.FRAME)
	wt.prepare_handles()
	for degrees in [30, 15, 0]:
		var before = wt.handles.frame_layout(wt.points())
		var angle = deg_to_rad(float(degrees))
		var factor = 1.0 if degrees else 1.08
		var pivot = before.pivot
		var point = before.rotate if degrees else before.scale
		var goal = pivot + (point - pivot).rotated(angle) * factor
		assert(c.drawable_rect().has_point(point) and c.drawable_rect().has_point(goal))
		var knots = wt.cubic_points()
		var contours = paths_for_frame(h, wt)
		var dense = wt.matrix() * warp.field.posed
		var previous = history.get_version()
		mouse.mouse(tree, c.global_position + point, true)
		assert(wt.index >= 0 and wt.handles.mode == (wt.handles.ROTATE if degrees else wt.handles.SCALE))
		I.motion(c, goal, MOUSE_BUTTON_MASK_LEFT)
		mouse.mouse(tree, c.global_position + goal, false)
		assert(history.get_version() == previous + 1 and wt.index == -1 and not warp.limited)
		var after = wt.handles.frame_layout(wt.points())
		assert(absf(angle_difference(before.xf.x.angle() + angle, after.xf.x.angle())) < 0.0001)
		assert(after.pivot.distance_to(pivot) < 0.03)
		var next_knots = wt.cubic_points()
		var next_dense = wt.matrix() * warp.field.posed
		var grip_err := 0.0
		for i in knots.size():
			var expected = pivot + (knots[i] - pivot).rotated(angle) * factor
			grip_err = maxf(grip_err, expected.distance_to(next_knots[i]))
		var error := 0.0
		for i in dense.size():
			var expected = pivot + (dense[i] - pivot).rotated(angle) * factor
			error = maxf(error, expected.distance_to(next_dense[i]))
		var next_paths = paths_for_frame(h, wt)
		for j in contours.size():
			assert(contours[j].size() == next_paths[j].size())
			for i in contours[j].size():
				var expected = pivot + (contours[j][i] - pivot).rotated(angle) * factor
				error = maxf(error, expected.distance_to(next_paths[j][i]))
		assert(error < 0.05 and grip_err < 0.05, str([n, bend, degrees, error, grip_err]))
		if degrees == 30:
			var old_zoom = c.zoom
			I.mouse(c, pivot, MOUSE_BUTTON_WHEEL_UP, true)
			assert(c.zoom > old_zoom)
			var zoomed = wt.handles.frame_layout(wt.points())
			assert(zoomed.xf.x.is_equal_approx(after.xf.x))
	assert(history.get_version() == version + 5)
	var rotated = warp.grid.duplicate(true)
	var shape = wt.handles.frame_layout(wt.points())
	assert(absf(angle_difference(shape.xf.x.angle(), PI / 4)) < 0.0001)
	var outside = wt.handles.bounds(wt.points()).position + Vector2.ONE * 5
	assert(c.drawable_rect().has_point(outside))
	D.mouse(c, outside, true)
	assert(wt.index < 0)
	D.mouse(c, outside, false)
	var move = Vector2(9, -3)
	D.drag(c, shape.pivot, shape.pivot + move)
	assert(wt.handles.frame_layout(wt.points()).pivot.distance_to(shape.pivot + move) < 0.03)
	assert(NativeHistory.native(w) and warp.grid == rotated)
	if n == 3:
		var layers = h.workspace.layers
		var rows = preload("deformer_layers_check.gd")
		var paths = paths_for_frame(h, wt)
		await rows.click(h, rows.find(layers, "warp", warp), layers.deformers.HANDLES)
		assert(not h.effect_context.overlay_visible() and warp.active and paths_for_frame(h, wt) == paths)
		D.drag(c, shape.pivot, shape.pivot + move)
		assert(warp.grid == rotated and history.get_version() == version + 5)
		await rows.click(h, rows.find(layers, "warp", warp), layers.deformers.HANDLES)
		assert(h.effect_context.overlay_visible() and paths_for_frame(h, wt) == paths)
	for use_escape in [true, false]:
		var at = shape.rotate
		D.mouse(c, at, true)
		I.motion(c, at + Vector2(12, -7), MOUSE_BUTTON_MASK_LEFT)
		assert(wt.index >= 0 and warp.grid != rotated)
		if use_escape: R.key(c, KEY_ESCAPE)
		else: I.mouse(c, at, MOUSE_BUTTON_RIGHT, true)
		D.mouse(c, at, false)
		assert(warp.grid == rotated and history.get_version() == version + 5)
	var path = "res://tests/proof/OrientedWarp.tres"
	assert(ResourceSaver.save(warp, path) == OK)
	var reloaded = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert(reloaded.grid == rotated and reloaded.field.posed == warp.field.posed)
	var saved = reloaded.field.posed.duplicate()
	if DisplayServer.get_name() != "headless":
		c.queue_redraw()
		await RenderingServer.frame_post_draw
		assert(tree.root.get_texture().get_image().save_png("res://tests/proof/OrientedWarp.png") == OK)
	assert(NativeHistory.native(w) and NativeHistory.native(w, true) and warp.grid == rotated)
	for i in 5: assert(NativeHistory.native(w))
	if bend != Vector2.ZERO:
		assert(NativeHistory.native(w))
		version -= 1
	assert(warp.grid == base and history.get_version() == version)
	c.zoom = zoom
	c.offset = offset
	c.queue_redraw()
	await pick_mode(tree, w, wt, 12)
	print("PASS Bézier ", n, " bent tangent and knot, oriented 30 + 15 across zoom, scale, hit, geometry and Undo")
	return saved


static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await UI.frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and not root.get_child_count())
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,22)
	var w=h.edit_screen
	var canvas=w.canvas
	var ctx=h.effect_context
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	var xf=h.canvas_for(fig)
	w.draw_buttons.rectangle.pressed.emit()
	D.drag(canvas,xf*Vector2(650,270),xf*Vector2(713,350))
	var neighbor=h.chosen
	var unaffected=neighbor.contour(neighbor.document.shapes[0])
	var neighbor_transform=neighbor.transform
	if DisplayServer.get_name()!="headless":
		await profile_single(tree,w,h.warp_tool,neighbor,undo)
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.rectangle.pressed.emit()
	D.drag(canvas,xf*Vector2(240,210),xf*Vector2(610,410))
	var a=h.chosen
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.ellipse.pressed.emit()
	D.drag(canvas,xf*Vector2(350,211),xf*Vector2(430,285))
	var b=h.chosen
	var s=a.document.shapes[0]
	var e=b.document.shapes[0]
	var ids=[s.point_ids.duplicate(),e.point_ids.duplicate()]
	w.choose("nodes")
	await UI.frames(tree)
	Links.point_menu(h,3,31)
	var edge=Links.candidate(h.nodes,a)
	var dest=edge.path[0].lerp(edge.path[1],0.4)
	Links.drag(canvas,h.nodes.matrix()*e.curve.get_point_position(3),dest)
	assert(b.slide_guide==a and b.effects.slide.index==3)
	var link=b.effects.duplicate(true)
	w.choose("pick")
	h.picking.select_nodes([a,b])
	await UI.frames(tree)
	var unassigned=undo.get_version()
	await UI.click_button(tree,w.commands.warp,w.palette_scroll)
	await UI.frames(tree)
	var wt=h.warp_tool
	var warp=a.warp
	assert(warp and b.warp==warp and not neighbor.warp and undo.get_version()==unassigned+1)
	assert(wt.members.size()==2 and a in wt.members and b in wt.members)
	var targets=w.toolbar_view.target.tooltip_text.split("\n")
	assert(targets.size()==2 and str(root.get_path_to(a)) in targets and str(root.get_path_to(b)) in targets)
	assert(w.cancel_button.text==wt.L10n.pair("Выйти","Exit") and "Ctrl+Z" in w.cancel_button.tooltip_text)
	assert(w.done_button.text==wt.L10n.pair("Сохранить правки","Keep edits") and "Ctrl+Z" in w.done_button.tooltip_text)
	assert(wt.cubic.button_pressed and wt.divisions==2)
	# An exit after assignment alone must leave exactly one Undo action.
	await UI.click_button(tree,w.cancel_button,w.exit_scroll)
	assert(w.mode=="pick" and a.warp==warp and undo.get_version()==unassigned+1)
	assert(NativeHistory.native(w) and not a.warp and not b.warp and not neighbor.warp)
	assert(NativeHistory.native(w,true) and a.warp==warp and b.warp==warp and not neighbor.warp)
	await preload("deformer_layers_check.gd").warp_row(h, a, b, neighbor, undo)
	h.picking.select_nodes([a,b])
	await UI.frames(tree)
	await UI.click_button(tree,w.commands.warp,w.palette_scroll)
	await UI.frames(tree)
	if not wt.cubic.button_pressed or wt.divisions!=2:await pick_mode(tree,w,wt,12)
	print("PASS Warp assignment and Exit are independent of gesture history, members A and B exclude neighbor C")
	await check_frame(h, warp, undo, 2, Vector2.ZERO)
	var rotated_field = await check_frame(h, warp, undo, 3, Vector2(16, 8))
	var p=wt.points()[4]
	D.drag(canvas,p,p+Vector2(2,1))
	var base=warp.grid.duplicate(true)
	w.choose("pick")
	h.picking.select_nodes([a,b])
	w.choose("group_keys")
	var g=h.group_keys
	Pick.choose(g.source,g.source.item_count-1)
	g.title.text="Bend"
	g.begin_button.pressed.emit()
	assert(g.active)
	var control=g.bone
	g.pose_slider.value=100
	for art in [a,b]:
		for i in g.channel_target.item_count:
			if g.channel_target.get_item_metadata(i)==art:Pick.choose(g.channel_target,i);break
		for i in g.channel_kind.item_count:
			if g.channel_kind.get_item_metadata(i)=="warp":Pick.choose(g.channel_kind,i);break
		g.channel_value.value=20
		g.channel_apply.pressed.emit()
		assert(g.channel_drafts[art].warp==20)
	g.commit_button.pressed.emit()
	g.finish_button.pressed.emit()
	var keys=a.parameters.duplicate(true)
	control.value=0
	w.choose("pick")
	h.picking.select_nodes([a,b])
	w.modes.warp.pressed.emit()
	await UI.frames(tree)
	assert(warp.grid==base and not wt.cubic.disabled)
	if DisplayServer.get_name()!="headless":
		print("PROFILE focused=",DisplayServer.window_is_focused()," idle=",OS.low_processor_usage_mode," sleep_us=",OS.low_processor_usage_mode_sleep_usec," vsync=",DisplayServer.window_get_vsync_mode()," fps_limit=",Engine.max_fps)
		var flat=[]
		for i in 20:
			var started=Time.get_ticks_usec()
			canvas.queue_redraw()
			await RenderingServer.frame_post_draw
			flat.append(Time.get_ticks_usec()-started)
		flat.sort()
		print("PROFILE no gesture redraw median/p95 us ",flat[9],"/",flat[18])
	var before_modes = undo.get_version()
	await pick_mode(tree, w, wt, wt.handles.BROAD)
	assert(wt.handles.radius.value == 55)
	await pick_mode(tree, w, wt, wt.handles.DETAIL)
	for n in [2,3]:
		await pick_mode(tree,w,wt,10+n)
		var points=wt.cubic_points()
		assert(points.size()==wt.Bezier.net_size(n))
		var k=(n+1)*(n+1)
		await profile_limit(tree,canvas,wt,n,k,points)
		await repick_tangent(tree,w,wt,warp,undo,n,points,k)
		assert(warp.grid==base)
		before_modes=undo.get_version()
		var timings=[]
		for i in points.size():
			var owners=wt.cubic_owners()
			var grips=wt.cubic_grips(points,owners)
			var start=grips[i]
			var movement=Vector2(2,1)
			var end=start+movement
			assert(canvas.drawable_rect().has_point(start) and wt.cubic_hit(start,grips,owners)==i,str([n,i,start,points[i],canvas.drawable_rect()]))
			D.mouse(canvas,start,true)
			assert(wt.index==i,str([n,i,wt.index,start,points[i],canvas.drawable_rect()]))
			var tick=Time.get_ticks_usec()
			I.motion(canvas,end,1)
			timings.append(Time.get_ticks_usec()-tick)
			assert(wt.cubic_points()[i].distance_to(points[i]+movement)<0.02 and not warp.limited)
			R.key(canvas,KEY_ESCAPE)
			D.mouse(canvas,end,false)
			assert(warp.grid==base)
		timings.sort()
		print("PROFILE Bezier ",n," all handles input us median/p95 ",timings[timings.size()/2],"/",timings[int(timings.size()*0.95)])
		assert(undo.get_version()==before_modes)
		var interior=wt.cubic_grips(points,wt.cubic_owners())[n+2 if n==3 else 13]
		var old=a.contour(s)
		D.drag(canvas,interior,interior+Vector2(5,-3))
		assert(warp.grid.has(wt.Bezier.NET) and a.contour(s)!=old)
		assert(warp.field.cells==Vector2i(64,64))
		var probe=wt.Warp.new()
		probe.grid=warp.grid.duplicate(true)
		var compute=[]
		for repeat in 12:
			var began=Time.get_ticks_usec()
			assert(probe.try_grid(warp.grid))
			compute.append(Time.get_ticks_usec()-began)
		compute.sort()
		print("PROFILE Bezier ",n," isolated field build us median ",compute[6])
		var file_path="res://tests/proof/BezierNet%d.tres"%n
		assert(ResourceSaver.save(warp,file_path)==OK)
		var loaded=ResourceLoader.load(file_path,"",ResourceLoader.CACHE_MODE_IGNORE)
		assert(loaded.grid==warp.grid and loaded.field.posed==warp.field.posed)
		await pick_mode(tree,w,wt,wt.handles.FRAME)
		var center=wt.points()[4]
		var before_frame=warp.grid.duplicate(true)
		D.drag(canvas,center,center+Vector2(3,2))
		assert(warp.grid[wt.Bezier.NET]==before_frame[wt.Bezier.NET] and wt.points()[4].distance_to(center+Vector2(3,2))<0.02)
		undo.undo()
		assert(warp.grid==before_frame)
		await pick_mode(tree,w,wt,10+n)
		# Commit without cancelling between controls. Each release must free
		# capture and the next press must start from the newly posed handle.
		for i in points.size():
			var current=wt.cubic_points()
			var owners=wt.cubic_owners()
			var grips=wt.cubic_grips(current,owners)
			var start=grips[i]
			var movement=Vector2(1,-1)
			var end=start+movement
			assert(canvas.drawable_rect().has_point(start) and wt.cubic_hit(start,grips,owners)==i,str([n,i,start,current[i],canvas.drawable_rect()]))
			D.drag(canvas,start,end)
			assert(wt.index<0 and not canvas.held and wt.cubic_points()[i].distance_to(current[i]+movement)<0.02,str([n,i]))
		for i in points.size()+1:undo.undo()
		assert(warp.grid==base)
		before_modes=undo.get_version()
	print("PASS Bezier 2x2 and 3x3 shared anchors, tangent drag, cancel, internal displacement and Undo")
	await pick_mode(tree, w, wt, 10)
	assert(undo.get_version() == before_modes)
	assert(wt.cubic.button_pressed and warp.grid==base)
	var original=a.contour(s)
	var ellipse=b.contour(e)
	var pts=wt.cubic_points()
	p=pts[1]
	var q=p+wt.matrix().basis_xform(Vector2(10,-87)) # Fixed cage-local displacement, independent of fit/zoom.
	D.mouse(canvas,p,true)
	I.motion(canvas,q,1)
	assert(wt.index==1 and warp.grid.has("bezier_v1") and a.contour(s)!=original)
	assert(wt.cubic_points()[0]==pts[0] and wt.cubic_points()[11]==pts[11])
	assert(ctx.finish_context(true) and warp.grid==base)
	w.modes.warp.pressed.emit()
	await UI.frames(tree)
	if not wt.cubic.button_pressed:await pick_mode(tree, w, wt, 10)
	p=wt.cubic_points()[1]
	D.mouse(canvas,p,true)
	var times=[]
	var frames=[]
	var last=0
	for i in range(1,25):
		var start=Time.get_ticks_usec()
		I.motion(canvas,p.lerp(q,i/24.0),1)
		times.append(Time.get_ticks_usec()-start)
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			if i>4:frames.append(now-last)
			last=now
	if frames:
		frames.sort()
		print("PROFILE Bezier drag frame us median/p95 ",frames[9],"/",frames[18])
		tree.root.get_texture().get_image().save_png("res://tests/proof/BezierDrag.png")
	D.mouse(canvas,q,false)
	times.sort()
	print("PROFILE Bezier input us median/p95 ",times[11],"/",times[22])
	var grid=warp.grid.duplicate(true)
	assert(grid.delta==base.delta and grid.bezier_v1.size()==12 and warp.field.cells==Vector2i(64,64))
	assert(not warp.limited and a.contour(s)!=original and b.contour(e)!=ellipse)
	assert(wt.cubic_points()[0]==pts[0] and wt.cubic_points()[11]==pts[11])
	assert(wt.cubic_points()[1].distance_to(q)<0.01)
	var mid=grid.box.position+Vector2(grid.box.size.x/2,0)
	assert(warp.map(mid).distance_to(mid+grid.bezier_v1[1]*0.375)<0.001)
	var boundary_max=0.0
	for i in 257:
		var u=i/256.0
		var edge_point=grid.box.position+Vector2(grid.box.size.x*u,0)
		var expected=edge_point+grid.bezier_v1[1]*(3*u*(1-u)*(1-u))
		var boundary_error=warp.map(edge_point).distance_to(expected)
		boundary_max=maxf(boundary_max,boundary_error)
		assert(boundary_error<0.045)
	print("PROFILE Bezier analytic boundary largest error ",boundary_max," cage delta ",grid.bezier_v1[1])
	var version=undo.get_version()
	var active_path=a.contour(s)
	ctx.effects.overlay.button_pressed=false
	assert(not ctx.overlay_visible() and a.warp==warp and a.has_warp() and a.contour(s)==active_path)
	ctx.effects.overlay.button_pressed=true
	assert(ctx.overlay_visible() and undo.get_version()==version)
	await UI.click_button(tree,w.done_button,w.exit_scroll)
	assert(w.mode=="pick" and undo.get_version()==version and a.warp==warp)
	undo.undo()
	assert(warp.grid==base)
	undo.redo()
	assert(warp.grid==grid)
	print("PASS Bezier real control, independent tangent, live path, Cancel, Done, Undo and Redo")
	ctx.show()
	await UI.frames(tree)
	ctx.refresh()
	B.find(ctx,"warp").select(0)
	ctx.effects.tree.item_activated.emit()
	await UI.frames(tree)
	assert(w.mode=="warp" and wt.cubic.button_pressed)
	p=wt.cubic_points()[0]
	var adjacent=wt.cubic_points()[1]
	D.drag(canvas,p,p+Vector2(11,5))
	assert(wt.cubic_points()[1].distance_to(adjacent+Vector2(11,5))<0.01)
	undo.undo()
	assert(warp.grid==grid)
	p=wt.cubic_points()[1]
	D.mouse(canvas,p,true)
	I.motion(canvas,p+Vector2(0,2200),1)
	assert(not warp.limited and wt.cubic_points()[1].distance_to(p)<2100)
	R.key(canvas,KEY_ESCAPE)
	assert(warp.grid==grid)
	await UI.click_button(tree, wt.clear_cubic, w.toolbar_view.scroll)
	assert(warp.grid==base and a.contour(s)==original)
	undo.undo()
	assert(warp.grid==grid and wt.cubic.button_pressed)
	assert(ids==[s.point_ids,e.point_ids] and b.effects==link and a.parameters==keys)
	print("PASS Bezier reopen from Effects, anchor carries tangents, fold guard, Escape, remove preserving base and key")
	check_all_bezier_controls(w,wt,warp,undo)
	w.choose("pick")
	var proof={"a":root.get_path_to(a),"b":root.get_path_to(b),"control":root.get_path_to(control),"ids":ids,"cases":{},"rotated_field":rotated_field}
	for value in [0,50,100]:
		control.value=value
		await UI.frames(tree,4)
		a.refresh_values()
		b.refresh_values()
		assert(absf(a.parameter_value("warp",100)-(100-value*0.8))<0.001)
		assert(Probe.gap(b)<0.01,str([value,Probe.gap(b)]))
		proof.cases[value]=[a.contour(s),b.contour(e)]
		if value:
			var pack=PackedScene.new()
			assert(pack.pack(root)==OK)
			assert(ResourceSaver.save(pack,"res://tests/proof/Bezier%d.tscn"%value)==OK)
	control.value=0
	EditorInterface.save_scene_as(Probe.FILE,false)
	var file=FileAccess.open(Probe.DATA,FileAccess.WRITE)
	file.store_var(proof)
	file.close()
	var inst=ResourceLoader.load(Probe.FILE,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(inst)
	assert(inst.get_node(proof.a).warp!=warp)
	assert(inst.get_node(proof.a).warp==inst.get_node(proof.b).warp)
	assert(inst.get_node(proof.a).warp.grid.has("bezier_v1"))
	var rows = h.workspace.layers.deformers.describe([[inst.get_node(proof.a), null], [inst.get_node(proof.b), null], [inst.get_node(root.get_path_to(neighbor)), null]])
	var shared = rows.filter(func(r): return r.mode == "warp")
	assert(shared.size() == 1 and shared[0].members.size() == 2 and shared[0].key == inst.get_node(proof.a).warp)
	var loaded_neighbor=inst.get_node(root.get_path_to(neighbor))
	for fixed in [neighbor,loaded_neighbor]:
		assert(not fixed.warp and fixed.transform==neighbor_transform)
		assert(fixed.contour(fixed.document.shapes[0])==unaffected)
	print("PASS Warp overlay leaves effect active, Done preserves one Undo, unselected neighbor unchanged on reopen")
	inst.free()
	print("PASS Bezier save, reload shared field, material IDs, link and existing Warp property key")
