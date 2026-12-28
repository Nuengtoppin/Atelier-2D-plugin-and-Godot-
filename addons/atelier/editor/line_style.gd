@tool
extends RefCounted

## Shared editor for authoring and animation. Only a completed gesture changes
## the document. Profile handles are shown on the posed contour.
const L=preload("localization.gd")
const Art=preload("../runtime/art.gd")
const Topology=preload("topology.gd")
const C=preload("contour.gd")
const P=preload("../runtime/ink_profile.gd")
const Graph=preload("width_graph.gd")
const Paint=preload("../runtime/svg_paint.gd")
const PRESETS=&"_atelier_line_presets"
const CAPS=["butt","square","round","taper"]
const JOINS=["miter","bevel","round"]
const CURVES=["linear","smooth","manual"]
var host
var drag={}
var panel:ScrollContainer
var button:Button
var graph
var section:OptionButton
var fields={}
var pages=[]
var message:Label
var status:Label
var identity:LineEdit
var selected=""
var current=""
var endpoint="start"
var active_node=-1
var target=null
var updating=false
var painting={}
var library_picker:OptionButton
var library_name:LineEdit
var borrowers:Label
var link_help:Label
var tip:Label
var name_target=null
var scale=1.0
var presets=[]
var marker_list:OptionButton
var quick_title:Label
var mode:Button
var content:VBoxContainer
var compound=preload("line_compound.gd").new()
var canvas_mode=false
var direct_hover={}
var edge_menu:PopupMenu
var edge_context={}
var corner_focus=-1

func row(parent):
	var group=HBoxContainer.new()
	parent.add_child(group)
	return group

func text(parent,caption:String,wrap:=false):
	var label=Label.new()
	label.text=caption
	if wrap:
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size",roundi(12*scale))
		label.modulate=Color("b8cedc")
	parent.add_child(label)
	return label

func action(parent,title:String,run:Callable) -> Button:
	var control=Button.new()
	control.text=title
	control.pressed.connect(run)
	parent.add_child(control)
	return control

func field(parent,key:String,label:String,minimum:float,maximum:float,step:float=0.1,suffix=""):
	var group=row(parent)
	var caption=text(group,label)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var spin=SpinBox.new()
	spin.min_value=minimum
	spin.max_value=maximum
	spin.step=step
	spin.suffix=suffix
	spin.custom_minimum_size.x=124*scale
	spin.update_on_text_changed=false
	spin.value_changed.connect(func(value):change(key,value))
	group.add_child(spin)
	fields[key]=spin
	return spin

func toggle(parent,key:String,label:String):
	var check=CheckBox.new()
	check.text=label
	parent.add_child(check)
	check.toggled.connect(func(on):change(key,on))
	fields[key]=check
	return check

func choices(parent,key:String,items:Array):
	var pick=OptionButton.new()
	pick.fit_to_longest_item=false
	pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for title in items:pick.add_item(title)
	parent.add_child(pick)
	if key!="":
		fields[key]=pick
		pick.item_selected.connect(func(i):change(key,i))
	return pick

func setup(plugin):
	host=plugin
	scale=EditorInterface.get_editor_scale()
	var screen=host.edit_screen
	button=action(screen.node_tools,L.pair("Линия и форма","Line & shape"),func():
		if button.button_pressed:open()
		else:hide())
	button.tooltip_text=L.pair("Свойства и ручки ширины выбранного контура (W)","Stroke properties and width handles (W)")
	button.toggle_mode=true
	screen.node_tools.move_child(button,1)
	panel=ScrollContainer.new()
	panel.name="AtelierLineStyle"
	panel.hide()
	panel.follow_focus=true
	panel.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_RESERVE
	panel.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x=274*scale
	screen.body.add_child(panel)
	screen.canvas.resized.connect(reveal,CONNECT_DEFERRED)
	content=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",roundi(5*scale))
	panel.add_child(content)
	var header=row(content)
	var title=text(header,button.text)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color",Graph.Left)
	action(header,"×",hide).tooltip_text=L.pair("Закрыть (W)","Close (W)")
	status=text(content,"",true)
	identity=LineEdit.new()
	identity.placeholder_text=L.pair("Имя контура","Path name")
	identity.focus_entered.connect(func():name_target=target)
	identity.text_submitted.connect(func(_value):identity.release_focus())
	identity.focus_exited.connect(func():
		if name_target!=null and name_target==target and target==source() and identity.text.strip_edges()!=target.contour_name:
			change("contour_name",identity.text.strip_edges())
		name_target=null)
	content.add_child(identity)
	field(content,"width",L.pair("Толщина","Width"),0.0,1024.0,0.1)
	section=choices(content,"",[L.pair("Профиль и прозрачность","Width and opacity"),L.pair("Концы и углы","Caps and corners"),L.pair("Обводка и заливка","Stroke and fill"),L.pair("Ключи стиля","Style keys"),L.pair("Библиотека профилей","Profile library")])
	section.item_selected.connect(show_page)
	message=text(content,"",true)
	message.modulate=Graph.Right
	message.hide()
	for i in section.item_count:
		var page=VBoxContainer.new()
		page.add_theme_constant_override("separation",roundi(5*scale))
		content.add_child(page)
		page.visible=i==0
		pages.append(page)
	setup_width(pages[0])
	setup_edges(pages[1])
	setup_paint(pages[2])
	host.line_keys.add_controls(pages[3])
	action(pages[3],L.pair("◆ Записать стиль","◆ Record style"),record)
	text(pages[3],L.pair("Выбери положение ключа. Пока включено «Править ключ», правки в этой панели записываются в выбранную позу.","Select a key position. Enable Edit key to write changes in this panel to that pose."),true)
	setup_library(pages[4])
	host.line_keys.arm.toggled.connect(func(_on):sync_key_strip.call_deferred())
	host.line_keys.value.value_changed.connect(func(_v):sync_key_strip.call_deferred())
	host.line_keys.picker.item_selected.connect(func(_i):sync_key_strip.call_deferred())
	host.line_keys.erase.pressed.connect(func():sync_key_strip.call_deferred())
	panel.visibility_changed.connect(func():
		if is_instance_valid(host) and host.line_keys.arm.button_pressed:sync_key_strip.call_deferred())

func sync_key_strip():
	if not is_instance_valid(host) or not is_instance_valid(panel) or not host.edit_screen.active:return
	refresh()
	host.pen.style_sync()
	host.edit_screen.strip.sync()

