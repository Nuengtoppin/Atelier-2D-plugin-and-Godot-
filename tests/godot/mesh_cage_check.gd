@tool
extends RefCounted

const I=preload("edit09_check.gd")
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

static func face_brush(host,owner,history):
	var w=host.weights
	var pose=w.cage_pose
	var original=owner.skin_data.duplicate(true)
	var start=history.get_current_action()
	var points=w.xf()*owner.field.posed
	var center=(points[0]+points[2])*0.5
	var step=Vector2(4,2)
	pose.button.button_pressed=true
	var strip=PackedVector2Array([Vector2.ZERO,Vector2(23,0),Vector2(100,20)])
	pose.handles.radius.value=25
	pose.handles.strength.value=100
	for angle in [0.0,PI/4.0]:
		var xf=Transform2D(angle,Vector2(38,71))
		var pixels=pose.handles.radius_in_pixels(strip,xf)
		assert(is_equal_approx(pixels,25.0))
		var radius=pose.radius_for(xf*strip,xf.origin,pixels)
		assert(not pose.minimum_radius and pose.handles.brush_weight((xf*strip[1]).distance_to(xf.origin),radius)>0.0)
	print("PASS Mesh radius follows owner axes: 100x20 strip retains a vertex at 23 under 45-degree rotation")
	pose.handles.radius.value=0
	pose.handles.strength.value=0
	assert(Check.mouse(host,center,true) and pose.interior and pose.minimum_radius)
	assert(Check.motion(host,center+step) and Check.mouse(host,center+step,false))
	assert(history.get_current_action()==start and owner.skin_data==original)
	assert(Check.mouse(host,points[0]-Vector2(500,500),true) and not pose.active())
	assert(Check.mouse(host,points[0]-Vector2(500,500),false))
	pose.handles.strength.value=100
	assert(Check.mouse(host,center,true) and pose.interior)
	assert(Check.motion(host,center+step) and owner.skin_data==original)
	var moved=owner.field.posed.duplicate()
	assert(moved!=original.vertices)
	assert(Check.mouse(host,center+step,false))
	var after=owner.skin_data.duplicate(true)
	assert(history.get_current_action()==start+1 and owner.field.posed==moved)
	after.erase("pose_offsets")
	assert(after==original)
	history.undo()
	assert(owner.skin_data==original)
	history.redo()
	assert(owner.field.posed==moved)
	history.undo()
	print("PASS interior brush: shared diagonal, minimum radius, zero strength, outside, one history action")
	for mode in [pose.EXPAND,pose.CONTRACT]:
		pose.brush.select(mode)
		for samples in [1,8]:
			assert(Check.mouse(host,center,true) and pose.interior)
			for k in samples:assert(Check.motion(host,center+step*float(k+1)/samples))
			var d=center.distance_to(w.xf()*owner.field.posed[0])-center.distance_to(points[0])
			assert(d>0 if mode==pose.EXPAND else d<0)
			if samples==1:moved=owner.field.posed.duplicate()
			else:assert(owner.field.posed==moved)
			if mode==pose.CONTRACT:
				assert(Check.motion(host,center+step*3000) and pose.clipped and owner.field.safety==1.0)
				var limit=owner.field.posed.duplicate()
				assert(Check.motion(host,center+step*2999) and not pose.clipped and owner.field.posed!=limit)
				assert(Check.motion(host,center) and owner.field.posed==original.vertices)
				assert(Check.motion(host,center+step) and owner.field.posed==moved)
			if samples==1:assert(Check.key(host,KEY_ESCAPE))
			else:assert(Check.mouse(host,center,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
			assert(not pose.active() and owner.skin_data==original and owner.field.posed==original.vertices)
	pose.brush.select(pose.DRAG)
	assert(Check.mouse(host,center,true) and Check.motion(host,center+step))
	var lost=InputEventMouseMotion.new()
	lost.position=center+step
	assert(host._forward_canvas_gui_input(lost) and not pose.active())
	assert(owner.skin_data==original and history.get_current_action()==start)
	var folded=owner.field.motion_limit(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN]),PackedVector2Array([Vector2.ZERO,Vector2(-3,0),Vector2(0,-1.5)]),PackedInt32Array([0,1,2]))
	assert(folded.face==0 and folded.amount>0.3 and folded.amount<1.0/3.0)
	print("PASS radial brush: sample independence, safe prefix, reversal, Esc/RMB and lost capture")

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
	# Sparse manual construction uses the same editor input routing and weight owner.
	wt.build_quad()
	assert(owner.field and owner.field.rest.size()==4 and owner.field.triangles.size()==6)
	var before_flip=owner.skin_data.duplicate(true)
	var diagonal=Vector2i(-1,-1)
	for edge in owner.field.edges:
		if abs(edge.x-edge.y)==2:diagonal=edge
	assert(diagonal.x>=0)
	wt.points.button.button_pressed=true
	var point=wt.xf()*owner.field.posed[diagonal.x].lerp(owner.field.posed[diagonal.y],0.5)
	assert(Check.mouse(host,point,true,false,true))
	assert(Check.mouse(host,point,false,false,true))
	assert(before_flip.faces!=owner.skin_data.faces and before_flip.vertices==owner.skin_data.vertices and before_flip.maps==owner.skin_data.maps)
	var after_flip=owner.skin_data.duplicate(true)
	var flip_history=host.get_undo_redo().get_history_undo_redo(host.get_undo_redo().get_object_history_id(root))
	flip_history.undo()
	assert(owner.skin_data==before_flip)
	flip_history.redo()
	assert(owner.skin_data==after_flip)
	face_brush(host,owner,flip_history)
	wt.clear_mesh()
	assert(not owner.field)
	wt.draft_button.button_pressed=true
	assert(wt.editing() and wt.draft_owner==owner)
	var manual_box=host.frame.geometry_bounds(owner,false,true).grow(4)
	var manual_points=PackedVector2Array([manual_box.position,Vector2(manual_box.end.x,manual_box.position.y),manual_box.end,Vector2(manual_box.position.x,manual_box.end.y)])
	var xf=wt.xf()
	for v in manual_points:
		assert(Check.mouse(host,xf*v,true))
		assert(Check.mouse(host,xf*v,false))
	assert(wt.draft.size()==4)
	assert(Check.key(host,KEY_ENTER))
	assert(owner.field and owner.field.rest.size()==4 and owner.field.triangles.size()==6)
	wt.clear_mesh()
	wt.draft_button.button_pressed=true
	assert(Check.mouse(host,xf*manual_points[0],true))
	assert(Check.key(host,KEY_ESCAPE))
	assert(not owner.field and not wt.draft_button.button_pressed)
	print("PASS manual mesh: four corners, internal diagonal flip Undo/Redo, four click contour, cancel, no hidden dense topology")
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
	await exact_weights(host,root,owner,history)
	await mesh_keys(host,root,owner,history)
	get_tree_quit(tree)

