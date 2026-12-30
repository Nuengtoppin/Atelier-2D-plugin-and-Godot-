@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const Layer=preload("../runtime/layer.gd")
const Art=preload("../runtime/art.gd")
const SceneLink=preload("scene_link.gd")
const Bindings = preload("rig_bindings.gd")

enum { OFF, CHAIN, JOINT, BIND, POSE }
var host
var root
var bar:=HBoxContainer.new()
var mode:=OptionButton.new()
var layer:=OptionButton.new()
var hint:=Label.new()
var chain:Bone2D
var anchor=null
var moving:Bone2D
var tip:=false
var prior:Dictionary
var cursor:=Vector2.ZERO
var press_angle:=0.0
var old_angle:=0.0
var targets:Array=[]
var binding_caption=""
var binding_selection := []
var explicit_target
var detach_driver: Bone2D
var unlink:=Button.new()
var bone_choice:=OptionButton.new()
var branch_choice:=OptionButton.new()
var branch_bones=[]
var numeric:=HBoxContainer.new()
var coordinate_x:=SpinBox.new()
var coordinate_y:=SpinBox.new()
var angle:=SpinBox.new()
var numeric_apply:=Button.new()
var numeric_bones=[]
var numeric_bone:Bone2D
# Edit-only FK pose transaction. Native 2D keeps its original write-on-release.
var preview_base={}


func setup(plugin):
	host=plugin
	plugin.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,bar)
	for s in [L10n.t("Выбор"),L10n.t("Новая цепь"),L10n.t("Суставы / концы"),L10n.t("Привязка"),L10n.t("Поза / вращение")]:mode.add_item(s)
	bar.add_child(mode)
	bar.add_child(branch_choice)
	branch_choice.fit_to_longest_item=false
	branch_choice.custom_minimum_size.x=125
	branch_choice.tooltip_text=L10n.pair("Начать новую цепь от конца выбранной кости", "Start a branch at the tip of an existing bone")
	branch_choice.item_selected.connect(choose_branch)
	branch_choice.hide()
	bar.add_child(layer)
	unlink.text=L10n.t("Отвязать")
	unlink.pressed.connect(func():bind_layer(null))
	bar.add_child(unlink)
	bar.add_child(numeric)
	numeric.add_child(bone_choice)
	bone_choice.fit_to_longest_item=false
	bone_choice.custom_minimum_size.x=96
	bone_choice.tooltip_text=L10n.t("Выбрать звено без щелчка по холсту")
	bone_choice.item_selected.connect(func(i):
		if i<0 or i>=numeric_bones.size():return
		var bone = numeric_bones[i]
		if not is_instance_valid(bone) or not bones().has(bone):return
		if mode.selected == BIND:
			if not binding_plan().by_bone.has(bone):return
			detach_driver = bone
		numeric_bone = bone
		refresh()
		host.update_overlays())
	for f in [coordinate_x,coordinate_y,angle]:
		f.min_value=-100000 if f!=angle else -360
		f.max_value=100000 if f!=angle else 360
		f.step=0.1
		f.custom_minimum_size.x=88
		numeric.add_child(f)
	coordinate_x.prefix="X"
	coordinate_y.prefix="Y"
	coordinate_x.tooltip_text=L10n.t("Координата конца в пространстве группы")
	coordinate_y.tooltip_text=coordinate_x.tooltip_text
	angle.prefix="°"
	angle.tooltip_text=L10n.t("Угол относительно исходного положения (rest)")
	numeric_apply.pressed.connect(apply_numeric)
	numeric.add_child(numeric_apply)
	numeric.hide()
	bar.add_child(hint)
	hint.clip_text=true
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mode.item_selected.connect(select)
	layer.item_selected.connect(func(i):
		if mode.selected != BIND or uses_multi_binding() or i < 0 or i >= targets.size():return
		explicit_target = targets[i]
		detach_driver = null
		refresh()
		host.update_overlays())
	bar.hide()

func close():
	cancel()
	host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,bar)
	bar.queue_free()

func open(node):
	cancel()
	root=node
	numeric_bone=null
	numeric_bones.clear()
	bone_choice.clear()
	binding_selection.clear()
	explicit_target = null
	detach_driver = null
	targets.clear()
	layer.clear()
	bar.visible=root!=null
	select(OFF)

func select(index):
	if host.group_keys.active and index!=OFF:return
	cancel()
	mode.select(index)
	layer.visible=index==BIND
	unlink.visible=layer.visible
	unlink.disabled=true
	if index!=OFF and root:
		if index==BIND:
			detach_driver = null
			explicit_target = null
			rebuild()
		if index!=BIND and not host.edit_screen.active:
			# Geometry/pose tools operate the existing figure without losing the artist's layer.
			var keep=index in [JOINT,POSE] and is_instance_valid(host.chosen) and host.chosen is Layer and root.is_ancestor_of(host.chosen)
			if not keep:EditorInterface.edit_node(root)
	refresh()
	host.update_overlays()

