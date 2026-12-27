@tool
extends RefCounted

const I=preload("edit09_check.gd")
const UI=preload("edit20_palette_check.gd")
const H=preload("native_history_check_helper.gd")
const Heat=preload("res://addons/atelier/runtime/line_heat.gd")

static func show(h,a):
	var tree=h.get_tree()
	h.edit_screen.choose("pick")
	h.focus(a)
	await UI.frames(tree,3)
	var ctx=h.effect_context
	ctx.show()
	ctx.assignment_toggle.button_pressed=true
	ctx.actions.soft.pressed.emit()
	await UI.frames(tree,4)
	assert(h.influences.art==a and h.influences.writable())
	assert(h.influences.soft.materials.is_visible_in_tree())

static func open(soft):
	soft.materials.get_popup().id_pressed.emit(soft.library.MENU)
	assert(soft.library.dialog.visible)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await UI.frames(tree,50)
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and not scene.get_child_count())
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,12)
	var w=h.edit_screen
	var c=w.canvas
	w.create_figure.pressed.emit()
	var figure=h.rig.root
	var lines=[]
	for i in 3:
		w.choose("pick")
		h.focus(figure)
		w.draw_buttons.line.pressed.emit()
		var a=h.chosen
		for x in [125,355,490]:I.click(c,h.canvas_for(figure)*Vector2(x,125+100*i))
		w.pen_finish.pressed.emit()
		lines.append(a)
	var f=h.influences
	var soft=f.soft
	var lib=soft.library
	var a=lines[0]
	var b=lines[1]
	var d=lines[2]
	var id=a.document.shapes[0].svg_id
	var bid=b.document.shapes[0].svg_id
	var did=d.document.shapes[0].svg_id
	var heat=Heat.create(a.document.shapes[0],{})
	heat.weights.fill(0.6)
	var before={"line_physics":{id:heat}}
	h.change(a,"effects",a.effects,before.duplicate(true),"QA independent heat")
	await show(h,a)
	soft.preset(f,2)
	soft.elastic.value=37
	soft.cold.button_pressed=true
	open(soft)
	lib.name_box.text="Silk"
	lib.save.pressed.emit()
	assert(figure.has_meta(lib.KEY) and lib.library.size()==1)
	assert(lib.choice().title=="Silk" and is_equal_approx(lib.choice().settings.elastic,0.37))
	lib.name_box.text="silk"
	lib.save.pressed.emit()
	assert(lib.library.size()==1)
	lib.link.pressed.emit()
	assert(a.soft_settings[id].preset==lib.choice() and not soft.elastic.editable)
	assert(lib.users.text.contains(str(a.name)))
	lib.dialog.hide()
	assert(a.effects==before and a.soft_settings[id].cold_rigid)
	await show(h,b)
	open(soft)
	lib.link.pressed.emit()
	assert(b.soft_settings[bid].preset==a.soft_settings[id].preset)
	assert(not b.soft_settings[bid].has("cold_rigid") and not b.effects.has("line_physics"))
	assert(lib.users.text.contains(str(a.name)) and lib.users.text.contains(str(b.name)))
	await UI.frames(tree,5)
	if DisplayServer.get_name()!="headless":
		assert(lib.dialog.size.y<tree.root.size.y and lib.dialog.get_ok_button().is_visible_in_tree(),str(lib.dialog.size))
		var image=lib.dialog.get_texture().get_image()
		assert(image.save_png("res://tests/proof/C04Material.png")==OK)
	lib.dialog.hide()
	print("PASS Soft Figure material: named asset, duplicate guard, shared links, visible users, independent maps")
	await show(h,d)
	open(soft)
	lib.copy.pressed.emit()
	assert(not d.soft_settings[did].has("preset") and soft.elastic.editable)
	lib.dialog.hide()
	soft.elastic.value=75
	assert(is_equal_approx(d.soft_settings[did].elastic,0.75) and is_equal_approx(a.soft_settings[id].elastic,0.37))
	open(soft)
	lib.update.pressed.emit()
	assert(is_equal_approx(b.soft_settings[bid].elastic,0.75) and is_equal_approx(a.soft_settings[id].elastic,0.75))
	assert(a.soft_settings[id].preset==b.soft_settings[bid].preset and a.soft_settings[id].preset==lib.choice())
	lib.dialog.hide()
	assert(H.native(w) and is_equal_approx(b.soft_settings[bid].elastic,0.37) and is_equal_approx(a.soft_settings[id].elastic,0.37))
	assert(H.native(w,true) and is_equal_approx(b.soft_settings[bid].elastic,0.75) and is_equal_approx(a.soft_settings[id].elastic,0.75))
	assert(a.effects==before)
	print("PASS Soft Figure material: independent copy and shared update, native Undo/Redo")
	var packed=PackedScene.new()
	assert(packed.pack(scene)==OK)
	var file="res://tests/proof/C04Material.tscn"
	assert(ResourceSaver.save(packed,file)==OK)
	var reloaded=ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(reloaded)
	var x=reloaded.get_node(scene.get_path_to(a))
	var y=reloaded.get_node(scene.get_path_to(b))
	var asset=reloaded.get_node(scene.get_path_to(figure)).get_meta(lib.KEY)[0]
	assert(x.soft_settings[id].preset==asset and y.soft_settings[bid].preset==asset)
	assert(asset.id==a.soft_settings[id].preset.id and asset.title=="Silk")
	assert(x.body_for(x.document.shapes[0])!=y.body_for(y.document.shapes[0]))
	assert(x.soft_settings[id].cold_rigid and is_equal_approx(x.soft_settings[id].elastic,0.75))
	reloaded.free()
	await show(h,b)
	open(soft)
	lib.detach.pressed.emit()
	assert(not b.soft_settings[bid].has("preset") and a.soft_settings[id].has("preset"))
	assert(soft.elastic.editable)
	lib.dialog.hide()
	print("PASS Soft Figure material: save and reopen keep identity, separate simulation and detach")
	tree.quit(0)
