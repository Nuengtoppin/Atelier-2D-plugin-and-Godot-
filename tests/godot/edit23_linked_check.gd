@tool
extends RefCounted
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const S=preload("sleeve07_check.gd")
const C=preload("edit17_library_check.gd")
const E=preload("edit22_library_check.gd")
const I=preload("edit09_check.gd")
const Topology=preload("res://addons/atelier/editor/topology.gd")
const Link=preload("res://addons/atelier/editor/scene_link.gd")
const SOURCE="res://examples/Sleeve/SleeveStudio07.tscn"
const ASSET="res://tests/proof/_library23_source.tscn"
const HOST="res://tests/proof/_library23_host.tscn"
const NESTED="res://tests/proof/_library23_nested.tscn"
const RECORD="res://tests/proof/_library23_record.bin"

static func write_data(path,data):
	var f=FileAccess.open(path,FileAccess.WRITE)
	f.store_var(data)
	f.close()

static func read_data(path):
	var f=FileAccess.open(path,FileAccess.READ)
	var data=f.get_var()
	f.close()
	return data

static func width(fig):return S.drawing(fig,"Panel").document.shapes[0].width

static func authored_curves(fig):
	var result={}
	for art in S.art_list(fig):
		for s in art.document.shapes:
			var points=PackedVector2Array()
			for i in s.curve.point_count:
				points.append_array([s.curve.get_point_position(i),s.curve.get_point_in(i),s.curve.get_point_out(i)])
			result[s.svg_id]=points
	return result

static func change_width(h,fig,delta):
	var a=S.drawing(fig,"Panel")
	var shape=a.document.shapes[0].duplicate(true)
	shape.width+=delta
	assert(Topology.new().commit(h,a,shape,"Source style")=="")
	assert(E.save_fixture(fig)==OK)

static func assert_link(fig,scene):
	assert(fig.scene_file_path==ASSET and fig.owner==scene and Link.root(fig,scene)==fig)
	for n in fig.find_children("*","",true,false):assert(n.owner==fig, str(n.name))
	var panel=S.drawing(fig,"Panel")
	var fold=S.drawing(fig,"Fold")
	assert(panel.warp==fold.warp and fold.slide_guide==panel and panel.warp_space==fold.warp_space)

