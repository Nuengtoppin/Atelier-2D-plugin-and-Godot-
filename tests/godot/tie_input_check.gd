@tool
extends RefCounted

const Art=preload("res://addons/atelier/runtime/art.gd")

static func mouse(host,p,pressed,shift=false,ctrl=false,alt=false,double=false,button=MOUSE_BUTTON_LEFT):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=button
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and button==MOUSE_BUTTON_LEFT else 0
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.alt_pressed=alt
	e.double_click=double
	return host._forward_canvas_gui_input(e)

static func motion(host,p):
	var e=InputEventMouseMotion.new()
	e.position=p
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	return host._forward_canvas_gui_input(e)

static func click(host,p,shift=false,ctrl=false,alt=false,double=false):
	assert(mouse(host,p,true,shift,ctrl,alt,double))
	assert(mouse(host,p,false,shift,ctrl,alt))

static func key(host,code,alt=false):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	e.alt_pressed=alt
	return host._forward_canvas_gui_input(e)

static func at(art,p):
	return art.get_viewport_transform()*art.global_transform*p

static func choose_patch(host,source,mask):
	host.focus(source)
	host.workspace.run("patch")
	var p=host.patch_tool
	var found=false
	for i in p.source.item_count:
		if p.source.get_item_metadata(i)[0]==source:
			p.source.select(i)
			p.choose()
			found=true
			break
	assert(found)
	found=false
	for i in p.mask.item_count:
		if p.mask.get_item_metadata(i)[0]==mask:
			p.mask.select(i)
			p.select_mask()
			found=true
			break
	assert(found and p.valid() and p.ink==source and p.target==mask)
	return p

static func band_result(source):
	var s=source.document.shapes[0]
	var polygon=source.contour(s)
	if polygon[0]==polygon[-1]:polygon.resize(polygon.size()-1)
	return Art.Seams.clip_band(polygon,source.mask_for(s))

static func stroke_probe(source):
	var s=source.document.shapes[0]
	var marks=[]
	var path=source.contour(s,marks)
	var xf=source.get_viewport_transform()*source.global_transform*s.matrix
	var cut=Art.Patch.cut(path,marks,[Vector3(0,marks[-1],Art.Patch.HIDE)],source.mask_for(s))
	var best=0.0
	var probe=Vector2.INF
	for piece in cut.pieces:
		if not piece[3]:continue
		for t in [0.25,0.5,0.75]:
			var q=xf*piece[0].lerp(piece[1],t)
			var near=INF
			for r in cut.runs:
				for i in range(1,r.size()):
					near=minf(near,q.distance_to(Geometry2D.get_closest_point_to_segment(q,xf*r[i-1],xf*r[i])))
			if near>best:
				best=near
				probe=q
	assert(probe.is_finite() and best>maxf(6.0,s.width*0.5*maxf(xf.x.length(),xf.y.length())+2.0))
	return probe

