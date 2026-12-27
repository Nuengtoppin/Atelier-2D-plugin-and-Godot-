@tool
extends RefCounted

const UI=preload("xy_pin_check.gd")
const Buttons=preload("motion_exit_check.gd")
const History=preload("native_history_check_helper.gd")
const Live=preload("live_ink_check.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Topology=preload("res://addons/atelier/editor/topology.gd")
const RESULT="res://tests/proof/WholePath.tscn"

static func move(tree,p,previous):
	var e=InputEventMouseMotion.new()
	e.position=p
	e.global_position=p
	e.relative=p-previous
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(e,true)

static func escape(tree):
	for down in [true,false]:
		var key=InputEventKey.new()
		key.keycode=KEY_ESCAPE
		key.pressed=down
		tree.root.push_input(key,true)

static func scroll_to(tree,c):
	var p=c.get_parent()
	while p:
		if p is ScrollContainer:p.ensure_control_visible(c)
		p=p.get_parent()
	await UI.frames(tree,5)
	assert(c.is_visible_in_tree() and c.get_global_rect().size.x>12)
	assert(Rect2(Vector2.ZERO,tree.root.size).has_point(c.get_global_rect().get_center()),str(c.get_global_rect()))

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	var scene=EditorInterface.get_edited_scene_root()
	var silk=scene.get_node("Figure/Silk")
	var line=silk.document.shapes[0]
	var leaf=silk.document.shapes[1]
	var id=line.svg_id
	var initial=silk.effects.duplicate(true)
	var material=silk.soft_settings.duplicate(true)
	var saved=initial.line_physics[id]
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,48)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var w=h.edit_screen
	var f=h.influences
	var ctx=h.effect_context
	var c=w.canvas
	w.choose("pick")
	h.focus(silk)
	w.choose("nodes")
	ctx.show()
	await UI.frames(tree,8)
	c.zoom=0.82
	c.offset=Vector2(45,12)
	var at=c.global_position+h.canvas_for(silk)*line.curve.get_point_position(1)
	UI.click(tree,at)
	await UI.frames(tree,6)
	assert(ctx.art==silk and ctx.shape==line)
	var idx=ctx.data.find_custom(func(r):return r.action=="soft")
	assert(idx>=0)
	ctx.effects.entries[idx].select(0)
	await UI.frames(tree,5)
	await Buttons.click(tree,ctx.effects.edit)
	assert(f.shape==line and f.soft.active.button_pressed and f.writable())
	var bar=f.soft.level
	assert(bar.is_visible_in_tree() and not bar.whole.button_pressed)
	assert(silk.effects==initial)
	await Buttons.click(tree,bar.whole)
	assert(bar.slider.is_visible_in_tree() and bar.whole.button_pressed and bar.slider.value==100)
	assert(silk.effects.line_physics[id].weights==saved.weights)
	await Buttons.click(tree,bar.cold)
	var body=silk.body_for(line)
	assert(body.mobility[0]==0 and is_equal_approx(body.mobility[-1],0.12))
	assert(Heat.weight(Heat.get_map(silk,line,"physics"),2)==0)
	assert(History.native(w))
	await UI.frames(tree,8)
	assert(bar.slider.value==100 and is_equal_approx(silk.body_for(line).mobility[-1],1))
	assert(History.native(w,true))
	await UI.frames(tree,8)
	assert(bar.slider.value==0)
	await Buttons.click(tree,bar.hot)
	assert(silk.body_for(line).mobility[0]==0 and is_equal_approx(silk.body_for(line).mobility[-1],1))
	assert(silk.soft_settings==material and not Heat.get_map(silk,leaf,"physics"))
	print("PASS whole path from Willow canvas, Effects > Edit, Cold/Hot, pin, neighboring leaf and native history")
	await scroll_to(tree,bar.slider)
	var version=undo.get_version()
	var before=silk.effects.duplicate(true)
	var rect=bar.slider.get_global_rect()
	var start=Vector2(rect.end.x-3,rect.get_center().y)
	var finish=Vector2(rect.position.x+rect.size.x*0.36,start.y)
	UI.mouse(tree,start,true)
	for j in 12:
		move(tree,start.lerp(finish,(j+1)/12.0),start.lerp(finish,j/12.0))
		await tree.process_frame
	assert(silk.effects==before and undo.get_version()==version and silk.line_preview.get("whole_path",false))
	assert(silk.line_preview.path_value>0.25 and silk.line_preview.path_value<0.44,str(bar.slider.value))
	var v=silk.line_preview.path_value
	assert(is_equal_approx(silk.body_for(line).mobility[-1],0.12+v*0.88))
	UI.mouse(tree,finish,false)
	await UI.frames(tree,8)
	assert(silk.line_preview.is_empty() and is_equal_approx(silk.effects.line_physics[id].path_value,v))
	assert(History.native(w))
	await UI.frames(tree,6)
	assert(silk.effects==before and undo.get_version()==version)
	assert(History.native(w,true))
	await UI.frames(tree,6)
	assert(is_equal_approx(silk.effects.line_physics[id].path_value,v))
	before=silk.effects.duplicate(true)
	version=undo.get_version()
	UI.mouse(tree,finish,true)
	move(tree,start,finish)
	assert(silk.line_preview and f.heat.drag.has("level"))
	escape(tree)
	await UI.frames(tree,2)
	move(tree,start.lerp(finish,0.5),start)
	UI.mouse(tree,finish,false)
	await UI.frames(tree,8)
	assert(not silk.line_preview and not f.heat.drag and silk.effects==before and undo.get_version()==version)
	assert(roundi(bar.slider.value)==roundi(v*100),str(bar.slider.value))
	print("PASS whole path live slider, 12 motion events, one Undo, Redo and Escape rollback")
	UI.mouse(tree,finish,true)
	move(tree,start,finish)
	assert(silk.line_preview)
	silk.set_meta("_edit_lock_",true)
	UI.mouse(tree,start,false)
	await UI.frames(tree,4)
	assert(not silk.line_preview and not f.heat.drag and silk.effects==before and undo.get_version()==version)
	silk.remove_meta("_edit_lock_")
	f.refresh()
	await UI.frames(tree,6)
	await Live.shot(h,"temperature")
	await Buttons.click(tree,f.soft.pin)
	assert(f.heat.pin_only and f.heat.button.button_pressed and f.heat.level.whole.button_pressed)
	var mid_pin=c.global_position+f.heat.geometry(f,f.heat.profile(f)).samples[saved.starts[1]]
	UI.click(tree,mid_pin)
	await UI.frames(tree,6)
	var pinned=Heat.get_map(silk,line,"physics")
	assert(pinned.whole_path and pinned.pins.size()==2 and pinned.pins.has(saved.starts[1]) and pinned.weights==saved.weights)
	assert(History.native(w))
	await UI.frames(tree,6)
	assert(silk.effects==before)
	await Buttons.click(tree,h.workspace.desk.part[3])
	assert(f.shape==line and bar.whole.button_pressed)
	print("PASS whole path lock during live slider aborts and pin gesture preserves scalar, local values and Undo")
	await Buttons.click(tree,f.soft.paint)
	assert(f.heat.button.button_pressed and f.heat.channel=="physics")
	assert(not silk.effects.line_physics[id].whole_path and silk.effects.line_physics[id].weights==saved.weights)
	f.heat.mode.select(1)
	f.heat.radius.value=28
	f.heat.power.value=75
	var g=f.heat.geometry(f,f.heat.profile(f))
	var mid=c.global_position+g.samples[saved.starts[1]]
	UI.drag(tree,mid,mid+Vector2(7,0))
	await UI.frames(tree,5)
	var local=silk.effects.line_physics[id].duplicate(true)
	assert(local.weights!=saved.weights and local.pins==saved.pins)
	await Buttons.click(tree,f.heat.level.whole)
	assert(is_equal_approx(silk.effects.line_physics[id].path_value,v) and silk.effects.line_physics[id].whole_path)
	assert(silk.effects.line_physics[id].weights==local.weights)
	await Buttons.click(tree,f.heat.level.whole)
	assert(silk.effects.line_physics[id]==local)
	assert(Heat.weight(Heat.get_map(silk,line,"physics"),1)<0.6,str(Heat.weight(Heat.get_map(silk,line,"physics"),1)))
	await Buttons.click(tree,f.heat.level.whole)
	print("PASS whole path brush restore, local repaint, remembered value and pins")
	for ch in [0,2]:
		f.heat.target.select(ch)
		f.heat.target.item_selected.emit(ch)
		await UI.frames(tree,6)
		var key=f.heat.channel
		assert(key==("seam" if ch==0 else "warp"))
		await Buttons.click(tree,f.heat.level.whole)
		assert(Heat.weight(Heat.get_map(silk,line,key),1)==(0.5 if ch==0 else 1.0))
		await Buttons.click(tree,f.heat.level.cold)
		version=undo.get_version()
		await Buttons.click(tree,f.heat.level.cold)
		assert(undo.get_version()==version)
		assert(Heat.weight(Heat.get_map(silk,line,key),1)==0)
		assert(Heat.weight(Heat.get_map(silk,line,key),0,0)==1)
		assert(is_equal_approx(Heat.weight(Heat.get_map(silk,line,"physics"),2),v))
		assert(History.native(w))
		await UI.frames(tree,5)
		assert(History.native(w))
		await UI.frames(tree,5)
		assert(not Heat.get_map(silk,line,key) and is_equal_approx(Heat.weight(Heat.get_map(silk,line,"physics"),2),v))
	print("PASS independent seam and warp sliders, anchor override, two Undos per two commands")
	await Buttons.click(tree,h.workspace.desk.part[3])
	f.shapes.select(1)
	f.shapes.item_selected.emit(1)
	await UI.frames(tree,5)
	assert(f.shape==leaf and leaf.closed and bar.whole.button_pressed)
	await Buttons.click(tree,bar.cold)
	assert(silk.body_for(leaf).mobility[0]>0 and silk.body_for(leaf).rods.is_empty())
	assert(Heat.get_map(silk,leaf,"physics").path_value==0 and silk.effects.line_physics[id].weights==local.weights)
	tree.root.size=Vector2i(1280,820)
	await UI.frames(tree,12)
	await Buttons.click(tree,bar.hot)
	assert(Heat.get_map(silk,leaf,"physics").path_value==1)
	print("PASS closed leaf at ",tree.root.size," and path-specific selection")
	await Live.shot(h,"temperature-narrow")
	tree.root.size=Vector2i(1920,1080)
	f.shapes.select(0)
	f.shapes.item_selected.emit(0)
	await UI.frames(tree,8)
	assert(f.shape==line)
	await Buttons.click(tree,f.soft.grab)
	body=silk.body_for(line)
	var p=c.global_position+f.xf()*body.p[-1]
	UI.mouse(tree,p,true)
	assert(body.held>=0)
	move(tree,p-Vector2(12,54),p)
	await UI.frames(tree,12)
	assert(body.p[-1].distance_to(body.rest[-1])>5)
	UI.mouse(tree,p-Vector2(12,54),false)
	assert(body.held==-1 and body.mobility[0]==0)
	w.choose("pick")
	# Also exercise a pre-split 0.20 document whose physics still reads the seam map.
	var legacy=silk.effects.duplicate(true)
	legacy.line_maps={id:local.duplicate(true)}
	legacy.line_maps[id].erase("whole_path")
	legacy.line_maps[id].erase("path_value")
	legacy.line_split.erase(id)
	legacy.line_physics.erase(id)
	var restored=silk.effects
	silk.effects=legacy
	var seam_weights=legacy.line_maps[id].weights.duplicate()
	assert(Heat.get_map(silk,line,"physics").weights==seam_weights)
	var separated=legacy.duplicate(true)
	f.heat.separate(separated,id)
	separated.line_physics[id].whole_path=true
	separated.line_physics[id].path_value=0.25
	silk.effects=separated
	assert(Heat.weight(Heat.get_map(silk,line,"physics"),2)==0.25)
	assert(Heat.weight(Heat.get_map(silk,line,"seam"),2)==1 and Heat.get_map(silk,line,"seam").weights==seam_weights)
	silk.effects=restored
	var t=Topology.new()
	var split=t.subdivide(line,0,0.5)
	assert(not split is String)
	var mapped=t.transfer_map(silk.effects.line_physics[id],split)
	assert(mapped.whole_path and is_equal_approx(mapped.path_value,v) and mapped.pins.has(0))
	assert(mapped.weights.has(1) and mapped.weights!=saved.weights)
	EditorInterface.save_scene_as(RESULT,false)
	var copy=ResourceLoader.load(RESULT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var reopened=copy.get_node("Figure/Silk")
	var data=reopened.effects.line_physics[id]
	assert(data.whole_path and is_equal_approx(data.path_value,v) and data.pins==saved.pins)
	assert(data.weights.size()==local.weights.size())
	for i in data.weights.size():assert(absf(data.weights[i]-local.weights[i])<0.00001)
	assert(not reopened.bodies and not reopened.line_preview and reopened.document.shapes[0].point_ids==line.point_ids)
	copy.free()
	print("PASS edited line drag, node remap, scene save and independent reopen without simulation state")
	tree.quit()
