@tool
extends RefCounted

## In a scratch copy run the editor on examples/Sprout/Travel.tscn
## with -- --c03-editor-check. Screenshots require a graphical display.
const I=preload("edit09_check.gd")
const UI=preload("effect_context_check.gd")
const H=preload("native_history_check_helper.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Patch=Art.Patch
const FX=Art.FX
const TOLERANCE=0.01

static func frames(tree,count):
	for i in count:await tree.process_frame

static func capture(tree,name):
	if DisplayServer.get_name()=="headless":return null
	var img=tree.root.get_texture().get_image()
	assert(img and not img.is_empty())
	assert(img.save_png("res://tests/proof/c03-"+name+".png")==OK)
	return img

static func red_near(image,p):
	for x in range(-4,5):
		for y in range(-4,5):
			var q=Vector2i(p.round())+Vector2i(x,y)
			if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(q):continue
			var c=image.get_pixelv(q)
			if c.r>0.60 and c.g<0.37 and c.b<0.43:return true
	return false

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	if DisplayServer.get_name()=="headless":tree.root.size=Vector2i(1920,1080)
	await frames(tree,40)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://examples/Sprout/Travel.tscn",root.scene_file_path)
	var fig=root.get_node("Figure")
	var art=fig.get_node("Ink")
	var guide=fig.get_node("Ellipse")
	var s=art.document.shapes[0]
	var ids=s.point_ids.duplicate()
	var initial=art.slide_position
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,8)
	var w=h.edit_screen
	var c=w.canvas
	h.focus(art)
	w.modes.nodes.pressed.emit()
	await frames(tree,5)
	c.fit_rect(Rect2(70,50,900,390))
	var pos=h.nodes.matrix()*s.curve.get_point_position(1)
	I.mouse(c,pos,MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.get_item_index(36)>=0)
	h.nodes.node_menu.hide()
	h.nodes.node_menu.id_pressed.emit(36)
	await frames(tree,6)
	var f=h.influences
	assert(w.mode=="fx" and f.art==art and f.editing())
	c.fit_rect(Rect2(70,50,900,390))
	await frames(tree,3)
	var before=art.contour(s)
	var old_pass=c.draw_pass
	var guide_path=FX.guide_path(art)
	var start=f.anchor_pixels()[1]
	I.mouse(c,start,1,true)
	assert(f.dragging and f.scrub)
	var dest=start
	for step in [0.31,0.22,0.13]:
		var expected=FX.project(guide_path,Vector2.ZERO,step).point
		dest=h.viewport_for(art)*expected
		I.motion(c,dest,1)
		await frames(tree,4)
		var proof=f.travel_probe
		assert(c.draw_pass>old_pass and proof.get("held",false) and f.dragging,str([c.draw_pass,old_pass,proof,f.dragging]))
		assert(proof.gap<TOLERANCE and proof.target.distance_to(expected)<TOLERANCE,str(proof))
		assert(art.contour(s)!=before and art.document.shapes[0].point_ids==ids)
		var actual=art.overlay_paths.filter(func(item):return not item[2] and item[4]==0)
		assert(actual.size()==1)
		var path=actual[0][1]
		assert((art.global_transform*s.matrix*path[-1]).distance_to(expected)<TOLERANCE)
		var image=capture(tree,"travel-%02d"%roundi(step*100))
		if image:
			var at=f.xf()*path[0].lerp(path[-1],0.40)
			assert(red_near(image,c.get_global_transform_with_canvas()*at),"Missing red authored ink while held")
		print("PASS C03 held Travel ",proof.value,"%, draw ",c.draw_pass,", visible stroke gap ",proof.gap," < ",TOLERANCE)
		old_pass=c.draw_pass
	I.mouse(c,dest,1,false)
	assert(not f.dragging and not f.scrub)
	assert(H.native(w) and is_equal_approx(art.slide_position,initial))
	f.focus_travel()
	start=f.anchor_pixels()[1]
	I.mouse(c,start,1,true)
	I.motion(c,dest,1)
	assert(f.dragging)
	I.motion(c,dest,0)
	assert(not f.dragging and not f.scrub and is_equal_approx(art.slide_position,initial))
	print("PASS C03 native Undo and loss of pointer restore original Travel")
	w.choose("pick")
	h.focus(fig)
	w.choose("rectangle")
	var a=c.camera()*Vector2(325,160)
	var b=c.camera()*Vector2(415,315)
	I.mouse(c,a,1,true)
	I.motion(c,b,1)
	I.mouse(c,b,1,false)
	var box=h.chosen
	assert(box is Art and box!=art and box!=guide and box.document.shapes[0].closed)
	w.choose("pick")
	h.picking.select_nodes([guide,box])
	await frames(tree, 5)
	assert(not w.modes.patch.disabled, w.modes.patch.tooltip_text)
	await preload("edit20_palette_check.gd").click_button(tree, w.modes.patch, w.palette_scroll)
	await frames(tree,5)
	var auto=h.patch_tool
	assert(auto.valid() and auto.ink in [guide,box] and auto.target in [guide,box] and auto.ink!=auto.target,auto.hint.text)
	var old_ink=auto.ink
	var old_mask=auto.target
	assert(not auto.swap_button.disabled)
	auto.swap_button.pressed.emit()
	assert(auto.ink==old_mask and auto.target==old_ink)
	assert(auto.current_rule().is_empty())
	print("PASS AutoPatch: selected two figures, explicit reverse roles, no mutation before confirmation")
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var thread=h.chosen
	var ends=[Vector2(115,236),Vector2(944,236)]
	for q in ends:I.click(c,c.camera()*q)
	w.pen_finish.pressed.emit()
	assert(thread!=art and thread.document.shapes.size()==1)
	var stroke=thread.document.shapes[0]
	var original=stroke.point_ids.duplicate()
	# Make small alpha and taper changes legible in the graphical evidence.
	var document=thread.document.duplicate()
	var bold=stroke.duplicate()
	bold.width=18
	bold.stroke=Color("205773")
	document.shapes=[bold]
	h.change(thread,"document",thread.document,document,"QA stroke width")
	stroke=bold
	w.modes.patch.pressed.emit()
	await frames(tree,5)
	var p=h.patch_tool
	assert(w.mode=="patch" and p.panel.is_visible_in_tree())
	p.pick_source.button_pressed=true
	I.click(c,c.camera()*Vector2(145,236))
	assert(p.ink==thread and p.shape==stroke and p.picking=="")
	p.pick_mask.button_pressed=true
	I.click(c,c.camera()*Vector2(675,236))
	assert(p.target==guide and p.valid(),p.hint.text)
	UI.choose(p.side,0)
	UI.choose(p.cap,2)
	p.length_box.value=46
	UI.choose(p.side,1)
	UI.choose(p.cap,3)
	p.length_box.value=54
	p.whole_button.pressed.emit()
	assert(p.linked() and p.current_rule().end.cap=="taper" and p.current_rule().start.alpha)
	p.pick_mask.button_pressed=true
	I.click(c,c.camera()*Vector2(367,220))
	assert(p.target==box and not p.linked())
	UI.choose(p.side,0)
	UI.choose(p.cap,4)
	p.length_box.value=36
	p.whole_button.pressed.emit()
	assert(thread.patch_entries(stroke).size()==2)
	var masks=thread.patch_rule.duplicate(true)
	assert(H.native(w) and thread.patch_entries(stroke).size()==1)
	assert(H.native(w,true) and thread.patch_rule==masks)
	await frames(tree,3)
	assert(thread.overlay_paths.size()==3,str(thread.overlay_paths.size()))
	var marks=[]
	var path=thread.contour(stroke,marks)
	var cut=thread.cut_patches(stroke,path,marks,Patch.prepare(thread,stroke))
	assert(cut.runs.size()==3 and cut.styles[1].end.cap=="taper" and cut.styles[2].start.alpha)
	assert(cut.styles[0].end.alpha and cut.styles[0].end.cap=="taper")
	assert(cut.styles[1].offset>0 and cut.styles[2].offset>cut.styles[1].offset)
	assert(cut.styles[0].bounds==thread.paint_bounds(path))
	capture(tree,"two-masks")
	print("PASS C03 two canvas-picked masks with independent taper/alpha, native Undo/Redo, gradient bounds, three visible runs")
	p.fixed.button_pressed=true
	UI.choose(p.side,0)
	UI.choose(p.cap,1)
	UI.choose(p.side,1)
	UI.choose(p.cap,4)
	p.brush.button_pressed=true
	var spot=c.camera()*Vector2(200,236)
	p.size.value=maxf(2,roundf(9.0*c.zoom))
	var move=Vector2(16.0*c.zoom,0)
	I.mouse(c,spot,1,true)
	I.motion(c,spot+move,1)
	await frames(tree,3)
	assert(not thread.patch_preview.is_empty() and thread.patch_rule==masks and thread.overlay_paths.size()==4,str([p.hint.text, p.editing(), p.drag,thread.patch_preview,thread.overlay_paths.size()]))
	capture(tree,"fixed-held")
	I.mouse(c,spot+move,1,false)
	assert(thread.patch_preview.is_empty() and p.current_rule().fixed and thread.patch_entries().size()==3)
	assert(stroke.point_ids==original)
	var saved=thread.patch_rule.duplicate(true)
	I.click(c,spot,true)
	assert(p.current_rule().spans.any(func(span):return span.z==Patch.KEEP))
	I.mouse(c,spot,2,true)
	I.mouse(c,spot,2,false)
	assert(not p.current_rule().spans.any(func(span):return span.z==Patch.KEEP))
	assert(H.native(w) and H.native(w) and thread.patch_rule==saved)
	p.brush.button_pressed=false
	# Move an actual mask during a frame-tool drag. The visible cuts must
	# recompute BEFORE release, while material intervals remain unchanged.
	w.choose("pick")
	h.focus(box)
	w.choose("frame")
	await frames(tree,4)
	if c.zoom<0.8:c.zoom_at(c.camera()*Vector2(365,195),0.8/c.zoom)
	var x0=box.global_position
	var previous=thread.overlay_paths[2][1][0]
	var grab=c.camera()*Vector2(365,195)
	I.mouse(c,grab,1,true)
	I.motion(c,grab+Vector2(18*c.zoom,0),1)
	await frames(tree,4)
	assert(box.global_position!=x0 and thread.patch_rule==saved and stroke.point_ids==original,str([box.global_position,x0,thread.patch_rule==saved,c.zoom,stroke.point_ids==original]))
	assert(thread.overlay_paths[2][1][0].distance_to(previous)>1.0)
	capture(tree,"moving-mask")
	I.mouse(c,grab+Vector2(18*c.zoom,0),1,false)
	assert(H.native(w) and box.global_position.is_equal_approx(x0))
	print("PASS C03 mask drag updates posed ink before release. Fixed cut stays on path. Keep, Erase and Undo retain IDs.")
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK)
	var file="res://tests/proof/C03Masks.tscn"
	assert(ResourceSaver.save(packed,file)==OK)
	var reread=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	var reopened=reread.instantiate()
	var other=reread.instantiate()
	tree.root.add_child(reopened)
	tree.root.add_child(other)
	var result=reopened.get_node(root.get_path_to(thread))
	var second=other.get_node(root.get_path_to(thread))
	assert(result.patch_rule==saved and result.patch_entries().size()==3)
	assert(result.patch_entries()[0].mask==null)
	for i in [1,2]:
		assert(result.patch_entries()[i].mask!=second.patch_entries()[i].mask)
		assert(result.patch_entries()[i].mask.figure==result.figure)
	assert(result.document.shapes[0].point_ids==original)
	assert(Patch.prepare(result,result.document.shapes[0]).size()==3)
	same_ink(result)
	reopened.free()
	other.free()
	print("PASS C03 PackedScene round trip preserves three assignments and remaps targets independently for two instances")
	await source_drag(h,w,c,thread,stroke,original)
	await fork(h,w,c,fig,root)
	await held_corner(h,w,c,fig)
	tree.quit(0)