static func get_tree_quit(tree):
	tree.quit()

static func exact_weights(host,root,owner,history):
	var tree=host.get_tree()
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1920,1080)
	for i in 12:await tree.process_frame
	EditorInterface.set_main_screen_editor("Edit")
	for i in 10:await tree.process_frame
	var w=host.edit_screen
	var c=w.canvas
	host.focus(owner)
	w.modes.weights.pressed.emit()
	c.fit_rect(Rect2(-20,-20,490,470))
	var wt=host.weights
	var x=wt.exact
	wt.sync()
	x.mode.button_pressed=true
	for i in 4:await tree.process_frame
	assert(wt.editing() and x.panel.is_visible_in_tree() and x.valid(wt),str([wt.editing(),x.panel.visible,wt.panel.is_visible_in_tree(),x.valid(wt),wt.active_id,wt.target,wt.host.chosen,wt.hint.text]))
	var id=wt.active_id
	var other=owner.field.order.filter(func(k):return k!=id)[0]
	var before=owner.skin_data.duplicate(true)
	var pts=wt.xf()*owner.field.posed
	var p=0
	var q=1
	while pts[p].distance_to(pts[q])<12.0:q+=1
	I.click(c,pts[p])
	I.click(c,pts[q],true)
	assert(x.selected.size()==2 and x.selected.has(p) and x.selected.has(q),str(x.selected.keys()))
	var base=history.get_current_action()
	x.amount.value=37.5
	wt.sync()
	assert(x.amount.value==37.5)
	x.set_button.pressed.emit()
	var painted=owner.skin_data.duplicate(true)
	assert(history.get_current_action()==base+1)
	for i in pts.size():
		if i==p or i==q:
			assert(is_equal_approx(painted.maps[id][i],0.375))
			assert(is_equal_approx(painted.maps[other][i],0.625))
		else:assert(painted.maps[id][i]==before.maps[id][i])
	x.set_button.pressed.emit()
	assert(history.get_current_action()==base+1,"Duplicate numeric input created an action")
	history.undo()
	assert(owner.skin_data==before)
	history.redo()
	assert(owner.skin_data==painted)
	print("PASS weights: Shift selection, exact 37.5/62.5 values, unchanged neighbors, idempotent Set, Undo/Redo")
	host.focus(owner)
	w.modes.weights.pressed.emit()
	c.fit_rect(Rect2(-20,-20,490,470))
	wt.sync()
	x.mode.button_pressed=true
	pts=wt.xf()*owner.field.posed
	I.click(c,pts[p])
	x.pin_button.pressed.emit()
	assert(x.pinned(owner.skin_data,p) and not x.pinned(owner.skin_data,q))
	var area=Rect2(pts[p],Vector2.ZERO)
	for v in pts:area=area.expand(v)
	area=area.grow(5)
	I.mouse(c,area.position,1,true)
	I.motion(c,area.end,1)
	I.mouse(c,area.end,1,false)
	assert(x.selected.size()==pts.size())
	x.amount.value=100
	x.set_button.pressed.emit()
	assert(owner.field.maps[id][p]==0.375 and owner.field.maps[id][q]==1)
	x.amount.value=0
	x.set_button.pressed.emit()
	assert(owner.field.maps[id][p]==0.375 and owner.field.maps[id][q]==0 and owner.field.maps[other][q]==1)
	wt.channel.select(1-wt.channel.selected)
	wt.channel.item_selected.emit(wt.channel.selected)
	assert(wt.active_id==other)
	I.click(c,(wt.xf()*owner.field.posed)[p])
	assert(x.amount.value==62.5 and x.set_button.disabled and not x.free_button.disabled)
	for i in 4:await tree.process_frame
	if DisplayServer.get_name()!="headless":
		var image=tree.root.get_texture().get_image()
		assert(image.save_png("res://tests/proof/C05-weights.png")==OK)
	wt.paint.button_pressed=true
	wt.power.value=100
	wt.radius.value=80
	I.click(c,(wt.xf()*owner.field.posed)[p])
	assert(owner.field.maps[id][p]==0.375 and owner.field.maps[other][p]==0.625)
	wt.build(true)
	assert(owner.field.maps[id][p]==0.375 and owner.field.maps[other][p]==0.625 and x.pinned(owner.skin_data,p))
	var locked=owner.skin_data.duplicate(true)
	wt.build(false,true)
	assert(owner.skin_data==locked)
	print("PASS weights: select box, 0/100, channel readback, protected numeric, brush and automatic weights, retrace refused")
	var pack=PackedScene.new()
	assert(pack.pack(root)==OK)
	var file="res://tests/proof/C05Weights.tscn"
	assert(ResourceSaver.save(pack,file)==OK)
	var copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(copy)
	var reload=copy.get_node(root.get_path_to(owner))
	assert(x.pinned(reload.skin_data,p))
	assert(reload.field.maps[id][p]==0.375 and reload.field.maps[other][p]==0.625)
	copy.free()
	x.mode.button_pressed=true
	I.click(c,(wt.xf()*owner.field.posed)[p])
	x.free_button.pressed.emit()
	assert(not x.pinned(owner.skin_data,p))
	history.undo()
	assert(x.pinned(owner.skin_data,p))
	print("PASS weights: reload attached maps and protection, Unprotect and Undo")

