@tool
extends RefCounted

const Art=preload("res://addons/atelier/runtime/art.gd")

static func mouse(host,p,pressed):
	var e=InputEventMouseButton.new()
	e.position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=pressed
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	return host._forward_canvas_gui_input(e)

static func click(host,p):
	assert(mouse(host,p,true))
	assert(mouse(host,p,false))

static func drag(host,a,b):
	assert(mouse(host,a,true))
	var move=InputEventMouseMotion.new()
	move.position=b
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	assert(host._forward_canvas_gui_input(move))
	assert(mouse(host,b,false))

static func screen(art,p):
	return art.get_viewport_transform()*art.global_transform*p

static func snapshot(art):
	var s=art.document.shapes[0]
	var coords=[]
	for p in art.contour(s):
		coords.append([p.x,p.y])
	return {"coords":coords,"ids":Array(s.point_ids),"fill":s.fill.to_html(true),"stroke":s.stroke.to_html(true),"width":s.width}

static func check(host):
	var tree=host.get_tree()
	for i in 45:await tree.process_frame
	EditorInterface.set_main_screen_editor("2D")
	var w=host.workspace
	w.layers.show()
	var root=EditorInterface.get_edited_scene_root()
	assert(root.scene_file_path=="res://Empty.tscn" and root.get_child_count()==0)
	var lib=w.library
	lib.dock.make_visible()
	lib.scan()
	var found=-1
	for i in lib.list.item_count:
		if lib.list.get_item_metadata(i)=="res://Badge.svg":found=i
	assert(found>=0 and not lib.insert.disabled)
	lib.list.select(found)
	lib.list.item_selected.emit(found)
	lib.insert.pressed.emit()
	var unit=host.chosen
	assert(unit and unit.name=="Badge")
	var shell=unit.get_node("Badge/Shell")
	var motif=unit.get_node("Badge/Motif")
	assert(shell is Art and motif is Art)
	assert(shell.document.shapes[0].svg_id=="Shell")
	print("PASS portable editor: blank recipient imports its own SVG through Library, two editable Art paths")
	# Artist edits one imported path directly on canvas, then Undo/Redo.
	w.run("pick")
	click(host,screen(shell,Vector2(154,179)))
	assert(host.chosen==shell)
	w.run("nodes")
	host.snap.magnet.button_pressed=false
	var s=shell.document.shapes[0]
	var ids=s.point_ids.duplicate()
	var a=screen(shell,s.matrix*s.curve.get_point_position(0))
	var next=a+Vector2(-13,-7)
	var old=s.curve.get_point_position(0)
	drag(host,a,next)
	assert(shell.document.shapes[0].curve.get_point_position(0)!=old)
	assert(shell.document.shapes[0].point_ids==ids)
	var moved=shell.document.shapes[0].curve.get_point_position(0)
	var undo=host.get_undo_redo()
	var history=undo.get_history_undo_redo(undo.get_object_history_id(root))
	assert(history.undo() and shell.document.shapes[0].curve.get_point_position(0)==old)
	assert(history.redo() and shell.document.shapes[0].curve.get_point_position(0)==moved)
	host.pen.style_sync()
	assert(host.pen.style_target()==shell.document.shapes[0])
	host.pen.fill.color=Color(0.13,0.65,0.44,0.9)
	host.pen.width.value=7
	host.pen.apply_style.pressed.emit()
	assert(shell.document.shapes[0].fill==Color(0.13,0.65,0.44,0.9) and shell.document.shapes[0].width==7)
	print("PASS portable editor: real canvas node drag; Undo/Redo and shared style controls update independent stable source IDs")
	# Deform both layers using the existing shared Warp tool. No scripted model edits.
	w.run("pick")
	host.focus(unit)
	w.layers.run("warp")
	var wt=host.warp_tool
	assert(wt.active and wt.valid() and wt.members.size()==2)
	assert(shell.warp and shell.warp==motif.warp)
	var cage=wt.warp.grid.duplicate(true)
	var wp=wt.points()
	var middle=int(wp.size()/2)
	var baseline=shell.contour(shell.document.shapes[0])
	drag(host,wp[middle],wp[middle]+Vector2(12,9))
	assert(wt.warp.grid!=cage and shell.contour(shell.document.shapes[0])!=baseline)
	w.run("pick")
	print("PASS portable editor: shared Warp created by actual tool, cage dragged through input callbacks")
	var expected={"Shell":snapshot(shell),"Motif":snapshot(motif)}
	EditorInterface.save_scene_as("res://BadgeAuthored.tscn",false)
	assert(FileAccess.file_exists("res://BadgeAuthored.tscn"))
	var f=FileAccess.open("res://portable_expected.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(expected))
	f.close()
	EditorInterface.open_scene_from_path("res://Empty.tscn")
	for i in 12:await tree.process_frame
	EditorInterface.open_scene_from_path("res://BadgeAuthored.tscn")
	for i in 12:await tree.process_frame
	EditorInterface.reload_scene_from_path("res://BadgeAuthored.tscn")
	for i in 12:await tree.process_frame
	var reopened=EditorInterface.get_edited_scene_root()
	assert(reopened.scene_file_path=="res://BadgeAuthored.tscn")
	for art_name in expected:
		var art=reopened.get_node("Figure/Badge/Badge/"+art_name)
		assert(snapshot(art)==expected[art_name],"Reopened art mismatch: "+art_name)
	print("PASS portable editor: real Save Scene As and editor reopen preserve geometry, IDs and style exactly")
	tree.quit(0)
