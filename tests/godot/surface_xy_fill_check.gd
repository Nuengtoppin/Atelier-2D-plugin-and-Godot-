@tool
extends RefCounted
const UI=preload("xy_pin_check.gd")
const I=preload("edit09_check.gd")
const D=preload("edit12_deform_check.gd")
const Pick=preload("effect_context_check.gd")
const Probe=preload("surface_xy_fill_runtime.gd")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,60)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Workshop.tscn" and not root.get_child_count())
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	var xf=h.canvas_for(h.rig.root)
	w.draw_buttons.rectangle.pressed.emit()
	D.drag(c,xf*Vector2(200,160),xf*Vector2(480,440))
	var a=h.chosen
	w.choose("surface")
	var tool=h.surface
	tool.create()
	var src=a.document.shapes[0]
	var field=a.surface_field()
	assert(field.prepare(a))
	var previous=src.matrix
	src.matrix=previous.translated(Vector2(30,30))
	assert(field.prepare(a))
	assert(field.positive() and is_equal_approx(field.gain,1.0))
	var bounds=field.field.bounds
	var dummy=preload("res://addons/atelier/runtime/shape.gd").new()
	for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		var edge=bounds.get_center()+axis*bounds.size*0.5
		var path=PackedVector2Array([edge-axis,edge,edge+axis])
		var marks=[0.0,1.0,2.0]
		var mapped=field.project(a,a,dummy,path,marks)
		assert(mapped.size()==marks.size() and marks.front()==0 and marks.back()==2)
		for j in mapped.size():
			var expected=edge+axis*(marks[j]-1.0)+Vector2(30,30)
			assert(mapped[j].distance_to(expected)<0.01,str([axis,j,mapped[j],expected]))
		# Generic skinning still treats an outside vertex as unbound.
		assert(field.field.map(edge+axis)==edge+axis)
		assert(field.map(edge).distance_to(edge+Vector2(30,30))<0.01)
	print("PASS Surface projection follows all four translated edges, skin outside remains unbound")
	src.matrix=previous
	assert(field.prepare(a))
	tool.amount.value=75
	tool.lighting.button_pressed=false
	tool.ink.button_pressed=true
	tool.closed_ink.button_pressed=true
	assert(tool.fill_ink.is_visible_in_tree() and not tool.fill_ink.button_pressed)
	tool.fill_ink.button_pressed=true
	tool.ink_color.color=Probe.COLOR
	var f=a.surface_field()
	assert(f.prepare(a))
	var p=tool.xf()*f.field.map(Vector2(292,250))
	var q=tool.xf()*f.field.map(Vector2(376,300))
	var r=tool.xf()*f.field.map(Vector2(292,350))
	var count=a.get_parent().get_child_count()
	I.mouse(c,p,1,true)
	I.motion(c,q,1)
	I.mouse(c,r+Vector2(800,0),1,false)
	assert(a.get_parent().get_child_count()==count)
	I.mouse(c,p,1,true)
	I.motion(c,q,1)
	I.mouse(c,r,1,false)
	var ink=tool.decal
	var original=Probe.measure(ink)
	undo.undo()
	assert(not ink.is_inside_tree())
	undo.redo()
	assert(Probe.measure(ink)==original)
	print("PASS Surface Ink closed fill, outside rejection and Undo/Redo")
	w.choose("pick")
	var d=h.workspace.desk
	var g=h.group_keys
	var axes=[]
	for i in 2:
		h.focus(a)
		d.show_dock()
		await UI.frames(tree,8)
		d.create_control.pressed.emit()
		g.title.text=["Turn","Tilt"][i]
		assert(g.begin())
		axes.append(g.bone)
		var kind=["view","pitch"][i]
		for sign_value in [-1,1]:
			g.set_pose(100*sign_value)
			for j in g.channel_kind.item_count:
				if g.channel_kind.get_item_metadata(j)==kind:Pick.choose(g.channel_kind,j);break
			assert(g.channel_kind.get_item_metadata(g.channel_kind.selected)==kind)
			g.channel_value.value=[55,45][i]*sign_value
			g.channel_apply.pressed.emit()
			assert(g.channel_drafts[a][kind]==[55,45][i]*sign_value and g.commit())
		g.set_pose(0)
		g.finish()
		w.choose("pick")
	h.focus(a)
	d.show_dock()
	await UI.frames(tree,8)
	var pair=d.pairs
	d.shared_command(7,axes[0])
	await UI.frames(tree,5)
	var dialog=pair.dialog
	dialog.title_edit.text="Surface XY"
	for i in 2:dialog.choices[i].select(dialog.controls.find(axes[i]))
	dialog.confirmed.emit()
	await UI.frames(tree)
	assert(pair.items.size()==1)
	var id=pair.items.keys()[0]
	assert(pair.items[id].axes==axes)
	var pad=pair.widgets[id].pad
	UI.click(tree,pad.global_position+pad.screen(Vector2(50,50)))
	await UI.frames(tree,4)
	assert(pair.value(axes).distance_to(Vector2(50,50))<2)
	undo.undo()
	await UI.frames(tree,4)
	assert(pair.value(axes)==Vector2.ZERO)
	undo.redo()
	await UI.frames(tree,4)
	assert(pair.value(axes).distance_to(Vector2(50,50))<2)
	var proof={"axes":[root.get_path_to(axes[0]),root.get_path_to(axes[1])],"ink":root.get_path_to(ink),"ids":ink.document.shapes[0].point_ids.duplicate(),"cases":{}}
	for point in [Vector2.ZERO,Vector2(100,0),Vector2(100,100),Vector2(0,100),Vector2(-100,100),Vector2(-100,-100),Vector2(50,50)]:
		pair.set_point(point,id)
		await UI.frames(tree,4)
		var path=Probe.measure(ink)
		assert(absf(a.parameter_value("view",0)-point.x*0.55)<0.01 and absf(a.parameter_value("pitch",0)-point.y*0.45)<0.01)
		assert(not proof.cases.values().has(path))
		proof.cases[point]=path
	print("PASS Surface XY two keyed channels and independent cached field changes")
	w.choose("surface")
	await UI.frames(tree,4)
	assert(tool.leader==a and not tool.pitch.editable and not tool.view.editable)
	tool.remove()
	assert(ink.surface_target==a and ink.has_surface())
	w.choose("pick")
	EditorInterface.save_scene_as(Probe.FILE,false)
	var file=FileAccess.open(Probe.REF,FileAccess.WRITE)
	file.store_var(proof)
	file.close()
	var copy=ResourceLoader.load(Probe.FILE,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(copy)
	await UI.frames(tree,4)
	assert(Probe.measure(copy.get_node(proof.ink))==proof.cases[Vector2(50,50)])
	copy.free()
	print("PASS Surface XY reopen, Light off and mapped fill")
