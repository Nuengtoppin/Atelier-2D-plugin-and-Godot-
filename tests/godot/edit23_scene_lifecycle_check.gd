@tool
extends RefCounted
const E=preload("edit22_library_check.gd")
const SOURCE="res://examples/Sleeve/SleeveStudio07.tscn"
const OTHER="res://examples/Studies/Keys.tscn"

static func frames(tree,n=15):
	for i in n:await tree.process_frame

static func check(h):
	var tree=h.get_tree()
	var original=await E.wait_scene(tree,SOURCE)
	tree.root.size=Vector2i(1920,1080)
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,40)
	var w=h.edit_screen
	var c=w.canvas
	assert(w.active and w.current_scene==original and c.scene==original and c.is_processing())
	var lib=h.workspace.library
	lib.scan()
	var version=Engine.get_version_info()
	if version.major>4 or (version.major==4 and version.minor>=8):
		# 4.8 emits this object-editor callback on deselection while the main
		# screen remains selected. It must not hide the visible dock.
		h._make_visible(false)
		assert(w.active and w.is_visible_in_tree() and c.is_processing())
		h._make_visible(true)
		assert(w.active and c.scene==original)
	print("PASS Edit23 lifecycle: active workspace survives legacy object visibility on 4.8; 4.7 uses legacy screen callback")
	assert(lib.open_original(OTHER))
	var other=await E.wait_scene(tree,OTHER)
	assert(w.active and w.is_visible_in_tree() and w.current_scene==other and c.scene==other and c.is_processing())
	assert(h.picking.canvas_scene==other)
	assert(lib.open_original(SOURCE))
	var source=await E.wait_scene(tree,SOURCE)
	assert(w.active and w.current_scene==source and c.scene==source and h.picking.canvas_scene==source and c.rendered_ids.size()>0)
	print("PASS Edit23 lifecycle: two actual Library Open operations keep Edit and bind its canvas/picking to each new scene without forced switching")
	EditorInterface.set_main_screen_editor("2D")
	await frames(tree)
	assert(not w.active and not c.is_processing() and not w.is_visible_in_tree())
	EditorInterface.set_main_screen_editor("3D")
	await frames(tree)
	assert(not w.active and not c.is_processing() and not w.is_visible_in_tree())
	EditorInterface.set_main_screen_editor("Edit")
	await frames(tree,30)
	assert(w.active and w.current_scene==source and c.scene==source and c.is_processing())
	print("PASS Edit23 lifecycle: genuine 2D and 3D changes still deactivate Edit; returning binds current scene")