# Only the disposable reopened scene gets visibility keys. The command
# must follow the evaluated paths even when width matching is active.
static func fork_availability(joins, art: Art):
	var samples := {}
	for i in [1, 2]:
		samples[art.document.shapes[i].svg_id] = {100: {"ink_visible": false}}
	art.parameters = {"@manual": {"line_keys": samples}}
	for x in [0, 49, 50, 100, 0]:
		art.manual_value = x
		var visible := 0
		for shape in art.document.shapes:
			if Art.Branch.eligible(shape) and art.styled_shape(shape).ink_visible:
				visible += 1
		assert((visible >= 2) == (x < 50))
		assert(joins.has_fork_pair(art) == (visible >= 2))
	art.preview_layer = "No matching artwork"
	assert(not joins.has_fork_pair(art))


static func fork(h,w,c,fig,root):
	var tree=h.get_tree()
	w.choose("pick")
	for sibling in fig.get_children():
		if sibling is Art:h.change(sibling,"visible",true,false,"QA isolate fork")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var a=h.chosen
	await frames(tree,4)
	c.fit_rect(Rect2(45,50,460,315))
	var shapes=[
		[Vector2(280,338),Vector2(276,228),Vector2(245,77)],
		[Vector2(347,180),Vector2(456,83)],
		[Vector2(193,187),Vector2(97,130)]
	]
	for line in shapes:
		w.pen_new.pressed.emit()
		for pt in line:I.click(c,c.camera()*pt)
		w.pen_finish.pressed.emit()
	assert(a.document.shapes.size()==3,str(a.document.shapes.size()))
	var doc=a.document.duplicate()
	doc.shapes=[]
	for k in 3:
		var s=a.document.shapes[k].duplicate()
		s.stroke=Color(0.13,0.28,0.44,0.59)
		s.width=[29.0,12.0,15.0][k]
		if k>0:s.line_style={"end":{"cap":"taper","length":80.0}}
		doc.shapes.append(s)
	h.change(a,"document",a.document,doc,"QA fork widths")
	var axes=doc.shapes.map(func(s):return s.curve.get_point_position(0))
	var j=h.joins
	w.choose("pick")
	assert(h.picking.select_path_targets([{"art":a,"id":doc.shapes[1].svg_id},{"art":a,"id":doc.shapes[0].svg_id}]))
	w.modes.joins.pressed.emit()
	await frames(tree,5)
	c.fit_rect(Rect2(45,50,460,315))
	assert(j.art==a and j.branch_pick.is_visible_in_tree())
	await preload("edit13_links_check.gd").modifier(tree,c,j,j.TRIM)
	assert(j.branch_pick.button_pressed and j.branch_clean.button_pressed and not j.branch_merge.button_pressed)
	I.click(c,c.camera()*shapes[1][0])
	I.click(c,c.camera()*shapes[0][1])
	assert(a.branch_preview.size()==1 and a.branch_preview[0].get("clean_contact",false))
	j.cancel_preview()
	assert(a.branch_rules.is_empty() and a.branch_preview.is_empty())
	# Return to layer selection before the unrestricted, successive A picks.
	w.choose("pick")
	h.focus(a)
	w.modes.joins.pressed.emit()
	for k in [1,2]:
		if k==1:await preload("edit13_links_check.gd").modifier(tree,c,j,j.FORK)
		else:j.branch_pick.button_pressed=true
		j.branch_width.button_pressed=true
		j.branch_length.value=60
		j.branch_merge.button_pressed=true
		I.click(c,c.camera()*shapes[k][0])
		assert(j.branch_from.get("id")==doc.shapes[k].svg_id,j.status.text)
		I.click(c,c.camera()*shapes[0][1])
		assert(not j.branch_done.disabled and a.branch_preview.size()==k,j.status.text)
		assert(a.branch_rules.size()==k-1)
		j.branch_done.pressed.emit()
		assert(a.branch_rules.size()==k and not a.branch_preview)
	await frames(tree,5)
	assert(a.branch_warning=="",a.branch_warning)
	var group=Art.Branch.plan(a,doc.shapes)
	assert(group.size()==3 and not group[2].is_empty())
	var pose=Art.Branch.pose(a,doc.shapes[0])
	var trunk=doc.shapes[0].matrix*Art.Branch.anchor_at(pose,1)
	for k in [1,2]:
		var s=doc.shapes[k]
		assert((s.matrix*a.contour(s)[0]).distance_to(trunk)<TOLERANCE)
		assert(s.curve.get_point_position(0)==axes[k])
		assert(is_equal_approx(a.styled_shape(s).line_style.start.tip*s.width,29.0))
	var frame=capture(tree,"fork")
	if frame:
		var screen=c.get_global_transform_with_canvas()*h.canvas_for(a)
		var center=frame.get_pixelv(Vector2i(screen*trunk))
		var sample=frame.get_pixelv(Vector2i(screen*trunk.lerp(shapes[0][0],0.65)))
		assert(center.r<0.7 and absf(center.r-sample.r)<0.02 and absf(center.g-sample.g)<0.02,"Double alpha or hole in fork")
	# Same cross-section in a mirrored/nonuniform scene, in both width modes.
	var original_xf=a.transform
	a.transform=Transform2D(Vector2(-1.5,0.0),Vector2(0,0.7),Vector2(120,0))
	var preserve=a.preserve_stroke_width
	for state in [false,true]:
		a.preserve_stroke_width=state
		var scaled=a.styled_shape(doc.shapes[1])
		var actual=scaled.line_style.start.tip*scaled.width*Art.Branch.width_scale(a,scaled,0)
		var target=29.0*Art.Branch.width_scale(a,doc.shapes[0],1)
		assert(absf(actual-target)<TOLERANCE,str([actual,target]))
	a.preserve_stroke_width=preserve
	a.transform=original_xf
	assert(H.native(w) and a.branch_rules.size()==1)
	assert(H.native(w,true) and a.branch_rules.size()==2)
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK)
	var file="res://tests/proof/C03Fork.tscn"
	assert(ResourceSaver.save(scene,file)==OK)
	var clone=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(clone)
	var copy=clone.get_node(root.get_path_to(a))
	assert(copy.branch_rules==a.branch_rules)
	assert(Art.Branch.plan(copy,copy.document.shapes).size()==3)
	fork_availability(j, copy)
	clone.free()
	print("PASS C03 T/Y fork through canvas, two retained axes, width matching, merged translucent silhouette, Undo/Redo, reopen")
	# Keep legacy proof unchanged. Exercise new fractional contact independently.
	assert(H.native(w) and a.branch_rules.size()==1)
	await frames(tree,3)
	assert(j.begin_branch_from(doc.shapes[2],doc.shapes[2].point_ids[0]))
	var original_pos=j.branch_source_position()
	c.zoom_at(c.camera()*Vector2(45,50),1.25)
	await frames(tree,3)
	var current=j.branch_source_position()
	var expected=h.canvas_for(a)*doc.shapes[2].matrix*doc.shapes[2].curve.get_point_position(0)
	assert(current.distance_to(expected)<TOLERANCE and original_pos.distance_to(current)>1)
	j.branch_ratio.button_pressed=true
	j.branch_strength.value=75
	var target=Art.Branch.anchor_at(Art.Branch.pose(a,doc.shapes[0]),1.5)
	var target_screen=h.canvas_for(a)*doc.shapes[0].matrix*target
	I.click(c,target_screen)
	assert(a.branch_rules.size()==2 and not j.branch_pick.button_pressed,j.status.text)
	var rule=a.branch_rules[-1]
	assert(rule.get("anchor_fraction",0)>0.1 and rule.get("anchor_fraction",0)<0.9 and rule.proportional and is_equal_approx(rule.width_strength,0.75))
	assert(doc.shapes[0].curve.point_count==3 and doc.shapes[2].curve.point_count==2)
	var mark=Art.Branch.anchor_mark(doc.shapes[0],rule)
	assert((doc.shapes[2].matrix*a.contour(doc.shapes[2])[0]).distance_to(doc.shapes[0].matrix*Art.Branch.anchor_at(Art.Branch.pose(a,doc.shapes[0]),mark))<TOLERANCE)
	assert(H.native(w) and a.branch_rules.size()==1)
	assert(H.native(w,true) and a.branch_rules.size()==2)
	var anchor_before=Art.Branch.anchor_at(Art.Branch.pose(a,doc.shapes[0]),mark)
	var top=preload("res://addons/atelier/editor/topology.gd").new()
	assert(top.split(h,a,doc.shapes[0],1,0.25)=="")
	var stem=a.document.shapes[0]
	assert(stem.curve.point_count==4)
	var new_rule=a.branch_rules[-1]
	var new_mark=Art.Branch.anchor_mark(stem,new_rule)
	var anchor_after=Art.Branch.anchor_at(Art.Branch.pose(a,stem),new_mark)
	assert(anchor_before.distance_to(anchor_after)<1.0,str([anchor_before,anchor_after,new_mark]))
	assert(H.native(w) and a.document.shapes[0].curve.point_count==3 and a.branch_rules[-1]==rule)
	print("PASS C03 direct fractional fork, marker after zoom, no extra node, native Undo/Redo and material remap on split")