func choose_branch(index):
	if mode.selected!=CHAIN or not is_instance_valid(root):return
	if host.workspace.layers.protected(root,true):return
	chain=null
	anchor=null
	if index>0 and index<=branch_bones.size():
		var b=branch_bones[index-1]
		if is_instance_valid(b) and b.is_inside_tree() and bones().has(b):
			var why = _axis_blocker(b)
			if why != "":
				refresh()
				_refuse(why)
				return
			chain=b
			anchor=end(b)
			cursor=anchor
	refresh()
	host.update_overlays()

func refresh_branch():
	branch_choice.visible=mode.selected==CHAIN
	if not branch_choice.visible:return
	var found=bones()
	if found!=branch_bones or branch_choice.item_count==0:
		branch_bones=found
		branch_choice.clear()
		branch_choice.add_item(L10n.pair("Новая цепь", "New root chain"))
		for b in found:
			branch_choice.add_item(str(b.name))
	# Inspector edits to a native angle or a node name keep the same objects.
	for i in found.size():
		var b = found[i]
		var label = L10n.pair("Ветвь: ", "Branch: ") + str(b.name)
		var why = _axis_blocker(b)
		var note = why if why else str(root.get_path_to(b))
		if branch_choice.get_item_text(i + 1) != label:
			branch_choice.set_item_text(i + 1, label)
		if branch_choice.is_item_disabled(i + 1) != (why != ""):
			branch_choice.set_item_disabled(i + 1, why != "")
		if branch_choice.get_item_tooltip(i + 1) != note:
			branch_choice.set_item_tooltip(i + 1, note)
	branch_choice.select(found.find(chain)+1 if is_instance_valid(chain) else 0)

func refresh():
	refresh_branch()
	match mode.selected:
		BIND:
			_refresh_binding()
			hint.tooltip_text = hint.text
			return
		CHAIN:
			hint.text = L10n.pair("Тяните первую кость · ЛКМ — звено · Enter — конец",
					"Drag the first bone · click to extend · Enter to finish")
			if chain != null and anchor != null:
				hint.text = L10n.pair("ЛКМ — звено · Enter — конец · кости уже записаны",
						"Click to extend · Enter to finish · bones committed")
		JOINT:
			hint.text = L10n.pair("Основа · тяните конец · отпустите для записи · Esc — сброс",
					"Rest · drag an end · release to commit · Esc to cancel")
		POSE:
			hint.text = L10n.t("Поза: тяните середину, чтобы повернуть звено • Esc отмена")
			if host.edit_screen.active:
				hint.text = L10n.pair("FK · угол от основы · Применить — один шаг отмены",
						"FK · angle from rest · Apply makes one Undo step")
		_:
			hint.text = L10n.t("Риг · выберите режим слева")
	if mode.selected in [CHAIN,JOINT] and not marker_points().is_empty():
		hint.text+=L10n.pair(" · Marker2D — привязка, Alt — свободно"," · Snap to Marker2D, Alt for free movement")
	hint.tooltip_text=hint.text
	refresh_numeric()

func _sync_bones(found):
	if found != numeric_bones:
		numeric_bones = found
		bone_choice.clear()
		for b in found:
			bone_choice.add_item(str(b.name))
	for i in found.size():
		var name = str(found[i].name)
		var path = str(root.get_path_to(found[i]))
		if bone_choice.get_item_text(i) != name:
			bone_choice.set_item_text(i, name)
		if bone_choice.get_item_tooltip(i) != path:
			bone_choice.set_item_tooltip(i, path)

func refresh_numeric():
	var use=is_instance_valid(root) and root.is_inside_tree() and is_instance_valid(skeleton()) and mode.selected in [JOINT,POSE]
	numeric.visible=use
	if not use:return
	var found=bones()
	_sync_bones(found)
	numeric_apply.show()
	bone_choice.tooltip_text=L10n.t("Выбрать звено без щелчка по холсту")
	if not is_instance_valid(numeric_bone) or not found.has(numeric_bone):numeric_bone=found[0] if not found.is_empty() else null
	var enabled=is_instance_valid(numeric_bone) and not host.workspace.layers.protected(root,true)
	bone_choice.disabled=found.is_empty()
	numeric_apply.disabled=not enabled
	coordinate_x.editable=enabled
	coordinate_y.editable=enabled
	angle.editable=enabled
	coordinate_x.visible=mode.selected==JOINT
	coordinate_y.visible=coordinate_x.visible
	angle.visible=mode.selected==POSE
	numeric_apply.text=L10n.t("Задать конец") if mode.selected==JOINT else L10n.t("Задать угол")
	numeric_apply.tooltip_text=L10n.t("Записать координаты конца / длину в rest (Undo)") if mode.selected==JOINT else L10n.t("Записать поворот относительно rest (Undo)")
	if enabled:
		bone_choice.select(found.find(numeric_bone))
		refresh_numeric_values()
		if mode.selected == JOINT:
			var why = _joint_blocker(numeric_bone, true)
			if why != "":
				numeric_apply.disabled = true
				coordinate_x.editable = false
				coordinate_y.editable = false
				numeric_apply.tooltip_text = why
				_refuse(why)

