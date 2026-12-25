@tool
extends RefCounted

const Layer=preload("../runtime/layer.gd")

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
var numeric:=HBoxContainer.new()
var coordinate_x:=SpinBox.new()
var coordinate_y:=SpinBox.new()
var angle:=SpinBox.new()
var numeric_apply:=Button.new()
var numeric_bones=[]
var numeric_bone:Bone2D


func setup(plugin):
	host=plugin
	plugin.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,bar)
	for s in ["Выбор","Новая цепь","Суставы / концы","Привязка","Поза / вращение"]:mode.add_item(s)
	bar.add_child(mode)
	bar.add_child(layer)
	unlink.text="Отвязать"
	unlink.pressed.connect(func():bind_layer(null))
	bar.add_child(unlink)
	bar.add_child(numeric)
	numeric.add_child(bone_choice)
	bone_choice.fit_to_longest_item=false
	bone_choice.custom_minimum_size.x=96
	bone_choice.tooltip_text="Выбрать звено без щелчка по холсту"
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
	coordinate_x.tooltip_text="Координата конца в пространстве группы"
	coordinate_y.tooltip_text=coordinate_x.tooltip_text
	angle.prefix="°"
	angle.tooltip_text="Угол относительно исходного положения (rest)"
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

func refresh():
	hint.text=["Риг · выберите режим слева","Потяните первую кость, затем кликайте • Enter завершить","Суставы: тяните круглую ручку, в т.ч. конец последней кости • длина и rest · рисунок на месте","Выберите слой и нажмите на кость","Поза: тяните середину, чтобы повернуть звено • Esc отмена"][mode.selected]
	if mode.selected==BIND and layer.selected>=0 and layer.selected<targets.size():
		var node=targets[layer.selected]
		if not is_instance_valid(node):return
		unlink.disabled=not is_instance_valid(node.driver)
		var label=str(node.driver.name) if not unlink.disabled else "без кости"
		hint.text="→ "+label+"  · нажмите кость"
	if mode.selected==BIND and targets.is_empty():hint.text="Сначала импортируйте SVG"
	hint.tooltip_text=hint.text
	refresh_numeric()

func refresh_numeric():
	var use=is_instance_valid(root) and root.is_inside_tree() and root.has_node("Skeleton2D") and mode.selected in [JOINT,POSE]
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
	numeric_apply.text="Задать конец" if mode.selected==JOINT else "Задать угол"
	numeric_apply.tooltip_text="Записать координаты конца / длину в rest (Undo)" if mode.selected==JOINT else "Записать поворот относительно rest (Undo)"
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
		host.change(b,"rotation",b.rotation,b.rest.get_rotation()+deg_to_rad(angle.value),"Задать угол кости")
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
			h.create_action("Задать конец кости",UndoRedo.MERGE_DISABLE,root)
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

func bones():
	return root.get_node("Skeleton2D").find_children("*","Bone2D",true,false)

func end(b):
	return (root.global_transform.affine_inverse()*b.global_transform)*Vector2(b.get_length(),0)

func canvas():
	return (root.get_viewport_transform()*root.get_global_transform())

func draw_tools(overlay):
	if not is_instance_valid(root) or mode.selected==OFF:return false
	if not root.is_inside_tree() or not root.has_node("Skeleton2D"):return false
	var xf:Transform2D=canvas()
	for b in bones():
		var a:Vector2=xf*(root.global_transform.affine_inverse()*b.global_transform).origin
		var z:Vector2=xf*end(b)
		var selected:bool=b==moving or b==chain or (mode.selected in [JOINT,POSE] and b==numeric_bone) or (mode.selected==BIND and layer.selected>=0 and is_instance_valid(targets[layer.selected]) and targets[layer.selected].driver==b)
		var color:=Color("ffb64f") if selected else Color("4de4ce")
		overlay.draw_line(a,z,Color("193147"),6,true)
		overlay.draw_line(a,z,color,3,true)
		for p in [a,z]:
			overlay.draw_circle(p,7,Color("193147"),true,-1,true)
			overlay.draw_circle(p,4,color,true,-1,true)
		if mode.selected==JOINT and not b.get_children().any(func(n):return n is Bone2D):
			overlay.draw_arc(z,10,0,TAU,24,Color("ffb64f"),2,true)
	if anchor!=null:
		overlay.draw_dashed_line(xf*anchor,xf*cursor,Color.WHITE,2,6)
	return true

func pick(p,ends):
	var result=null
	var best:=15.0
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
	var parent:Node2D=chain if is_instance_valid(chain) and chain.is_inside_tree() else root.get_node("Skeleton2D")
	var inv:Transform2D=parent.global_transform.affine_inverse()*root.global_transform
	var axis:=inv.basis_xform(finish-start)
	var b:=Bone2D.new()
	b.name="Bone_"+str(bones().size()+1)
	while parent.has_node(NodePath(b.name)):b.name=str(b.name)+"_"
	b.set_meta("title","Кость "+str(bones().size()+1))
	b.set_autocalculate_length_and_angle(false)
	b.set_bone_angle(0)
	b.set_length(axis.length())
	b.rest=Transform2D(axis.angle(),inv*start)
	b.transform=b.rest
	var h=host.get_undo_redo()
	h.create_action("Создать кость",UndoRedo.MERGE_DISABLE,root)
	h.add_do_method(parent,"add_child",b)
	h.add_do_method(b,"set_owner",EditorInterface.get_edited_scene_root())
	h.add_do_reference(b)
	h.add_undo_method(parent,"remove_child",b)
	h.commit_action()
	chain=b
	anchor=finish
	hint.text="Щелчок — следующее звено • Enter — конец цепи"

func solve():
	if not is_instance_valid(root):return
	for node in root.find_children("*","Node2D",true,false):
		if node.has_method("solve") and node.has_meta("artwork") and is_instance_valid(node.driver):node.solve()

func bind_layer(b):
	if host.group_keys.active or layer.selected<0:return
	var node=targets[layer.selected]
	if not is_instance_valid(node) or not root.is_ancestor_of(node) or host.workspace.layers.protected(node,true):return
	if b and (node.skin_owner()!=null or node.find_children("*","Node2D",true,false).any(func(c):return c.has_method("update_skin") and c.field!=null)):
		hint.text="Сначала снимите сетку в панели «Веса»"
		return
	if b==node.driver:return
	solve()
	var history=host.get_undo_redo()
	history.create_action("Привязать рисунок" if b else "Отвязать рисунок",UndoRedo.MERGE_DISABLE,root)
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
		var r:Array=state.bones[b]
		b.transform=r[0]
		b.rest=r[1]
		b.set_length(r[2])
	for node in state.layers:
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

func cancel():
	if is_instance_valid(moving) and is_instance_valid(root):
		if mode.selected==POSE:
			moving.rotation=old_angle
			solve()
		elif not prior.is_empty():restore(prior)
	moving=null
	prior={}
	chain=null
	anchor=null

func input(e):
	if host.group_keys.active:return false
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
	if not e is InputEventMouse or not root.has_node("Skeleton2D"):return false
	cursor=canvas().affine_inverse()*e.position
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
			host.change(moving,"rotation",old_angle,moving.rotation,"Повернуть кость")
		else:
			var h=host.get_undo_redo()
			h.create_action("Передвинуть сустав",UndoRedo.MERGE_DISABLE,root)
			h.add_do_method(self,"restore",snapshot())
			h.add_undo_method(self,"restore",prior)
			h.commit_action()
		moving=null
		prior={}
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