static func check(h):
	if "--edit23-linked-reopen-check" in OS.get_cmdline_user_args():
		await reopen(h)
		return
	var tree=h.get_tree()
	var original=await E.wait_scene(tree,SOURCE)
	var src_sha=FileAccess.get_sha256(SOURCE)
	var fig=original.get_node("Figure")
	var lib=h.workspace.library
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	h.focus(fig)
	lib.source.select(3)
	lib.rebuild()
	lib.begin_save()
	lib.save_dialog.hide()
	assert(lib.save_selected(ASSET),lib.info.text)
	var asset_sha=FileAccess.get_sha256(ASSET)
	var initial_width=width(fig)
	var initial=S.snapshot(fig)
	var curves=authored_curves(fig)
	var root=Node2D.new()
	root.name="LinkedHost"
	var packed=PackedScene.new()
	assert(packed.pack(root)==OK and ResourceSaver.save(packed,HOST)==OK)
	root.free()
	EditorInterface.get_resource_filesystem().update_file(HOST)
	lib.scan()
	assert(lib.open_original(HOST))
	var scene=await E.wait_scene(tree,HOST)
	var idx=C.find(lib,ASSET)
	assert(idx>=0)
	lib.list.select(idx)
	lib.update_state()
	assert(not lib.insert_linked.disabled)
	lib.insert_linked.pressed.emit()
	assert(scene.get_child_count()==1,lib.info.text)
	var a=scene.get_child(0)
	assert_link(a,scene)
	assert(h.edit_screen.supports("linked_open") and h.edit_screen.supports("linked_unique"))
	assert(lib.place(ASSET,true,Vector2(560,300)),lib.info.text)
	var b=scene.get_child(1)
	assert_link(b,scene)
	assert(lib.place(ASSET,false,Vector2(950,300)),lib.info.text)
	var c=scene.get_child(2)
	assert(c.owner==scene and c.scene_file_path=="")
	assert(not lib.place(HOST,true) and not lib.place(SOURCE,true))
	var bad=Node2D.new()
	bad.name="NestedFixture"
	bad.set_meta("atelier_group",true)
	var nested=ResourceLoader.load(ASSET,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	bad.add_child(nested)
	nested.owner=bad
	var bad_scene=PackedScene.new()
	assert(bad_scene.pack(bad)==OK and ResourceSaver.save(bad_scene,NESTED)==OK)
	bad.free()
	EditorInterface.get_resource_filesystem().update_file(NESTED)
	lib.scan()
	assert(not lib.place(NESTED,true) and scene.get_child_count()==3)
	for i in 12:await tree.process_frame
	assert(b.to_global(h.frame.bounds(b).get_center()).distance_to(Vector2(560,300))<0.01)
	S.assert_snap(initial,S.snapshot(a))
	S.assert_snap(initial,S.snapshot(b))
	S.assert_snap(initial,S.snapshot(c))
	assert(authored_curves(c)==curves)
	var independent_bone=c.get_node("Skeleton2D/Bone_1/Bone_2")
	var original_pose=independent_bone.transform
	print("PASS Edit23: native PackedScene ownership, two linked + independent, actual non-neutral placement and geometry")
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	history.undo()
	assert(scene.get_child_count()==2)
	history.undo()
	assert(scene.get_child_count()==1)
	history.redo()
	history.redo()
	assert(scene.get_child_count()==3)
	assert_link(b,scene)
	# Bone2D can re-decompose its cached transform on tree re-entry.
	# Check the actual Redo pose first, then author the same 20° as Edit22.
	# A one-ULP rotation difference changes a generated Warp crossing on Button.
	assert(independent_bone.transform.is_equal_approx(original_pose))
	independent_bone.rotation=independent_bone.rest.get_rotation()+deg_to_rad(20)
	h.focus(b)
	for i in 12:await tree.process_frame
	h.workspace.layers.refresh()
	assert(h.workspace.layers.items.has(b) and not h.workspace.layers.items.has(S.drawing(b,"Panel")))
	assert(h.edit_screen.canvas.visible_art().size()==24)
	assert(h.edit_screen.modes.nodes.disabled and h.edit_screen.modes.chain.disabled)
	assert(not h.workspace.layers.guard("warp") and not h.workspace.layers.guard("keys"))
	assert(h.rig.root==null and h.nodes.art==null)
	h.workspace.run("pick")
	h.edit_screen.canvas.fit()
	for i in 4:await tree.process_frame
	var point=h.edit_screen.canvas.camera()*b.to_global(h.frame.bounds(b).get_center())
	var hit=h.picking.detail(point)
	assert(not hit.is_empty() and hit[0]==b,str(hit))
	I.mouse(h.edit_screen.canvas,point,MOUSE_BUTTON_LEFT,true)
	I.mouse(h.edit_screen.canvas,point,MOUSE_BUTTON_LEFT,false)
	assert(h.chosen==b and h.picking.roots==[b])
	var internal=S.drawing(b,"Panel")
	h.focus(internal)
	assert(h.nodes.art==null and h.rig.root==null and not h.workspace.layers.guard("nodes"))
	h.focus(b)
	print("PASS Edit23: linked visible artwork, one linked row, click selects root, no internal Atelier edit/rig/keys, native Undo/Redo")
	var diff=h.reimporter.plan(c.get_node("sleeve"),"res://samples/sleeve.svg")
	assert(not diff.message.contains(LocaleText.pair("Дублируется ID", "Duplicate source ID")) and not diff.message.contains(LocaleText.pair("Повтор ID", "Duplicate ID")),diff.message)
	assert(E.save_fixture(scene)==OK)
	var saved=FileAccess.get_file_as_string(HOST)
	assert(saved.contains("instance=ExtResource") and saved.contains(ASSET))
	var state=ResourceLoader.load(HOST,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).get_state()
	var count=0
	for i in state.get_node_count():
		var p=str(state.get_node_path(i)).trim_prefix("./")
		assert(not p.begins_with(str(a.name)+"/") and not p.begins_with(str(b.name)+"/"),p)
		if state.get_node_instance(i):count+=1
	assert(count==2)
	assert(FileAccess.get_sha256(ASSET)==asset_sha)
	b.rotation=0.11
	b.scale=Vector2(1.05,0.93)
	assert(E.save_fixture(scene)==OK)
	var transform=b.transform
	var names=scene.get_children().map(func(n):return str(n.name))
	var initial_c=S.snapshot(c)
	assert(independent_bone.transform.is_equal_approx(original_pose) and authored_curves(c)==curves)
	S.assert_snap(initial,initial_c)
	h.focus(a)
	lib.update_state()
	assert(lib.open_linked_button.visible)
	lib.open_linked_button.pressed.emit()
	var asset=await E.wait_scene(tree,ASSET)
	change_width(h,asset,2)
	assert(width(asset)==initial_width+2 and FileAccess.get_sha256(ASSET)!=asset_sha)
	write_data(RECORD,{"source_sha":src_sha,"initial_asset_sha":asset_sha,"asset_sha":FileAccess.get_sha256(ASSET),"initial_width":initial_width,"transform":transform,"names":names,"independent":initial_c,"pose":original_pose,"curves":curves})
	assert(FileAccess.get_sha256(SOURCE)==src_sha)
	print("PASS Edit23: source diff ignores linked-provenance duplicates; host saved with native external instances; source opened separately and updated")
	tree.quit()

static func reopen(h):
	var tree=h.get_tree()
	var scene=await E.wait_scene(tree,HOST)
	var data=read_data(RECORD)
	var a=scene.get_child(0)
	var b=scene.get_child(1)
	var c=scene.get_child(2)
	assert_link(a,scene)
	assert_link(b,scene)
	assert(width(a)==data.initial_width+2 and width(b)==data.initial_width+2 and width(c)==data.initial_width)
	assert(c.get_node("Skeleton2D/Bone_1/Bone_2").transform.is_equal_approx(data.pose))
	assert(authored_curves(c)==data.curves)
	S.assert_snap(data.independent,S.snapshot(c))
	assert(b.transform.is_equal_approx(data.transform))
	print("PASS Edit23 reopen: fresh editor loaded both linked source edits, independent copy stayed unchanged")
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var lib=h.workspace.library
	h.focus(b)
	var before=S.snapshot(b)
	var item_sha=FileAccess.get_sha256(ASSET)
	scene.set_editable_instance(b,true)
	assert(not lib.make_unique(),lib.info.text)
	scene.set_editable_instance(b,false)
	b.set_meta("unsupported_override",true)
	assert(not lib.make_unique(),lib.info.text)
	b.remove_meta("unsupported_override")
	var external=S.drawing(c,"Fold")
	var original_guide=external.slide_guide
	external.slide_guide=S.drawing(b,"Panel")
	assert(not lib.make_unique(),lib.info.text)
	external.slide_guide=original_guide
	lib.update_state()
	assert(lib.unique_button.visible and not lib.unique_button.disabled)
	lib.unique_button.pressed.emit()
	assert(scene.get_child_count()==3 and scene.get_child(1)!=b,lib.info.text)
	var unique=scene.get_child(1)
	for i in 12:await tree.process_frame
	assert(unique.owner==scene and unique.scene_file_path=="" and unique.transform.is_equal_approx(data.transform))
	assert(str(unique.name)==data.names[1])
	for n in unique.find_children("*","",true,false):assert(n.owner==scene)
	S.assert_snap(before,S.snapshot(unique))
	E.isolated(a,unique)
	assert(FileAccess.get_sha256(ASSET)==item_sha)
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	history.undo()
	for i in 12:await tree.process_frame
	assert(scene.get_child(1)==b)
	assert_link(b,scene)
	history.redo()
	for i in 12:await tree.process_frame
	assert(scene.get_child(1)==unique and unique.scene_file_path=="")
	S.assert_snap(before,S.snapshot(unique))
	print("PASS Edit23 reopen: Make Unique clones live linked graph, keeps root transform/name/index, internal alias+references and exact geometry; Undo restores link")
	var cases={}
	for angle in [0,20,40]:
		for item in [unique,c]:
			var bone=item.get_node("Skeleton2D/Bone_1/Bone_2")
			bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await tree.process_frame
		cases[angle]=[S.snapshot(unique),S.snapshot(c)]
	for item in [unique,c]:
		var bone=item.get_node("Skeleton2D/Bone_1/Bone_2")
		bone.rotation=bone.rest.get_rotation()+deg_to_rad(20)
	for i in 12:await tree.process_frame
	assert(E.save_fixture(scene)==OK)
	h.focus(a)
	lib.open_linked_button.pressed.emit()
	var asset=await E.wait_scene(tree,ASSET)
	change_width(h,asset,2)
	assert(width(asset)==data.initial_width+4)
	for angle in [0,20,40]:
		var bone=asset.get_node("Skeleton2D/Bone_1/Bone_2")
		bone.rotation=bone.rest.get_rotation()+deg_to_rad(angle)
		for i in 12:await tree.process_frame
		cases[angle].push_front(S.snapshot(asset))
	var bone=asset.get_node("Skeleton2D/Bone_1/Bone_2")
	bone.rotation=bone.rest.get_rotation()+deg_to_rad(20)
	for i in 12:await tree.process_frame
	assert(E.save_fixture(asset)==OK)
	write_data("res://tests/proof/_library23_parity.bin",{"scene":HOST,"cases":cases,"asset_sha":FileAccess.get_sha256(ASSET),"source_sha":data.source_sha,"names":data.names,"transform":data.transform})
	assert(FileAccess.get_sha256(SOURCE)==data.source_sha)
	print("PASS Edit23 reopen: native host save and second update of source prepared; unique stops source dependency")
	tree.quit()
