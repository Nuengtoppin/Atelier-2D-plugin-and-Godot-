@tool
extends RefCounted

var host:EditorPlugin
func get_undo_redo() -> EditorUndoRedoManager:
	return host.get_undo_redo()

func update_overlays():
	host.update_overlays()

const Gesture = preload("gesture.gd")
const Topology=preload("topology.gd")
const Part = Gesture.Part
const INK = Color("#132135")
const MINT = Color("#70e3bf")
const GOLD = Color("#ffb86b")
var bar := HBoxContainer.new()
var toggle := Button.new()
var picker := OptionButton.new()
var tangents := OptionButton.new()
var info := Label.new()
var art: Node2D
var active := -1
var drag
var selection := []
var overlay: Control
var snapshot := []
var bookmarks={}
var bookmark_scene
var observed_history:UndoRedo
var node_menu=PopupMenu.new()
var coordinate_dialog=ConfirmationDialog.new()
var sharpen_button=Button.new()
var coordinate_x=SpinBox.new()
var coordinate_y=SpinBox.new()
var context_data={}
var links=preload("point_links.gd").new()

func setup(plugin):
	host=plugin
	links.setup(self)
	bar.add_theme_constant_override("separation",7)
	toggle.text = "Узлы"
	toggle.toggle_mode = true
	toggle.button_pressed = false
	toggle.toggled.connect(func(_value): cancel_drag(); links.cancel(); update_overlays())
	bar.add_child(toggle)
	picker.fit_to_longest_item = false
	picker.custom_minimum_size.x = 130
	picker.item_selected.connect(func(i):
		cancel_drag()
		links.cancel()
		active = picker.get_item_metadata(i)
		selection.clear()
		update_overlays())
	bar.add_child(picker)
	for text in ["Раздельно","По прямой","Зеркально"]:
		tangents.add_item(text)
	bar.add_child(tangents)
	var remove=Button.new()
	remove.text="− Узел"
	remove.pressed.connect(erase_node)
	bar.add_child(remove)
	sharpen_button.text="Угол"
	sharpen_button.tooltip_text="Сделать выбранный опорный узел острым: убрать обе ручки Безье. Толщину штриха не меняет."
	sharpen_button.pressed.connect(sharpen)
	bar.add_child(sharpen_button)
	info.text = "Круг · узел    Квадрат · ручка"
	info.tooltip_text = "Alt + тяга за узел — выходная ручка. Ctrl + Alt — входная. Esc или ПКМ отменяют жест; ПКМ вне жеста — меню узла или сегмента."
	bar.add_child(info)
	host.pen.panel.add_child(bar)
	bar.hide()
	node_menu.id_pressed.connect(point_command)
	bar.add_child(node_menu)
	coordinate_dialog.title="Координаты узла · основа"
	coordinate_dialog.confirmed.connect(commit_coordinates)
	var fields=VBoxContainer.new()
	coordinate_dialog.add_child(fields)
	for i in [0,1]:
		var row=HBoxContainer.new()
		fields.add_child(row)
		var heading=Label.new()
		heading.text="X" if i==0 else "Y"
		row.add_child(heading)
		var spin=coordinate_x if i==0 else coordinate_y
		spin.min_value=-1000000.0
		spin.max_value=1000000.0
		spin.step=0.1
		spin.custom_minimum_size.x=125
		row.add_child(spin)
	bar.add_child(coordinate_dialog)

func close():
	watch_history(null)
	links.cancel()
	links.nodes=null
	links.host=null
	cancel_drag()
	host.pen.panel.remove_child(bar)
	bar.queue_free()

func _handles(object: Object) -> bool:
	return object is Node2D and "document" in object and object.document is Dictionary and object.document.get("shapes") is Array

func _edit(object: Object):
	links.cancel()
	cancel_drag()
	var scene=EditorInterface.get_edited_scene_root()
	if scene!=bookmark_scene:
		bookmarks.clear()
		bookmark_scene=scene
	elif is_instance_valid(art):
		for item in snapshot:
			if item[0]!=active:continue
			var token=""
			var part=-1
			if not selection.is_empty() and selection[0]>=0 and selection[0]<item[3].size():
				token=item[3][selection[0]]
				part=selection[1]
			bookmarks[art.get_instance_id()]=[item[1],token,part]
			break
	art = object as Node2D
	active = -1
	selection.clear()
	snapshot=[]
	refresh_shapes()
	if is_instance_valid(art) and bookmarks.has(art.get_instance_id()):
		var mark=bookmarks[art.get_instance_id()]
		for i in snapshot.size():
			var item=snapshot[i]
			if item[1]!=mark[0]:continue
			active=item[0]
			picker.select(i)
			var index=item[3].find(mark[1]) if mark[1]!="" else -1
			if index>=0:selection=[index,mark[2]]
			break
	if host.workspace.draw_quick.alive:host.workspace.draw_quick.refresh()
	update_overlays()

