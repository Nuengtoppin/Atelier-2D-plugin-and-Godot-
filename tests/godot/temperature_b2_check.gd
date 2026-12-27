@tool
extends RefCounted
const I=preload("edit09_check.gd")
const UI=preload("edit20_palette_check.gd")
const D=preload("edit12_deform_check.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")
const Probe=preload("temperature_b2_runtime.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await UI.frames(tree,60)
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and not scene.get_child_count())
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,22)
	var w=h.edit_screen
	var canvas=w.canvas
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	w.create_figure.pressed.emit()
	var fig=h.rig.root
	var ctx=h.effect_context
	var f=h.influences
	var lines=[]
	for i in 4:
		w.choose("pick")
		h.focus(fig)
		w.draw_buttons.line.pressed.emit()
		var a=h.chosen
		for x in [185,315,445]:I.click(canvas,h.canvas_for(fig)*Vector2(x,140+i*90))
		w.pen_finish.pressed.emit()
		w.choose("pick")
		h.focus(a)
		await UI.frames(tree,3)
		ctx.show()
		ctx.assignment_toggle.button_pressed=true
		ctx.actions.soft.pressed.emit()
		await UI.frames(tree,3)
		assert(f.art==a and w.mode=="fx")
		f.soft.active.button_pressed=true
		var s=a.document.shapes[0]
		assert(not s.closed and not f.soft.cold.disabled)
		f.soft.cold.button_pressed=true
		# Synthetic independent map fixture. These are inactive metadata
		# without a rig. Actual bone strokes are covered by Edit13Links.
		var saved={}
		if i==0:
			for channel in ["seam","bones","warp"]:
				var data=Heat.create(s,{})
				data.weights.fill(0.75)
				if channel=="bones":
					data.channels={"A":data.weights.duplicate(),"B":data.weights.duplicate()}
					data.channels.B.fill(0.25)
				saved[Heat.storage(channel)]={s.svg_id:data}
			saved.line_split={s.svg_id:true}
			h.change(a,"effects",a.effects,saved.duplicate(true),"QA existing independent maps")
		if i==1:
			ctx.refresh()
			ctx.actions.physics.pressed.emit()
			assert(f.heat.channel=="physics" and f.heat.button.button_pressed)
			f.heat.mode.select(1)
		else:f.soft.paint.pressed.emit()
		var heat=f.heat
		assert(heat.channel=="physics" and heat.mode.selected==1 and heat.button.button_pressed)
		var g=heat.geometry(f,heat.profile(f))
		var start=g.samples[0]
		var end=g.samples[-1]
		heat.radius.value=20
		heat.power.value=100
		if i==0:
			I.mouse(canvas,start,1,true)
			I.motion(canvas,start.lerp(end,0.45),1)
			assert(a.line_preview and a.body_for(s).rods.size()==1)
			preload("edit10_rig_check.gd").key(canvas,KEY_ESCAPE)
			assert(a.line_preview.is_empty() and not a.effects.has("line_physics") and a.body_for(s).rods.is_empty())
			if not heat.button.button_pressed:heat.button.button_pressed=true
		D.drag(canvas,start,start.lerp(end,0.45))
		var map=Heat.get_map(a,s,"physics")
		assert(map.weights[0]==0 and map.weights[-1]>0.4)
		for key in saved:assert(a.effects[key]==saved[key])
		var body=a.body_for(s)
		assert(body.rods.size()==1 and body.mobility[0]>0)
		if i==0:
			undo.undo()
			assert(Heat.get_map(a,s,"physics").is_empty())
			undo.redo()
			assert(a.body_for(s).rods.size()==1)
			h.workspace.desk.change_part(3)
			f.soft.cold.button_pressed=false
			assert(a.body_for(s).rods.is_empty() and is_equal_approx(a.body_for(s).mobility[0],0.12))
			f.soft.cold.button_pressed=true
			f.soft.grab.button_pressed=true
			body=a.body_for(s)
			var p=f.xf()*body.p[0]
			I.mouse(canvas,p,1,true)
			I.motion(canvas,p+Vector2(10,65),1)
			await UI.frames(tree,8)
			assert(body.held==0 and Probe.rigid(body) and body.p[0].distance_to(body.rest[0])>0.05)
			I.mouse(canvas,p+Vector2(10,65),1,false)
			assert(body.held==-1)
			f.soft.reset(f)
			print("PASS Temperature Edit brush, Undo/Redo, legacy mobility, live rigid grab, release and reset")
		lines.append(a)
	w.choose("pick")
	var file="res://tests/proof/TemperatureB2.tscn"
	EditorInterface.save_scene_as(file,false)
	var copy=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	for a in lines:
		var other=copy.get_node(scene.get_path_to(a))
		assert(other.bodies.is_empty())
		var id=a.document.shapes[0].svg_id
		var expected=a.soft_settings[id]
		var actual=other.soft_settings[id]
		assert(actual.size()==expected.size())
		for field in expected:
			if expected[field] is float:assert(absf(actual[field]-expected[field])<0.000001)
			else:assert(actual[field]==expected[field])
		assert(other.document.shapes[0].point_ids==a.document.shapes[0].point_ids)
		assert(other.effects.line_split==a.effects.line_split)
		for key in ["line_physics","line_maps","line_bones","line_warp"]:
			if not a.effects.has(key):continue
			var original=a.effects[key][id]
			var stored=other.effects[key][id]
			assert(original.starts==stored.starts and original.pins==stored.pins)
			for field in ["weights","knots","arc"]:
				assert(stored[field].size()==original[field].size())
				for k in stored[field].size():assert(is_equal_approx(stored[field][k],original[field][k]),str([key,field,k,stored[field][k],original[field][k]]))
			if key=="line_bones":assert(stored.channels==original.channels)
	copy.free()
	print("PASS Temperature four separate brush maps reopen without simulation state")