func setup_width(page):
	mode=action(page,L.pair("Ручки на холсте","Width handles"),func():
		cancel()
		if mode.button_pressed:host.edit_screen.strip.handles.button_pressed=false
		host.redraw_atelier())
	mode.toggle_mode=true
	mode.button_pressed=true
	graph=Graph.new()
	graph.custom_minimum_size.y=84*scale
	graph.mouse_default_cursor_shape=Control.CURSOR_CROSS
	graph.tooltip_text=L.pair("Щелчок добавит точку профиля без изменения геометрии.","Click to add a width point without changing the path.")
	graph.requested.connect(add_marker_at)
	page.add_child(graph)
	quick_title=text(page,"",true)
	var list_row=row(page)
	marker_list=choices(list_row,"",[])
	marker_list.item_selected.connect(func(i):
		selected=marker_list.get_item_metadata(i)
		refresh())
	fields.plus=action(list_row,"+",add_between)
	fields.minus=action(list_row,"−",remove_marker)
	field(page,"position",L.pair("Позиция","Position"),0,100,0.01,"%")
	field(page,"left",L.pair("Слева","Left"),0,6400,0.1,"%").get_parent().get_child(0).modulate=Graph.Left
	field(page,"right",L.pair("Справа","Right"),0,6400,0.1,"%").get_parent().get_child(0).modulate=Graph.Right
	field(page,"alpha",L.pair("Альфа","Alpha"),0,100,0.1,"%").get_parent().get_child(0).modulate=Graph.Alpha
	toggle(page,"smooth",L.pair("Плавные переходы","Smooth transitions"))
	text(page,L.pair("Щёлкни по линии или графику. Тяни за центр, чтобы сдвинуть точку, или за края, чтобы изменить ширину. Alt — одна сторона. Shift — прозрачность. Esc — отмена.","Click the path or graph. Drag a center to move a point, or its handles to resize. Alt for one side. Shift for opacity. Esc cancels."),true)
	link_help=text(page,"",true)

func setup_edges(page):
	choices(page,"join",[L.pair("Острый стык","Miter join"),L.pair("Скос","Bevel join"),L.pair("Круглый стык","Round join")])
	field(page,"limit",L.pair("Предел","Miter limit"),1.0,20.0)
	tip=text(page,"",true)
	choices(page,"local",[L.pair("Как у линии","Inherit join"),L.pair("Острый угол","Miter"),L.pair("Скос угла","Bevel"),L.pair("Круглый угол","Round")])
	field(page,"radius",L.pair("Радиус","Radius"),0.0,100000.0)
	page.add_child(HSeparator.new())
	var pick=choices(page,"side",[L.pair("Начало","Start"),L.pair("Конец","End")])
	choices(page,"cap",[L.pair("Плоский","Butt"),L.pair("Квадратный","Square"),L.pair("Круглый","Round"),L.pair("Сужение","Taper")])
	field(page,"tip",L.pair("На краю","Tip width"),0.0,6400.0,0.1,"%")
	field(page,"length",L.pair("Переход","Length"),0.01,100000.0,0.01)
	toggle(page,"fade",L.pair("Увести альфу в ноль","Fade to zero alpha"))
	choices(page,"curve",[L.pair("Линейно","Linear"),L.pair("Плавно","Smooth"),L.pair("Вручную","Manual")])
	field(page,"bias",L.pair("Изгиб","Bias"),0,100,0.1,"%")
	pick.tooltip_text=L.pair("У замкнутого контура нет концов.","Closed contours have no ends.")

func setup_paint(page):
	toggle(page,"ink_visible",L.pair("Показать контур","Show path"))
	for key in ["stroke","fill"]:
		var group=row(page)
		var check=toggle(group,key+"_on",L.pair("Обводка","Stroke") if key=="stroke" else L.pair("Заливка","Fill"))
		check.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var swatch=ColorPickerButton.new()
		swatch.custom_minimum_size.x=72*scale
		swatch.get_popup().about_to_popup.connect(func():painting={"shape":source(),"channel":key})
		swatch.popup_closed.connect(func():
			if painting and painting.shape==source() and painting.channel==key:change(key,swatch.color)
			painting={})
		group.add_child(swatch)
		fields[key]=swatch
		choices(page,key+"_gradient",[L.pair("Сплошной цвет","Solid"),L.pair("Линейный градиент","Linear gradient"),L.pair("Радиальный градиент","Radial gradient")])
	toggle(page,"even_odd",L.pair("Чётность для отверстий","Even-odd fill"))
	compound.setup(self,page)
	text(page,L.pair("Точки градиента и ручки доступны на нижней полосе цвета.","Edit gradient stops and handles on the lower color strip."),true)
	page.add_child(HSeparator.new())
	field(page,"dash",L.pair("Штрих","Dash"),0,100000.0)
	field(page,"gap",L.pair("Пробел","Gap"),0,100000.0)
	field(page,"phase",L.pair("Фаза","Phase"),-100000,100000)
	text(page,L.pair("Задай положительные длины штриха и пробела для пунктира.","Use positive dash and gap lengths for a dashed stroke."),true)
	toggle(page,"preserve",L.pair("Сохранять ширину слоя","Preserve layer width"))

func setup_library(page):
	library_name=LineEdit.new()
	library_name.placeholder_text=L.pair("Имя пресета","Preset name")
	page.add_child(library_name)
	action(page,L.pair("Сохранить профиль","Save profile"),save_preset)
	library_picker=choices(page,"",[])
	library_picker.item_selected.connect(func(_index):show_users())
	borrowers=text(page,"",true)
	fields.copy=action(page,L.pair("Применить копию","Apply a copy"),apply_preset.bind(false))
	fields.link=action(page,L.pair("Связать с пресетом","Link to preset"),apply_preset.bind(true))
	fields.detach=action(page,L.pair("Отвязать","Make unique"),detach)
	fields.publish=action(page,L.pair("Обновить все связи","Update all links"),publish)
	fields.publish.tooltip_text=L.pair("Заменить выбранный пресет профилем текущей линии. Изменятся все связанные контуры.","Replace the selected preset with this profile on all linked paths.")
	text(page,L.pair("Пресеты хранятся в этой сцене. Копия редактируется независимо. Для правки связанного профиля сначала отвяжи его.","Presets live in this scene. Copies stay editable. Make a linked profile unique before editing."),true)

func source():
	if not is_instance_valid(host) or not is_instance_valid(host.nodes.art):return null
	var n=host.nodes
	if n.art!=host.chosen or n.active<0 or n.active>=n.art.document.shapes.size():return null
	var s=n.art.document.shapes[n.active]
	return s if s.curve and s.curve.point_count>=2 and s.point_ids.size()==s.curve.point_count else null

func open(node_index=-1):
	if not is_instance_valid(host) or not source():return
	canvas_mode=false
	direct_hover={}
	button.set_pressed_no_signal(true)
	show_page(1 if node_index>=0 else 0)
	active_node=node_index
	refresh()
	if node_index<0:
		mode.set_pressed_no_signal(true)
		host.edit_screen.strip.handles.button_pressed=false
	host.edit_screen.canvas.grab_focus()
	host.redraw_atelier()

# Dock reflow can move the selected point under the tools. Keep the current
# zoom and avoid moving the drawing if the selection still fits on screen.
# Compact authoring mode for the common toolbar. The numeric inspector stays
# available through W; both modes edit the same saved profile and key system.
func open_canvas():
	if not source() or host.edit_screen.mode!="nodes":return false
	cancel()
	canvas_mode=true
	button.set_pressed_no_signal(false)
	panel.hide()
	section.select(0)
	mode.set_pressed_no_signal(true)
	host.edit_screen.strip.handles.button_pressed=false
	refresh()
	host.edit_screen.canvas.grab_focus()
	host.redraw_atelier()
	return true

func close_canvas():
	if not canvas_mode:return
	cancel()
	canvas_mode=false
	direct_hover={}
	edge_context={}
	corner_focus=-1
	if is_instance_valid(edge_menu):edge_menu.hide()
	refresh()
	host.redraw_atelier()

