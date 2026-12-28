@tool
extends EditorPlugin
const L10n = preload("editor/localization.gd")

const SceneLink=preload("editor/scene_link.gd")
const Art=preload("runtime/art.gd")
const Layer=preload("runtime/layer.gd")
var rig=preload("editor/rig.gd").new()
var tree_tools=preload("editor/tree_tools.gd").new()
var influences=preload('editor/influences.gd').new()
var patch_tool=preload('editor/patch_tool.gd').new()
var keys=preload('editor/keys.gd').new()
var group_keys=preload('editor/group_keys.gd').new()
var weights=preload("editor/weights.gd").new()
var line_keys=preload("editor/line_keys.gd").new()
var line_style=preload("editor/line_style.gd").new()
var pen=preload("editor/pen.gd").new()
var snap=preload("editor/snap.gd").new()
var brush_quick=preload("editor/quick_brush.gd").new()
var nodes=preload("editor/nodes.gd").new()
var workspace=preload("editor/workspace.gd").new()
var effect_context=preload("editor/effect_context.gd").new()
var picking=preload("editor/selection.gd").new()
var warp_tool=preload("editor/warp_tool.gd").new()
var surface=preload("editor/surface_tool.gd").new()
var joins=preload("editor/joins.gd").new()
var motors=preload("editor/motors.gd").new()
var clips=preload("editor/clips.gd").new()
var reimporter=preload("editor/reimport.gd").new()
var menu:=HBoxContainer.new()
var dialog:=EditorFileDialog.new()
var chosen:Node
var target:Node
var move_tool:Button
var frame=preload("editor/frame.gd").new()
var reset_button:Button
var subject:Node2D
var folder:Node2D
var label:=Label.new()
var dev_harness:RefCounted
var edit_screen=preload("editor/edit_screen.gd").new()
var context_inspector=preload("editor/context_inspector.gd").new()
var edit_screen_ready=false
var edit_screen_requested=false
var edit_visibility_pending=false
var restoring_layout=false

# Legacy native canvas routes are retained exclusively for explicit project-local QA.
func legacy_canvas_enabled()->bool:
	return dev_harness!=null and dev_harness.has_method("legacy_canvas_enabled") and dev_harness.legacy_canvas_enabled()

func atelier_input_active()->bool:
	return edit_screen.active or legacy_canvas_enabled()

# Optional development entry point. Production only handles known, explicitly
# provided command-line forms; the project-local harness is not a dependency.
func setup_optional_dev_harness():
	var path="res://tests/godot/atelier_dev_harness.gd"
	if not FileAccess.file_exists(path):path="res://atelier_dev_harness.gd"
	if not FileAccess.file_exists(path):return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--atelier-") or arg.ends_with("-check") or arg.ends_with("-test") or arg in ["--design","--workshop-drawing","--workshop-polish","--tie-workflow-integrated","--bake-editor","--demo20"]:
			var script=load(path)
			if script and script.can_instantiate():
				dev_harness=script.new()
				dev_harness.bootstrap(self)
			return

func button(text,callback):
	var btn:=Button.new()
	btn.text=text
	btn.pressed.connect(callback)
	menu.add_child(btn)
	return btn

