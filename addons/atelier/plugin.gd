@tool
extends EditorPlugin

const Art=preload("runtime/art.gd")
const Layer=preload("runtime/layer.gd")
const Reader=preload("editor/importer.gd")
var rig=preload("editor/rig.gd").new()
var tree_tools=preload("editor/tree_tools.gd").new()
var influences=preload('editor/influences.gd').new()
var patch_tool=preload('editor/patch_tool.gd').new()
var keys=preload('editor/keys.gd').new()
var group_keys=preload('editor/group_keys.gd').new()
var weights=preload("editor/weights.gd").new()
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

func button(text,callback):
	var btn:=Button.new()
	btn.text=text
	btn.pressed.connect(callback)
	menu.add_child(btn)
	return btn

func _enter_tree():
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()
	if "--mix-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://mix/check.gd"):mix_test.call_deferred()
	if "--atelier-tie" in OS.get_cmdline_user_args():open_tie.call_deferred()
	if "--atelier-ball" in OS.get_cmdline_user_args():open_ball.call_deferred()
	if "--ball-test" in OS.get_cmdline_user_args():ball_check.call_deferred()
	add_control_to_container(CONTAINER_CANVAS_EDITOR_MENU,menu)
	workspace.setup(self)
	picking.setup(self)
	dialog.file_mode=EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access=EditorFileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.svg ; SVG"])
	dialog.file_selected.connect(import_svg)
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
	if "--animate-bridge-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://animate_bridge_editor_check.gd"):load("res://animate_bridge_editor_check.gd").check(self)
	if "--contact-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://contact_check.gd"):load("res://contact_check.gd").check(self)
	if "--import06-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://import06_check.gd"):load("res://import06_check.gd").check(self)
	if "--tie-workflow-integrated" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tie_workflow_integrated_check.gd"):load("res://tie_workflow_integrated_check.gd").check(self)
	if "--links-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://links_check.gd"):load("res://links_check.gd").check(self)
	if "--effects-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://effect_context_check.gd"):load("res://effect_context_check.gd").check(self)
	if "--shared-parameter-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://shared_parameter_check.gd"):load("res://shared_parameter_check.gd").check(self)
	if "--rig-selection-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://rig_selection_check.gd"):load("res://rig_selection_check.gd").check(self)
	if "--group-keys-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://group_keys_check.gd"):load("res://group_keys_check.gd").check(self)
	if "--mesh-anchor-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://mesh_anchor_check.gd"):load("res://mesh_anchor_check.gd").check(self)
	if "--mesh-cage-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://mesh_cage_check.gd"):load("res://mesh_cage_check.gd").check(self)
	if "--tie-input-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://tie_input_check.gd"):load("res://tie_input_check.gd").check(self)
	if "--workshop-drawing" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://workshop_drawing_check.gd"):load("res://workshop_drawing_check.gd").check(self)
	if "--workshop-polish" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://workshop_polish_check.gd"):load("res://workshop_polish_check.gd").check(self)
	if "--workshop-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://workshop_check.gd"):load("res://workshop_check.gd").check(self)
	if "--motors-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://motors_check.gd"):load("res://motors_check.gd").check(self)
	if "--curve-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://curve_check.gd"):load("res://curve_check.gd").check(self)
	if "--xy-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://xy_check.gd"):load("res://xy_check.gd").check(self)
	if "--sheet-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://sheet_check.gd"):load("res://sheet_check.gd").check(self)
	if "--bake-editor" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://bake_editor_check.gd"):load("res://bake_editor_check.gd").check(self)
	if "--surface-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://surface_check.gd"):load("res://surface_check.gd").check(self)
	if "--join-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://joins_check.gd"):load("res://joins_check.gd").check(self)
	if "--clips-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://clips_check.gd"):load("res://clips_check.gd").check(self)
	if "--channels-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://channels_check.gd"):load("res://channels_check.gd").check(self)
	if "--demo20" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://demo20_check.gd"):load("res://demo20_check.gd").check(self)
	if "--source-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://source_check.gd"):
		load("res://source_check.gd").check(self)
	if "--pin-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://pin_check.gd"):
		load("res://pin_check.gd").check(self)
	if "--warp-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://warp_check.gd"):
		load("res://warp_check.gd").check(self)
	if "--pick-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://pick_check.gd"):
		load("res://pick_check.gd").check(self)
	if "--symbol-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://symbol_check.gd"):
		load("res://symbol_check.gd").check(self)
	if "--workspace-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://workspace_check.gd"):
		load("res://workspace_check.gd").check(self)
	if "--atelier-workspace" in OS.get_cmdline_user_args() or "--atelier-symbols" in OS.get_cmdline_user_args():open_workspace.call_deferred()
	if "--atelier-document" in OS.get_cmdline_user_args():open_document.call_deferred()
	if "--document-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://document_check.gd"):document_check.call_deferred()
	if "--soft-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://soft_check.gd"):soft_check.call_deferred()
	if "--atelier-soft" in OS.get_cmdline_user_args():open_soft.call_deferred()
	if "--heat-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://heat_check.gd"):heat_check.call_deferred()
	if "--atelier-heat" in OS.get_cmdline_user_args():open_heat.call_deferred()
	if "--slide-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://slide_check.gd"):slide_check.call_deferred()
	if "--atelier-slide" in OS.get_cmdline_user_args():open_slide.call_deferred()
	if "--patch-check" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://patch_check.gd"):patch_check.call_deferred()
	if "--atelier-patch" in OS.get_cmdline_user_args():open_patch.call_deferred()
	if "--keys-test" in OS.get_cmdline_user_args():key_test.call_deferred()
	if "--atelier-keys" in OS.get_cmdline_user_args():open_keys.call_deferred()
	if "--skin-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://skin_check.gd"):skin_check.call_deferred()
	if "--atelier-weights" in OS.get_cmdline_user_args():open_weights.call_deferred()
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
	scene_changed.connect(func(_node):sync.call_deferred())
	sync.call_deferred()
	if "--atelier-test" in OS.get_cmdline_user_args() and FileAccess.file_exists("res://verify.gd") and FileAccess.file_exists("res://frame_check.gd"):check.call_deferred()