# Through the existing Edit tool, using a real parameter rather than an
# Art parameter track. Keep the saved unkeyed fixture above as a regression.
static func mesh_keys(host,root,owner,history):
	var ui=preload("edit20_palette_check.gd")
	var param=preload("res://addons/atelier/runtime/parameter.gd")
	var tree=host.get_tree()
	var source=param.Shared.new()
	source.name="Bend"
	source.parameter_title="Bend"
	source.set_meta(param.ID,"mesh_bend")
	source.domain=[-1.0,2.0,6.0]
	source.value=2.0
	owner.figure.add_child(source)
	source.owner=root
	var w=host.edit_screen
	var c=w.canvas
	var wt=host.weights
	var pose=wt.cage_pose
	var keys=pose.keys
	var desk=host.workspace.desk
	w.choose("pick")
	host.focus(owner)
	w.modes.weights.pressed.emit()
	await ui.frames(tree,8)
	c.fit_rect(Rect2(-20,-20,490,470))
	pose.button.button_pressed=true
	await ui.frames(tree,8)
	var index=-1
	for i in range(1,keys.mode.item_count):
		if keys.mode.get_item_metadata(i)==source:index=i
	assert(index>0 and keys.mode.is_visible_in_tree())
	keys.mode.select(index)
	keys.mode.item_selected.emit(index)
	await ui.frames(tree,8)
	assert(keys.source==source and keys.record.disabled)
	var old=owner.skin_data.duplicate(true)
	var base=owner.field.posed.duplicate()
	var drawings=source_state(owner)
	var point=(wt.xf()*base)[0]
	var version=history.get_current_action()
	var drag=preload("edit12_deform_check.gd")
	drag.drag(c,point,point+Vector2(1,1))
	assert(history.get_current_action()==version and owner.skin_data==old)
	var slider=desk.shared_widgets[source][1]
	slider.value=6.0
	await ui.frames(tree)
	assert(source.value==6.0 and not keys.record.disabled)
	version=history.get_current_action()
	drag.drag(c,point,point+Vector2(2,-1))
	await ui.frames(tree)
	assert(history.get_current_action()==version+1 and owner.skin_data.has("pose_keys"))
	var saved=owner.skin_data.duplicate(true)
	var full=owner.field.posed.duplicate()
	assert(full!=base and saved.pose_keys.samples.keys()==[4000] and saved.pose_keys.source=="mesh_bend")
	assert(saved.pose_keys.topology_signature==owner.field.topology_signature)
	var rest=saved.duplicate(true)
	rest.erase("pose_keys")
	assert(rest==old and source_state(owner)==drawings)
	history.undo()
	assert(owner.skin_data==old and owner.field.posed==base)
	history.redo()
	await ui.frames(tree)
	assert(owner.skin_data==saved and owner.field.posed==full and wt.points.button.disabled and pose.reset.disabled)
	assert(desk.shared_marks(source)==[2.0,6.0] and desk.shared_targets(source).is_empty())
	print("PASS Mesh key through Edit: neutral refusal, single Undo/Redo, no shape keys or base changes")
	slider.value=4.0
	await ui.frames(tree)
	var half=owner.field.posed.duplicate()
	for i in full.size():assert(half[i].is_equal_approx(base[i].lerp(full[i],0.5)))
	assert(owner.skin_data==saved and not owner.field.key_track.error)
	version=history.get_current_action()
	point=(wt.xf()*half)[0]
	I.mouse(c,point,MOUSE_BUTTON_LEFT,true)
	I.motion(c,point+Vector2(1,2),MOUSE_BUTTON_MASK_LEFT)
	assert(pose.active() and owner.field.posed!=half and owner.skin_data==saved)
	source.value=6.0
	I.mouse(c,point+Vector2(1,2),MOUSE_BUTTON_LEFT,false)
	assert(not pose.active() and owner.field.posed==full and owner.skin_data==saved and history.get_current_action()==version)
	wt.reset_cage()
	wt.clear_mesh()
	wt.build(false,true)
	assert(owner.skin_data==saved and history.get_current_action()==version)
	print("PASS Mesh key: midpoint, changed driver cancels gesture, protected topology and reset")
	w.choose("pick")
	host.focus(owner)
	await ui.frames(tree)
	desk.shared_edit(source)
	await ui.frames(tree,15)
	assert(w.mode=="weights" and pose.button.button_pressed and keys.source==source and not host.group_keys.active)
	source.value=4.0
	keys.record.pressed.emit()
	assert(owner.skin_data==saved)
	source.value=6.0
	owner.update_skin()
	wt.report()
	keys.record.pressed.emit()
	assert(owner.skin_data==old)
	history.undo()
	assert(owner.skin_data==saved and owner.field.posed==full)
	var pack=PackedScene.new()
	var file="res://tests/proof/MeshKey.tscn"
	assert(pack.pack(root)==OK and ResourceSaver.save(pack,file)==OK)
	var copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(copy)
	var reload=copy.get_node(root.get_path_to(owner))
	assert(reload.skin_data==saved and reload.field.key_track.source!=source and not reload.field.key_track.error)
	for i in full.size():assert(full[i].distance_to(reload.field.posed[i])<0.001)
	copy.free()
	print("PASS Parameters opens the existing mesh, key removal and Undo, save/reload with same posed bones")