func refresh_numeric_values():
	if not is_instance_valid(numeric_bone):
		return
	var point: Vector2 = end(numeric_bone)
	coordinate_x.set_value_no_signal(point.x)
	coordinate_y.set_value_no_signal(point.y)
	angle.set_value_no_signal(rad_to_deg(angle_difference(numeric_bone.rest.get_rotation(), numeric_bone.rotation)))

func apply_numeric():
	if host.group_keys.active:return
	if not is_instance_valid(numeric_bone) or host.workspace.layers.protected(root,true):return
	if mode.selected==POSE:
		var b=numeric_bone
		var value=b.rest.get_rotation()+deg_to_rad(angle.value)
		if edit_preview_mode():
			if not is_equal_approx(b.rotation,value):
				begin_preview()
				b.rotation=value
		else:host.change(b,"rotation",b.rotation,value,L10n.t("Задать угол кости"))
		solve()
	elif mode.selected==JOINT:
		var why = _joint_blocker(numeric_bone, true)
		if why != "":
			_refuse(why)
			return
		var p=Vector2(coordinate_x.value,coordinate_y.value)
		if end(numeric_bone).distance_to(p)<0.001:return
		solve()
		moving=numeric_bone
		tip=true
		prior=snapshot()
		joint(p)
		var next=snapshot()
		var old=prior
		moving=null
		prior={}
		if old!=next:
			var h=host.get_undo_redo()
			h.create_action(L10n.t("Задать конец кости"),UndoRedo.MERGE_DISABLE,root)
			h.add_do_method(self,"restore",next)
			h.add_undo_method(self,"restore",old)
			h.commit_action()
	refresh()
	host.update_overlays()

func rebuild():
	var selected = EditorInterface.get_selection().get_selected_nodes()
	var target = host.chosen if selected.size() == 1 and selected[0] == host.chosen else null
	if selected == binding_selection and is_instance_valid(explicit_target):
		target = explicit_target
	else:
		explicit_target = null
		if selected != binding_selection:
			detach_driver = null
	binding_selection = selected
	layer.clear()
	targets.clear()
	for node in root.find_children("*","Node2D",true,false):
		if not node is Layer or node.figure!=root or not node.has_meta("artwork"):continue
		targets.append(node)
		layer.add_item("  ".repeat(maxi(0,root.get_path_to(node).get_name_count()-1))+host.workspace.layers.layer_caption(node))
		layer.set_item_tooltip(layer.item_count-1,str(root.get_path_to(node)))
	# OptionButton auto-selects the first item as it is inserted. No chosen
	# artwork (including a Bone2D or an empty selection) means no Bind target.
	layer.select(targets.find(target))

func skeleton():
	if not is_instance_valid(root):return null
	# Keep the original convention for multi-rig scenes, otherwise require
	# one unambiguous direct child. Do not select a nested figure's skeleton.
	var found=null
	var count=0
	for child in root.get_children():
		if not child is Skeleton2D:continue
		if child.name==&"Skeleton2D":return child
		found=child
		count+=1
	return found if count==1 else null

func bones():
	var sk=skeleton()
	return sk.find_children("*","Bone2D",true,false) if sk else []

# Godot's Bone2D gizmo angle is local to the bone, independent of its
# Node2D rotation. Use this vector in both rest and live frames.
static func local_tip(b: Bone2D) -> Vector2:
	return Vector2.from_angle(b.get_bone_angle()) * b.get_length()


func end(b):
	return (root.global_transform.affine_inverse()*b.global_transform) * local_tip(b)


func _axis_blocker(b: Bone2D) -> String:
	if b.get_autocalculate_length_and_angle():
		return L10n.pair("%s · автоось · правьте основу в Bone2D",
				"%s · auto axis · edit rest in Bone2D") % b.name
	if not is_zero_approx(angle_difference(0, b.get_bone_angle())):
		return L10n.pair("%s · bone_angle ≠ 0° · основа в Bone2D",
				"%s · bone_angle ≠ 0° · edit rest in Bone2D") % b.name
	return ""


