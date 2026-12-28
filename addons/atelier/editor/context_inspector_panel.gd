@tool
extends VBoxContainer
const L10n = preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const Giz=preload("gizmos.gd")

var controller
var art
var state={}
var title:=Label.new()
var path_label:=Label.new()
var note:=Label.new()
var point_box:=VBoxContainer.new()
var style_box:=VBoxContainer.new()
var coords:Array[SpinBox]=[]
var point_apply:=Button.new()
var sharp:=Button.new()
const HexField = preload("hex_field.gd")
var fill_hex = HexField.new()
var stroke_hex = HexField.new()
var fill:=ColorPickerButton.new()
var stroke:=ColorPickerButton.new()
var width:SpinBox
var style_apply:=Button.new()
var effects_button:=Button.new()
var message:=Label.new()
var assignments=VBoxContainer.new()
var expand_links=Button.new()
var link_rows=[]
var contribution=Label.new()
const FX=preload("../runtime/effects.gd")

func setup(owner,object):
	controller=owner
	art=object
	name="AtelierContext"
	title.text=L10n.t("Atelier · Основа рисунка")
	add_child(title)
	path_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(path_label)
	expand_links.toggle_mode=true
	expand_links.toggled.connect(func(on):assignments.visible=on)
	add_child(expand_links)
	add_child(assignments)
	assignments.hide()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	contribution.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	contribution.modulate=Giz.OK
	add_child(contribution)
	add_child(note)
	add_child(point_box)
	for label in [L10n.t("Позиция X"),L10n.t("Позиция Y"),L10n.t("Вход X"),L10n.t("Вход Y"),L10n.t("Выход X"),L10n.t("Выход Y")]:
		var spin=number_field(point_box,label,-1000000,1000000,0.01)
		coords.append(spin)
	sharp.text=L10n.t("Убрать обе ручки")
	sharp.tooltip_text=L10n.t("Острый узел. Запись после «Применить узел».")
	sharp.pressed.connect(func():
		for i in range(2,6):coords[i].value=0)
	point_box.add_child(sharp)
	point_apply.text=L10n.t("Применить узел")
	point_apply.pressed.connect(apply_point)
	point_box.add_child(point_apply)
	add_child(style_box)
	labelled(style_box,L10n.t("Заливка"),fill)
	labelled(style_box,L10n.t("Штрих"),stroke)
	fill.get_parent().add_child(fill_hex)
	stroke.get_parent().add_child(stroke_hex)
	fill_hex.setup(fill, L10n.t("Заливка"), apply_style)
	stroke_hex.setup(stroke, L10n.t("Штрих"), apply_style)
	width=number_field(style_box,L10n.t("Толщина"),0,256,0.1)
	width.allow_greater=false
	for button in [fill,stroke]:
		button.get_popup().about_to_popup.connect(begin_color)
		button.color_changed.connect(preview_color)
		button.popup_closed.connect(end_color)
	style_apply.text=L10n.t("Применить оформление")
	style_apply.pressed.connect(apply_style)
	style_box.add_child(style_apply)
	effects_button.text=L10n.t("Влияния…")
	effects_button.tooltip_text=L10n.t("Открыть существующую диагностику связей, сеток и деформаторов.")
	effects_button.pressed.connect(func():if is_instance_valid(controller):controller.effects(art))
	add_child(effects_button)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	disable()

func labelled(parent,label,control):
	var row=HBoxContainer.new()
	var name_label=Label.new()
	name_label.text=label
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)

func number_field(parent,label,minimum,maximum,step_value):
	var spin=SpinBox.new()
	spin.min_value=minimum
	spin.max_value=maximum
	spin.step=step_value
	spin.allow_greater=true
	spin.allow_lesser=minimum<0
	labelled(parent,label,spin)
	return spin

func disable():
	hide()
	point_apply.disabled=true
	style_apply.disabled=true
	effects_button.disabled=true

