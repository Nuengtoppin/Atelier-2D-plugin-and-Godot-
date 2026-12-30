@tool
extends RefCounted
const L10n = preload("localization.gd")
const Giz=preload("gizmos.gd")

var host:EditorPlugin
func get_undo_redo() -> EditorUndoRedoManager:
	return host.get_undo_redo()

func update_overlays():
	host.update_overlays()

const Gesture = preload("gesture.gd")
const Topology=preload("topology.gd")
const Ops=preload("path_ops.gd")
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
var picked=[]
var edges=[]
var hot=[]
var hover_edge=-1
var hover_path:Dictionary={}
var focus_link=[]
var hover_link=[]
var mark_filter=1
var comparison=false
var pose=preload("pose_curve.gd").new()

func in_pose():
	return host.edit_screen.active and host.edit_screen.mode=="nodes" and pose.mode!=0 and art is Giz.Art


func reset_detail():
	picked.clear()
	edges.clear()
	clear_hover()
	focus_link=[]
	hover_link=[]

func clear_hover():
	pose.hover=[]
	hot=[]
	hover_edge=-1
	hover_path={}

func points_selected():
	var pts=picked.duplicate()
	if selection:
		var i=selection[0]
		if active>=0 and is_instance_valid(art) and active<art.document.shapes.size():
			var s=art.document.shapes[active]
			if Gesture.joined(s) and i==s.curve.point_count-1:i=0
		if i not in pts:pts.append(i)
	return pts

func select_detail(point,i,event):
	var group=points_selected() if point else edges.duplicate()
	if not event.shift_pressed and not event.ctrl_pressed:group.clear()
	if not point and event.shift_pressed and event.alt_pressed and group:
		var start=group.back()
		group.clear()
		for j in range(mini(start,i),maxi(start,i)+1):group.append(j)
		if i<start:group.reverse()
	elif event.ctrl_pressed or i in group:group.erase(i)
	else:group.append(i)
	reset_detail()
	selection=[]
	if point and group:
		selection=[group.pop_back(),Part.ANCHOR]
		picked=group
	elif not point:edges=group
	info.text=(L10n.t("Узлы") if point else L10n.t("Сегменты"))+" · "+str(points_selected().size() if point else edges.size())
	host.redraw_atelier()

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
var pending_join={}
var area_gesture=RefCounted.new()
var area={}
var confirm_edit=ConfirmationDialog.new()
var correction_dialog=ConfirmationDialog.new()
var correction_percent=SpinBox.new()
var confirmation={}
var links=preload("point_links.gd").new()

func setup(plugin):
	host=plugin
	links.setup(self)
	bar.add_theme_constant_override("separation",7)
	toggle.text = L10n.t("Узлы")
	toggle.toggle_mode = true
	toggle.button_pressed = false
	toggle.toggled.connect(func(_value): cancel_drag(); links.cancel(); update_overlays())
	bar.add_child(toggle)
	picker.fit_to_longest_item = false
	picker.custom_minimum_size.x = 130
	picker.item_selected.connect(func(i):
		cancel_drag()
		links.cancel()
		reset_detail()
		active = picker.get_item_metadata(i)
		selection.clear()
		update_overlays())
	bar.add_child(picker)
	for text in [L10n.pair("Угол","Cusp"),L10n.pair("Гладкий","Smooth"),L10n.pair("Симметричный","Symmetric"),L10n.pair("Автосглаживание","Auto-smooth")]:
		tangents.add_item(text)
	tangents.allow_reselect=true
	tangents.item_selected.connect(set_node_mode)
	bar.add_child(tangents)
	var remove=Button.new()
	remove.text=L10n.t("− Узел")
	remove.pressed.connect(erase_node)
	bar.add_child(remove)
	sharpen_button.text=L10n.pair("Угол", "Corner")
	sharpen_button.tooltip_text=L10n.t("Сделать выбранный опорный узел острым: убрать обе ручки Безье. Толщину штриха не меняет.")
	sharpen_button.pressed.connect(sharpen)
	bar.add_child(sharpen_button)
	info.text = L10n.t("Квадрат · узел    Круг · ручка")
	info.tooltip_text = L10n.t("Alt + тяга за узел — выходная ручка. Ctrl + Alt — входная. Esc или ПКМ отменяют жест; ПКМ вне жеста — меню узла или сегмента.")
	bar.add_child(info)
	host.pen.panel.add_child(bar)
	bar.hide()
	node_menu.id_pressed.connect(point_command)
	bar.add_child(node_menu)
	coordinate_dialog.title=L10n.t("Координаты узла · основа")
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
	bar.add_child(confirm_edit)
	confirm_edit.confirmed.connect(perform_confirmed)
	confirm_edit.canceled.connect(func():confirmation={})
	bar.add_child(correction_dialog)
	correction_dialog.title=L10n.pair("Смягчение при деформации","Deformation smoothing")
	correction_percent.suffix="%"
	correction_percent.step=0.1
	correction_percent.min_value=0
	correction_percent.max_value=100
	correction_percent.custom_minimum_size.x=150
	correction_dialog.add_child(correction_percent)
	correction_dialog.confirmed.connect(func():
		if context_valid():segment_correction(13))

