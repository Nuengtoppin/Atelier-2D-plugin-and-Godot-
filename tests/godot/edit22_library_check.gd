@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const S=preload("sleeve07_check.gd")
const C=preload("edit17_library_check.gd")
const P=preload("res://addons/atelier/runtime/parameter.gd")
const COPIER=preload("res://addons/atelier/editor/template_copy.gd")
const Topology=preload("res://addons/atelier/editor/topology.gd")
const SOURCE="res://examples/Sleeve/SleeveStudio07.tscn"
const TARGET="res://tests/proof/_library22_template.tscn"
const HOST="res://tests/proof/_library22_host.tscn"
const SECOND="res://tests/proof/_library22_second.tscn"

static func wait_scene(tree,path):
	for i in 240:
		await tree.process_frame
		var root=EditorInterface.get_edited_scene_root()
		if root and root.scene_file_path==path:
			for j in 15:await tree.process_frame
			return root
	assert(false,"Could not open "+path)
	return null

static func save_fixture(scene):
	var packed=PackedScene.new()
	assert(packed.pack(scene)==OK)
	return ResourceSaver.save(packed,scene.scene_file_path)

static func isolated(a,b):
	var ap=S.drawing(a,"Panel")
	var bp=S.drawing(b,"Panel")
	assert(ap.warp!=bp.warp and ap.document.shapes[0]!=bp.document.shapes[0])
	assert(ap.document.shapes[0].curve!=bp.document.shapes[0].curve)
	for fig in [a,b]:
		var panel=S.drawing(fig,"Panel")
		var fold=S.drawing(fig,"Fold")
		assert(panel.warp==fold.warp and fold.slide_guide==panel)
		assert(panel.warp_space==fold.warp_space)
		assert(panel.parameters.keys()==ap.parameters.keys())
	assert(ap.document.source_id!=bp.document.source_id and ap.document.item_id!=bp.document.item_id)