func _joint_blocker(b: Bone2D, at_tip: bool) -> String:
	# Moving the shared base also rebuilds the parent and sibling branches.
	# joint() authors +X links. Reject the entire affected edit before the
	# first transform, including when the unsupported bone is a descendant.
	var first = b
	var parent = b.get_parent()
	if not at_tip and parent is Bone2D and end(parent).distance_to(root.to_local(b.global_position)) < 0.01:
		first = parent
	for bone in [first] + first.find_children("*", "Bone2D", true, false):
		var why = _axis_blocker(bone)
		if not why.is_empty():
			return why
		for frame in [bone.transform, bone.rest, bone.get_parent().global_transform]:
			if not frame.is_finite() or absf(frame.determinant()) < 0.000001:
				return L10n.pair("%s · проверьте масштаб и основу в Bone2D",
						"%s · check scale and rest in Bone2D") % bone.name
	return ""


func _refuse(why: String):
	hint.text = why
	hint.tooltip_text = why

func canvas():
	return host.canvas_for(root)

func marker_points()->PackedVector2Array:
	var result:=PackedVector2Array()
	if not is_instance_valid(root) or not root.is_inside_tree():return result
	var inv:Transform2D=root.global_transform.affine_inverse()
	var scene=EditorInterface.get_edited_scene_root()
	for m in root.find_children("*","Marker2D",true,false):
		if m.is_visible_in_tree() and (m.owner==scene or SceneLink.root(m,scene)!=null):
			result.append(inv*m.global_position)
	return result

func snap_marker(point:Vector2)->Vector2:
	var best:float=9.0*Giz.scale_ui()
	var result:=point
	var xf:Transform2D=canvas()
	for target in marker_points():
		var distance:=xf.basis_xform(target-point).length()
		if distance<best:
			result=target
			best=distance
	return result

func draw_tools(overlay,passive=false):
	if not host.effect_context.overlay_visible():return
	# Remember the visibility preference, but only show passive bones in Rig.
	if passive and host.edit_screen.active and host.edit_screen.category!="rig":return false
	if not is_instance_valid(root) or (mode.selected==OFF and not passive):return false
	if not root.is_inside_tree() or not root.is_visible_in_tree() or not is_instance_valid(skeleton()):return false
	var xf:Transform2D=canvas()
	if host.edit_screen.active and mode.selected in [CHAIN,JOINT]:
		for point in marker_points():
			var p:=xf*point
			for axis in [Vector2.RIGHT,Vector2.DOWN]:
				overlay.draw_line(p-axis*5*Giz.scale_ui(),p+axis*5*Giz.scale_ui(),Giz.OK,1.4,true)
	var active_bone = numeric_bone if mode.selected in [JOINT,POSE] else null
	if mode.selected == BIND and bone_choice.selected >= 0:
		active_bone = detach_driver
	for b in bones():
		var a:Vector2=xf*(root.global_transform.affine_inverse()*b.global_transform).origin
		var z:Vector2=xf*end(b)
		var selected:bool=b==moving or b==chain or b==active_bone
		var color=Giz.DRAG if b==moving else Giz.ACTIVE if selected else Giz.HOT
		var axis=(z-a).normalized()
		var wing=axis.orthogonal()*a.distance_to(z)*0.12
		var center=a.lerp(z,0.22)
		if a.distance_to(z)>12:
			var body=PackedVector2Array([a,center+wing,z,center-wing])
			var outline = body + PackedVector2Array([a])
			if selected:
				overlay.draw_colored_polygon(body,Color(color,0.12))
				# Keep the active link readable on matching fills, like its end knobs.
				overlay.draw_polyline(outline, Color(Giz.INK, 0.82), 3.25 * Giz.scale_ui(), true)
			Giz.path(overlay,outline,color,1.25)
		for p in [a,z]:Giz.knob(overlay,p,color,false,not selected,selected)
		if mode.selected==JOINT and not b.get_children().any(func(n):return n is Bone2D):
			Giz.ring(overlay,z,Giz.ACTIVE)
	if anchor!=null:
		overlay.draw_dashed_line(xf*anchor,xf*cursor,Giz.DRAG,2,6)
	return true

func pick(p,ends):
	var result=null
	var best=15.0*Giz.scale_ui()
	var xf:Transform2D=canvas()
	for b in bones():
		var a:Vector2=xf*(root.global_transform.affine_inverse()*b.global_transform).origin
		var z:Vector2=xf*end(b)
		var q:Vector2=Geometry2D.get_closest_point_to_segment(p,a,z)
		if ends:q=z if p.distance_to(z)<p.distance_to(a) else a
		if p.distance_to(q)<best:
			result=b
			best=p.distance_to(q)
			tip=q==z
	return result