func close():
	confirmation={}
	context_data={}
	pending_join={}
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
	if object!=art:reset_detail()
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
		if ("ink_visible" in s and not s.ink_visible) or not s.png.is_empty() or not s.curve is Curve2D or s.curve.point_count<2:
			continue
		if filter!="" and (s.layers.is_empty() or s.layers[0]!=filter):
			continue
		items.append([i,s.svg_id,s.curve.point_count,s.point_ids.duplicate(),s.contour_name if "contour_name" in s else ""])
	return items

func refresh_shapes():
	reset_detail()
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
		picker.add_item("%s · %d" % [item[4] if item[4]!="" else item[1] if item[1]!="" else "#"+str(item[0]+1),item[2]])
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
	if active<0:info.text=L10n.t("Нет видимых контуров")
	else:info.text=L10n.pair("Тяните сегмент · двойной щелчок — узел · с пустого места рамка, Ctrl — лассо","Drag to bend · Double-click to insert · Drag blank area for box, Ctrl for lasso")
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
	if drag==pose:cancel_drag()
	focus_link=[]
	hover_link=[]
	host.context_inspector.schedule()
	# UndoRedo may be called through the scene history instead of the editor
	# manager (e.g. by another tool). Do not defer until the next canvas hit.
	if not is_instance_valid(host) or not is_instance_valid(art):return
	sync_document()
	host.pen._history()
	host.pen.style_sync()
	host.workspace.draw_quick.refresh()

func _stale_drag() -> bool:
	return drag is Gesture and (not is_instance_valid(art) or not drag.owns(art.document))

func sync_document():
	# History changes can add/remove/reorder contours without a canvas input.
	# Rebuild immediately and resolve the selected contour and anchor by ID.
	if indices() != snapshot:
		cancel_drag()
		links.cancel()
		refresh_shapes()
	elif _stale_drag():
		cancel_drag()
	# Handle-only edits and cancellation leave the ID snapshot unchanged.
	# Keep the tool preference for untagged paths and a live drag's preview.
	if not drag and selection and not picked and active >= 0 and is_instance_valid(art) and not in_pose():
		var shape = art.document.shapes[active]
		var mode = Topology.Contour.node_mode(shape, selection[0] % Topology.Contour.count(shape))
		if mode >= 0:
			if mode != tangents.selected: tangents.select(mode)
			var screen = host.edit_screen
			if screen.active and mode != screen.tangent.selected: screen.tangent.select(mode)

func usable() -> bool:
	if host.group_keys.active:return false
	if not bar.visible or not toggle.button_pressed or not is_instance_valid(art) or not art.is_visible_in_tree() or host.workspace.layers.protected(art):
		return false
	sync_document()
	if host.edit_screen.active and host.picking.path_intent():
		var paths=host.picking.selected_paths()
		var primary=host.picking.path_primary()
		if paths.size()!=host.picking.path_targets.size() or primary.is_empty() or primary.art!=art or primary.index!=active:
			return false
	return active>=0

func matrix() -> Transform2D:
	return host.canvas_for(art)*art.document.shapes[active].matrix

func set_node_mode(mode):
	tangents.select(mode)
	if drag or in_pose() or not usable() or points_selected().is_empty():return
	var s=Topology.Contour.copy_shape(art.document.shapes[active])
	s.ensure_ids()
	for i in points_selected():Topology.Contour.set_mode(s,i,mode)
	var error=Topology.new().commit(host,art,s,tangents.get_item_text(mode))
	if error!="":info.text=error
	update_overlays()

func sharpen():
	if not usable() or selection.is_empty() or selection[1]!=Part.ANCHOR:
		info.text=L10n.t("Сначала выберите опорный узел.")
		return
	var current=art.document.shapes[active]
	var c=preload("contour.gd")
	var s=c.copy_shape(current)
	var i=selection[0]
	s.ensure_ids()
	c.set_mode(s,i,0)
	s.curve.set_point_in(c.incoming_index(s,i),Vector2.ZERO)
	s.curve.set_point_out(i,Vector2.ZERO)
	var error=Topology.new().commit(host,art,s,L10n.t("Острый узел"))
	info.text=error if error!="" else L10n.t("Обе ручки убраны, положение узла и его ID сохранены.")
	update_overlays()

