@tool
extends RefCounted

# A test copy of a source file is used only while adding the drawing. The
# editor and runtime reopen the saved artwork without that source available.
const UI=preload("xy_pin_check.gd")
const History=preload("native_history_check_helper.gd")
const Adapter=preload("res://addons/atelier/editor/file_adapter.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")
const OUT="res://tests/proof/Q12Document.tscn"
const RECORD="res://tests/proof/Q12.bin"

static func snapshot(root,required=true):
	var paths=[]
	var nodes=[]
	var points=0
	var handles=0
	var gradients=0
	for n in root.find_children("*","Node2D",true,false):
		nodes.append([str(root.get_path_to(n)),n.transform,n.modulate,n.visible])
		if not n is Adapter.Art:continue
		for s in n.document.shapes:
			paths.append([s.svg_id,s.compound_owner,Array(s.point_ids),Diff.signature(s),s.line_style,s.contour_name,s.ink_visible,s.width_profile,s.curve_smoothing])
			if s.fill_gradient or s.stroke_gradient:gradients+=1
			if not s.curve:continue
			points+=s.curve.point_count
			for i in s.curve.point_count:
				if s.curve.get_point_in(i)!=Vector2.ZERO:handles+=1
				if s.curve.get_point_out(i)!=Vector2.ZERO:handles+=1
	if not required:return [nodes,paths]
	print("AUDIT nodes=",nodes.size()," paths=",paths.size()," vertices=",points," handles=",handles," gradients=",gradients)
	assert(not paths.is_empty() and points>0)
	return [nodes,paths]

static func compare(root):
	var input=FileAccess.open(RECORD,FileAccess.READ)
	var expected=input.get_var()
	var current=snapshot(root)
	for i in 2:
		assert(current[i].size()==expected[i].size())
		for j in current[i].size():
			assert(Diff.equal(current[i][j],expected[i][j]),"Changed %s %d"%[["node","path"][i],j])
	print("PASS Q12 hierarchy, transforms, Bezier handles, IDs, gradient stops and RGBA survive without the source")

static func shot(tree,name):
	if DisplayServer.get_name()=="headless":return
	# The idle editor can stop emitting frame_post_draw once all changes
	# have been painted. Read the resulting viewport after the UI settles.
	await UI.frames(tree,4)
	assert(tree.root.get_texture().get_image().save_png("res://tests/proof/Q12-"+name+".png")==OK)

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,44)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,20)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	if root.scene_file_path==OUT:
		compare(root)
		w.canvas.fit()
		await UI.frames(tree)
		await shot(tree,"reopen")
		tree.quit()
		return
	assert(root.scene_file_path=="res://Workshop.tscn" and not root.get_child_count())
	var bad="user://binary-"+str(OS.get_process_id())+".swf"
	var buffer=FileAccess.open(bad,FileAccess.WRITE)
	buffer.store_buffer(PackedByteArray([67,87,83,31,255,255,255,255,60,0,234,1]))
	buffer.close()
	assert("SWF" in Adapter.prepare(bad,"auto").get("error",""))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad))
	var source=OS.get_environment("ATELIER_Q12_SOURCE")
	var fixture=source.is_empty()
	if fixture:source="res://tests/animate/neutral_fixture.svg"
	var temp="user://sample-"+str(Time.get_ticks_usec())+"."+source.get_extension()
	assert(DirAccess.copy_absolute(ProjectSettings.globalize_path(source),ProjectSettings.globalize_path(temp))==OK)
	var files=w.add_file
	# Guide detection must not silently erase the original artwork. Check the
	# actual Add File choice, then deliberately opt in and confirm both routes.
	var guides="user://q12-guides-"+str(Time.get_ticks_usec())+".svg"
	var gf=FileAccess.open(guides,FileAccess.WRITE)
	gf.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><g id="guide"><circle id="anchor" cx="20" cy="30" r="5" fill="none" stroke="black"/></g><rect id="visible" x="35" y="35" width="20" height="20" fill="red"/></svg>')
	gf.close()
	for convert in [false,true]:
		files.open()
		h.dialog.hide()
		h.dialog.files_selected.emit(PackedStringArray([guides]))
		await UI.frames(tree,6)
		assert(files.question.visible and files.markers.visible and not files.markers.button_pressed)
		files.markers.button_pressed=convert
		files.question.confirmed.emit()
		await UI.frames(tree,6)
		var anchor_art=null
		for n in root.find_children("*","Node2D",true,false):
			if n is Adapter.Art and n.document.shapes[0].svg_id=="anchor":anchor_art=n
		assert(anchor_art!=null and anchor_art.visible!=convert)
		assert(root.find_children("*","Marker2D",true,false).any(func(n):return n.has_meta("atelier_svg_anchor"))==convert)
		assert(History.native(w) and root.get_child_count()==0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(guides))
	print("PASS Q12 guide outlines visible by default; Marker2D conversion only on explicit opt-in")
	files.open()
	h.dialog.hide()
	h.dialog.files_selected.emit(PackedStringArray([temp]))
	await UI.frames(tree,6)
	if files.question.visible:
		print("CHOICE ",files.mode.get_selected_metadata()," compositions=",files.symbol.item_count," selected=",files.symbol.selected)
		assert(files.mode.get_selected_metadata() in ["vector","animate"])
		files.question.confirmed.emit()
	await UI.frames(tree)
	assert(root.get_child_count()>0,files.last_report)
	var data=snapshot(root).duplicate(true)
	if fixture:assert(data[1].size()==5)
	assert(History.native(w) and root.get_child_count()==0)
	assert(History.native(w,true) and Diff.equal(data,snapshot(root)))
	print("PASS Q12 Add File opens editable paths and keeps all original data on Undo/Redo")
	w.canvas.fit()
	await UI.frames(tree)
	await shot(tree,"edit")
	var file=FileAccess.open(RECORD,FileAccess.WRITE)
	file.store_var(data)
	file.close()
	EditorInterface.save_scene_as(OUT,false)
	await UI.frames(tree,12)
	assert(ResourceLoader.exists(OUT))
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))==OK)
	var disk=ResourceLoader.load(OUT,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	compare(disk)
	disk.free()
	tree.quit()