func add_link(start:Vector2,finish:Vector2):
	if host.group_keys.active:return
	if start.distance_to(finish)<3:return
	var parent:Node2D=chain if is_instance_valid(chain) and chain.is_inside_tree() else skeleton()
	if not is_instance_valid(parent):return
	if parent is Bone2D:
		var why = _axis_blocker(parent)
		if why != "":
			_refuse(why)
			return
	var inv:Transform2D=parent.global_transform.affine_inverse()*root.global_transform
	var axis:=inv.basis_xform(finish-start)
	var b:=Bone2D.new()
	b.name="Bone_"+str(bones().size()+1)
	while parent.has_node(NodePath(b.name)):b.name=str(b.name)+"_"
	b.set_meta("title",L10n.t("Кость ")+str(bones().size()+1))
	b.set_autocalculate_length_and_angle(false)
	b.set_bone_angle(0)
	b.set_length(axis.length())
	b.rest=Transform2D(axis.angle(),inv*start)
	b.transform=b.rest
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Создать кость"),UndoRedo.MERGE_DISABLE,root)
	h.add_do_method(parent,"add_child",b)
	h.add_do_method(b,"set_owner",EditorInterface.get_edited_scene_root())
	h.add_do_reference(b)
	h.add_undo_method(parent,"remove_child",b)
	h.commit_action()
	chain=b
	anchor=finish
	refresh()

func solve():
	solve_figure(root)

func solve_figure(figure):
	if not is_instance_valid(figure) or not figure.is_inside_tree():return
	for node in figure.find_children("*","Node2D",true,false):
		if not node is Layer or not node.has_meta("artwork"):continue
		if is_instance_valid(node.driver):node.solve()
		# Keep the mesh in the same pose as rigid children during canvas input.
		if node.field:node.update_skin()

func references_bone(value,b,ids,seen,depth=0):
	if depth>32:return true # Uninspectable cyclic data: fail closed.
	match typeof(value):
		TYPE_OBJECT:
			if value is Node:return value==b
			if value is Resource and not value is Script and not seen.has(value):
				seen[value]=true
				if value is Animation:
					for i in value.get_track_count():
						if references_bone(value.track_get_path(i),b,ids,seen,depth+1):return true
				for prop in value.get_property_list():
					if prop.usage & PROPERTY_USAGE_STORAGE and references_bone(value.get(prop.name),b,ids,seen,depth+1):return true
		TYPE_DICTIONARY:
			for k in value:
				if references_bone(k,b,ids,seen,depth+1) or references_bone(value[k],b,ids,seen,depth+1):return true
		TYPE_ARRAY,TYPE_PACKED_STRING_ARRAY:
			for item in value:
				if references_bone(item,b,ids,seen,depth+1):return true
		TYPE_STRING,TYPE_STRING_NAME,TYPE_NODE_PATH:
			var token=str(value).trim_prefix("node:")
			var target=token.get_slice(":",0).get_file()
			if ids.has(token) or target==str(b.name) or target=="%"+str(b.name):return true
	return false

func delete_blocker(b):
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(b) or mode.selected!=JOINT or not bones().has(b) or b.owner!=scene or host.workspace.layers.protected(b) or moving!=null or has_preview():
		return L10n.pair("Выберите доступную кость в режиме суставов.","Select an editable bone in Joint mode.")
	if b.get_child_count()>0:return L10n.pair("Сначала переместите или удалите дочерние узлы.","Move or remove child nodes first.")
	var persistent=func(c):return (c.flags & Object.CONNECT_PERSIST)!=0
	if b.get_incoming_connections().any(persistent) or b.get_signal_list().any(func(s):return b.get_signal_connection_list(s.name).any(persistent)):
		return L10n.pair("Сначала отключите сигналы кости.","Disconnect bone signals first.")
	if skeleton().get_modification_stack()!=null:return L10n.pair("У скелета есть модификаторы.","Skeleton has modifiers.")
	var ids=[]
	for key in [&"atelier_bone_id",&"atelier_motion_id"]:
		if str(b.get_meta(key,""))!="":ids.append(str(b.get_meta(key)))
	var seen={}
	for node in [scene]+scene.find_children("*","",true,false):
		if node==b:continue
		if node is Layer and node.driver==b:return L10n.pair("Сначала отвяжите слой %s.","Unlink layer %s first.")%node.name
		for prop in node.get_property_list():
			if (prop.usage & PROPERTY_USAGE_STORAGE)==0:continue
			if references_bone(node.get(prop.name),b,ids,seen):
				return L10n.pair("Кость используется в %s · %s. Сначала снимите связь.","Bone in use by %s · %s. Remove the reference first.")%[node.name,prop.name]
	return ""

func delete_leaf(b):
	var reason=delete_blocker(b)
	if reason!="":return reason
	var parent=b.get_parent()
	var h=host.get_undo_redo()
	h.create_action(L10n.pair("Удалить кость","Delete bone"),UndoRedo.MERGE_DISABLE,root)
	h.add_do_method(parent,"remove_child",b)
	h.add_undo_method(parent,"add_child",b)
	h.add_undo_method(parent,"move_child",b,b.get_index())
	h.add_undo_method(b,"set_owner",b.owner)
	h.add_undo_reference(b)
	h.commit_action()
	refresh()
	host.update_overlays()
	return ""

func inspect_bone(b):
	if has_preview() or not bones().has(b):return
	numeric_bone=b
	host.workspace.run("pose")
	refresh_numeric()

