@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const Actions=preload("workspace_actions_check.gd")
const History=preload("native_history_check_helper.gd")

static func send(tree,at,kind,shift=false,alt=false):
	var event
	if kind=="motion":
		event=InputEventMouseMotion.new()
	else:
		event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=kind=="press"
	event.position=at
	event.global_position=at
	event.button_mask=0 if kind=="release" else MOUSE_BUTTON_MASK_LEFT
	event.alt_pressed=alt
	event.shift_pressed=shift
	tree.root.push_input(event,true)

static func remember_selection(h,tree,w,c,left,right):
	var pick=h.picking
	var f=pick.multi
	c.zoom=1.35
	c.offset=c.drawable_rect().get_center()
	pick.select_nodes([])
	w.modes.pick.pressed.emit()
	await UI.frames(tree,5)
	var old=[left.global_transform,right.global_transform]
	for node in [left,right]:
		var poly=pick.geometry(node)[0][0]
		var pos=Vector2.ZERO
		for p in poly:pos+=p
		pos=c.global_position+pos/poly.size()
		send(tree,pos,"press",node==right)
		send(tree,pos,"release",node==right)
		await UI.frames(tree,4)
	assert(pick.roots.size()==2 and left in pick.roots and right in pick.roots,str(pick.roots))
	w.modes.frame.pressed.emit()
	await UI.frames(tree,3)
	var box=f.layout(f.proxy)
	var pivot=c.global_position+box.pts[f.PIVOT]
	var moved=pivot+Vector2(18,12)
	send(tree,pivot,"press")
	send(tree,moved,"release")
	box=f.layout(f.proxy)
	assert((c.global_position+box.pts[f.PIVOT]).distance_to(moved)<0.01)
	var grip=c.global_position+box.pts[f.ROTATE]
	send(tree,grip,"press")
	send(tree,moved+(grip-moved).rotated(deg_to_rad(35)),"release")
	await UI.frames(tree,4)
	var after=[left.global_transform,right.global_transform]
	Actions.shot(tree,"frame-35")
	var empty=c.global_position+c.drawable_rect().position+Vector2(32,42)
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(EditorInterface.get_edited_scene_root()))
	var stamp=history.get_version()
	send(tree,empty,"press")
	send(tree,empty,"release")
	await UI.frames(tree,4)
	assert(w.mode=="pick" and pick.roots.is_empty() and history.get_version()==stamp)
	await Buttons.click_button(tree,w.toolbar_view.restore_pick,w.toolbar_view.scroll)
	assert(not w.toolbar_view.restore_pick.visible and pick.roots.size()==2 and left in pick.roots and right in pick.roots)
	assert(absf(rad_to_deg(f.frame_axes().get_rotation())-35)<0.01 and history.get_version()==stamp)
	assert((c.global_position+f.layout(f.proxy).pts[f.PIVOT]).distance_to(moved)<0.01)
	assert(left.global_transform==after[0] and right.global_transform==after[1])
	print("PASS click outside explicit frame deselects, Restore selection keeps pivot, rotation and real Undo")
	for nodes in [[right,left],[left,right]]:
		w.modes.pick.pressed.emit()
		pick.select_nodes([])
		await UI.frames(tree,3)
		pick.select_nodes(nodes)
		w.modes.frame.pressed.emit()
		await UI.frames(tree,4)
		assert(pick.active_frame()==f and absf(rad_to_deg(f.frame_axes().get_rotation())-35)<0.01)
		assert((c.global_position+f.layout(f.proxy).pts[f.PIVOT]).distance_to(moved)<0.01)
		assert(left.global_transform==after[0] and right.global_transform==after[1])
	assert(History.native(w) and left.global_transform.is_equal_approx(old[0]) and right.global_transform.is_equal_approx(old[1]))
	assert(absf(f.frame_axes().get_rotation())<0.001)
	assert(History.native(w,true) and absf(rad_to_deg(f.frame_axes().get_rotation())-35)<0.01)
	assert(History.native(w))
	f.reset(h,f.proxy)
	print("PASS canvas Shift selection, 35 degree rotation and pivot survive tool change, reversed reselection and Undo/Redo")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var fig=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	var f=h.frame
	h.focus(fig)
	w.modes.pick.pressed.emit()
	await UI.frames(tree,12)
	var mid=Vector2(895,535)
	var top_start=Vector2(895,262)
	var top_end=Vector2(1088,342)
	var box=f.bounds(fig)
	c.zoom=(273-32*f.Giz.scale_ui())*2/box.size.y
	c.offset=mid-c.global_position-box.get_center()*c.zoom
	await UI.frames(tree,2)
	assert((c.global_position+f.layout(fig).pts[f.MOVE_HANDLE]).distance_to(top_start)<0.01)
	var start=c.global_position+f.layout(fig).pts[f.ROTATE]
	var end=mid+(start-mid).rotated(PI/4)
	assert((c.global_position+f.layout(fig).pts[f.PIVOT]).distance_to(mid)<0.01)
	var base=fig.transform
	var art=fig.get_node("RightPupil")
	var initial=art.global_transform
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(fig))
	var version=history.get_version()
	send(tree,top_start,"press")
	send(tree,top_end,"release")
	assert(absf(fig.rotation_degrees)<0.001 and (fig.position-base.origin).distance_to((top_end-top_start)/c.zoom)<0.001)
	assert(History.native(w) and fig.transform.is_equal_approx(base) and history.get_version()==version)
	send(tree,start,"press")
	await tree.process_frame
	for deg in [3.7,15.0,30.0,45.0]:
		var pos=mid+(start-mid).rotated(deg_to_rad(deg))
		var draw=c.draw_pass
		send(tree,pos,"motion")
		assert(absf(rad_to_deg(f.drag.angle)-deg)<0.001)
		assert(absf(fig.rotation_degrees-deg)<0.001,str(deg," -> ",fig.rotation_degrees))
		assert((c.global_position+f.layout(fig).pts[f.ROTATE]).distance_to(pos)<0.01)
		assert(art.global_transform.is_equal_approx(fig.transform*initial))
		await UI.frames(tree,2)
		assert(c.draw_pass>draw and history.get_version()==version)
	send(tree,end,"release")
	await UI.frames(tree,3)
	assert(absf(fig.rotation_degrees-45)<0.001)
	assert(History.native(w) and fig.transform.is_equal_approx(base) and history.get_version()==version)
	assert(History.native(w,true) and absf(fig.rotation_degrees-45)<0.001)
	assert(History.native(w))
	print("PASS top handle moves Figure (895,262) to (1088,342), exterior corner rotates about (895,535), live child, redraw and one Undo")
	var other=fig.get_node("LeftPupil")
	for zoom in [0.5,1.0,1.6,2.0]:
		c.zoom=zoom
		c.offset=(c.size*0.5).round()+Vector2(-41,27)
		for targets in [[fig],[other,art]]:
			h.picking.select_nodes(targets)
			w.modes.pick.pressed.emit()
			await UI.frames(tree,3)
			var frame=h.picking.active_frame()
			var subject=h.picking.subject()
			var data=frame.layout(subject)
			var pivot=c.global_position+data.pts[f.PIVOT]
			var grip=c.global_position+data.pts[f.ROTATE]
			var first=targets[0]
			var before=first.global_transform
			var child_before=art.global_transform
			var top=c.global_position+data.pts[f.MOVE_HANDLE]
			assert(frame.hit(data,data.pts[f.MOVE_HANDLE])==f.MOVE and frame.contains(data,data.pts[f.MOVE_HANDLE]))
			send(tree,top,"press")
			send(tree,top+Vector2(12,9),"release")
			assert((first.global_position-before.origin).distance_to(Vector2(12,9)/zoom)<0.001)
			assert(History.native(w) and first.global_transform.is_equal_approx(before))
			for k in [0,2,4,6]:
				var outward=(data.pts[k]-data.pts[(k+4)%8]).normalized()
				assert(frame.hit(data,data.pts[k])==k and frame.hit(data,data.pts[k]+outward*18*f.Giz.scale_ui())==f.ROTATE)
			if targets.size()>1:
				var layers=h.workspace.layers
				layers.show_context()
				assert(layers.context.get_item_index(layers.FLIP_X)>=0)
				layers.context.hide()
				layers.context.id_pressed.emit(layers.FLIP_X)
				var axis=c.camera().affine_inverse()*(pivot-c.global_position)
				assert(absf(first.global_position.x+before.origin.x-2*axis.x)<0.001)
				var flipped=frame.layout(subject)
				assert((flipped.pts[1]-flipped.pts[5]).normalized().dot(Vector2.UP)>0.999)
				assert(first.global_transform.determinant()*before.determinant()<0)
				assert(History.native(w) and first.global_transform.is_equal_approx(before))
				layers.context.id_pressed.emit(layers.FLIP_Y)
				assert(absf(first.global_position.y+before.origin.y-2*axis.y)<0.001)
				flipped=frame.layout(subject)
				assert((flipped.pts[1]-flipped.pts[5]).normalized().dot(Vector2.DOWN)>0.999)
				assert(first.global_transform.determinant()*before.determinant()<0)
				assert(History.native(w) and first.global_transform.is_equal_approx(before))
			# Deliberately deliver only one early motion before a much later release.
			send(tree,grip,"press")
			send(tree,pivot+(grip-pivot).rotated(0.25),"motion")
			assert(absf(first.global_transform.get_rotation()-before.get_rotation()-0.25)<0.0001)
			send(tree,pivot+(grip-pivot).rotated(PI/4),"release")
			assert(absf(first.global_transform.get_rotation()-before.get_rotation()-PI/4)<0.0001)
			if targets.size()>1:
				var rotated=frame.layout(subject).pts
				assert(absf((rotated[2]-rotated[0]).angle()-PI/4)<0.001)
			var pivot_world=c.camera().affine_inverse()*(pivot-c.global_position)
			var expected=pivot_world+(child_before.origin-pivot_world).rotated(PI/4)
			assert(art.global_position.distance_to(expected)<0.001)
			assert(absf(art.global_transform.get_rotation()-child_before.get_rotation()-PI/4)<0.0001)
			assert(History.native(w) and first.global_transform.is_equal_approx(before))
			# No motion between press and release. Shift is held before grabbing.
			send(tree,grip,"press",true)
			send(tree,pivot+(grip-pivot).rotated(deg_to_rad(34)),"release",true)
			assert(absf(first.global_transform.get_rotation()-before.get_rotation()-PI/6)<0.0001)
			assert(History.native(w) and first.global_transform.is_equal_approx(before))
			w.modes.frame.pressed.emit()
			var inside=c.global_position+data.pts[0].lerp(data.pts[f.PIVOT],0.51)
			var delta=Vector2(27,-19)
			send(tree,inside,"press")
			send(tree,inside+delta*0.4,"motion")
			send(tree,inside+delta,"release")
			assert((first.global_position-before.origin).distance_to(delta/zoom)<0.001)
			assert(History.native(w) and first.global_transform.is_equal_approx(before))
			var corner=c.global_position+data.pts[4]
			send(tree,corner,"press")
			var opposite=c.global_position+data.pts[0]
			send(tree,opposite+(corner-opposite)*1.25,"release")
			assert((first.global_transform*before.affine_inverse()*(c.camera().affine_inverse()*(opposite-c.global_position))).distance_to(c.camera().affine_inverse()*(opposite-c.global_position))<0.01)
			assert(first.global_transform.get_scale().distance_to(before.get_scale()*1.25)<0.001)
			assert(History.native(w) and first.global_transform.is_equal_approx(before))
			for k in 8:
				var grab=c.global_position+data.pts[k]
				var anchor=c.global_position+data.pts[(k+4)%8]
				for center_mode in [false,true]:
					var hold=pivot if center_mode else anchor
					var point=c.camera().affine_inverse()*(hold-c.global_position)
					send(tree,grab,"press",true,center_mode)
					send(tree,grab+(grab-hold)*0.12,"release",true,center_mode)
					assert((first.global_transform*before.affine_inverse()*point).distance_to(point)<0.01)
					assert(first.global_transform.get_scale().distance_to(before.get_scale()*1.12)<0.001)
					assert(History.native(w) and first.global_transform.is_equal_approx(before))
		print("PASS rotation: zoom ",zoom,", single and multi, sparse/release-only, Shift, move and scale")
	await remember_selection(h,tree,w,c,other,art)
	for selection in [[fig],[other,art]]:
		h.picking.select_nodes(selection)
		w.modes.pick.pressed.emit()
		await UI.frames(tree,3)
		var old=selection[0].global_transform
		w.transform_button.pressed.emit()
		assert(w.measurements.visible)
		w.uniform.button_pressed=true
		w.fields[2].value=w.measured[2]*1.4
		w.fields[4].value=w.measured[4]+45
		w.measurements.confirmed.emit()
		w.measurements.hide()
		var current=selection[0].global_transform
		assert(absf(current.get_rotation()-old.get_rotation()-PI/4)<0.001)
		assert(current.get_scale().distance_to(old.get_scale()*1.4)<0.001)
		assert(History.native(w) and selection[0].global_transform.is_equal_approx(old))
	# Non-uniform ancestor with skew. The handle must remain on the cursor ray.
	fig.transform=Transform2D(0.38,Vector2(1.45,0.83),0.12,Vector2(42,-17))
	h.focus(art)
	w.modes.frame.pressed.emit()
	await UI.frames(tree,3)
	var original=art.transform
	var data=f.layout(art)
	var pivot=c.global_position+data.pts[f.PIVOT]
	var fixed=pivot+Vector2(-9,8)
	send(tree,pivot,"press")
	send(tree,fixed,"release")
	assert((c.global_position+f.layout(art).pts[f.PIVOT]).distance_to(fixed)<0.001)
	data=f.layout(art)
	var grip=c.global_position+data.pts[f.ROTATE]
	# Check the actual local ray independently of the corner marker.
	var ray=data.xf.affine_inverse()*(grip-c.global_position)
	var target=fixed+(grip-fixed).rotated(0.62)
	send(tree,grip,"press")
	send(tree,target,"motion")
	send(tree,target,"release")
	var after=f.layout(art)
	assert((c.global_position+after.pts[f.PIVOT]).distance_to(fixed)<0.001)
	var desired=target-fixed
	var actual=after.xf*ray-after.pts[f.PIVOT]
	assert(absf(actual.angle_to(desired))<0.00001)
	var knob=after.pts[f.ROTATE]-after.pts[f.PIVOT]
	assert(absf(knob.cross(desired.normalized()))<0.5)
	assert(History.native(w) and art.transform.is_equal_approx(original))
	assert(History.native(w) and not art.has_meta(f.KEY))
	print("PASS rotation: skewed and non-uniform parent, author pivot, ray alignment, undo of rotation and pivot")
	tree.quit()
