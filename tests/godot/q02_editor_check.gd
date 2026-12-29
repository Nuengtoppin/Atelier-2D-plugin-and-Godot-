@tool
extends RefCounted

## Disposable Workshop only. All vector paths go through the Pen, followed
## by the actual point tools, palette, gradient strip and width handle.
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const H=preload("native_history_check_helper.gd")
const P=preload("q02_runtime_check.gd")
const InputPNG="res://tests/proof/Q02-sky.png"

static func sky():
	var image=Image.create_empty(P.SIZE.x,P.SIZE.y,false,Image.FORMAT_RGBA8)
	var rng=RandomNumberGenerator.new()
	rng.seed=8202
	var navy=Color("081c38")
	var dusk=Color("23778a")
	var low=Color("d7997e")
	for x in P.SIZE.x:
		var air=143+31*sin(x*0.012)+38*sin(x*0.004)
		var drift=0.68+0.12*sin(x*0.09)+0.08*sin(x*0.161)+0.12*sin(x*0.024)
		var far=380+55*sin(0.008*x-2.4)+27*sin(0.024*x)+14*sin(0.06*x)+4*sin(0.31*x)
		var near=458+35*sin(0.013*x)+32*sin(0.024*x+1.5)+8*sin(0.074*x)+2*sin(0.41*x)
		for y in P.SIZE.y:
			var c=navy.lerp(dusk,smoothstep(0,350,y)).lerp(low,smoothstep(270,460,y))
			var d=Vector2(x+0.5,y+0.5).distance_to(P.Moon)
			if y<far:
				var intensity=exp(-0.00023*pow(y-air,2))*drift*0.36
				c=c.lerp(Color("73edd5"),intensity)
				if rng.randf()<0.0014 and y<300:c=c.lerp(Color("fff3d4"),rng.randf_range(0.32,0.93))
				c=c.lerp(Color("fabf79"),0.48*exp(-d*d/16000))
				c=c.lerp(Color("fff6cb").lerp(Color("f3a074"),smoothstep(185,320,y)),1.0-smoothstep(62.5,63.5,d))
			else:c=Color("195365").lerp(Color("2f7881"),smoothstep(far,530,y))
			if y>near:c=Color("113649").lerp(Color("102c40"),smoothstep(near,510,y))
			if y>=512:
				var wave=0.9*sin(0.13*y)+0.6*cos(0.47*y+0.014*x)+0.5*cos(0.74*y-0.017*x)
				var glint=exp(-pow((x-480+28*wave)/140,2))*clampf(0.14+wave*0.42,0,1)
				c=Color("196274").lerp(Color("091f38"),smoothstep(512,630,y)).lerp(Color("e5bd87"),glint*0.38)
			var grain=rng.randf_range(-0.012,0.012)
			image.set_pixel(x,y,Color(c.r+grain,c.g+grain,c.b+grain))
	return image

static func shot(tree,name):
	if DisplayServer.get_name()=="headless":return
	await UI.frames(tree,3)
	var path="res://tests/proof/Q02-"+name+".png"
	assert(tree.root.get_texture().get_image().save_png(path)==OK)
	print("SHOT ",path)

static func option(widget,i):
	widget.select(i)
	widget.item_selected.emit(i)