func uses_multi_binding():
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()>1:return true
	if not host.edit_screen.active or selected.size()!=1:return false
	var n=selected[0]
	return n==root or (targets.has(n) and not n is Art)

func binding_nodes() -> Array:
	# A native selection signal can arrive a frame after the input. Never
	# act on a picker belonging to a different scope in that interval.
	var selected = EditorInterface.get_selection().get_selected_nodes()
	if selected != binding_selection or not is_instance_valid(root):
		return []
	if not host.workspace.path_scope_reason("bind").is_empty():
		return []
	if uses_multi_binding():
		return selected
	if layer.selected < 0 or layer.selected >= targets.size():
		return []
	return [targets[layer.selected]]


func binding_plan():
	return Bindings.new(self, binding_nodes())


func _refresh_binding():
	var multi = uses_multi_binding()
	layer.disabled = multi
	var plan = binding_plan()
	binding_caption = "%s · %d" % [plan.title, plan.total]
	var drivers = plan.by_bone.keys()
	if not detach_driver and drivers.size() == 1:
		detach_driver = drivers[0]
	var selected = drivers.find(detach_driver)
	# After a detach, require a new choice rather than silently arming the
	# remaining bone for the next press (including a double click).
	numeric.visible = drivers.size() > 1 or (selected < 0 and not drivers.is_empty())
	for control in [coordinate_x, coordinate_y, angle, numeric_apply]:
		control.hide()
	_sync_bones(drivers)
	bone_choice.disabled = drivers.is_empty()
	bone_choice.select(selected)
	if selected < 0:
		bone_choice.text = L10n.pair("От кости…", "From bone…")
	bone_choice.tooltip_text = L10n.pair("Выбор кости для отвязки. Свободные рисунки не привязываются.",
			"Choose a bone to detach. Unbound drawings stay free.")
	unlink.disabled = selected < 0
	unlink.text = L10n.t("Отвязать")
	unlink.tooltip_text = bone_choice.tooltip_text
	if selected >= 0:
		var members = plan.by_bone[detach_driver]
		unlink.text += " %s · %d" % [detach_driver.name, members.size()]
		unlink.tooltip_text = L10n.pair("Снять с %s · назначений %d · рисунков %d",
				"Detach from %s · assignments %d · drawings %d") % [
				root.get_path_to(detach_driver), members.size(), plan.affected(members)]
	if not multi and layer.selected < 0:
		layer.text = L10n.pair("Выберите слой", "Choose layer")
	if plan.total == 0:
		hint.text = L10n.pair("Выберите рисунок, слой или группу для привязки.",
				"Choose a drawing, layer or group to bind.")
	elif plan.attach.is_empty():
		hint.text = plan.summary()
		if selected < 0 and drivers:
			hint.text += L10n.pair(" · выберите кость в списке", " · choose a bone in the list")
		elif plan.weighted > 0:
			hint.text += L10n.pair(" · веса правятся в «Весах»", " · edit weights in Weights")
	else:
		var action = L10n.pair("Жёстко · нажмите кость", "Rigid · click a bone")
		if plan.attach.size() == 1 and is_instance_valid(plan.attach[0].driver):
			action = L10n.pair("Жёстко · клик для замены", "Rigid · click to replace")
		elif plan.attach.size() == 1 and plan.attach[0].upstream():
			action = L10n.pair("Связь у группы · клик для отдельной привязки",
					"Inherited link · click for a separate binding")
		hint.text = "%s · %s" % [action, plan.summary()]
	layer.tooltip_text = hint.text + "\n" + L10n.pair(
			"Нажмите кость на холсте для жёсткой привязки. Один клик — один шаг отмены. Для сетки выберите «Веса».",
			"Click a bone on the canvas for a rigid binding. Each click is one Undo step. For a mesh, choose Weights.")


