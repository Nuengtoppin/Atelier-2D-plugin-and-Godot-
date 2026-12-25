@tool
extends RefCounted
const I=preload("edit09_check.gd")
const SCENE="res://examples/Sleeve/SleeveStudio07.tscn"

static func frames(tree,n=12):
	for i in n:await tree.process_frame

# Run in a disposable project copy, with each save and reopen in a separate
# process. Do not remove the editor's saved layout between the two runs.
# Restore mode NEVER calls set_main_screen_editor(), fit(), or opens a scene.
static func check(h):
	var tree=h.get_tree()
	var args=OS.get_cmdline_user_args()
	var mode=""
	for s in ["--save-edit","--save-2d","--save-3d","--restore-edit","--restore-2d","--restore-3d"]:
		if s in args:mode=s
	assert(not mode.is_empty())
	var screen_events=[]
	h.main_screen_changed.connect(func(name):screen_events.append(name))
	tree.root.size=Vector2i(1920,1080)
	for i in 300:
		await tree.process_frame
		if is_instance_valid(EditorInterface.get_edited_scene_root()):break
	await frames(tree,60)
	var root=EditorInterface.get_edited_scene_root()
	assert(is_instance_valid(root) and root.scene_file_path==SCENE and root.is_inside_tree())
	tree.root.size=Vector2i(1920,1080)
	await frames(tree,35)
	var w=h.edit_screen
	var c=w.canvas
	var a=root.get_node("Figure/sleeve/Sleeve/Cloth/Motif")
	var b=root.get_node("Figure_Copy/sleeve/Sleeve/Cloth/Motif")
	var undo=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var v=undo.get_version()
	var doc=a.document
	var is_edit=mode.ends_with("edit")
	if mode.begins_with("--save"):
		# The real editor owns selection and saves its own layout. We don't
		# serialize the screen name to config or manufacture any native state.
		EditorInterface.set_main_screen_editor("Edit" if is_edit else ("2D" if mode.ends_with("2d") else "3D"))
		await frames(tree,40)
		h.queue_save_layout()
		await tree.create_timer(2.0).timeout
	if is_edit:
		assert(h.edit_screen_ready and h.edit_screen_requested and w.active and w.is_visible_in_tree() and c.is_processing())
		assert(w.current_scene==root and c.scene==root and c.draw_pass>0)
		assert(c.rendered_ids.has(a.get_instance_id()) and c.rendered_ids.has(b.get_instance_id()))
		assert(not w.initial_fit_pending and c.size.x>100 and c.size.y>100 and w.get_global_rect().encloses(c.get_global_rect()))
		for art in [a,b]:assert(Rect2(Vector2.ZERO,c.size).has_point(I.find_hit(h,art)),"Both reopened sleeve drawings must fit without manual F")
	else:
		assert(not w.active and not h.edit_screen_requested and not c.is_processing() and not w.is_visible_in_tree())
		assert(h.pen.style_row.get_parent()!=w.style_slot and h.brush_quick.bar.get_parent()!=w.brush_slot)
	assert(a.document==doc and undo.get_version()==v and EditorInterface.get_edited_scene_root()==root)
	print("STARTUP ",mode," editor ",tree.root.size," canvas ",c.size," signal events ",screen_events," active ",w.active," count ",c.rendered_ids.size()," fit pending ",w.initial_fit_pending)
	print("PASS Edit22 startup: ",mode," real editor state and same reopened resource; no forced restore switch or manual fit")