func refresh(c):
	visible=is_instance_valid(controller) and controller.alive and controller.host.edit_screen.active
	if not visible:return
	var identity_changed=state.get("token",[])!=c.token or state.get("shape")!=c.shape or state.get("values",[])!=c.values or state.get("reason")!=c.reason or state.get("style_reason")!=c.style_reason
	state=c
	path_label.text=L10n.t("Контур · ")+controller.host.pen.contour_caption(c.shape) if c.shape else c.get("summary_title", L10n.t("Нет выбранной кривой"))
	path_label.tooltip_text=c.shape.svg_id if c.shape else ""
	note.text=c.reason if c.reason!="" else (L10n.t("Координаты в системе пути; ручки — смещения от узла. Запись после «Применить».") if c.point>=0 else L10n.t("Выберите узел на холсте для его координат."))
	refresh_links(c)
	var n=controller.host.nodes
	var posing=n.in_pose() and n.art==art
	title.text=L10n.t("Atelier · Основа рисунка")
	if posing:
		title.text="Atelier · "+(L10n.t("Ключ в позе") if n.pose.mode==2 else L10n.t("Основа в позе"))
		expand_links.hide()
		assignments.hide()
		if c.shape:
			var token=n.pose.token
			var x=n.pose.value(art,token)
			var times=art.parameters.get(token,{}).get("tracks",{}).get(c.shape.svg_id,{}).keys()
			times.sort()
			var src=Param.find_source(art.figure,token)
			if src is Param.Shared:
				x=src.value
				times=times.map(src.display_value)
			note.text=n.pose.source_name(art,token)+" · "+str(x)+L10n.t("\nКлючи · ")+str(times)+"\n"+(L10n.t("Изменится только ключ текущей позы") if n.pose.mode==2 else L10n.t("Изменится основа во всех позах"))
			if n.pose.mode==n.pose.CORRECTION:
				title.text="Atelier · "+n.pose.Correction.title()
				var state_now=n.pose.Correction.capture(art,c.shape)
				note.text=n.pose.Correction.describe(art,state_now.axes)+"\n"
				var why=n.pose.reason(n,c.shape)
				note.text+=why if why!="" else L10n.pair("Потяните узел или ручку. Запишется поправка сочетания, основа и ключи останутся прежними.","Drag a point or handle to correct this combination. Base and individual keys stay intact.")
			if c.point>=0:
				var pos=n.pose.geometry(n,c.shape).anchors.get(c.point)
				if pos!=null:note.text+=L10n.t("\nУзел в позе · ")+str((n.matrix().affine_inverse()*pos).snapped(Vector2(0.1,0.1)))
	else:assignments.visible=expand_links.visible and expand_links.button_pressed
	point_box.visible=not posing and c.point>=0
	style_box.visible=not posing and c.shape!=null
	effects_button.disabled=not c.effects
	var editable=c.reason.is_empty()
	var style_editable=editable and c.style_reason.is_empty()
	if editable and not c.style_reason.is_empty():note.text+="\n"+c.style_reason
	point_apply.disabled=not editable
	sharp.disabled=not editable
	style_apply.disabled=not style_editable
	style_apply.tooltip_text=c.style_reason if not c.style_reason.is_empty() else c.reason
	var shape=c.shape
	fill.disabled=not style_editable or shape==null or not shape.closed
	stroke.disabled=not style_editable
	fill_hex.editable=not fill.disabled
	stroke_hex.editable=not stroke.disabled
	width.editable=style_editable
	for spin in coords:spin.editable=editable
	if identity_changed:
		message.text=""
		if shape:
			fill.color=shape.fill
			stroke.color=shape.stroke
			fill_hex.sync_color()
			stroke_hex.sync_color()
			width.set_value_no_signal(shape.width)
			if c.point>=0:
				for i in 3:
					var v:Vector2=c.values[i+4]
					coords[i*2].set_value_no_signal(v.x)
					coords[i*2+1].set_value_no_signal(v.y)
	# If selection changes while a spin has an uncommitted text edit, reset
	# that text as well; do not apply it to the new target.
		if shape:
			for spin in coords+[width]:
				spin.get_line_edit().text=str(spin.value)

func apply_point():
	var next=[]
	for i in 3:next.append(Vector2(coords[i*2].value,coords[i*2+1].value))
	if is_instance_valid(controller):message.text=controller.commit(art,state,next,"point")

var color_session={}

func begin_color():
	if not is_instance_valid(controller) or style_apply.disabled:return
	var pen=controller.host.pen
	if pen.style_owner()!=art or pen.style_target()!=state.shape:return
	pen.begin_preview()
	color_session=pen.preview