func reveal():
	if not is_instance_valid(host) or not is_instance_valid(panel) or not panel.is_visible_in_tree() or not source():return
	if host.edit_screen.gesture_active():return
	var canvas=host.edit_screen.canvas
	if minf(canvas.size.x,canvas.size.y)<100:return
	var s=source()
	var xf=host.nodes.matrix()
	var selected_nodes=host.nodes.points_selected()
	var focus=Rect2(xf*s.curve.get_point_position(0),Vector2.ZERO)
	if selected_nodes:
		if selected_nodes[-1]>=s.curve.point_count:return
		focus.position=xf*s.curve.get_point_position(selected_nodes[-1])
	else:
		for i in range(1,s.curve.point_count):focus=focus.expand(xf*s.curve.get_point_position(i))
	var delta=Vector2.ZERO
	for axis in 2:
		var low=50*scale
		var high=canvas.size[axis]-low
		if focus.size[axis]>high-low:
			var visible=minf(focus.end[axis],high)-maxf(focus.position[axis],low)
			if visible<(high-low)*0.5:delta[axis]=(high+low)*0.5-focus.get_center()[axis]
		elif focus.position[axis]<low:delta[axis]=low-focus.position[axis]
		elif focus.end[axis]>high:delta[axis]=high-focus.end[axis]
	if not delta.is_zero_approx():
		canvas.offset+=delta
		canvas.queue_redraw()

func hide():
	cancel()
	canvas_mode=false
	direct_hover={}
	button.set_pressed_no_signal(false)
	panel.hide()
	host.redraw_atelier()

func show_page(index):
	cancel()
	section.select(index)
	for i in pages.size():pages[i].visible=i==index
	panel.scroll_vertical=0
	message.hide()
	refresh()
	host.redraw_atelier()

func close():
	compound.owner=null
	if is_instance_valid(host.edit_screen) and is_instance_valid(host.edit_screen.canvas) and host.edit_screen.canvas.resized.is_connected(reveal):
		host.edit_screen.canvas.resized.disconnect(reveal)
	cancel()
	if is_instance_valid(panel):panel.queue_free()
	if is_instance_valid(button):button.queue_free()
	if is_instance_valid(edge_menu):edge_menu.queue_free()
	target=null
	host=null

func feedback(msg):
	message.text=msg
	message.visible=not msg.is_empty()

func pin_index(pins):
	for i in pins.size():
		if pins[i].id==selected:return i
	return -1

func show_value(key,v):
	var control=fields[key]
	if control is SpinBox:
		if not control.get_line_edit().has_focus():control.set_value_no_signal(v)
	elif control is OptionButton:control.select(v)
	elif control is ColorPickerButton:
		if not painting:control.color=v
	elif control is CheckBox:control.set_pressed_no_signal(v)

func editable(key,on):
	var field_control=fields[key]
	if field_control is SpinBox:field_control.editable=on
	else:field_control.disabled=not on

func refresh():
	if not is_instance_valid(host) or not is_instance_valid(panel) or updating:return
	var s=source()
	button.disabled=not s or host.nodes.in_pose()
	panel.visible=button.button_pressed and not button.disabled and host.edit_screen.mode=="nodes" and not host.edit_screen.locked
	if canvas_mode and (button.disabled or host.edit_screen.mode!="nodes" or host.edit_screen.locked):
		canvas_mode=false
		direct_hover={}
	if not panel.visible and not canvas_mode:
		cancel()
		target=null
		return
	if drag:
		if s!=drag.original:cancel()
		else:return
	updating=true
	host.line_keys.refresh()
	target=s
	var a=host.nodes.art
	var instance=str(a.get_instance_id())+":"+s.svg_id
	if current!=instance:
		selected=""
		current=instance
		active_node=-1
		message.hide()
		painting={}
		corner_focus=-1
		direct_hover={}
	s=host.line_keys.display(a,s)
	var style=s.line_style
	status.text=str(a.name)+"  /  "+s.svg_id+"  ·  "+(L.pair("Замкнут","Closed") if s.closed else L.pair("Линия","Open"))
	if not identity.has_focus():identity.text=s.contour_name
	identity.editable=not host.line_keys.arm.button_pressed
	show_value("width",s.width)
	if section.selected==0:refresh_width(s,style)
	elif section.selected==1:refresh_edges(s,style)
	elif section.selected==2:refresh_paint(a,s,style)
	elif section.selected==4:refresh_library(s)
	updating=false

func marker_title(index,percent):
	return "%s %d · %.1f%%" % [L.pair("Точка","Point"),index+1,percent]

func refresh_width(s,style):
	var pins=P.pins(s)
	var linked=style.has("preset")
	var chosen=pin_index(pins)
	if chosen<0 and pins:
		chosen=0
		selected=pins[0].id
	var lengths=P.lengths(s)
	var locations=[]
	for pin in pins:locations.append(P.arc(lengths,P.position(s,pin))/lengths[-1])
	marker_list.clear()
	for i in pins.size():
		marker_list.add_item(marker_title(i,100*locations[i]))
		marker_list.set_item_metadata(i,pins[i].id)
	if chosen>=0:marker_list.select(chosen)
	else:marker_list.add_item(L.pair("Нет точек","No points"))
	for key in ["position","left","right","alpha","minus"]:editable(key,not linked and chosen>=0)
	for key in ["smooth","plus"]:editable(key,not linked)
	if chosen>=0:
		show_value("position",100*locations[chosen])
		for key in ["left","right","alpha"]:show_value(key,100*pins[chosen][key])
	else:
		for key in ["position","left","right","alpha"]:show_value(key,0 if key=="position" else 100)
	show_value("smooth",style.preset.smooth if linked else style.get("smooth",true))
	graph.shape=s
	graph.selected=selected
	graph.queue_redraw()
	mode.disabled=linked
	link_help.visible=linked
	if linked:link_help.text=L.pair("Связано с пресетом","Linked preset")+"  ·  "+style.preset.title
	quick_title.text=L.pair("Зелёный — слева, оранжевый — справа, голубой — альфа.","Mint left, orange right, blue alpha.")

func nodes():
	var list=host.nodes.points_selected()
	if active_node>=0 and active_node<C.count(target) and active_node not in list:list=[active_node]
	active_node=-1
	return list

func refresh_edges(s,style):
	show_value("join",JOINS.find(style.get("join","miter")))
	show_value("limit",style.get("limit",3.0))
	var points=nodes()
	var labels=PackedStringArray()
	var local_join=-1
	var radius=-1.0
	for i in points:
		if i<0 or i>=s.point_ids.size():continue
		labels.append(str(i+1))
		var c=style.get("corners",{}).get(s.point_ids[i],{})
		var j=1+JOINS.find(c.get("join",""))
		var r=c.get("radius",0.0)
		if local_join==-1:local_join=j
		elif j!=local_join:local_join=-2
		if radius==-1.0:radius=r
		elif not is_equal_approx(radius,r):radius=-2.0
	tip.text=L.pair("Выбери узел для скругления","Select a node for rounding") if points.is_empty() else L.pair("Узлы","Nodes")+" · "+", ".join(labels)
	editable("radius",not points.is_empty())
	editable("local",not points.is_empty())
	show_value("local",maxi(-1,local_join))
	if local_join==-2:fields.local.text="—"
	show_value("radius",maxf(0,radius))
	if radius==-2.0:fields.radius.get_line_edit().text="—"
	var end=style.get(endpoint,{})
	var cap=end.get("cap","butt")
	show_value("side",int(endpoint=="end"))
	show_value("cap",CAPS.find(cap))
	show_value("length",end.get("length",12.0))
	show_value("tip",100*end.get("tip",0.0 if cap=="taper" else 1.0))
	show_value("fade",end.get("alpha",false))
	show_value("curve",CURVES.find(end.get("curve","linear")))
	show_value("bias",100*end.get("bias",0.5))
	for key in ["side","cap","length","tip","fade","curve","bias"]:editable(key,not s.closed)
	fields.bias.get_parent().visible=end.get("curve","linear")=="manual"

