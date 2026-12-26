@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

const Layer=preload("../runtime/layer.gd")
const SceneLink=preload("scene_link.gd")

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
		numeric_bone=numeric_bones[i]
		refresh_numeric()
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
	layer.item_selected.connect(func(_i):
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
		if index==BIND: rebuild()
		if index!=BIND:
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
			branch_choice.add_item(L10n.pair("Ветвь: ", "Branch: ")+str(b.name))
			branch_choice.set_item_tooltip(branch_choice.item_count-1,str(root.get_path_to(b)))
	branch_choice.select(found.find(chain)+1 if is_instance_valid(chain) else 0)

func refresh():
	refresh_branch()
	hint.text=[L10n.t("Риг · выберите режим слева"),L10n.t("Потяните первую кость, затем кликайте • Enter завершить"),L10n.t("Суставы: тяните круглую ручку, в т.ч. конец последней кости • длина и rest · рисунок на месте"),L10n.t("Выберите слой и нажмите на кость"),L10n.t("Поза: тяните середину, чтобы повернуть звено • Esc отмена")][mode.selected]
	if mode.selected==BIND and layer.selected>=0 and layer.selected<targets.size():
		var node=targets[layer.selected]
		if not is_instance_valid(node):return
		unlink.disabled=not is_instance_valid(node.driver)
		var label=str(node.driver.name) if not unlink.disabled else L10n.t("без кости")
		hint.text="→ "+label+L10n.t("  · нажмите кость")
	if mode.selected==BIND and uses_multi_binding():
		var members=binding_nodes()
		unlink.disabled=members.is_empty() or not members.any(func(n):return is_instance_valid(n.driver))
		hint.text=L10n.pair("Выбрано слоёв: %d • нажмите кость", "%d selected layers • click a bone")%members.size()
	layer.disabled=uses_multi_binding()
	if mode.selected==BIND and targets.is_empty():hint.text=L10n.t("Сначала импортируйте SVG")
	if mode.selected==CHAIN and chain!=null and anchor!=null:hint.text=L10n.pair("Щелчок — звено от конца кости • Enter — закончить", "Click to extend from bone tip • Enter to finish")
	if mode.selected in [CHAIN,JOINT] and not marker_points().is_empty():
		hint.text+=L10n.pair(" · Marker2D — привязка, Alt — свободно"," · Snap to Marker2D, Alt for free movement")
	hint.tooltip_text=hint.text
	refresh_numeric()

func refresh_numeric():
	var use=is_instance_valid(root) and root.is_inside_tree() and is_instance_valid(skeleton()) and mode.selected in [JOINT,POSE]
	numeric.visible=use
	if not use:return
	var found=bones()
	if found!=numeric_bones:
		numeric_bones=found
		bone_choice.clear()
		for b in found:
			bone_choice.add_item(str(b.name))
			bone_choice.set_item_tooltip(bone_choice.item_count-1,str(root.get_path_to(b)))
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
		var p=end(numeric_bone)
		coordinate_x.set_value_no_signal(p.x)
		coordinate_y.set_value_no_signal(p.y)
		angle.set_value_no_signal(rad_to_deg(angle_difference(numeric_bone.rest.get_rotation(),numeric_bone.rotation)))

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
	layer.clear()
	targets.clear()
	for node in root.find_children("*","Node2D",true,false):
		if not node.has_meta("artwork") or not node.has_method("rebase"):continue
		targets.append(node)
		layer.add_item("  ".repeat(maxi(0,root.get_path_to(node).get_name_count()-1))+str(node.name))
		layer.set_item_tooltip(layer.item_count-1,str(root.get_path_to(node)))
		if node==host.chosen:layer.select(targets.size()-1)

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

func end(b):
	return (root.global_transform.affine_inverse()*b.global_transform)*Vector2(b.get_length(),0)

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
	for b in bones():
		var a:Vector2=xf*(root.global_transform.affine_inverse()*b.global_transform).origin
		var z:Vector2=xf*end(b)
		var selected:bool=b==moving or b==chain or (mode.selected in [JOINT,POSE] and b==numeric_bone) or (mode.selected==BIND and layer.selected>=0 and is_instance_valid(targets[layer.selected]) and targets[layer.selected].driver==b)
		var color=Color.WHITE if b==moving else Giz.ACTIVE if selected else Giz.HOT
		var axis=(z-a).normalized()
		var wing=axis.orthogonal()*minf(6*Giz.scale_ui(),a.distance_to(z)*0.12)
		var center=a.lerp(z,0.22)
		if a.distance_to(z)>12:
			var body=PackedVector2Array([a,center+wing,z,center-wing])
			if selected:overlay.draw_colored_polygon(body,Color(color,0.12))
			Giz.path(overlay,body+PackedVector2Array([a]),color,1.25)
		for p in [a,z]:Giz.knob(overlay,p,color,false,not selected,selected)
		if mode.selected==JOINT and not b.get_children().any(func(n):return n is Bone2D):
			Giz.ring(overlay,z,Giz.ACTIVE)
	if anchor!=null:
		overlay.draw_dashed_line(xf*anchor,xf*cursor,Color.WHITE,2,6)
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
	refresh_branch()
	hint.text=L10n.t("Щелчок — следующее звено • Enter — конец цепи")

func solve():
	solve_figure(root)

func solve_figure(figure):
	if not is_instance_valid(figure) or not figure.is_inside_tree():return
	for node in figure.find_children("*","Node2D",true,false):
		if not node is Layer or not node.has_meta("artwork"):continue
		if is_instance_valid(node.driver):node.solve()
		# Keep the mesh in the same pose as rigid children during canvas input.
		if node.field:node.update_skin()

func uses_multi_binding():
	return EditorInterface.get_selection().get_selected_nodes().size()>1

func binding_nodes():
	if not is_instance_valid(root):return []
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()<=1:
		return [targets[layer.selected]] if layer.selected>=0 and layer.selected<targets.size() else []
	# Do not partially bind a mixed or non-art selection. Parent+child selection
	# binds the parent only, allowing unmodified local and explicit child drivers.
	for n in selected:
		if not is_instance_valid(n) or not root.is_ancestor_of(n) or not n.has_meta("artwork") or not n.has_method("rebase") or not targets.has(n):return []
	return selected.filter(func(n):return not selected.any(func(other):return other!=n and other.is_ancestor_of(n)))

func bind_layer(b):
	if host.group_keys.active or (b!=null and not bones().has(b)):return
	var members=binding_nodes()
	if members.is_empty():return
	for node in members:
		if not is_instance_valid(node) or not root.is_ancestor_of(node) or host.workspace.layers.protected(node,true):return
		if b and (node.skin_owner()!=null or node.find_children("*","Node2D",true,false).any(func(c):return c.has_method("update_skin") and c.field!=null)):
			hint.text=L10n.t("Сначала снимите сетку в панели «Веса»")
			return
	var changed=members.filter(func(n):return n.driver!=b)
	if changed.is_empty():return
	solve()
	var history=host.get_undo_redo()
	history.create_action(L10n.t("Привязать рисунок") if b else L10n.t("Отвязать рисунок"),UndoRedo.MERGE_DISABLE,root)
	for node in changed:
		history.add_do_property(node,"driver",b)
		history.add_undo_property(node,"driver",node.driver)
	history.commit_action()
	refresh()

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
		var delta:float=angle_difference(r[1].get_rotation(),r[0].get_rotation())
		b.transform=Transform2D(v.angle(),inv*a)
		b.rest=Transform2D(v.angle()-delta,inv*a)
		b.set_length(v.length())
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

func reset_preview():
	if not has_preview():return
	var old=preview_base
	preview_base={}
	restore_pose(old)
	refresh_numeric()
	host.update_overlays()

func apply_preview():
	if not has_preview() or not edit_preview_mode() or moving!=null or host.group_keys.active or host.workspace.layers.protected(root,true):return
	if preview_base.figure!=root:return
	var old=preview_base
	var next=capture_pose()
	preview_base={}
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

func input(e):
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
	cursor=canvas().affine_inverse()*e.position
	if mode.selected in [CHAIN,JOINT] and not e.alt_pressed:cursor=snap_marker(cursor)
	if e is InputEventMouseMotion:
		if moving!=null:
			if mode.selected==JOINT:joint(cursor)
			if mode.selected==POSE:
				var pos:Vector2=moving.get_parent().to_local(root.to_global(cursor))
				moving.rotation=old_angle+angle_difference(press_angle,(pos-moving.position).angle())
				solve()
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
			solve()
			moving=b
			numeric_bone=b
			refresh_numeric()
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
	elif moving!=null:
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



