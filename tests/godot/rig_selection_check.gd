@tool
extends RefCounted

const Check=preload("workshop_check.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")

static func select_item(picker,index):
	assert(index>=0 and index<picker.item_count)
	picker.select(index)
	picker.item_selected.emit(index)

static func check(host):
	var tree=host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 20:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	EditorInterface.open_scene_from_path("res://examples/Studies/Slide.tscn")
	for i in 12:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	var figure=root.get_node("Figure")
	var flap=figure.get_node("Fold/Flap")
	var r=host.rig
	host.focus(flap)
	w.run("pose")
	for i in 12:await tree.process_frame
	assert(host.chosen==flap and EditorInterface.get_selection().get_selected_nodes()==[flap],"Pose unexpectedly replaced selected Art")
	assert(r.mode.selected==r.POSE and r.root==figure)
	var b=r.bones()[-1]
	select_item(r.bone_choice,r.numeric_bones.find(b))
	var before=Param.angle(b)
	var angle=before+12
	r.angle.value=angle
	r.numeric_apply.pressed.emit()
	for i in 8:await tree.process_frame
	assert(is_equal_approx(Param.angle(b),angle))
	assert(host.chosen==flap and EditorInterface.get_selection().get_selected_nodes()==[flap],"Pose changed Art selection after edit")
	w.desk.activate("seam")
	for i in 8:await tree.process_frame
	var f=host.influences
	assert(host.chosen==flap and f.ready() and f.art==flap and f.heat.button.button_pressed,"Temperature didn't receive previous Art")
	# The seam brush's actual target remains the Flap after the rig mode.
	assert(f.heat.target.get_item_metadata(f.heat.target.selected)[0]=="seam")
	print("PASS rig context: real pose apply retains Art over awaited frames; temperature opens same Flap")
	var folder=flap.get_parent()
	host.focus(folder)
	w.run("joint")
	for i in 10:await tree.process_frame
	assert(host.chosen==folder and EditorInterface.get_selection().get_selected_nodes()==[folder])
	assert(r.mode.selected==r.JOINT and r.root==figure)
	select_item(r.bone_choice,r.numeric_bones.find(b))
	var tip=r.end(b)
	r.coordinate_x.value=tip.x+10
	r.coordinate_y.value=tip.y+5
	r.numeric_apply.pressed.emit()
	for i in 8:await tree.process_frame
	assert(r.end(b).distance_to(tip)>3 and host.chosen==folder)
	host.focus(figure)
	w.run("pose")
	for i in 8:await tree.process_frame
	assert(host.chosen==figure and EditorInterface.get_selection().get_selected_nodes()==[figure])
	print("PASS rig context: real joint apply retains folder; native figure selection still works")
	tree.quit(0)