func _make_visible(show: bool):
	bar.visible = show
	if not show:
		cancel_drag()
	update_overlays()

func indices() -> Array:
	var items := []
	if not is_instance_valid(art) or not _handles(art):
		return items
	var filter: String = art.preview_layer if "preview_layer" in art else ""
	for i in art.document.shapes.size():
		var s = art.document.shapes[i]
		if not s is Resource or not ("curve" in s and "matrix" in s and "svg_id" in s and "png" in s and "layers" in s and "closed" in s):
			continue
		if not s.png.is_empty() or not s.curve is Curve2D or s.curve.point_count<2:
			continue
		if filter!="" and (s.layers.is_empty() or s.layers[0]!=filter):
			continue
		items.append([i,s.svg_id,s.curve.point_count,s.point_ids.duplicate()])
	return items

func refresh_shapes():
	var old=[]
	for item in snapshot:
		if item[0]==active:old=item;break
	var token=""
	var part=-1
	if not old.is_empty() and not selection.is_empty() and selection[0]>=0 and selection[0]<old[3].size():
		token=old[3][selection[0]]
		part=selection[1]
	snapshot=indices()
	picker.clear()
	var selected_item=[]
	for item in snapshot:
		picker.add_item("%s · %d" % [item[1] if item[1]!="" else "#"+str(item[0]+1),item[2]])
		picker.set_item_metadata(picker.item_count-1,item[0])
		if (not old.is_empty() and item[1]==old[1]) or (old.is_empty() and item[0]==active):
			picker.select(picker.item_count-1)
			selected_item=item
	active=picker.get_item_metadata(picker.selected) if picker.selected>=0 else -1
	picker.disabled=active<0
	selection.clear()
	if not selected_item.is_empty() and token!="":
		var index=selected_item[3].find(token)
		if index>=0:selection=[index,part]
	if active<0:info.text="Нет видимых контуров"
	else:info.text="Двойной щелчок по линии — вставить узел"
	if host.workspace.draw_quick.alive:host.workspace.draw_quick.refresh()

func watch_history(scene):
	var next:UndoRedo
	if is_instance_valid(scene):
		var manager=get_undo_redo()
		var id=manager.get_object_history_id(scene)
		if id>=0:next=manager.get_history_undo_redo(id)
	if next==observed_history:return
	if is_instance_valid(observed_history) and observed_history.version_changed.is_connected(on_history):observed_history.version_changed.disconnect(on_history)
	observed_history=next
	if is_instance_valid(next):next.version_changed.connect(on_history)

func on_history():
	# UndoRedo may be called through the scene history instead of the editor
	# manager (e.g. by another tool). Do not defer until the next canvas hit.
	if not is_instance_valid(host) or not is_instance_valid(art):return
	sync_document()
	host.pen._history()
	host.pen.style_sync()
	host.workspace.draw_quick.refresh()

func sync_document():
	# History changes can add/remove/reorder contours without a canvas input.
	# Rebuild immediately and resolve the selected contour and anchor by ID.
	if indices()!=snapshot:
		cancel_drag()
		links.cancel()
		refresh_shapes()

func usable() -> bool:
	if host.group_keys.active:return false
	if not bar.visible or not toggle.button_pressed or not is_instance_valid(art) or not art.is_visible_in_tree() or host.workspace.layers.protected(art):
		return false
	sync_document()
	return active>=0

func matrix() -> Transform2D:
	return (art.get_viewport_transform()*art.get_global_transform())*art.document.shapes[active].matrix