func _enter_tree():
	var quality_key=Art.ScreenRenderer.QUALITY_SETTING
	if not ProjectSettings.has_setting(quality_key):ProjectSettings.set_setting(quality_key,true)
	ProjectSettings.set_initial_value(quality_key,true)
	ProjectSettings.add_property_info({"name":quality_key,"type":TYPE_BOOL,"hint":PROPERTY_HINT_NONE})
	# Subscribe before mounting: the editor may restore its tabs during startup.
	# Do not operate the workspace until all its dependent tools are ready.
	main_screen_changed.connect(_on_main_screen_changed)
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()
	setup_optional_dev_harness()
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU,menu)
	workspace.setup(self)
	picking.setup(self)
	menu.add_child(dialog)
	rig.setup(self)
	pen.setup(self)
	nodes.setup(self)
	weights.setup(self)
	keys.setup(self)
	group_keys.setup(self)
	patch_tool.setup(self)
	influences.setup(self)
	tree_tools.setup(self)
	warp_tool.setup(self)
	reimporter.setup(self)
	clips.setup(self)
	motors.setup(self)
	joins.setup(self)
	surface.setup(self)
	brush_quick.setup(self)
	workspace.ready()
	effect_context.setup(self)
	edit_screen.hide()
	edit_screen.visibility_changed.connect(_queue_edit_visibility_check)
	EditorInterface.get_editor_main_screen().add_child(edit_screen)
	edit_screen.setup(self)
	line_keys.setup(self)
	line_style.setup(self)
	nodes.picker.item_selected.connect(_path_changed)
	context_inspector.setup(self)
	add_inspector_plugin(context_inspector)
	frame.viewport_adapter=viewport_for
	picking.multi.viewport_adapter=viewport_for
	if dev_harness:dev_harness.ready()
	pen.enabled.toggled.connect(func(on):
		if on:
			weights.stop()
			nodes.toggle.button_pressed=false
			stop_move()
			rig.select(rig.OFF))
	nodes.toggle.toggled.connect(func(on):
		if on:
			weights.stop()
			pen.enabled.button_pressed=false
			stop_move()
			rig.select(rig.OFF))
	rig.mode.item_selected.connect(func(_i):
		warp_tool.stop()
		picking.clear()
		influences.stop()
		patch_tool.stop()
		keys.stop()
		weights.stop()
		stop_move()
		stop_drawing())
	get_undo_redo().version_changed.connect(history_changed)
	EditorInterface.get_selection().selection_changed.connect(sync)
	scene_changed.connect(_on_scene_changed)
	scene_saved.connect(_restore_saved_timeline)
	edit_screen_ready=true
	_request_edit_screen(edit_screen_requested)
	_queue_edit_visibility_check()
	sync.call_deferred()
	if dev_harness:dev_harness.late()

func _path_changed(_idx):
	var a=nodes.art
	if not is_instance_valid(a) or nodes.active<0 or nodes.active>=a.document.shapes.size():return
	var s=a.document.shapes[nodes.active]
	workspace.layers.ink_rows.focus_effects(self,a,s,false)
	workspace.layers.schedule()
	if edit_screen.active:edit_screen.refresh()

func _exit_tree():
	line_style.close()
	remove_inspector_plugin(context_inspector)
	context_inspector.close()
	edit_screen_ready=false
	edit_screen_requested=false
	edit_visibility_pending=false
	if scene_saved.is_connected(_restore_saved_timeline):scene_saved.disconnect(_restore_saved_timeline)
	if scene_changed.is_connected(_on_scene_changed):scene_changed.disconnect(_on_scene_changed)
	if main_screen_changed.is_connected(_on_main_screen_changed):
		main_screen_changed.disconnect(_on_main_screen_changed)
	if is_instance_valid(edit_screen):
		if edit_screen.visibility_changed.is_connected(_queue_edit_visibility_check):edit_screen.visibility_changed.disconnect(_queue_edit_visibility_check)
		edit_screen.set_active(false)
		edit_screen.queue_free()
	dev_harness=null
	effect_context.close()
	brush_quick.close()
	surface.close()
	joins.close()
	motors.close()
	clips.close()
	reimporter.close()
	warp_tool.close()
	picking.close()
	tree_tools.close()
	influences.close()
	patch_tool.close()
	group_keys.close()
	keys.close()
	weights.close()
	stop_move()
	nodes.close()
	pen.close()
	rig.close()
	workspace.close()
	remove_control_from_container(CONTAINER_CANVAS_EDITOR_MENU,menu)
	menu.queue_free()

func _has_main_screen():return true
func _get_plugin_name():return "Edit"
func _get_plugin_icon():return EditorInterface.get_base_control().get_theme_icon("Curve2D","EditorIcons")
func _make_visible(visible):
	# In 4.8 the main-screen dock has its own visibility and screen signal.
	# The legacy callback is also emitted by the object editor on deselection
	# (including scene replacement) without leaving the selected workspace.
	# Hiding our Control here would hide the still-selected Edit dock itself.
	var version=Engine.get_version_info()
	if version.major>4 or (version.major==4 and version.minor>=8):return
	_request_edit_screen(visible)

