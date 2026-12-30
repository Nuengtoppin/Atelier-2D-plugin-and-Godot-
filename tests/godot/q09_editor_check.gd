@tool
extends RefCounted

# A real two-channel clip from an empty Workshop. Keep source, template and
# runtime actor separate to exercise the editor's actual document boundaries.
const UI=preload("xy_pin_check.gd")
const Buttons=preload("edit20_palette_check.gd")
const Menus=preload("behavior_preset_editor_check.gd")
const Locale=preload("res://addons/atelier/editor/localization.gd")
const Param=preload("res://addons/atelier/runtime/parameter.gd")
const OUT="res://tests/proof/Q09Wave.tscn"
const FIGURE="res://tests/proof/Q09Figure.tscn"
const ACTOR="res://tests/proof/Q09Actor.tscn"
const INDEX="res://tests/proof/Q09-index.bin"
const SHIFT=Vector2(70,-85)
const COLOR=Color("008b90")
const WIDTH=14.0
const PEAK=32.0

static func shot(tree,tag):
	if DisplayServer.get_name()=="headless":return
	await UI.frames(tree,3)
	await RenderingServer.frame_post_draw
	assert(tree.root.get_texture().get_image().save_png("res://tests/proof/Q09-"+tag+".png")==OK)

static func shape_key(h,art,pair,id):
	var tree=h.get_tree()
	pair.widgets[id].menu.index_pressed.emit(1)
	await UI.frames(tree)
	var g=h.group_keys
	assert(g.active and g.bone==pair.items[id].axes[0])
	g.set_pose(100)
	await UI.frames(tree,4)
	var shape=art.document.shapes[0]
	var xf=g.xf(art,shape)
	var at=h.edit_screen.canvas.global_position+xf*shape.curve.get_point_position(2)
	UI.drag(tree,at,at+xf.basis_xform(SHIFT))
	assert(g.pending(),g.notice)
	assert(g.commit(),g.notice)
	g.set_pose(0)
	g.finish()
	h.workspace.run("pick")
	h.focus(art)
	await UI.frames(tree)
	print("PASS Q09 X records a tip drag on the Pen shape and returns to neutral")

static func style_key(h,art,y):
	var tree=h.get_tree()
	var w=h.edit_screen
	await Buttons.click_button(tree,w.modes.nodes,w.palette_scroll)
	assert(h.picking.select_path_targets([h.picking.path_ref([art,0])]))
	assert(h.picking.path_primary().art==art and h.picking.path_primary().index==0)
	var line=h.line_style
	line.open()
	line.show_page(3)
	await UI.frames(tree)
	var keys=h.line_keys
	keys.refresh()
	for i in keys.picker.item_count:
		if keys.picker.get_item_metadata(i)==y.get_meta(Param.ID):
			keys.picker.select(i)
			keys.picker.item_selected.emit(i)
	assert(keys.source()==y)
	keys.value.value=100
	line.record()
	assert(keys.arm.button_pressed,keys.note.text)
	line.show_page(0)
	line.fields.width.value=PEAK
	line.show_page(2)
	var color=COLOR
	color.a=0.4
	line.change("stroke",color)
	await UI.frames(tree)
	var s=art.document.shapes[0]
	assert(s.width==WIDTH and s.stroke.a==1.0)
	var display=keys.display(art,s)
	assert(display.width==PEAK and is_equal_approx(display.stroke.a,0.4),str([display.width,display.stroke,keys.note.text]))
	await shot(tree,"style")
	keys.arm.button_pressed=false
	keys.move(0)
	line.hide()
	w.choose("pick")
	h.focus(art)
	await UI.frames(tree)
	print("PASS Q09 Y keys stroke width and alpha without altering the source style")

static func assert_pose(art,x,y):
	art.refresh_values()
	var s=art.document.shapes[0]
	var m=art.styled_shape(s)
	var delta=art.anchors(s)[2]-s.curve.get_point_position(2)
	assert(delta.distance_to(SHIFT*x)<0.02,str([delta,x]))
	assert(is_equal_approx(m.width,lerpf(WIDTH,PEAK,y)) and is_equal_approx(m.stroke.a,lerpf(1.0,0.4,y)),str([m.width,m.stroke,y]))