func _exit_tree():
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

func _handles(object):return object is Node2D

func history_changed():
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

func toggle_gizmos():
	if not is_instance_valid(rig.root):return
	var list=rig.bones()
	if list.is_empty():return
	var prop="editor_settings/show_bone_gizmo"
	var show=not list[0].get(prop)
	rig.select(rig.OFF)
	var h=get_undo_redo()
	h.create_action("Видимость костей",UndoRedo.MERGE_DISABLE,rig.root)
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

# Godot's 2D editor may not forward canvas GUI input without a native
# object selection, despite forwarding-always. Activate only the sole Figure
# on a new scene, after native restoration has had time to run. No global input.
func bootstrap_scene_selection(scene):
	for i in 2:await get_tree().process_frame
	if not is_instance_valid(scene) or scene!=EditorInterface.get_edited_scene_root() or workspace.native_selection or not workspace.enabled.button_pressed or group_keys.active:return
	if not EditorInterface.get_selection().get_selected_nodes().is_empty():return
	var fig=sole_figure(scene)
	if not fig:return
	picking.select_nodes([fig])
	workspace.run("pick")

func sync():
	effect_context.schedule()
	var scene=EditorInterface.get_edited_scene_root()
	menu.visible=scene is Node2D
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
	if chosen!=nodes.art:
		stop_drawing()
		nodes._edit(chosen if chosen is Art else null)
		nodes._make_visible(chosen is Art)
	if is_instance_valid(chosen) and workspace.layers.protected(chosen) and not workspace.key_held():
		workspace.stop()
		if workspace.pages.is_visible_in_tree():hide_bottom_panel()
		picking.mode="pick"
	var keep_frame=move_tool.button_pressed and is_instance_valid(chosen) and (chosen is Layer or chosen.has_meta("atelier_group"))
	if subject!=chosen:stop_move()
	var g=chosen
	while g and not g.has_meta("atelier_group"):g=g.get_parent()
	if not g and scene and scene.has_meta("atelier_group"):g=scene
	if not g and selected.is_empty() and not workspace.native_selection:g=sole_figure(scene)
	if g!=rig.root:
		rig.open(g)
	workspace.validate_key(scene,g)
	if first_canvas and scene is Node2D:bootstrap_scene_selection.call_deferred(scene)
	if first_canvas and selected.is_empty() and g and not workspace.native_selection and not group_keys.active:picking.mode="pick"
	if keep_frame and g and subject!=chosen:
		move_tool.button_pressed=true
		moving()
	workspace.refresh()
	label.text="  "+str(g.name) if g else "  Выбор"
	if picking.roots.size()>1:label.text="Выбрано · %d"%picking.roots.size()
	tree_tools.sync()
	weights.sync()
	if not group_keys.active:keys.sync()
	clips.sync()
	motors.sync()
	joins.sync()
	surface.sync()
	patch_tool.sync()
	influences.sync()
	if g and rig.mode.selected==rig.BIND and chosen!=g:
		rig.rebuild()
		rig.refresh()
	update_overlays()