# Godot 4.8's legacy main-screen dock may show our Control without calling
# _make_visible(). Its public screen-change signal is the second supported
# route. In 4.7 both may fire; set_active() is intentionally idempotent.
func _on_main_screen_changed(screen_name:String):
	_request_edit_screen(screen_name==_get_plugin_name())

func _request_edit_screen(visible:bool):
	edit_screen_requested=visible
	if edit_screen_ready and is_instance_valid(edit_screen) and is_instance_valid(edit_screen.host):
		if edit_screen.active!=visible:workspace.switch_tabs(visible,restoring_layout)
		edit_screen.set_active(visible)

func _get_window_layout(config:ConfigFile):
	if not edit_screen_ready:return
	var current=workspace.current_tabs()
	config.set_value("Atelier2D","edit_tabs",current if edit_screen.active else workspace.edit_tabs)
	config.set_value("Atelier2D","native_tabs",workspace.native_tabs if edit_screen.active else current)

func _set_window_layout(config:ConfigFile):
	workspace.edit_tabs=config.get_value("Atelier2D","edit_tabs",{})
	workspace.native_tabs=config.get_value("Atelier2D","native_tabs",workspace.initial_tabs)
	# Godot can announce the main screen before or after this callback.
	# During restoration the selected tabs already belong to the incoming
	# screen, so never capture them as the outgoing screen's preferences.
	restoring_layout=true
	if edit_screen_ready and edit_screen.active:workspace.switch_tabs(true,true)
	set_deferred("restoring_layout",false)

# When Godot 4.8 restores a persisted main-screen dock, it may show the
# mounted Control before reopening any scene, without emitting a screen
# change. Observe only our own actual visibility and scene readiness. Never
# select a workspace, inspect Godot's internal tabs, or infer from a config.
func _on_scene_changed(_node):
	saved_cursor={}
	sync.call_deferred()
	_queue_edit_visibility_check()

func _queue_edit_visibility_check():
	if not edit_screen_ready or edit_visibility_pending:return
	edit_visibility_pending=true
	_reconcile_edit_visibility.call_deferred()

func _reconcile_edit_visibility():
	if not edit_screen_ready or not is_inside_tree():
		edit_visibility_pending=false
		return
	# Coalesce transient visibility during native dock restoration and scene
	# mounting. A later scene_changed notification rechecks if none is ready.
	await get_tree().process_frame
	edit_visibility_pending=false
	if not edit_screen_ready or not is_instance_valid(edit_screen) or not edit_screen.is_inside_tree():return
	if edit_screen.active or not edit_screen.is_visible_in_tree():return
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene) or not scene.is_inside_tree():return
	_request_edit_screen(true)

func viewport_for(n:Node2D)->Transform2D:
	if is_instance_valid(edit_screen) and edit_screen.active:return edit_screen.canvas.camera()
	return n.get_viewport_transform()

func canvas_for(n:Node2D)->Transform2D:
	return viewport_for(n)*n.global_transform

func redraw_atelier():
	context_inspector.schedule()
	update_overlays()
	if is_instance_valid(edit_screen) and edit_screen.active:edit_screen.canvas.queue_redraw()

# Main-screen plugins which claim every Node2D can be auto-selected by
# Godot after a selection/Undo, even when the artist explicitly chose 2D.
# Native forwarding-always remains enabled independently of _handles.
func _handles(object):return edit_screen.active and object is Node2D

# Serialization must see the neutral drawing. Seek only after Godot has
# finished writing this scene and only if the same clock is still selected.
var saved_cursor={}

func _restore_saved_timeline(path):
	if saved_cursor.is_empty():return
	var mark=saved_cursor
	saved_cursor={}
	_resume_saved_timeline.call_deferred(path,mark)

