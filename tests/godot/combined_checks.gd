@tool
extends RefCounted

const Check=preload("workshop_check.gd")
const UI=preload("effect_context_check.gd")
const Links=preload("links_check.gd")
const Contact=preload("contact_check.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const MC=preload("mesh_cage_check.gd")
const InputCheck=preload("tie_input_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Import=preload("import06_check.gd")

static func checkpoint(root,name,expected):
	var scene="res://tests/proof/Combined_"+name+".tscn"
	var pack=PackedScene.new()
	assert(pack.pack(root)==OK and ResourceSaver.save(pack,scene)==OK)
	var f=FileAccess.open("res://tests/proof/Combined_"+name+".bin",FileAccess.WRITE)
	f.store_var(expected)
	f.close()

static func links_and_contact(host,root,tie,silk,thread,history):
	var tree=host.get_tree()
	var w=host.workspace
	var n=host.nodes
	host.focus(thread)
	w.run("nodes")
	var s=thread.document.shapes[0]
	var t=silk.document.shapes[0]
	var orig=s.curve.get_point_position(1)
	var ids=s.point_ids.duplicate()
	Links.point_menu(host,n,1,30)
	assert(n.links.pending.mode==FX.POINT)
	var dest=Links.target(n,silk).points[1]
	var selected=n.links.target_at(dest.point)
	assert(selected.node==silk)
	Links.drag(host,n.matrix()*orig,dest.point)
	assert(thread.slide_guide==silk and thread.effects.slide.mode==FX.POINT and thread.effects.slide.target_id==selected.id)
	var rule=thread.effects.duplicate(true)
	history.undo()
	assert(thread.effects.get("slide",{}).is_empty() and thread.slide_guide==null)
	history.redo()
	assert(thread.effects==rule and thread.slide_guide==silk)
	# Exact target knot movement and source link follow; undo source stays.
	host.focus(silk)
	w.run("nodes")
	var target_idx=t.point_ids.find(selected.id)
	var target_base=FX.guide_data(thread).point
	var pos=n.matrix()*t.curve.get_point_position(target_idx)
	Links.drag(host,pos,pos+Vector2(7,-3))
	assert(not FX.guide_data(thread).point.is_equal_approx(target_base))
	assert(FX.solve(thread,s,1).end.is_equal_approx(FX.guide_data(thread).point))
	history.undo()
	assert(FX.guide_data(thread).point.is_equal_approx(target_base))
	host.focus(thread)
	w.run("nodes")
	Links.point_menu(host,n,1,34)
	Links.point_menu(host,n,1,31)
	var edge=Links.target(n,silk)
	var q=edge.path[5].lerp(edge.path[6],0.5)
	selected=n.links.target_at(q)
	Links.drag(host,n.matrix()*orig,q)
	assert(thread.effects.slide.mode==1 and thread.slide_guide==silk and absf(thread.slide_position-selected.travel*100)<0.001)
	print("PASS C01 direct node-to-point and edge across tie groups, target follows, stable ID, undo/redo")
	# Explicit replacement, never silently change the target or leave pending.
	w.run("nodes")
	Links.point_menu(host,n,1,34)
	Links.point_menu(host,n,1,32)
	assert(n.links.pending.mode==FX.ZONE)
	var xf=silk.get_viewport_transform()*silk.global_transform
	Links.drag(host,n.matrix()*orig,xf*Vector2(215,142))
	assert(thread.effects.slide.mode==FX.ZONE and not thread.effects.slide.get("paired",false))
	Links.point_menu(host,n,1,33)
	var f=host.influences
	Contact.set_pair(f,100,100)
	assert(thread.effects.slide.get("paired",false) and FX.contact_plan(thread).warning=="")
	var inside=FX.contact_plan(thread)
	assert(not inside.contact and not Contact.nonzero(inside.target_delta))
	w.run("nodes")
	var start=n.matrix()*orig
	Links.drag(host,start,start+Vector2(-55,0))
	s=thread.document.shapes[0]
	var plan=FX.contact_plan(thread)
	assert(plan.warning=="" and plan.contact and plan.source_shift.length()>0.01 and Contact.nonzero(plan.target_delta),str(plan))
	assert(s.point_ids==ids)
	var source_world=thread.global_transform*s.matrix*thread.anchors(s)[1]
	var target_world=silk.global_transform*t.matrix*silk.contour(t)
	assert(FX.project(target_world,source_world,-1).point.distance_to(source_world)<0.01)
	Links.point_menu(host,n,1,33)
	Contact.set_pair(f,100,0)
	assert(not Contact.nonzero(FX.contact_plan(thread).target_delta))
	Contact.set_pair(f,0,100)
	assert(FX.contact_plan(thread).source_shift.is_zero_approx() and Contact.nonzero(FX.contact_plan(thread).target_delta))
	Contact.set_pair(f,100,100)
	assert(FX.contact_plan(thread).contact)
	w.run("pick")
	checkpoint(root,"PairedContact",{"source":str(root.get_path_to(thread)),"target":str(root.get_path_to(silk)),"source_path":thread.contour(s),"target_path":silk.contour(t)})
	print("PASS C02 paired convex zone: inside free, actual node drag makes both sides touch; two independent mobilities; checkpoint preserved")
	# Explicitly prove paired contact rejects Warp. Undo the new effect; then
	# remove pair via visible command because next stage uses skeleton and Warp.
	host.focus(silk)
	var c=host.effect_context
	c.show()
	c.refresh()
	UI.click_action(c,"warp")
	assert(silk.warp!=null and host.warp_tool.active)
	var points=host.warp_tool.points()
	UI.drag(host,points[points.size()/2],points[points.size()/2]+Vector2(3,0))
	assert(FX.contact_plan(thread).warning.contains("Warp"))
	w.run("pick")
	history.undo()
	assert(not silk.has_warp() and FX.contact_plan(thread).warning=="" and Contact.nonzero(FX.contact_plan(thread).target_delta))
	history.undo()
	assert(silk.warp==null and FX.contact_plan(thread).warning=="")
	host.focus(thread)
	w.run("nodes")
	# Restore author coordinate through actual nodes, then explicitly remove.
	var moved=thread.document.shapes[0].curve.get_point_position(1)
	Links.drag(host,n.matrix()*moved,n.matrix()*orig)
	Links.point_menu(host,n,1,34)
	assert(thread.effects.get("slide",{}).is_empty() and thread.slide_guide==null)
	assert(thread.document.shapes[0].curve.get_point_position(1).distance_to(orig)<0.0001)
	w.run("pick")
	print("PASS C03 paired mode has explicit Warp conflict notice and Undo restores; user-visible unlink before incompatible rig stage")

static func shared_cage(host,root,tie,blade,knot,thread,history):
	var w=host.workspace
	var wt=host.weights
	var xf=thread.get_viewport_transform()*thread.global_transform
	w.run("pick")
	w.target_choice.select(4)
	w.target_choice.item_selected.emit(4)
	InputCheck.click(host,xf*Vector2(240,70))
	assert(host.chosen==knot,str(host.chosen))
	InputCheck.click(host,xf*Vector2(180,220),true)
	InputCheck.click(host,xf*Vector2(205,398),true)
	assert(host.picking.roots.size()==3 and knot in host.picking.roots and blade in host.picking.roots and thread.get_parent() in host.picking.roots,str(host.picking.roots))
	assert(wt.selection_owner()==tie)
	print("PASS C04 actual canvas group scope + Shift on Knot, Blade, new Thread group; common silhouette owner")
	w.run("weights")
	assert(host.chosen==tie and wt.target==tie and wt.available())
	wt.density.value=10
	wt.build(false)
	assert(tie.field and not tie.field.rings.is_empty())
	var m=tie.field
	var rest=m.rest.duplicate()
	var triangles=m.triangles.duplicate()
	var original=tie.skin_data.duplicate(true)
	var initial=MC.art_state(tie)
	var source=MC.source_state(tie)
	wt.cage_pose.button.button_pressed=true
	var found=-1
	var delta=Vector2(3,2)
	for i in rest.size():
		var p=wt.xf()*m.posed[i]
		assert(InputCheck.mouse(host,p,true))
		if wt.cage_pose.index!=i:
			assert(InputCheck.key(host,KEY_ESCAPE))
			continue
		assert(InputCheck.motion(host,p+delta))
		var current=MC.art_state(tie)
		var changed=0
		for k in current:
			if current[k]!=initial[k]:changed+=1
		assert(source==MC.source_state(tie) and tie.skin_data==original)
		if changed>=2:
			assert(InputCheck.mouse(host,p+delta,false))
			found=i
			break
		assert(InputCheck.key(host,KEY_ESCAPE))
	assert(found>=0 and tie.field.pose_active and tie.field.rest==rest and tie.field.triangles==triangles)
	var saved=tie.skin_data.duplicate(true)
	var posed=MC.art_state(tie)
	history.undo()
	assert(MC.art_state(tie)==initial and tie.skin_data==original)
	history.redo()
	assert(MC.art_state(tie)==posed and tie.skin_data==saved)
	checkpoint(root,"SharedCage",{"owner":str(root.get_path_to(tie)),"paths":posed,"skin":saved})
	w.run("pick")
	# The next, already verified rig path uses a specific Blade skin; do not
	# stack overlapping skin owners. Explicit Undo returns the exact source.
	history.undo()
	assert(MC.art_state(tie)==initial)
	history.undo()
	assert(tie.field==null and MC.art_state(tie)==initial)
	w.target_choice.select(0)
	w.target_choice.item_selected.emit(0)
	print("PASS C05 one silhouette cage drag moves multiple separate drawings, fixed source and topology, Undo/Redo; checkpoint before deliberate Undo for Blade rig")

static func reimport(host,root,silk,thread,stripe,light,history):
	var unit=silk.get_parent()
	while unit and unit.svg_source.is_empty():unit=unit.get_parent()
	assert(unit and unit.svg_source.items.has("Silk"))
	var old_ids=silk.document.shapes[0].point_ids.duplicate()
	var old_item=silk.document.item_id
	var old_effects=silk.effects.duplicate(true)
	var old_thread=thread.effects.duplicate(true)
	var old_warp=silk.warp
	var old_skin=silk.skin_owner()
	var old_parameters=silk.parameters.duplicate(true)
	var old_thread_parameters=thread.parameters.duplicate(true)
	var old_skin_data=old_skin.skin_data.duplicate(true)
	var width=thread.document.shapes[0].width_profile.duplicate(true)
	var correction=light.document.shapes[0].curve_smoothing.duplicate(true)
	var old_color=silk.document.shapes[0].fill
	var original_file=unit.svg_source.file
	assert(old_skin and old_warp and not old_effects.is_empty() and not width.is_empty() and not correction.is_empty())
	host.workspace.layers.show()
	host.focus(unit)
	host.workspace.run("import")
	var r=host.reimporter
	r.refresh()
	assert(r.current()==unit)
	r.dialog.file_selected.emit("res://tests/proof/import06_tie_topology.svg")
	assert(r.tasks.has("Silk") and silk.document.shapes[0].point_ids==old_ids,r.report.text)
	r.dialog.file_selected.emit("res://tests/proof/import06_tie_conflict.svg")
	assert(r.accept.disabled and silk.document.shapes[0].point_ids==old_ids and thread.slide_guide==silk,r.report.text)
	r.dialog.file_selected.emit("res://examples/Tie/import06_tie_revised.svg")
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(silk.document.item_id==old_item and silk.document.shapes[0].point_ids==old_ids)
	assert(silk.effects==old_effects and thread.effects==old_thread)
	assert(silk.warp==old_warp and silk.skin_owner()==old_skin and old_skin.skin_data==old_skin_data)
	assert(silk.parameters==old_parameters and thread.parameters==old_thread_parameters)
	assert(thread.slide_guide==silk and stripe.seam_guides.has(thread) and thread.patch_mask==silk)
	assert(thread.document.shapes[0].width_profile==width and light.document.shapes[0].curve_smoothing==correction)
	assert(unit.svg_source.file=="res://examples/Tie/import06_tie_revised.svg" and silk.document.shapes[0].fill.is_equal_approx(Color("#1b8896")))
	history.undo()
	assert(unit.svg_source.file==original_file and silk.document.shapes[0].fill==old_color and thread.effects==old_thread)
	history.redo()
	assert(unit.svg_source.file=="res://examples/Tie/import06_tie_revised.svg" and silk.document.shapes[0].fill.is_equal_approx(Color("#1b8896")))
	assert(thread.document.shapes[0].width_profile==width and light.document.shapes[0].curve_smoothing==correction)
	print("PASS C06 same authored rigged tie reimport, topology mapping/conflict guard, compatible fill update, preserve links/skin/parameters/Warp/maps/taper/local correction, one Undo/Redo")