# Existing endpoint is held while the acute angle crosses the miter limit in
# both directions. Use the actual Nodes gesture; test the evaluated stroke,
# not the tool's selection overlay or just creation of the third point.
static func actual_stroke(a,s):
	var path=a.contour(s)
	var result=a.stroke_representation(s,path,null)
	if result.kind=="mesh":return result.ink
	assert(result.kind=="line")
	return Art.ScreenRenderer.strip_mesh(Art.ScreenRenderer.affine_stroke_sides(path,s.width))

static func held_corner(h,w,c,fig):
	var tree=h.get_tree()
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var a=h.chosen
	var middle=Vector2(350,220)
	var finish=middle+Vector2(115,0)
	var first=middle-Vector2.RIGHT.rotated(deg_to_rad(-120.0))*10
	c.fit_rect(Rect2(250,110,300,215))
	for q in [first,middle,finish]:I.click(c,h.canvas_for(a)*q)
	w.pen_finish.pressed.emit()
	var doc=a.document.duplicate()
	doc.shapes=doc.shapes.duplicate()
	var styled=doc.shapes[0].duplicate()
	styled.width=4.0
	styled.line_style={}
	doc.shapes[0]=styled
	h.change(a,"document",a.document,doc,"QA plain stroke width")
	w.modes.nodes.pressed.emit()
	await frames(tree,3)
	var ids=a.document.shapes[0].point_ids
	for zoom in [1.0,2.0,3.98,6.96]:
		c.zoom_at(h.nodes.matrix()*middle,zoom/c.zoom)
		var xf=h.nodes.matrix()
		var start=xf*a.document.shapes[0].curve.get_point_position(0)
		I.mouse(c,start,1,true)
		assert(h.nodes.drag!=null)
		var prev=-1.0
		var forward={}
		var last_mesh={}
		var at=start
		var angles=[138,139,140,141,142,143,144,145,144,143,142,141,140,139,138]
		for angle in angles:
			at=xf*(middle-Vector2.RIGHT.rotated(deg_to_rad(-angle))*10)
			I.motion(c,at,1)
			await frames(tree,1)
			assert(h.nodes.drag!=null and a.document.shapes[0].point_ids==ids)
			last_mesh=actual_stroke(a,a.document.shapes[0])
			var area=0.0
			for i in range(0,last_mesh.indices.size(),3):
				var u=last_mesh.points[last_mesh.indices[i]]
				var v=last_mesh.points[last_mesh.indices[i+1]]
				var z=last_mesh.points[last_mesh.indices[i+2]]
				assert(u.is_finite() and v.is_finite() and z.is_finite())
				area+=absf((v-u).cross(z-u))*0.5
			assert(area>300)
			if prev>=0:assert(absf(area-prev)<8.0,str([zoom,angle,area,prev]))
			if forward.has(angle):assert(absf(forward[angle]-area)<0.01)
			forward[angle]=area
			prev=area
		capture(tree,"held-acute-%d"%roundi(zoom*100))
		I.mouse(c,at,1,false)
		var final_shape=a.document.shapes[0]
		var final_mesh=actual_stroke(a,final_shape)
		assert(final_shape.point_ids==ids and final_mesh.points==last_mesh.points and final_mesh.indices==last_mesh.indices)
		assert(H.native(w))
		assert(a.document.shapes[0].curve.get_point_position(0).distance_to(first)<TOLERANCE)
	print("PASS C03 held ordinary 3-node acute line 100/200/398/696%, reversible continuous miter threshold, same released geometry")