func _resume_saved_timeline(path,mark):
	if not is_inside_tree() or not is_instance_valid(clips) or not clips.is_visible_in_tree():return
	var scene=EditorInterface.get_edited_scene_root()
	if scene==null or scene!=mark.scene or scene.scene_file_path!=path:return
	if not is_instance_valid(clips.motor) or clips.motor!=mark.motor or clips.selected!=mark.clip or clips.motor.player:return
	if edit_screen.active and edit_screen.motion_visible() and not edit_screen.gesture_active():
		clips.seek(mark.time)
		clips.restore_cursor(mark.time)

func _apply_changes():
	if is_instance_valid(workspace):
		workspace.desk.pairs.cancel()
		workspace.desk.stop_xy()
	if is_instance_valid(clips):clips.clear_parameter_preview()
	if is_instance_valid(clips) and clips.is_visible_in_tree() and is_instance_valid(clips.motor) and clips.motor.player:
		if clips.source.selected!=1 and clips.selected!="" and not is_zero_approx(clips.seconds.value):
			saved_cursor={"scene":EditorInterface.get_edited_scene_root(),"motor":clips.motor,"clip":clips.selected,"time":clips.seconds.value}
		else:saved_cursor={}
		clips.stop()
	# Godot calls this before editor save / scene change. Temporary Edit FK
	# must never leak into a serialized scene without the explicit Apply.
	if is_instance_valid(edit_screen) and edit_screen.active and (rig.has_preview() or edit_screen.motion_visible() or edit_screen.gesture_active() or (group_keys.active and group_keys.pending())):
		# Saving must reset transient pose data, but the timeline remains the active tool.
		edit_screen.cancel_gestures(true,true)
		edit_screen.refresh()

func history_changed():
	context_inspector.schedule()
	effect_context.schedule()
	group_keys.on_history()
	reimporter.invalidate()
	warp_tool.sync()
	workspace.refresh()
	tree_tools.sync()
	influences.sync()
	patch_tool.sync()
	if not group_keys.active:keys.sync()
	clips.sync()
	motors.sync()
	joins.sync()
	surface.sync()
	weights.sync()
	if is_instance_valid(rig.root) and rig.root.is_inside_tree():
		rig.solve()
		if rig.mode.selected==rig.BIND:
			var last=rig.targets[rig.layer.selected] if rig.layer.selected>=0 else null
			rig.rebuild()
			if is_instance_valid(last) and rig.targets.has(last):rig.layer.select(rig.targets.find(last))
		rig.refresh()
		update_overlays()

	if edit_screen.active:edit_screen.refresh()

func toggle_gizmos():
	if not is_instance_valid(rig.root):return
	var list=rig.bones()
	if list.is_empty():return
	var prop="editor_settings/show_bone_gizmo"
	var show=not list[0].get(prop)
	rig.select(rig.OFF)
	var h=get_undo_redo()
	h.create_action(L10n.t("Видимость костей"),UndoRedo.MERGE_DISABLE,rig.root)
	for b in list:
		h.add_do_property(b,prop,show)
		h.add_undo_property(b,prop,b.get(prop))
	h.commit_action()

# No hierarchy selection is required to begin with the only editable Figure.
# Multiple Figures deliberately keep explicit context; the visible-art picker
# still selects a clicked drawing and establishes its own nearest Figure.
func sole_figure(scene):
	if not is_instance_valid(scene) or not scene is Node2D:return null
	var figures=[]
	if scene.has_meta("atelier_group"):figures.append(scene)
	for n in scene.find_children("*","Node2D",true,false):
		if n.has_meta("atelier_group") and n.owner==scene:figures.append(n)
	return figures[0] if figures.size()==1 and figures[0].is_visible_in_tree() and not workspace.layers.protected(figures[0]) else null

# Multiple editable Figures need a neutral native selection for canvas input.
# Selecting the scene root is not a Figure or Art selection, and does not
# choose any arbitrary rig. Ordinary scenes and locked roots are untouched.
func pick_anchor(scene):
	var fig=sole_figure(scene)
	if fig:return fig
	if not is_instance_valid(scene) or not scene is Node2D or scene is Layer or scene.has_meta("atelier_group") or workspace.layers.protected(scene):return null
	var visible_count=0
	for n in scene.find_children("*","Node2D",true,false):
		if n.has_meta("atelier_group") and n.owner==scene and n.is_visible_in_tree() and (SceneLink.root(n,scene) or not workspace.layers.protected(n)):visible_count+=1
	return scene if visible_count>0 else null