func own(n,scene):
	n.owner=scene
	for c in n.get_children():own(c,scene)

func attach(parent,n,scene):
	parent.add_child(n,true)
	own(n,scene)

func add_tree(parent,n,title):
	var scene=EditorInterface.get_edited_scene_root()
	var h=get_undo_redo()
	h.create_action(title,UndoRedo.MERGE_DISABLE,scene)
	h.add_do_method(self,"attach",parent,n,scene)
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
	var group=Node2D.new()
	group.name="Figure"
	group.set_meta("atelier_group",true)
	var sk=Skeleton2D.new()
	sk.name="Skeleton2D"
	group.add_child(sk)
	add_tree(scene,group,"Создать группу")
	focus(group)

func destination():
	if is_instance_valid(chosen) and chosen is Layer and not chosen is Art:return chosen
	return rig.root

func new_folder():
	if not workspace.layers.guard("folder"):return
	if not is_instance_valid(rig.root):new_group()
	if not is_instance_valid(rig.root):return
	var n=item("Folder",null)
	add_tree(destination(),n,"Создать папку")
	rig.select(rig.OFF)
	focus(n)

func stop_drawing():
	pen.enabled.button_pressed=false
	nodes.toggle.button_pressed=false

func draw_new():
	if not workspace.layers.guard("new"):return
	if not is_instance_valid(rig.root):new_group()
	if not is_instance_valid(rig.root):return
	var n=item("Ink",null,true)
	n.document={"shapes":[]}
	add_tree(destination(),n,"Создать рисунок")
	focus(n)
	pen._selection()
	pen._new()
	workspace.show_page(pen.panel)

func choose():
	if not workspace.layers.guard("svg"):return
	if not is_instance_valid(rig.root):
		new_group()
	target=rig.root
	folder=destination()
	if DirAccess.dir_exists_absolute("res://samples"):dialog.current_dir=ProjectSettings.globalize_path("res://samples")
	dialog.popup_centered_ratio(0.7)

func item(name_in,parent,art=false):
	var n=Art.new() if art else Layer.new()
	n.name=str(name_in).validate_node_name()
	n.set_meta("artwork",true)
	if parent:parent.add_child(n,true)
	return n