static func signature(fig,neutral=true):
	var art=fig.get_node("Wave")
	var s=art.document.shapes[0]
	var xy=fig.get_meta("atelier_xy_controls")
	assert(xy.size()==1)
	var pair=xy.values()[0]
	var x=Param.find_source(fig,pair.x)
	var y=Param.find_source(fig,pair.y)
	assert(x and y and x!=y)
	if neutral:assert(x.value==0 and y.value==0)
	var clip=fig.get_node("AtelierMotion").clips.Tide
	assert(clip.channels.size()==2 and clip.actions.surge.links.size()==2)
	var positions=art.parameters[pair.x].tracks[s.svg_id]
	var styles=art.parameters[pair.y].line_keys[s.svg_id]
	assert(positions.size()>0 and styles.size()==1)
	var key=styles.values()[0]
	assert(key.width==PEAK and is_equal_approx(key.stroke.a,0.4))
	assert(s.width==WIDTH and s.stroke.a==1.0)
	return [xy,s.svg_id,s.point_ids,positions,styles.keys(),clip,s.curve.get_point_position(2),s.curve.get_point_in(1),s.curve.get_point_out(1),key.stroke,key.width].duplicate(true)

static func scroll(tree,h):
	var lane=h.clips.lane
	var left=lane.global_position.x+lane.left()
	var names=lane.rows.map(func(row):return row.label)
	var x=lane.xpos(1.0)
	await shot(tree,"before-scroll")
	assert(names.size()>=2 and names[0]!="")
	for i in 4:
		var wheel=InputEventMouseButton.new()
		wheel.position=lane.global_position+Vector2(lane.xpos(1.35),lane.center_y(0))
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP
		wheel.pressed=true
		wheel.ctrl_pressed=i<3
		wheel.shift_pressed=i==3
		tree.root.push_input(wheel,true)
		await tree.process_frame
	assert(lane.time_zoom>1 and lane.time_start>0 and absf(lane.xpos(1.0)-x)>1)
	assert(left==lane.global_position.x+lane.left() and h.workspace.bottom_view.scroll_horizontal==0)
	assert(names==lane.rows.map(func(row):return row.label))
	print("PASS Q09 horizontal timeline zoom and pan keep both track names fixed")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,45)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,15)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var d=h.workspace.desk
	var pair=d.pairs
	var clips=h.clips
	var example=root.scene_file_path=="res://examples/Wave/Figure.tscn"
	if root.scene_file_path==OUT or example:
		var figure=root if example else root.get_node("Figure")
		var before=signature(figure)
		if not example:
			var file=FileAccess.open(INDEX,FileAccess.READ)
			assert(before==file.get_var())
			print("PASS Q09 fresh editor process restores shape ID, XY IDs, geometry, paint keys and action")
		var drawing=figure.get_node("Wave")
		h.focus(drawing)
		await UI.frames(tree)
		assert(clips.open_timeline())
		await UI.frames(tree)
		clips.seek(1.0)
		assert_pose(drawing,1,1)
		await shot(tree,"pair-source" if example else "reopen")
		clips.exit_timeline()
		await UI.frames(tree)
		assert_pose(drawing,0,0)
		if example:
			d.show_dock()
			await UI.frames(tree)
			assert(pair.items.size()==1 and signature(figure)==before)
			print("PASS Q09 packaged Wave source opens in Edit with XY and Tide, peak and neutral intact")
			tree.quit()
			return
		h.focus(figure)
		await UI.frames(tree)
		var library=h.workspace.library
		library.begin_save()
		assert(library.save_dialog.visible)
		library.save_dialog.hide()
		assert(library.save_selected(FIGURE))
		var error=clips.game.Builder.build(FIGURE,"Tide",ACTOR)
		assert(error=="",str(error))
		print("PASS Q09 saved Figure template builds a linked Live Actor")
		tree.quit()
		return
	assert(root.scene_file_path=="res://Workshop.tscn" and root.get_child_count()==0)
	w.create_figure.pressed.emit()
	await UI.frames(tree)
	var fig=h.rig.root
	await Buttons.click_button(tree,w.modes.pen,w.palette_scroll)
	var art=h.chosen
	assert(art==h.pen.target)
	# The authored Wave deliberately carries its middle tangent into the next
	# segment. Select this through the same Pen modifier UI as CurveUX.
	await preload("curve_ux_check.gd").continuation(tree,w,true)
	art.name="Wave"
	h.snap.magnet.button_pressed=false
	var canvas=w.canvas
	canvas.zoom=1.0
	canvas.offset=Vector2(70,50)
	var xf=h.canvas_for(art)
	var points=[Vector2(165,360),Vector2(420,230),Vector2(710,328)]
	for i in points.size():
		var p=canvas.global_position+xf*points[i]
		if i==1:UI.drag(tree,p,p+Vector2(120,-15))
		else:UI.click(tree,p)
		await UI.frames(tree,2)
	await Buttons.click_button(tree,w.pen_finish)
	await Buttons.click_button(tree,w.modes.pick,w.palette_scroll)
	assert(art.document.shapes.size()==1)
	var s=art.document.shapes[0]
	assert(s.curve.point_count==3 and not s.closed and s.curve.get_point_out(1).length()>50)
	assert(h.picking.select_path_targets([h.picking.path_ref([art,0])]))
	assert(h.picking.path_primary().art==art and h.picking.path_primary().index==0)
	await UI.frames(tree)
	h.pen.width.value=WIDTH
	h.pen.stroke.color=COLOR
	h.pen.stroke.color_changed.emit(COLOR)
	await UI.frames(tree)
	assert(art.document.shapes[0].width==WIDTH)
	EditorInterface.save_scene_as(OUT,false)
	await UI.frames(tree,12)
	d.show_dock()
	await UI.frames(tree)
	await Buttons.click_button(tree,pair.create_button)
	var dialog=pair.dialog
	assert(dialog.visible and dialog.assign.button_pressed)
	dialog.title_edit.text="Wave"
	for i in 6:dialog.ranges[i].value=[0,0,100,0,0,100][i]
	dialog.confirmed.emit()
	await UI.frames(tree)
	assert(pair.items.size()==1)
	var id=pair.items.keys()[0]
	var axes=pair.items[id].axes
	await shape_key(h,art,pair,id)
	await style_key(h,art,axes[1])
	d.show_dock()
	await UI.frames(tree)
	pair.widgets[id].pin.pressed.emit()
	await UI.frames(tree)
	var pad=d.xy_pins[id]
	assert(pad.visible)
	UI.click(tree,pad.global_position+pad.screen(Vector2(100,0)))
	assert_pose(art,1,0)
	UI.click(tree,pad.global_position+pad.screen(Vector2(0,100)))
	assert_pose(art,0,1)
	pair.command(3,id)
	assert_pose(art,0,0)
	print("PASS Q09 independent XY axes isolate endpoint movement from animated paint")
	pair.widgets[id].key.pressed.emit()
	await UI.frames(tree)
	assert(w.motion_visible())
	clips.title.text="Tide"
	clips.length.value=2
	clips.fps.value=24
	clips.create()
	clips.seek(0)
	await UI.frames(tree)
	pair.all_keys.pressed.emit()
	await UI.frames(tree)
	clips.seek(1.0)
	await UI.frames(tree)
	UI.drag(tree,pad.global_position+pad.screen(Vector2.ZERO),pad.global_position+pad.screen(Vector2(100,100)))
	await UI.frames(tree)
	assert(pair.value(axes)==Vector2(100,100),str(pair.value(axes)))
	pair.widgets[id].key.pressed.emit()
	await UI.frames(tree)
	clips.seek(2.0)
	await UI.frames(tree)
	UI.click(tree,pad.global_position+pad.screen(Vector2.ZERO))
	pair.widgets[id].key.pressed.emit()
	await UI.frames(tree)
	assert(clips.motor.clips.Tide.channels.size()==2)
	for row in clips.motor.clips.Tide.channels:assert(row["keys"].size()==3)
	var game=clips.game
	game.show_game()
	await UI.frames(tree)
	game.alias_box.text="surge"
	for box in game.choices.get_children():box.button_pressed=true
	await Menus.activate(tree,game,Locale.t("Записать действие"))
	assert(game.current_id=="surge",game.feedback.text)
	game.hide()
	await UI.frames(tree)
	clips.seek(0.5)
	await UI.frames(tree)
	assert_pose(art,0.5,0.5)
	await scroll(tree,h)
	var authored=signature(fig,false)
	await shot(tree,"motion")
	canvas.grab_focus()
	# Native Save asks the dummy renderer for a scene thumbnail, which
	# headless cannot supply. Exercise Ctrl+S on the graphical editor.
	var headless=DisplayServer.get_name()=="headless"
	if headless:EditorInterface.save_scene_as(OUT,false)
	else:
		for down in [true,false]:
			var key=InputEventKey.new()
			key.keycode=KEY_S
			key.physical_keycode=KEY_S
			key.ctrl_pressed=true
			key.pressed=down
			tree.root.push_input(key,true)
			await tree.process_frame
	await UI.frames(tree,20)
	assert(w.motion_visible() and is_equal_approx(clips.seconds.value,0.5))
	assert_pose(art,0.5,0.5)
	var saved=ResourceLoader.load(OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(saved.has_node("Figure/AtelierMotion"),"Ctrl+S did not write the clip")
	var saved_index=signature(saved.get_node("Figure"))
	saved.free()
	assert(saved_index==authored,"Disk values must match the authored document")
	var file=FileAccess.open(INDEX,FileAccess.WRITE)
	file.store_var(authored)
	file.close()
	await shot(tree,"save")
	print("PASS Q09 ","Save As" if headless else "Ctrl+S"," writes the neutral base and action, keeps Motion and the halfway preview")
	tree.quit()
