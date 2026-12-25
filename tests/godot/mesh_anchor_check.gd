@tool
extends RefCounted

const Links=preload("links_check.gd")
const Check=preload("workshop_check.gd")
const UI=preload("effect_context_check.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Cage=preload("mesh_cage_check.gd")

static func point_result(thread):
	var s=thread.document.shapes[0]
	var data=FX.guide_data(thread)
	assert(not data.is_empty())
	var info=FX.solve(thread,s,1)
	assert(info.warning=="" and info.end.is_equal_approx(data.point))
	var marks=[]
	var path=thread.global_transform*s.matrix*thread.before_warp(s,marks)
	var found=false
	for i in marks.size():
		if absf(marks[i]-1.0)<0.00001:
			assert(path[i].distance_to(data.point)<0.01)
			found=true
	assert(found)
	return data.point

static func check(host):
	var tree=host.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 20:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
	for i in 5:await tree.process_frame
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	UI.choose(lib.source,0)
	lib.search.text="tie.svg"
	lib.search.text_changed.emit("tie.svg")
	var entry=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":entry=i
	assert(entry>=0)
	lib.list.select(entry)
	lib.insert.pressed.emit()
	for i in 4:await tree.process_frame
	var fig=root.get_node("Figure")
	var tie=fig.get_node("tie/Tie")
	var silk=tie.get_node("Blade/Silk")
	host.focus(tie)
	w.run("weights")
	var wt=host.weights
	wt.density.value=10
	wt.build(false)
	assert(tie.field and not tie.field.rings.is_empty())
	var old_mesh=tie.skin_data.duplicate(true)
	var target_paths=Cage.art_state(tie)
	host.focus(fig)
	w.run("folder")
	var other=host.chosen
	assert(other.get_parent()==fig)
	l.run("line")
	var thread=host.chosen
	var xf=silk.get_viewport_transform()*silk.global_transform
	for p in [Vector2(175,32),Vector2(165,142),Vector2(168,265),Vector2(175,398)]:Check.click(host,xf*p)
	assert(UI.key(host,KEY_ENTER))
	var s=thread.document.shapes[0]
	var ids=s.point_ids.duplicate()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(thread)
	w.run("nodes")
	var n=host.nodes
	Links.point_menu(host,n,1,35)
	assert(n.links.pending.mode==FX.MESH and n.links.candidates.size()==1)
	assert(n.links.target_at(Vector2(-50000,-50000)).is_empty())
	var m=tie.field
	var idx=m.triangles.size()/2
	idx-=idx%3
	var center=(m.posed[m.triangles[idx]]+m.posed[m.triangles[idx+1]]+m.posed[m.triangles[idx+2]])/3.0
	var screen=tie.get_viewport_transform()*tie.global_transform*center
	var hit=n.links.target_at(screen)
	assert(not hit.is_empty() and hit.mesh==tie)
	var expected=hit.anchor.duplicate(true)
	var count=history.get_current_action()
	Links.drag(host,n.matrix()*s.curve.get_point_position(1),screen)
	assert(thread.effects.slide.mode==FX.MESH and thread.effects.slide.mesh_anchor.face==expected.face)
	assert(thread.effects.slide.mesh_anchor.topology==m.topology_signature and tie.skin_data.has("mesh_anchor_id"))
	assert(history.get_current_action()==count+1 and s.point_ids==ids and Cage.art_state(tie)==target_paths)
	var base=point_result(thread)
	assert(base.distance_to(tie.global_transform*center)<0.02)
	var saved_rule=thread.effects.duplicate(true)
	var saved_mesh=tie.skin_data.duplicate(true)
	history.undo()
	assert(thread.effects.is_empty() and thread.slide_guide==null and tie.skin_data==old_mesh)
	history.redo()
	assert(thread.effects==saved_rule and tie.skin_data==saved_mesh and point_result(thread)==base)
	print("PASS mesh anchor: RMB/drag actual interior face, exact point, outside rejected, one Undo/Redo, separate target Art unchanged")
	Links.point_menu(host,n,1,33)
	var influences=host.influences
	assert(influences.mode.selected==FX.MESH)
	var full_delta=FX.solve(thread,s,1).delta[1]
	influences.strength.value=50
	influences.apply()
	assert(thread.effects.slide.strength==50 and FX.solve(thread,s,1).delta[1].is_equal_approx(full_delta*0.5))
	history.undo()
	assert(thread.effects==saved_rule)
	print("PASS mesh anchor: existing inspector strength scales one-way correction")
	var anchor_guide=thread.slide_guide
	host.focus(anchor_guide)
	w.run("nodes")
	Links.point_menu(host,n,0,30)
	assert(n.links.pending.mode==FX.POINT)
	for c in n.links.candidates:assert(c.node!=thread)
	assert(UI.key(host,KEY_ESCAPE))
	var original_position=tie.position
	tie.position+=Vector2(12,-7)
	var shifted=point_result(thread)
	assert(not shifted.is_equal_approx(base))
	tie.position=original_position
	assert(point_result(thread).is_equal_approx(base))
	print("PASS mesh anchor: reciprocal cycle rejected and owner transform carries anchor")

	# Move an actual cage vertex. Anchor follows via same triangle, not nearest.
	host.focus(tie)
	w.run("weights")
	wt.cage_pose.button.button_pressed=true
	var moved=false
	for i in expected.face:
		var p=wt.xf()*tie.field.posed[i]
		var count_before=history.get_current_action()
		Links.drag(host,p,p+Vector2(3,2))
		if history.get_current_action()>count_before:
			if not point_result(thread).is_equal_approx(base):
				moved=true
				break
			history.undo()
		wt.cage_pose.button.button_pressed=true
	assert(moved)
	assert(thread.effects==saved_rule and tie.field.topology_signature==expected.topology)
	print("PASS mesh anchor: shared cage vertex deformation carries same material attachment")

	# Two bones created via actual editor tool, then auto weights preserves cage.
	host.focus(fig)
	w.run("chain")
	var r=host.rig
	Links.drag(host,r.canvas()*Vector2(210,38),r.canvas()*Vector2(210,110))
	Check.click(host,r.canvas()*Vector2(211,365))
	var bones=r.root.find_children("*","Bone2D",true,false)
	assert(bones.size()==2)
	host.focus(tie)
	w.run("weights")
	for i in wt.pick.get_popup().item_count:wt.pick.get_popup().set_item_checked(i,true)
	wt.build(true)
	assert(tie.skin_data.mesh_anchor_id==saved_mesh.mesh_anchor_id and tie.field.topology_signature==expected.topology)
	var posed_base=point_result(thread)
	w.run("pose")
	var leaf=bones[-1]
	r.bone_choice.select(r.numeric_bones.find(leaf))
	r.bone_choice.item_selected.emit(r.numeric_bones.find(leaf))
	r.angle.value=12
	r.numeric_apply.pressed.emit()
	for i in 3:await tree.process_frame
	assert(not point_result(thread).is_equal_approx(posed_base))
	assert(thread.effects==saved_rule and s.point_ids==ids)
	print("PASS mesh anchor: actual two-bone pose composes with existing cage on same triangle")

	# Topology or token mismatch must fail, never silently resolve nearby face.
	w.run("pick")
	var valid_mesh=tie.skin_data.duplicate(true)
	var valid_point=point_result(thread)
	var changed=valid_mesh.duplicate(true)
	changed.vertices[0]+=Vector2(0.01,0.02)
	tie.skin_data=changed
	assert(tie.skin_data.mesh_anchor_id==saved_mesh.mesh_anchor_id)
	assert(tie.field.topology_signature!=expected.topology and FX.guide_data(thread).is_empty())
	tie.skin_data=valid_mesh
	assert(point_result(thread).is_equal_approx(valid_point))
	changed=valid_mesh.duplicate(true)
	changed.mesh_anchor_id="unrelated"
	tie.skin_data=changed
	assert(FX.guide_data(thread).is_empty() and FX.solve(thread,s,1).warning!="")
	tie.skin_data=valid_mesh
	assert(point_result(thread).is_equal_approx(valid_point))
	host.focus(tie)
	w.run("weights")
	wt.reset_cage()
	wt.build(false,true)
	assert(FX.guide_data(thread).is_empty())
	history.undo()
	assert(point_result(thread).is_finite())
	history.undo()
	assert(point_result(thread).is_equal_approx(valid_point))
	print("PASS mesh anchor: replaced token and real retriangulation refuse stale anchor; Undo restores exact binding")

	w.run("pick")
	var data=FileAccess.open("res://tests/proof/mesh_anchor_expected.bin",FileAccess.WRITE)
	data.store_var([point_result(thread),thread.contour(s),thread.effects])
	data.close()
	var pack=PackedScene.new()
	assert(pack.pack(root)==OK and ResourceSaver.save(pack,"res://tests/proof/mesh_anchor_tie.tscn")==OK)
	var copy=load("res://tests/proof/mesh_anchor_tie.tscn").instantiate()
	root.get_parent().add_child(copy)
	var reload=copy.get_node("Figure/Folder/Ink")
	assert(reload.effects==saved_rule and point_result(reload).is_equal_approx(valid_point))
	assert(reload.contour(reload.document.shapes[0])==thread.contour(s))
	copy.queue_free()
	print("PASS mesh anchor: editor save/reload exact point and contour")
	tree.quit()
