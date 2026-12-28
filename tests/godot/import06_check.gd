@tool
extends RefCounted
const Manifest=preload("res://addons/atelier/editor/svg_manifest.gd")
const Reader=preload("res://addons/atelier/editor/importer.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")

static func find_art(unit,id):
	for n in unit.find_children("*","Node2D",true,false):
		if n is Art and n.document.shapes[0].svg_id==id:return n
	return null

static func check(host):
	var tree=host.get_tree()
	for _i in 300:
		if EditorInterface.get_edited_scene_root()!=null:break
		await tree.process_frame
	for i in 45:await tree.process_frame
	if EditorInterface.get_edited_scene_root().scene_file_path.contains("TieIntegrated_Run"):
		await integrated(host)
		return
	var file="res://tests/proof/import06_inkscape.svg"
	var rev="res://tests/proof/import06_revised.svg"
	var reader=Reader.new()
	var doc=reader.read(file)
	assert(not doc.is_empty(),reader.error)
	assert(doc.shapes.size()==7)
	assert(doc.group_labels["/tie"]=="Tie artwork")
	assert(doc.hidden_groups["/tie/draft"])
	assert(doc.shape_labels["silk"]=="Silk outline")
	var s=doc.shapes[0]
	assert(is_equal_approx(s.fill.a,.4) and is_equal_approx(s.stroke.a,.5))
	assert(s.matrix.origin.is_equal_approx(Vector2(10,4)) and s.matrix.x.is_equal_approx(Vector2(4,0)))
	assert(s.closed and s.curve.point_count>=7)
	assert(reader.read("res://tests/proof/import06_invalid.svg").is_empty())
	assert(not reader.error.is_empty())
	print("PASS import06: actual Inkscape SVG named hierarchy, viewport, affine transform, primitives, path S/T/A, alpha, composite opacity guard")
	host.workspace.layers.show()
	host.choose()
	host.dialog.hide()
	host.dialog.file_selected.emit(file)
	await tree.process_frame
	var unit=host.chosen
	assert(unit and unit.svg_source.version==2)
	var art=find_art(unit,"silk")
	assert(art and str(art.name)=="Silk outline")
	assert(not find_art(unit,"hidden").is_visible_in_tree())
	var ids=art.document.shapes[0].point_ids.duplicate()
	var art_id=art.document.item_id
	var src_id=unit.svg_source.id
	var old=Diff.signature(art.document.shapes[0])
	host.focus(unit)
	host.workspace.run("import")
	var r=host.reimporter
	r.refresh()
	assert(r.current()==unit)
	r.dialog.file_selected.emit(rev)
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(unit.svg_source.file==rev and unit.svg_source.id==src_id,r.report.text)
	assert(art.document.item_id==art_id and art.document.shapes[0].point_ids==ids)
	assert(is_equal_approx(art.document.shapes[0].fill.a,.6))
	assert(art.document.shapes[0].line_style.get("join")=="round" and art.document.shapes[0].line_style.get("limit")==5.0,"SVG reimport must carry changed standard stroke style")
	assert(find_art(unit,"button")!=null)
	assert(str(find_art(unit,"button").get_parent().name)=="New details")
	print("PASS import06: file dialog import/reimport, stable IDs on new filename, explicit new folder, alpha and geometry update")
	var h=host.get_undo_redo()
	var root=EditorInterface.get_edited_scene_root()
	var hist=h.get_history_undo_redo(h.get_object_history_id(root))
	assert(hist.undo())
	assert(unit.svg_source.file==file and Diff.equal(old,Diff.signature(art.document.shapes[0])))
	assert(find_art(unit,"button")==null)
	assert(hist.redo())
	assert(unit.svg_source.file==rev and find_art(unit,"button")!=null)
	assert(art.document.shapes[0].point_ids==ids)
	print("PASS import06: single undo/redo including added source hierarchy")
	var save="res://tests/proof/Import06Reopen.tscn"
	var book=PackedScene.new()
	assert(book.pack(root)==OK)
	assert(ResourceSaver.save(book,save)==OK)
	var copy=load(save).instantiate()
	var cloned=copy.get_node(root.get_path_to(art))
	assert(cloned.document.item_id==art_id and cloned.document.shapes[0].point_ids==ids)
	assert(is_equal_approx(cloned.document.shapes[0].fill.a,.6))
	copy.free()
	print("PASS import06: resource save/reopen retains provenance and geometry")
	# A local style edit must win when a later source update also changes it.
	var styled=art.document.shapes[0].duplicate()
	styled.line_style=styled.line_style.duplicate(true)
	styled.line_style.join="bevel"
	var doc_local=art.document.duplicate()
	doc_local.shapes=[styled]
	art.document=doc_local
	var external=ProjectSettings.globalize_path("user://external_source.svg")
	var out=FileAccess.open(external,FileAccess.WRITE)
	out.store_string(FileAccess.get_file_as_string(file))
	out.close()
	r.refresh()
	r.dialog.file_selected.emit(external)
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(unit.svg_source.file=="external_source.svg" and Manifest.resolve(unit.svg_source)==ProjectSettings.localize_path(external))
	assert(art.document.shapes[0].line_style.get("join")=="bevel","Locally edited stroke style must survive a conflicting source revision")
	assert(hist.undo() and Manifest.resolve(unit.svg_source)==rev)
	assert(hist.redo() and Manifest.resolve(unit.svg_source)==ProjectSettings.localize_path(external))
	assert(book.pack(root)==OK and ResourceSaver.save(book,save)==OK)
	assert(not FileAccess.get_file_as_string(save).contains(external.get_base_dir()))
	var reopened=ResourceLoader.load(save,"",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var existing=reopened.get_node(root.get_path_to(unit))
	assert(Manifest.resolve(existing.svg_source)==ProjectSettings.localize_path(external))
	reopened.free()
	r.refresh()
	r.read_current()
	assert(r.current_hash==FileAccess.get_sha256(external))
	print("PASS import06: external SVG paths stay in local project metadata across Undo, Redo and reopen")
	tree.quit()

static func integrated(host):
	var tree=host.get_tree()
	var root=EditorInterface.get_edited_scene_root()
	var silk=find_art(root,"Silk")
	assert(silk!=null)
	var unit=silk.get_parent()
	while unit and unit.svg_source.is_empty():unit=unit.get_parent()
	assert(unit and unit.svg_source.items.has("Silk"))
	var stripe=find_art(root,"Stripe")
	var thread=null
	for n in root.find_children("*","Node2D",true,false):
		if n is Art and n.slide_guide==silk:thread=n
	assert(thread and stripe and stripe.seam_guides.has(thread))
	var old_ids=silk.document.shapes[0].point_ids.duplicate()
	var old_item=silk.document.item_id
	var old_effects=silk.effects.duplicate(true)
	var old_thread=thread.effects.duplicate(true)
	var old_warp=silk.warp
	var old_skin=silk.skin_owner()
	var old_parameters=silk.parameters.duplicate(true)
	var old_thread_parameters=thread.parameters.duplicate(true)
	var old_skin_data=old_skin.skin_data.duplicate(true) if old_skin else {}
	assert(old_skin and old_warp and not old_effects.is_empty())
	var old_guide=thread.slide_guide
	var old_seam=stripe.seam_guides.duplicate()
	host.workspace.layers.show()
	host.focus(unit)
	host.workspace.run("import")
	var r=host.reimporter
	r.refresh()
	assert(r.current()==unit)
	r.dialog.file_selected.emit("res://tests/proof/import06_tie_topology.svg")
	assert(r.tasks.has("Silk"),r.report.text)
	assert(silk.document.shapes[0].point_ids==old_ids)
	r.dialog.file_selected.emit("res://tests/proof/import06_tie_conflict.svg")
	assert(r.accept.disabled,r.report.text)
	assert(silk.document.shapes[0].point_ids==old_ids and thread.slide_guide==old_guide)
	r.dialog.file_selected.emit("res://examples/Tie/import06_tie_revised.svg")
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(silk.document.item_id==old_item and silk.document.shapes[0].point_ids==old_ids)
	assert(silk.effects==old_effects and thread.effects==old_thread)
	assert(silk.warp==old_warp and silk.skin_owner()==old_skin)
	assert(silk.parameters==old_parameters and thread.parameters==old_thread_parameters and old_skin.skin_data==old_skin_data)
	assert(thread.slide_guide==old_guide and stripe.seam_guides==old_seam and thread.patch_mask==silk)
	assert(unit.svg_source.file=="res://examples/Tie/import06_tie_revised.svg",r.report.text)
	assert(silk.document.shapes[0].fill.is_equal_approx(Color("#1b8896")))
	print("PASS import06: source group moved rejects update, actual rigged tie reimport keeps IDs, skin, weights, shared Warp, slide/seam/AutoPatch links")
	var save="res://tests/proof/Import06RiggedTie.tscn"
	var book=PackedScene.new()
	assert(book.pack(root)==OK and ResourceSaver.save(book,save)==OK)
	tree.quit()
