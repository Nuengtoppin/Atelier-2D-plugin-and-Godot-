@tool
extends RefCounted

const Frames=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const Adapter=preload("res://addons/atelier/editor/file_adapter.gd")

static func check(host):
	var tree=host.get_tree()
	for frame in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():
			break
	await Frames.frames(tree,40)
	EditorInterface.set_main_screen_editor("Edit")
	await Frames.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var files=host.edit_screen.add_file
	var ref=host.edit_screen.reference
	var previous_paths=ref.paths.duplicate()
	var guide="res://samples/figure-scale-guide.svg"
	var authored=Adapter.prepare(guide,"auto")
	assert(authored.mode=="vector" and authored.doc.page_size==Vector2(960,640))
	assert(files.begin(null,"reference"),files.last_report)
	assert(files.submit(PackedStringArray([guide])),files.last_report)
	assert(files.question.visible and files.mode.get_selected_metadata()=="reference")
	files.question.confirmed.emit()
	await Frames.frames(tree)
	assert(ref.native_size==Vector2(960,640) and guide.get_file() in files.last_report)
	assert(root.get_child_count()==0)
	assert(History.run(host.edit_screen))
	assert(ref.paths==previous_paths)
	assert(History.run(host.edit_screen,true))
	assert(ref.native_size==Vector2(960,640))
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK)
	var copy=packed.instantiate()
	assert(copy.get_child_count()==0)
	copy.free()
	print("PASS Revision C 960 by 640 reference, editor-only snapshot and native Undo/Redo")
	var source="res://tests/animate/neutral_fixture.fla"
	var checksum=FileAccess.get_sha256(source)
	assert(files.drop(PackedStringArray([source])) and files.question.visible,files.last_report)
	assert("px" in files.detail.text and "ActionScript" in files.detail.text)
	assert(root.get_child_count()==0)
	files.question.canceled.emit()
	assert(root.get_child_count()==0 and FileAccess.get_sha256(source)==checksum)
	print("PASS Revision C FLA report before insertion, cancellation preserves the document and source")
	await check_mixed(host,root,files)
	tree.quit()

static func check_mixed(host, root, files):
	var tree=host.get_tree()
	var id=str(Time.get_ticks_usec())
	var paths=PackedStringArray()
	for index in 2:
		var path="user://Layer%s_%d.png"%[id,index]
		var image=Image.create_empty(96,64,false,Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.fill_rect(Rect2i(8+index*40,12,24,28),Color(0.2+0.6*index,0.55,0.8,0.6))
		assert(image.save_png(path)==OK)
		paths.append(path)

	var svg="user://Warning%s.svg"%id
	var source=FileAccess.open(svg,FileAccess.WRITE)
	source.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="64"><defs><mask id="fade"><rect width="48" height="64" fill="white"/></mask></defs><rect id="base" width="96" height="64" fill="#abcd42"/><circle id="masked" cx="48" cy="32" r="24" mask="url(#fade)"/></svg>')
	source.close()
	assert(files.drop([svg]) and files.question.visible)
	assert("mask" in files.detail.text.to_lower() or "маск" in files.detail.text.to_lower(),files.detail.text)
	files.question.canceled.emit()
	assert(root.get_child_count()==0)
	print("PASS Unsupported SVG mask is named in conversion preflight and cancel leaves the scene empty")

	var layers=host.workspace.layers
	layers.add_menu.get_popup().id_pressed.emit(layers.ADD_FILE)
	assert(host.dialog.visible)
	host.dialog.hide()
	host.dialog.files_selected.emit(PackedStringArray([paths[0],"res://samples/kite.svg"]))
	await Frames.frames(tree)
	assert(root.get_child_count()==1,files.last_report)
	var figure=root.get_child(0)
	var first=figure.get_child(1)
	var vector=figure.get_child(2)
	assert(first is Adapter.ImageLayer and not vector.svg_source.items.is_empty())
	var camera=host.edit_screen.canvas
	var point=camera.size*Vector2(0.64,0.37)
	var world=camera.camera().affine_inverse()*point
	host.focus(figure)
	camera._drop_data(point,{"type":"files","files":PackedStringArray([paths[1]])})
	await Frames.frames(tree)
	var second=host.chosen
	assert(second is Adapter.ImageLayer and second.get_parent()==figure,files.last_report)
	assert(second.to_global(Vector2(48,32)).distance_to(world)<0.01)
	assert(first.source.rect==second.source.rect and first.source.rect.size==Vector2(96,64))
	var first_pixels=first.source.texture.get_image()
	var second_pixels=second.source.texture.get_image()
	assert(is_equal_approx(first_pixels.get_pixel(8,12).a,0.6) and second_pixels.get_pixel(8,12).a==0.0)
	assert(is_equal_approx(second_pixels.get_pixel(48,12).a,0.6) and first_pixels.get_pixel(48,12).a==0.0)
	print("PASS Equal-canvas transparent PNG layers preserve distinct pixels and drop positions beside editable SVG")

	first.set_meta("qa_mixed_image",0)
	second.set_meta("qa_mixed_image",1)
	second.set_meta("qa_mixed_origin",second.position)
	vector.set_meta("qa_mixed_vector",vector.svg_source.id)
	var timeline=host.clips
	assert(timeline.open_timeline())
	await Frames.frames(tree)
	timeline.title.text="ImageTravel"
	timeline.length.value=2.0
	timeline.create()
	assert(timeline.selected=="ImageTravel")
	var channels=timeline.channels
	timeline.strip.track_types.get_popup().id_pressed.emit(channels.Types.NAMES.keys().find("x"))
	assert(timeline.strip.current=="channel" and channels.paths[channels.target.selected]==str(figure.get_path_to(second)))
	for key in [[0.0,second.position.x],[1.0,second.position.x+80.0]]:
		timeline.seek(key[0])
		channels.numeric.value=key[1]
		channels.write_key()
	timeline.seek(0.5)
	assert(absf(second.position.x-second.get_meta("qa_mixed_origin").x-40.0)<0.08,str(second.position))
	timeline.motor.autoplay=timeline.selected
	timeline.exit_timeline()
	EditorInterface.save_scene_as("res://tests/proof/RevisionMixedImport.tscn",false)
	await Frames.frames(tree)
	assert(FileAccess.file_exists("res://tests/proof/RevisionMixedImport.tscn"))
	print("PASS Image Position X keys preview in Timeline and the mixed scene saves with an autoplay clip")
