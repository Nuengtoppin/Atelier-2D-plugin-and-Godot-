@tool
extends RefCounted

const Check=preload("tie_input_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")

static func art_state(owner):
	var state={}
	for a in owner.find_children("*","Node2D",true,false):
		if not a is Art:continue
		var paths=[]
		for s in a.document.shapes:paths.append(a.contour(s))
		state[str(owner.get_path_to(a))]=paths
	return state

static func source_state(owner):
	var state={}
	for a in owner.find_children("*","Node2D",true,false):
		if a is Art:state[str(owner.get_path_to(a))]=[a.document.duplicate(true),a.transform]
	return state

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 25:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	w.layers.show()
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	lib.source.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	var wanted=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":wanted=i
	assert(wanted>=0)
	lib.list.select(wanted)
	lib.insert.pressed.emit()
	var figure=host.chosen
	var owner=figure.get_node("Tie")
	var knot=owner.get_node("Knot")
	var blade=owner.get_node("Blade")
	var cap=knot.get_node("Cap")
	var stripe=blade.get_node("Stripe")
	host.picking.select_nodes([cap,stripe])
	assert(host.weights.selection_owner()==null,"Refuse incomplete group")
	host.picking.select_nodes([knot,blade])
	assert(host.weights.selection_owner()==owner)
	w.run("weights")
	var wt=host.weights
	assert(host.chosen==owner and wt.target==owner and wt.available(),"Shared skin owner")
	wt.density.value=10
	wt.build(false)
	assert(owner.field and not owner.field.rings.is_empty(),"Silhouette build")
	var m=owner.field
	var rest=m.rest.duplicate()
	var triangles=m.triangles.duplicate()
	var rings=m.rings.duplicate(true)
	var source=source_state(owner)
	var initial=art_state(owner)
	var original=owner.skin_data.duplicate(true)
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	assert(initial.size()>=4)
	wt.cage_pose.button.button_pressed=true
	assert(wt.editing() and wt.cage_pose.button.button_pressed)
	# Try neutral small drags via the editor input handlers. Select a vertex
	# that moves at least two independent drawings, retaining original topology.
	var found=-1
	var delta=Vector2(3.0,2.0)
	var base_count=history.get_current_action()
	for i in rest.size():
		var p=wt.xf()*m.posed[i]
		assert(Check.mouse(host,p,true))
		if wt.cage_pose.index!=i:
			assert(Check.key(host,KEY_ESCAPE))
			continue
		assert(Check.motion(host,p+delta))
		var current=art_state(owner)
		var changed=0
		for k in current:
			if current[k]!=initial[k]:changed+=1
		assert(owner.skin_data==original and source_state(owner)==source)
		if changed>=2:
			assert(Check.mouse(host,p+delta,false))
			found=i
			break
		assert(Check.key(host,KEY_ESCAPE))
		assert(art_state(owner)==initial)
	assert(found>=0,"No shared vertex moved two document layers")
	assert(owner.skin_data.has("pose_offsets") and owner.field.pose_active)
	assert(owner.field.rest==rest and owner.field.triangles==triangles and owner.field.rings==rings)
	assert(source_state(owner)==source)
	var posed=art_state(owner)
	var saved=owner.skin_data.duplicate(true)
	assert(history.get_current_action()==base_count+1)
	history.undo()
	assert(owner.skin_data==original and art_state(owner)==initial)
	history.redo()
	assert(owner.skin_data==saved and art_state(owner)==posed)
	print("PASS cage: multi-group exact scope, shared silhouette, canvas drag, fixed topology and source identity, single Undo/Redo")
	w.run("weights")
	wt.cage_pose.button.button_pressed=true
	var p=wt.xf()*owner.field.posed[found]
	assert(Check.mouse(host,p,true))
	assert(Check.motion(host,p+Vector2(5000,5000)))
	assert(owner.field.valid and owner.field.safety>=0.99999)
	assert(Check.key(host,KEY_ESCAPE))
	assert(owner.skin_data==saved and art_state(owner)==posed)
	wt.reset_cage()
	assert(owner.skin_data==original and art_state(owner)==initial)
	history.undo()
	assert(owner.skin_data==saved and art_state(owner)==posed)
	print("PASS cage: fold rejection, Escape and reset/Undo")
	# Use the same existing mesh with two bones: author real chain on the canvas,
	# then Auto Weights reuses the saved silhouette and sculpt offsets.
	host.focus(figure)
	w.run("chain")
	var r=host.rig
	assert(Check.mouse(host,r.canvas()*Vector2(210,38),true))
	assert(Check.motion(host,r.canvas()*Vector2(210,110)))
	assert(Check.mouse(host,r.canvas()*Vector2(210,110),false))
	Check.click(host,r.canvas()*Vector2(211,365))
	var bones=r.root.find_children("*","Bone2D",true,false)
	assert(bones.size()==2)
	host.focus(owner)
	w.run("weights")
	for i in wt.pick.get_popup().item_count:wt.pick.get_popup().set_item_checked(i,true)
	wt.build(true)
	assert(owner.skin_data.pose_offsets==saved.pose_offsets and owner.field.rest==rest and owner.field.triangles==triangles)
	assert(owner.field.maps.size()==2 and art_state(owner)==posed)
	w.run("pose")
	var leaf=bones[-1]
	r.bone_choice.select(r.numeric_bones.find(leaf))
	r.bone_choice.item_selected.emit(r.numeric_bones.find(leaf))
	r.angle.value=10
	r.numeric_apply.pressed.emit()
	for i in 3:await tree.process_frame
	assert(owner.field.valid and art_state(owner)!=posed)
	assert(owner.skin_data.pose_offsets==saved.pose_offsets and source_state(owner)==source)
	print("PASS cage: same saved topology and offsets retained with two bone channels and posed deformation")
	# A valid warmed binding must immediately lose a source when there is a
	# duplicate ID, then recover exactly the previous pose when ambiguity clears.
	var valid_pose=art_state(owner)
	var valid_vertices=owner.field.posed.duplicate()
	var bone_id=str(leaf.get_meta(owner.field.ID))
	var duplicate=Bone2D.new()
	duplicate.set_autocalculate_length_and_angle(false)
	duplicate.set_meta(owner.field.ID,bone_id)
	leaf.get_parent().add_child(duplicate)
	owner.update_skin()
	assert(owner.field.missing and owner.field.posed!=valid_vertices and art_state(owner)==posed)
	duplicate.free()
	owner.update_skin()
	assert(not owner.field.missing and owner.field.posed==valid_vertices and art_state(owner)==valid_pose)
	# Reparent the existing bone into a nested Figure; it is still within the
	# outer scene ancestry, but is no longer a legal source for the outer mesh.
	var old_parent=leaf.get_parent()
	var old_index=leaf.get_index()
	var old_transform=leaf.transform
	var old_rest=leaf.rest
	var nested=Node2D.new()
	nested.set_meta("atelier_group",true)
	r.root.add_child(nested)
	var sub_skeleton=Skeleton2D.new()
	nested.add_child(sub_skeleton)
	leaf.reparent(sub_skeleton,false)
	owner.update_skin()
	assert(owner.field.missing and owner.field.posed!=valid_vertices and art_state(owner)==posed)
	leaf.reparent(old_parent,false)
	old_parent.move_child(leaf,old_index)
	leaf.rest=old_rest
	leaf.transform=old_transform
	nested.free()
	owner.update_skin()
	assert(not owner.field.missing and owner.field.posed==valid_vertices and art_state(owner)==valid_pose)
	print("PASS cage: warm Bone2D cache rejects duplicate and nested Figure sources, recovers unchanged valid pose")
	saved=owner.skin_data.duplicate(true)
	posed=art_state(owner)
	var pack=PackedScene.new()
	assert(pack.pack(root)==OK)
	assert(ResourceSaver.save(pack,"res://tests/proof/mesh_cage_tie.tscn")==OK)
	var copy=load("res://tests/proof/mesh_cage_tie.tscn").instantiate()
	root.get_parent().add_child(copy)
	var reload=copy.get_node("Figure/tie/Tie")
	assert(reload.skin_data==saved and reload.field.rest==rest)
	assert(art_state(reload)==posed)
	var f=FileAccess.open("res://tests/proof/mesh_cage_expected.bin",FileAccess.WRITE)
	f.store_var(posed)
	f.close()
	copy.queue_free()
	print("PASS cage: saved scene reload and runtime contour parity")
	get_tree_quit(tree)

static func get_tree_quit(tree):
	tree.quit()