# Godot's 2D editor may not forward canvas GUI input without a native
# selection. Wait for native restoration before supplying a neutral anchor.
func bootstrap_scene_selection(scene,expected_mode=""):
	for i in 2:await get_tree().process_frame
	if not atelier_input_active():return
	if not is_instance_valid(scene) or scene!=EditorInterface.get_edited_scene_root() or workspace.native_selection or not workspace.enabled.button_pressed or group_keys.active:return
	if edit_screen.active and picking.mode=="pick":return
	if expected_mode!="" and picking.mode!=expected_mode:return
	if not EditorInterface.get_selection().get_selected_nodes().is_empty():return
	var anchor=pick_anchor(scene)
	if not anchor:return
	picking.select_nodes([anchor])
	if picking.mode=="":workspace.run("pick")
	else:workspace.refresh()

# Explicit area selection transfers any unrelated native row to the neutral
# input anchor, without making the scene root part of the artistic selection.
func bootstrap_area_selection(scene):
	if not atelier_input_active():return
	if scene!=EditorInterface.get_edited_scene_root() or workspace.native_selection or not picking.area_mode() or workspace.key_held() or group_keys.active or not picking.roots.is_empty():return
	var anchor=pick_anchor(scene)
	if anchor and EditorInterface.get_selection().get_selected_nodes()!=[anchor]:picking.select_nodes([anchor])

func sync():
	context_inspector.schedule()
	effect_context.schedule()
	var scene=EditorInterface.get_edited_scene_root()
	menu.visible=scene is Node2D and legacy_canvas_enabled()
	if not atelier_input_active():workspace.native_selection=true
	var selected=EditorInterface.get_selection().get_selected_nodes()
	var first_canvas=picking.canvas_scene!=scene
	group_keys.sync()
	if keys.editing() and (selected.size()!=1 or selected[0]!=keys.art):
		workspace.capture_key()
		keys.stop()
		if workspace.pages.is_visible_in_tree():hide_bottom_panel()
	workspace.validate_key(scene)
	picking.sync(selected)
	warp_tool.sync()
	chosen=selected[0] if selected.size()==1 else null
	var linked=SceneLink.root(chosen,scene)
	if linked and chosen!=linked:chosen=null
	# Native selection_changed can be deferred; sync the canonical Pen target
	# before showing or routing a canvas-first tool in the new Art.
	pen._selection()
	if chosen!=nodes.art:
		# Node editing survives an artist's deliberate change of visible Art.
		# Always cancel the old gesture/link; no write into the newly selected
		# document. Never carry the mode across a scene, lock or key transaction.
		var vector=chosen is Art and not chosen.has_meta("atelier_image")
		var keep_drawing=not first_canvas and vector and picking.allowed(chosen) and not workspace.native_selection and workspace.layers.pose_lock_reason().is_empty()
		if not keep_drawing:stop_drawing()
		nodes._edit(chosen if vector else null)
		nodes._make_visible(vector)
	var paused_pen=edit_screen.active and pen.enabled.button_pressed and is_instance_valid(chosen) and chosen==pen.target and not chosen.is_visible_in_tree() and not workspace.layers.effective_locked(chosen)
	if (linked or (is_instance_valid(chosen) and workspace.layers.protected(chosen) and not paused_pen)) and not workspace.key_held():
		var area=picking.mode if picking.area_mode() else "pick"
		workspace.stop()
		if workspace.pages.is_visible_in_tree():hide_bottom_panel()
		picking.mode=area
	var keep_frame=move_tool.button_pressed and is_instance_valid(chosen) and (chosen is Layer or chosen.has_meta("atelier_group"))
	if subject!=chosen:stop_move()
	var g=chosen if not linked else null
	while g and not g.has_meta("atelier_group"):g=g.get_parent()
	# A multi-selection inside one figure retains its rig; mixed figures must not
	# bind through an unrelated skeleton. No changes to the selected nodes.
	if not g and selected.size()>1:
		var common=null
		var same=true
		for n in selected:
			var owner=n
			while owner and not owner.has_meta("atelier_group"):owner=owner.get_parent()
			if owner==null or (common!=null and common!=owner):
				same=false
				break
			common=owner
		if same:g=common
	if not g and selected.size()<=1 and scene and scene.has_meta("atelier_group"):g=scene
	if not g and selected.is_empty() and not workspace.native_selection:
		g=rig.root if edit_screen.active and picking.mode=="pick" and picking.allowed(rig.root) else sole_figure(scene)
	if g!=rig.root:
		if edit_screen.active and edit_screen.motion_visible():edit_screen.leave_motion()
		rig.open(g)
	workspace.validate_key(scene,g)
	if atelier_input_active() and first_canvas and scene is Node2D:bootstrap_scene_selection.call_deferred(scene)
	if first_canvas and selected.is_empty() and g and not workspace.native_selection and not group_keys.active and picking.mode=="":picking.mode="pick"
	# Explicit area mode still works if the user clears the native tree
	# selection after activation. Preserve the chosen gesture and avoid
	# interrupting select_nodes()'s intermediate clear/add transaction.
	if scene is Node2D and selected.is_empty() and picking.area_mode() and not picking.changing and not workspace.native_selection and not workspace.key_held() and not group_keys.active:
		bootstrap_scene_selection.call_deferred(scene,picking.mode)
	if keep_frame and g and subject!=chosen:
		move_tool.button_pressed=true
		moving()
	workspace.refresh()
	label.text=L10n.t("  Связанный экземпляр · ")+str(linked.name) if linked else ("  "+str(g.name) if g else L10n.t("  Выбор"))
	if picking.roots.size()>1:label.text=L10n.t("Выбрано · %d")%picking.roots.size()
	tree_tools.sync()
	weights.sync()
	if not group_keys.active:keys.sync()
	clips.sync()
	motors.sync()
	joins.sync()
	surface.sync()
	patch_tool.sync()
	influences.sync()
	if g and rig.mode.selected==rig.BIND:
		rig.rebuild()
		rig.refresh()
	if edit_screen.active:edit_screen.sync_scene(scene)
	update_overlays()