func refresh_paint(a,s,style):
	compound.refresh(a,s)
	for key in ["fill","stroke"]:
		show_value(key,s.get(key))
		show_value(key+"_on",s.get(key).a>0)
		var g=s.get(key+"_gradient")
		show_value(key+"_gradient",1+g.kind if g else 0)
	for key in ["fill","fill_on","fill_gradient"]:editable(key,s.closed)
	editable("even_odd",s.closed and not host.line_keys.arm.button_pressed)
	show_value("even_odd",s.even_odd)
	show_value("ink_visible",s.ink_visible)
	show_value("preserve",a.preserve_stroke_width)
	for key in ["dash","gap","phase"]:show_value(key,style.get(key,0.0))

func editable_shape():
	if updating or drag or (not panel.visible and not canvas_mode):return null
	var s=source()
	if not s or s!=target:
		refresh()
		return null
	if not host.workspace.layers.guard("nodes") or host.workspace.layers.protected(host.nodes.art) or not host.picking.allowed(host.nodes.art) or host.group_keys.active or host.edit_screen.locked or host.rig.has_preview() or host.nodes.drag or host.pen.preview:
		feedback(L.pair("Заверши жест или сними защиту слоя.","Finish the gesture or unlock the layer first."))
		return null
	feedback("")
	var copy=C.copy_shape(host.line_keys.display(host.nodes.art,s))
	copy.line_style=copy.line_style.duplicate(true)
	return copy

func save(shape):
	if not shape or source()!=target:return
	var art=host.nodes.art
	var s=target
	if shape.has_meta(&"_line_width_draft"):shape.remove_meta(&"_line_width_draft")
	if shape.line_style.get("version",0)>shape.INK_VERSION:
		feedback(L.pair("Стиль создан в более новой версии Atelier.","Ink style requires a newer Atelier."))
		return
	if shape.line_style:shape.line_style.version=shape.INK_VERSION
	if not host.line_keys.capture(art,s,shape):
		var error=Topology.new().commit(host,art,shape,button.text)
		if error!="":feedback(error)
	host.pen.style_signature=[]
	host.pen.style_sync()
	host.edit_screen.strip.sync()
	host.effect_context.schedule()
	host.redraw_atelier()
	refresh()

func change(key,value):
	if updating:return
	if key=="side":
		endpoint="start" if value==0 else "end"
		refresh()
		return
	var s=editable_shape()
	if not s:return
	var style=s.line_style
	match key:
		"contour_name","width","even_odd","stroke","fill","ink_visible":
			if s.get(key)==value:return
			s.set(key,value)
		"stroke_on","fill_on":
			var channel=key.trim_suffix("_on")
			var c=s.get(channel)
			var meta="_atelier_"+channel+"_alpha"
			if c.a>0:s.set_meta(meta,c.a)
			c.a=clampf(float(s.get_meta(meta,1.0)),0.01,1.0) if value else 0
			s.set(channel,c)
		"stroke_gradient","fill_gradient":gradient(s,key,value)
		"preserve":
			var a=host.nodes.art
			host.change(a,"preserve_stroke_width",a.preserve_stroke_width,value,fields.preserve.text)
			host.edit_screen.strip.sync()
			host.redraw_atelier()
			return
		"left","right","alpha","position":
			var pins=style.get("profile",[])
			var index=pin_index(pins)
			if index<0 or style.has("preset"):return
			if key=="position":
				var lengths=P.lengths(s)
				var t=P.at_arc(lengths,value*0.01*lengths[-1])
				if collides(s,t):
					feedback(L.pair("Здесь уже есть точка профиля.","There is already a width point here."))
					refresh()
					return
				P.place(s,pins[index],t)
			else:pins[index][key]=value*0.01
		"join":style.join=JOINS[value]
		"local","radius":
			if not style.has("corners"):style.corners={}
			for i in nodes():
				if i<0 or i>=s.point_ids.size():continue
				var id=s.point_ids[i]
				var corner=style.corners.get(id,{})
				if key=="local":
					if value==0:corner.erase("join")
					else:corner.join=JOINS[value-1]
				elif value==0:corner.erase("radius")
				else:corner.radius=value
				if corner:style.corners[id]=corner
				else:style.corners.erase(id)
		"cap","tip","fade","length","curve","bias":
			if s.closed:return
			var end=style.get(endpoint,{})
			match key:
				"cap":
					end.cap=CAPS[value]
					end.erase("tip")
				"curve":end.curve=CURVES[value]
				"fade":end.alpha=value
				"bias","tip":end[key]=value*0.01
				_:end[key]=value
			style[endpoint]=end
		_:style[key]=value
	save(s)

func gradient(s,key,which):
	var channel=key.trim_suffix("_gradient")
	host.edit_screen.strip.channel.select(int(channel=="stroke"))
	host.edit_screen.strip.stop_index=0
	var old=s.get(key)
	var tint=s.get(channel)
	if which==0:
		if old and old.stops:s.set(channel,old.stops.sample(0.5)*tint)
		s.set(key,null)
		return
	var paint=Paint.new()
	paint.kind=which-1
	paint.stops=old.stops.duplicate() if old and old.stops else Gradient.new()
	if not old:
		paint.stops.colors=PackedColorArray([tint if tint.a>0 else Color.BLACK,Color.BLACK if tint.get_luminance()>0.8 else Color.WHITE])
		s.set(channel,Color.WHITE)
	paint.start=Vector2(0,0.5) if which==1 else Vector2(0.5,0.5)
	paint.end=Vector2(1,0.5) if which==1 else paint.start
	var path=host.nodes.art.contour(target)
	if path.size()>1:
		var b=host.nodes.art.paint_bounds(path)
		if is_zero_approx(b.get_area()):
			paint.object_bounds=false
			paint.start=b.position if which==1 else b.get_center()
			paint.end=b.end if which==1 else paint.start
			paint.radius=maxf(0.001,b.size.length()*0.5)
	s.set(key,paint)

func collides(s,t):
	for pin in s.line_style.get("profile",[]):
		var d=absf(P.position(s,pin)-t)
		if pin.id!=selected and (d<0.00001 or (s.closed and d>P.Heat.count(s)-0.00001)):return true
	return false

func insert_marker(s,t):
	var map=P.prepare(s)
	var marker=P.new_pin(s,t,P.sample(map,t))
	if not s.line_style.has("profile"):s.line_style.profile=[]
	s.line_style.profile.append(marker)
	selected=marker.id
	return marker