func import_svg(path):
	if not workspace.layers.guard("svg"):return false
	if not is_instance_valid(target) or not target.is_inside_tree() or target!=rig.root:return
	var reader=Reader.new()
	var doc=reader.read(path)
	if doc.is_empty():
		label.text=reader.error
		label.tooltip_text=reader.error
		return false
	var unit=item(path.get_file().get_basename(),null)
	unit.svg_source=reimporter.manifest(path,doc)
	var groups:Dictionary={}
	var z:=0
	for shape in doc.shapes:
		var parent=unit
		var key:=""
		for id in shape.layers:
			key+="/"+id
			if not groups.has(key):
				groups[key]=item(doc.group_labels.get(key,id),parent)
				groups[key].set_meta("atelier_svg_folder",key)
				groups[key].visible=not doc.hidden_groups.get(key,false)
			parent=groups[key]
		var art=item(doc.shape_labels.get(shape.svg_id,shape.svg_id),parent,true)
		art.visible=not doc.hidden_shapes.get(shape.svg_id,false)
		reimporter.register_shape(unit.svg_source,art,shape)
		z+=1
	var parent_folder=folder if is_instance_valid(folder) and target.is_ancestor_of(folder) else target
	if workspace.layers.protected(parent_folder):
		unit.free()
		label.text=" Папка защищена / скрыта."
		return false
	add_tree(parent_folder,unit,"Импорт SVG")
	rig.select(rig.OFF)
	focus(unit)
	workspace.run("pick")
	label.text="  "+str(z)+" контуров"+(" · "+str(doc.warnings.size())+" предупрежд." if not doc.warnings.is_empty() else "")
	label.tooltip_text="\n".join(doc.warnings)
	return true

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
	rig.hint.text="Рамка · "+str(subject.name)+"   Shift — пропорции / 15°   Ctrl — опора   Alt — от края"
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
	var example=EditorInterface.get_edited_scene_root()
	if example and example.has_method("atelier_demo_input") and not warp_tool.active and picking.mode=="" and example.atelier_demo_input(e):return true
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
	var scene=EditorInterface.get_edited_scene_root()
	if scene and (scene.has_meta("atelier_ball") or scene.has_meta("atelier_tie")) and scene.has_method("pointer") and not move_tool.button_pressed and rig.mode.selected==rig.OFF:
		return scene.pointer(e,self)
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

func open_workspace():
	for i in 45:await get_tree().process_frame
	var path="res://Symbols.tscn" if "--atelier-symbols" in OS.get_cmdline_user_args() else "res://Workspace.tscn"
	if "--atelier-warp" in OS.get_cmdline_user_args():path="res://Warp.tscn"
	if "--atelier-source" in OS.get_cmdline_user_args():path="res://Source.tscn"
	if "--atelier-channels" in OS.get_cmdline_user_args():path="res://Channels.tscn"
	if "--atelier-sail" in OS.get_cmdline_user_args():path="res://Sail.tscn"
	if "--atelier-motors" in OS.get_cmdline_user_args():path="res://Motors.tscn"
	if "--atelier-bloom" in OS.get_cmdline_user_args():path="res://Bloom.tscn"
	if "--atelier-balloon" in OS.get_cmdline_user_args():path="res://Balloon.tscn"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clip-example="):path="res://"+arg.get_slice("=",1).get_file()
		if arg.begins_with("--warp-example="):path="res://"+arg.get_slice("=",1).get_file()
	if not FileAccess.file_exists(path):return
	EditorInterface.open_scene_from_path(path)
	await get_tree().process_frame
	var scene=EditorInterface.get_edited_scene_root()
	if scene and scene.scene_file_path==path:
		EditorInterface.set_main_screen_editor("2D")
		workspace.library.dock.make_visible()
		focus(scene)
		if path in ["res://Petals.tscn","res://Wind.tscn","res://Stretch.tscn","res://Globe.tscn","res://GlobeXY.tscn"]:
			var group=scene.get_node_or_null("Figure")
			if group:
				focus(group)
				sync()
				workspace.run("clips")
				clips.sync()
				if path=="res://GlobeXY.tscn":clips.open_pad()
				else:clips.play(1)
			return
		if path=="res://Balloon.tscn":
			workspace.run("select")
			return
		if path=="res://Motors.tscn":
			focus(scene.get_node("Figure/Flower/Petal"))
			sync()
			workspace.run("motors")
			motors.command("play",-1)
			return
		if path=="res://Bloom.tscn":
			focus(scene.get_node("Figure/Flower/Petal"))
			sync()
			workspace.run("keys")
			return
		if path=="res://Sail.tscn":
			var sail=scene.get_node_or_null("Figure/Sail/Sail")
			if sail:
				focus(sail)
				sync()
				workspace.run("joins")
				if joins.rules.item_count>1:
					joins.rules.select(1)
					joins.choose(1)
			return
		if path=="res://Channels.tscn":
			var art=scene.get_node_or_null("Figure/demo-tie/Tie/Blade/Silk")
			if art:
				focus(art)
				sync()
				workspace.run("fx")
				influences.sync(true)
				var brush=influences.heat
				if brush.target.item_count>3:
					brush.target.select(3)
					brush.choose(influences,3)
				brush.button.button_pressed=true
			return
		if path=="res://Source.tscn":
			var silk=scene.get_node_or_null("Figure/demo-tie/Tie/Blade/Silk")
			if silk:focus(silk)
			sync()
			workspace.run("keys")
			if keys.overview.item_count>1:keys.jump(1)
			return
		if path not in ["res://Workspace.tscn","res://Symbols.tscn","res://Warp.tscn"]:
			for child in scene.find_children("*","Node2D",true,false):
				if child is Art and child.warp and is_instance_valid(child.warp_space):
					focus(child.warp_space)
					workspace.run("warp")
					return
		if scene.has_node("Figure/Flag"):
			focus(scene.get_node("Figure/Flag"))
			workspace.run("warp")
			if "--check-open" in OS.get_cmdline_user_args():
				await get_tree().process_frame
				assert(warp_tool.active and warp_tool.valid() and warp_tool.members.size()==7 and warp_tool.points().size()==25)
				print("PASS Warp restored in 2D")
		if scene.has_node("Figure/Flower/Petal"):
			focus(scene.get_node("Figure/Flower/Petal"))
			workspace.library.source.select(2)
			workspace.library.rebuild()
			workspace.run("pick" if "--atelier-pick" in OS.get_cmdline_user_args() else "nodes")
			if "--symbols-check-open" in OS.get_cmdline_user_args():
				await load("res://symbol_check.gd").verify_open(self)