func sharpen():
	if not usable() or selection.is_empty() or selection[1]!=Part.ANCHOR:
		info.text="Сначала выберите опорный узел."
		return
	var current=art.document.shapes[active]
	var c=preload("contour.gd")
	var s=c.copy_shape(current)
	var i=selection[0]
	s.curve.set_point_in(c.incoming_index(s,i),Vector2.ZERO)
	s.curve.set_point_out(i,Vector2.ZERO)
	var error=Topology.new().commit(host,art,s,"Острый узел")
	info.text=error if error!="" else "Обе ручки убраны, положение узла и его ID сохранены."
	update_overlays()

func erase_node():
	if not usable() or selection.is_empty() or selection[1]!=Part.ANCHOR:
		info.text="Сначала выберите узел в режиме «Узлы»."
		return
	var error=Topology.new().erase(host,art,art.document.shapes[active],selection[0])
	if error!="":info.text=error
	else:selection.clear()
	host.workspace.draw_quick.refresh()
	update_overlays()

func insert_node(s,xf,p,check_only=false):
	var best=11.0
	var t=0.0
	var segment=-1
	var c=s.curve
	for j in Topology.Heat.count(s):
		var k=(j+1)%c.point_count
		var a=xf*c.get_point_position(j)
		var b=xf*(c.get_point_position(j)+c.get_point_out(j))
		var d=xf*c.get_point_position(k)
		var z=xf*(c.get_point_position(k)+c.get_point_in(k))
		var prev=a
		for i in range(1,65):
			var q=a.bezier_interpolate(b,z,d,i/64.0)
			var hit=Geometry2D.get_closest_point_to_segment(p,prev,q)
			if hit.distance_to(p)<best:
				best=hit.distance_to(p)
				segment=j
				t=(i-1+prev.distance_to(hit)/maxf(0.000001,prev.distance_to(q)))/64.0
			prev=q
	if segment<0:return false
	if check_only:
		context_data.segment=segment
		return true
	var error=Topology.new().split(host,art,s,segment,t)
	if error!="":info.text=error
	else:
		refresh_shapes()
		selection=[segment+1,Part.ANCHOR]
	host.workspace.draw_quick.refresh()
	update_overlays()
	return true

func _forward_canvas_draw_over_viewport(control: Control):
	overlay = control
	if not usable():
		return
	var shape = art.document.shapes[active]
	var transform := matrix()
	var items := Gesture.handles(shape,transform)
	# Display the actual editable rest curve over the final pose.
	var path=transform*shape.curve.tessellate(6,2.0)
	if shape.closed and path[0]!=path[-1]:path.append(path[0])
	control.draw_polyline(path,Color("132135aa"),3,true)
	control.draw_polyline(path,Color("70e3bf"),1.4,true)
	for h in items:
		if h[1]!=Part.ANCHOR:
			control.draw_line(h[3],h[2],INK,3,true)
			control.draw_line(h[3],h[2],GOLD,1.3,true)
	for h in items:
		var p: Vector2 = h[2]
		if h[1]==Part.ANCHOR:
			control.draw_circle(p,6.5,INK,true,-1,true)
			control.draw_circle(p,4.5,MINT,true,-1,true)
		else:
			control.draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),INK)
			control.draw_rect(Rect2(p-Vector2(3.5,3.5),Vector2(7,7)),GOLD)
		if selection==[h[0],h[1]]:
			control.draw_circle(p,10,Color.WHITE,false,1.8,true)
	links.draw(control,shape,transform)

