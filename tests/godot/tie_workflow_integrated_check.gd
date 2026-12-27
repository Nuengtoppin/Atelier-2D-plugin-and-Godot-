@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")

const Art=preload("res://addons/atelier/runtime/art.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Patch=preload("res://addons/atelier/runtime/autopatch.gd")
const Check=preload("workshop_check.gd")

# Only tool actions; a direct property assignment is used solely for QA control
# configuration (SpinBox values, selection, etc), never to build a final scene.
static func button(parent,text):
	for n in parent.find_children("*","Button",true,false):
		if n.text==text:return n
	return null

static func press(parent,text):
	var b=button(parent,text)
	assert(b!=null and not b.disabled, "Button missing or disabled: "+text)
	b.pressed.emit()

static func select_item(picker,index):
	assert(index>=0 and index<picker.item_count)
	picker.select(index)
	picker.item_selected.emit(index)

static func pair_index(picker,art):
	for i in picker.item_count:
		var pair=picker.get_item_metadata(i)
		if pair is Array and pair[0]==art:return i
	return -1

static func drag(host,a,b,btn=MOUSE_BUTTON_LEFT):
	assert(Check.mouse(host,a,btn,true))
	var e=InputEventMouseMotion.new()
	e.position=b
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if btn==MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	assert(host._forward_canvas_gui_input(e))
	assert(Check.mouse(host,b,btn,false))

static func key(host,code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	return host._forward_canvas_gui_input(e)

static func xy(a,p):
	return a.get_viewport_transform()*a.global_transform*a.document.shapes[0].matrix*p

static func anchor(a,i):
	return xy(a,a.anchors(a.document.shapes[0])[i])

static func bone_point(host,b,t=.5):
	return host.rig.canvas()*(host.rig.root.global_transform.affine_inverse()*b.global_transform*Vector2(b.get_length()*t,0))

static func points(a):
	var s=a.document.shapes[0]
	return a.get_viewport_transform()*a.global_transform*s.matrix*a.contour(s)

static func bone_pose(host,b,deg):
	host.workspace.run("pose")
	var r=host.rig
	select_item(r.bone_choice,r.numeric_bones.find(b))
	r.angle.value=deg
	r.numeric_apply.pressed.emit()

static func stage_save(root,path):
	var book=PackedScene.new()
	assert(book.pack(root)==OK)
	assert(ResourceSaver.save(book,path)==OK)

static func context_tool(host,action,art,other=null):
	if other:host.picking.select_nodes([art,other])
	else:host.focus(art)
	var c=host.effect_context
	c.show()
	var which=-1
	for i in c.art_pick.item_count:
		if c.art_pick.get_item_metadata(i)==art:which=i
	select_item(c.art_pick,which)
	assert(c.art==art and c.shape==art.document.shapes[0])
	assert(c.actions.has(action) and not c.actions[action].disabled,"Context action unavailable: "+action)
	c.actions[action].pressed.emit()
	return c

static func shared_draw(host,a,d):
	var g=host.group_keys
	var s=a.document.shapes[0]
	var t=g.xf(a,s)
	var anchors=t*g.pre_anchors(a,s)
	for i in anchors.size():
		var h=g.hit(anchors[i])
		if not h.is_empty() and h.art==a and h.point==i:
			drag(host,anchors[i],anchors[i]+t.basis_xform(d))
			return
	assert(false,"No unambiguous node on "+str(a.name))

static func stage_channel(g,a,kind,value):
	var target=-1
	for i in g.channel_target.item_count:
		if g.channel_target.get_item_metadata(i)==a:target=i
	select_item(g.channel_target,target)
	var channel=-1
	for i in g.channel_kind.item_count:
		if g.channel_kind.get_item_metadata(i)==kind:channel=i
	select_item(g.channel_kind,channel)
	assert(g.channel_value.editable)
	g.channel_value.value=value
	g.channel_apply.pressed.emit()
	assert(g.channel_drafts[a][kind]==value)


static func check(host):
	var tree=host.get_tree()
	OS.low_processor_usage_mode=false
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
	assert(root.scene_file_path=="res://Workshop.tscn")
	assert(root.get_child_count()==0,"start blank")
	var lib=w.library
	lib.dock.make_visible()
	select_item(lib.source,0)
	lib.search.text="tie.svg"
	lib.search.text_changed.emit("tie.svg")
	var entry=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://samples/tie.svg":entry=i
	assert(entry>=0)
	lib.list.select(entry)
	assert(not lib.insert.disabled)
	lib.insert.pressed.emit()
	for i in 4:await tree.process_frame
	var fig=root.get_node("Figure")
	var unit=fig.get_node("tie")
	var tie=unit.get_node("Tie")
	var blade=tie.get_node("Blade")
	var silk=blade.get_node("Silk")
	var light=blade.get_node("Light")
	var stripe=blade.get_node("Stripe")
	var knot=tie.get_node("Knot")
	var cap=knot.get_node("Cap")
	var edge=knot.get_node("Edge")
	assert(w.layers.order.size()==5 and silk.document.shapes[0].svg_id=="Silk")
	assert(silk.document.shapes[0].closed and silk.document.shapes[0].stroke.a>0 and silk.document.shapes[0].fill.a>0)
	var h=host.get_undo_redo()
	var history=h.get_history_undo_redo(h.get_object_history_id(root))
	print("PASS T01 import one actual SVG from library's Add to Scene: 5 named layers in original hierarchy")

	var cap_point=xy(cap,Vector2(208,70))
	Check.click(host,cap_point)
	assert(host.chosen==cap or host.chosen==edge)
	# Shift adds another visible drawing; RMB does not collapse selection.
	Check.click(host,xy(stripe,Vector2(210,228)),true)
	assert(host.picking.roots.size()==2 and host.picking.roots.has(stripe))
	assert(Check.mouse(host,xy(stripe,Vector2(210,228)),MOUSE_BUTTON_RIGHT,true))
	var choice=l.commands.find("warp")
	assert(choice>=0 and not l.context.is_item_disabled(l.context.get_item_index(choice+1000)))
	l.context.hide()
	assert(host.picking.roots.size()==2)
	print("PASS T01b direct child click after SVG import, Shift adds second Art and canvas RMB preserves multi-selection")
	host.focus(blade)
	l.refresh()
	var old_order=l.order.duplicate()
	assert(l.stack_plan(blade,-1).has("changes"))
	l.earlier.pressed.emit()
	l.refresh()
	assert(l.order!=old_order and cap.get_parent()==knot and silk.get_parent()==blade)
	history.undo()
	l.refresh()
	assert(l.order==old_order)
	host.focus(blade)
	l.list.button_clicked.emit(l.items[blade],1,0,MOUSE_BUTTON_LEFT)
	assert(not silk.is_visible_in_tree() and cap.is_visible_in_tree())
	history.undo()
	assert(silk.is_visible_in_tree())
	l.refresh()
	l.list.button_clicked.emit(l.items[blade],1,1,MOUSE_BUTTON_LEFT)
	assert(l.protected(silk))
	host.focus(silk)
	w.run("nodes")
	assert(not host.nodes.toggle.button_pressed)
	history.undo()
	assert(not l.protected(silk))
	print("PASS T02 select visible geometry, reorder group, eye & inherited lock, Undo no reparent")

	host.focus(silk)
	w.run("nodes")
	var s=silk.document.shapes[0]
	var before=s.curve.get_point_position(2)
	drag(host,anchor(silk,2),anchor(silk,2)+Vector2(8,-5))
	assert(silk.document.shapes[0].curve.get_point_position(2)!=before)
	assert(silk.document.shapes[0].point_ids==s.point_ids)
	history.undo()
	assert(silk.document.shapes[0].curve.get_point_position(2)==before)
	w.run("pick")
	host.focus(silk)
	var fill=silk.document.shapes[0].fill
	l.refresh()
	l.fill_button.pressed.emit()
	assert(silk.document.shapes[0].fill.a==0 and silk.document.shapes[0].stroke.a>0)
	history.undo()
	assert(silk.document.shapes[0].fill==fill)
	print("PASS T03 contour editing updates same filled path; fill/hide restores exact original, stable point IDs")

	# Standard point commands, with a neutral tie and exact Undo.
	host.focus(silk)
	w.run("nodes")
	var src_node= silk.document.shapes[0]
	var before_node=src_node.curve.get_point_position(2)
	var node_p=host.nodes.matrix()*before_node
	assert(Check.mouse(host,node_p,MOUSE_BUTTON_RIGHT,true))
	host.nodes.node_menu.id_pressed.emit(4)
	host.nodes.node_menu.hide()
	var smoothed_node=silk.document.shapes[0]
	var hi=smoothed_node.curve.get_point_in(2)
	var ho=smoothed_node.curve.get_point_out(2)
	assert(hi.length()>0.0 and ho.length()>0.0 and hi.normalized().dot(ho.normalized())< -0.999)
	assert(smoothed_node.curve.get_point_position(2)==before_node and smoothed_node.point_ids==src_node.point_ids)
	assert(Check.mouse(host,node_p,MOUSE_BUTTON_RIGHT,true))
	host.nodes.node_menu.id_pressed.emit(5)
	host.nodes.node_menu.hide()
	assert(silk.document.shapes[0].curve.get_point_in(2).is_zero_approx() and silk.document.shapes[0].curve.get_point_out(2).is_zero_approx())
	history.undo()
	assert(silk.document.shapes[0].curve.get_point_in(2)==hi and silk.document.shapes[0].curve.get_point_out(2)==ho)
	history.undo()
	assert(silk.document.shapes[0].curve.get_point_in(2)==src_node.curve.get_point_in(2))
	print("PASS T03b actual RMB smooth and pointed node, opposing handles, fixed anchor IDs and positions, two undo operations")

	# Existing imported tie; one separate, same-Figure folder for a new thread.
	host.focus(tie)
	w.run("folder")
	var thread_folder=host.chosen
	assert(thread_folder.get_parent()==tie)
	l.run("line")
	var thread=host.chosen
	assert(thread is Art and thread.get_parent()==thread_folder)
	# Points expressed in original tie coordinate system. Actual pen events.
	var original_xf=silk.get_viewport_transform()*silk.global_transform
	for p in [Vector2(205,32),Vector2(211,132),Vector2(220,265),Vector2(205,398)]:
		Check.click(host,original_xf*p)
	assert(key(host,KEY_ENTER))
	var ts=thread.document.shapes[0]
	assert(not ts.closed and ts.fill.a==0 and ts.curve.point_count==4 and thread.figure==silk.figure)
	print("PASS T04 open line in separate drawing folder, same Figure, actual pen input")
	preload("res://tests/godot/combined_checks.gd").links_and_contact(host,root,tie,silk,thread,history)
	preload("res://tests/godot/combined_checks.gd").shared_cage(host,root,tie,blade,knot,thread,history)

	host.focus(fig)
	w.run("chain")
	var r=host.rig
	drag(host,r.canvas()*Vector2(210,38),r.canvas()*Vector2(210,110))
	Check.click(host,r.canvas()*Vector2(211,365))
	assert(key(host,KEY_ENTER))
	assert(r.bones().size()==2)
	var b=r.bones()[0]
	var leaf=r.bones()[1]
	host.focus(blade)
	w.run("bind")
	select_item(r.layer,r.targets.find(blade))
	Check.click(host,bone_point(host,leaf))
	assert(blade.driver==leaf)
	var pre=silk.global_transform
	bone_pose(host,leaf,18)
	assert(not silk.global_transform.is_equal_approx(pre))
	bone_pose(host,leaf,0)
	assert(silk.global_transform.is_equal_approx(pre))
	w.run("bind")
	select_item(r.layer,r.targets.find(blade))
	r.unlink.pressed.emit()
	assert(blade.driver==null)
	print("PASS T05 draw two bones, bind Blade, pose numeric angle and detach, no redraw needed")

	host.focus(thread)
	w.run("keys")
	var k=host.keys
	select_item(k.source,k.source.item_count-1)
	k.title.text="Длина нити"
	press(k.panel,LocaleText.t("Назначить"))
	assert(k.bound() and k.bone==null)
	k.number.value=70
	assert(k.current()==70)
	var base_thread=thread.document.shapes[0]
	var base_point=base_thread.curve.get_point_position(2)
	drag(host,anchor(thread,2),anchor(thread,2)+Vector2(-13,10))
	assert(k.keys().has(70) and thread.document.shapes[0].curve.get_point_position(2)==base_point)
	k.slider.value=0
	assert(thread.anchors(base_thread)[2].is_equal_approx(base_point))
	k.slider.value=35
	assert(not thread.anchors(base_thread)[2].is_equal_approx(base_point))
	k.slider.value=70
	assert(k.current()==70)
	k.slider.value=0
	k.edit.button_pressed=false
	w.run("pick")
	assert(not w.key_held())
	print("PASS T06 real manual parameter assignment and anchor gesture at 70%; slider interpolates and base stays clean")

	host.focus(blade)
	l.run("group_keys")
	var g=host.group_keys
	assert(g.members.size()==3, g.notice)
	select_item(g.source,1)
	g.title.text="Сгиб полотна"
	g.begin_button.pressed.emit()
	assert(g.active, g.notice)
	g.pose.value=45
	var before_silk=silk.document.shapes[0].curve.get_point_position(1)
	var before_stripe=stripe.document.shapes[0].curve.get_point_position(1)
	# At nonzero pose, these are visible anchor coordinates calculated by current renderer.
	drag(host,anchor(silk,1),anchor(silk,1)+Vector2(6,5))
	drag(host,anchor(stripe,1),anchor(stripe,1)+Vector2(3,-7))
	assert(g.drafts.size()==2)
	g.commit_button.pressed.emit()
	assert(g.drafts.is_empty() and silk.parameters[g.token].tracks["Silk"].has(45) and stripe.parameters[g.token].tracks["Stripe"].has(45))
	var shared=g.token
	assert(silk.document.shapes[0].curve.get_point_position(1)==before_silk and stripe.document.shapes[0].curve.get_point_position(1)==before_stripe)
	history.undo()
	assert(not silk.parameters[shared].tracks.has("Silk") and not stripe.parameters[shared].tracks.has("Stripe"))
	history.redo()
	assert(silk.parameters[shared].tracks["Silk"].has(45) and stripe.parameters[shared].tracks["Stripe"].has(45))
	g.pose.value=0
	g.finish_button.pressed.emit()
	w.run("pick")
	print("PASS T07 one bone-angle group key across two contours of actual imported Blade; commit and Undo/Redo atomic")
	stage_save(root,"res://tests/proof/Tie01_Keys.tscn")

	# Now mesh weights on the same Blade, rigid bind was explicitly detached.
	host.focus(blade)
	w.run("weights")
	var m=host.weights
	m.density.value=15
	press(m.panel,LocaleText.t("Автовеса"))
	assert(blade.field and blade.field.maps.size()==2)
	assert(blade.field.rest.size()>3 and blade.field.triangles.size()>0)
	assert(m.paint.button_pressed and m.channel.item_count==2)
	select_item(m.channel,0)
	m.radius.value=30
	m.power.value=75
	var prior_mesh=blade.skin_data.duplicate(true)
	var mesh_at=m.xf()*blade.field.posed[int(blade.field.posed.size()/2)]
	drag(host,mesh_at,mesh_at+Vector2(0,12))
	assert(blade.skin_data!=prior_mesh)
	var after_mesh=blade.skin_data.duplicate(true)
	history.undo()
	assert(blade.skin_data==prior_mesh)
	history.redo()
	assert(blade.skin_data==after_mesh)
	var bend=points(silk)
	bone_pose(host,leaf,10)
	print("POSE angle ",Param.angle(leaf)," mode ",r.mode.selected," numeric disabled=",r.numeric_apply.disabled," changed=",points(silk)!=bend," key=",silk.parameters[shared].tracks["Silk"].has(45)," hint=",l.status.text)
	for i in 3:await tree.process_frame
	assert(points(silk)!=bend and silk.parameters[shared].tracks["Silk"].has(45))
	bone_pose(host,leaf,0)
	w.run("pick")
	print("PASS T08 auto-weight mesh then real paint gesture, Undo/Redo and bone movement with existing key retained")

	# Bone contour temperature in the same skinned drawing (not mesh paint).
	host.focus(silk)
	bone_pose(host,leaf,10)
	for i in 5:await tree.process_frame
	assert(host.chosen==silk,"Pose must preserve selected Art into next tool")
	context_tool(host,"linebone",silk)
	var fb=host.influences
	var hb=fb.heat
	print("BONE HEAT chosen=",host.chosen," art=",fb.art," channel=",hb.channel," ready=",fb.ready()," hint=",fb.hint.text)
	assert(fb.ready() and hb.channel=="bones" and hb.button.button_pressed)
	var before_bone_map=hb.profile(fb)
	var bb=hb.bone_id
	assert(before_bone_map.channels.has(bb))
	var before_value=before_bone_map.channels[bb][before_bone_map.starts[2]]
	var before_bone_anchor=silk.anchors(fb.shape)[2]
	hb.radius.value=35
	hb.power.value=100
	select_item(hb.mode,0 if before_value<0.5 else 1)
	var bone_geom=hb.geometry(fb,before_bone_map)
	var cursor_at=bone_geom.samples[before_bone_map.starts[2]]
	drag(host,cursor_at,cursor_at)
	var mapped=Heat.get_map(silk,fb.shape,"bones")
	assert(not mapped.is_empty())
	var after_weight=mapped.channels[bb][mapped.starts[2]]
	assert(absf(after_weight-before_value)>0.3)
	var sum=0.0
	for id in mapped.channels:sum+=mapped.channels[id][mapped.starts[2]]
	assert(is_equal_approx(sum,1.0))
	assert(silk.anchors(fb.shape)[2].distance_to(before_bone_anchor)>0.001)
	var bone_map_saved=silk.effects.duplicate(true)
	history.undo()
	assert(Heat.get_map(silk,fb.shape,"bones").is_empty())
	history.redo()
	assert(silk.effects==bone_map_saved)
	bone_pose(host,leaf,0)
	w.run("pick")
	print("PASS T08b separate line bone temperature changes actual skinned anchor at bent pose, normalized weights and Undo/Redo")

	# The pre-Warp adjustment order is explicit and tested against source.
	context_tool(host,"slide",thread,silk)
	var f=host.influences
	assert(f.ready() and f.art==thread)
	var target_index=pair_index(f.guide,silk)
	assert(f.guide.selected==target_index)
	select_item(f.mode,1)
	# Choose first point by actual click before applying dynamic attachment.
	Check.click(host,anchor(thread,0))
	assert(f.index==0)
	press(f.panel,LocaleText.t("Назначить шов"))
	assert(thread.slide_guide==silk and thread.effects.slide.index==0)
	assert(thread.effects.slide.mode==1 and f.has_slide())
	f.travel.drag_started.emit()
	f.travel.value=25
	f.travel.value=55
	f.travel.drag_ended.emit(true)
	assert(is_equal_approx(thread.slide_position,55.0))
	var sliding=thread.slide_position
	history.undo()
	assert(thread.slide_position!=sliding)
	history.redo()
	assert(thread.slide_position==sliding)
	print("PASS T09 independent sliding seam attaches Thread to Silk via selected point and target contour, then slider and Undo")

	# User-requested line temperature brush and independent channels.
	context_tool(host,"seam",thread)
	f=host.influences
	var heat=f.heat
	assert(f.ready() and heat.button.button_pressed and heat.channel=="seam")
	heat.radius.value=35
	heat.power.value=80
	select_item(heat.mode,1)
	var before_fx=thread.effects.duplicate(true)
	var prior_map=heat.profile(f)
	var geom=heat.geometry(f,prior_map)
	assert(geom.pts.size()>4)
	var sample=geom.samples[prior_map.starts[1]]
	var before_weight=Heat.weight(prior_map,1.0,0)
	var before_adjacent=thread.anchors(f.shape)[1]
	var fixed_anchor=thread.anchors(f.shape)[0]
	drag(host,sample,sample)
	var seam_heat=Heat.get_map(thread,f.shape,"seam")
	assert(not seam_heat.is_empty() and thread.effects!=before_fx)
	assert(Heat.weight(seam_heat,1.0,0)<before_weight)
	assert(thread.anchors(f.shape)[1].distance_to(before_adjacent)>0.001)
	assert(thread.anchors(f.shape)[0].is_equal_approx(fixed_anchor))
	history.undo()
	assert(thread.effects==before_fx)
	history.redo()
	assert(not Heat.get_map(thread,f.shape,"seam").is_empty())
	var saved_seam=Heat.get_map(thread,f.shape,"seam").duplicate(true)
	l.run("physics")
	f=host.influences
	assert(heat.channel=="physics" and heat.button.button_pressed)
	select_item(heat.mode,0)
	geom=heat.geometry(f,heat.profile(f))
	sample=geom.pts[int(geom.pts.size()/2)]
	drag(host,sample,sample)
	assert(not Heat.get_map(thread,f.shape,"physics").is_empty())
	assert(Heat.get_map(thread,f.shape,"seam")==saved_seam)
	w.run("pick")
	print("PASS T10 line temperature actually painted: cooling reduced seam displacement at neighboring node without moving attached anchor; independent physics map and Undo/Redo")

	# Optional existing soft contour, no new physics engine, no baked fake.
	l.run("physics")
	f=host.influences
	var original_settings=thread.soft_settings.duplicate(true)
	f.soft.active.button_pressed=true
	assert(f.soft.active.button_pressed and f.soft.grab.button_pressed and thread.dynamic(f.shape))
	var authored_soft=thread.soft_settings.duplicate(true)
	var body=thread.body_for(f.shape)
	assert(body!=null)
	var rest_body=thread.contour(f.shape)
	var free_tip=anchor(thread,thread.document.shapes[0].curve.point_count-1)
	assert(Check.mouse(host,free_tip,MOUSE_BUTTON_LEFT,true))
	assert(f.soft.held_art==thread and body.held>=0)
	var pull_event=InputEventMouseMotion.new()
	pull_event.position=free_tip+Vector2(26,12)
	pull_event.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(pull_event))
	await tree.create_timer(0.20).timeout
	assert(thread.contour(f.shape)!=rest_body)
	assert(Check.mouse(host,pull_event.position,MOUSE_BUTTON_LEFT,false))
	assert(body.held<0 and f.soft.held_art==null)
	history.undo()
	assert(thread.soft_settings==original_settings and not thread.dynamic(f.shape))
	w.run("pick")
	print("PASS T10b existing rubber-like soft contour tool: real grab deforms free Thread tip, release and Undo remove optional transient simulation")

	# Four-point contour join to independent guide, no dependency cycle.
	context_tool(host,"joins",stripe,thread)
	var joins=host.joins
	assert(joins.valid() and joins.art==stripe)
	assert(joins.guides.selected==pair_index(joins.guides,thread))
	var src_pts=joins.points(0)
	var guide_pts=joins.points(1)
	joins.pick.button_pressed=true
	for p in [src_pts[1],src_pts[2],guide_pts[1],guide_pts[2]]:
		assert(Check.mouse(host,p,MOUSE_BUTTON_LEFT,true))
		Check.mouse(host,p,MOUSE_BUTTON_LEFT,false)
	assert(not joins.pick.button_pressed)
	# The original Thread span doubles back through the Stripe polygon.
	# Keep these exact four clicks as a rejection case, then pick the
	# longer span which actually solves instead of saving the fallback.
	var before_stitch=history.get_version()
	press(joins,LocaleText.t("Сохранить стык"))
	assert(joins.preview_ready() and stripe.seam_rules.is_empty())
	assert(joins.status.text==LocaleText.pair("Края не совмещаются. Проверьте направление и выбранные участки.","The edges do not match. Check Reverse and the selected spans."))
	assert(history.get_version()==before_stitch)
	joins.cancel_button.pressed.emit()
	assert(not joins.preview and stripe.seam_warning=="")
	select_item(joins.guides,pair_index(joins.guides,thread))
	joins.pick.button_pressed=true
	for stitch_pt in [src_pts[1],src_pts[2],guide_pts[1],guide_pts[3]]:
		assert(Check.mouse(host,stitch_pt,MOUSE_BUTTON_LEFT,true))
		Check.mouse(host,stitch_pt,MOUSE_BUTTON_LEFT,false)
	assert(joins.preview_ready() and joins.nums.map(func(field):return int(field.value))==[2,3,2,4])
	press(joins,LocaleText.t("Сохранить стык"))
	assert(stripe.seam_rules.size()==1)
	assert(stripe.seam_guides[0]==thread)
	assert(stripe.contour(stripe.document.shapes[0]).size()>0 and stripe.seam_warning=="",stripe.seam_warning)
	w.run("pick")
	print("PASS T11 four-point stitching selected by canvas clicks; new range seam points to the separate Thread")

	# Draw cage only after key workflows; same existing tie, not another demo.
	host.focus(tie)
	l.run("warp")
	var wt=host.warp_tool
	assert(wt.active and wt.valid(),"Warp creation failed: "+wt.hint.text)
	assert(wt.members.size()==6 and silk.warp==thread.warp)
	var cage=wt.warp.grid.duplicate(true)
	var wp=wt.points()
	var i_mid=int(wp.size()/2)
	drag(host,wp[i_mid],wp[i_mid]+Vector2(8,3))
	assert(wt.warp.grid!=cage)
	var bent_cage=wt.warp.grid.duplicate(true)
	history.undo()
	assert(wt.warp.grid==cage)
	history.redo()
	assert(wt.warp.grid==bent_cage)
	w.run("pick")
	print("PASS T12 same tie and Thread share Warp, direct central handle drag, Undo/Redo and preserved scene hierarchy")

	# Independent Warp line map locally resists existing common cage.
	context_tool(host,"linewarp",thread)
	f=host.influences
	heat=f.heat
	assert(f.ready() and heat.button.button_pressed and heat.channel=="warp")
	var old_seam=Heat.get_map(thread,f.shape,"seam").duplicate(true)
	var old_physics=Heat.get_map(thread,f.shape,"physics").duplicate(true)
	var old_warp_curve=thread.contour(f.shape)
	heat.radius.value=50
	heat.power.value=100
	select_item(heat.mode,1)
	var warp_profile=heat.profile(f)
	var warp_geom=heat.geometry(f,warp_profile)
	var warp_at=warp_geom.samples[warp_profile.starts[2]]
	drag(host,warp_at,warp_at)
	assert(Heat.weight(Heat.get_map(thread,f.shape,"warp"),2.0)<0.2)
	assert(thread.contour(f.shape)!=old_warp_curve)
	assert(Heat.get_map(thread,f.shape,"seam")==old_seam and Heat.get_map(thread,f.shape,"physics")==old_physics)
	var cooled_warp=thread.effects.duplicate(true)
	history.undo()
	assert(Heat.get_map(thread,f.shape,"warp").is_empty())
	history.redo()
	assert(thread.effects==cooled_warp)
	w.run("pick")
	print("PASS T12b actual local Warp temperature resists a common cage on Thread; seam and physics map unchanged; Undo/Redo")

	# Stronger valid cage gesture for actual geometric kink diagnosis. No direct state writes.
	host.focus(tie)
	l.run("warp")
	var before_strong=wt.warp.grid.duplicate(true)
	wt.smooth.button_pressed=false
	wp=wt.points()
	drag(host,wp[i_mid],wp[i_mid]+Vector2(24,18))
	assert(wt.warp.grid!=before_strong and wt.warp.Cage.failure(wt.warp.grid)<0)
	print("CURVE DIAG actual Warp strong delta ",wt.warp.grid.delta[i_mid]," smooth ",wt.warp.grid.smooth)
	w.run("pick")
	# Opt-in correction on the same tie's Light, with actual canvas RMB.
	host.focus(light)
	w.run("nodes")
	var curve_shape=light.document.shapes[0]
	var curve=curve_shape.curve
	var curve_ids=curve_shape.point_ids.duplicate()
	var untouched_silk=silk.contour(silk.document.shapes[0])
	var key_state=light.parameters.duplicate(true)
	var best_seg=0
	var best_len=0.0
	var probe_marks=[]
	var probe_curve=light.contour(curve_shape,probe_marks)
	for curve_index in range(curve.point_count-1):
		var length=light.CurveCorrection.roughness(probe_curve,probe_marks,curve_index).x
		if length>best_len:
			best_len=length
			best_seg=curve_index
	var ca=curve.get_point_position(best_seg)
	var cb=curve.get_point_position(best_seg+1)
	var q=ca.bezier_interpolate(ca+curve.get_point_out(best_seg),cb+curve.get_point_in(best_seg+1),cb,0.5)
	var prior_marks=[]
	var prior_curve=light.contour(curve_shape,prior_marks)
	assert(Check.mouse(host,host.nodes.matrix()*q,MOUSE_BUTTON_RIGHT,true))
	assert(host.nodes.node_menu.get_item_index(7)>=0)
	host.nodes.node_menu.id_pressed.emit(7)
	host.nodes.node_menu.hide()
	var corrected_shape=light.document.shapes[0]
	assert(corrected_shape.point_ids==curve_ids and light.parameters==key_state)
	assert(corrected_shape.curve_smoothing.has(curve_ids[best_seg]))
	var after_marks=[]
	var after_curve=light.contour(corrected_shape,after_marks)
	var rough_before=light.CurveCorrection.roughness(prior_curve,prior_marks,best_seg)
	var rough_after=light.CurveCorrection.roughness(after_curve,after_marks,best_seg)
	print("CURVE DIAG segment ",best_seg," peak degrees ",rad_to_deg(rough_before.x)," -> ",rad_to_deg(rough_after.x)," energy ",rough_before.y," -> ",rough_after.y)
	assert(after_marks==prior_marks and after_curve!=prior_curve and rough_after.x<rough_before.x*0.9)
	var amount=0.0
	for i in after_curve.size():
		if absf(after_marks[i]-roundf(after_marks[i]))<0.00001 or floori(after_marks[i])!=best_seg:assert(after_curve[i]==prior_curve[i])
		amount=maxf(amount,after_curve[i].distance_to(prior_curve[i]))
	assert(amount>0.00001 and silk.contour(silk.document.shapes[0])==untouched_silk)
	assert(after_curve[0]==after_curve[-1])
	assert(light.contour(corrected_shape)==after_curve)
	history.undo()
	assert(light.document.shapes[0].curve_smoothing.is_empty())
	history.redo()
	assert(light.contour(light.document.shapes[0])==after_curve)
	w.run("pick")
	print("PASS T12c opt-in segment smoothing by RMB: fixed all material anchors, untouched adjacent contours/keys, changed only selected segment by ",amount," px; Undo/Redo and shared geometry")
	# Preserve a visual checkpoint of exactly the strong pose authored above.
	var strong_book=PackedScene.new()
	assert(strong_book.pack(EditorInterface.get_edited_scene_root())==OK)
	var strong_path="res://tests/proof/TieCurveStrong_%d.tscn" % Time.get_ticks_msec()
	assert(ResourceSaver.save(strong_book,strong_path)==OK)
	print("CURVE DIAG authored strong pose checkpoint ",strong_path)
	# Return to mild cage via the artist's Undo workflow; set correction again.
	history.undo()
	history.undo()
	history.undo()
	assert(wt.warp.grid==before_strong)
	host.focus(light)
	w.run("nodes")
	assert(Check.mouse(host,host.nodes.matrix()*q,MOUSE_BUTTON_RIGHT,true))
	host.nodes.node_menu.id_pressed.emit(7)
	host.nodes.node_menu.hide()
	w.run("pick")

	# AutoPatch works on actual drawn Thread and Silk foreground fill mask.
	context_tool(host,"patch",thread,silk)
	var ap=host.patch_tool
	assert(ap.ink==thread and ap.valid())
	assert(ap.mask.selected==pair_index(ap.mask,silk))
	assert(ap.target==silk)
	ap.brush.button_pressed=true
	ap.size.value=25
	var path=ap.xf()*thread.contour(thread.document.shapes[0])
	# Find a visible point in mask, use that real input location.
	var source_shape=thread.document.shapes[0]
	var mask=ap.xf()*Patch.mask_path(thread,source_shape,silk,silk.document.shapes[0].svg_id)
	var point=Vector2.INF
	for p in path:
		if Geometry2D.is_point_in_polygon(p,mask):
			point=p
			break
	assert(point.is_finite(),"Thread did not overlap actual Silk mask")
	drag(host,point,point)
	assert(thread.patch_mask==silk and not thread.patch_rule.spans.is_empty())
	var marks=[]
	var local_path=thread.contour(source_shape,marks)
	var cut=Patch.cut(local_path,marks,thread.patch_rule.spans,Patch.mask_path(thread,source_shape,silk,silk.document.shapes[0].svg_id))
	assert(cut.removed>0)
	var saved_patch=thread.patch_rule.duplicate(true)
	history.undo()
	assert(thread.patch_rule.is_empty())
	history.redo()
	assert(thread.patch_rule==saved_patch)
	w.run("pick")
	print("PASS T13 AutoPatch brush locally hides overlap against fill (removed > 0) and Undo/Redo")

	# Author an actual tapered end on the same independent Thread after mask.
	host.focus(thread)
	w.run("nodes")
	var ink_shape=thread.document.shapes[0]
	var final_id=ink_shape.point_ids[-1]
	var scene_points=ink_shape.curve.get_point_count()
	var source_tip=host.nodes.matrix()*ink_shape.curve.get_point_position(scene_points-1)
	assert(Check.mouse(host,source_tip,MOUSE_BUTTON_RIGHT,true))
	assert(host.nodes.node_menu.get_item_index(9)>=0)
	host.nodes.node_menu.id_pressed.emit(9)
	host.nodes.node_menu.hide()
	ink_shape=thread.document.shapes[0]
	assert(ink_shape.width_profile.get(final_id,-1)==0 and ink_shape.curve.point_count==scene_points)
	var ink_marks=[]
	var ink_path=thread.contour(ink_shape,ink_marks)
	var cut_ink=thread.Patch.cut(ink_path,ink_marks,thread.patch_rule.spans,thread.mask_for(ink_shape))
	assert(cut_ink.removed>0)
	assert(thread.VariableStroke.width(ink_shape,ink_marks[-1])==0)
	assert(thread.VariableStroke.width(ink_shape,ink_marks[0])==ink_shape.width)
	var rendered=0
	for ri in cut_ink.runs.size():
		var ink_poly=thread.VariableStroke.mesh(ink_shape,cut_ink.runs[ri],cut_ink.run_marks[ri])
		if not ink_poly.is_empty() and ink_poly.indices.size()>2:rendered+=1
	assert(rendered>0)
	history.undo()
	assert(thread.document.shapes[0].width_profile.is_empty())
	history.redo()
	assert(thread.document.shapes[0].width_profile.get(final_id)==0)
	w.run("pick")
	print("PASS T13c actual tapered Thread tip through RMB point setting, profile persists and mask cut keeps corresponding widths, Undo/Redo")

	# Supplemental merged exact renderer hit test of actual tapered Thread.
	preload("res://tests/godot/curve_hit_checks.gd").check_taper(host,thread)
	# Draw a second path in the same Art (not a new layer), then taper it.
	host.focus(thread)
	w.run("pen")
	press(host.pen.panel,LocaleText.t("Новый"))
	host.pen.fill_switch.button_pressed=false
	host.pen.stroke_switch.button_pressed=true
	host.pen.width.value=14
	var art_xf=thread.get_viewport_transform()*thread.global_transform
	Check.click(host,art_xf*Vector2(285,330))
	Check.click(host,art_xf*Vector2(325,365))
	assert(key(host,KEY_ENTER))
	assert(thread.document.shapes.size()==2)
	var added_shape=thread.document.shapes[1]
	assert(added_shape.curve.point_count==2 and not added_shape.closed and added_shape.width>=10)
	w.run("pick")
	var second=thread.contour(added_shape)
	var hit_pt=art_xf*added_shape.matrix*second[int(second.size()/2)]
	assert(host.picking.detail(hit_pt,3)[0]==thread and host.picking.detail(hit_pt,3)[1]==1)
	w.run("nodes")
	Check.click(host,hit_pt)
	print("MULTI shape picker size ",host.nodes.picker.item_count," active ",host.nodes.active," chosen ",host.chosen)
	assert(host.nodes.active==1)
	var second_tip=host.nodes.matrix()*added_shape.curve.get_point_position(1)
	assert(Check.mouse(host,second_tip,MOUSE_BUTTON_RIGHT,true))
	host.nodes.node_menu.id_pressed.emit(9)
	host.nodes.node_menu.hide()
	added_shape=thread.document.shapes[1]
	assert(added_shape.width_profile.get(added_shape.point_ids[1],-1)==0)
	assert(thread.document.shapes[0].width_profile.get(final_id,-1)==0)
	var two_paths=preload("res://tests/godot/curve_hit_checks.gd").actual_geometry(host,thread)
	assert(two_paths.any(func(x):return x[3]==0) and two_paths.any(func(x):return x[3]==1))
	var second_mesh=two_paths.filter(func(x):return x[3]==1)
	assert(second_mesh.size()==1 and second_mesh[0].size()>4)
	print("PASS T13e actual second path in same Art (shape index 1), separate taper and two shape-indexed real meshes")
	# Undo only supplemental path/width changes before normal fixture completion.
	w.run("pick")
	history.undo()
	for _undo in 4:
		if thread.document.shapes.size()>1:history.undo()
	assert(thread.document.shapes.size()==1)
	assert(thread.document.shapes[0].width_profile.get(final_id,-1)==0)

	# Split tapered segment through actual RMB, preserve material width by interpolating
	# the two existing endpoint widths; Undo restores original source and IDs.
	host.focus(thread)
	w.run("nodes")
	var pre_split=thread.document.shapes[0]
	var last_seg=pre_split.curve.point_count-2
	var p0=pre_split.curve.get_point_position(last_seg)
	var p3=pre_split.curve.get_point_position(last_seg+1)
	var split_point=p0.bezier_interpolate(p0+pre_split.curve.get_point_out(last_seg),p3+pre_split.curve.get_point_in(last_seg+1),p3,0.5)
	var prior_width=pre_split.width_profile.duplicate(true)
	assert(Check.mouse(host,art_xf*pre_split.matrix*split_point,MOUSE_BUTTON_RIGHT,true))
	assert(host.nodes.node_menu.get_item_index(3)>=0)
	host.nodes.node_menu.id_pressed.emit(3)
	host.nodes.node_menu.hide()
	var split_shape=thread.document.shapes[0]
	assert(split_shape.curve.point_count==pre_split.curve.point_count+1)
	assert(split_shape.point_ids.slice(0,last_seg+1)==pre_split.point_ids.slice(0,last_seg+1) and split_shape.point_ids[-1]==pre_split.point_ids[-1])
	var inserted_width=split_shape.width_profile.get(split_shape.point_ids[last_seg+1],-1)
	var split_a=host.nodes.Topology.segment_length(split_shape.curve,last_seg)
	var split_b=host.nodes.Topology.segment_length(split_shape.curve,last_seg+1)
	var expected_width=100.0*(1.0-split_a/(split_a+split_b))
	assert(is_equal_approx(inserted_width,expected_width))
	var split_book=PackedScene.new()
	assert(split_book.pack(EditorInterface.get_edited_scene_root())==OK)
	var split_file="res://tests/proof/TieTaperSplit_%d.tscn"%Time.get_ticks_msec()
	assert(ResourceSaver.save(split_book,split_file)==OK)
	var clone=ResourceLoader.load(split_file,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var clone_art=clone.get_node(EditorInterface.get_edited_scene_root().get_path_to(thread))
	assert(clone_art.document.shapes[0].point_ids==split_shape.point_ids and clone_art.document.shapes[0].width_profile==split_shape.width_profile)
	clone.free()
	history.undo()
	assert(thread.document.shapes[0].point_ids==pre_split.point_ids and thread.document.shapes[0].width_profile==prior_width)
	w.run("pick")
	print("PASS T13f tapered segment split by actual RMB, inserted width ",inserted_width," %, actual save/reload and Undo preserved IDs/profile")

	# Existing volume tool on the knot, same imported tie, edge is a decal.
	host.focus(cap)
	l.run("surface")
	var surface=host.surface
	select_item(surface.leaders,pair_index(surface.leaders,cap))
	var decal_index=-1
	for j in surface.decals.item_count:
		if surface.decals.get_item_metadata(j)==edge:decal_index=j
	select_item(surface.decals,decal_index)
	press(surface,LocaleText.t("Создать"))
	assert(not cap.relief.is_empty())
	surface.amount.value=28
	surface.view.value=15
	press(surface,LocaleText.t("Наложить"))
	assert(edge.surface_target==cap)
	var flat=points(edge)
	surface.sx.value=14
	assert(edge.surface_x==14 and points(edge)!=flat)
	surface.sx.value=0
	surface.brush.button_pressed=true
	var origin=xy(cap,Vector2(210,74))
	var relief_before=cap.relief.duplicate(true)
	drag(host,origin,origin+Vector2(6,5))
	assert(cap.relief.stamps.size()>relief_before.stamps.size())
	var saved_relief=cap.relief.duplicate(true)
	history.undo()
	assert(cap.relief==relief_before)
	history.redo()
	assert(cap.relief==saved_relief)
	w.run("pick")
	print("PASS T13b same Knot/Edge surface: assigned existing relief, height brush, decal projection movement and Undo/Redo")

	# Integrated 05: new independent source on ALREADY composed tie.
	host.picking.select_nodes([silk,light,stripe,thread])
	l.run("group_keys")
	assert(g.members.size()==4, g.notice)
	select_item(g.source,g.bones.find(null))
	g.title.text="Растяжение галстука"
	g.begin_button.pressed.emit()
	assert(g.active and g.bone is Param.Shared)
	var control=g.bone
	var scalar_token=g.token
	assert(control.value==0)
	assert([silk,light,stripe,thread].all(func(a):return a.parameters.has(scalar_token)))
	g.pose_slider.drag_started.emit()
	g.pose_slider.value=45
	g.pose_slider.value=100
	g.pose_slider.drag_ended.emit(true)
	assert(control.value==100)
	history.undo()
	assert(control.value==0 and g.active)
	history.redo()
	assert(control.value==100 and g.active)
	var old_data=[silk.parameters.duplicate(true),light.parameters.duplicate(true),stripe.parameters.duplicate(true),thread.parameters.duplicate(true)]
	var keep_fx=thread.effects.duplicate(true)
	var keep_doc=thread.document.duplicate(true)
	shared_draw(host,silk,Vector2(7,-8))
	shared_draw(host,thread,Vector2(-12,10))
	stage_channel(g,silk,"warp",25)
	stage_channel(g,thread,"slide",85)
	assert(g.pending() and g.drafts.size()==2 and g.channel_drafts.size()==2)
	assert(silk.parameters==old_data[0] and thread.parameters==old_data[3])
	assert(silk.parameter_value("warp",100)==25 and thread.parameter_value("slide",thread.slide_position)==85)
	assert(not g.set_pose(50) and control.value==100)
	var wanted_silk=points(silk)
	var wanted_thread=points(thread)
	g.commit_button.pressed.emit()
	assert(not g.pending())
	assert(silk.parameters[scalar_token].channels.warp.base==100)
	assert(thread.parameters[scalar_token].channels.slide.base==55)
	assert(silk.parameters[shared].tracks["Silk"].has(45) and thread.document==keep_doc and thread.effects==keep_fx)
	assert(points(silk)==wanted_silk and points(thread)==wanted_thread)
	history.undo()
	assert(silk.parameters==old_data[0] and thread.parameters==old_data[3])
	history.redo()
	assert(points(silk)==wanted_silk and points(thread)==wanted_thread)
	print("PASS T14 integrated shared source: on already skinned + seamed + warped tie, two pre-stage anchor drags and Warp/slide channel keys, one transaction and no base rewrites")
	g.finish_button.pressed.emit()
	assert(not g.active)
	# Existing selected-art tool remains active while shared slider previews.
	context_tool(host,"slide",thread,silk)
	assert(f.art==thread and f.panel.is_visible_in_tree())
	w.desk.dock.make_visible()
	for i in 5:await tree.process_frame
	w.desk.refresh_shared()
	assert(w.desk.shared_widgets.has(control))
	var slider=w.desk.shared_widgets[control][1]
	assert(slider.editable)
	slider.drag_started.emit()
	slider.value=50
	slider.drag_ended.emit(true)
	assert(control.value==50 and f.panel.is_visible_in_tree() and f.art==thread and not host.keys.editing() and not g.active)
	assert(is_equal_approx(silk.parameter_value("warp",100),62.5))
	assert(is_equal_approx(thread.parameter_value("slide",thread.slide_position),70.0))
	slider.value=100
	assert(is_equal_approx(silk.parameter_value("warp",100),25) and is_equal_approx(thread.parameter_value("slide",thread.slide_position),85))
	print("PASS T14b right-hand shared slider previews two independent assigned properties without leaving the selected seam tool")
	w.run("pick")
	host.focus(thread)
	var context=host.effect_context
	context.show()
	context.refresh()
	assert(context.art==thread and context.assigned_indices().has(0))
	assert(context.data.any(func(c):return c.action=="slide") and context.data.any(func(c):return c.action=="patch") and context.data.any(func(c):return c.action=="parameter") and context.data.any(func(c):return c.action=="physics") and context.data.any(func(c):return c.action=="linewarp"))
	context.rings.button_pressed=true
	context.refresh()
	print("PASS T14c single context lists actual seam/temperature/Warp/AutoPatch/source properties, real saved assigned anchor ring")
	slider.value=0
	preload("res://tests/godot/combined_checks.gd").reimport(host,root,silk,thread,stripe,light,history)
	# Source snapshot values for runtime after same shared control's preview slider.
	var scalar_cases={}
	for value in [-100,0,50,100]:
		slider.value=value
		assert(control.value==value)
		for i in 10:await tree.process_frame
		var snap={}
		for a in [silk,light,stripe,cap,edge,thread]:
			var sh=a.document.shapes[0]
			snap[str(root.get_path_to(a))]=[a.contour(sh),a.anchors(sh),sh.point_ids.duplicate(),a.global_transform]
		scalar_cases[value]=snap
	slider.value=0
	for i in 10:await tree.process_frame
	w.run("pick")

	# Save the authored assembled state. Capture real pose variation using the
	# native numeric bone tool, never writing bone.rotation in the editor test.
	var cases={}
	for angle in [-10,0,10,20]:
		host.focus(fig)
		bone_pose(host,leaf,angle)
		assert(is_equal_approx(Param.angle(leaf),angle))
		for i in 12:await tree.process_frame
		var snap={}
		for a in [silk,light,stripe,cap,edge,thread]:
			var sh=a.document.shapes[0]
			snap[str(root.get_path_to(a))]=[a.contour(sh),a.anchors(sh),sh.point_ids.duplicate(),a.global_transform]
		cases[angle]=snap
	host.focus(fig)
	bone_pose(host,leaf,0)
	w.run("pick")
	host.focus(thread)
	for i in 12:await tree.process_frame
	var snapshot=cases[0]
	var scene_path="res://tests/proof/TieIntegrated_Run_%s.tscn" % str(Time.get_ticks_usec())
	EditorInterface.save_scene_as(scene_path,false)
	for i in 15:await tree.process_frame
	assert(FileAccess.file_exists(scene_path))
	assert(EditorInterface.get_edited_scene_root().scene_file_path==scene_path)
	var data=FileAccess.open("res://tests/proof/TieIntegratedParity.bin",FileAccess.WRITE)
	data.store_var({"scene":scene_path,"cases":cases,"bone_path":str(root.get_path_to(leaf)),"scalar_cases":scalar_cases,"control_path":str(root.get_path_to(control)),"scalar_token":scalar_token,"authored_soft":authored_soft,"shared":shared,"thread_path":str(root.get_path_to(thread)),"silk_path":str(root.get_path_to(silk)),"stripe_path":str(root.get_path_to(stripe))})
	data.close()
	EditorInterface.open_scene_from_path("res://examples/Studies/Keys.tscn")
	for i in 10:await tree.process_frame
	EditorInterface.open_scene_from_path(scene_path)
	for i in 15:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path==scene_path)
	for path_key in snapshot:
		var a=reopened.get_node(path_key)
		assert(a.document.shapes[0].point_ids==snapshot[path_key][2])
		var actual=a.contour(a.document.shapes[0])
		var expected=snapshot[path_key][0]
		var diff=0.0
		for i in mini(actual.size(),expected.size()):diff=maxf(diff,actual[i].distance_to(expected[i]))
		print("Reopen ",path_key," points ",actual.size(),"/",expected.size()," max diff ",diff)
		assert(actual.size()==expected.size() and diff<0.03)
	print("PASS T15 saved one authored tie scene using EditorInterface.save_scene_as and reopened exact contour data, stable IDs: ",scene_path)
	tree.quit(0)