func bind_layer(b):
	if mode.selected != BIND or host.group_keys.active or has_preview() or not is_instance_valid(root):
		return
	var plan = binding_plan()
	if b and (not bones().has(b) or host.workspace.layers.protected(b)):
		_refuse(L10n.pair("Выберите доступную кость.", "Choose an editable bone."))
		return
	var members = plan.attach if b else plan.by_bone.get(detach_driver, [])
	var changed = members.filter(func(n): return not b or n.driver != b)
	if changed.is_empty():
		refresh()
		# A canvas click requests a rigid link, not a detach selection. If
		# every drawing already uses a mesh, explain that conflict explicitly
		# instead of leaving the unrelated bone-list prompt as click feedback.
		if b and plan.total > 0 and plan.weighted == plan.total and plan.skipped == 0:
			_refuse(L10n.t("Сначала снимите сетку в панели «Веса»"))
		return
	var driver = b if b else detach_driver
	detach_driver = driver
	numeric_bone = driver
	solve()
	var history = host.get_undo_redo()
	var label = L10n.t("Привязать рисунок") if b else L10n.t("Отвязать рисунок")
	history.create_action(label, UndoRedo.MERGE_DISABLE, root)
	for node in changed:
		if node.field != null:
			history.add_do_property(node, "skin_data", Bindings.without_channel(node, driver))
			history.add_undo_property(node, "skin_data", node.skin_data)
		else:
			history.add_do_property(node, "driver", b)
			history.add_undo_property(node, "driver", node.driver)
	history.commit_action()
	refresh()
	var action = L10n.pair("Привязано", "Bound") if b else L10n.pair("Отвязано", "Detached")
	var affected = plan.affected(changed)
	hint.text = action + L10n.pair(" · %s · назначений %d · рисунков %d",
			" · %s · assignments %d · drawings %d") % [driver.name, changed.size(), affected]
	if affected < plan.total:
		hint.text += L10n.pair(" · пропуск %d", " · skipped %d") % (plan.total - affected)
		if plan.total - affected > plan.skipped:
			hint.text += L10n.pair(" · уже связано", " · already linked") if b else L10n.pair(" · другая связь или нет кости", " · other or no bone")
		hint.text += plan.skip_reasons()
	hint.tooltip_text = hint.text
	layer.tooltip_text = hint.text + "\n" + layer.tooltip_text

func snapshot():
	var state={"scene":root,"bones":{},"layers":{}}
	for b in bones():
		state.bones[b]=[b.transform,b.rest,b.get_length(),(root.global_transform.affine_inverse()*b.global_transform).origin,end(b)]
	for node in root.find_children("*","Node2D",true,false):
		if node.has_method("rebase") and is_instance_valid(node.driver):state.layers[node]=node.transform
	return state

func restore(state):
	for b in state.bones:
		if not is_instance_valid(b):continue
		var r:Array=state.bones[b]
		b.transform=r[0]
		b.rest=r[1]
		if not b.get_autocalculate_length_and_angle() and b.get_length() != r[2]:
			b.set_length(r[2])
	for node in state.layers:
		if not is_instance_valid(node):continue
		node.transform=state.layers[node]
		node.rebase()

func joint(p):
	var origin:Vector2=prior.bones[moving][4 if tip else 3]
	var link=moving if tip else moving.get_parent()
	if not link is Bone2D or prior.bones[link][4].distance_to(origin)>=0.01:link=null
	for b in prior.bones:
		var r:Array=prior.bones[b]
		if b!=moving and b!=link and (link==null or not link.is_ancestor_of(b)) and not moving.is_ancestor_of(b):continue
		var attached:bool=(b==moving and not tip) or (b.get_parent()==link and r[3].distance_to(origin)<0.01)
		var a:Vector2=p if attached else r[3]
		var z:Vector2=p if b==link else r[4]
		if a.distance_to(z)<3:
			restore(prior)
			return
		var inv:Transform2D=b.get_parent().global_transform.affine_inverse()*root.global_transform
		var v:=inv.basis_xform(z-a)
		# Rotate both original bases by the same delta. Rebuilding from just
		# the angle discards a native bone's scale, skew and handedness.
		var turn: float = r[0].x.angle_to(v)
		var pose: Transform2D = r[0].rotated(turn)
		var rest: Transform2D = r[1].rotated(turn)
		pose.origin = inv * a
		rest.origin = pose.origin + (r[1].origin - r[0].origin)
		b.transform = pose
		b.rest = rest
		b.set_length(v.length() / r[0].x.length())
	for node in prior.layers:node.rebase()

func edit_preview_mode():
	return host.edit_screen.active and mode.selected==POSE

func has_preview():return not preview_base.is_empty()

func preview_changed():
	if not has_preview():return false
	for b in preview_base.rotations:
		if is_instance_valid(b) and not is_equal_approx(b.rotation,preview_base.rotations[b]):return true
	return false

func capture_pose():
	var state={"figure":root,"rotations":{},"layers":{}}
	if not is_instance_valid(root) or not root.is_inside_tree():return state
	for b in bones():state.rotations[b]=b.rotation
	for node in root.find_children("*","Node2D",true,false):
		if node.has_method("rebase") and is_instance_valid(node.driver):state.layers[node]=node.transform
	return state

func restore_pose(state):
	if state.is_empty() or not is_instance_valid(state.figure):return
	for b in state.rotations:
		if is_instance_valid(b):b.rotation=state.rotations[b]
	# Restore exact saved local transforms as well as angles. No rest, shape,
	# key, or binding resource is rewritten; rebase re-establishes the solver's
	# transient offsets with the same visible pose and bone references.
	for node in state.layers:
		if is_instance_valid(node):
			node.transform=state.layers[node]
			node.rebase()
	solve_figure(state.figure)