func point_menu(shape,transform,p):
	if not host.workspace.layers.guard("nodes"):return true
	var closest=[]
	var best=12.0
	for h in Gesture.handles(shape,transform):
		if h[1]==Part.ANCHOR and p.distance_to(h[2])<best:
			best=p.distance_to(h[2])
			closest=h
	context_data={"art":art,"shape":shape,"position":p}
	node_menu.clear()
	if not closest.is_empty():
		selection=[closest[0],Part.ANCHOR]
		context_data.index=closest[0]
		node_menu.add_item("Координаты X/Y…",1)
		node_menu.add_item("Удалить узел",2)
		node_menu.add_separator()
		node_menu.add_item("Гладкий узел (касательные)",4)
		node_menu.add_item("Острый узел (убрать ручки)",5)
		if not shape.closed and shape.stroke.a>0 and shape.width>0:
			node_menu.add_separator()
			node_menu.add_item("Толщина в узле: 0% (остриё)",9)
			node_menu.add_item("Толщина в узле: 50%",10)
			node_menu.add_item("Толщина в узле: 100%",11)
			node_menu.add_item("Толщина в узле: 150%",12)
		node_menu.set_item_tooltip(1,"Точные координаты в локальном пространстве контура")
		if art.has_method("seam_signature") and shape.point_ids.size()==shape.curve.point_count:
			context_data.anchor_id=shape.point_ids[closest[0]]
			node_menu.add_separator()
			if art.effects.has("slide"):
				var r=art.effects.slide
				if r.source==shape.svg_id and r.index==closest[0]:
					node_menu.add_item("Связь · свойства…",33)
					node_menu.add_item("Снять связь",34)
			else:
				node_menu.add_item("Связать с узлом…",30)
				node_menu.add_item("Скользить по контуру…",31)
				node_menu.add_item("Свободная зона…",32)
				node_menu.add_item("Прикрепить к треугольнику сетки…",35)
		host.workspace.draw_quick.refresh()
		update_overlays()
	elif insert_node(shape,transform,p,true):
		node_menu.add_item("Смягчить деформацию участка",6)
		node_menu.add_item("Усилить смягчение участка",7)
		node_menu.add_item("Без смягчения деформации",8)
		node_menu.add_separator()
		node_menu.add_item("Вставить узел в сегмент",3)
	else:return false
	node_menu.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))
	return true

func context_valid():
	return not context_data.is_empty() and host.workspace.layers.guard("nodes") and usable() and is_instance_valid(art) and context_data.art==art and art.document.shapes[active]==context_data.shape

func point_command(id):
	if not context_valid():return
	if id==1:
		var pos=context_data.shape.curve.get_point_position(context_data.index)
		coordinate_x.value=pos.x
		coordinate_y.value=pos.y
		coordinate_dialog.popup_centered()
	elif id==2:
		erase_node()
	elif id==3:
		insert_node(context_data.shape,matrix(),context_data.position)

	elif id==4:
		smooth_node()
	elif id==5:
		sharpen()
	elif id in [6,7,8]:
		segment_correction(id)
	elif id in [9,10,11,12]:
		point_width((id-9)*50.0)
	elif id in [30,31,32,33,34,35]:
		if context_data.shape.point_ids.find(context_data.get("anchor_id",""))!=context_data.index or not links.current(art,context_data.shape) or not host.workspace.layers.pose_lock_reason().is_empty():return
		if id in [30,31,32,35]:
			links.start(art,context_data.shape,context_data.index,{30:3,31:1,32:4,35:5}[id])
		elif id==33:
			var shape_id=context_data.shape.svg_id
			var index=context_data.index
			host.workspace.run("fx")
			host.influences.sync()
			for i in host.influences.shapes.item_count:
				if host.influences.shapes.get_item_metadata(i)[1].svg_id==shape_id:
					host.influences.shapes.select(i)
					host.influences.select_shape()
					host.influences.index=index
					host.influences.inspect()
					break
		elif id==34:
			var r=art.effects.get("slide",{})
			if r.get("source")!=context_data.shape.svg_id or r.get("anchor_id")!=context_data.anchor_id:return
			var data=art.effects.duplicate(true)
			data.erase("slide")
			var h=host.get_undo_redo()
			h.create_action("Снять связь",UndoRedo.MERGE_DISABLE,art)
			h.add_do_property(art,"slide_guide",null)
			h.add_do_property(art,"effects",data)
			h.add_undo_property(art,"slide_guide",art.slide_guide)
			h.add_undo_property(art,"effects",art.effects)
			h.commit_action()
			host.effect_context.schedule()

func smooth_node():
	var s=Topology.Contour.copy_shape(context_data.shape)
	var n=Topology.Contour.count(s)
	var i=int(context_data.index)
	if not s.closed and i in [0,n-1]:
		info.text="Для конца линии потяни одну ручку."
		return
	var c=s.curve
	var here=c.get_point_position(i)
	var prev=c.get_point_position(posmod(i-1,n))
	var next=c.get_point_position((i+1)%n)
	var tangent=(next-prev).normalized()
	if tangent.is_zero_approx():return
	c.set_point_in(Topology.Contour.incoming_index(s,i),-tangent*prev.distance_to(here)/3)
	c.set_point_out(i,tangent*here.distance_to(next)/3)
	var err=Topology.new().commit(host,art,s,"Гладкий узел")
	info.text=err if err!="" else "Общие касательные. Ручки можно двигать отдельно."
	update_overlays()

