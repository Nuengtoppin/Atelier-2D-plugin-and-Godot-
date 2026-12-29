@tool
extends RefCounted

const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const H=preload("native_history_check_helper.gd")
const T=preload("res://addons/atelier/editor/topology.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const Ops=preload("res://addons/atelier/editor/path_ops.gd")

static func command(h,p,id):
	I.mouse(h.edit_screen.canvas,p,MOUSE_BUTTON_RIGHT,true)
	assert(h.nodes.node_menu.visible and h.nodes.node_menu.get_item_index(id)>=0,"Missing command "+str(id))
	h.nodes.node_menu.hide()
	h.nodes.node_menu.id_pressed.emit(id)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,18)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var canvas=w.canvas
	w.create_figure.pressed.emit()
	w.modes.pen.pressed.emit()
	await UI.frames(tree,5)
	var art=h.chosen
	assert(w.active and art and art==h.pen.target)
	canvas.zoom=1.0
	canvas.offset=Vector2(60,40)
	# Ruler cells cannot begin a drawing or selection gesture. Keep this
	# fixture inside the art viewport even when the editor uses larger rulers.
	var a=canvas.drawable_rect().position+Vector2(130,100)
	var b=a+Vector2(120,0)
	var c=b+Vector2(120,40)
	var d=c+Vector2(100,0)
	I.click(canvas,a)
	I.motion(canvas,b,0)
	assert(h.pen.hover_position==b and art.document.shapes[0].curve.point_count==1)
	I.click(canvas,b)
	w.pen_finish.pressed.emit()
	var ids=art.document.shapes[0].point_ids.duplicate()
	I.click(canvas,a)
	assert(h.pen.at_start and h.pen.extending)
	var first=a-Vector2(70,0)
	I.click(canvas,first)
	assert(art.document.shapes.size()==1)
	assert(art.document.shapes[0].point_ids.slice(1)==ids)
	w.pen_finish.pressed.emit()
	w.pen_new.pressed.emit() # A blank tap after Finish now deselects.
	I.click(canvas,c)
	I.click(canvas,d)
	w.pen_finish.pressed.emit()
	assert(art.document.shapes.size()==2)
	var s=art.document.shapes[1]
	var second_ids=s.point_ids.duplicate()
	w.modes.nodes.pressed.emit()
	await UI.frames(tree,4)
	command(h,c,16)
	assert(h.nodes.pending_join)
	await evidence(tree,"C01-join")
	I.click(canvas,b)
	assert(art.document.shapes.size()==1,h.nodes.info.text)
	var combined=art.document.shapes[0]
	assert(combined.curve.point_count==5 and combined.svg_id==s.svg_id)
	assert(combined.point_ids[0]==second_ids[1] and combined.point_ids[2]==ids[1])
	assert(H.native(w) and art.document.shapes[1].point_ids==second_ids)
	assert(H.native(w,true) and art.document.shapes[0]==combined)
	print("PASS C01 Pen extends the first end, joins two paths in one Ink, preserves IDs and native Undo/Redo")
	command(h,d,18)
	var reversed=art.document.shapes[0]
	assert(reversed.point_ids[4]==second_ids[1] and reversed.point_ids[2]==ids[1])
	assert(canvas.drawable_rect().has_point(first-Vector2(22,20)))
	I.mouse(canvas,first-Vector2(22,20),1,true)
	I.motion(canvas,a+Vector2(18,20),MOUSE_BUTTON_MASK_LEFT)
	I.mouse(canvas,a+Vector2(18,20),1,false)
	assert(h.nodes.points_selected().size()==2)
	I.mouse(canvas,b-Vector2(18,18),1,true,false,true)
	for q in [b+Vector2(18,-12),b+Vector2(18,12),b+Vector2(-20,18)]:I.motion(canvas,q,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(canvas,b-Vector2(18,18),1,false)
	assert(h.nodes.points_selected()==[2])
	var middle=a.lerp(b,0.5)
	command(h,middle,20)
	assert(art.document.shapes[0].curve.get_point_out(1)==Vector2(40,0))
	var before_gap=art.document
	command(h,middle,22)
	assert(h.nodes.confirm_edit.visible)
	h.nodes.confirm_edit.hide()
	h.nodes.confirm_edit.confirmed.emit()
	assert(art.document.shapes.size()==2,h.nodes.info.text)
	var left=art.document.shapes[0]
	var right=art.document.shapes[1]
	assert(left.svg_id==before_gap.shapes[0].svg_id and right.svg_id!=left.svg_id)
	assert(left.point_ids.slice(0,2)==before_gap.shapes[0].point_ids.slice(0,2))
	assert(right.point_ids.slice(1)==before_gap.shapes[0].point_ids.slice(2))
	assert(left.point_ids[-1]!=right.point_ids[0])
	var xf=h.canvas_for(art)
	assert(absf((xf*left.curve.get_point_position(2)).distance_to(middle)-12)<0.005)
	assert(absf((xf*right.curve.get_point_position(0)).distance_to(middle)-12)<0.005)
	assert(H.native(w) and is_same(art.document,before_gap))
	assert(H.native(w,true) and art.document.shapes[1]==right)
	assert(H.native(w))
	command(h,middle,22)
	art.set_meta("_edit_lock_",true)
	h.nodes.confirm_edit.hide()
	h.nodes.confirm_edit.confirmed.emit()
	art.remove_meta("_edit_lock_")
	assert(is_same(art.document,before_gap))
	print("PASS C01 partial eraser leaves two exact segments, checks locks on confirmation and preserves Undo/Redo")
	command(h,middle,19)
	assert(art.document.shapes[0].curve.get_point_out(1)==Vector2.ZERO)
	command(h,middle,13)
	h.nodes.correction_percent.value=37.5
	h.nodes.correction_dialog.hide()
	h.nodes.correction_dialog.confirmed.emit()
	var prior=art.document.shapes[0]
	assert(is_equal_approx(prior.curve_smoothing[ids[0]].gain,0.375))
	command(h,middle,3)
	assert(art.document.shapes[0].curve_smoothing.size()==2)
	command(h,middle,2)
	assert(art.document.shapes[0].point_ids==prior.point_ids and art.document.shapes[0].curve_smoothing.size()==1)
	print("PASS C01 reverse, box and freehand node selection, line/curve handles, fractional smoothing and insert/remove")
	command(h,middle,17)
	assert(art.document.shapes.size()==2 and art.document.shapes[0].curve.point_count==3)
	assert(art.document.shapes[0].curve.get_point_position(2)==art.document.shapes[1].curve.get_point_position(0))
	assert(art.document.shapes[0].point_ids[-1]!=art.document.shapes[1].point_ids[0])
	assert(H.native(w) and art.document.shapes.size()==1)
	command(h,middle,21)
	h.nodes.confirm_edit.hide()
	h.nodes.confirm_edit.confirmed.emit()
	assert(art.document.shapes.size()==2 and art.document.shapes[0].curve.point_count==2)
	assert(art.document.shapes[1].curve.point_count==3)
	assert(H.native(w))
	command(h,b,17)
	assert(art.document.shapes.size()==2 and art.document.shapes[0].curve.point_count==3)
	assert(H.native(w))
	print("PASS C01 path cut on segment and node, distinct endpoint IDs, confirmed range eraser and undo")
	await verify_closed(h,art)
	verify_material(h,art)
	var scene=PackedScene.new()
	assert(scene.pack(root)==OK)
	var file="res://tests/proof/C01Curves.tscn"
	assert(ResourceSaver.save(scene,file)==OK)
	var loaded=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var copy=loaded.get_node(root.get_path_to(art))
	var restored=copy.document.shapes[0]
	var original=art.document.shapes[0]
	assert(restored.point_ids==original.point_ids and restored.svg_id==original.svg_id)
	for i in original.curve.point_count:
		assert(restored.curve.get_point_position(i).is_equal_approx(original.curve.get_point_position(i)))
		assert(restored.curve.get_point_in(i).is_equal_approx(original.curve.get_point_in(i)))
		assert(restored.curve.get_point_out(i).is_equal_approx(original.curve.get_point_out(i)))
	verify_pin(restored.line_style.profile[0],original.line_style.profile[0])
	var token=original.svg_id
	for channel in ["tracks","bezier"]:
		var old=art.parameters["@manual"][channel][token][100]
		var new=copy.parameters["@manual"][channel][token][100]
		assert(old.size()==new.size())
		for j in old.size():assert(old[j].is_equal_approx(new[j]))
	verify_pin(copy.parameters["@manual"].line_keys[token][100].line_style.profile[0],original.line_style.profile[0])
	assert(copy.patch_rule.spans[0].is_equal_approx(art.patch_rule.spans[0]))
	assert(copy.patch_rule.additional[0].spans[0].is_equal_approx(art.patch_rule.additional[0].spans[0]))
	loaded.free()
	print("PASS C01 saved IDs, handles, profiles, keyforms and AutoPatch intervals reload")
	w.modes.pick.pressed.emit()
	await verify_bound(h,art)
	w.draw_buttons.pencil.pressed.emit()
	I.mouse(canvas,a,2,true)
	var tools=h.workspace.layers.pencil_options
	assert(tools.dialog.visible)
	tools.modes.select(2)
	tools.choose(2)
	tools.dialog.hide()
	tools.dialog.confirmed.emit()
	var pos=a+Vector2(0,125)
	I.mouse(canvas,pos,1,true)
	I.motion(canvas,pos+Vector2(75,90),1)
	I.mouse(canvas,pos+Vector2(170,0),1,false)
	assert(art.document.shapes[-1].curve.point_count==2)
	print("PASS C01 Pencil right-click options and straight stroke on the editor canvas")
	tree.quit()

static func evidence(tree,id):
	if DisplayServer.get_name()=="headless" or "--atelier-evidence" not in OS.get_cmdline_user_args():return
	await UI.frames(tree,5)
	var image=tree.root.get_texture().get_image()
	assert(image and image.save_png("res://tests/proof/"+id+".png")==OK)

static func verify_closed(h,art):
	var w=h.edit_screen
	var canvas=w.canvas
	w.modes.pen.pressed.emit()
	h.pen._new()
	var a=Vector2(185,230)
	var b=Vector2(350,265)
	var c=Vector2(205,320)
	for point in [a,b,c,a]:I.click(canvas,point)
	var closed=art.document.shapes[-1]
	assert(closed.closed and C.joined(closed) and C.count(closed)==3)
	closed=C.copy_shape(closed)
	closed.fill=Color("2d6c9e")
	closed.stroke=Color.TRANSPARENT
	closed.width=0
	assert(T.new().commit(h,art,closed,"Fill only")=="")
	var before=closed.point_ids.duplicate()
	var styled=C.copy_shape(closed)
	styled.width_profile={before[0]:175.0}
	var split=T.new()
	var next=split.subdivide(styled,2,0.36)
	assert(T.MaterialEdit.rest(split,styled,next)=="")
	assert(is_equal_approx(next.width_profile[next.point_ids[3]],lerpf(100,175,split.fraction)))
	w.modes.nodes.pressed.emit()
	await UI.frames(h.get_tree(),3)
	command(h,b,17)
	if h.nodes.confirm_edit.visible:
		h.nodes.confirm_edit.hide()
		h.nodes.confirm_edit.confirmed.emit()
	var opened=art.document.shapes[-1]
	assert(opened.stroke.a>0 and opened.width>0)
	assert(opened.fill.a==0 and not opened.closed and opened.curve.point_count==4)
	for token in before:assert(opened.point_ids.has(token))
	assert(Ops.join(h,art,opened,0,opened,3)=="")
	var again=art.document.shapes[-1]
	assert(again.width==0 and again.stroke==closed.stroke)
	assert(again.fill==closed.fill and again.closed and C.count(again)==3 and again.curve.point_count==4)
	assert(H.native(w) and H.native(w) and art.document.shapes[-1]==closed)
	# A legacy closed path can omit the duplicate endpoint and use a
	# closing segment from its last stored point to the first one.
	var legacy=C.fresh(art.document)
	for p in [a,b,c]:legacy.curve.add_point(p)
	legacy.closed=true
	legacy.curve.set_point_out(2,Vector2(-41,5))
	legacy.curve.set_point_in(0,Vector2(-35,14))
	assert(T.new().commit(h,art,legacy,"Legacy path")=="")
	assert(T.new().split(h,art,legacy,2,0.42)=="")
	assert(T.new().erase(h,art,art.document.shapes[-1],3)=="")
	var recovered=art.document.shapes[-1]
	assert(recovered.point_ids==legacy.point_ids)
	assert(recovered.curve.get_point_in(0).is_equal_approx(legacy.curve.get_point_in(0)))
	assert(recovered.curve.get_point_out(2).is_equal_approx(legacy.curve.get_point_out(2)))
	assert(H.native(w) and H.native(w) and H.native(w) and art.document.shapes[-1]==closed)
	print("PASS C01 closed contour opens and rejoins at the chosen point without duplicate segment, ID loss or fill loss")

static func verify_pin(a,b):
	assert(a.id==b.id and a.anchor==b.anchor)
	for field in ["u","left","right","alpha"]:assert(is_equal_approx(a[field],b[field]))

static func verify_material(h,art):
	var s=C.copy_shape(art.document.shapes[0])
	var c=s.curve
	var id=s.svg_id
	c.set_point_out(1,Vector2(34,-51))
	c.set_point_in(2,Vector2(-42,14))
	s.line_style={"version":1,"profile":[P.new_pin(s,1.8,Vector3(1.25,1.7,0.6))]}
	s.width_profile={s.point_ids[2]:150.0}
	var n=c.point_count
	var delta=PackedVector2Array()
	delta.resize(n)
	delta[1]=Vector2(-9,-12)
	delta[2]=Vector2(14,32)
	var handles=PackedVector2Array()
	handles.resize(n*2)
	handles[3]=Vector2(3,14)
	handles[4]=Vector2(-15,8)
	var paint={"line_style":s.line_style.duplicate(true),"width_profile":s.width_profile.duplicate(),"width":16.0,"stroke":Color("1597cf")}
	var param={"title":"C01","tracks":{id:{100:delta}},"bezier":{id:{100:handles}},"cubic_keys":{id:{100:true}},"line_keys":{id:{100:paint}}}
	var patch={"source":id,"count":n,"closed":false,"mask":"none","enabled":false,"spans":[Vector3(1.2,1.85,1)]}
	patch.additional=[patch.duplicate(true)]
	art.document=C.replace(art.document,s)
	art.parameters={"@manual":param}
	art.patch_rule=patch
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(art))
	var version=history.get_version()
	assert(Ops.cut(h,art,s,1)!="" and history.get_version()==version)
	var split=T.new()
	var t=0.36
	assert(split.split(h,art,s,1,t)=="")
	var result=art.document.shapes[0]
	var updated=art.parameters["@manual"]
	assert(updated.line_keys[id][100].line_style.profile[0].id==s.line_style.profile[0].id)
	assert(result.line_style.profile[0].anchor==result.point_ids[2])
	assert(result.line_style.profile[0].u<0.8 and art.patch_rule.additional[0].spans==art.patch_rule.spans)
	assert(art.patch_rule.spans[0].y>2 and patch.spans[0].y<2)
	var peak=0.0
	for gain in [0.0,0.13,0.42,1.0]:
		var before=posed(s,param,gain)
		var after=posed(result,updated,gain)
		for j in 121:
			var u=j/120.0
			var q=after.sample(1,u/t) if u<t else after.sample(2,(u-t)/(1-t))
			peak=maxf(peak,q.distance_to(before.sample(1,u)))
	assert(peak<0.0001)
	assert(H.native(h.edit_screen) and art.document.shapes[0].point_ids==s.point_ids and art.parameters["@manual"]==param)
	assert(H.native(h.edit_screen,true) and art.document.shapes[0]==result)
	print("PASS C01 protected path, keyed cubic insertion, profile + multi-mask remapping, 484 samples, max error ",peak)