func erase_node(allow_change=false):
	if not usable() or selection.is_empty() or selection[1]!=Part.ANCHOR:
		info.text=L10n.t("Сначала выберите узел в режиме «Узлы».")
		return
	var current=art.document.shapes[active]
	var i=selection[0]
	if i>=0 and i<current.point_ids.size() and art.references_anchor(current,current.point_ids[i]):
		done(L10n.pair("Узел закреплён в стыке. Сначала перенесите связь.","This node anchors a seam. Move the link first."))
		return
	if not allow_change and i>0 and i<current.curve.point_count-1 and Topology.MaterialEdit.reconstruct(current,i).is_empty():
		context_data={"art":art,"shape":current,"index":i}
		confirm(L10n.pair("Удалить узел?","Remove node?"),L10n.pair("Форма двух соседних участков изменится. Ctrl+Z вернёт исходную кривую.","Both adjacent segments will change shape. Ctrl+Z restores the original curve."),"remove")
		return
	var error=Topology.new().erase(host,art,current,i,allow_change)
	if error!="":info.text=error
	else:selection.clear()
	host.workspace.draw_quick.refresh()
	update_overlays()

func insert_node(s,xf,p,check_only=false):
	var best=11.0
	var t=0.0
	var segment=-1
	for j in Topology.Heat.count(s):
		var controls=Giz.segment_controls(s,xf,j)
		if not Giz.hull_intersects(controls,Rect2(p-Vector2.ONE*best,Vector2.ONE*best*2)):continue
		var parameter=Giz.nearest_parameter(controls,p)
		var hit=controls[0].bezier_interpolate(controls[1],controls[2],controls[3],parameter)
		if hit.distance_to(p)<best:
			best=hit.distance_to(p)
			segment=j
			t=parameter
	if segment<0:return false
	if check_only:
		context_data.segment=segment
		context_data.t=t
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
	# Width/alpha handles have a separate, deliberately uncluttered overlay.
	if host.line_style.canvas_mode and not drag:return
	if drag==area_gesture and area.trace.size()>1:
		var region=node_region()
		region.append(region[0])
		var view=control.gesture_view() if control.has_method("gesture_view") else Transform2D.IDENTITY
		Giz.path(control,view*region,Color(MINT,0.9),1.4)
	if pending_join:
		for choice in indices():
			var item=art.document.shapes[choice[0]]
			if item.closed or not item.ink_visible:continue
			for i in [0,item.curve.point_count-1]:
				Giz.ring(control,host.canvas_for(art)*item.matrix*item.curve.get_point_position(i),Giz.OK)
	if in_pose():
		pose.draw(self,control,shape)
		return
	var items := Gesture.handles(shape,transform)
	if not drag and host.edit_screen.active and not hover_path.is_empty():
		var ref=host.picking.resolve_path(hover_path)
		if not ref.is_empty() and (ref.art!=art or ref.index!=active):
			for run in host.picking.visible_geometry(ref.art):
				if run[3]==ref.index:host.picking.outline(control,run,Giz.HOT)
	if comparison and host.edit_screen.active:
		for item in host.picking.visible_geometry(art):
			if item[3]!=active:continue
			if item.size()>4:host.picking.draw_ink_outline(control,item[4],Giz.OK)
			elif item[0].size()>1:
				var rendered=item[0].duplicate()
				if item[1] and rendered[0]!=rendered[-1]:rendered.append(rendered[0])
				control.draw_polyline(rendered,Giz.OK,1.8*Giz.scale_ui(),true)
	var focus=hover_link if hover_link else focus_link
	if not drag and (mark_filter or focus):
		Giz.paint_links(control,host,Giz.assignments(art,shape),focus,mark_filter)
	Giz.draw_curve(control,shape,transform,items,selection,picked,hot,drag!=null,edges,hover_edge)
	if not links.pending.is_empty() or (mark_filter and (mark_filter!=2 or focus)):
		links.draw(control,shape,transform)
	if host.edit_screen.active:
		var legend=[[Giz.IDLE,L10n.t("Основа"),true]]
		if comparison:legend.append([Giz.OK,L10n.t("Итог"),false])
		if selection:legend.append([Giz.ACTIVE,L10n.t("Узел ")+str(selection[0]%Topology.Contour.count(shape)+1),true])
		if edges:legend.append([Giz.ACTIVE,L10n.t("Сегмент ")+str(edges.back()+1),true])
		if picked or edges.size()>1:legend.append([Giz.SELECTED,L10n.t("Выбрано %d")%(picked.size()+1 if picked else edges.size()),true])
		if focus:legend.append([Giz.LINK,focus[0],false])
		Giz.legend(control,legend)

func _anchor_at(shape, transform: Transform2D, p: Vector2) -> Array:
	var closest=[]
	var best=10.0*Giz.scale_ui()
	for h in Gesture.handles(shape,transform):
		if h[1]==Part.ANCHOR and p.distance_to(h[2])<best:
			best=p.distance_to(h[2])
			closest=h
	return closest

