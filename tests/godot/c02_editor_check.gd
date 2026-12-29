@tool
extends RefCounted

const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const History=preload("native_history_check_helper.gd")
const Drawing=preload("drawing_hierarchy_check.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")

static func shot(tree,name):
	if DisplayServer.get_name()=="headless":return
	await UI.frames(tree,3)
	var filename="user://C02-"+name+".png"
	assert(tree.root.get_texture().get_image().save_png(filename)==OK)
	print("SHOT ",ProjectSettings.globalize_path(filename))

static func option(control,index):
	control.select(index)
	control.item_selected.emit(index)

static func modified_drag(tree, start, finish, alt):
	var press=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.button_mask=MOUSE_BUTTON_MASK_LEFT
	press.alt_pressed=alt
	press.shift_pressed=not alt
	press.position=start
	press.global_position=start
	tree.root.push_input(press,true)
	# Release the modifier first, then release the mouse.
	Drawing.move(tree,finish)
	UI.mouse(tree,finish,false)
	await UI.frames(tree,4)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	var line=h.line_style
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	await Buttons.click_button(tree,w.strip.colors[13])
	h.pen.width.value=20.0
	c.zoom=1.0
	var a=c.global_position+c.size*Vector2(0.13,0.44)
	UI.mouse(tree,a,true)
	for i in range(0,221,5):Drawing.move(tree,a+Vector2(i,0))
	UI.mouse(tree,a+Vector2(410,96),false)
	await UI.frames(tree,10)
	var art=root.get_node("Figure/Ink")
	var s=art.document.shapes[0]
	var ids=s.point_ids.duplicate()
	assert(s.width==20 and s.curve.point_count>=3)
	var rest=s.line_style.duplicate(true)
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	await UI.frames(tree,8)
	await Buttons.click_button(tree,line.width_button,w.context_rows[w.node_tools])
	await UI.frames(tree,6)
	assert(line.canvas_mode and line.width_button.button_pressed and not line.panel.visible)
	assert(line.width_hint.is_visible_in_tree())
	for at in [0.5,1.0]:
		var mark=line.geometry_handle(line.source(),line.geometry(line.source()),at,Vector3.ONE)
		var location=c.global_position+mark.center
		UI.mouse(tree,location,true)
		Drawing.move(tree,location+mark.axis*2)
		await UI.frames(tree,3)
		assert(line.drag and art.pen_preview and art.document.shapes[0]==s)
		if at==0.5:await shot(tree,"00-width")
		UI.mouse(tree,location+mark.axis*2,false)
		await UI.frames(tree,4)
		var pins=P.pins(line.source())
		assert(pins.size()==1 and pins[0].left>2 and pins[0].left==pins[0].right)
		assert(line.source().point_ids==ids and absf(P.position(line.source(),pins[0])-at)<0.01)
		UI.mouse(tree,location,true,MOUSE_BUTTON_RIGHT)
		UI.mouse(tree,location,false,MOUSE_BUTTON_RIGHT)
		await UI.frames(tree,4)
		assert(P.pins(line.source()).is_empty() and (not is_instance_valid(line.edge_menu) or not line.edge_menu.visible))
		assert(History.native(w) and P.pins(line.source()).size()==1)
		assert(History.native(w) and line.source()==s)
		await UI.frames(tree,3)
	print("PASS C02 toolbar Width, midpoint and anchor RMB, intact geometry and one Undo per gesture")
	var direct_geo=line.geometry(line.source())
	var direct_t=0.25
	var direct_handle=line.geometry_handle(line.source(),direct_geo,direct_t,Vector3.ONE)
	var hover=InputEventMouseMotion.new()
	hover.position=c.global_position+direct_handle.center
	hover.global_position=hover.position
	tree.root.push_input(hover,true)
	await UI.frames(tree,3)
	assert(line.direct_hover.has("t"))
	direct_handle=line.geometry_handle(line.source(),direct_geo,line.direct_hover.t,Vector3.ONE)
	UI.drag(tree,c.global_position+direct_handle.l,c.global_position+direct_handle.center)
	await UI.frames(tree,5)
	assert(line.source().line_style.profile.size()==1)
	assert(line.source().line_style.profile[0].left<0.01 and line.source().line_style.profile[0].right<0.01)
	assert(line.source().point_ids==ids)
	var restored=line.geometry(line.source()).handles[0]
	UI.drag(tree,c.global_position+restored.l,c.global_position+restored.l+restored.axis.normalized()*20)
	await UI.frames(tree,4)
	assert(line.source().line_style.profile[0].left>1.0)
	var alpha_mark=line.geometry(line.source()).handles[0]
	UI.drag(tree,c.global_position+alpha_mark.a,c.global_position+alpha_mark.a+Vector2(0,120))
	await UI.frames(tree,4)
	assert(line.source().line_style.profile[0].alpha==0.0)
	alpha_mark=line.geometry(line.source()).handles[0]
	UI.drag(tree,c.global_position+alpha_mark.a,c.global_position+alpha_mark.a-Vector2(0,120))
	await UI.frames(tree,4)
	assert(line.source().line_style.profile[0].alpha==1.0)
	# Raising an already opaque pin must leave the history alone.
	alpha_mark = line.geometry(line.source()).handles[0]
	var opacity_version = history.get_version()
	var opacity_source = line.source()
	var opacity_draw = opacity_source.line_style.duplicate(true)
	UI.drag(tree, c.global_position + alpha_mark.a, c.global_position + alpha_mark.a - Vector2(0, 40))
	await UI.frames(tree, 4)
	assert(history.get_version() == opacity_version and line.source() == opacity_source)
	assert(line.source().line_style == opacity_draw and not line.drag and art.pen_preview == null)
	print("PASS a clamped opacity drag creates no replacement shape or history step")
	assert(History.native(w) and History.native(w))
	assert(History.native(w) and line.source().line_style.profile[0].left<0.01)
	assert(History.native(w,true) and line.source().line_style.profile[0].left>1.0)
	assert(History.native(w) and History.native(w) and line.source().line_style==rest)
	direct_geo=line.geometry(line.source())
	var end=c.global_position+direct_geo.path[-1]
	UI.mouse(tree,end,true,MOUSE_BUTTON_RIGHT)
	UI.mouse(tree,end,false,MOUSE_BUTTON_RIGHT)
	await UI.frames(tree,3)
	assert(is_instance_valid(line.edge_menu) and line.edge_context.side=="end")
	line.edge_menu.id_pressed.emit(3)
	line.edge_menu.hide()
	await UI.frames(tree,4)
	assert(line.source().line_style.end.cap=="taper")
	direct_geo=line.geometry(line.source())
	var taper=line.end_handles(line.source(),direct_geo)[0]
	var before=float(line.source().line_style.end.get("length",12.0))
	var length_target=direct_geo.path[direct_geo.path.size()/2]
	UI.drag(tree,c.global_position+taper.center,c.global_position+length_target)
	await UI.frames(tree,4)
	assert(line.source().line_style.end.length>before)
	assert(History.native(w) and History.native(w) and line.source().line_style==rest)
	direct_geo=line.geometry(line.source())
	var middle=c.global_position+line.geometry_handle(line.source(),direct_geo,1.0,Vector3.ONE).center
	UI.mouse(tree,middle,true,MOUSE_BUTTON_RIGHT)
	UI.mouse(tree,middle,false,MOUSE_BUTTON_RIGHT)
	await UI.frames(tree,3)
	assert(line.edge_context.index==1)
	line.edge_menu.id_pressed.emit(14)
	line.edge_menu.hide()
	await UI.frames(tree,3)
	direct_geo=line.geometry(line.source())
	var corner=line.corner_handle(line.source(),direct_geo)
	assert(corner)
	UI.drag(tree,c.global_position+corner.pos,c.global_position+corner.pos+corner.dir*20)
	await UI.frames(tree,3)
	assert(line.source().line_style.corners[ids[1]].radius>0.0)
	assert(History.native(w))
	line.close_canvas()
	print("PASS C02 direct canvas ghost narrows first gesture, zero-width/alpha restore, Undo/Redo, cap/taper and radius drag")
	await Buttons.click_button(tree,line.button,w.context_rows[w.node_tools])
	await UI.frames(tree,15)
	await shot(tree,"01-panel")
	assert(line.panel.is_visible_in_tree() and line.enabled())
	assert(line.panel.get_global_rect().encloses(line.graph.get_global_rect()))
	var geo=line.geometry(line.source())
	var hit=c.global_position+geo.path[0]+Vector2(101,0)
	var version=history.get_version()
	UI.mouse(tree,hit,true)
	Drawing.move(tree,hit-Vector2(0,19))
	await UI.frames(tree,5)
	assert(line.drag and art.pen_preview and art.pen_preview.line_style.profile[0].left>2.0)
	assert(art.document.shapes[0]==s and history.get_version()==version)
	await shot(tree,"02-drag")
	UI.mouse(tree,hit-Vector2(0,19),false)
	await UI.frames(tree,5)
	s=art.document.shapes[0]
	assert(s.line_style.profile.size()==1 and absf(s.line_style.profile[0].left-2.9)<0.02 and s.point_ids==ids)
	var pin=s.line_style.profile[0].id
	assert(History.native(w) and art.document.shapes[0].line_style==rest)
	assert(History.native(w,true) and art.document.shapes[0].line_style.profile[0].id==pin)
	await UI.frames(tree,5)
	print("PASS C02 native mouse authors width without splitting, preview is transient, one Undo and Redo")
	geo=line.geometry(line.source())
	hit=c.global_position+geo.handles[0].center
	UI.drag(tree,hit,hit+Vector2(30,0))
	await UI.frames(tree,5)
	assert(line.source().line_style.profile[0].u>0.56)
	geo=line.geometry(line.source())
	hit=c.global_position+geo.handles[0].r
	var stored=line.source()
	UI.mouse(tree,hit,true)
	Drawing.move(tree,hit+Vector2(0,16))
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	UI.mouse(tree,hit,false)
	await UI.frames(tree,6)
	assert(not line.drag and art.pen_preview==null and stored==line.source())
	line.fields.right.value=54.0
	line.fields.alpha.value=60.0
	await UI.frames(tree,5)
	assert(is_equal_approx(line.source().line_style.profile[0].right,0.54))
	assert(is_equal_approx(line.source().line_style.profile[0].alpha,0.60))
	assert(line.source().line_style.profile[0].id==pin)
	await shot(tree,"03-width")
	print("PASS C02 move marker, cancel draft, numeric half-width and alpha")
	option(line.section,1)
	option(line.fields.cap,2)
	option(line.fields.side,1)
	option(line.fields.cap,3)
	line.fields.length.value=85.0
	line.fields.fade.button_pressed=true
	option(line.fields.curve,1)
	option(line.fields.join,2)
	await UI.frames(tree,4)
	var style=line.source().line_style
	assert(style.start.cap=="round" and style.end.cap=="taper" and style.end.alpha and style.end.length==85 and style.join=="round")
	var node=c.global_position+h.nodes.matrix()*line.source().curve.get_point_position(1)
	UI.click(tree,node)
	await UI.frames(tree,5)
	assert(line.fields.radius.editable)
	line.fields.radius.value=33.0
	assert(line.source().line_style.corners[ids[1]].radius==33)
	await shot(tree,"04-ends")
	print("PASS C02 independent endpoints, round join and local node fillet")
	option(line.section,2)
	option(line.fields.stroke_gradient,1)
	line.fields.dash.value=72
	line.fields.gap.value=12
	line.fields.phase.value=8
	line.fields.preserve.button_pressed=true
	await UI.frames(tree,6)
	assert(line.source().stroke_gradient and line.source().line_style.dash==72 and art.preserve_stroke_width)
	await shot(tree,"05-paint")
	option(line.section,3)
	var key=h.line_keys
	key.value.value=40
	line.record()
	await UI.frames(tree,5)
	var base=line.source()
	var rest_gradient=base.stroke_gradient
	assert(key.arm.button_pressed and h.pen.style_target()!=base)
	var token=key.token()
	var keyframe=art.parameters[token].line_keys[base.svg_id][40]
	assert(keyframe.stroke_gradient and keyframe.width==20)
	await Buttons.click_button(tree,w.strip.colors[5])
	await UI.frames(tree,4)
	keyframe=art.parameters[token].line_keys[base.svg_id][40]
	assert(not keyframe.stroke_gradient and keyframe.stroke==Color("ce3548"))
	assert(line.source()==base and base.stroke_gradient==rest_gradient)
	h.pen.width.value=24.0
	await UI.frames(tree,4)
	assert(art.parameters[token].line_keys[base.svg_id][40].width==24 and base.width==20)
	option(w.strip.kind,1)
	await UI.frames(tree,5)
	w.strip.change_stop(1)
	await UI.frames(tree,5)
	keyframe=art.parameters[token].line_keys[base.svg_id][40]
	assert(keyframe.stroke_gradient.stops.get_point_count()==3 and rest_gradient.stops.get_point_count()==2)
	w.strip.start_preview()
	assert(h.pen.preview)
	w.strip.stop_color.color_changed.emit(Color("fc0b57"))
	assert(art.pen_preview and art.pen_preview.get_meta(&"_line_width_draft",false))
	assert(keyframe.stroke_gradient.stops.get_color(1)!=Color("fc0b57"))
	w.strip.commit_preview()
	await UI.frames(tree,5)
	keyframe=art.parameters[token].line_keys[base.svg_id][40]
	assert(art.pen_preview==null and keyframe.stroke_gradient.stops.get_color(1)==Color("fc0b57"))
	var old_end=keyframe.stroke_gradient.end
	var end_handle=c.global_position+w.strip.geometry().pts[1]
	UI.drag(tree,end_handle,end_handle-Vector2(34,8))
	await UI.frames(tree,4)
	assert(art.parameters[token].line_keys[base.svg_id][40].stroke_gradient.end!=old_end)
	assert(History.native(w) and art.parameters[token].line_keys[base.svg_id][40].stroke_gradient.end==old_end)
	await UI.frames(tree,4)
	assert(base.stroke_gradient==rest_gradient and rest_gradient.stops.get_point_count()==2 and base.width==20)
	assert(h.pen.width.value==24 and line.fields.width.value==24)
	await shot(tree,"05-key")
	await Buttons.click_button(tree,line.width_button,w.context_rows[w.node_tools])
	await UI.frames(tree,6)
	var keyed=key.display(art,base)
	var keyed_grip=line.geometry(keyed).handles[0]
	var rest_left=P.pins(base)[0].left
	UI.drag(tree,c.global_position+keyed_grip.l,c.global_position+keyed_grip.l+keyed_grip.axis.normalized()*10)
	await UI.frames(tree,5)
	assert(P.pins(key.display(art,base))[0].left>P.pins(keyed)[0].left and P.pins(base)[0].left==rest_left)
	assert(History.native(w) and P.pins(key.display(art,base))[0].left==P.pins(keyed)[0].left)
	await Buttons.click_button(tree,line.profiles_button,w.context_rows[w.node_tools])
	await UI.frames(tree,5)
	print("PASS C02 direct width grip changes armed line key only and undoes")
	key.arm.button_pressed=false
	key.value.value=0.0
	w.strip.handles.button_pressed=false
	await UI.frames(tree,5)
	assert(h.pen.style_target()==base and h.pen.width.value==20)
	print("PASS C02 palette, width, gradient stops, handle drag and Undo route to key, rest unchanged")
	option(line.section,4)
	line.library_name.text="Ribbon profile"
	line.save_preset()
	await UI.frames(tree,4)
	assert(line.presets.size()==1)
	await Buttons.click_button(tree,line.fields.link,line.panel)
	await UI.frames(tree,4)
	assert(line.source().line_style.preset==line.presets[0] and not line.source().line_style.has("profile"))
	await shot(tree,"06-library")
	await Buttons.click_button(tree,line.width_button,w.context_rows[w.node_tools])
	await UI.frames(tree,5)
	assert(line.canvas_mode and not line.enabled() and line.width_hint.visible)
	var linked_source=line.source()
	var locked_mark=line.geometry(linked_source).handles[0]
	UI.drag(tree,c.global_position+locked_mark.center,c.global_position+locked_mark.center+Vector2(0,15))
	await UI.frames(tree,4)
	assert(line.source()==linked_source and not line.drag)
	await Buttons.click_button(tree,line.profiles_button,w.context_rows[w.node_tools])
	await UI.frames(tree,6)
	assert(line.panel.visible and line.section.selected==4)
	await Buttons.click_button(tree,line.fields.detach,line.panel)
	assert(line.source().line_style.profile[0].id==pin)
	assert(History.native(w) and line.source().line_style.preset==line.presets[0])
	print("PASS C02 gradient, dashed stroke, linked preset and detach undo")
	EditorInterface.save_scene_as("res://LineStyleProof.tscn",false)
	await UI.frames(tree,12)
	var copy=ResourceLoader.load("res://LineStyleProof.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var result=copy.get_node("Figure/Ink").document.shapes[0]
	assert(result.point_ids==ids and result.line_style.preset==copy.get_meta(line.PRESETS)[0])
	var saved_key=copy.get_node("Figure/Ink").parameters[token].line_keys[result.svg_id][40]
	assert(saved_key.width==24 and saved_key.stroke_gradient.stops.get_color(1).is_equal_approx(Color("fc0b57")))
	assert(result.stroke_gradient and P.pins(result)[0].id==pin)
	assert(result.line_style.corners[ids[1]].radius==33)
	copy.free()
	print("PASS C02 save and clean resource reload retain geometry IDs, preset, gradient, radius")
	line.hide()
	await Buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	await UI.frames(tree,5)
	var outer=[Vector2(160,85),Vector2(480,85),Vector2(480,216),Vector2(160,216),Vector2(160,85)]
	var inner=[Vector2(245,118),Vector2(325,118),Vector2(325,170),Vector2(245,170),Vector2(245,118)]
	for path in [outer,inner]:
		for pos in path:I.click(c,pos)
		w.pen_finish.pressed.emit()
	await UI.frames(tree,6)
	assert(art.document.shapes.size()==3 and art.document.shapes[1].closed and art.document.shapes[2].closed)
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	option(w.paths,1)
	await UI.frames(tree,4)
	line.open()
	option(line.section,4)
	await Buttons.click_button(tree,line.fields.copy,line.panel)
	option(line.section,0)
	await UI.frames(tree,4)
	assert(line.source().line_style.has("profile"))
	var previous=P.pins(art.document.shapes[0])[0].left
	line.fields.left.value=250
	assert(line.source().line_style.profile[0].left==2.5 and P.pins(art.document.shapes[0])[0].left==previous)
	option(line.section,4)
	await Buttons.click_button(tree,line.fields.publish,line.panel)
	await UI.frames(tree,4)
	assert(P.pins(art.document.shapes[0])[0].left==2.5)
	assert(History.native(w) and P.pins(art.document.shapes[0])[0].left==previous)
	assert(History.native(w) and History.native(w))
	await UI.frames(tree,5)
	assert(not line.source().line_style.has("profile"))
	print("PASS C02 copy across closed contour, update linked paths, native Undo")
	option(line.section,2)
	line.fields.fill_on.button_pressed=true
	option(line.fields.fill_gradient,2)
	await UI.frames(tree,5)
	assert(line.source().fill_gradient.kind==1)
	option(line.fields.fill_gradient,0)
	assert(not line.source().fill_gradient)
	line.change("fill",Color("40a793"))
	line.fields.stroke_on.button_pressed=false
	identity_check(line,"Emerald ribbon")
	await UI.frames(tree,4)
	assert(line.compound.add.visible)
	await Buttons.click_button(tree,line.compound.add,line.panel)
	await UI.frames(tree,4)
	var owner=art.document.shapes[1]
	var hole=art.document.shapes[2]
	assert(owner.compound_owner==owner.svg_id and owner.even_odd and hole.compound_owner==owner.svg_id,line.message.text)
	assert(owner.contour_name=="Emerald ribbon")
	var mesh=art.compound_ink(owner,art.contour(owner),art.subpaths(owner))
	var center=(h.nodes.matrix().affine_inverse()*Vector2(280,141))
	assert(not inside(mesh,center) and inside(mesh,h.nodes.matrix().affine_inverse()*Vector2(200,140)))
	await shot(tree,"07-compound")
	await Buttons.click_button(tree,line.compound.detach,line.panel)
	assert(art.document.shapes[2].compound_owner=="" and art.document.shapes[1].compound_owner=="")
	assert(History.native(w) and art.document.shapes[2].compound_owner==owner.svg_id)
	EditorInterface.save_scene_as("res://LineStyleCompoundProof.tscn",false)
	await UI.frames(tree,6)
	var compound_copy=ResourceLoader.load("res://LineStyleCompoundProof.tscn","PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var reopened=compound_copy.get_node("Figure/Ink")
	var outline=reopened.document.shapes[1]
	assert(outline.point_ids==owner.point_ids and outline.contour_name=="Emerald ribbon")
	assert(reopened.document.shapes[2].compound_owner==outline.svg_id and reopened.document.shapes[2].point_ids==hole.point_ids)
	compound_copy.free()
	print("PASS C02 native Pen outer and inner contours, name, shared paint hole, Undo and saved compound")
	tree.root.size=Vector2i(1280,720)
	await UI.frames(tree,16)
	option(line.section,0)
	await UI.frames(tree,6)
	assert(line.panel.is_visible_in_tree() and c.size.x>=180)
	var center_visible=h.nodes.matrix()*line.source().curve.get_point_position(0)
	assert(center_visible.y>0 and center_visible.y<c.size.y)
	await shot(tree,"08-compact")
	print("PASS C02 compact editor canvas ",c.size," and style panel ",line.panel.size)
	line.hide()
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,8)
	await Buttons.click_button(tree,w.draw_buttons.ellipse,w.palette_scroll)
	var origin=c.global_position+c.size*Vector2(0.27,0.28)
	UI.drag(tree,origin,origin+Vector2(220,160))
	await UI.frames(tree,5)
	var ellipse=h.chosen
	assert(ellipse!=art and ellipse.document.shapes[0].closed and not ellipse.document.shapes[0].curve.get_point_out(1).is_zero_approx())
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	await UI.frames(tree,4)
	await Buttons.click_button(tree,line.width_button,w.context_rows[w.node_tools])
	await UI.frames(tree,6)
	var round_shape=line.source()
	var start_mark=line.geometry_handle(round_shape,line.geometry(round_shape),0.35,Vector3.ONE)
	var anchor=start_mark.center
	for zoom in [0.5,4.0]:
		c.zoom_at(anchor,zoom/c.zoom)
		await UI.frames(tree,3)
		var start=c.global_position+anchor
		UI.drag(tree,start,start+start_mark.axis.normalized()*12)
		await UI.frames(tree,3)
		var grip=line.geometry(line.source()).handles[0]
		assert(grip.center.distance_to(anchor)<1 and grip.l.distance_to(anchor)>=11.5)
		var saved_pin=P.pins(line.source())[0]
		await modified_drag(tree,c.global_position+grip.l,c.global_position+grip.l+grip.axis.normalized()*9,true)
		var uneven=P.pins(line.source())[0]
		assert(uneven.left>saved_pin.left and uneven.right==saved_pin.right)
		await modified_drag(tree,start,start+Vector2(0,40),false)
		var faded=P.pins(line.source())[0]
		assert(faded.alpha<1 and faded.left==uneven.left and faded.right==uneven.right)
		var goal=line.geometry_handle(line.source(),line.geometry(line.source()),0.63,Vector3.ONE)
		UI.drag(tree,start,c.global_position+goal.center)
		await UI.frames(tree,4)
		var moved=P.pins(line.source())[0]
		assert(moved.id==saved_pin.id and absf(P.position(line.source(),moved)-0.63)<0.015)
		assert(line.source().point_ids==round_shape.point_ids)
		await shot(tree,"curve-"+str(zoom))
		for i in 4:assert(History.native(w))
		await UI.frames(tree,4)
		assert(line.source()==round_shape)
	c.zoom_at(anchor,1/c.zoom)
	print("PASS C02 50% and 400% ellipse, Alt one side, Shift opacity, move along curve, Undo")
	line.open()
	option(line.section,3)
	key.value.value=-50
	line.record()
	await UI.frames(tree,4)
	var round_base=line.source()
	var old_fill=round_base.fill
	option(w.strip.channel,0)
	option(w.strip.kind,2)
	await UI.frames(tree,4)
	var radial=ellipse.parameters[key.token()].line_keys[round_base.svg_id][-50].fill_gradient
	assert(radial and radial.kind==1 and not round_base.fill_gradient)
	var handle=c.global_position+w.strip.geometry().pts[2]
	UI.drag(tree,handle,handle-Vector2(39,0))
	await UI.frames(tree,4)
	var reduced=ellipse.parameters[key.token()].line_keys[round_base.svg_id][-50].fill_gradient.radius
	assert(reduced<radial.radius and round_base.fill==old_fill and not round_base.fill_gradient)
	await shot(tree,"09-ellipse-key")
	assert(History.native(w) and ellipse.parameters[key.token()].line_keys[round_base.svg_id][-50].fill_gradient.radius==radial.radius)
	print("PASS C02 ellipse negative key, radial gradient radius drag, Undo and original fill")
	key.arm.button_pressed=false
	line.hide()
	await Buttons.click_button(tree,w.draw_buttons.pencil,w.palette_scroll)
	var options=h.workspace.layers.pencil_options
	await Buttons.click_button(tree,w.toolbar_view.pencil_options,w.toolbar_view.scroll)
	if not options.pressure.button_pressed:await Buttons.click_button(tree,options.pressure)
	await Buttons.click_button(tree,options.dialog.get_ok_button())
	await UI.frames(tree,6)
	var from=c.get_global_rect().get_center()+Vector2(0,145)
	UI.mouse(tree,from,true)
	for i in range(1,61):
		var motion=InputEventMouseMotion.new()
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.position=from+Vector2(i*3,0)
		motion.global_position=motion.position
		motion.relative=Vector2(3,0)
		motion.pressure=1.0-absf(i-30.0)/30.0
		tree.root.push_input(motion,true)
	UI.mouse(tree,from+Vector2(180,0),false)
	await UI.frames(tree,6)
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	await Buttons.click_button(tree,line.width_button,w.context_rows[w.node_tools])
	await UI.frames(tree,6)
	var pressure_shape=line.source()
	var pressure_points=P.pins(pressure_shape)
	assert(pressure_points.size()>=3)
	var peak_index=0
	for i in pressure_points.size():
		if pressure_points[i].left>pressure_points[peak_index].left:peak_index=i
	var peak=line.geometry(pressure_shape).handles[peak_index]
	assert(peak.center.distance_to(from+Vector2(90,0)-c.global_position)<5)
	UI.drag(tree,c.global_position+peak.l,c.global_position+peak.l+peak.axis.normalized()*10)
	await UI.frames(tree,4)
	var adjusted=P.pins(line.source())
	assert(adjusted.size()==pressure_points.size() and adjusted[peak_index].id==pressure_points[peak_index].id)
	assert(adjusted[peak_index].left>pressure_points[peak_index].left and pressure_shape.point_ids==line.source().point_ids)
	await shot(tree,"pressure")
	assert(History.native(w) and line.source()==pressure_shape)
	print("PASS C02 simulated tablet pressure peak edited directly and undone")
	tree.quit()

static func identity_check(ui,title):
	ui.identity.grab_focus()
	ui.identity.text=title
	ui.identity.text_submitted.emit(title)

static func inside(mesh,point):
	for i in range(0,mesh.indices.size(),3):
		if Geometry2D.point_is_inside_triangle(point,mesh.points[mesh.indices[i]],mesh.points[mesh.indices[i+1]],mesh.points[mesh.indices[i+2]]):return true
	return false