func own(n,scene):
	n.owner=scene
	for c in n.get_children():own(c,scene)

func attach(parent,n,scene):
	parent.add_child(n,true)
	own(n,scene)

# Placement is part of the insertion action, not an untracked transform
# following commit. The same visible geometry bounds are used in both views.
func attach_at_world(parent,n,scene,world:Vector2):
	attach(parent,n,scene)
	# A packed Figure may arrive in a non-neutral pose. Its ordinary
	# first-frame skin and parameter updates must precede hit geometry.
	if n.has_meta("atelier_group"):
		for layer in n.find_children("*","Node2D",true,false):
			if layer is Layer:layer.update_skin(true)
			if layer is Art:layer.refresh_values()
	var bounds=frame.bounds(n)
	var center=n.to_global(bounds.get_center()) if bounds!=null else n.global_position
	n.global_position+=world-center

func add_tree(parent,n,title,world=null):
	var scene=EditorInterface.get_edited_scene_root()
	var h=get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,scene)
	if world is Vector2:h.add_do_method(self,"attach_at_world",parent,n,scene,world)
	else:h.add_do_method(self,"attach",parent,n,scene)
	h.add_do_reference(n)
	h.add_undo_method(parent,"remove_child",n)
	h.commit_action()

func focus(node):
	var sel=EditorInterface.get_selection()
	sel.clear()
	sel.add_node(node)
	EditorInterface.edit_node(node)
	sync()

func new_group():
	if not workspace.layers.guard("group"):return
	var scene=EditorInterface.get_edited_scene_root()
	if not scene is Node2D:return
	var group=make_figure()
	add_tree(scene,group,L10n.t("Создать группу"))
	focus(group)