func add_between():
	var s=editable_shape()
	if not s or s.line_style.has("preset"):return
	var lengths=P.lengths(s)
	var coords=[0.0,1.0]
	for pin in P.pins(s):coords.append(P.arc(lengths,P.position(s,pin))/lengths[-1])
	coords.sort()
	var best=-1.0
	var at=0.5
	for i in range(1,coords.size()):
		if coords[i]-coords[i-1]>best:
			best=coords[i]-coords[i-1]
			at=(coords[i]+coords[i-1])*0.5
	add_marker_at(at)

func add_marker_at(fraction):
	var s=editable_shape()
	if not s or s.line_style.has("preset"):return
	var lengths=P.lengths(s)
	var t=P.at_arc(lengths,lengths[-1]*fraction)
	for pin in P.pins(s):
		var delta=absf(P.position(s,pin)-t)
		if delta<0.0001 or (s.closed and delta>P.Heat.count(s)-0.0001):
			selected=pin.id
			refresh()
			host.redraw_atelier()
			return
	insert_marker(s,t)
	save(s)

func remove_marker():
	var s=editable_shape()
	if not s or s.line_style.has("preset"):return
	var controls=s.line_style.get("profile",[])
	var index=pin_index(controls)
	if index<0:return
	controls.remove_at(index)
	selected=""
	save(s)

func record():
	if not source() or not editable_shape():return
	feedback(host.line_keys.record(host.nodes.art,source()))
	refresh()

func refresh_library(s):
	var scene=EditorInterface.get_edited_scene_root()
	var choice=library_picker.selected
	var old=presets[choice].id if choice>=0 and choice<presets.size() else ""
	presets=scene.get_meta(PRESETS,[]) if scene else []
	library_picker.clear()
	for i in presets.size():
		library_picker.add_item(presets[i].title)
		if presets[i].id==old:library_picker.select(i)
	library_picker.disabled=presets.is_empty()
	fields.copy.disabled=presets.is_empty()
	fields.link.disabled=presets.is_empty()
	fields.detach.disabled=not s.line_style.has("preset")
	fields.publish.disabled=presets.is_empty() or s.line_style.has("preset") or s.line_style.get("profile",[]).is_empty() or host.line_keys.arm.button_pressed
	show_users()

func show_users():
	var i=library_picker.selected
	if i<0 or i>=presets.size():
		borrowers.text=L.pair("Сохранённых профилей пока нет.","No saved profiles in this scene.")
		return
	var names=PackedStringArray()
	for usage in uses(presets[i]):
		var s=usage.shape
		var name=str(usage.art.name)+" / "+(s.contour_name if s.contour_name!="" else s.svg_id)
		if usage.keyed:name+=" ◆"
		names.append(name)
	borrowers.text=(L.pair("Связи","Links")+" · "+str(names.size())+"\n"+", ".join(names)).strip_edges()

func uses(preset):
	var scene=EditorInterface.get_edited_scene_root()
	var result=[]
	if not scene:return result
	for art in [scene]+scene.find_children("*","Node2D",true,false):
		if not art is Art:continue
		for s in art.document.get("shapes",[]):
			var linked=s.line_style.get("preset")==preset
			var keyed=false
			for driver in art.parameters.values():
				for pose in driver.get("line_keys",{}).get(s.svg_id,{}).values():
					if pose.get("line_style",{}).get("preset")==preset:keyed=true
			if linked or keyed:result.append({"art":art,"shape":s,"keyed":keyed})
	return result

func compatible(s,preset):
	if not s.closed:return true
	var has_start=false
	var has_end=false
	for pin in preset.points:
		if pin.position<=P.EPS:has_start=true
		if pin.position>=1.0-P.EPS:has_end=true
	if has_start and has_end:
		feedback(L.pair("В замкнутой форме 0 и 100% совпадают. Оставь одну точку на шве.","A closed loop shares 0 and 100%. Keep only one control at the seam."))
		return false
	return true

func publish():
	var i=library_picker.selected
	var s=editable_shape()
	var scene=EditorInterface.get_edited_scene_root()
	if i<0 or i>=presets.size() or not s or not scene or host.line_keys.arm.button_pressed:return
	if s.line_style.has("preset") or s.line_style.get("profile",[]).is_empty():return
	var current_preset=presets[i]
	var updated=P.preset_from(s,current_preset.title)
	var art_nodes=[]
	for usage in uses(current_preset):
		if not compatible(usage.shape,updated):return
		if host.workspace.layers.protected(usage.art) or not host.picking.allowed(usage.art):
			feedback(L.pair("Среди связей есть скрытые или защищённые линии.","One or more linked paths are hidden or locked."))
			return
		if not usage.art in art_nodes:art_nodes.append(usage.art)
	var history=host.get_undo_redo()
	history.create_action(fields.publish.text,UndoRedo.MERGE_DISABLE,scene)
	for key in ["points","smooth"]:
		history.add_do_property(current_preset,key,updated.get(key))
		history.add_undo_property(current_preset,key,current_preset.get(key))
	for art in art_nodes:
		history.add_do_method(art,"queue_redraw")
		history.add_undo_method(art,"queue_redraw")
	history.commit_action()
	host.redraw_atelier()
	refresh()
	feedback(L.pair("Профиль обновлён","Profile updated")+" · "+current_preset.title)

func save_preset():
	var s=editable_shape()
	var scene=EditorInterface.get_edited_scene_root()
	if not s or not scene:return
	var title=library_name.text.strip_edges()
	if not title:
		feedback(L.pair("Введи имя пресета.","Enter a preset name."))
		return
	if P.pins(s).is_empty():
		feedback(L.pair("Добавь точку на графике.","Add a point to the profile first."))
		return
	var old=scene.get_meta(PRESETS,[])
	for item in old:
		if item.title==title:
			feedback(L.pair("Это имя уже занято.","This name is in use."))
			return
	var preset=P.preset_from(s,title)
	var history=host.get_undo_redo()
	history.create_action(L.pair("Сохранить профиль","Save profile"),UndoRedo.MERGE_DISABLE,scene)
	history.add_do_method(scene,"set_meta",PRESETS,old+[preset])
	history.add_undo_method(scene,"set_meta",PRESETS,old if scene.has_meta(PRESETS) else null)
	history.commit_action()
	refresh()
	library_picker.select(presets.size()-1)
	show_users()

func apply_preset(link:bool):
	var i=library_picker.selected
	if i<0 or i>=presets.size():return
	var s=editable_shape()
	if not s:return
	var preset=presets[i]
	if not compatible(s,preset):return
	var style=s.line_style
	style.smooth=preset.smooth
	style.erase("profile")
	style.erase("preset")
	if link:style.preset=preset
	else:style.profile=P.apply_preset(s,preset)
	selected=""
	save(s)

func detach():
	var s=editable_shape()
	if not s or not s.line_style.has("preset"):return
	s.line_style.profile=P.pins(s)
	s.line_style.smooth=s.line_style.preset.smooth
	s.line_style.erase("preset")
	save(s)

func enabled():
	return is_instance_valid(panel) and (canvas_mode or (panel.visible and section.selected==0)) and mode.button_pressed and not mode.disabled and source()!=null and not host.nodes.links.pending and not host.edit_screen.strip.handles.button_pressed

