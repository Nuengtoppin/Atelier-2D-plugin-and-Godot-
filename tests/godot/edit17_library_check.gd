@tool
extends RefCounted
const NativeHistory=preload("res://tests/godot/native_history_check_helper.gd")
const LocaleText = preload("res://addons/atelier/editor/localization.gd")
const I=preload("edit09_check.gd")
const UI=preload("effect_context_check.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Contour=preload("res://addons/atelier/editor/contour.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")

static func drag(c,a,b):
	I.mouse(c,a,MOUSE_BUTTON_LEFT,true)
	I.motion(c,b,MOUSE_BUTTON_MASK_LEFT)
	I.mouse(c,b,MOUSE_BUTTON_LEFT,false)
static func find(lib,path):
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)==path:return i
	return -1
static func write_file(path,text):
	var f=FileAccess.open(path,FileAccess.WRITE)
	assert(f!=null)
	f.store_string(text)
	f.close()
static func center(h,node):return node.to_global(h.frame.bounds(node).get_center())
static func match_click(m,p,button=MOUSE_BUTTON_LEFT):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=button
	e.pressed=true
	m._gui_input(e)

# Exercise the dedicated project import, including the second source with
# the same name. Use only disposable destinations in the QA project.
static func project_import(h, lib, scene):
	var tree = h.get_tree()
	var tool = lib.file_import
	var history = h.get_undo_redo()
	var undo = history.get_history_undo_redo(history.get_object_history_id(scene))
	var v = undo.get_version()
	var count = scene.get_child_count()
	var work = DirAccess.create_temp("AtelierLibrary")
	var src = work.get_current_dir()
	var folder = "res://tests/proof/import_%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK and work.make_dir("sub") == OK)
	var art = '<svg xmlns="http://www.w3.org/2000/svg" width="90" height="60"><path id="Triangle" d="M4 4 L82 8 L14 50 Z" fill="#fea733"/></svg>'
	var first = src.path_join("Pair.svg")
	var other = src.path_join("sub/Pair.svg")
	var busy = folder.path_join("Busy.svg")
	var file = folder.path_join("Pair.svg")
	write_file(first, art)
	write_file(other, art.replace("fea733", "4444aa"))
	write_file(busy, art.replace("fea733", "33aa88"))
	write_file(src.path_join("Busy.svg"), art)
	write_file(src.path_join("Bad.svg"), "unsupported")
	var prior = [FileAccess.get_sha256(first), FileAccess.get_sha256(other), FileAccess.get_sha256(busy)]
	var image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	image.fill(Color.ORANGE)
	assert(image.save_png(src.path_join("Ink.png")) == OK)
	assert(image.save_jpg(src.path_join("Ink.jpeg")) == OK)
	assert(not tool.valid_folder("res://../") and not tool.valid_folder("res://.godot") and not tool.valid_folder(src))
	assert(tool.copy_files(PackedStringArray([first]), folder.path_join("missing")).errors.size() == 1)
	lib.choose_source(0)
	lib.search.text="no-file-matches"
	if lib.folders.item_count>1:lib.folders.select(1)
	lib.rebuild()
	await preload("edit20_palette_check.gd").click_button(tree, tool.button)
	assert(tool.picker.visible and tool.picker.file_mode == EditorFileDialog.FILE_MODE_OPEN_FILES)
	tool.picker.hide()
	tool.picker.files_selected.emit(PackedStringArray([first]))
	for i in 4:await tree.process_frame
	assert(tool.destination.visible and tool.destination.access == EditorFileDialog.ACCESS_RESOURCES)
	tool.destination.hide()
	tool.destination.canceled.emit()
	tool.destination.dir_selected.emit(folder)
	assert(tool.pending.is_empty() and not FileAccess.file_exists(file) and lib.search.text=="no-file-matches")
	tool.button.pressed.emit()
	tool.picker.hide()
	tool.picker.files_selected.emit(PackedStringArray([first, other, src.path_join("Busy.svg"), src.path_join("Ink.png"), src.path_join("Ink.jpeg"), "res://samples/tie.svg", src.path_join("Bad.svg"), src.path_join("Missing.jpg")]))
	for i in 4:await tree.process_frame
	tool.destination.hide()
	tool.destination.dir_selected.emit(folder)
	var result = tool.last_result
	assert(lib.search.text.is_empty() and lib.folders.selected==0)
	assert(result.added.size() == 3 and result.skipped.size() == 3 and result.errors.size() == 2, str(result))
	assert(FileAccess.get_sha256(file) == prior[0] and FileAccess.get_sha256(busy) == prior[2])
	assert(FileAccess.get_sha256(first) == prior[0] and FileAccess.get_sha256(other) == prior[1])
	assert(not FileAccess.file_exists(folder.path_join("tie.svg")) and not FileAccess.file_exists(folder.path_join("Bad.svg")))
	for i in 450:
		await tree.process_frame
		if tool.report.visible and find(lib, file) >= 0 and find(lib, folder.path_join("Ink.jpeg")) >= 0:break
	assert(tool.report.visible and find(lib, file) >= 0 and find(lib, folder.path_join("Ink.png")) >= 0 and find(lib, folder.path_join("Ink.jpeg")) >= 0, tool.report.dialog_text)
	tool.report.hide()
	assert(undo.get_version() == v and scene.get_child_count() == count)
	print("PASS Edit17: Library import, cancellation, source and destination collisions, existing project file, errors and rescan without scene edits")

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root()!=null:break
	for i in 60:await tree.process_frame
	var scene=EditorInterface.get_edited_scene_root()
	assert(scene.scene_file_path=="res://Workshop.tscn" and scene.get_child_count()==0)
	EditorInterface.set_main_screen_editor("Edit")
	for i in 15:await tree.process_frame
	var w=h.edit_screen
	var c=w.canvas
	var lib=h.workspace.library
	var r=h.reimporter
	var file="res://samples/tie.svg"
	var rev="res://examples/Tie/import06_tie_revised.svg"
	var sha=FileAccess.get_sha256(file)
	var rev_sha=FileAccess.get_sha256(rev)
	assert(w.active and ResourceLoader.load(file) is Texture2D)
	# FileSystem SVG drops now share Add File with the library. Hovering is inert.
	assert(c._can_drop_data(c.size*0.5,{"type":"files","files":PackedStringArray([file])}))
	assert(scene.get_child_count()==0)
	w.create_figure.pressed.emit()
	var fig=h.chosen
	assert(fig.has_meta("atelier_group"))
	w.folder_button.pressed.emit()
	var folder=h.chosen
	assert(folder.get_parent()==fig)
	h.change(fig,"transform",fig.transform,Transform2D(0.13,Vector2(1.11,0.87),0,Vector2(29,21)),"Source fixture Figure")
	h.change(folder,"transform",folder.transform,Transform2D(-0.2,Vector2(0.92,1.08),0,Vector2(18,9)),"Source fixture folder")
	lib.dock.make_visible()
	# One catalog source, two visible families; switching does not insert artwork.
	assert(lib.collection_buttons.size()==2 and not lib.source.visible and lib.source_filter.visible)
	var before_library=scene.get_child_count()
	lib.collection_buttons[1].pressed.emit()
	assert(lib.source.selected==lib.CLIPS and lib.collection_buttons[1].button_pressed)
	assert(lib.source_filter.get_popup().item_count==2)
	lib.source_filter.get_popup().id_pressed.emit(lib.PRESETS)
	assert(lib.source.selected==lib.PRESETS)
	lib.collection_buttons[0].pressed.emit()
	assert(lib.source.selected==1 and lib.collection_buttons[0].button_pressed)
	lib.source_filter.get_popup().id_pressed.emit(0)
	assert(lib.source.selected==0 and lib.source_filter.get_popup().item_count>=4)
	lib.collection_buttons[1].pressed.emit()
	assert(lib.source.selected==lib.PRESETS)
	lib.collection_buttons[0].pressed.emit()
	assert(lib.source.selected==0 and scene.get_child_count()==before_library)
	var library_generation=lib.generation
	lib.collection_buttons[0].pressed.emit()
	lib.source_filter.get_popup().id_pressed.emit(0)
	assert(lib.generation==library_generation and lib.collection_buttons[0].button_pressed)
	print("PASS Edit17: two library families remember their selected catalog, share one insertion route and do not change the scene")
	lib.rebuild()
	assert(lib.folders.visible and lib.folders.item_count>1)
	await project_import(h,lib,scene)
	for j in lib.folders.item_count:
		if lib.folders.get_item_metadata(j)==file.get_base_dir():
			lib.folders.select(j)
			lib.folders.item_selected.emit(j)
			break
	assert(lib.folders.selected>0 and find(lib,file)>=0)
	lib.folders.select(0)
	lib.search.text="tie.svg"
	lib.rebuild()
	var index=find(lib,file)
	assert(index>=0)
	lib.list.select(index)
	lib.update_state()
	assert(lib.badge_for(file)=="SVG" and lib.info.text.begins_with("SVG"))
	assert(lib.info.tooltip_text==file and file not in lib.info.text)
	c.zoom_at(c.size*0.5,1.15)
	c.offset+=Vector2(37,-19)
	var point=c.size*0.5+Vector2(25,-14)
	var world=c.camera().affine_inverse()*point
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(scene))
	var version=undo.get_version()
	var data=lib.payload_for(index)
	assert(data!=null and data.destination==folder and c._can_drop_data(point,data))
	c._drop_data(point,data)
	var unit=h.chosen
	assert(unit.get_parent()==folder and unit.svg_source.file==file and center(h,unit).distance_to(world)<0.001)
	assert(undo.get_version()==version+1 and unit.has_node("Tie/Blade/Silk") and unit.has_node("Tie/Knot/Cap"))
	var silk=unit.get_node("Tie/Blade/Silk")
	var light=unit.get_node("Tie/Blade/Light")
	assert(silk is Art and silk.document.shapes[0].curve!=null)
	var source_id=unit.svg_source.id
	var silk_id=silk.document.item_id
	var silk_ids=silk.document.shapes[0].point_ids.duplicate()
	print("PASS Edit17: Godot SVG loads Texture2D natively; explicit Atelier drop builds editable named tree in transformed selected folder at view-correct position")
	NativeHistory.run(w)
	assert(folder.get_child_count()==0)
	NativeHistory.run(w,true)
	assert(unit.get_parent()==folder and center(h,unit).distance_to(world)<0.001 and unit.svg_source.id==source_id)
	assert(silk.document.item_id==silk_id and silk.document.shapes[0].point_ids==silk_ids)
	print("PASS Edit17: insertion and placement are one Undo/Redo action; restored same source and IDs")
	# Rejected stale payload and a locked destination never insert any object.
	h.focus(folder)
	data=lib.payload_for(index)
	folder.set_meta("_edit_lock_",true)
	h.sync()
	version=undo.get_version()
	assert(not c._can_drop_data(point,data))
	c._drop_data(point,data)
	assert(folder.get_child_count()==1 and undo.get_version()==version)
	folder.remove_meta("_edit_lock_")
	h.focus(fig)
	assert(not c._can_drop_data(point,data))
	print("PASS Edit17: lock and stale destination reject drop without mutation")
	# Actual existing node tool changes Light, while Silk retains a real key.
	h.focus(light)
	w.choose("nodes")
	assert(h.nodes.art==light and h.nodes.active==0)
	var mat=h.nodes.matrix()
	var old_light=light.document.shapes[0].curve.get_point_position(0)
	var local_light=old_light+Vector2(2,1)
	h.snap.magnet.button_pressed=false
	drag(c,mat*old_light,mat*local_light)
	assert(light.document.shapes[0].curve.get_point_position(0).is_equal_approx(local_light))
	var light_doc=light.document
	w.choose("pick")
	h.focus(silk)
	w.choose("keys")
	var k=h.keys
	assert(k.panel.is_visible_in_tree() and w.mode=="keys")
	UI.choose(k.source,k.source.item_count-1)
	k.title.text="Ключ галстука"
	UI.press(k.panel,LocaleText.t("Назначить"))
	assert(k.bound() and k.editing())
	k.number.value=50
	var shape=silk.document.shapes[0]
	var p=k.xf()*silk.anchors(shape)[0]
	drag(c,p,p+Vector2(4,3))
	assert(k.keys().has(50))
	var key_data=silk.parameters.duplicate(true)
	version=undo.get_version()
	w.refresh()
	assert(w.source_button.disabled and w.svg_button.disabled and lib.payload_for(index)==null)
	r.apply()
	assert(undo.get_version()==version and silk.parameters==key_data)
	w.end_key_button.pressed.emit()
	w.choose("pick")
	h.focus(silk)
	assert(r.source_for(silk)==unit and not w.source_button.disabled)
	w.source_button.pressed.emit()
	assert(r.panel.is_visible_in_tree() and r.current()==unit)
	r.dialog.file_selected.emit(rev)
	assert(not r.accept.disabled,r.report.text)
	# Preview is read only; a newly locked descendant blocks commit.
	version=undo.get_version()
	light.set_meta("_edit_lock_",true)
	r.accept.pressed.emit()
	assert(undo.get_version()==version and unit.svg_source.file==file)
	light.remove_meta("_edit_lock_")
	r.dialog.file_selected.emit(rev)
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(unit.svg_source.file==rev and unit.svg_source.id==source_id and silk.document.item_id==silk_id and silk.document.shapes[0].point_ids==silk_ids)
	assert(silk.parameters==key_data and light.document==light_doc and silk.document.shapes[0].fill.is_equal_approx(Color("#1b8896")))
	assert(undo.get_version()==version+1 and FileAccess.get_sha256(file)==sha and FileAccess.get_sha256(rev)==rev_sha)
	print("PASS Edit17: local node edit + real key preserved; descendant-source reimport preview/lock guard; compatible geometry/color one action; source files untouched")
	NativeHistory.run(w)
	assert(unit.svg_source.file==file and silk.parameters==key_data and light.document==light_doc)
	NativeHistory.run(w,true)
	assert(unit.svg_source.file==rev and silk.document.shapes[0].point_ids==silk_ids and silk.parameters==key_data)
	print("PASS Edit17: reimport Undo/Redo retains local authored geometry and keys")
	# Add one explicit point in a new revision. Existing matcher supplies
	# unchanged pairs, user confirms one pair using its real click callback.
	var topo_path="res://tests/proof/Edit17Topo_%d.svg"%Time.get_ticks_usec()
	write_file(topo_path,FileAccess.get_file_as_string(rev).replace("L210 372","L208 370 L210 372"))
	h.focus(silk)
	w.source_button.pressed.emit()
	r.dialog.file_selected.emit(topo_path)
	assert(r.tasks.has("Silk"),r.report.text)
	var row=r.tasks.keys().find("Silk")
	r.choices.get_popup().id_pressed.emit(row)
	for i in 8:await tree.process_frame
	var m=r.matcher
	assert(m.old!=null and m.fresh!=null and m.hits[0].size()>2 and m.hits[1].size()>2 and m.pairs.has(0))
	match_click(m,m.hits[0][0],MOUSE_BUTTON_RIGHT)
	assert(not m.pairs.has(0))
	match_click(m,m.hits[0][0])
	match_click(m,m.hits[1][0])
	assert(m.pairs.get(0)==0)
	r.window.confirmed.emit()
	r.window.hide()
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	var mapped=silk.document.shapes[0].point_ids
	assert(unit.svg_source.file==topo_path and mapped.size()==silk_ids.size()+1 and Array(silk_ids).all(func(id):return mapped.has(id)))
	assert(silk.parameters.values()[0].tracks.Silk.has(50) and silk.parameters.values()[0].tracks.Silk[50].size()==mapped.size())
	assert(light.document==light_doc)
	print("PASS Edit17: explicit existing correspondence dialog maps added anchor and remaps key while retaining old IDs")
	# Copy the whole Figure through the selection menu.
	w.choose("pick")
	h.focus(fig)
	lib.update_state()
	assert(not lib.copy_template.disabled)
	lib.selection_menu()
	assert(lib.context.visible and lib.context.get_popup().get_item_index(2)>=0)
	lib.context.get_popup().id_pressed.emit(2)
	var clone=h.chosen
	assert(clone!=fig and clone.has_meta("atelier_group"))
	var copy_unit=clone.get_node("Folder/tie")
	var copy_silk=copy_unit.get_node("Tie/Blade/Silk")
	assert(copy_unit.svg_source.id!=unit.svg_source.id and copy_silk.document.item_id!=silk.document.item_id and copy_silk.document.shapes[0]!=silk.document.shapes[0] and copy_silk.parameters==silk.parameters)
	assert(r.source_for(copy_silk)==copy_unit)
	print("PASS Edit17: existing independent Figure template copy retains key data, remaps provenance and resolves clone source")
	# A separate external SVG with no explicit path IDs cannot be guessed.
	var anon_a="res://tests/proof/Edit17AnonA_%d.svg"%Time.get_ticks_usec()
	var anon_b="res://tests/proof/Edit17AnonB_%d.svg"%Time.get_ticks_usec()
	write_file(anon_a,'<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><path d="M10 10 L80 10 L80 80 Z" fill="#abccde"/></svg>')
	write_file(anon_b,'<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><path d="M12 12 L85 12 L80 80 Z" fill="#fabacd"/></svg>')
	h.focus(folder)
	w.svg_button.pressed.emit()
	h.dialog.hide()
	h.dialog.file_selected.emit(anon_a)
	var anon=h.chosen
	assert(anon!=unit and anon.get_parent()==folder and anon.svg_source.items.size()==1)
	var anon_art=anon.get_child(0)
	var anon_doc=anon_art.document
	w.source_button.pressed.emit()
	r.dialog.file_selected.emit(anon_b)
	assert(r.accept.disabled and r.report.text.contains("ID"))
	r.accept.pressed.emit()
	assert(anon.svg_source.file==anon_a and anon_art.document==anon_doc)
	print("PASS Edit17: explicit file dialog imports into chosen folder; anonymous paths are never guessed on reimport")
	w.choose("pick")
	var save="res://tests/proof/Edit17_%d_%d.tscn"%[int(Time.get_unix_time_from_system()*1000),Time.get_ticks_usec()]
	var unit_path=str(scene.get_path_to(unit))
	var silk_path=str(scene.get_path_to(silk))
	var final_params=silk.parameters.duplicate(true)
	EditorInterface.save_scene_as(save,false)
	for i in 8:await tree.process_frame
	EditorInterface.reload_scene_from_path(save)
	for i in 25:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	var ru=reopened.get_node(unit_path)
	var rs=reopened.get_node(silk_path)
	assert(ru.svg_source.id==source_id and ru.svg_source.file==topo_path and rs.document.item_id==silk_id and rs.document.shapes[0].point_ids==mapped and rs.parameters==final_params and r.source_for(rs)==ru)
	assert(FileAccess.get_sha256(file)==sha and FileAccess.get_sha256(rev)==rev_sha)
	print("PASS Edit17: actual Save Scene As/reload preserves source hierarchy, mappings, key data, IDs and source files")
	tree.quit(0)
