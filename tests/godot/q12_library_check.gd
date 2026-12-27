@tool
extends RefCounted

## Open File builds a linked Animate library, unlike Add File which only
## inserts the selected composition. Check even unused symbols after reopen.
const Audit=preload("q12_editor_check.gd")
const Catalog=preload("res://addons/atelier/editor/animate/catalog.gd")
const RECORD="res://tests/proof/Q12Library.bin"

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	await Audit.UI.frames(tree,45)
	EditorInterface.set_main_screen_editor("Edit")
	await Audit.UI.frames(tree,20)
	var files=h.edit_screen.add_file
	var source=OS.get_environment("ATELIER_Q12_SOURCE")
	var fixture=source.get_extension().to_lower()!="fla"
	if fixture:source="res://tests/animate/MoleTest.fla"
	var temp="user://library-"+str(Time.get_ticks_usec())+".fla"
	assert(DirAccess.copy_absolute(ProjectSettings.globalize_path(source),ProjectSettings.globalize_path(temp))==OK)
	files.file_menu.id_pressed.emit(5)
	assert(files.picker.visible and files.picker.file_mode==EditorFileDialog.FILE_MODE_OPEN_FILE)
	files.picker.hide()
	files.picker.file_selected.emit(temp)
	assert(files.question.visible and files.mode.get_selected_metadata()=="animate")
	var plan=files.plans[0]
	var expected={}
	for id in plan.library:
		var packed=plan.library[id]
		var node=packed.instantiate()
		var anchor=Catalog.Animate.is_anchor(id,packed)
		var data=Audit.snapshot(node,false) if not anchor else []
		expected[id]=[anchor,plan.symbols.has(id),data]
		node.free()
	assert(expected.size()>=3 if fixture else not expected.is_empty())
	files.question.confirmed.emit()
	for i in 480:
		await tree.process_frame
		if files.loading=="":break
	await Audit.UI.frames(tree,12)
	var root=EditorInterface.get_edited_scene_root()
	assert(files.loading=="" and root.scene_file_path.begins_with(files.Documents.HOME),files.last_report)
	assert(files.screen.active and files.layers.scene==root and files.screen.canvas.scene==root)
	var lib=h.workspace.library
	assert(lib.source.selected==lib.ANIMATE and lib.catalog.entries.size()==expected.size())
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))==OK)
	var out=FileAccess.open(RECORD,FileAccess.WRITE)
	out.store_var([root.scene_file_path,expected])
	out.close()
	print("PASS Q12 Open File catalog has ",expected.size()," masters for ",plan.symbols.size()," drawing choices")
	compare()
	tree.quit()

static func compare():
	var file=FileAccess.open(RECORD,FileAccess.READ)
	var record=file.get_var()
	var catalog=Catalog.new()
	catalog.select_document(record[0])
	var expected=record[1]
	assert(catalog.entries.size()==expected.size())
	var art=0
	var anchors=0
	var paths=0
	var seen={}
	for path in catalog.entries:
		var row=catalog.entries[path]
		assert(row.name in expected and not seen.has(row.name))
		seen[row.name]=true
		var item=expected[row.name]
		assert(row.anchor==item[0] and row.art==item[1])
		var node=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
		assert(node and node.get_meta("animate_name")==row.name)
		if row.anchor:
			assert(node is Marker2D)
			anchors+=1
		else:
			var now=Audit.snapshot(node,false)
			assert(Audit.Diff.equal(item[2][0],now[0]),"Symbol hierarchy changed in "+path)
			assert(Audit.Diff.equal(item[2][1],now[1]),"Symbol ink changed in "+path)
			paths+=now[1].size()
		if row.art:art+=1
		node.free()
	print("PASS Q12 library masters=",seen.size()," artwork=",art," anchors=",anchors," nested_paths=",paths)