static func check(host):
	var tree=host.get_tree()
	for f in 600:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	# open_workshop switches tools after 45 frames. Let its deferred
	# selection bootstrap finish before deliberately clearing the native tree.
	for i in 60:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	var l=w.layers
	l.show()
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
	var unit=host.chosen
	assert(unit.name=="tie" and host.picking.mode=="pick" and not host.move_tool.button_pressed)
	var cap=unit.get_node("Tie/Knot/Cap")
	var stripe=unit.get_node("Tie/Blade/Stripe")
	var cap_xy=at(cap,Vector2(208,70))
	var stripe_xy=at(stripe,Vector2(210,228))
	assert(host.picking.hits(cap_xy,[],false)==[cap] and host.picking.hits(stripe_xy,[],false)==[stripe])
	var base=unit.transform
	var ids=cap.document.shapes[0].point_ids.duplicate()
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	assert(mouse(host,cap_xy,true))
	assert(not host.picking.pending_frame.is_empty() and not host.picking.dragging_frame and host.frame.drag.is_empty())
	assert(mouse(host,cap_xy,false))
	assert(host.chosen==cap and unit.transform==base and host.picking.mode=="pick")
	print("PASS tie input: SVG library Add retains group in pick, first stationary click selects visible child without transform")
	# Initial scene context without any native tree selection, including late
	# loading after the plugin's initial deferred sync. The first click is enough.
	EditorInterface.get_selection().clear()
	await tree.process_frame
	host.sync()
	assert(host.chosen==null and host.rig.root==unit.get_parent(),str([host.chosen,host.rig.root,unit.get_parent(),EditorInterface.get_selection().get_selected_nodes()]))
	# The editor may recenter its viewport between these frames on a new
	# project layout. Click the same world location, not stale screen pixels.
	cap_xy=at(cap,Vector2(208,70))
	stripe_xy=at(stripe,Vector2(210,228))
	assert(host.picking.hits(cap_xy,[],false)==[cap])
	host.picking.canvas_scene=null
	assert(mouse(host,cap_xy,true))
	assert(mouse(host,cap_xy,false))
	assert(host.chosen==cap and unit.transform==base)
	print("PASS tie input: cold saved-scene canvas sync and sole Figure permit first click with no native row selected")
	EditorInterface.get_selection().clear()
	await host.bootstrap_scene_selection(root)
	assert(host.chosen==unit.get_parent() and EditorInterface.get_selection().get_selected_nodes()==[unit.get_parent()])
	click(host,cap_xy)
	assert(host.chosen==cap and unit.transform==base)
	await host.bootstrap_scene_selection(root)
	assert(host.chosen==cap) # never overwrite a restored/explicit native selection
	print("PASS tie input: initial sole Figure native bootstrap, first click and restored selection preserved")
	var blank=at(cap,Vector2(1050,900))
	assert(host.picking.detail(blank).is_empty())
	click(host,stripe_xy)
	assert(host.chosen==stripe)
	click(host,blank)
	assert(host.chosen==unit.get_parent() and EditorInterface.get_selection().get_selected_nodes()==[unit.get_parent()])
	click(host,cap_xy)
	assert(host.chosen==cap and unit.transform==base)
	host.workspace.run("fx")
	assert(mouse(host,blank,true) and mouse(host,blank,false))
	assert(host.chosen==cap and host.workspace.pages.is_visible_in_tree())
	host.workspace.run("pick")
	print("PASS tie input: blank click preserves neutral Figure and next Art selection; inactive effect panel miss retains Art/page")
	# Native tool remains untouched; multiple Figures never auto-select a rig.
	host.workspace.run("select")
	EditorInterface.get_selection().clear()
	host.sync()
	assert(not mouse(host,cap_xy,true) and host.chosen==null)
	host.workspace.run("pick")
	var other=Node2D.new()
	other.name="OtherFigure"
	other.set_meta("atelier_group",true)
	root.add_child(other)
	other.owner=root
	host.sync()
	assert(host.rig.root==null and host.chosen==null)
	click(host,cap_xy)
	assert(host.chosen==cap and host.rig.root==unit.get_parent())
	root.remove_child(other)
	other.free()
	print("PASS tie input: native selection retained and multiple Figures establish explicit scope only at clicked visible Art")

	host.focus(unit)
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(3,1)))
	assert(unit.transform==base and not host.picking.pending_frame.is_empty() and not host.picking.dragging_frame)
	assert(mouse(host,cap_xy+Vector2(3,1),false))
	assert(host.chosen==cap and unit.transform==base)
	print("PASS tie input: normal sub-threshold mouse jitter selects the child, no group write")

	host.focus(unit)
	var local=cap.transform
	assert(host.frame.hit(host.frame.layout(unit),cap_xy)==host.frame.MOVE)
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(22,18)))
	assert(host.picking.dragging_frame and unit.transform!=base and cap.transform==local)
	assert(mouse(host,cap_xy+Vector2(22,18),false))
	assert(not host.picking.dragging_frame and host.chosen==unit)
	history.undo()
	assert(unit.transform.is_equal_approx(base) and cap.transform==local and cap.document.shapes[0].point_ids==ids)
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(20,15)))
	assert(unit.transform!=base)
	assert(key(host,KEY_ESCAPE))
	assert(unit.transform.is_equal_approx(base) and not host.picking.dragging_frame)
	mouse(host,cap_xy,false)
	print("PASS tie input: deliberate group drag over threshold remains one Undo; Escape restores")

	host.focus(unit)
	assert(mouse(host,cap_xy,true))
	assert(not host.picking.pending_frame.is_empty())
	assert(mouse(host,cap_xy,true,false,false,false,false,MOUSE_BUTTON_RIGHT))
	assert(host.picking.pending_frame.is_empty() and unit.transform==base and not l.context.visible)
	mouse(host,cap_xy,false)
	print("PASS tie input: RMB cancels pending frame gesture without opening unrelated menu")
	assert(mouse(host,cap_xy,true))
	var lost=InputEventMouseMotion.new()
	lost.position=cap_xy+Vector2(40,40)
	lost.button_mask=0
	host._forward_canvas_gui_input(lost)
	assert(host.picking.pending_frame.is_empty() and unit.transform==base)
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(15,13)))
	assert(unit.transform!=base)
	host._forward_canvas_gui_input(lost)
	assert(not host.picking.dragging_frame and host.frame.drag.is_empty() and unit.transform.is_equal_approx(base))
	print("PASS tie input: lost pointer release never leaves pending selection or uncommitted group motion")

	# Clicking a member and then Shift another yields independent roots.
	click(host,cap_xy)
	click(host,stripe_xy,true)
	assert(host.picking.roots.size()==2 and cap in host.picking.roots and stripe in host.picking.roots)
	var cap_base=cap.transform
	var stripe_base=stripe.transform
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(19,18)))
	assert(host.picking.dragging_frame)
	assert(cap.transform!=cap_base and stripe.transform!=stripe_base and unit.transform==base)
	assert(mouse(host,cap_xy+Vector2(19,18),false))
	history.undo()
	assert(cap.transform.is_equal_approx(cap_base) and stripe.transform.is_equal_approx(stripe_base))
	click(host,stripe_xy,false,true)
	assert(host.chosen==cap and host.picking.roots==[cap])
	print("PASS tie input: Shift adds separate leaves, multi-frame deliberate drag moves both, Ctrl subtracts, Undo")

	host.focus(unit)
	click(host,cap_xy,false,false,false,true)
	assert(host.chosen==cap and host.picking.scope==cap and host.nodes.toggle.button_pressed)
	assert(key(host,KEY_ESCAPE))
	assert(host.picking.scope==null and host.picking.mode=="pick")
	host.focus(unit)
	click(host,cap_xy,false,false,true,true)
	assert(host.chosen==cap.get_parent() and host.picking.scope==cap.get_parent() and host.picking.mode=="pick")
	click(host,cap_xy)
	assert(host.chosen==cap and host.picking.scope==cap.get_parent())
	assert(key(host,KEY_ESCAPE))
	assert(host.picking.scope==null and host.picking.mode=="pick")
	print("PASS tie input: double-click opens leaf nodes, Alt+double-click isolates parent, Escape returns")

	# Native plain keys are not intercepted; only explicit local chords.
	host.focus(unit)
	assert(not key(host,KEY_L) and host.picking.mode=="pick")
	assert(key(host,KEY_L,true) and host.picking.mode=="lasso")
	assert(key(host,KEY_G,true) and host.move_tool.button_pressed and host.subject==unit)
	assert(mouse(host,cap_xy,true))
	assert(motion(host,cap_xy+Vector2(13,17)))
	assert(mouse(host,cap_xy+Vector2(13,17),false))
	assert(unit.transform!=base)
	history.undo()
	assert(unit.transform.is_equal_approx(base))
	assert(key(host,KEY_V,true) and host.picking.mode=="pick" and not host.move_tool.button_pressed)
	click(host,cap_xy)
	assert(key(host,KEY_N,true) and host.nodes.toggle.button_pressed)
	w.refresh()
	var magnet=host.snap.magnet.button_pressed
	assert(key(host,KEY_M,true) and host.snap.magnet.button_pressed!=magnet)
	assert(key(host,KEY_M,true) and host.snap.magnet.button_pressed==magnet)
	assert(key(host,KEY_V,true) and host.picking.mode=="pick")
	print("PASS tie input: local Alt+L/G/V/N/M switch modes, explicit frame moves and Undo; plain key not captured")

	host.focus(unit)
	l.refresh()
	l.list.button_clicked.emit(l.items[cap],1,1,MOUSE_BUTTON_LEFT)
	assert(l.effective_locked(cap) and l.protected(unit,true))
	host.focus(unit)
	assert(mouse(host,stripe_xy,true))
	assert(motion(host,stripe_xy+Vector2(10,8)))
	assert(mouse(host,stripe_xy+Vector2(10,8),false))
	assert(unit.transform==base and not host.picking.dragging_frame and host.frame.drag.is_empty())
	history.undo()
	assert(not l.effective_locked(cap))
	print("PASS tie input: locked descendant blocks group frame while read-only canvas selection remains")

	# Match rendered fill clipping for an actual overlapping pair in tie.svg.
	var light=unit.get_node("Tie/Blade/Light")
	var silk=unit.get_node("Tie/Blade/Silk")
	var overlap_xy=at(stripe,Vector2(183,245))
	var remain_xy=at(stripe,Vector2(218,220))
	assert(host.picking.hits(overlap_xy,[],false)==[stripe] and host.picking.hits(remain_xy,[],false)==[stripe])
	var patch=choose_patch(host,stripe,light)
	patch.band.button_pressed=true
	assert(stripe.patch_rule.band and stripe.patch_rule.enabled and stripe.patch_mask==light)
	var clipped=band_result(stripe)
	assert(clipped.error=="" and not clipped.pieces.is_empty())
	var fill_paths=host.picking.geometry(stripe).filter(func(path):return path[1])
	assert(fill_paths.size()==clipped.pieces.size())
	var x=stripe.get_viewport_transform()*stripe.global_transform*stripe.document.shapes[0].matrix
	for j in fill_paths.size():assert(fill_paths[j][0]==x*clipped.pieces[j])
	w.run("pick")
	assert(host.picking.hits(overlap_xy,[],false)==[light] and host.picking.hits(remain_xy,[],false)==[stripe])
	click(host,overlap_xy)
	assert(host.chosen==light)
	history.undo()
	assert(not stripe.patch_rule.get("band",false) and host.picking.hits(overlap_xy,[],false)==[stripe])
	history.redo()
	assert(stripe.patch_rule.band and host.picking.hits(overlap_xy,[],false)==[light])
	var book=PackedScene.new()
	assert(book.pack(root)==OK)
	assert(ResourceSaver.save(book,"res://tests/proof/TieInputMaskReopen.tscn")==OK)
	EditorInterface.open_scene_from_path("res://tests/proof/TieInputMaskReopen.tscn")
	for f in 14:await tree.process_frame
	root=EditorInterface.get_edited_scene_root()
	unit=root.get_node("Figure/tie")
	stripe=unit.get_node("Tie/Blade/Stripe")
	light=unit.get_node("Tie/Blade/Light")
	silk=unit.get_node("Tie/Blade/Silk")
	overlap_xy=at(stripe,Vector2(183,245))
	remain_xy=at(stripe,Vector2(218,220))
	history=h.get_history_undo_redo(h.get_object_history_id(root))
	host.focus(unit)
	w.run("pick")
	assert(stripe.patch_mask==light and stripe.patch_rule.band and host.picking.hits(overlap_xy,[],false)==[light] and host.picking.hits(remain_xy,[],false)==[stripe])
	click(host,overlap_xy)
	assert(host.chosen==light)
	print("PASS tie input: actual AutoPatch fill band click-through on tie, retained fill, matching runtime pieces, Undo/Redo and editor reload")

	# Hidden/invalid mask keeps the original fill just like runtime.
	host.focus(unit)
	l.refresh()
	l.list.button_clicked.emit(l.items[light],1,0,MOUSE_BUTTON_LEFT)
	assert(not light.visible and host.picking.hits(overlap_xy,[],false)==[stripe])
	history.undo()
	assert(light.visible and host.picking.hits(overlap_xy,[],false)==[light])
	print("PASS tie input: AutoPatch missing visible mask falls back to original fill and Undo restores cut")

	# A band cut must not remove the stroke unless its own spans mask it.
	host.focus(stripe)
	var styled=preload("res://addons/atelier/editor/contour.gd").copy_shape(stripe.document.shapes[0])
	styled.stroke=Color("123456")
	styled.width=3.0
	assert(preload("res://addons/atelier/editor/topology.gd").new().commit(host,stripe,styled,"QA stroke")== "")
	patch=choose_patch(host,stripe,light)
	assert(patch.linked() and patch.band.button_pressed and stripe.patch_rule.spans.is_empty())
	var probe=stroke_probe(stripe)
	assert(host.picking.hits(probe,[],false)==[stripe])
	patch.all()
	assert(stripe.patch_rule.band and not stripe.patch_rule.spans.is_empty())
	w.run("pick")
	assert(host.picking.hits(probe,[],false)==[light])
	history.undo()
	assert(stripe.patch_rule.band and stripe.patch_rule.spans.is_empty() and host.picking.hits(probe,[],false)==[stripe])
	print("PASS tie input: fill-only band retains visible stroke; explicit stroke masking removes it and Undo restores")

	patch=choose_patch(host,stripe,light)
	patch.band.button_pressed=false
	patch.all()
	assert(not stripe.patch_rule.band and not stripe.patch_rule.spans.is_empty())
	w.run("pick")
	assert(host.picking.hits(overlap_xy,[],false)==[stripe])
	print("PASS tie input: stroke-only AutoPatch keeps entire selectable fill")

	# Complete legal clip yields no fill; a hole produces runtime fallback.
	host.focus(stripe)
	styled=preload("res://addons/atelier/editor/contour.gd").copy_shape(stripe.document.shapes[0])
	styled.stroke.a=0
	assert(preload("res://addons/atelier/editor/topology.gd").new().commit(host,stripe,styled,"QA no stroke")== "")
	patch=choose_patch(host,stripe,silk)
	patch.band.button_pressed=true
	assert(stripe.patch_rule.band and stripe.patch_mask==silk)
	clipped=band_result(stripe)
	assert(clipped.error=="" and clipped.pieces.is_empty() and host.picking.geometry(stripe).is_empty())
	w.run("pick")
	assert(host.picking.hits(remain_xy,[],false)==[silk])
	print("PASS tie input: fully covered band has no fill hit and underlying visible Art is selected")

	patch=choose_patch(host,stripe,silk)
	patch.clear()
	host.focus(silk)
	host.change(silk,"z_index",silk.z_index,10,"QA place Silk front")
	patch=choose_patch(host,silk,stripe)
	patch.band.button_pressed=true
	assert(silk.patch_rule.band)
	clipped=band_result(silk)
	assert(clipped.error!="" and not clipped.pieces.is_empty())
	w.run("pick")
	assert(host.picking.hits(remain_xy,[],false)==[silk])
	print("PASS tie input: hole/invalid fill clip preserves original hit exactly like runtime fallback")

	host.change(silk,"z_index",silk.z_index,0,"QA restore Silk order")
	# Passive effect tabs stay open while clicking actual artwork.
	host.focus(silk)
	w.run("fx")
	assert(key(host,KEY_ESCAPE))
	assert(not host.influences.editing() and host.picking.mode=="")
	var tab=w.pages.current_tab
	cap=EditorInterface.get_edited_scene_root().get_node("Figure/tie/Tie/Knot/Cap")
	assert(is_instance_valid(cap))
	var q=at(cap,Vector2(208,70))
	click(host,q)
	assert(host.chosen==cap and w.pages.current_tab==tab)
	print("PASS tie input: inactive effect panel picks actual Art without collapsing its page")
	# Explicit native selection remains native, and return to Atelier is clear.
	w.run("select")
	assert(w.native_selection and not mouse(host,q,true) and host.chosen==cap)
	w.target_choice.select(2)
	w.target_choice.item_selected.emit(2)
	assert(not w.native_selection and host.picking.target_kind==2)
	click(host,q)
	assert(host.chosen==cap)
	print("PASS tie input: native Godot forwarding and explicit fill target toolbar")
	w.target_choice.select(4)
	w.target_choice.item_selected.emit(4)
	click(host,q)
	assert(host.chosen==cap.get_parent())
	assert(key(host,KEY_UP,true))
	assert(host.chosen==cap.get_parent().get_parent())
	print("PASS tie input: group target selects immediate folder and Alt-Up climbs actual ancestry")
	# Group target area uses actual descendant outlines, not Godot node origins.
	host.picking.select_nodes([])
	w.run("lasso")
	var a=at(cap,Vector2(120,20))
	var b=at(cap,Vector2(285,390))
	assert(mouse(host,a,true))
	assert(motion(host,Vector2(b.x,a.y)))
	assert(motion(host,b))
	assert(motion(host,Vector2(a.x,b.y)))
	assert(mouse(host,a,false))
	var knot=cap.get_parent()
	var blade=stripe.get_parent()
	assert(knot in host.picking.roots and blade in host.picking.roots and host.picking.roots.size()==2)
	assert(host.warp_tool.drawings().size()==5)
	w.run("warp")
	assert(host.warp_tool.active)
	w.run("pick")
	print("PASS tie input: contour lasso selects two groups and opens one shared Warp for their five drawings")
	w.target_choice.select(0)
	w.target_choice.item_selected.emit(0)
	# A second independently styled path in the same Art can be selected
	# without moving/duplicating its owning Node.
	var contour=preload("res://addons/atelier/editor/contour.gd")
	var second=contour.copy_shape(cap.document.shapes[0])
	second.svg_id="QA_second_path"
	second.matrix.origin+=Vector2(145,0)
	var original=cap.document
	host.change(cap,"document",original,contour.replace(original,second),"QA multiple paths")
	var q2=at(cap,Vector2(353,70))
	w.target_choice.select(1)
	w.target_choice.item_selected.emit(1)
	click(host,q2)
	assert(host.chosen==cap and host.nodes.active==1)
	w.run("nodes")
	click(host,q)
	assert(host.chosen==cap and host.nodes.active==0 and host.nodes.toggle.button_pressed)
	w.target_choice.select(3)
	w.target_choice.item_selected.emit(3)
	var q3=at(cap,second.matrix*second.curve.get_point_position(0))
	click(host,q3)
	assert(host.chosen==cap and host.nodes.active==1)
	assert(host.picking.detail(q2,3).is_empty())
	host.change(cap,"document",cap.document,original,"QA remove paths")
	w.target_choice.select(0)
	w.target_choice.item_selected.emit(0)
	print("PASS tie input: curve and stroke targets distinguish same-Art paths, Nodes can switch paths on canvas")
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 12:await tree.process_frame
	var ribbon=EditorInterface.get_edited_scene_root().get_node("Figure/Bend/Ribbon")
	host.focus(ribbon)
	w.run("keys")
	assert(host.keys.bound())
	host.keys.edit.button_pressed=true
	w.run("pick")
	assert(w.key_held())
	var path=host.picking.geometry(ribbon)
	assert(not path.is_empty())
	var pos=path[0][0][0]
	var before=ribbon.transform
	click(host,pos,false,false,false,true)
	assert(w.key_held() and host.picking.scope==null and not host.nodes.toggle.button_pressed and ribbon.transform==before)
	assert(key(host,KEY_G,true))
	assert(w.key_held() and not host.move_tool.button_pressed)
	w.release_key()
	print("PASS tie input: held pose permits read-only double-click but never node entry/frame via shortcut")
