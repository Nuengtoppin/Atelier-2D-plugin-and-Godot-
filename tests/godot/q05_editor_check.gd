@tool
extends RefCounted

const I=preload("edit09_check.gd")
const WindowInput=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const Links=preload("edit13_links_check.gd")
const UI=preload("effect_context_check.gd")
const H=preload("native_history_check_helper.gd")
const FX=preload("res://addons/atelier/runtime/effects.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const P=preload("q05_probe.gd")

static func frames(tree,count=4):
	for i in count:await tree.process_frame

static func screen(c):
	return c.get_global_transform_with_canvas()*c.camera()

static func pointer(c,p,down):
	WindowInput.mouse(c.get_tree(),c.get_global_transform_with_canvas()*p,down)

static func motion(c,p,held=false):
	var e=InputEventMouseMotion.new()
	e.position=c.get_global_transform_with_canvas()*p
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	c.get_tree().root.push_input(e,true)

static func shot(tree,name):
	if DisplayServer.get_name()=="headless":return null
	var image=tree.root.get_texture().get_image()
	assert(image and not image.is_empty())
	assert(image.save_png("res://tests/proof/q05-"+name+".png")==OK)
	return image

static func make(h,fig,title,points,ink,width,fill=""):
	var w=h.edit_screen
	var c=w.canvas
	w.choose("pick")
	h.focus(fig)
	w.draw_buttons.line.pressed.emit()
	var a=h.chosen
	a.name=title
	var xf=h.canvas_for(a)
	for p in points:I.click(c,xf*p)
	if fill!="":I.click(c,xf*points[0])
	else:w.pen_finish.pressed.emit()
	var doc=a.document.duplicate()
	assert(doc.shapes.size()==1,title)
	var s=doc.shapes[0].duplicate()
	assert(s.closed==(fill!="") and s.curve.point_count>=points.size(),title)
	s.stroke=Color(ink)
	s.fill=Color(fill) if fill!="" else Color.TRANSPARENT
	s.width=width
	s.contour_name=title
	s.line_style={"join":"round"}
	if not s.closed:s.line_style.end={"cap":"taper","length":85.0,"curve":"smooth"}
	doc.shapes=[s]
	h.change(a,"document",a.document,doc,"Q05 · "+title)
	return a

static func focus(h,a,tool):
	var w=h.edit_screen
	w.choose("pick")
	h.focus(a)
	w.modes[tool].pressed.emit()
	assert(w.mode==tool,str([w.mode,tool]))

static func bind(h,a,stem,mode,dest):
	focus(h,a,"nodes")
	var n=h.nodes
	Links.point_menu(h,0,mode)
	assert(not n.links.pending.is_empty(),n.info.text)
	var p=h.canvas_for(stem)*dest
	assert(n.links.target_at(p).get("node")==stem,str([a.name,n.info.text,n.links.target_at(p)]))
	Links.drag(h.edit_screen.canvas,n.matrix()*a.document.shapes[0].curve.get_point_position(0),p)
	assert(a.slide_guide==stem,str([a.name,n.info.text]))

# Each requested path is second on its layer. Effects must keep the same
# ordered pair as the canvas, including after the deferred dock refresh.
static func effects_pair(h,a,b):
	var tree=h.get_tree()
	var w=h.edit_screen
	var ctx=h.effect_context
	var f=h.influences
	var j=h.joins
	var sa=a.document.shapes[0]
	var sb=b.document.shapes[0]
	for node in [a,b]:
		var original=node.document.shapes[0]
		var other=original.duplicate(true)
		other.svg_id="other-path"
		other.contour_name="Other"
		other.matrix.origin+=Vector2(45,0)
		other.point_ids.clear()
		other.ensure_ids()
		var hidden=other.duplicate(true)
		hidden.svg_id="hidden-path"
		hidden.ink_visible=false
		var doc=node.document.duplicate()
		doc.shapes=[other,original,hidden]
		h.change(node,"document",node.document,doc,"Q05 · sibling paths")
	assert(h.picking.select_path_targets([{"art":a,"id":sa.svg_id},{"art":b,"id":sb.svg_id}]))
	ctx.show()
	await frames(tree,8)
	assert(ctx.art==a and ctx.shape==sa)
	if not ctx.assignment_toggle.button_pressed:await Buttons.click_button(tree,ctx.assignment_toggle)
	await Buttons.click_button(tree,ctx.actions.slide)
	assert(f.editing() and f.art==a and f.shape==sa and f.guide.item_count==1 and f.guide.selected==0)
	assert(f.guide.get_item_metadata(0)==[b,sb] and not a.effects.has("slide"))
	await Buttons.click_button(tree,f.assign_button,w.toolbar_view.scroll)
	assert(a.slide_guide==b and a.effects.slide.source==sa.svg_id and a.effects.slide.guide==sb.svg_id)
	assert(f.guide.disabled and f.guide.get_item_metadata(f.guide.selected)==[b,sb])
	await Buttons.click_button(tree,w.done_button,w.exit_scroll)
	assert(h.picking.select_path_targets([{"art":a,"id":sa.svg_id},{"art":b,"id":"other-path"}]))
	ctx.show()
	await frames(tree,6)
	assert(ctx.actions.slide.disabled and w.commands.slide.disabled)
	assert(H.native(w) and not a.effects.has("slide"))
	assert(h.picking.select_path_targets([{"art":a,"id":sa.svg_id},{"art":b,"id":sb.svg_id}]))
	ctx.show()
	await frames(tree,6)
	await Buttons.click_button(tree,ctx.actions.joins)
	assert(j.valid() and j.pair(0)==[a,sa] and j.pair(1)==[b,sb])
	assert(j.guides.item_count==1 and h.picking.selected_paths().size()==2)
	await Buttons.click_button(tree,w.cancel_button,w.exit_scroll)
	h.focus(a)
	w.choose("slide")
	assert(f.guide.item_count>=2)
	for i in f.guide.item_count:assert(f.guide.get_item_metadata(i)[1].ink_visible)
	w.choose("pick")
	h.focus(a.figure)
	assert(H.native(w) and H.native(w))
	await frames(tree,8)
	assert(a.document.shapes==[sa] and b.document.shapes==[sb])
	print("PASS Q05 Effects preserves both explicit paths, hides inaccessible guides and undoes only the assignment")

static func needle_roundtrip(h,a,stem,mode,dest,expected):
	var w=h.edit_screen
	var c=w.canvas
	var j=h.joins
	w.choose("pick")
	var sa=a.document.shapes[0]
	var sb=stem.document.shapes[0]
	assert(h.picking.select_path_targets([{"art":a,"id":sa.svg_id},{"art":stem,"id":sb.svg_id}]))
	assert(h.chosen==null and not w.modes.joins.disabled)
	w.choose("joins")
	assert(w.mode=="joins" and j.art==a and j.writable(),str([w.mode,j.art,a]))
	var tree=h.get_tree()
	await frames(tree,3)
	assert(j.mode_button.is_visible_in_tree() and j.can_link(expected))
	assert(not j.has_stitch_sides(a) and j.edge_pick.disabled and not j.has_fork_pair(a))
	if not sb.closed:assert(not j.can_link(FX.ZONE))
	var manager=h.get_undo_redo()
	var history=manager.get_history_undo_redo(manager.get_object_history_id(a))
	var version=history.get_version()
	var before=a.effects.duplicate(true)
	var unaffected={}
	for x in a.figure.find_children("*","Node2D",true,false):
		if x!=a and x is Art:unaffected[x]=x.effects.duplicate(true)
	var source=h.canvas_for(a)*sa.matrix*sa.curve.get_point_position(0)
	var target=h.canvas_for(stem)*dest
	for attempt in 2:
		await Buttons.click_button(tree,j.mode_button,w.toolbar_view.scroll)
		await Buttons.select_item(tree,j.modifiers,mode)
		assert(j.link_picking())
		motion(c,source)
		pointer(c,source,true)
		pointer(c,source,false)
		assert(j.links.pending.art==a and j.links.pending.shape==sa,j.status.text)
		assert(j.links.candidates.all(func(v):return v.node==stem and v.shape==sb))
		if attempt==0 and expected==FX.POINT and not sb.closed:
			c.grab_focus()
			preload("window_gesture_check.gd").key(KEY_Z,true)
			await frames(tree,8)
			assert(not w.transient_history() and not j.status.text.contains("2/2"))
			assert(history.get_version()==version and a.effects==before)
			continue
		motion(c,target)
		pointer(c,target,true)
		pointer(c,target,false)
		assert(j.has_ready_link() and j.link_target.node==stem,j.status.text)
		assert(j.sources.text=="A1 · "+j.path_name(a,sa) and j.guides.text.ends_with(j.path_name(stem,sb)))
		if expected==FX.POINT:assert(j.guides.text.begins_with("B%d · "%[sb.point_ids.find(j.link_target.id)+1]))
		assert(a.effects==before and a.slide_guide==null and history.get_version()==version)
		if attempt==0:
			j.cancel_preview()
			assert(not j.has_preview() and history.get_version()==version and a.effects==before)
			assert(not j.sources.disabled and not j.guides.disabled)
		else:
			var chosen_fraction=j.link_target.get("travel",0.0)
			var prior_offset=c.offset
			c.offset+=Vector2(35,25)
			h.redraw_atelier()
			await frames(tree,3)
			assert(j.has_ready_link() and j.link_target.node==stem)
			await Buttons.click_button(tree,w.done_button)
			assert(w.mode=="pick" and a.slide_guide==stem and a.effects.slide.mode==expected,j.status.text)
			if expected==1:assert(is_equal_approx(a.slide_position,chosen_fraction*100.0))
			if expected==FX.POINT:
				var incoming=j.Giz.assignments(stem,sb)
				assert(incoming.any(func(r):return r[1] and r[1][0]==stem and r[2] and r[2][0]==a and not r[4]))
			c.offset=prior_offset
			h.redraw_atelier()
			assert(unaffected.keys().all(func(x):return x.effects==unaffected[x]))
			assert(history.get_version()!=version)
			assert(H.native(w) and a.effects==before and a.slide_guide==null)
			assert(H.native(w,true) and a.slide_guide==stem and a.effects.slide.mode==expected)
			assert(H.native(w) and a.effects==before and a.slide_guide==null)
	print("PASS Q05 needle ordered A/B, mode ",expected,", draft, Cancel, pan, Done, Undo/Redo and eligible target only")

# A keyed Travel channel belongs to the source drawing, not the guide.
# Exercise disabled controls and stale callbacks while the seam is live.
static func keyed_unbind(h,a,stem):
	var manager=h.get_undo_redo()
	var history=manager.get_history_undo_redo(manager.get_object_history_id(a))
	var version=history.get_version()
	var before=a.parameters
	var data=before.duplicate(true)
	data[Art.Param.MANUAL]={"title":"Travel","tracks":{},"channels":{"slide":{"base":a.slide_position,"samples":{100:70.0}}}}
	a.parameters=data.duplicate(true)
	var seam=a.effects.duplicate(true)
	Links.point_menu(h,0,34)
	var menu=h.nodes.node_menu
	assert(menu.is_item_disabled(menu.get_item_index(34)) and a.slide_guide==stem)
	Links.point_menu(h,0,33)
	var f=h.influences
	assert(f.has_slide() and f.detach_button.disabled)
	var target={"art":a,"shape":a.document.shapes[0]}
	var scissors=preload("res://addons/atelier/editor/scissors.gd")
	var reason=f.travel_lock_reason(a)
	assert(reason!="" and scissors._reason(h,target).contains(reason))
	f.detach_button.pressed.emit()
	f.mode.select(0)
	f.apply_button.pressed.emit()
	assert(f.mode.selected==1 and a.effects==seam and a.slide_guide==stem)
	assert(a.parameters==data and history.get_version()==version)
	a.parameters=before
	f.refresh()
	assert(not f.detach_button.disabled)
	var seam_only=scissors._reason(h,target)
	assert(seam_only!="" and not seam_only.contains(reason))
	focus(h,a,"nodes")
	print("PASS Q05 keyed Travel prevents node or toolbar unbind and incompatible mode changes")

static func edge(h,a,stem,ordered=false):
	if ordered:
		h.edit_screen.choose("pick")
		assert(h.picking.select_path_targets([{"art":a,"id":a.document.shapes[0].svg_id},{"art":stem,"id":stem.document.shapes[0].svg_id}]))
		assert(h.chosen==null and not h.edit_screen.modes.joins.disabled)
		h.edit_screen.choose("joins")
		assert(h.joins.sources.item_count==1 and h.joins.guides.item_count==1 and h.joins.pair(0)[0]==a and h.joins.pair(1)[0]==stem)
	else:focus(h,a,"joins")
	var j=h.joins
	var c=h.edit_screen.canvas
	assert(j.art==a and not j.edge_pick.disabled and j.edge_pick.is_visible_in_tree())
	var tree=h.get_tree()
	await frames(tree)
	await Buttons.click_button(tree,j.edge_pick)
	for p in [Vector2(409,303),Vector2(460,302)]:
		var at=c.camera()*p
		motion(c,at)
		assert(not j.hover.is_empty())
		pointer(c,at,true)
		pointer(c,at,false)
		# A second EditorSelection notification can arrive in either phase.
		h.sync()
		await frames(tree)
		if p.x==409:assert(j.stage==1 and j.edge_pick.button_pressed)
		else:assert(j.nums.map(func(field):return int(field.value))==[3,4,7,8])
	assert(j.preview_ready() and j.pair(1)[0]==stem and j.flip.button_pressed,j.status.text)

static func guide(h,a,stem,mode):
	focus(h,a,"fx")
	h.workspace.desk.change_part(1)
	var f=h.influences
	Links.pick_pair(f.guide,stem)
	UI.choose(f.mode,mode)
	f.index=0
	f.lo.value=0.0
	f.hi.value=100.0
	var tree = h.get_tree()
	var bar = h.edit_screen.toolbar_view
	await frames(tree, 8)
	assert(bar.scroll.is_ancestor_of(f.assign_button) and not f.apply_button.is_visible_in_tree())
	await Buttons.click_button(tree, f.assign_button, bar.scroll)
	assert(not f.assign_button.is_visible_in_tree() and f.apply_button.is_visible_in_tree())
	var assigned = a.effects.duplicate(true)
	assert(H.native(h.edit_screen))
	await frames(tree, 8)
	assert(a.slide_guide == null and f.assign_button.is_visible_in_tree() and not f.apply_button.is_visible_in_tree())
	assert(H.native(h.edit_screen, true))
	await frames(tree, 8)
	assert(assigned == a.effects and f.apply_button.is_visible_in_tree() and not f.assign_button.is_visible_in_tree())
	await Buttons.click_button(tree, bar.more)
	assert(f.lo.is_visible_in_tree() and f.strength.is_visible_in_tree() and f.priority.is_visible_in_tree())
	f.lo.value = 3
	await Buttons.menu_key(tree, KEY_ESCAPE)
	await frames(tree, 5)
	await Buttons.click_button(tree, f.apply_button, bar.scroll)
	assert(a.effects.slide.lo == 3 and H.native(h.edit_screen))
	await frames(tree, 8)
	assert(a.effects == assigned and f.lo.value == 0)
	assert(a.slide_guide==stem and a.effects.slide.mode==mode,f.hint.text)

static func reopen(h,root):
	var tree=h.get_tree()
	var w=h.edit_screen
	var c=w.canvas
	var fig=root.get_node("Figure")
	var stem=fig.get_node("Trunk")
	w.choose("pick")
	h.focus(fig)
	c.zoom=1.0
	c.offset=Vector2(56,58)
	w.update_view_label()
	await frames(tree,10)
	assert(P.verify_links(fig))
	var image=shot(tree,"12-reopen")
	for name in P.ROLES:
		assert(P.check(fig.get_node(name),stem,image,screen(c),"reopen"))
	print("PASS Q05 fresh editor resolves seven contacts and original directed span by ID")
	var travel=fig.get_node("Travel")
	var saved=travel.slide_position
	assert(P.path(travel)[0].distance_to(Vector2(620,248))<P.EPS)
	focus(h,travel,"nodes")
	Links.point_menu(h,0,36)
	await frames(tree)
	var f=h.influences
	pointer(c,f.anchor_pixels()[0],true)
	var end=h.canvas_for(stem)*Vector2(620,170)
	motion(c,end,true)
	await frames(tree)
	assert(f.dragging and f.scrub and P.path(travel)[0].distance_to(Vector2(620,170))<P.EPS)
	assert(P.check(travel,stem,shot(tree,"13-reopen-held"),screen(c),"reopen held"))
	var escape=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.pressed=true
	tree.root.push_input(escape,true)
	escape.pressed=false
	tree.root.push_input(escape,true)
	pointer(c,end,false)
	await frames(tree)
	assert(not f.dragging and not f.scrub and is_equal_approx(travel.slide_position,saved))
	assert(P.path(travel)[0].distance_to(Vector2(620,248))<P.EPS)
	print("PASS Q05 reopened Travel follows pointer on held frame and Esc restores saved contact")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,45)
	var root=EditorInterface.get_edited_scene_root()
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,14)
	if root.scene_file_path==P.FILE:
		await reopen(h,root)
		tree.quit(0)
		return
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	await frames(tree)
	c.zoom=1.0
	c.offset=Vector2(56,58)
	w.update_view_label()
	var stem=make(h,fig,"Trunk",[Vector2(460,128),Vector2(500,70),Vector2(580,70),Vector2(620,128),Vector2(620,425),Vector2(460,425),Vector2(460,352),Vector2(460,265),Vector2(460,195)],"283d58",10,"d1e5eb")
	var fixed=make(h,fig,"Fixed",[Vector2(424,180),Vector2(303,123),Vector2(198,88),Vector2(92,109)],"a82f42",15)
	var ribbon=make(h,fig,"Ribbon",[Vector2(144,188),Vector2(276,199),Vector2(409,273),Vector2(409,347),Vector2(268,276),Vector2(169,292),Vector2(93,226)],"00675b",9,"9edfc1")
	var travel=make(h,fig,"Travel",[Vector2(676,174),Vector2(742,122),Vector2(844,118),Vector2(934,175)],"c12b82",14)
	var zone=make(h,fig,"Zone",[Vector2(550,373),Vector2(702,398),Vector2(793,382),Vector2(923,320)],"c7560c",13)
	var nearest=make(h,fig,"Nearest",[Vector2(417,402),Vector2(304,361),Vector2(208,396),Vector2(117,374)],"6863ac",12)
	var triangle=make(h,fig,"Triangle",[Vector2(629,301),Vector2(771,288),Vector2(862,251),Vector2(936,290)],"087ab0",13)
	var bud=make(h,fig,"Bud",[Vector2(510,20),Vector2(535,10),Vector2(560,20),Vector2(535,45)],"267944",9,"c8dd71")
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	await effects_pair(h,ribbon,stem)
	shot(tree,"01-before")
	await needle_roundtrip(h,fixed,travel,h.joins.NODE_POINT,Vector2(676,174),FX.POINT)
	await needle_roundtrip(h,fixed,stem,h.joins.NODE_POINT,Vector2(460,195),FX.POINT)
	bind(h,fixed,stem,30,Vector2(460,195))
	assert(fixed.effects.slide.mode==FX.POINT)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(P.check(fixed,stem,shot(tree,"02-point"),screen(c),"fixed"))
	print("PASS Q05 point-to-point assignment from node menu, real authored endpoint")
	var j=h.joins
	await edge(h,ribbon,stem,true)
	await frames(tree)
	assert(j.preview_ready() and ribbon.seam_warning=="" and ribbon.seam_rules.is_empty())
	shot(tree,"03-preview")
	# Hide diagnostic handles, leaving the unsaved seam preview in place.
	h.effect_context.effects.overlay.button_pressed=false
	await frames(tree)
	assert(j.preview_ready() and ribbon.seam_rules.is_empty())
	assert(P.check(ribbon,stem,shot(tree,"03-preview-ink"),screen(c),"preview"))
	h.effect_context.effects.overlay.button_pressed=true
	await Buttons.click_button(tree,j.flip)
	assert(not j.flip.button_pressed and ribbon.seam_warning!="")
	await Buttons.click_button(tree,w.done_button)
	assert(w.mode=="joins" and j.preview and ribbon.seam_rules.is_empty(),j.status.text)
	await frames(tree)
	shot(tree,"04-crossed")
	await Buttons.click_button(tree,w.cancel_button)
	assert(w.mode=="pick" and not j.preview and ribbon.seam_warning=="" and ribbon.seam_rules.is_empty() and not stem.has_meta(j.Art.JOIN_ID))
	# A later contour used to overwrite the warning for the first one.
	var single=ribbon.document
	var compound=single.duplicate()
	var detail=fixed.document.shapes[0].duplicate()
	detail.svg_id="Q05-extra"
	compound.shapes=[single.shapes[0],detail]
	h.change(ribbon,"document",single,compound,"QA · compound ribbon")
	await edge(h,ribbon,stem)
	await Buttons.click_button(tree,j.flip)
	var problem=j.preview_error(j.draft())
	assert(problem!="" and j.status.text==problem,j.status.text)
	await Buttons.click_button(tree,w.done_button)
	assert(w.mode=="joins" and not ribbon.seam_rules and j.status.text==problem)
	await Buttons.click_button(tree,w.cancel_button)
	assert(not j.preview and not stem.has_meta(j.Art.JOIN_ID))
	assert(H.native(w) and ribbon.document.shapes.size()==1)
	await edge(h,ribbon,stem)
	await Buttons.click_button(tree,j.flip)
	await Buttons.click_button(tree,j.flip)
	await Buttons.click_button(tree,w.done_button)
	assert(w.mode=="pick" and ribbon.seam_rules.size()==1 and ribbon.seam_rules[0].reverse,j.status.text)
	assert(H.native(w) and not ribbon.seam_rules and not stem.has_meta(j.Art.JOIN_ID))
	assert(H.native(w,true) and ribbon.seam_guides[0]==stem)
	h.focus(fig)
	await frames(tree)
	assert(P.check(ribbon,stem,shot(tree,"05-segment"),screen(c),"segment"))
	print("PASS Q05 ordered A/B and ordinary canvas edges, Reverse, invalid direction refused, Cancel, Done, Undo and Redo")
	await needle_roundtrip(h,travel,stem,h.joins.NODE_PATH,Vector2(620,167),1)
	bind(h,travel,stem,31,Vector2(620,167))
	keyed_unbind(h,travel,stem)
	Links.point_menu(h,0,36)
	await frames(tree)
	var f=h.influences
	assert(f.editing() and f.art==travel and f.travel.editable)
	var start=f.anchor_pixels()[0]
	var desk=h.workspace.desk
	var live_label=desk.widgets[0] if desk.dock.is_visible_in_tree() else null
	var viewport=c.get_global_rect()
	var before=travel.slide_position
	pointer(c,start,true)
	assert(f.dragging and f.scrub)
	var dest=start
	var previous_y=167
	for y in [160,211,242]:
		# Send intermediate pointer samples on separate frames, not a series
		# of jumps. Never release the button between measurement points.
		for step in range(1,11):
			var next_y=lerpf(previous_y,y,step/10.0)
			dest=h.canvas_for(stem)*Vector2(620,next_y)
			motion(c,dest,true)
			await frames(tree,2)
			assert(f.dragging and P.path(travel)[0].distance_to(Vector2(620,next_y))<P.EPS)
		previous_y=y
		await frames(tree,2)
		var proof=f.travel_probe
		assert(f.dragging and proof.held and proof.gap<P.EPS and absf(proof.value-travel.slide_position)<P.EPS,str(proof))
		assert(P.path(travel)[0].distance_to(Vector2(620,y))<P.EPS)
		assert(f.hint.text.contains("%.1f%%"%travel.slide_position) and f.trace.text.contains(str(Vector2(620,y))),str([f.hint.text,f.trace.text]))
		assert(c.get_global_rect()==viewport)
		if live_label:
			assert(desk.widgets[0]==live_label and live_label.text.contains(str(Vector2(-56,y-174))),live_label.text)
		assert(P.check(travel,stem,shot(tree,"06-held-%d"%y),screen(c),"held %.4f%%"%travel.slide_position))
	pointer(c,h.canvas_for(stem)*Vector2(620,248),false)
	await frames(tree)
	assert(not f.dragging and not f.scrub)
	assert(P.path(travel)[0].distance_to(Vector2(620,248))<P.EPS)
	var after_drag=travel.slide_position
	assert(H.native(w) and is_equal_approx(travel.slide_position,before))
	assert(H.native(w,true) and is_equal_approx(travel.slide_position,after_drag))
	await Buttons.click_button(tree,w.done_button)
	assert(w.mode=="pick")
	print("PASS Q05 30 held pointer samples, three Travel frames with percentage, contact and final stroke")
	await needle_roundtrip(h,zone,stem,h.joins.ZONE,Vector2(564,365),FX.ZONE)
	bind(h,zone,stem,32,Vector2(564,365))
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(P.check(zone,stem,shot(tree,"07-zone-free"),screen(c),"zone free"))
	assert(not FX.solve(zone,zone.document.shapes[0]).contact)
	focus(h,zone,"nodes")
	var pos=h.nodes.matrix()*zone.document.shapes[0].curve.get_point_position(0)
	var outside=c.camera()*Vector2(687,366)
	await frames(tree)
	pointer(c,pos,true)
	motion(c,outside,true)
	await frames(tree)
	assert(P.path(zone)[0].distance_to(Vector2(620,366))<P.EPS,str(P.path(zone)[0]))
	shot(tree,"08-zone-held")
	pointer(c,outside,false)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	assert(FX.solve(zone,zone.document.shapes[0]).contact)
	assert(P.check(zone,stem,shot(tree,"09-zone-contact"),screen(c),"zone contact"))
	print("PASS Q05 zone interior stays free, outside projects onto boundary during drag and after release")
	await guide(h,nearest,stem,0)
	await guide(h,bud,stem,2)
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	var image=shot(tree,"10-nearest-convex")
	for a in [nearest,bud]:assert(P.check(a,stem,image,screen(c),"additional"))
	focus(h,stem,"weights")
	var wt=h.weights
	wt.density.value=10
	wt.build(false)
	assert(stem.field and not stem.field.rings.is_empty(),wt.hint.text)
	bind(h,triangle,stem,35,Vector2(554,298))
	await frames(tree)
	print("PASS Q05 nearest segment, whole convex body and barycentric attachment on the trunk")
	w.choose("pick")
	h.focus(fig)
	await frames(tree)
	image=shot(tree,"11-willow")
	for title in P.ROLES:
		var a=fig.get_node(title)
		assert(P.check(a,stem,image,screen(c),"saved"))
	assert(P.verify_links(fig))
	EditorInterface.save_scene_as(P.FILE,false)
	assert(FileAccess.file_exists(P.FILE))
	var packed=ResourceLoader.load(P.FILE,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	var reopened=packed.instantiate()
	tree.root.add_child(reopened)
	var after=reopened.get_node(root.get_path_to(fig))
	for title in P.ROLES:
		var a=fig.get_node(title)
		var b=after.get_node(title)
		var s=a.document.shapes[0]
		var t=b.document.shapes[0]
		assert(s.point_ids==t.point_ids and s.line_style==t.line_style)
		var old=a.contour(s)
		var loaded=b.contour(t)
		assert(old.size()==loaded.size())
		for i in old.size():assert(old[i].distance_to(loaded[i])<P.EPS)
	reopened.free()
	print("PASS Q05 seven assignments in a single scene, native save and fresh PackedScene parity")
	tree.quit(0)