func preview_color(_color):
	if not is_instance_valid(controller) or style_apply.disabled:return
	var pen=controller.host.pen
	if not color_session or not is_same(pen.preview,color_session):
		apply_style()
		return
	var s=color_session.shape
	if s.closed:s.fill=fill.color
	s.stroke=stroke.color
	art.pen_preview=s
	art.queue_redraw()
	controller.host.redraw_atelier()

func end_color():
	if not is_instance_valid(controller) or not color_session:return
	var pen=controller.host.pen
	if is_same(color_session,pen.preview):
		pen.finish_preview(false)
		apply_style()
	color_session={}

func apply_style():
	if is_instance_valid(controller):message.text=controller.commit(art,state,[fill.color,stroke.color,width.value],"style")

func refresh_links(c):
	var n=controller.host.nodes
	var local=controller.host.edit_screen.mode=="nodes" and n.art==art
	var pts=n.points_selected() if local else []
	var edges=n.edges if local else []
	if edges:
		path_label.text+=L10n.t("  ·  Сегменты ")+", ".join(edges.map(func(i):return str(i+1)))
		note.text=L10n.t("Shift · набор   Ctrl · убрать   Shift+Alt · диапазон   Двойной щелчок · вставить узел")
	elif pts:
		path_label.text+=L10n.t("  ·  Узел ")+str(c.point+1) if pts.size()==1 else L10n.t("  ·  Узлов %d")%pts.size()
		if pts.size()>1:note.text=L10n.t("Координаты относятся к активному узлу №%d.")%(c.point+1)
	contribution.hide()
	if local and c.shape and c.point>=0 and not n.drag:
		var solution=FX.solve(art,c.shape,c.point)
		var trace=[]
		for entry in solution.trace:
			trace.append(str(entry[0])+" · "+(L10n.t("ограничено") if entry[2] else "Δ "+str(entry[1].snapped(Vector2(0.1,0.1)))))
		if solution.warning!="":trace.append(solution.warning)
		if trace:
			contribution.text=L10n.t("До Warp · ")+" / ".join(trace)
			contribution.show()
	var rows=[]
	if c.shape and local:
		for row in Giz.assignments(art,c.shape):
			if Giz.match_selection(row,pts,edges):rows.append(row)
	expand_links.visible=c.shape!=null and local
	expand_links.text=L10n.t("Назначения · %d")%rows.size()
	expand_links.disabled=not rows
	if rows==link_rows:return
	n.hover_link=[]
	link_rows=rows
	for child in assignments.get_children():
		assignments.remove_child(child)
		child.queue_free()
	for row in rows:
		var b=Button.new()
		b.text=("! " if row[4] else "○ " if not row[3] else "● ")+row[0]
		b.clip_text=true
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color",Giz.BAD if row[4] else Giz.LINK if row[3] else Giz.IDLE)
		b.tooltip_text=b.text+" · "+(L10n.t("Проверить") if row[4] else L10n.t("Назначено") if row[3] else L10n.t("Выключено"))+L10n.t("\nНажмите для закрепления подсветки")
		b.mouse_entered.connect(func():show_link(row,false))
		b.mouse_exited.connect(func():show_link([],false))
		b.pressed.connect(func():show_link(row,true))
		assignments.add_child(b)
		if row[5]>=0 and row[1] and row[1][0]==art and row[0].contains("A →"):
			var edit=Button.new()
			edit.text=L10n.t("Править стык…")
			edit.pressed.connect(func():edit_join(row))
			assignments.add_child(edit)

func show_link(row,pin):
	if not is_instance_valid(controller) or not controller.alive:return
	var n=controller.host.nodes
	if n.art!=art or (row and row not in link_rows):return
	if pin:n.focus_link=[] if n.focus_link==row else row
	else:n.hover_link=row
	controller.host.edit_screen.canvas.queue_redraw()

func edit_join(row):
	if not is_instance_valid(controller) or not controller.alive:return
	var h=controller.host
	var c=controller.context(art)
	if c.reason!="" or c.shape!=state.shape or row not in Giz.assignments(art,c.shape):return
	h.edit_screen.choose("joins")
	var j=h.joins
	if j.art==art and j.is_visible_in_tree() and j.rules.item_count>row[5]+1:
		j.rules.select(row[5]+1)
		j.choose(row[5]+1)