func open_document():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Document.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Fold/Flap")
	if n:
		focus(n)
		sync()
		workspace.show_page(tree_tools.panel)
		tree_tools.sync()
		if "--check-open" in OS.get_cmdline_user_args():
			assert(tree_tools.audit(rig.root).is_empty())
			tree_tools.points.pressed.emit()
			await get_tree().process_frame
			assert(nodes.usable())
			print("PASS document panel and contour editor")

func document_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Slide.tscn")
	await get_tree().process_frame
	await load("res://document_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_soft():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Soft.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Rubber/Cord")
	if n:
		focus(n)
		sync()
		workspace.show_page(influences.panel)
		influences.sync(true)
		influences.soft.grab.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await get_tree().process_frame
			assert(influences.editing() and not influences.soft.grab.disabled and n.dynamic(influences.shape))
			print("PASS Soft 2D ready")

func soft_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://LineHeat.tscn")
	await get_tree().process_frame
	await load("res://soft_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_heat():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://LineHeat.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Rubber/Cord")
	if n:
		focus(n)
		sync()
		workspace.show_page(influences.panel)
		influences.sync(true)
		influences.heat.button.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await get_tree().process_frame
			assert(influences.editing() and influences.has_slide() and influences.heat.button.button_pressed)
			print("PASS heat opened ",influences.trace.text)