static func source_drag(h,w,c,a,s,ids):
	var tree=h.get_tree()
	w.choose("pick")
	h.focus(a)
	w.choose("frame")
	await frames(tree,4)
	var x0=a.global_position
	var saved=a.patch_rule.duplicate(true)
	var start=c.camera()*Vector2(280,236)
	var delta=Vector2(15*c.zoom,0)
	var end_pt=a.overlay_paths[1][1][-1]
	var fixed_pt=a.overlay_paths[1][1][0]
	I.mouse(c,start,1,true)
	I.motion(c,start+delta,1)
	await frames(tree,4)
	assert(a.global_position!=x0 and a.patch_rule==saved and s.point_ids==ids,str([a.global_position,x0]))
	assert(a.overlay_paths[1][1][-1].distance_to(end_pt)>1.0)
	assert(a.overlay_paths[1][1][0].distance_to(fixed_pt)<TOLERANCE)
	capture(tree,"moving-source")
	I.mouse(c,start+delta,1,false)
	assert(H.native(w) and a.global_position.is_equal_approx(x0))
	# Compare the masked stroke against the uncut repeating pattern in
	# coordinates along the original line. A new pattern per run would drift.
	var pen=s.duplicate()
	pen.line_style={"dash":24.0,"gap":11.0,"phase":3.0}
	var marks=[]
	var path=a.contour(s,marks)
	var cut=a.cut_patches(s,path,marks,Patch.prepare(a,s))
	var tested=0
	for k in cut.runs.size():
		var run=cut.runs[k]
		var mesh=a.stroke_representation(pen,run,cut.run_marks[k],cut.styles[k])
		if mesh.kind!="mesh":continue
		var distance=run[0].distance_to(run[-1])
		for i in range(3,int(distance)-3,4):
			var sample=run[0]+Vector2(i+0.125,0.01)
			var phase=fposmod(cut.styles[k].offset+i+0.125+3.0,35)
			if phase<0.5 or phase>34.5 or absf(phase-24)<0.5:continue
			var inside=false
			var vertices=mesh.ink.points
			var indices=mesh.ink.indices
			for j in range(0,indices.size(),3):
				if Geometry2D.point_is_inside_triangle(sample,vertices[indices[j]],vertices[indices[j+1]],vertices[indices[j+2]]):inside=true;break
			assert(inside==(phase<24),str([i,k,phase,sample,inside]))
			tested+=1
	assert(tested>50)
	# Exercise multiple Clip fills, including an unsupported interior hole.
	var base=PackedVector2Array([Vector2(0,0),Vector2(200,0),Vector2(200,60),Vector2(0,60)])
	var clips=[]
	for rect in [Rect2(40,-5,20,80),Rect2(120,-5,20,80),Rect2(150,10,5,5)]:
		var r=rect
		var poly=PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])
		clips.append({"rule":{"band":true},"poly":poly})
	var result=a.clip_patches(base,clips)
	assert(result.pieces.size()==3 and result.clipped and result.error!="")
	for piece in result.pieces:
		assert(not Geometry2D.is_point_in_polygon(Vector2(50,20),piece))
		assert(not Geometry2D.is_point_in_polygon(Vector2(130,20),piece))