func point_menu(shape,transform,p):
	if not host.workspace.layers.guard("nodes"):return true
	var closest := _anchor_at(shape, transform, p)
	context_data={"art":art,"shape":shape,"position":p}
	node_menu.clear()
	if not closest.is_empty():
		reset_detail()
		selection=[closest[0],Part.ANCHOR]
		context_data.index=closest[0]
		node_menu.add_item(L10n.t("Координаты X/Y…"),1)
		node_menu.add_item(L10n.pair("Линия и форма…","Line and shape…"),14)
		node_menu.add_item(L10n.t("Удалить узел"),2)
		node_menu.add_separator()
		node_menu.add_item(L10n.t("Гладкий узел (касательные)"),4)
		node_menu.add_item(L10n.t("Острый узел (убрать ручки)"),5)
		if not shape.closed and shape.stroke.a>0 and shape.width>0:
			node_menu.add_separator()
			node_menu.add_item(L10n.t("Толщина в узле: 0% (остриё)"),9)
			node_menu.add_item(L10n.t("Толщина в узле: 50%"),10)
			node_menu.add_item(L10n.t("Толщина в узле: 100%"),11)
			node_menu.add_item(L10n.t("Толщина в узле: 150%"),12)
		node_menu.set_item_tooltip(0,L10n.t("Точные координаты в локальном пространстве контура"))
		node_menu.add_separator()
		if not shape.closed and closest[0] in [0,shape.curve.point_count-1]:
			node_menu.add_item(L10n.pair("Продолжить пером","Continue with Pen"),15)
			node_menu.add_item(L10n.pair("Соединить с концом…","Join to endpoint…"),16)
			node_menu.add_item(L10n.pair("Пришить к линии…","Stitch to curve…"),37)
		else:
			node_menu.add_item(L10n.pair("Разрезать в узле","Cut at node"),17)
		node_menu.add_item(L10n.pair("Развернуть путь","Reverse path"),18)
		if art.has_method("seam_signature") and shape.point_ids.size()==shape.curve.point_count:
			context_data.anchor_id=shape.point_ids[closest[0]]
			node_menu.add_separator()
			if art.effects.has("slide"):
				var r=art.effects.slide
				if r.source==shape.svg_id and r.index==closest[0]:
					if r.mode in [1,2]:node_menu.add_item(L10n.pair("Ход по контуру…","Travel along path…"),36)
					node_menu.add_item(L10n.t("Связь · свойства…"),33)
					node_menu.add_item(L10n.t("Снять связь"),34)
					var reason=host.influences.travel_lock_reason(art)
					if reason!="":
						var unbind=node_menu.get_item_index(34)
						node_menu.set_item_disabled(unbind,true)
						node_menu.set_item_tooltip(unbind,reason)
			else:
				node_menu.add_item(L10n.t("Связать с узлом…"),30)
				node_menu.add_item(L10n.t("Скользить по контуру…"),31)
				node_menu.add_item(L10n.t("Свободная зона…"),32)
				node_menu.add_item(L10n.t("Прикрепить к треугольнику сетки…"),35)
		host.workspace.draw_quick.refresh()
		update_overlays()
	elif insert_node(shape,transform,p,true):
		if context_data.segment not in edges:
			reset_detail()
			selection.clear()
			edges=[context_data.segment]
		context_data.edges=edges.duplicate()
		node_menu.add_item(L10n.pair("Линия и форма…","Line and shape…"),14)
		node_menu.add_item(L10n.pair("Выпрямить","Straighten"),19)
		node_menu.add_item(L10n.pair("Добавить ручки Безье","Add Bézier handles"),20)
		node_menu.add_separator()
		node_menu.add_item(L10n.pair("Смягчение 0–100%…","Smoothing 0–100%…"),13)
		node_menu.add_item(L10n.t("Смягчить деформацию участка"),6)
		node_menu.add_item(L10n.t("Усилить смягчение участка"),7)
		node_menu.add_item(L10n.t("Без смягчения деформации"),8)
		node_menu.add_separator()
		node_menu.add_item(L10n.t("Вставить узел в сегмент"),3)
		node_menu.add_item(L10n.pair("Разрезать здесь","Cut here"),17)
		if host.edit_screen.active and not shape.closed and edges.size()==1:
			node_menu.add_item(L10n.pair("Стереть под курсором · 24 px…","Erase here · 24 px…"),22)
			var why=Ops.gap_reason(host,art,shape)
			if why!="":
				node_menu.set_item_disabled(node_menu.get_item_index(22),true)
				node_menu.set_item_tooltip(node_menu.get_item_index(22),why)
		node_menu.add_item(L10n.pair("Вырезать сегменты…","Erase segments…")+" × "+str(edges.size()),21)
		node_menu.add_item(L10n.pair("Развернуть путь","Reverse path"),18)
		update_overlays()
	else:return false
	node_menu.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))
	return true