func make_figure() -> Node2D:
	var group=Node2D.new()
	group.name="Figure"
	group.set_meta("atelier_group",true)
	var sk=Skeleton2D.new()
	sk.name="Skeleton2D"
	group.add_child(sk)
	return group

func destination():
	if is_instance_valid(chosen) and chosen is Layer and not chosen is Art:return chosen
	return rig.root

# Only an explicitly requested Figure gets its own history entry. Creating
# the first layer in a blank scene inserts the complete subtree in one step.
func insert_layer(parent: Node2D, layer: Node2D, title: String) -> Node2D:
	if is_instance_valid(parent) and parent.is_inside_tree():
		add_tree(parent, layer, title)
		return parent
	var scene := EditorInterface.get_edited_scene_root()
	var figure := make_figure()
	figure.add_child(layer)
	add_tree(scene, figure, title)
	return figure

func new_folder():
	if not workspace.layers.guard("folder") or not EditorInterface.get_edited_scene_root() is Node2D:
		return
	var n = item("Folder", null)
	insert_layer(destination(), n, L10n.t("Создать папку"))
	rig.select(rig.OFF)
	focus(n)

func stop_drawing():
	pen.enabled.button_pressed=false
	nodes.toggle.button_pressed=false

func draw_new():
	if not workspace.layers.guard("new") or not EditorInterface.get_edited_scene_root() is Node2D:
		return
	var n = item("Ink", null, true)
	n.document = {"shapes": []}
	insert_layer(destination(), n, L10n.t("Создать рисунок"))
	focus(n)
	pen._selection()
	pen._new()
	workspace.show_page(pen.panel)

func choose():
	if not workspace.layers.guard("svg"):return
	edit_screen.add_file.open()

func item(name_in,parent,art=false):
	var n=Art.new() if art else Layer.new()
	n.name=str(name_in).validate_node_name()
	n.set_meta("artwork",true)
	if parent:parent.add_child(n,true)
	return n

func import_svg(path,world=null):
	if not workspace.layers.guard("svg"):return false
	var dest=folder if is_instance_valid(folder) and is_instance_valid(target) and (target==folder or target.is_ancestor_of(folder)) else target
	return edit_screen.add_file.drop(PackedStringArray([path]),dest,world)

func stop_move():
	frame.cancel(self)
	subject=null
	move_tool.button_pressed=false
	reset_button.hide()
	if is_instance_valid(rig.root):rig.refresh()
	update_overlays()

func moving():
	influences.stop()
	patch_tool.stop()
	keys.stop()
	weights.stop()
	if not is_instance_valid(rig.root) or not move_tool.button_pressed:
		stop_move()
		return
	stop_drawing()
	rig.select(rig.OFF)
	subject=chosen if chosen is Layer else rig.root
	reset_button.show()
	rig.hint.text=L10n.t("Рамка · ")+str(subject.name)+L10n.t("   Shift — пропорции / 15°   Ctrl — опора   Alt — от опоры")
	update_overlays()

func change(node,key,prev,value,title):
	if group_keys.active and not group_keys.mutating:
		workspace.layers.status.text=group_keys.lock_reason()
		return
	if value==prev or workspace.layers.protected(node,key in ["transform","position","rotation","scale","skin_data"]):return
	var h=get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,node)
	h.add_do_property(node,key,value)
	h.add_undo_property(node,key,prev)
	h.commit_action()

func _forward_canvas_force_draw_over_viewport(overlay):
	if not edit_screen.active:edit_screen.capture_native_view(overlay)
	if edit_screen.active or not legacy_canvas_enabled():return
	if group_keys.active:return
	if workspace.enabled.button_pressed and menu.visible:
		surface.draw(overlay)
		joins.draw(overlay)
		picking.paint(overlay)
		warp_tool.paint(overlay)
		clips.pad.draw(overlay)
		snap.paint(overlay)
		effect_context.draw(overlay)

