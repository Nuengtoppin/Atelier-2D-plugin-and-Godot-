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
var dev_harness:RefCounted

# Optional development entry point. Production only handles known, explicitly
# provided command-line forms; the project-local harness is not a dependency.
func setup_optional_dev_harness():
	var path="res://atelier_dev_harness.gd"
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
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()
	setup_optional_dev_harness()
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
	scene_changed.connect(func(_node):sync.call_deferred())
	sync.call_deferred()
	if dev_harness:dev_harness.late()

func _exit_tree():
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

# Multiple editable Figures need a neutral native selection for canvas input.
# Selecting the scene root is not a Figure or Art selection, and does not
# choose any arbitrary rig. Ordinary scenes and locked roots are untouched.
func pick_anchor(scene):
	var fig=sole_figure(scene)
	if fig:return fig
	if not is_instance_valid(scene) or not scene is Node2D or scene is Layer or scene.has_meta("atelier_group") or workspace.layers.protected(scene):return null
	var visible_count=0
	for n in scene.find_children("*","Node2D",true,false):
		if n.has_meta("atelier_group") and n.owner==scene and n.is_visible_in_tree() and not workspace.layers.protected(n):visible_count+=1
	return scene if visible_count>0 else null

# Godot's 2D editor may not forward canvas GUI input without a native
# selection. Wait for native restoration before supplying a neutral anchor.
func bootstrap_scene_selection(scene):
	for i in 2:await get_tree().process_frame
	if not is_instance_valid(scene) or scene!=EditorInterface.get_edited_scene_root() or workspace.native_selection or not workspace.enabled.button_pressed or group_keys.active:return
	if not EditorInterface.get_selection().get_selected_nodes().is_empty():return
	var anchor=pick_anchor(scene)
	if not anchor:return
	picking.select_nodes([anchor])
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
	# Native selection_changed can be deferred; sync the canonical Pen target
	# before showing or routing a canvas-first tool in the new Art.
	pen._selection()
	if chosen!=nodes.art:
		# Node editing survives an artist's deliberate change of visible Art.
		# Always cancel the old gesture/link; no write into the newly selected
		# document. Never carry the mode across a scene, lock or key transaction.
		var keep_drawing=not first_canvas and chosen is Art and picking.allowed(chosen) and not workspace.native_selection and workspace.layers.pose_lock_reason().is_empty()
		if not keep_drawing:stop_drawing()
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