func context_valid():
	return not context_data.is_empty() and host.workspace.layers.guard("nodes") and usable() and is_instance_valid(art) and context_data.art==art and art.document.shapes[active]==context_data.shape

func perform_confirmed():
	var action=confirmation
	confirmation={}
	if not action or not is_same(context_data,action.data) or not context_valid():return
	var data=action.data
	match action.operation:
		"remove":
			if selection and selection[0]==data.index:erase_node(true)
		"cut":cut_current()
		"erase":done(Ops.remove_edges(host,art,data.shape,data.edges))
		"gap":
			if host.edit_screen.active and data.gap_view==matrix():
				done(Ops.erase_gap(host,art,data.shape,data.segment,data.t,data.gap_view,12.0))

func confirm(title,message,operation):
	confirmation={"operation":operation,"data":context_data}
	confirm_edit.title=title
	confirm_edit.dialog_text=message
	confirm_edit.popup_centered()

func done(error):
	if error!="":
		info.text=error
		host.workspace.layers.status.text=error
	else:
		sync_document()
		reset_detail()
		host.pen.style_sync()
	host.workspace.draw_quick.refresh()
	if host.edit_screen.active:host.edit_screen.refresh()
	host.redraw_atelier()

func cut_current():
	var data=context_data
	done(Ops.cut(host,art,data.shape,data.get("index",data.get("segment",-1)),data.get("t",-1.0)))

func request_cut():
	var data=context_data
	var problem=Ops.blocker(art,data.shape)
	if problem!="":done(problem);return
	if data.shape.closed and data.shape.fill.a>0:
		confirm(L10n.pair("Открыть контур?","Open path?"),L10n.pair("Заливка станет невидимой до повторного замыкания.","The fill will be hidden until the path is closed again."),"cut")
	else:cut_current()

func connection_pending() -> bool:
	return not pending_join.is_empty() or not links.pending.is_empty()

func _cancel_join():
	if pending_join.is_empty():
		return
	pending_join = {}
	info.text = L10n.pair("Соединение отменено", "Join cancelled")
	update_overlays()