func heat_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await get_tree().process_frame
	await load("res://heat_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_slide():
	for i in 45:await get_tree().process_frame
	var contact="--contact" in OS.get_cmdline_user_args()
	EditorInterface.open_scene_from_path("res://Contact.tscn" if contact else "res://Slide.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Fold/Flap")
	if n:
		focus(n)
		sync()
		workspace.show_page(influences.panel)
		influences.sync(true)
		if "--check-open" in OS.get_cmdline_user_args():
			await get_tree().process_frame
			assert(influences.editing() and influences.has_slide())
			assert(influences.art.FX.solve(influences.art,influences.shape).has("path"))
			print("PASS slide opened ",influences.trace.text)

func slide_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await get_tree().process_frame
	await load("res://slide_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_patch():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Patch.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Joint/Arm")
	if n:
		focus(n)
		sync()
		workspace.show_page(patch_tool.panel)
		patch_tool.sync(true)
		patch_tool.brush.button_pressed=true
		if "--check-open" in OS.get_cmdline_user_args():
			await get_tree().process_frame
			assert(patch_tool.editing() and patch_tool.linked())
			print("PASS patch open")

func patch_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await get_tree().process_frame
	await load("res://patch_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_keys():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Keys.tscn")
	await get_tree().process_frame
	var n=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Bend/Ribbon")
	if n:
		focus(n)
		sync()
		workspace.show_page(keys.panel)
		keys.choose()
		if "--check-open" in OS.get_cmdline_user_args():
			await get_tree().process_frame
			assert(keys.editing() and keys.keys().has(90))
			print("PASS Keys 2D ",keys.title.text," ",keys.current(),"°")

func key_test():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await get_tree().process_frame
	await load("res://key_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func skin_check():
	OS.low_processor_usage_mode=false
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Studio.tscn")
	await get_tree().process_frame
	await load("res://skin_check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_weights():
	for i in 45:await get_tree().process_frame
	var contour="--contour" in OS.get_cmdline_user_args()
	EditorInterface.open_scene_from_path("res://Contour.tscn" if contour else "res://Weights.tscn")
	await get_tree().process_frame
	var unit=EditorInterface.get_edited_scene_root().get_node_or_null("Figure/Glider")
	if unit:
		focus(unit)
		sync()
		workspace.show_page(weights.panel)
		if weights.channel.item_count>1:
			weights.channel.select(1)
			weights.active_id=weights.selected_id()
		if contour:weights.points.button.button_pressed=true
		else:weights.paint.button_pressed=true

func open_tie():
	for i in 45:await get_tree().process_frame
	EditorInterface.open_scene_from_path("res://Tie.tscn")

func mix_test():
	OS.low_processor_usage_mode=false
	await open_tie()
	await get_tree().process_frame
	await load("res://mix/check.gd").check(self,EditorInterface.get_edited_scene_root())
	get_tree().quit()

func open_ball():
	for i in 180:
		await get_tree().process_frame
		if i<40 or EditorInterface.get_edited_scene_root()==null:continue
		EditorInterface.open_scene_from_path("res://Ball.tscn")
		await get_tree().process_frame
		var demo=EditorInterface.get_edited_scene_root()
		if demo and demo.has_meta("atelier_ball"):focus(demo)
		return

func ball_check():
	OS.low_processor_usage_mode=false
	print("BALL test entered")
	for i in 400:
		await get_tree().process_frame
		var scene=EditorInterface.get_edited_scene_root()
		if i==40:EditorInterface.open_scene_from_path("res://Ball.tscn")
		if not scene or not scene.has_meta("atelier_ball"):continue
		print("BALL scene found")
		await load("res://ball/check.gd").check(scene,self)
		get_tree().quit()
		return

func check():
	OS.low_processor_usage_mode=false
	print("ATELIER test entered")
	for f in 500:
		await get_tree().process_frame
		var scene=EditorInterface.get_edited_scene_root()
		if f==40:
			print("ATELIER active ",scene)
			EditorInterface.open_scene_from_path("res://Studio.tscn")
		if not scene or scene.scene_file_path!="res://Studio.tscn":continue
		focus(scene.get_node("Figure"))
		target=rig.root
		import_svg("res://samples/tie.svg")
		var group=target
		var blade=group.get_node("tie/Tie/Blade")
		var silk=blade.get_node("Silk")
		var knot=group.get_node("tie/Tie/Knot")
		assert(blade.get_child_count()==3)
		focus(group)
		move_tool.button_pressed=true
		moving()
		var p:Vector2=group.position
		rig.mouse(Vector2.ZERO,1)
		rig.mouse(Vector2(32,18),0)
		rig.mouse(Vector2.ZERO,-1)
		assert(group.position.distance_to(p+Vector2(32,18))<0.01)
		move_tool.button_pressed=false
		rig.select(rig.CHAIN)
		var a=Vector2(210,45)
		var b=Vector2(210,84)
		var c=Vector2(210,360)
		rig.mouse(a,1)
		rig.mouse(b,-1)
		rig.mouse(c,1)
		rig.mouse(c,-1)
		var leaf=rig.chain
		assert(rig.bones().size()==2)
		var orig=silk.global_transform
		rig.select(rig.BIND)
		rig.layer.select(rig.targets.find(blade))
		rig.mouse((b+c)/2,1)
		assert(blade.driver==leaf and silk.global_transform.is_equal_approx(orig))
		var h=get_undo_redo()
		var history=h.get_history_undo_redo(h.get_object_history_id(group))
		assert(history.undo() and blade.driver==null)
		assert(history.redo() and blade.driver==leaf)
		rig.select(rig.JOINT)
		rig.mouse(b,1)
		rig.mouse(b+Vector2(4,0),0)
		rig.mouse(b,-1)
		assert(silk.global_transform.origin.distance_to(orig.origin)<0.001)
		var fixed=knot.global_transform
		rig.select(rig.POSE)
		rig.mouse((b+c)/2,1)
		rig.mouse(Vector2(290,200),0)
		rig.mouse(Vector2(290,200),-1)
		assert(silk.global_transform.origin.distance_to(orig.origin)>1 and knot.global_transform==fixed)
		var before=silk.global_transform
		rig.select(rig.BIND)
		rig.layer.select(rig.targets.find(blade))
		var upper=leaf.get_parent()
		rig.bind_layer(upper)
		assert(blade.driver==upper and silk.global_transform.is_equal_approx(before))
		rig.bind_layer(null)
		assert(blade.driver==null and silk.global_transform.is_equal_approx(before))
		assert(history.undo() and blade.driver==upper)
		assert(history.undo() and blade.driver==leaf)
		assert(group.get_node("tie/Tie/Blade")==blade and blade.get_index()==0 and knot.get_index()==1)
		assert(silk.z_index==0 and knot.get_child(0).z_index==0)
		print("PASS rebind detach history hierarchy order")
		rig.layer.select(rig.targets.find(silk))
		rig.bind_layer(upper)
		var angle=leaf.rotation
		leaf.rotation+=0.23
		rig.solve()
		assert(silk.global_transform.origin.distance_to(before.origin)<0.002)
		assert(blade.global_transform.origin.distance_to(before.origin)>1)
		leaf.rotation=angle
		rig.solve()
		assert(history.undo() and silk.driver==null)
		print("PASS child overrides parent")
		rig.select(rig.OFF)
		focus(blade)
		move_tool.button_pressed=true
		moving()
		rig.mouse(Vector2.ZERO,1)
		rig.mouse(Vector2(15,27),0)
		rig.mouse(Vector2.ZERO,-1)
		assert(silk.global_position.distance_to(before.origin+Vector2(15,27))<0.003)
		assert(knot.global_transform==fixed and history.undo())
		stop_move()
		assert(silk.global_position.distance_to(before.origin)<0.002)
		print("PASS bound folder move and undo")
		focus(group)
		move_tool.button_pressed=true
		moving()
		var before_move=leaf.global_position
		var shift=Vector2(41,-12)
		rig.mouse(Vector2.ZERO,1)
		rig.mouse(shift,0)
		rig.mouse(Vector2.ZERO,-1)
		assert(leaf.global_position.distance_to(before_move+shift)<0.002)
		assert(silk.global_position.distance_to(before.origin+shift)<0.003)
		assert(knot.global_position.distance_to(fixed.origin+shift)<0.003)
		assert(history.undo())
		stop_move()
		print("PASS full figure moved once")
		await load("res://frame_check.gd").run(self,scene,group,blade,silk,history)
		new_folder()
		var empty=chosen
		assert(empty.get_parent()==group)
		folder=empty
		import_svg("res://samples/kite.svg")
		assert(empty.get_child_count()==1 and empty.get_index()>group.get_node("tie").get_index())
		for art in group.find_children("*","Node2D",true,false):
			if art is Art:assert(art.z_index==0)
		focus(group)
		assert(history.undo() and history.undo())
		print("PASS nested import and common stacking order")
		var pack=PackedScene.new()
		assert(pack.pack(scene)==OK)
		assert(ResourceSaver.save(pack,"res://proof/checked.tscn")==OK)
		await load("res://verify.gd").capture(scene,"editor")
		await load("res://frame_check.gd").preview(self,scene)
		await load("res://frame_check.gd").edited(self,scene,blade)
		for i in 3:assert(history.undo())
		print("PASS import move chain bind undo redo joint pose")
		for i in 7:history.undo()
		await get_tree().process_frame
		get_tree().quit()
		return