static func check(h):
	var tree=h.get_tree()
	var original=await wait_scene(tree,SOURCE)
	var sha=FileAccess.get_sha256(SOURCE)
	var fig=original.get_node("Figure")
	var initial=S.snapshot(fig)
	var lib=h.workspace.library
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	h.focus(fig)
	lib.source.select(3)
	lib.rebuild()
	assert(C.find(lib,SOURCE)>=0)
	assert(not lib.save_template.disabled)
	lib.save_template.pressed.emit()
	assert(lib.save_subject==fig)
	lib.save_dialog.hide()
	lib.save_dialog.file_selected.emit(TARGET)
	assert(FileAccess.file_exists(TARGET),lib.info.text)
	assert(FileAccess.get_sha256(SOURCE)==sha and original.get_child_count()==2)
	S.assert_snap(initial,S.snapshot(fig))
	assert(C.find(lib,TARGET)>=0)
	print("PASS Edit22: save selected Figure through dialog callback, original scene unchanged; lazy scan discovers native .tscn")
	# Existing destination forbidden, source resource bytes remain untouched.
	var asset_sha=FileAccess.get_sha256(TARGET)
	h.focus(fig)
	lib.begin_save()
	lib.save_dialog.hide()
	assert(not lib.save_selected(TARGET))
	assert(FileAccess.get_sha256(TARGET)==asset_sha)
	var candidate=ResourceLoader.load(TARGET,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	candidate.get_node("sleeve").svg_source.file=ProjectSettings.globalize_path("res://samples/sleeve.svg")
	var guard=COPIER.new()
	assert(guard.make(candidate,candidate,true)==null and guard.error.contains(LocaleText.pair("в проекте Godot", "inside the Godot project")))
	assert(not guard.error.contains(ProjectSettings.globalize_path("res://")))
	candidate.free()
	# Native open operation; independent standalone asset is fully editable.
	lib.list.select(C.find(lib,TARGET))
	lib.update_state()
	lib.open_scene_button.pressed.emit()
	var asset=await wait_scene(tree,TARGET)
	assert(asset.has_meta("atelier_group"))
	S.assert_snap(initial,S.snapshot(asset))
	isolated(fig,asset)
	h.focus(asset)
	assert(h.chosen==asset)
	lib.begin_save()
	lib.save_dialog.hide()
	assert(lib.save_selected(SECOND),lib.info.text)
	# Modify saved original through same canonical geometry transaction as the editor.
	var panel=S.drawing(asset,"Panel")
	var changed=panel.document.shapes.duplicate()
	changed[0]=changed[0].duplicate(true)
	changed[0].width+=2
	assert(Topology.new().commit(h,panel,changed[0],"Library source style")=="")
	assert(save_fixture(EditorInterface.get_edited_scene_root())==OK)
	asset_sha=FileAccess.get_sha256(TARGET)
	for i in 12:await tree.process_frame
	var modified=S.snapshot(asset)
	assert(modified["Panel"].width!=initial["Panel"].width)
	print("PASS Edit22: native Open source scene and root-Figure Save As; canonical source edit saved; no overwrite")
	# Plain host with no artwork. Two insertions use same asset and native undo.
	var root=Node2D.new()
	root.name="LibraryHost"
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK and ResourceSaver.save(packed,HOST)==OK)
	root.free()
	EditorInterface.get_resource_filesystem().update_file(HOST)
	lib.scan()
	assert(lib.open_original(HOST))
	var host=await wait_scene(tree,HOST)
	var idx=C.find(lib,TARGET)
	assert(idx>=0)
	lib.list.select(idx)
	lib.update_state()
	assert(not lib.insert.disabled,lib.insert.tooltip_text)
	lib.insert.pressed.emit()
	assert(host.get_child_count()==1,lib.info.text)
	var a=host.get_child(0)
	assert(a.owner==host and a.scene_file_path=="")
	assert(lib.place(TARGET,false,Vector2(700,300)),lib.info.text)
	var b=host.get_child(1)
	assert(b.owner==host and b.scene_file_path=="")
	assert(b.to_global(h.frame.bounds(b).get_center()).distance_to(Vector2(700,300))<0.01)
	for i in 12:await tree.process_frame
	assert(P.angle(a.get_node("Skeleton2D/Bone_1/Bone_2"))==20 and P.angle(b.get_node("Skeleton2D/Bone_1/Bone_2"))==20)
	isolated(a,b)
	isolated(a,asset)
	S.assert_snap(modified,S.snapshot(a))
	S.assert_snap(modified,S.snapshot(b))
	print("PASS Edit22: two independent insertions preserve internal Warp aliases and remap provenance and guide references; placement exact")
	NativeHistory.run(h.edit_screen)
	assert(host.get_child_count()==1)
	NativeHistory.run(h.edit_screen,true)
	assert(host.get_child_count()==2 and b.get_parent()==host)
	assert(b.to_global(h.frame.bounds(b).get_center()).distance_to(Vector2(700,300))<0.01)
	assert(not lib.place(HOST,false))
	assert(not lib.place(SOURCE,false))
	assert(host.get_child_count()==2)
	var diff=h.reimporter.plan(a.get_node("sleeve"),"res://samples/sleeve.svg")
	assert(not diff.message.contains(LocaleText.pair("Дублируется ID", "Duplicate source ID")) and not diff.message.contains(LocaleText.pair("Повтор ID", "Duplicate ID")),diff.message)
	var diffb=h.reimporter.plan(b.get_node("sleeve"),"res://samples/sleeve.svg")
	assert(not diffb.message.contains(LocaleText.pair("Дублируется ID", "Duplicate source ID")) and not diffb.message.contains(LocaleText.pair("Повтор ID", "Duplicate ID")),diffb.message)
	print("PASS Edit22: insertion Undo/Redo, refusal of generic scene/self insertion, source diff works for both copies")
	var original_width=S.drawing(asset,"Panel").document.shapes[0].width
	var ap=S.drawing(a,"Panel")
	var copy_shapes=ap.document.shapes.duplicate()
	copy_shapes[0]=copy_shapes[0].duplicate(true)
	copy_shapes[0].width+=3
	assert(Topology.new().commit(h,ap,copy_shapes[0],"Independent style")=="")
	assert(S.drawing(b,"Panel").document.shapes[0].width==original_width)
	assert(S.drawing(asset,"Panel").document.shapes[0].width==original_width)
	for i in 12:await tree.process_frame
	var cases={}
	for angle in [0,20,40]:
		for item in [a,b]:
			var bone=item.get_node("Skeleton2D/Bone_1/Bone_2")
			bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await tree.process_frame
		cases[angle]=[S.snapshot(a),S.snapshot(b)]
	for item in [a,b]:
		var bone=item.get_node("Skeleton2D/Bone_1/Bone_2")
		bone.rotation=bone.rest.get_rotation()+deg_to_rad(20)
	for i in 12:await tree.process_frame
	var aa=S.snapshot(a)
	assert(save_fixture(EditorInterface.get_edited_scene_root())==OK)
	var out=ResourceLoader.load(HOST,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	tree.root.add_child(out)
	for i in 12:await tree.process_frame
	isolated(out.get_child(0),out.get_child(1))
	S.assert_snap(aa,S.snapshot(out.get_child(0)))
	S.assert_snap(modified,S.snapshot(out.get_child(1)))
	out.free()
	var file=FileAccess.open("res://tests/proof/_library22_parity.bin",FileAccess.WRITE)
	file.store_var({"scene":HOST,"cases":cases})
	file.close()
	assert(FileAccess.get_sha256(SOURCE)==sha and FileAccess.get_sha256(TARGET)==asset_sha)
	print("PASS Edit22: editing one independent copy leaves others/source untouched, native save and packed runtime reopen match")
	tree.quit()