func join_input(e):
	if pending_join.is_empty():return false
	if not context_valid() or e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		_cancel_join()
		return true
	if not e is InputEventMouseButton:return false
	if not e.pressed:return true
	if e.button_index==MOUSE_BUTTON_RIGHT:
		_cancel_join()
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT:return false
	var data=pending_join
	var best=12.0*Giz.scale_ui()
	var hit=[]
	for item in indices():
		var s=art.document.shapes[item[0]]
		if s.closed or not s.ink_visible:continue
		for i in [0,s.curve.point_count-1]:
			if s==data.shape and i==data.index:continue
			var d=e.position.distance_to(host.canvas_for(art)*s.matrix*s.curve.get_point_position(i))
			if d<best:
				best=d
				hit=[s,i]
	if not hit:
		info.text=L10n.pair("Выберите конец в этом слое · Esc отменяет","Choose an end in this layer · Esc cancels")
		return true
	pending_join={}
	done(Ops.join(host,art,data.shape,data.index,hit[0],hit[1]))
	return true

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
	elif id==13:
		var s=context_data.shape
		correction_percent.value=100.0*s.curve_smoothing.get(s.point_ids[context_data.segment],{}).get("gain",0.0)
		correction_dialog.popup_centered()
	elif id==14:host.line_style.open(context_data.get("index",-1))
	elif id==15:
		var data=context_data
		host.workspace.run("pen")
		host.pen.resume(data.shape,data.index==0)
		if host.edit_screen.active:host.edit_screen.refresh()
	elif id==16:
		pending_join=context_data
		info.text=L10n.pair("Щёлкните второй конец в этом слое · Esc отменяет","Click the other end in this layer · Esc cancels")
		if host.edit_screen.active:host.edit_screen.refresh()
		host.redraw_atelier()
	elif id==37:
		# Keep the selected endpoint ID across the mode transition. A click
		# on an arbitrary stem segment commits one persistent branch link.
		var data=context_data
		var shape=data.shape
		var anchor=shape.point_ids[data.index]
		var owner=art
		host.edit_screen.choose("joins")
		if host.joins.art==owner and host.joins.begin_branch_from(shape,anchor):host.edit_screen.canvas.grab_focus()
	elif id==17:request_cut()
	elif id==18:done(Ops.reverse(host,art,context_data.shape))
	elif id in [19,20]:done(Ops.bend(host,art,context_data.shape,context_data.edges,id==19))
	elif id==22 and host.edit_screen.active and context_data.has("segment"):
		var problem=Ops.gap_reason(host,art,context_data.shape)
		if problem!="":done(problem);return
		context_data.gap_view=matrix()
		confirm(L10n.pair("Стереть часть штриха?","Erase part of stroke?"),L10n.pair("Вырезать участок в радиусе 12 экранных пикселей и оставить два отдельных пути?","Remove a 12 screen-pixel radius here and leave two separate paths?"),"gap")
	elif id==21:
		var data=context_data
		var problem=Ops.blocker(art,data.shape)
		if problem!="":done(problem);return
		var message=L10n.pair("Выбранные сегменты будут удалены. Новые концы можно настроить в «Линия и форма».","Selected segments will be removed. Edit new ends in Line and shape.")
		if data.shape.closed:message+=L10n.pair(" Контур откроется, заливка скроется."," The path will open and its fill will be hidden.")
		confirm(L10n.pair("Вырезать участок?","Erase this range?"),message,"erase")
	elif id in [30,31,32,33,34,35,36]:
		if context_data.shape.point_ids.find(context_data.get("anchor_id",""))!=context_data.index or not links.current(art,context_data.shape) or not host.workspace.layers.pose_lock_reason().is_empty():return
		if id in [30,31,32,35]:
			links.start(art,context_data.shape,context_data.index,{30:3,31:1,32:4,35:5}[id])
			if host.edit_screen.active:host.edit_screen.refresh()
		elif id in [33,36]:
			var slide=art.effects.get("slide",{})
			if slide.get("source")!=context_data.shape.svg_id or slide.get("index")!=context_data.index:return
			if slide.has("anchor_id") and slide.anchor_id!=context_data.anchor_id:return
			var shape_id=context_data.shape.svg_id
			var index=context_data.index
			host.workspace.run("fx")
			host.influences.sync()
			for i in host.influences.shapes.item_count:
				if host.influences.shapes.get_item_metadata(i)[1].svg_id==shape_id:
					host.influences.shapes.select(i)
					host.influences.select_shape()
					host.influences.index=index
					# Reveal Seam and Travel without starting a brush or an edit gesture.
					host.workspace.desk.change_part(1)
					if id==36:host.influences.focus_travel()
					break
		elif id==34:
			var r=art.effects.get("slide",{})
			if r.get("source")!=context_data.shape.svg_id or r.get("anchor_id")!=context_data.anchor_id:return
			var reason=host.influences.travel_lock_reason(art)
			if reason!="":done(reason);return
			var data=art.effects.duplicate(true)
			data.erase("slide")
			var h=host.get_undo_redo()
			h.create_action(L10n.t("Снять связь"),UndoRedo.MERGE_DISABLE,art)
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
		info.text=L10n.t("Для конца линии потяни одну ручку.")
		return
	var c=s.curve
	var here=c.get_point_position(i)
	var prev=c.get_point_position(posmod(i-1,n))
	var next=c.get_point_position((i+1)%n)
	var tangent=(next-prev).normalized()
	if tangent.is_zero_approx():return
	c.set_point_in(Topology.Contour.incoming_index(s,i),-tangent*prev.distance_to(here)/3)
	c.set_point_out(i,tangent*here.distance_to(next)/3)
	s.ensure_ids()
	Topology.Contour.set_mode(s,i,1)
	var err=Topology.new().commit(host,art,s,L10n.t("Гладкий узел"))
	info.text=err if err!="" else L10n.t("Общие касательные. Ручки можно двигать отдельно.")
	update_overlays()

func point_width(value):
	var s=Topology.Contour.copy_shape(context_data.shape)
	if s.closed:return
	s.ensure_ids()
	s.width_profile=s.width_profile.duplicate(true)
	var token=s.point_ids[context_data.index]
	if value==100.0:s.width_profile.erase(token)
	else:s.width_profile[token]=value
	var err=Topology.new().commit(host,art,s,L10n.t("Толщина линии в узле"))
	info.text=err if err!="" else L10n.t("Материальная толщина узла: %d%%") % value
	update_overlays()

func segment_correction(id):
	if not context_data.has("segment"):return
	var s=Topology.Contour.copy_shape(context_data.shape)
	s.ensure_ids()
	s.curve_smoothing=s.curve_smoothing.duplicate(true)
	var gain={6:0.5,7:1.0,8:0.0,13:correction_percent.value*0.01}[id]
	for j in context_data.get("edges",[context_data.segment]):
		var token=s.point_ids[j]
		if gain<=0.0:s.curve_smoothing.erase(token)
		else:s.curve_smoothing[token]={"end":s.point_ids[(j+1)%s.point_ids.size()],"gain":gain}
	var err=Topology.new().commit(host,art,s,L10n.t("Смягчение деформации участка"))
	info.text=err if err!="" else L10n.t("Точки, ключи и замыкание сохранены. Работает при деформации.")
	update_overlays()