static func pointer(tree,at,pressed,alt=false,shift=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	e.shift_pressed=shift
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.alt_pressed=alt
	tree.root.push_input(e,true)

static func motion(tree,at,relative,alt=false,shift=false):
	var e=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	e.relative=relative
	e.shift_pressed=shift
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	e.alt_pressed=alt
	tree.root.push_input(e,true)

static func draw(h,art,points,closed,tangents=[]):
	var c=h.edit_screen.canvas
	var tree=h.get_tree()
	var old=art.document.shapes.size()
	h.pen._new()
	var xf=h.canvas_for(art)
	for i in points.size():
		var at=c.global_position+xf*points[i]
		var delta=xf.basis_xform(tangents[i]) if tangents else Vector2.ZERO
		assert(c.get_global_rect().has_point(at))
		pointer(tree,at,true,i==0)
		if tangents:motion(tree,at+delta,delta)
		pointer(tree,at+delta,false)
		await tree.process_frame
	if closed:UI.click(tree,c.global_position+xf*points[0])
	h.edit_screen.pen_finish.pressed.emit()
	await UI.frames(tree,2)
	assert(art.document.shapes.size()==old+1,h.pen.hint.text)
	assert(art.document.shapes[-1].closed==closed and art.document.shapes[-1].curve.point_count==points.size()+int(closed))
	return true

static func circle(h,art,r):
	var points=[]
	var handles=[]
	for dir in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		points.append(P.Center+dir*r)
		handles.append(-dir.orthogonal()*r*0.55228475)
	return await draw(h,art,points,true,handles)

static func paint(strip,fill,kind,colors):
	option(strip.channel,0 if fill else 1)
	if strip.kind.selected!=kind:option(strip.kind,kind)
	if colors.size()==3:strip.change_stop(1)
	for i in colors.size():
		option(strip.stops,i)
		strip.start_preview()
		strip.stop_color.color_changed.emit(Color(colors[i]))
		strip.commit_preview()
	strip.handles.button_pressed=false

static func choose(h,i,title):
	var w=h.edit_screen
	var line=h.line_style
	option(w.paths,i)
	await UI.frames(h.get_tree(),3)
	assert(line.source()==h.nodes.art.document.shapes[i])
	line.identity.grab_focus()
	line.identity.text=title
	line.identity.text_submitted.emit(title)
	await UI.frames(h.get_tree(),2)
	assert(line.source().contour_name==title)
	option(line.section,2)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,14)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	var line=h.line_style
	var strip=w.strip
	assert(w.active)
	if root.scene_file_path==P.OUT:
		assert(P.verify(root))
		var ink=root.get_node("Figure/Ink")
		w.choose("pick")
		h.focus(ink)
		w.choose("nodes")
		await UI.frames(tree,8)
		c.zoom=0.79
		c.offset=Vector2(98,49)
		var xf=h.canvas_for(ink)
		# From the first path, hit the star near its closing anchor in one click.
		UI.click(tree,c.global_position+xf*Vector2(480,53))
		await UI.frames(tree,4)
		assert(h.nodes.active==3 and h.nodes.points_selected()==[0],str([h.nodes.active,h.nodes.selection]))
		var corner=c.global_position+xf*Vector2(489,85)
		pointer(tree,corner,true,false,true)
		pointer(tree,corner,false,false,true)
		await UI.frames(tree,4)
		assert(h.nodes.points_selected()==[0,1],str(h.nodes.points_selected()))
		var pos=c.global_position+h.canvas_for(ink)*Vector2(328,350)
		UI.click(tree,pos)
		await UI.frames(tree,6)
		assert(h.nodes.active==4 and h.nodes.points_selected()==[2],str([h.nodes.active,h.nodes.selection]))
		line.open()
		await UI.frames(tree,4)
		assert(line.selected==line.source().line_style.profile[0].id and line.fields.alpha.value==62)
		await shot(tree,"08-reopen")
		print("PASS Q02 editor reopen restores ID ledger, PNG, compound gradients, handles and click on the authored path")
		if "--play-q02" in OS.get_cmdline_user_args():
			EditorInterface.play_current_scene()
			await tree.create_timer(5.0).timeout
			assert(EditorInterface.is_playing_scene() and EditorInterface.get_playing_scene()==P.OUT)
			print("PASS Q02 editor runs saved composition ",P.OUT)
			await tree.create_timer(4.0).timeout
			EditorInterface.stop_playing_scene()
			await UI.frames(tree,10)
		tree.quit()
		return
	assert(root.get_child_count()==0 and root.scene_file_path=="res://Workshop.tscn")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/proof"))
	assert(sky().save_png(InputPNG)==OK)
	assert(w.add_file.drop(PackedStringArray([InputPNG]),null,Vector2(480,320)),w.add_file.last_report)
	await UI.frames(tree,7)
	var png=h.chosen
	assert(png is P.Bitmap and png.source.texture.get_size()==Vector2(P.SIZE))
	png.name="Aurora"
	assert(png.global_position.length()<0.01,str(png.global_position))
	var fig=root.get_node("Figure")
	w.choose("pick")
	h.focus(fig)
	await UI.frames(tree,3)
	await Buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var art=h.chosen
	assert(art==h.pen.target and art.get_parent()==fig)
	h.snap.magnet.button_pressed=false
	c.zoom=0.78
	c.offset=Vector2(94,52)
	w.update_view_label()
	print("PASS Q02 real bitmap imported on a separate layer and Pen activated in the same Figure")
	# Three deliberately cubic rings preserve both tangents. Use the actual
	# Pen modifier, then restore straight continuation for the angular paths.
	await preload("curve_ux_check.gd").continuation(tree,w,true)
	for radius in [184,153,213]:assert(await circle(h,art,radius))
	await preload("curve_ux_check.gd").continuation(tree,w,false)
	var gem=[]
	for v in [Vector2(0,-46),Vector2(9,-10),Vector2(34,0),Vector2(9,10),Vector2(0,45),Vector2(-9,10),Vector2(-34,0),Vector2(-9,-10)]:
		gem.append(Vector2(480,95)+v)
	assert(await draw(h,art,gem,true))
	assert(await draw(h,art,[Vector2(137,427),Vector2(250,427),Vector2(328,350),Vector2(399,405),Vector2(565,301),Vector2(641,384),Vector2(698,352),P.End],false))
	assert(await draw(h,art,[Vector2(210,496),Vector2(339,414),Vector2(410,451),Vector2(512,393),Vector2(628,473),Vector2(693,447),Vector2(756,489)],false))
	assert(art.document.shapes.size()==6 and art.document.shapes[0].curve.get_point_out(1).length()>90)
	await shot(tree,"01-pen")
	print("PASS Q02 Pen authors six independent paths including cubic rings, star and two ridges")
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	await Buttons.click_button(tree,line.button,w.context_rows[w.node_tools])
	await choose(h,0,"Солнечное кольцо")
	line.fields.fill_on.button_pressed=true
	line.fields.stroke_on.button_pressed=false
	option(strip.channel,0)
	var previous=line.source().fill
	var tile=5 if previous!=Color("ce3548") else 10
	await Buttons.click_button(tree,strip.colors[tile])
	var new_color=line.source().fill
	assert(previous!=new_color)
	assert(H.native(w) and line.source().fill==previous)
	assert(H.native(w,true) and line.source().fill==new_color)
	await shot(tree,"02-recolor")
	print("PASS Q02 one palette click recolors an existing contour, native Undo and Redo")
	paint(strip,true,1,["f0a74f","fff6bcca","e48338"])
	await UI.frames(tree,4)
	assert(line.compound.add.visible)
	var picker=line.compound.picker
	var boundary=art.document.shapes[1].svg_id
	for i in picker.item_count:
		if picker.get_item_metadata(i)==boundary:option(picker,i)
	assert(picker.selected>=0 and picker.get_item_metadata(picker.selected)==boundary)
	assert(line.target==line.source() and line.fields.fill_gradient.selected==1)
	await Buttons.click_button(tree,line.compound.add,line.panel)
	await UI.frames(tree,5)
	var outer=line.source()
	var hole=art.document.shapes[1]
	assert(hole.compound_owner==outer.svg_id,line.message.text)
	assert(outer.fill_gradient.stops.get_point_count()==3)
	assert(H.native(w) and art.document.shapes[1].compound_owner=="" and line.source().fill_gradient.stops.get_point_count()==3)
	assert(H.native(w,true) and art.document.shapes[1].compound_owner==outer.svg_id)
	outer=line.source()
	var mesh=art.compound_ink(outer,art.contour(outer),art.subpaths(outer))
	assert(not P.inside(mesh,P.Moon))
	for y in [-0.5,0.0,0.5]:assert(P.inside(mesh,P.Center+Vector2(170,y)))
	await choose(h,2,"Орбита")
	line.fields.fill_on.button_pressed=false
	line.fields.stroke_on.button_pressed=true
	line.fields.width.value=2.5
	h.pen.stroke.color=Color("ffdda5de")
	h.pen.stroke.color_changed.emit(h.pen.stroke.color)
	line.fields.dash.value=5
	line.fields.gap.value=10
	await choose(h,3,"Полярная звезда")
	line.fields.fill_on.button_pressed=true
	line.fields.stroke_on.button_pressed=false
	option(line.fields.fill_gradient,2)
	await UI.frames(tree,3)
	assert(strip.channel.selected==0 and strip.kind.selected==2 and strip.bar.is_visible_in_tree() and strip.stops.item_count==2,str([strip.channel.selected,strip.kind.selected,strip.bar.visible,strip.stops.item_count]))
	paint(strip,true,2,["fff6cd","ef6c43"])
	await UI.frames(tree,3)
	assert(line.source().fill_gradient.kind==1)
	option(strip.channel,1)
	option(line.fields.fill_gradient,0)
	assert(strip.channel.selected==0 and strip.kind.selected==0 and not strip.bar.visible)
	assert(H.native(w) and line.source().fill_gradient.kind==1)
	await UI.frames(tree,3)
	assert(strip.kind.selected==2 and strip.bar.visible)
	await shot(tree,"03-cutout")
	print("PASS Q02 transparent three-stop linear fill, shared paint opening, radial fill and dashed orbit")
	await choose(h,5,"Эхо")
	line.fields.stroke_on.button_pressed=true
	line.fields.width.value=6
	h.pen.stroke.color=Color("ffdda5de")
	h.pen.stroke.color_changed.emit(h.pen.stroke.color)
	option(line.section,1)
	option(line.fields.join,0)
	option(line.fields.side,0)
	option(line.fields.cap,1)
	option(line.fields.side,1)
	option(line.fields.cap,0)
	await choose(h,4,"Вершины")
	line.fields.stroke_on.button_pressed=true
	line.fields.width.value=14
	paint(strip,false,1,["70d9dc","f5ffc2"])
	option(line.section,0)
	await UI.frames(tree,4)
	var original=line.source()
	var ids=original.point_ids.duplicate()
	var place=c.global_position+h.canvas_for(art)*P.Mark
	UI.click(tree,place)
	await UI.frames(tree,5)
	var marker=line.source().line_style.profile[0]
	assert(marker.anchor==ids[0] and absf(marker.u-53.0/113.0)<0.0005)
	var handle=c.global_position+line.geometry(line.source()).handles[0].l
	var displacement=Vector2.UP*1.3*7*c.zoom
	pointer(tree,handle,true,true)
	for j in range(1,13):
		motion(tree,handle+displacement*j/12.0,displacement/12.0,true)
		await tree.process_frame
	assert(line.drag and art.pen_preview and art.pen_preview.line_style.profile[0].left>2.25)
	assert(art.pen_preview.line_style.profile[0].right==1.0 and line.source().line_style.profile[0].left==1.0)
	assert(is_equal_approx(line.fields.left.value,230.0) and line.fields.right.value==100)
	await shot(tree,"04-held")
	assert(strip.location.is_visible_in_tree() and is_equal_approx(strip.location.value,100.0))
	var percent=strip.location.get_line_edit()
	assert(is_zero_approx(percent.get_scroll_offset()),"End stop cropped: "+percent.text+" @ "+str(percent.get_scroll_offset()))
	pointer(tree,handle+displacement,false,true)
	await UI.frames(tree,5)
	assert(absf(line.source().line_style.profile[0].left-2.3)<0.001)
	handle=c.global_position+line.geometry(line.source()).handles[0].r
	displacement=Vector2.UP*0.3*7*c.zoom
	pointer(tree,handle,true,true)
	motion(tree,handle+displacement,displacement,true)
	assert(line.fields.right.value==70 and line.source().line_style.profile[0].right==1.0)
	pointer(tree,handle+displacement,false,true)
	await UI.frames(tree,4)
	var center=c.global_position+line.geometry(line.source()).handles[0].center
	displacement=Vector2.DOWN*38*line.scale
	pointer(tree,center,true,false,true)
	motion(tree,center+displacement,displacement,false,true)
	assert(line.fields.alpha.value==62 and line.source().line_style.profile[0].alpha==1.0)
	pointer(tree,center+displacement,false,false,true)
	await UI.frames(tree,4)
	assert(H.native(w) and line.source().line_style.profile[0].alpha==1.0)
	assert(H.native(w,true) and is_equal_approx(line.source().line_style.profile[0].alpha,0.62))
	var stable=line.source()
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=history.get_version()
	var marker_pos=line.fields.position.value
	var marker_title=line.marker_list.get_item_text(0)
	pointer(tree,center,true)
	motion(tree,center+Vector2(24,0),Vector2(24,0))
	assert(line.fields.position.value>marker_pos and line.marker_list.get_item_text(0)!=marker_title)
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	tree.root.push_input(esc,true)
	pointer(tree,center+Vector2(24,0),false)
	await UI.frames(tree,4)
	assert(line.source()==stable and line.fields.position.value==marker_pos and line.marker_list.get_item_text(0)==marker_title)
	pointer(tree,center,true,false,true)
	motion(tree,center+displacement,displacement,false,true)
	assert(line.fields.alpha.value==24)
	pointer(tree,center,false,false,true)
	await UI.frames(tree,4)
	assert(line.source()==stable and line.fields.alpha.value==62 and not art.pen_preview and history.get_version()==version)
	assert(line.source().point_ids==ids and line.source().curve.point_count==8)
	await shot(tree,"05-profile")
	print("PASS Q02 arbitrary width between anchors via Alt-drag, independent sides and local opacity without splitting")
	option(line.section,1)
	option(line.fields.join,2)
	option(line.fields.side,0)
	option(line.fields.cap,2)
	option(line.fields.side,1)
	option(line.fields.cap,3)
	line.fields.length.value=108
	option(line.fields.curve,1)
	var vertex=c.global_position+h.nodes.matrix()*line.source().curve.get_point_position(4)
	UI.click(tree,vertex)
	await UI.frames(tree,4)
	assert(h.nodes.selection[0]==4)
	line.fields.radius.value=22
	vertex=c.global_position+h.nodes.matrix()*line.source().curve.get_point_position(2)
	UI.click(tree,vertex)
	await UI.frames(tree,4)
	assert(h.nodes.selection[0]==2)
	option(line.fields.local,2)
	await UI.frames(tree,4)
	await shot(tree,"06-joins")
	print("PASS Q02 independent round, square, flat and pointed ends, miter, round and local bevel, local radius")
	var zoom=c.zoom
	var kept_id=line.source().svg_id
	for tab in ["rig","deform","draw"]:
		await Buttons.click_button(tree,w.category_buttons[tab],w.category_scroll)
		assert(w.category==tab and h.chosen==art and h.nodes.active==4 and c.zoom==zoom)
		assert(h.nodes.points_selected()==[2] and line.selected==marker.id)
	for mode in ["pick","frame","nodes"]:
		if mode == "frame" and h.picking.path_intent():
			# Transform acts on a whole layer. The artist explicitly selects
			# that depth and Nodes still remembers the active contour.
			assert(w.modes.frame.disabled and not w.unavailable("frame").is_empty())
			var version_before = history.get_version()
			option(w.targets, 0)
			await UI.frames(tree, 4)
			assert(not h.picking.path_intent() and not w.modes.frame.disabled)
			assert(history.get_version() == version_before)
		await Buttons.click_button(tree,w.modes[mode],w.palette_scroll)
		assert(w.mode == mode)
		assert(h.chosen==art and h.nodes.active==4 and c.zoom==zoom,str([mode,h.chosen,h.nodes.active,c.zoom]))
	assert(line.source().svg_id==kept_id and h.nodes.points_selected()==[2] and line.selected==marker.id)
	print("PASS Q02 Rig, Deform, Draw, Select, Transform and Nodes preserve the chosen artwork, contour, point, marker and zoom")
	var file=FileAccess.open(P.IDS,FileAccess.WRITE)
	file.store_var(P.identity(root))
	file.close()
	assert(P.verify(root))
	EditorInterface.save_scene_as(P.OUT,false)
	await UI.frames(tree,12)
	var disk=ResourceLoader.load(P.OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(P.verify(disk))
	disk.free()
	assert(not FileAccess.get_file_as_string(P.OUT).contains(InputPNG))
	line.hide()
	w.choose("pick")
	h.picking.select_nodes([])
	await UI.frames(tree,4)
	c.zoom=0.92
	c.offset=(c.size-Vector2(P.SIZE)*c.zoom)*0.5
	w.update_view_label()
	c.queue_redraw()
	await shot(tree,"07-saved")
	print("PASS Q02 clean reload compares all six paths, saved marker and PNG identity, geometry, paint and endpoint vertices")
	tree.quit()
