@tool
extends RefCounted

# Every outline starts as Pen pointer input in an empty Workshop. Use the same
# document commands as the inspector for repeatable art direction and rig data.
const I=preload("edit09_check.gd")
const Rig=preload("edit10_rig_check.gd")
const UI=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const Contour=preload("res://addons/atelier/editor/contour.gd")
const Edit=preload("res://addons/atelier/editor/topology.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Controller=preload("res://addons/atelier/runtime/motion/controller.gd")
const Paint=preload("res://addons/atelier/runtime/svg_paint.gd")
const OUT="res://examples/Willow/Studio.tscn"
const INK="143f46"
static func shot(h,label):
	if DisplayServer.get_name()=="headless":return
	await UI.frames(h.get_tree(),3)
	var path=ProjectSettings.globalize_path("res://tests/proof/willow-"+label+".png")
	assert(h.get_tree().root.get_texture().get_image().save_png(path)==OK)
	print("SHOT ",label)

static func layer(h,title):
	h.workspace.run("pick")
	h.focus(h.rig.root)
	h.draw_new()
	h.edit_screen.choose("pen")
	var a=h.chosen
	assert(a==h.pen.target)
	a.name=title
	return a

static func path(h,art,title,points,stroke,width,fill="",style={}):
	var canvas=h.edit_screen.canvas
	var previous=art.document.shapes.size()
	h.pen._new()
	var xf=h.canvas_for(art)
	for i in points.size():
		var pair=points[i]
		var point=xf*pair[0]
		I.mouse(canvas,point,1,true,false,false,i==0)
		if pair.size()>1:I.motion(canvas,xf*(pair[0]+pair[1]),MOUSE_BUTTON_MASK_LEFT)
		I.mouse(canvas,xf*(pair[0]+pair[1]) if pair.size()>1 else point,1,false)
	if fill!="":I.click(canvas,xf*points[0][0])
	else:h.edit_screen.pen_finish.pressed.emit()
	assert(art.document.shapes.size()==previous+1,title+" · "+h.pen.hint.text)
	var s=Contour.copy_shape(art.document.shapes[-1])
	assert(s.closed==(fill!="") and Contour.count(s)==points.size(),title+" · "+str(s.curve.point_count))
	s.contour_name=title
	s.stroke=Color(stroke) if width>0 else Color.TRANSPARENT
	s.width=width
	s.fill=Color(fill) if fill!="" else Color.TRANSPARENT
	s.line_style=style.duplicate(true)
	var error=Edit.new().commit(h,art,s,"Ink · "+title)
	assert(error=="",str(error))
	return s

static func leaf(h,art,label,a,b,width,color):
	var axis=b-a
	var n=axis.normalized().orthogonal()
	var q=a+axis*0.49
	var s=path(h,art,label,[[a],[q+n*width,axis*0.29],[b],[q-n*width*0.65,-axis*0.3]],INK,0,color)
	return s

static func thread(h,art,label,points,color,width,tip=52.0):
	return path(h,art,label,points,color,width,"",{"version":1,"join":"round","start":{"cap":"round"},"end":{"cap":"taper","length":tip,"curve":"smooth"}})

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,15)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var c=w.canvas
	assert(root.get_child_count()==0 and w.active)
	w.create_figure.pressed.emit()
	await UI.frames(tree,4)
	var fig=h.rig.root
	var origin=Vector2(70,36)
	c.offset=origin
	c.zoom=0.90
	h.snap.magnet.button_pressed=false
	var paper=layer(h,"Paper")
	path(h,paper,"Rice paper",[[Vector2(-2,-2)],[Vector2(962,-2)],[Vector2(962,642)],[Vector2(-2,642)]],INK,0,"f7efdb")
	var sky=layer(h,"Sun")
	var r=152.0
	var center=Vector2(611,286)
	var sun=path(h,sky,"Apricot",[[center+Vector2.UP*r,Vector2.RIGHT*r*0.5523],[center+Vector2.RIGHT*r,Vector2.DOWN*r*0.5523],[center+Vector2.DOWN*r,Vector2.LEFT*r*0.5523],[center+Vector2.LEFT*r,Vector2.UP*r*0.5523]],INK,0,"ffffff")
	var paint=Paint.new()
	paint.stops=Gradient.new()
	paint.stops.colors=PackedColorArray([Color("f7bb70"),Color("e36649")])
	paint.end=Vector2.DOWN
	var warm=Contour.copy_shape(sun)
	warm.fill_gradient=paint
	assert(Edit.new().commit(h,sky,warm,"Sun gradient")=="")
	var wind=layer(h,"Breeze")
	var gust=thread(h,wind,"Gust",[[Vector2(128,372)],[Vector2(475,343),Vector2(195,-26)],[Vector2(831,326)]],"db974b",4,83)
	var dash=thread(h,wind,"Drift",[[Vector2(224,402)],[Vector2(467,372),Vector2(100,-12)],[Vector2(792,354)]],"d7954f",2.0,45)
	var mod=Contour.copy_shape(dash)
	mod.line_style.merge({"dash":12.0,"gap":7.0,"phase":3.0})
	assert(Edit.new().commit(h,wind,mod,"Dashes")=="")
	var patches=[]
	for s in [gust,mod]:
		var edge={"cap":"taper","alpha":true,"length":26.0,"curve":"smooth"}
		patches.append({"mask":sky,"rule":{"source":s.svg_id,"count":3,"closed":false,"mask":warm.svg_id,"spans":[Vector3(0,2,1)],"enabled":true,"start":edge,"end":edge}})
	var props=wind.Patch.properties(patches)
	for key in props:h.change(wind,key,wind.get(key),props[key],"Cut around sun")
	assert(wind.patch_entries().size()==2)
	await shot(h,"01-sky")
	var tree_art=layer(h,"Willow")
	var trunk=thread(h,tree_art,"Trunk",[[Vector2(97,591),Vector2(38,-88)],[Vector2(281,397),Vector2(82,-67)],[Vector2(456,258),Vector2(71,-32)],[Vector2(727,158),Vector2(45,-51)]],INK,25,120)
	var main=Contour.copy_shape(trunk)
	main.line_style.profile=[]
	for i in 3:
		main.line_style.profile.append({"id":"Trunk"+str(i),"anchor":main.point_ids[i],"u":0.0,"left":[1.45,0.72,0.44][i],"right":[1.06,0.72,0.44][i],"alpha":1.0})
	assert(Edit.new().commit(h,tree_art,main,"Variable width")=="")
	thread(h,tree_art,"Upper fork",[[Vector2(278,400)],[Vector2(346,254),Vector2(13,-67)],[Vector2(364,97)]],INK,10,109)
	thread(h,tree_art,"Lower fork",[[Vector2(211,449)],[Vector2(406,424),Vector2(74,5)],[Vector2(646,494)]],INK,11,120)
	thread(h,tree_art,"Sun fork",[[Vector2(514,233)],[Vector2(636,256),Vector2(44,23)],[Vector2(738,339)]],INK,6,79)
	thread(h,tree_art,"Twig",[[Vector2(328,301)],[Vector2(253,245),Vector2(-41,-24)],[Vector2(152,206)]],INK,5,56)
	w.choose("pick")
	h.focus(tree_art)
	w.choose("joins")
	await UI.frames(tree,5)
	var join=h.joins
	join.branch_pick.button_pressed=true
	var xf=h.canvas_for(tree_art)
	I.click(c,xf*Vector2(278,400))
	I.click(c,xf*Vector2(281,397))
	join.branch_merge.button_pressed=false
	join.branch_width.button_pressed=true
	assert(not join.branch_done.disabled,join.status.text)
	join.branch_done.pressed.emit()
	assert(tree_art.branch_rules.size()==1)
	await shot(h,"02-forks")
	var leaves=layer(h,"Canopy")
	var foliage=[
		[154,207,54,151,18,"296e67"],[195,220,107,264,16,"3d8874"],[234,235,141,136,18,"12454c"],
		[287,270,169,299,20,"195955"],[339,284,261,123,24,"275f59"],[348,228,296,73,18,"539078"],
		[355,162,416,46,19,"0e4048"],[347,252,455,108,22,"267267"],[374,310,484,178,15,"789564"],
		[453,258,574,108,16,"183f4a"],[508,236,638,73,23,"2c705e"],[594,208,718,81,18,"0d464d"],
		[644,190,813,106,21,"3d8672"],[679,181,855,184,19,"13464b"],[581,239,741,248,14,"12444a"],
		[628,253,792,303,19,"216257"],[672,278,793,390,21,"0c4247"],[612,248,689,395,17,"24665d"],
		[542,233,568,376,15,"15444a"],[452,259,423,381,18,"226050"],[273,430,250,577,17,"2e7165"],
		[324,424,354,560,19,"10464c"],[377,423,455,572,19,"539078"],[441,430,574,548,19,"2a6559"],
		[505,446,686,467,21,"13444a"],[593,470,760,537,13,"30685e"]]
	for i in foliage.size():
		var d=foliage[i]
		leaf(h,leaves,"Leaf "+str(i+1),Vector2(d[0],d[1]),Vector2(d[2],d[3]),d[4],d[5])
		if i%6==5:await UI.frames(tree,2)
	var detail=layer(h,"Veins")
	for i in [2,4,7,10,11,13,16,19,21,24]:
		var d=foliage[i]
		var a=Vector2(d[0],d[1])
		var b=Vector2(d[2],d[3])
		thread(h,detail,"Glint "+str(i),[[a],[a.lerp(b,0.5)+(b-a).normalized().orthogonal()*3,(b-a)*0.34],[a.lerp(b,0.92)]],"e7c982",2.4,67)
	var silk=layer(h,"Silk")
	var loose=thread(h,silk,"Elastic",[[Vector2(643,490)],[Vector2(714,509),Vector2(43,10)],[Vector2(836,474)]],"b54536",6,77)
	var seal=leaf(h,silk,"Soft leaf",Vector2(800,466),Vector2(892,402),17.0,"bb5036")
	var accent=thread(h,silk,"Plain",[[Vector2(822,450)],[Vector2(878,413)]],"ffdf9a",2,36)
	w.choose("nodes")
	await UI.frames(tree,6)
	assert(silk.document.shapes.size()==3)
	await shot(h,"03-ink")
	var layers=h.workspace.layers
	layers.refresh()
	assert(layers.ink_rows.paths[silk].size()==3)
	for s in [loose,seal]:
		layers.ink_rows.activate(layers,layers.ink_rows.paths[silk][s.svg_id],11)
		await UI.frames(tree,3)
		var ctx=h.effect_context
		assert(ctx.art==silk and ctx.shape==s,"Active contour did not reach Effects")
		ctx.actions.soft.pressed.emit()
		await UI.frames(tree,3)
		var inf=h.influences
		assert(inf.art==silk and inf.shape==s,"Soft path selection")
		inf.soft.preset(inf,1 if s.closed else 2)
		inf.soft.gravity.value=0.0
		inf.soft.apply(inf)
		inf.soft.stop()
		w.choose("pick")
		h.focus(silk)
		w.choose("nodes")
		await UI.frames(tree,4)
	assert(silk.soft_settings.has(loose.svg_id) and silk.soft_settings.has(seal.svg_id) and not silk.soft_settings.has(accent.svg_id))
	var map=Heat.create(loose,{})
	map.weights.fill(1.0)
	map.pins[0]=true
	var fx={"line_physics":{loose.svg_id:map},"line_split":{loose.svg_id:true}}
	h.change(silk,"effects",silk.effects,fx,"Pin silk")
	print("PASS Q06 three contours on one Ink, isolated Soft path and Soft boundary, plain neighbor untouched")
	w.choose("pick")
	h.focus(tree_art)
	w.modes.chain.pressed.emit()
	Rig.drag(h,Vector2(97,591),Vector2(281,397))
	Rig.click(h,Vector2(456,258))
	Rig.key(c,KEY_ENTER)
	assert(h.rig.bones().size()==2)
	var bone=h.rig.bones()[1]
	for a in [tree_art,leaves,detail]:
		w.choose("pick")
		h.focus(a)
		w.modes.bind.pressed.emit()
		Rig.click(h,Rig.middle(h.rig,bone))
		assert(a.driver==bone,"Bone bind "+str(a.name))
	w.choose("pick")
	await shot(h,"04-rig")
	var axis=Param.Shared.new()
	axis.name="Wind"
	axis.parameter_title="Wind"
	axis.domain=[0.0,0.0,100.0]
	axis.set_meta(Param.ID,"wind-axis")
	h.add_tree(fig,axis,"Wind")
	h.focus(tree_art)
	w.choose("nodes")
	assert(h.picking.select_path_targets([h.picking.path_ref([tree_art,0])]))
	assert(h.picking.path_primary().art==tree_art and h.picking.path_primary().index==0)
	await UI.frames(tree,4)
	var lk=h.line_keys
	var ui=h.line_style
	ui.open()
	ui.show_page(3)
	await UI.frames(tree,6)
	assert(lk.ready and ui.panel.visible)
	lk.refresh()
	var count=lk.picker.item_count
	for i in count:
		if lk.picker.get_item_metadata(i)=="wind-axis":lk.picker.select(i)
	assert(lk.token()=="wind-axis" and lk.art==tree_art and lk.path==main.svg_id)
	lk.move(100)
	ui.record()
	assert(lk.arm.button_pressed,lk.note.text)
	ui.show_page(0)
	ui.fields.width.value=31
	ui.marker_list.select(1)
	ui.marker_list.item_selected.emit(1)
	ui.fields.left.value=155
	ui.fields.alpha.value=36
	ui.change("stroke",Color("277c69"))
	await shot(h,"04b-key")
	lk.arm.button_pressed=false
	var fx_before=tree_art.effects.duplicate(true)
	var off=fx_before.duplicate(true)
	off.rules={main.svg_id:{"wind-axis":{"enabled":false}}}
	h.change(tree_art,"effects",fx_before,off,"Mute style")
	tree_art.refresh_values()
	assert(tree_art.line_material(main).width==25)
	assert(lk.record(tree_art,main)=="")
	assert(lk.display(tree_art,main).width==31)
	assert(is_equal_approx(lk.display(tree_art,main).line_style.profile[1].alpha,0.36))
	h.change(tree_art,"effects",off,fx_before,"Unmute style")
	print("PASS Q09 rearming a muted key preserves authored paint")
	lk.move(50)
	tree_art.refresh_values()
	var mid=tree_art.styled_shape(main)
	assert(is_equal_approx(mid.width,28.0) and is_equal_approx(mid.line_style.profile[1].alpha,0.68))
	assert(main.width==25 and main.line_style.profile[1].alpha==1.0)
	lk.move(0)
	lk.arm.button_pressed=false
	ui.hide()
	var delta={3:Vector2(37,23)}
	var p=tree_art.PoseTangents.write(tree_art,main,"wind-axis",roundi(100.0/axis.increment()),delta,{})
	h.change(tree_art,"parameters",tree_art.parameters,p,"Keyed tip")
	var edited=Contour.copy_shape(main)
	edited.curve.set_point_position(2,Vector2(454,259))
	assert(Edit.new().commit(h,tree_art,edited,"Adjust animated tip")=="")
	assert(tree_art.parameters["wind-axis"].line_keys.has(main.svg_id))
	assert(History.native(w) and History.native(w,true))
	print("PASS Q09 shared parameter interpolates asymmetrical width and alpha, rest unchanged, edit after key survives Undo/Redo")
	var m=Controller.new()
	m.name="AtelierMotion"
	h.add_tree(fig,m,"Clip")
	var channels=[{"kind":"parameter","path":"Wind","label":"Wind","keys":{0.0:0.0,1.5:100.0,3.0:0.0}}]
	m.clips={"Willow":{"duration":3.0,"fps":24.0,"frames":72,"channels":channels,"tracks":{},"actions":{"Gust":{"lo":0.0,"hi":1.0,"start":0.0,"end":3.0,"links":["node:Wind:parameter"]}}}}
	m.autoplay="Willow"
	w.choose("pick")
	h.focus(tree_art)
	w.choose("clips")
	await UI.frames(tree,10)
	assert(w.motion_visible())
	EditorInterface.save_scene_as(OUT,false)
	await UI.frames(tree,10)
	assert(w.motion_visible(),"Motion left on save")
	assert(ResourceLoader.exists(OUT))
	await shot(h,"05-motion")
	print("PASS Q10 Willow scene built from empty Workshop, 2 bones, soft contours, 2 AutoPatch cuts, animated ink, saved while Motion stayed visible")
	tree.quit()