func geometry(s):
	var art=host.nodes.art
	var marks=[]
	var path=art.contour(target,marks)
	if path.size()<2 or path.size()!=marks.size():return {}
	path=P.fillet(s,path,marks)
	var xf=host.canvas_for(art)*s.matrix
	var orientation=1.0
	if art.preserve_stroke_width:
		var local=art.global_transform*s.matrix
		if absf(local.determinant())<0.000001:return {}
		path=local*path
		orientation=signf(local.determinant())
		xf=host.viewport_for(art)
	var screen=xf*path
	var handles=[]
	for pin in P.pins(s):
		var t=P.position(s,pin)
		if t<0:continue
		var j=clampi(marks.bsearch(t),1,marks.size()-1)
		var u=(t-marks[j-1])/maxf(0.00001,marks[j]-marks[j-1])
		var center=screen[j-1].lerp(screen[j],u)
		var normal=(path[j]-path[j-1]).normalized().orthogonal()*orientation
		var axis=xf.basis_xform(normal)*P.legacy_width(s,t)*0.5
		if axis.length_squared()<0.000001:axis=Vector2.UP
		var direction=axis.normalized()
		var left=center+direction*maxf(12*scale,axis.length()*pin.left)
		var right=center-direction*maxf(12*scale,axis.length()*pin.right)
		var alpha_handle=center+direction.orthogonal()*20*scale
		handles.append({"center":center,"l":left,"r":right,"a":alpha_handle,"alpha":pin.alpha,"axis":axis,"id":pin.id})
	return {"path":screen,"marks":marks,"handles":handles,"local_path":path,"xf":xf,"orientation":orientation}

func geometry_handle(s,geo,t,pin):
	var j=clampi(geo.marks.bsearch(t),1,geo.marks.size()-1)
	var u=clampf((t-geo.marks[j-1])/maxf(0.00001,geo.marks[j]-geo.marks[j-1]),0,1)
	var center=geo.path[j-1].lerp(geo.path[j],u)
	var normal=(geo.local_path[j]-geo.local_path[j-1]).normalized().orthogonal()*geo.orientation
	var axis=geo.xf.basis_xform(normal)*P.legacy_width(s,t)*0.5
	if axis.length_squared()<0.000001:axis=Vector2.UP
	var direction=axis.normalized()
	return {"center":center,"l":center+direction*maxf(12*scale,axis.length()*pin.x),"r":center-direction*maxf(12*scale,axis.length()*pin.y),"a":center+direction.orthogonal()*20*scale,"alpha":pin.z,"axis":axis,"t":t}

func closest_part(handle,point,radius):
	var part=""
	var best=radius
	for key in ["l","r","center","a"]:
		var d=point.distance_to(handle[key])
		if d<best:
			part=key
			best=d
	return part

# The ghost is anchored in material space, not in stale screen coordinates.
# A narrow stroke always has a visual grab target outside its actual edge.
func ghost_at(s,geo,point):
	if direct_hover.has("t") and direct_hover.get("shape")==source():
		var old=geometry_handle(s,geo,direct_hover.t,P.sample(P.prepare(s),direct_hover.t))
		var part=closest_part(old,point,8.5*scale)
		if part in ["l","r","a"]:return old
	var hit=pick(geo,point)
	if not hit or hit.distance>16*scale:return {}
	for handle in geo.handles:
		if closest_part(handle,point,8.5*scale)!="":return {}
	return geometry_handle(s,geo,hit.t,P.sample(P.prepare(s),hit.t))

func end_handles(s,geo):
	if s.closed:return []
	var lengths=P.lengths(s)
	var total=lengths[-1]
	var result=[]
	for side in ["start","end"]:
		var style=s.line_style.get(side,{})
		if style.get("cap","butt")!="taper" and not style.get("alpha",false):continue
		var distance=clampf(style.get("length",12.0),0.01,total)
		var t=P.at_arc(lengths,distance if side=="start" else total-distance)
		var h=geometry_handle(s,geo,t,Vector3.ONE)
		var tip_t=0.0 if side=="start" else float(s.curve.point_count-1)
		var tip_handle=geometry_handle(s,geo,tip_t,Vector3.ONE)
		var tip=float(style.get("tip",0.0 if style.get("cap","butt")=="taper" else 1.0))
		result.append({"side":side,"center":h.center,"tip":tip_handle.center,"width_handle":tip_handle.center+tip_handle.axis.normalized()*maxf(12*scale,absf(tip)*tip_handle.axis.length()),"axis":tip_handle.axis})
	return result

func corner_handle(s,geo):
	if corner_focus<0 or corner_focus>=s.curve.point_count:return {}
	if not s.closed and corner_focus in [0,s.curve.point_count-1]:return {}
	var center=geometry_handle(s,geo,float(corner_focus),Vector3.ONE).center
	var a=geometry_handle(s,geo,float(corner_focus)-0.02 if corner_focus>0 else float(s.curve.point_count)-0.02,Vector3.ONE).center
	var b=geometry_handle(s,geo,float(corner_focus)+0.02,Vector3.ONE).center
	var dir=((a-center).normalized()+(b-center).normalized()).normalized()
	if dir.is_zero_approx():dir=(b-a).normalized().orthogonal()
	if dir.is_zero_approx():dir=Vector2.UP
	var xf=geo.xf
	var local=xf.affine_inverse().basis_xform(dir) if absf(xf.determinant())>0.000001 else dir
	var unit=1.0/maxf(0.0001,local.length())
	var radius=float(s.line_style.get("corners",{}).get(s.point_ids[corner_focus],{}).get("radius",0.0))
	return {"center":center,"pos":center+dir*maxf(24*scale,radius*unit),"dir":dir,"unit":unit}

func draw_alpha(canvas,h):
	canvas.draw_line(h.center,h.a,Graph.Alpha,1.1*scale,true)
	canvas.draw_circle(h.a,4.0*scale,Graph.Alpha,true,-1,true)
	canvas.draw_string(canvas.get_theme_default_font(),h.a+Vector2(7,-4)*scale,"%d%%" % roundi(h.alpha*100),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(11*scale),Graph.Alpha)