func commit_coordinates():
	if not context_valid():return
	var next=Topology.Contour.copy_shape(context_data.shape)
	Topology.Contour.change(next,context_data.index,"anchor",Vector2(coordinate_x.value,coordinate_y.value),false)
	var error=Topology.new().commit(host,art,next,L10n.t("Координаты узла"))
	if not error.is_empty():info.text=error
	else:info.text=L10n.t("Координаты узла записаны")
	context_data.clear()
	update_overlays()
func node_region():
	var a=area.trace[0]
	var b=area.trace[-1]
	if area.free:return area.trace.duplicate()
	return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])

func node_region_input(event):
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		cancel_drag()
		return true
	if event is InputEventMouseMotion:
		if area.trace[-1].distance_to(event.position)>1:area.trace.append(event.position)
		host.redraw_atelier()
		return true
	if not event is InputEventMouseButton:return false
	if event.button_index==MOUSE_BUTTON_RIGHT:
		cancel_drag()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT or event.pressed:return false
	area.trace.append(event.position)
	var poly=node_region()
	if poly.size()>=3 and (area.trace.size()>4 or area.trace[0].distance_to(event.position)>=4):
		var s=art.document.shapes[active]
		var group=points_selected() if area.add or area.subtract else []
		for i in Topology.Contour.count(s):
			var p=area.xf*s.curve.get_point_position(i)
			if not Geometry2D.is_point_in_polygon(p,poly):continue
			if area.subtract:group.erase(i)
			elif not group.has(i):group.append(i)
		reset_detail()
		selection=[]
		if group:
			selection=[group.pop_back(),Part.ANCHOR]
			picked=group
		info.text=L10n.pair("Узлы","Nodes")+" · "+str(points_selected().size())
		host.workspace.draw_quick.refresh()
	drag=null
	area={}
	host.redraw_atelier()
	return true

func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if drag==area_gesture:return node_region_input(event)
	if drag==pose:return pose.input(self,pose.held.s,event)
	if in_pose() and usable():return pose.input(self,art.document.shapes[active],event)
	if links.input(event):return true
	if join_input(event):return true
	if not usable():
		if drag is Gesture:
			cancel_drag()
			return true
		return false
	if drag:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			cancel_drag()
			return true
		if event is InputEventMouseButton:
			if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
				cancel_drag()
			elif event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
				preview(event.position,event.shift_pressed)
				commit_drag()
			return true
		if event is InputEventMouseMotion:
			preview(event.position,event.shift_pressed)
			return true
		return false
	if event is InputEventMouseMotion:
		var s=art.document.shapes[active]
		var xf=matrix()
		var closest=Giz.nearest(Gesture.handles(s,xf),event.position)
		var prev=[hot,hover_edge,hover_path]
		hot=closest.slice(0,2)
		hover_edge=-1 if closest else Giz.edge_at(s,xf,event.position)
		hover_path={}
		if host.edit_screen.active and not closest and hover_edge<0:
			var hit=host.picking.detail(event.position,host.picking.target_kind)
			if hit and (hit[0]!=art or hit[1]!=active):hover_path=host.picking.path_ref(hit)
		if prev!=[hot,hover_edge,hover_path]:
			update_overlays()
			if host.edit_screen.active:host.edit_screen.canvas.queue_redraw()
		return false
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		if focus_link:focus_link=[]
		else:
			reset_detail()
			selection.clear()
		host.redraw_atelier()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		return point_menu(art.document.shapes[active],matrix(),event.position)
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:
		return false
	var transform := matrix()
	if absf(transform.determinant())<0.000001:
		info.text = L10n.t("Нулевой масштаб")
		return false
	var shape = art.document.shapes[active]
	var hit := []
	if event.double_click:
		# Use the same anchor hit area as the context menu. A second press a
		# few pixels off an existing node must not split an adjacent segment.
		var anchor := _anchor_at(shape, transform, event.position)
		if anchor.is_empty():return insert_node(shape,transform,event.position)
		select_detail(true, anchor[0], event)
		return true
	hit=Giz.nearest(Gesture.handles(shape,transform),event.position)
	if hit.is_empty():
		var edge=Giz.edge_at(shape,transform,event.position)
		if edge<0:
			if not host.edit_screen.active or host.picking.detail(event.position):return false
			area={"trace":PackedVector2Array([event.position]),"xf":transform,"free":event.ctrl_pressed,"add":event.shift_pressed,"subtract":event.alt_pressed}
			drag=area_gesture
			return true
		select_detail(false,edge,event)
		if not (event.ctrl_pressed or event.shift_pressed or event.alt_pressed):
			drag=Gesture.new()
			var t=Giz.nearest_parameter(Giz.segment_controls(shape,transform,edge),event.position)
			drag.begin_segment(art.document,active,transform,edge,event.position,t)
		return true
	if hit[1]==Part.ANCHOR and not event.alt_pressed and (event.shift_pressed or event.ctrl_pressed):
		select_detail(true,hit[0],event)
		return true
	var group=points_selected()
	var pulling_from_anchor=hit[1]==Part.ANCHOR and event.alt_pressed
	reset_detail()
	if not event.alt_pressed and hit[1]==Part.ANCHOR and hit[0] in group:
		group.erase(hit[0])
		picked=group
	if hit[1]==Part.ANCHOR and event.alt_pressed:
		hit[1] = Part.IN if event.ctrl_pressed else Part.OUT
		if hit[1]==Part.IN and hit[0]==0 and Gesture.joined(shape):
			hit[0] = shape.curve.point_count-1
		if (hit[1]==Part.IN and hit[0]==0) or (hit[1]==Part.OUT and hit[0]==shape.curve.point_count-1):
			info.text = L10n.t("На этом конце нет сегмента")
			return true
	selection = [hit[0],hit[1]]
	drag = Gesture.new()
	var id=hit[0]%Topology.Contour.count(shape)
	var mode=Topology.Contour.node_mode(shape,id)
	if mode<0:mode=0 if tangents.selected==3 else tangents.selected
	# Alt-drag from a straight interior anchor creates a symmetric pair.
	# Shift during the held handle gesture makes that pair independent.
	var paired=pulling_from_anchor and (shape.closed or id>0 and id<shape.curve.point_count-1) and shape.curve.get_point_in(Topology.Contour.incoming_index(shape,id)).is_zero_approx() and shape.curve.get_point_out(id).is_zero_approx()
	tangents.select(mode)
	if paired:mode=2
	drag.begin(art.document,active,transform,hit,event.position,1 if mode==3 else mode)
	drag.from_anchor = pulling_from_anchor
	if paired:Topology.Contour.set_mode(drag.preview.shapes[active],id,2)
	if mode==3 and hit[1]!=Part.ANCHOR:
		Topology.Contour.set_mode(drag.preview.shapes[active],id,1)
	host.workspace.draw_quick.refresh()
	update_overlays()
	return true

