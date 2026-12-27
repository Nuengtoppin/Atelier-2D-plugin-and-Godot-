@tool
extends RefCounted
const Files=preload("res://addons/atelier/editor/add_file.gd")
const Store=Files.Documents
const Adapter=Files.Adapter
const History=preload("native_history_check_helper.gd")

static func frames(tree,count=10):
	for _i in count:await tree.process_frame

static func open(files,path):
	files.file_menu.id_pressed.emit(5)
	assert(files.picker.visible and files.picker.file_mode==EditorFileDialog.FILE_MODE_OPEN_FILE)
	files.picker.hide()
	files.picker.file_selected.emit(path)
	if files.question.visible:
		assert(files.mode.get_selected_metadata() in ["vector","animate"])
		files.question.confirmed.emit()
	for _i in 320:
		await files.get_tree().process_frame
		if files.loading=="":break
	await frames(files.get_tree())
	var root=EditorInterface.get_edited_scene_root()
	assert(files.loading=="" and root.scene_file_path.begins_with(Store.HOME),files.last_report)
	assert(files.screen.active and files.layers.scene==root and files.screen.canvas.scene==root)
	return root

static func check(h):
	var tree=h.get_tree()
	for _i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	await frames(tree,45)
	var before=EditorInterface.get_edited_scene_root()
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,30)
	var files=h.edit_screen.add_file
	var id=str(Time.get_ticks_usec())
	var svg="user://Atelier "+id+".svg"
	var source=FileAccess.open(svg,FileAccess.WRITE)
	source.store_string('<svg width="100" height="70"><defs><linearGradient id="warm"><stop stop-color="red"/><stop offset="1" stop-color="yellow"/></linearGradient></defs><g id="Badge"><g id="Paper"><rect x="-120" y="-80" width="160" height="120" id="Strip" fill="url(#warm)"/></g><circle id="Seal" cx="70" cy="50" r="10" fill="red"/></g></svg>')
	source.close()
	h.new_group()
	var unsaved=h.chosen
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(before))
	var version=history.get_version()
	files.open_document()
	files.picker.hide()
	files.picker.canceled.emit()
	assert(files.start_document() and not files.submit(["user://missing-file-"+id+".svg"]))
	assert(files.start_document(true) and files.submit([svg]))
	if files.question.visible:files.question.confirmed.emit()
	assert(files.destination.visible)
	files.destination.hide()
	files.destination.canceled.emit()
	assert(EditorInterface.get_edited_scene_root()==before and unsaved.get_parent()==before and history.get_version()==version)
	print("PASS Open File cancellation, bad source and cancelled project folder preserve the unsaved scene")
	var doc=await open(files,svg)
	var drawing=doc.get_child(1)
	var art=drawing.get_node("Badge/Paper/Strip")
	assert(art.document.shapes[0].fill_gradient.stops.get_point_count()==2)
	assert(doc.position==Vector2(120,80) and doc.get_meta("atelier_document_size")==Vector2(200,140))
	assert(files.layers.items.has(art) and not files.layers.items[drawing].collapsed)
	assert(not FileAccess.get_file_as_string(doc.scene_file_path).contains("user://"))
	var canvas=h.edit_screen.canvas
	assert(Rect2(Vector2.ZERO,canvas.size).encloses(canvas.camera()*h.frame.bounds(doc,true)))
	print("PASS independent editable SVG tab, gradient, nested folders, negative coordinates and fit")
	var original=doc.scene_file_path
	h.focus(art)
	await frames(tree)
	files.layers.opacity.number.value=63
	assert(is_equal_approx(art.modulate.a,0.63))
	assert(History.native(h.edit_screen) and is_equal_approx(art.modulate.a,1))
	assert(History.native(h.edit_screen,true) and is_equal_approx(art.modulate.a,0.63))
	EditorInterface.save_scene_as(original,false)
	await frames(tree,3)
	var reloaded=ResourceLoader.load(original,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	assert(is_equal_approx(reloaded.get_child(1).get_node("Badge/Paper/Strip").modulate.a,0.63))
	reloaded.free()
	var second=await open(files,svg)
	assert(second.scene_file_path!=original and is_equal_approx(art.modulate.a,0.63))
	assert(history.get_version()==version and unsaved.get_parent()==before)
	print("PASS edited scene saves and reloads, re-opening the same file creates a fresh document")
	var bitmap=Image.create_empty(42,27,false,Image.FORMAT_RGBA8)
	bitmap.fill(Color(1,0,0,0.5))
	for ext in ["png","jpg"]:
		var path="user://pixels"+id+"."+ext
		assert((bitmap.save_png(path) if ext=="png" else bitmap.save_jpg(path))==OK)
		var raster=await open(files,path)
		assert(raster.get_child(1) is Adapter.ImageLayer and raster.get_child(1).source.texture.get_size()==Vector2(42,27))
		assert(not FileAccess.get_file_as_string(raster.scene_file_path).contains("user://"))
	print("PASS PNG and JPEG each open as an embedded, movable image in a new tab")
	if DisplayServer.get_name()!="headless":
		await check_output(files,"user://pixels"+id+".png")
	for path in ["res://tests/animate/neutral_fixture.fla","res://tests/animate/actual-neutral-xfl/DOMDocument.xml"]:
		var clip=await open(files,path)
		assert(clip.has_meta("animate_stage") and clip.get_node("AtelierMotion").clips.has("Timeline"))
		assert(clip.find_children("*","Node2D",true,false).size()>2)
	print("PASS FLA and unpacked XFL open with artwork and the Timeline clip")
	var mole=await open(files,"res://tests/animate/MoleTest.fla")
	var lib=h.workspace.library
	assert(lib.source.selected==lib.ANIMATE and lib.list.item_count==3)
	lib.search.text="gLasSe"
	lib.search.text_changed.emit(lib.search.text)
	assert(lib.list.item_count==1 and lib.list.get_item_text(0)=="Glasses")
	var data=lib.payload_for(0)
	assert(data.link and lib.catalog.icon(data.item)!=null and not lib.scene_files.has(data.item))
	var glasses=mole.find_child("Glasses",true,false)
	assert(glasses!=null and glasses.scene_file_path==data.item and glasses.owner==mole)
	var eyes=glasses.find_children("Eye*","Node2D",true,false)
	assert(eyes.size()==2 and eyes[0].scene_file_path==eyes[1].scene_file_path and lib.catalog.entries.has(eyes[0].scene_file_path))
	assert(eyes[0].position!=eyes[1].position and eyes[0].get_meta("animate_play").kind=="graphic")
	assert(glasses.get_meta("animate_slot")!=null and eyes[0].owner==glasses)
	var position=canvas.size*Vector2(0.3,0.5)
	var world=canvas.camera().affine_inverse()*position
	assert(canvas._can_drop_data(position,data))
	canvas._drop_data(position,data)
	var linked=mole.get_child(-1)
	assert(linked.scene_file_path==data.item and linked.owner==mole and linked.get_child(0).owner==linked)
	assert(h.frame.bounds(linked,true).get_center().distance_to(world)<0.01)
	assert(History.native(h.edit_screen) and linked.get_parent()==null)
	assert(History.native(h.edit_screen,true) and linked.get_parent()==mole)
	h.focus(linked)
	assert(lib.make_unique(),lib.info.text)
	assert(mole.get_child(-1).scene_file_path=="" and mole.get_child(-1).get_child(0).owner==mole)
	assert(lib.place(data.item,false,world),lib.info.text)
	var local=mole.get_child(-1)
	assert(local.get_node("AtelierMotion").clips.has("Timeline"))
	assert(local.find_children("*","",true,false).all(func(n):return n.owner==mole and n.scene_file_path==""))
	print("PASS Animate library search, nested symbol drop, native undo and independent editable copies")
	var main=mole.scene_file_path
	var eye_path=eyes[0].scene_file_path
	var original_pos=eyes[0].get_child(0).position
	var local_path=mole.get_path_to(local)
	var linked_path=mole.get_path_to(glasses)
	EditorInterface.save_scene_as(main,false)
	assert(lib.open_original(eye_path))
	await frames(tree,25)
	var eye=EditorInterface.get_edited_scene_root()
	assert(eye.scene_file_path==eye_path and not lib.place(data.item,true))
	# Godot detects changes to linked scene dependencies at one-second resolution.
	var saved_timestamp=FileAccess.get_modified_time(eye_path)
	var wait_seconds=saved_timestamp+1.02-Time.get_unix_time_from_system()
	if wait_seconds>0:await tree.create_timer(wait_seconds).timeout
	eye.get_child(0).position+=Vector2(7,3)
	EditorInterface.save_scene_as(eye_path,false)
	assert(FileAccess.get_modified_time(eye_path)>saved_timestamp)
	await frames(tree,15)
	EditorInterface.open_scene_from_path(main)
	await frames(tree,25)
	var back=EditorInterface.get_edited_scene_root()
	assert(back.scene_file_path==main)
	for instance in back.get_node(linked_path).find_children("Eye*","Node2D",true,false):
		assert(instance.get_child(0).position==original_pos+Vector2(7,3))
	assert(back.get_node(local_path).find_child("Eye",true,false).get_child(0).position==original_pos)
	print("PASS original nested instances update after saving their master, local copy stays independent")
	var folder=ProjectSettings.globalize_path("user://portable-"+id)
	assert(DirAccess.make_dir_absolute(folder)==OK)
	assert(not Store.project_parent_ok(ProjectSettings.globalize_path("res://")))
	var plan=Adapter.prepare(svg,"auto")
	var result=Store.new().create(plan,folder)
	assert(result.has("path"),str(result))
	var config=ConfigFile.new()
	assert(config.load(result.folder.path_join("project.godot"))==OK)
	assert(config.get_value("application","run/main_scene")=="res://"+result.names[0])
	assert(config.get_value("display","window/size/viewport_width")==200)
	assert(FileAccess.file_exists(result.folder.path_join("addons/atelier/editor/document_store.gd")))
	assert(FileAccess.file_exists(result.folder.path_join(Store.SOURCE)))
	assert(not FileAccess.file_exists(result.folder.path_join("tests/godot/atelier_dev_harness.gd")))
	assert(not Store.project_parent_ok(result.folder))
	print("PASS portable project, local source link, plugin, main scene and independent viewport")
	EditorInterface.open_scene_from_path(before.scene_file_path)
	await frames(tree,15)
	assert(lib.catalog.entries.is_empty() and lib.source.item_count==lib.ANIMATE and not lib.accepts_drag(data))
	assert(EditorInterface.get_edited_scene_root()==before and unsaved.get_parent()==before)
	assert(History.native(h.edit_screen))
	tree.quit(0)

static func check_output(files,path):
	var tree=files.get_tree()
	var original=await open(files,path)
	var output=files.output
	files.file_menu.id_pressed.emit(7)
	assert(output.confirm.visible)
	output.resolution.select(1)
	output.confirm.hide()
	output.approved()
	assert(output.picker.visible)
	output.picker.hide()
	var png=ProjectSettings.globalize_path(path.get_basename()+"-export.png")
	output.picker.file_selected.emit(png)
	await frames(tree)
	var image=Image.load_from_file(png)
	assert(image.get_size()==Vector2i(84,54))
	var pixel=image.get_pixel(20,20)
	assert(pixel.r>0.97 and absf(pixel.a-0.5)<0.01)
	print("PASS transparent 2x PNG with straight alpha")
	files.file_menu.id_pressed.emit(8)
	output.confirm.hide()
	output.approved()
	await frames(tree,25)
	var copy=EditorInterface.get_edited_scene_root()
	assert(original!=copy and original.get_child_count()==2 and copy.get_child_count()==2)
	assert(copy.get_child(1) is Adapter.ImageLayer and copy.get_child(1).source.texture.get_size()==Vector2(42,27))
	print("PASS flatten makes a single-layer copy and preserves the source tab")