func draw(canvas):
	if not enabled():return
	if target!=source():return
	var s=drag.edited if drag else host.line_keys.display(host.nodes.art,target)
	var geo=geometry(s)
	if not geo:return
	if canvas_mode:
		var corner=corner_handle(s,geo)
		if corner:
			canvas.draw_line(corner.center,corner.pos,Graph.Alpha,1.1*scale,true)
			canvas.draw_circle(corner.pos,6.0*scale,Graph.Alpha,false,1.6*scale,true)
			canvas.draw_string(canvas.get_theme_default_font(),corner.pos+Vector2(7,-6)*scale,L.pair("Радиус","Radius"),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(11*scale),Graph.Alpha)
		for mark in end_handles(s,geo):
			canvas.draw_line(mark.tip,mark.center,Graph.Alpha,1.4*scale,true)
			canvas.draw_circle(mark.center,5.5*scale,Graph.Alpha,true,-1,true)
			canvas.draw_string(canvas.get_theme_default_font(),mark.center+Vector2(7,-6)*scale,L.pair("Переход","Taper length"),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(11*scale),Graph.Alpha)
			canvas.draw_line(mark.tip,mark.width_handle,Graph.Right,1.4*scale,true)
			canvas.draw_circle(mark.width_handle,4.0*scale,Graph.Right,true,-1,true)
		if not drag and direct_hover.get("shape")==source() and direct_hover.has("t"):
			var ghost=geometry_handle(s,geo,direct_hover.t,P.sample(P.prepare(s),direct_hover.t))
			canvas.draw_line(ghost.l,ghost.r,Color(1,1,1,0.65),1.2*scale,true)
			draw_alpha(canvas,ghost)
			var node=context_node(s,geo,ghost.center)
			if node>=0:
				var caption=L.pair("ПКМ · Кончик","RMB · Cap") if not s.closed and node in [0,s.curve.point_count-1] else L.pair("ПКМ · Угол","RMB · Corner")
				canvas.draw_string(canvas.get_theme_default_font(),ghost.center+Vector2(6,18)*scale,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(11*scale),Color.WHITE)
			for pair in [[ghost.l,Graph.Left],[ghost.r,Graph.Right],[ghost.center,Color.WHITE]]:
				canvas.draw_circle(pair[0],4.5*scale,Color(pair[1],0.65),false,1.4*scale,true)
	for handle in geo.handles:
		var active=handle.id==selected
		if canvas_mode and active:draw_alpha(canvas,handle)
		var dark=Color("142331")
		canvas.draw_line(handle.l,handle.r,dark,3.0*scale,true)
		canvas.draw_line(handle.l,handle.r,Color.WHITE,1.1*scale,true)
		for pair in [[handle.l,Graph.Left],[handle.r,Graph.Right],[handle.center,Color.WHITE]]:
			canvas.draw_circle(pair[0],(6 if active else 5)*scale,dark,true,-1,true)
			canvas.draw_circle(pair[0],(4.5 if active else 3.2)*scale,pair[1],true,-1,true)

func pick(geo,position):
	var best=INF
	var found={}
	for j in range(1,geo.path.size()):
		var p=geo.path[j-1]
		var q=geo.path[j]
		var at=Geometry2D.get_closest_point_to_segment(position,p,q)
		var d=position.distance_to(at)
		if d<best:
			best=d
			var f=p.distance_to(at)/maxf(0.00001,p.distance_to(q))
			found={"t":lerpf(geo.marks[j-1],geo.marks[j],f),"distance":d}
	return found

func context_node(s,geo,pos):
	var best=12.0*scale
	var result=-1
	for i in s.curve.point_count:
		var center=geometry_handle(s,geo,float(i),Vector3.ONE).center
		var d=pos.distance_to(center)
		if d<best:
			best=d
			result=i
	return result

func show_edge_menu(s,index):
	if not is_instance_valid(edge_menu):
		edge_menu=PopupMenu.new()
		host.get_tree().root.add_child(edge_menu)
		edge_menu.id_pressed.connect(edge_command)
	edge_menu.clear()
	edge_context={"shape":source(),"index":index}
	if not s.closed and index in [0,s.curve.point_count-1]:
		edge_context.side="start" if index==0 else "end"
		var cap=s.line_style.get(edge_context.side,{}).get("cap","butt")
		for i in CAPS.size():
			edge_menu.add_radio_check_item([L.pair("Плоский","Butt"),L.pair("Квадратный","Square"),L.pair("Круглый","Round"),L.pair("Острый","Taper")][i],i)
			edge_menu.set_item_checked(edge_menu.item_count-1,cap==CAPS[i])
		edge_menu.add_check_item(L.pair("Прозрачный кончик","Fade tip"),4)
		edge_menu.set_item_checked(edge_menu.item_count-1,s.line_style.get(edge_context.side,{}).get("alpha",false))
	else:
		var current_corner=s.line_style.get("corners",{}).get(s.point_ids[index],{}).get("join","")
		for i in 4:
			edge_menu.add_radio_check_item([L.pair("Как у линии","Inherit join"),L.pair("Острый угол","Miter"),L.pair("Скошенный","Bevel"),L.pair("Круглый","Round")][i],10+i)
			edge_menu.set_item_checked(edge_menu.item_count-1,(10+i)==(10+1+JOINS.find(current_corner)))
		edge_menu.add_item(L.pair("Радиус: ручка на холсте","Radius: canvas handle"),14)
		edge_menu.add_item(L.pair("Радиус: изменить числом","Radius: edit value"),15)
	for pin in s.line_style.get("profile",[]):
		var t=P.position(s,pin)
		if absf(t-index)<0.00001 or (s.closed and index==0 and absf(t-s.curve.point_count)<0.00001):
			edge_context.pin=pin.id
			edge_menu.add_separator()
			edge_menu.add_item(L.pair("Убрать точку ширины / альфа","Remove width / alpha point"),20)
			break
	edge_menu.popup(Rect2i(Vector2i(host.get_tree().root.get_mouse_position()),Vector2i.ZERO))

func edge_command(id):
	if edge_context.get("shape")!=source() or source()==null:return
	var s=editable_shape()
	if not s:return
	var index=int(edge_context.index)
	if id==20 and edge_context.has("pin"):
		selected=edge_context.pin
		remove_marker()
		return
	if edge_context.has("side"):
		var side=edge_context.side
		var end=s.line_style.get(side,{})
		if id in [0,1,2,3]:
			end.cap=CAPS[id]
			end.erase("tip")
		elif id==4:end.alpha=not end.get("alpha",false)
		else:return
		s.line_style[side]=end
	elif id==14:
		corner_focus=index
		host.redraw_atelier()
		return
	elif id==15:
		open(index)
		return
	elif id>=10 and id<=13:
		if not s.line_style.has("corners"):s.line_style.corners={}
		var key=s.point_ids[index]
		var corner=s.line_style.corners.get(key,{})
		if id==10:corner.erase("join")
		else:corner.join=JOINS[id-11]
		if corner:s.line_style.corners[key]=corner
		else:s.line_style.corners.erase(key)
	else:return
	save(s)

func begin_end(event,s,geo):
	for mark in end_handles(s,geo):
		var part=""
		if event.position.distance_to(mark.center)<8*scale:part="taper_length"
		elif event.position.distance_to(mark.width_handle)<8*scale:part="tip_width"
		if part=="" or event.button_index!=MOUSE_BUTTON_LEFT:continue
		var end=s.line_style.get(mark.side,{})
		drag={"art":host.nodes.art,"original":target,"edited":s,"part":part,"press":event.position,"side":mark.side,"handle":mark,"initial":end.duplicate(true),"changed":false,"fresh":false,"geo":geo,"lengths":P.lengths(s)}
		return true
	return false

