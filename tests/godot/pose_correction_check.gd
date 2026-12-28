@tool
extends RefCounted

const UI=preload("xy_pin_check.gd")
const Dock=preload("motion_exit_check.gd")
const Shapes=preload("atelier_pose_check.gd")
const View=preload("atelier_gizmos_check.gd")
const Pose=preload("res://addons/atelier/editor/pose_correction.gd")
const Scene="res://tests/proof/PoseCorrections.tscn"

static func choose(picker,i):
	picker.select(i)
	picker.item_selected.emit(i)

static func driver(w,id,x):
	for i in w.pose_driver.item_count:
		if w.pose_driver.get_item_metadata(i)==id:
			choose(w.pose_driver,i)
			w.pose_value.value=x
			return
	assert(false,"Missing driver "+id)

static func handle(h,i,part):
	return h.edit_screen.canvas.global_position+Shapes.pos(h.nodes,i,part)

static func pull(h,i,part,delta):
	var tree=h.get_tree()
	var target=handle(h,i,part)
	assert(target.is_finite() and h.edit_screen.canvas.get_global_rect().has_point(target))
	UI.mouse(tree,target,true)
	assert(h.nodes.drag==h.nodes.pose,h.nodes.pose.message)
	var e=InputEventMouseMotion.new()
	e.position=target+delta
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.relative=delta
	tree.root.push_input(e,true)
	await UI.frames(tree,3)
	assert(h.nodes.pose.held.valid)
	var before=handle(h,i,part)
	UI.mouse(tree,target+delta,false)
	await UI.frames(tree,6)
	assert(h.nodes.art.pose_draft.is_empty())
	var after=handle(h,i,part)
	print("pose drag ",i,"/",part," cursor error=",after.distance_to(target+delta)," release jump=",before.distance_to(after))
	assert(before.distance_to(after)<0.15 and after.distance_to(target+delta)<0.2)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,55)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,22)
	var fig=EditorInterface.get_edited_scene_root()
	var art=fig.get_node("RightPupil")
	var s=art.document.shapes[0]
	var w=h.edit_screen
	var d=h.workspace.desk
	var n=h.nodes
	var ui=w.corrections
	w.choose("pick")
	h.focus(art)
	d.show_dock()
	await UI.frames(tree,16)
	await Dock.click(tree,d.correct_pose)
	assert(n.in_pose() and n.pose.mode==n.pose.CORRECTION and ui.is_visible_in_tree())
	assert(w.pose_mode.get_item_text(w.pose_mode.selected)==Pose.title())
	assert(not ui.saved.text.is_empty() and ui.saved.disabled==art.pose_corrections.is_empty())
	View.view(h,art,3.0,Vector2(70,-10))
	await UI.frames(tree,8)
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(fig))
	var params=art.parameters.duplicate(true)
	var doc=art.document
	var clips=fig.get_node("AtelierMotion").clips.duplicate(true)
	if fig.scene_file_path==Scene:
		assert(art.pose_corrections.RightPupil.size()==2)
		assert(Pose.at_pose(art,s.svg_id)==0)
		assert(not ui.remove.disabled)
		await Dock.click(tree,ui.done)
		assert(not ui.visible and not n.in_pose() and is_same(doc,art.document))
		print("PASS saved pose opened from Parameters and Done returns to base nodes")
		tree.quit()
		return
	assert(n.pose.reason(n,s)!="" and ui.remove.disabled)
	driver(w,"head_x",12.375)
	await UI.frames(tree)
	UI.drag(tree,handle(h,1,0),handle(h,1,0)+Vector2(8,3))
	assert(art.pose_corrections.is_empty() and not n.drag)
	driver(w,"gaze_x",0.4)
	if not d.field_pinned(fig,"@xy/gaze"):await Dock.click(tree,d.pairs.widgets["@xy/gaze"].pin)
	var pin=d.xy_pins["@xy/gaze"]
	assert(pin.editable and pin.visible)
	UI.click(tree,pin.global_position+pin.screen(Vector2(0.65,-0.25)))
	await UI.frames(tree,20)
	var actual=fig.get_node("GazeX").value
	assert(absf(actual-0.65)<0.01 and is_equal_approx(w.pose_value.value,actual))
	undo.undo()
	await UI.frames(tree,20)
	assert(is_equal_approx(w.pose_value.value,0.4))
	print("PASS moving a pinned XY field and undo also update the active numeric driver")
	driver(w,"gaze_x",0.7)
	driver(w,"gaze_y",-0.104)
	await UI.frames(tree,10)
	assert(n.pose.reason(n,s)=="",n.pose.reason(n,s))
	var state=Pose.capture(art,s)
	assert(state.active==3 and state.axes.size()==4 and is_equal_approx(state.axes.gaze_x.neutral,0.4))
	assert(is_equal_approx(state.axes.head_x.at,12.375))
	print("PASS Parameters button, neutral guard, fractional controls and nonzero neutral")
	var pos=handle(h,1,0)
	UI.mouse(tree,pos,true)
	var escape=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	tree.root.push_input(escape,true)
	UI.mouse(tree,pos,false)
	assert(not n.drag and art.pose_draft.is_empty() and art.pose_corrections.is_empty())
	await pull(h,1,0,Vector2(18,-12))
	assert(art.pose_corrections.RightPupil.size()==1)
	assert(art.pose_corrections.RightPupil[0].points.p1[0].distance_to(Vector2(6,-4))<0.01)
	var record=art.pose_corrections.duplicate(true)
	undo.undo()
	assert(art.pose_corrections.is_empty())
	undo.redo()
	assert(art.pose_corrections==record)
	await UI.frames(tree)
	await pull(h,1,2,Vector2(12,9))
	assert(art.pose_corrections.RightPupil.size()==1 and art.pose_corrections!=record)
	assert(is_same(doc,art.document) and art.parameters==params and fig.get_node("AtelierMotion").clips==clips)
	print("PASS Esc, point and handle, one sample, undo/redo and untouched base, keys and clip")
	var a=handle(h,1,0)
	var full=art.Corrections.field(art,s.svg_id).p1[0]
	driver(w,"gaze_x",0.55)
	await UI.frames(tree)
	assert(art.Corrections.field(art,s.svg_id).p1[0].is_equal_approx(full*0.5))
	driver(w,"gaze_x",0.4)
	await UI.frames(tree)
	assert(art.Corrections.field(art,s.svg_id).is_empty())
	driver(w,"gaze_x",0.7)
	choose(ui.radius,1)
	assert(art.pose_corrections.RightPupil[0].radius==0.5)
	driver(w,"gaze_x",0.55)
	assert(art.Corrections.field(art,s.svg_id).is_empty())
	driver(w,"gaze_x",0.7)
	choose(ui.radius,2)
	print("PASS exact centre, halfway smooth falloff, zero at neutral, adjustable reach")
	driver(w,"head_x",15.5)
	await UI.frames(tree)
	await pull(h,1,0,Vector2(-6,6))
	assert(art.pose_corrections.RightPupil.size()==2)
	var b=handle(h,1,0)
	driver(w,"head_x",12.375)
	await UI.frames(tree)
	assert(handle(h,1,0).distance_to(a)<0.05)
	driver(w,"head_x",15.5)
	await UI.frames(tree)
	assert(handle(h,1,0).distance_to(b)<0.05)
	print("PASS overlapping samples stay exact and second drag starts at the displayed shape")
	driver(w,"gaze_y",0)
	driver(w,"head_x",-3)
	await UI.frames(tree)
	assert(ui.remove.disabled)
	await Dock.click(tree,ui.saved)
	var popup=ui.saved.get_popup()
	assert(popup.visible and popup.item_count==2 and not popup.is_item_disabled(0))
	if popup.is_embedded():
		var at=Vector2(popup.position)+Vector2(popup.size)*Vector2(0.5,0.28)
		var hover=InputEventMouseMotion.new()
		hover.position=at
		hover.global_position=at
		tree.root.push_input(hover,true)
		await UI.frames(tree,6)
		UI.click(tree,at)
	else:
		popup.activate_item(0)
		popup.hide()
	await UI.frames(tree)
	assert(handle(h,1,0).distance_to(a)<0.05 and not ui.remove.disabled)
	undo.undo()
	await UI.frames(tree)
	assert(is_equal_approx(fig.get_node("HeadX").value,-3) and is_zero_approx(fig.get_node("GazeY").value))
	undo.redo()
	await UI.frames(tree)
	await Dock.click(tree,ui.remove)
	assert(art.pose_corrections.RightPupil.size()==1)
	undo.undo()
	assert(art.pose_corrections.RightPupil.size()==2)
	print("PASS saved pose recall in one undo and selective deletion with undo")
	var current=art.pose_corrections.duplicate(true)
	var start=handle(h,1,0)
	UI.mouse(tree,start,true)
	assert(n.drag==n.pose)
	fig.get_node("HeadY").value=2.0
	UI.mouse(tree,start+Vector2(24,5),false)
	assert(art.pose_corrections==current and art.pose_draft.is_empty() and not n.drag)
	fig.get_node("HeadY").value=0.0
	art.refresh_values()
	var altered=preload("res://addons/atelier/editor/contour.gd").copy_shape(s)
	altered.point_ids[1]="different"
	var reason=preload("res://addons/atelier/editor/topology.gd").new().prepare(art,altered)
	assert(reason is String and reason!="")
	# Subdivision touching corrected anchor p1 is refused: residuals are
	# distributed along posed arc length, so stable ID alone is insufficient.
	var topology=preload("res://addons/atelier/editor/topology.gd").new()
	var divided=topology.subdivide(s,0,0.5)
	assert(not divided is String)
	var split_reason=topology.prepare(art,divided)
	assert(split_reason is String and split_reason!="")
	assert(art.pose_corrections==current)
	print("PASS changed secondary source cancels drag; corrected point replacement and segment subdivision blocked")
	assert(is_same(doc,art.document) and art.parameters==params and fig.get_node("AtelierMotion").clips==clips)
	EditorInterface.save_scene_as(Scene,false)
	await UI.frames(tree,18)
	assert(FileAccess.file_exists(Scene))
	print("PASS saved correction scene")
	tree.quit()