static func posed(s,param,gain):
	var c=s.curve.duplicate()
	var id=s.svg_id
	for i in c.point_count:
		c.set_point_position(i,c.get_point_position(i)+param.tracks[id][100][i]*gain)
		c.set_point_in(i,c.get_point_in(i)+param.bezier[id][100][2*i]*gain)
		c.set_point_out(i,c.get_point_out(i)+param.bezier[id][100][2*i+1]*gain)
	return c


static func grab(h,stage):
	var tree=h.get_tree()
	if DisplayServer.get_name()=="headless":return null
	var canvas=h.edit_screen.canvas
	canvas.queue_redraw()
	await UI.frames(tree,6)
	var screen=tree.root.get_texture().get_image()
	var box=Rect2i(Vector2i(canvas.global_position)+Vector2i(44,30),Vector2i(460,205))
	var crop=screen.get_region(box)
	var ink=0
	for x in crop.get_width():
		for y in crop.get_height():
			var c=crop.get_pixel(x,y)
			if c.b>c.r+0.35 and c.g>c.r+0.2:ink+=1
	assert(ink>600,str(ink))
	if "--atelier-evidence" in OS.get_cmdline_user_args():assert(crop.save_png("res://tests/proof/C01-"+stage+".png")==OK)
	return crop

static func verify_bound(h,art):
	var first=art.document.shapes[0]
	var id=first.svg_id
	var maps={}
	for field in ["line_physics","line_maps","line_warp","line_bones"]:
		var m=T.Heat.create(first,{})
		for i in m.weights.size():m.weights[i]=0.15+0.7*i/m.weights.size()
		m.pins[m.starts[1]]=true
		if field=="line_bones":m.channels={"test":m.weights.duplicate()}
		maps[field]={id:m}
	art.effects=maps
	art.manual_value=100
	art.refresh_values()
	assert(is_equal_approx(art.styled_shape(first).width,16.0))
	var before=art.pose_curve(first)
	var count=first.curve.point_count
	var old=await grab(h,"before")
	var t=0.41
	assert(T.new().split(h,art,first,2,t)=="")
	var result=art.document.shapes[0]
	var after=art.pose_curve(result)
	assert(after.point_count==count+1)
	var error=0.0
	for i in 121:
		var u=i/120.0
		var q=after.sample(2,u/t) if u<t else after.sample(3,(u-t)/(1-t))
		error=maxf(error,q.distance_to(before.sample(2,u)))
	assert(error<0.0001)
	assert(art.parameters["@manual"].bezier_centers[id][100].size()==count+1)
	for field in maps:
		var m=art.effects[field][id]
		assert(m.count==count+1 and m.pins.has(m.starts[1]) and m.weights.size()==m.knots.size())
		if field=="line_bones":assert(m.channels.test==m.weights)
		assert(maps[field][id].count==count)
	assert(art.styled_shape(result).line_style.profile[0].anchor==result.point_ids[3])
	var after_image=await grab(h,"after")
	assert(H.native(h.edit_screen) and art.document.shapes[0]==first and art.effects==maps)
	assert(not art.parameters["@manual"].has("bezier_centers"))
	var reverted=await grab(h,"undo")
	assert(H.native(h.edit_screen,true) and art.document.shapes[0]==result)
	var reapplied=await grab(h,"redo")
	if old:
		assert(old.get_data()==reverted.get_data() and after_image.get_data()==reapplied.get_data())
	var root=EditorInterface.get_edited_scene_root()
	var file="res://tests/proof/C01Bound.tscn"
	for cycle in 2:
		var scene=PackedScene.new()
		assert(scene.pack(root)==OK and ResourceSaver.save(scene,file)==OK)
		var loaded=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
		var restored=loaded.get_node(root.get_path_to(art))
		restored.values["@manual"]=100.0
		assert(restored.pose_curve(restored.document.shapes[0]).sample(3,0.6).distance_to(after.sample(3,0.6))<0.002)
		assert(restored.effects.line_warp[id].count==count+1 and restored.styled_shape(restored.document.shapes[0]).width==16.0)
		loaded.free()
	print("PASS C01 solver path with keyed handles, style and four line maps, native Undo/Redo, double save, max cubic error ",error)