func begin(event):
	var s=editable_shape()
	if not s or s.line_style.has("preset"):return false
	var geo=geometry(s)
	if not geo:return false
	if canvas_mode:
		var corner=corner_handle(s,geo)
		if corner and event.button_index==MOUSE_BUTTON_LEFT and event.position.distance_to(corner.pos)<8*scale:
			var id=s.point_ids[corner_focus]
			var initial=s.line_style.get("corners",{}).get(id,{}).duplicate(true)
			drag={"art":host.nodes.art,"original":target,"edited":s,"part":"corner_radius","press":event.position,"id":id,"handle":corner,"initial":initial,"changed":false,"fresh":false}
			return true
		if event.button_index==MOUSE_BUTTON_RIGHT:
			var node=context_node(s,geo,event.position)
			if node>=0:
				show_edge_menu(s,node)
				return true
		elif begin_end(event,s,geo):return true
	var handle=null
	var part=""
	var best=8.5*scale
	for value in geo.handles:
		for key in (["center","l","r","a"] if canvas_mode and value.id==selected else ["center","l","r"]):
			var distance=event.position.distance_to(value[key])
			if distance<best:
				handle=value
				part=key
				best=distance
	if event.button_index==MOUSE_BUTTON_RIGHT:
		if not handle:return false
		selected=handle.id
		remove_marker()
		return true
	var fresh=handle==null
	if fresh:
		var hit=pick(geo,event.position)
		var ghost=ghost_at(s,geo,event.position) if canvas_mode else {}
		var ghost_part=closest_part(ghost,event.position,8.5*scale) if ghost else ""
		if not hit or (hit.distance>12*scale and ghost_part==""):return false
		insert_marker(s,ghost.t if ghost_part in ["l","r","a"] else hit.t)
		handle=geometry(s).handles[-1]
		part=ghost_part if ghost_part in ["l","r","a"] else "size"
	var switch_pin=selected!=handle.id
	selected=handle.id
	var pin=s.line_style.profile[pin_index(s.line_style.profile)]
	drag={"art":host.nodes.art,"original":target,"edited":s,"pin":pin,"initial":pin.duplicate(),"part":part,"press":event.position,"handle":handle,"changed":fresh,"fresh":fresh,"geo":geo}
	if part=="center":drag.lengths=P.lengths(s)
	if fresh or switch_pin:refresh_width(s,s.line_style)
	if fresh:preview()
	return true

func preview():
	drag.edited.set_meta(&"_line_width_draft",true)
	drag.art.pen_preview=drag.edited
	drag.art.queue_redraw()
	# Only mirror the draft values. Emitting value_changed would create
	# separate edits, and rebuilding the full list on every motion is costly.
	if drag.part=="corner_radius":
		show_value("radius",drag.edited.line_style.corners.get(drag.id,{}).get("radius",0.0))
		host.redraw_atelier()
		return
	if drag.part in ["taper_length","tip_width"]:
		var end=drag.edited.line_style.get(drag.side,{})
		show_value("length",end.get("length",12.0))
		show_value("tip",100*end.get("tip",0.0))
		host.redraw_atelier()
		return
	for key in ["left","right","alpha"]:show_value(key,100*drag.pin[key])
	if drag.part=="center":
		var pos=100*P.arc(drag.lengths,P.position(drag.edited,drag.pin))/drag.lengths[-1]
		show_value("position",pos)
		var i=marker_list.selected
		if i>=0:marker_list.set_item_text(i,marker_title(i,pos))
	graph.shape=drag.edited
	graph.selected=selected
	graph.queue_redraw()
	host.redraw_atelier()

func update_drag(event):
	if drag.part=="corner_radius":
		var corner=drag.initial.duplicate(true)
		var delta=event.position-drag.press
		var radius=clampf(float(corner.get("radius",0.0))+delta.dot(drag.handle.dir)/maxf(0.0001,drag.handle.unit),0.0,100000.0)
		if radius>0:corner.radius=radius
		else:corner.erase("radius")
		if not drag.edited.line_style.has("corners"):drag.edited.line_style.corners={}
		if corner:drag.edited.line_style.corners[drag.id]=corner
		else:drag.edited.line_style.corners.erase(drag.id)
		drag.changed=corner!=drag.initial
		preview()
		return
	if drag.part in ["taper_length","tip_width"]:
		var end=drag.initial.duplicate(true)
		var delta=event.position-drag.press
		if drag.part=="taper_length":
			var hit=pick(drag.geo,event.position)
			if not hit:return
			var distance=P.arc(drag.lengths,hit.t)
			end.length=clampf(distance if drag.side=="start" else drag.lengths[-1]-distance,0.01,drag.lengths[-1])
		else:
			var axis=drag.handle.axis
			end.tip=clampf(float(drag.initial.get("tip",0.0 if drag.initial.get("cap","butt")=="taper" else 1.0))+delta.dot(axis)/maxf(0.0001,axis.length_squared()),0.0,64.0)
		drag.edited.line_style[drag.side]=end
		drag.changed=end!=drag.initial
		preview()
		return
	if event.position.distance_to(drag.press)<0.5:
		if drag.changed and drag.pin!=drag.initial:
			drag.pin.assign(drag.initial)
			drag.changed=drag.fresh
			preview()
		return
	var delta=event.position-drag.press
	var pin=drag.pin
	var axis=drag.handle.axis
	if event.shift_pressed or drag.part=="a":
		pin.alpha=clampf(drag.initial.alpha-delta.y/(100*scale),0,1)
	elif drag.part=="center":
		var hit=pick(drag.geo,event.position)
		if not hit or collides(drag.edited,hit.t):return
		P.place(drag.edited,pin,hit.t)
	else:
		var amount=delta.dot(axis)/maxf(0.0001,axis.length_squared())
		var left=drag.part=="l" or (drag.part=="size" and amount>=0)
		var factor=(drag.initial.left+amount if left else drag.initial.right-amount)
		if left or not event.alt_pressed:pin.left=clampf(factor,0,64)
		if not left or not event.alt_pressed:pin.right=clampf(factor,0,64)
	drag.changed=true
	preview()

func cancel():
	if drag.is_empty():return
	if is_instance_valid(drag.art) and drag.art.pen_preview==drag.edited:
		drag.art.pen_preview=null
		drag.art.queue_redraw()
	drag={}
	if is_instance_valid(host):
		host.redraw_atelier()
		refresh.call_deferred()

func input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if drag and (e.keycode==KEY_ESCAPE or (e.is_command_or_control_pressed() and e.keycode in [KEY_Z,KEY_Y])):
			cancel()
			return true
		if canvas_mode and not drag and e.keycode==KEY_ESCAPE:
			close_canvas()
			return true
		if not drag and e.get_modifiers_mask()==0 and (e.keycode==KEY_W or e.physical_keycode==KEY_W):
			if panel.visible:hide()
			else:open()
			return true
	if drag:
		if source()!=drag.original or not enabled() or host.workspace.layers.protected(drag.art):
			cancel()
			return true
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT:
			cancel()
			return true
		if e is InputEventMouseMotion:
			if not e.button_mask&MOUSE_BUTTON_MASK_LEFT:cancel()
			else:update_drag(e)
		elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			update_drag(e)
			var changes=drag
			cancel()
			if changes.changed:save(changes.edited)
			else:refresh()
		return true
	if not enabled() or host.nodes.drag:return false
	if canvas_mode and e is InputEventMouseMotion:
		var displayed=host.line_keys.display(host.nodes.art,source())
		var geo=geometry(displayed)
		var ghost=ghost_at(displayed,geo,e.position) if geo else {}
		var next_hover={"shape":source(),"t":ghost.t} if ghost else {}
		if next_hover!=direct_hover:
			direct_hover=next_hover
			host.redraw_atelier()
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		return begin(e)
	return false