func _forward_canvas_draw_over_viewport(overlay):
	if edit_screen.active or not legacy_canvas_enabled():return
	if not workspace.enabled.button_pressed or warp_tool.active:return
	if group_keys.active:
		group_keys.draw(overlay)
		return
	if workspace.layers.draw_primitive(overlay):return
	if influences.editing():
		influences.draw(overlay)
		return
	if patch_tool.editing():
		patch_tool.draw(overlay)
		return
	if keys.editing():
		keys.draw(overlay)
		return
	weights.draw(overlay)
	if weights.editing():
		return
	if pen.enabled.button_pressed:
		pen._forward_canvas_draw_over_viewport(overlay)
		return
	if nodes.toggle.button_pressed:
		nodes._forward_canvas_draw_over_viewport(overlay)
		return
	if picking.mode!="":return
	if not is_instance_valid(rig.root):return
	rig.draw_tools(overlay)
	var n=subject if move_tool.button_pressed else chosen
	if rig.mode.selected==rig.BIND and rig.layer.selected>=0:n=rig.targets[rig.layer.selected]
	elif rig.mode.selected!=rig.OFF:return
	if not is_instance_valid(n) or not n.is_inside_tree() or n is Bone2D:return
	frame.paint(overlay,n,move_tool.button_pressed)

func _forward_canvas_gui_input(e):
	if edit_screen.active:return false
	if not legacy_canvas_enabled():
		edit_screen.observe_native_navigation(e)
		return false
	if not workspace.enabled.button_pressed:return false
	# The editor may finish loading a saved scene after our initial deferred sync.
	if picking.canvas_scene!=EditorInterface.get_edited_scene_root():sync()
	if group_keys.active:return group_keys.input(e)
	# Canvas-local chords only. Leave native/global shortcuts alone,
	# and do not route shortcuts through the grouped key transaction.
	if menu.visible and e is InputEventKey and e.pressed and not e.echo and not e.is_command_or_control_pressed() and e.alt_pressed and not e.shift_pressed:
		match e.keycode:
			KEY_UP:
				if workspace.layers.pose_lock_reason().is_empty():picking.parent_choice()
				return true
			KEY_N:
				workspace.run("nodes")
				return true
			KEY_V:
				workspace.run("pick")
				return true
			KEY_L:
				workspace.run("lasso")
				return true
			KEY_R:
				workspace.run("marquee")
				return true
			KEY_G:
				workspace.run("frame")
				return true
			KEY_M:
				if pen.style_row.visible and workspace.layers.pose_lock_reason().is_empty():
					snap.magnet.button_pressed=not snap.magnet.button_pressed
					return true
	if workspace.key_held() and not workspace.returning:
		if workspace.layers.canvas_input(e):return true
		if picking.handle(e):
			update_overlays()
			return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:return true
		return false
	if menu.visible and clips.pad.input(e):
		update_overlays()
		return true
	if dev_harness and dev_harness.input_before(e):return true
	if warp_tool.active:
		var used_warp=warp_tool.input(e)
		if used_warp:update_overlays()
		return used_warp
	if surface.input(e):return true
	if joins.input(e):return true
	if workspace.layers.canvas_input(e):return true
	if picking.handle(e):
		update_overlays()
		return true
	if influences.editing():return influences.input(e)
	if patch_tool.editing():return patch_tool.input(e)
	if keys.editing():return keys.input(e)
	if weights.editing():return weights.input(e)
	if pen.enabled.button_pressed:return pen._forward_canvas_gui_input(e)
	if nodes.toggle.button_pressed:
		if nodes._forward_canvas_gui_input(e):return true
		# Node controls get first refusal; otherwise select the actual visible
		# path (including a different path in the same Art), preserving Nodes.
		if picking.passive(e,true):return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:return true
		return false
	if dev_harness and dev_harness.has_after_input():return dev_harness.input_after(e)
	if not move_tool.button_pressed and rig.mode.selected==rig.OFF and not workspace.native_selection:
		if picking.passive(e):return true
	if not is_instance_valid(rig.root):return false
	if move_tool.button_pressed:
		if not is_instance_valid(subject):return false
		var handled=frame.input(self,subject,e)
		if handled:update_overlays()
		return handled
	if rig.mode.selected==rig.OFF:return false
	var used=rig.input(e)
	update_overlays()
	return used