func _show_geometry(value: Dictionary):
	if host.edit_screen.active:
		art.preview_geometry(value)
	else:
		art.document = value

func preview(pos: Vector2,detach_handle=false):
	if drag.from_anchor and pos.distance_to(drag.grab) < Gesture.HANDLE_DRAG_PX:
		drag.changed = false
		_show_geometry(drag.original)
		update_overlays()
		return
	if drag.part==Part.SEGMENT:
		drag.bend(pos,active)
		_show_geometry(drag.preview if drag.changed else drag.original)
		update_overlays()
		return
	if drag.part==Part.ANCHOR:
		var s=art.document.shapes[active]
		var point=host.snap.point(pos+drag.offset,art,s.svg_id)
		drag.move(point-drag.offset)
		# Translate the entire selection from the immutable gesture snapshot.
		var delta=drag.curve.get_point_position(drag.point)-drag.source.get_point_position(drag.point)
		for i in picked:
			var p=drag.source.get_point_position(i)+delta
			drag.curve.set_point_position(i,p)
			if drag.seam and i==0:drag.curve.set_point_position(drag.source.point_count-1,p)
		Topology.Contour.update_auto(drag.preview.shapes[active])
	else:
		if detach_handle and drag.mode!=Gesture.Tangents.FREE:
			drag.mode=Gesture.Tangents.FREE
			Topology.Contour.set_mode(drag.preview.shapes[active],drag.point%Topology.Contour.count(drag.preview.shapes[active]),0)
			tangents.select(0)
		drag.move(pos)
	_show_geometry(drag.preview)
	var p: Vector2 = drag.inverse*(pos+drag.offset)
	info.text = "№%d    X %.2f   Y %.2f" % [drag.point+1,p.x,p.y]
	update_overlays()

func cancel_drag():
	_cancel_join()
	if drag==area_gesture:
		drag=null
		area={}
		host.redraw_atelier()
		return
	if drag==pose:
		pose.cancel(self)
		return
	host.snap.clear()
	if drag:
		if is_instance_valid(art) and is_same(art.document,drag.preview):
			art.document = drag.original
		drag = null
		info.text = L10n.t("Правка отменена")
		update_overlays()

func commit_drag():
	if drag == area_gesture or _stale_drag():
		cancel_drag()
		return
	if drag==pose:
		pose.finish(self)
		return
	host.snap.clear()
	if not drag:
		return
	var action = drag
	drag = null
	art.document = action.original
	if not action.changed:
		picked.clear()
		if action.from_anchor:
			selection = [action.point % Topology.Contour.count(action.original.shapes[active]), Part.ANCHOR]
	if action.changed:
		if action.from_anchor:tangents.select(action.mode)
		var error=Topology.new().commit(host,art,action.preview.shapes[active],L10n.t("Правка узла") if action.part==Part.ANCHOR else L10n.t("Правка ручки"))
		if error!="":info.text=error
	update_overlays()

func _apply_changes():
	commit_drag()