# Convert two external masks in the scratch instance into contours of the
# same Ink. No link may solve through the output of another mask.
static func same_ink(a):
	var entries=a.patch_entries()
	var doc=a.document.duplicate()
	doc.shapes=doc.shapes.duplicate()
	var s=doc.shapes[0]
	var marks=[]
	var path=a.contour(s,marks)
	var expected=a.cut_patches(s,path,marks,Patch.prepare(a,s))
	for k in [1,2]:
		var entry=entries[k]
		var item=entry.mask.document.shapes[0].duplicate()
		item.svg_id="mask-"+str(k)
		item.matrix=a.global_transform.affine_inverse()*entry.mask.global_transform*item.matrix
		entry.mask=a
		entry.rule=entry.rule.duplicate(true)
		entry.rule.mask=item.svg_id
		doc.shapes.append(item)
	a.document=doc
	var next=Patch.properties(entries)
	for key in next:a.set(key,next[key])
	var result=a.cut_patches(s,path,marks,Patch.prepare(a,s))
	assert(result.runs.size()==4 and result.runs==expected.runs)
	# Both masks now share their boundary. The earlier order owns that
	# transition, including after reordering the menu's most recent entry.
	doc.shapes[2].curve=doc.shapes[1].curve
	doc.shapes[2].matrix=doc.shapes[1].matrix
	var overlap=a.cut_patches(s,path,marks,Patch.prepare(a,s))
	assert(overlap.runs.size()==3)
	assert(overlap.styles[1].end==a.active_patches(s)[0].rule.end)