func begin_preview():
	if not has_preview() and edit_preview_mode() and is_instance_valid(root):
		solve()
		preview_base=capture_pose()
		host.workspace.desk.schedule()

func reset_preview():
	if not has_preview():return
	var old=preview_base
	preview_base={}
	host.workspace.desk.schedule()
	restore_pose(old)
	refresh_numeric()
	host.update_overlays()

func apply_preview():
	if not has_preview() or not edit_preview_mode() or moving!=null or host.group_keys.active or host.workspace.layers.protected(root,true):return
	if preview_base.figure!=root:return
	var old=preview_base
	var next=capture_pose()
	preview_base={}
	host.workspace.desk.schedule()
	var changed=false
	for b in old.rotations:
		if not next.rotations.has(b):
			restore_pose(old)
			return
		if not is_equal_approx(old.rotations[b],next.rotations[b]):changed=true
	if not changed:
		restore_pose(old)
		return
	var h=host.get_undo_redo()
	h.create_action(L10n.t("Применить позу FK"),UndoRedo.MERGE_DISABLE,root)
	h.add_do_method(self,"restore_pose",next)
	h.add_undo_method(self,"restore_pose",old)
	h.commit_action()
	refresh()
	host.update_overlays()

func cancel(reset_pose=true):
	if is_instance_valid(moving) and is_instance_valid(root):
		if mode.selected==POSE:
			moving.rotation=old_angle
			solve()
		elif not prior.is_empty():restore(prior)
	moving=null
	prior={}
	chain=null
	anchor=null
	if reset_pose:reset_preview()

func _move_to_cursor():
	if mode.selected == JOINT:
		joint(cursor)
	elif mode.selected == POSE:
		var pos: Vector2 = moving.get_parent().to_local(root.to_global(cursor))
		moving.rotation = old_angle + angle_difference(press_angle, (pos - moving.position).angle())
		solve()

func input(e):
	if e is InputEventMouse and not host.effect_context.overlay_visible():return false
	if host.group_keys.active or not is_instance_valid(root) or not root.is_inside_tree() or absf(canvas().determinant())<0.000001:return false
	if mode.selected!=BIND and host.workspace.layers.protected(root,true):
		cancel()
		return false
	if e is InputEventKey and e.pressed:
		if e.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]:
			cancel()
			refresh()
			return true
		if e.keycode==KEY_Z and e.ctrl_pressed:cancel()
		return false
	if not e is InputEventMouse or not is_instance_valid(skeleton()):return false
	var previous_cursor := cursor
	cursor=canvas().affine_inverse()*e.position
	if mode.selected in [CHAIN,JOINT] and not e.alt_pressed:cursor=snap_marker(cursor)
	if e is InputEventMouseMotion:
		if moving != null:
			_move_to_cursor()
		return moving!=null or anchor!=null
	if not e is InputEventMouseButton:return false
	if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
		cancel()
		refresh()
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT:return false
	if e.pressed:
		if mode.selected==CHAIN:
			if anchor==null:anchor=cursor
			elif chain:add_link(anchor,cursor)
			return true
		var b=pick(e.position,mode.selected==JOINT)
		if not b:return true
		if mode.selected==BIND:bind_layer(b)
		elif mode.selected==JOINT:
			numeric_bone = b
			refresh()
			var why = _joint_blocker(b, tip)
			if why != "":
				_refuse(why)
				return true
			solve()
			moving=b
			prior=snapshot()
		elif mode.selected==POSE:
			solve()
			if edit_preview_mode():begin_preview()
			moving=b
			numeric_bone=b
			refresh_numeric()
			old_angle=b.rotation
			press_angle=(b.get_parent().to_local(root.to_global(cursor))-b.position).angle()
	elif mode.selected==CHAIN and chain==null and anchor!=null:
		if anchor.distance_to(cursor)<3:anchor=null
		else:add_link(anchor,cursor)
	elif moving != null:
		# A fast drag can deliver its only new position on button-up.
		# A stationary click near a joint must not move that joint.
		if cursor != previous_cursor:
			_move_to_cursor()
		if mode.selected==POSE:
			if not edit_preview_mode():host.change(moving,"rotation",old_angle,moving.rotation,L10n.t("Повернуть кость"))
		else:
			var next=snapshot()
			if next!=prior:
				var h=host.get_undo_redo()
				h.create_action(L10n.t("Передвинуть сустав"),UndoRedo.MERGE_DISABLE,root)
				h.add_do_method(self,"restore",next)
				h.add_undo_method(self,"restore",prior)
				h.commit_action()
		moving=null
		prior={}
		if edit_preview_mode() and not preview_changed():reset_preview()
		refresh_numeric()
	return true

func mouse(p:Vector2,kind:int):
	var e:InputEventMouse
	if kind==0:e=InputEventMouseMotion.new()
	else:
		e=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=kind>0
	e.position=canvas()*p
	assert(host._forward_canvas_gui_input(e))