func point_width(value):
	var s=Topology.Contour.copy_shape(context_data.shape)
	if s.closed:return
	s.ensure_ids()
	s.width_profile=s.width_profile.duplicate(true)
	var token=s.point_ids[context_data.index]
	if value==100.0:s.width_profile.erase(token)
	else:s.width_profile[token]=value
	var err=Topology.new().commit(host,art,s,"Толщина линии в узле")
	info.text=err if err!="" else "Материальная толщина узла: %d%%" % value
	update_overlays()

func segment_correction(id):
	if not context_data.has("segment"):return
	var s=Topology.Contour.copy_shape(context_data.shape)
	s.ensure_ids()
	s.curve_smoothing=s.curve_smoothing.duplicate(true)
	var token=s.point_ids[context_data.segment]
	if id==8:s.curve_smoothing.erase(token)
	else:s.curve_smoothing[token]={"end":s.point_ids[(context_data.segment+1)%s.point_ids.size()],"gain":0.5 if id==6 else 1.0}
	var err=Topology.new().commit(host,art,s,"Смягчение деформации участка")
	info.text=err if err!="" else "Точки, ключи и замыкание сохранены. Работает при деформации."
	update_overlays()

func commit_coordinates():
	if not context_valid():return
	var next=Topology.Contour.copy_shape(context_data.shape)
	Topology.Contour.change(next,context_data.index,"anchor",Vector2(coordinate_x.value,coordinate_y.value),false)
	var error=Topology.new().commit(host,art,next,"Координаты узла")
	if not error.is_empty():info.text=error
	else:info.text="Координаты узла записаны"
	context_data.clear()
	update_overlays()
func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if links.input(event):return true
	if not usable():
		return false
	if drag:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			cancel_drag()
			return true
		if event is InputEventMouseButton:
			if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
				cancel_drag()
			elif event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
				preview(event.position)
				commit_drag()
			return true
		if event is InputEventMouseMotion:
			preview(event.position)
			return true
		return false
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		return point_menu(art.document.shapes[active],matrix(),event.position)
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:
		return false
	var transform := matrix()
	if absf(transform.determinant())<0.000001:
		info.text = "Нулевой масштаб"
		return false
	var shape = art.document.shapes[active]
	var hit := []
	if event.double_click:return insert_node(shape,transform,event.position)
	var best := 10.0
	for h in Gesture.handles(shape,transform):
		var d: float = event.position.distance_to(h[2])
		if d<best:
			hit = h
			best = d
	if hit.is_empty():
		return insert_node(shape,transform,event.position,true)
	if hit[1]==Part.ANCHOR and event.alt_pressed:
		hit[1] = Part.IN if event.ctrl_pressed else Part.OUT
		if hit[1]==Part.IN and hit[0]==0 and Gesture.joined(shape):
			hit[0] = shape.curve.point_count-1
		if (hit[1]==Part.IN and hit[0]==0) or (hit[1]==Part.OUT and hit[0]==shape.curve.point_count-1):
			info.text = "На этом конце нет сегмента"
			return true
	selection = [hit[0],hit[1]]
	drag = Gesture.new()
	drag.begin(art.document,active,transform,hit,event.position,tangents.selected)
	host.workspace.draw_quick.refresh()
	update_overlays()
	return true

func preview(pos: Vector2):
	if drag.part==Part.ANCHOR:
		var s=art.document.shapes[active]
		var point=host.snap.point(pos+drag.offset,art,s.svg_id)
		drag.move(point-drag.offset)
	else:drag.move(pos)
	art.document = drag.preview
	var p: Vector2 = drag.inverse*(pos+drag.offset)
	info.text = "№%d    X %.2f   Y %.2f" % [drag.point+1,p.x,p.y]
	update_overlays()

func cancel_drag():
	host.snap.clear()
	if drag:
		if is_instance_valid(art) and is_same(art.document,drag.preview):
			art.document = drag.original
		drag = null
		info.text = "Правка отменена"
		update_overlays()

func commit_drag():
	host.snap.clear()
	if not drag:
		return
	var action = drag
	drag = null
	art.document = action.original
	if action.changed:
		var error=Topology.new().commit(host,art,action.preview.shapes[active],"Правка узла" if action.part==Part.ANCHOR else "Правка ручки")
		if error!="":info.text=error
	update_overlays()

func _apply_changes():
	commit_drag()

