@tool
extends HBoxContainer
const L=preload("localization.gd")
const C=preload("contour.gd")
const Paint=preload("../runtime/svg_paint.gd")
const PREF="atelier_canvas"
var screen
var pen
var width_policy=OptionButton.new()
var canvas
var bg=ColorPickerButton.new()
enum Paper { WHITE, CHECKER, GODOT, CUSTOM }
var backdrop:=Button.new()
var paper_mode:=Paper.WHITE
var checker:=TextureRect.new()
var grid:=Button.new()
var grid_snap:=Button.new()
var step=SpinBox.new()
var channel=OptionButton.new()
# Bucket and open strokes may temporarily constrain paint channels. Keep the
# artist's explicit choice separate so closing a path restores it.
var channel_intent:=0
var forced_channel:=-1
var colors=[]
var tiles=GridContainer.new()
var kind=OptionButton.new()
var bar=HBoxContainer.new()
var ramp=TextureRect.new()
var stops=OptionButton.new()
var stop_color=ColorPickerButton.new()
var location=SpinBox.new()
var falloff=OptionButton.new()
var sigma=SpinBox.new()
var opacity=SpinBox.new()
var add_stop:Button
var remove_stop:Button
var handles=Button.new()
var drag={}
var cached=[]
var last=[]
var stop_index=0
var layers=OptionButton.new()

func setup(w):
	screen=w
	canvas=w.canvas
	pen=w.host.pen
	var settings=EditorInterface.get_editor_settings()
	canvas.paper=settings.get_project_metadata(PREF,"paper",Color.WHITE)
	canvas.show_grid=settings.get_project_metadata(PREF,"grid",false)
	canvas.spacing=clampi(settings.get_project_metadata(PREF,"step",32),1,1000)
	var paper = screen.toolbar_view.paper
	var menu=MenuButton.new()
	menu.text=L.pair("Холст","Canvas")
	menu.tooltip_text=L.pair("Фон только в редакторе","Editor background only")
	paper.add_child(menu)
	var popup=menu.get_popup()
	for label in [L.pair("Белый","White"),L.pair("Серый","Gray"),L.pair("Тёмный","Dark")]:popup.add_item(label)
	popup.index_pressed.connect(func(k):set_paper([Color.WHITE,Color("a6a8af"),Color("232a35"),bg.color][k]))
	paper.add_child(bg)
	bg.custom_minimum_size.x=32
	bg.edit_alpha=false
	bg.color=canvas.paper
	bg.tooltip_text=menu.tooltip_text
	bg.color_changed.connect(set_paper)
	popup.add_item(L.pair("Сохранённый цвет","Saved color"))
	var tabs=canvas.ruler_button.get_parent()
	tabs.add_child(backdrop)
	tabs.move_child(backdrop,canvas.ruler_button.get_index()+1)
	backdrop.focus_mode=FOCUS_NONE
	backdrop.tooltip_text=L.pair("Фон редактора · Белый → Шахматка → Без фона (Godot)","Editor background · White → Checkerboard → Godot")
	backdrop.pressed.connect(func():_show_paper((paper_mode+1)%3 if paper_mode!=Paper.CUSTOM else Paper.WHITE))
	var paper_tile:=Image.create(24,24,false,Image.FORMAT_RGB8)
	paper_tile.fill(Color("f4f4f4"))
	for offset in [0,12]:paper_tile.fill_rect(Rect2i(offset,offset,12,12),Color("dcdcdc"))
	checker.texture=ImageTexture.create_from_image(paper_tile)
	checker.stretch_mode=TextureRect.STRETCH_TILE
	checker.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	checker.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	checker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	checker.show_behind_parent=true
	canvas.add_child(checker)
	checker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fallback:=Paper.WHITE if bg.color==Color.WHITE else Paper.CUSTOM
	_show_paper(settings.get_project_metadata(PREF,"paper_mode",fallback),false)
	for toggle in [grid,grid_snap]:
		toggle.toggle_mode=true
		toggle.focus_mode=FOCUS_NONE
		tabs.add_child(toggle)
	tabs.move_child(grid,backdrop.get_index()+1)
	tabs.move_child(grid_snap,grid.get_index()+1)
	grid_snap.text=L.pair("К сетке","Grid Snap")
	grid_snap.tooltip_text=L.pair("Привязка опоры рамки при переносе · шаг в «Ещё»","Snap frame pivot when moving · step in More")
	canvas.grid_snap=settings.get_project_metadata(PREF,"grid_snap",false)
	grid_snap.button_pressed=canvas.grid_snap
	grid_snap.toggled.connect(func(on):
		canvas.grid_snap=on
		step.visible=on or canvas.show_grid
		settings.set_project_metadata(PREF,"grid_snap",on))
	grid.text=L.pair("Сетка","Grid")
	grid.tooltip_text=L.pair("Показать сетку независимо от привязки","Show grid independently of snapping")
	grid.button_pressed=canvas.show_grid
	grid.toggled.connect(func(on):
		canvas.show_grid=on
		step.visible=on or canvas.grid_snap
		settings.set_project_metadata(PREF,"grid",on)
		canvas.queue_redraw())
	paper.add_child(step)
	step.min_value=1
	step.max_value=1000
	step.value=canvas.spacing
	step.visible=canvas.show_grid or canvas.grid_snap
	step.tooltip_text=L.pair("Интервал сетки","Grid spacing")
	step.value_changed.connect(func(v):
		canvas.spacing=int(v)
		settings.set_project_metadata(PREF,"step",int(v))
		canvas.queue_redraw())
	paper.add_child(VSeparator.new())
	layers.fit_to_longest_item=false
	layers.custom_minimum_size.x=126
	layers.tooltip_text=L.t("Слои")
	layers.item_selected.connect(func(i):
		var n=instance_from_id(layers.get_item_metadata(i)) if i>0 else null
		if n and not screen.gesture_active() and screen.host.picking.allowed(n):
			screen.choose("pick")
			screen.host.focus(n)
			screen.refresh())
	layers.get_popup().about_to_popup.connect(refresh_layers)
	paper.add_child(layers)
	paper.add_child(VSeparator.new())
	screen.toolbar_view.fields.add_child(channel)
	channel.add_item(L.t("Заливка"))
	channel.add_item(L.t("Штрих"))
	channel.allow_reselect=true
	channel.tooltip_text=L.pair("Канал палитры и пипетки с Shift. Обычная пипетка берёт заливку или штрих по месту щелчка.","Palette and Shift-eyedropper channel. A plain sample follows the clicked fill or stroke.")
	channel.item_selected.connect(_choose_channel)
	screen.toolbar_view.fields.add_child(kind)
	width_policy.add_item(L.pair("Масштабировать штрих","Scale stroke"))
	width_policy.add_item(L.pair("Сохранять толщину","Preserve width"))
	width_policy.tooltip_text=L.pair("Толщина всех контуров рисунка при трансформации. Масштаб холста не влияет на выбор.","All strokes in this drawing. Preserve width uses scene units, independent of canvas zoom.")
	width_policy.item_selected.connect(func(i):
		var owner=pen.style_owner()
		if owner and not width_policy.disabled:
			screen.host.change(owner,"preserve_stroke_width",owner.preserve_stroke_width,i==1,width_policy.get_item_text(i))
			canvas.queue_redraw()
			sync())
	add_child(width_policy)
	add_child(tiles)
	tiles.add_theme_constant_override("h_separation",2)
	tiles.add_theme_constant_override("v_separation",2)
	screen.resized.connect(resize_palette)
	resize_palette()
	for value in ["12161f","414857","929aa7","d2d6dd","ffffff","ce3548","ff724b","ffae38","ffdd55","b2db51","38a364","2ec4b6","33b6e5","3478df","484db6","8b53ca","ca4ca9","f883aa","965339","dfac85"]:
		var tile=Button.new()
		var color=Color(value)
		tile.custom_minimum_size=Vector2(21,22)*EditorInterface.get_editor_scale()
		tile.focus_mode=Control.FOCUS_NONE
		tile.tooltip_text="#"+value.to_upper()+L.pair(" · Shift — обводка"," · Shift for stroke")
		tile.accessibility_name=tile.tooltip_text
		for state in ["normal","hover","pressed","disabled"]:
			var box=StyleBoxFlat.new()
			box.bg_color=color
			box.border_color=Color.WHITE if color.get_luminance()<0.45 else Color.BLACK
			if state in ["hover","pressed"]:box.set_border_width_all(2)
			tile.add_theme_stylebox_override(state,box)
		tile.pressed.connect(func():swatch(color))
		colors.append(tile)
		tiles.add_child(tile)
	# Keep the swatches first at narrow widths.
	move_child(tiles,0)
	resize_palette()
	for text in [L.pair("Цвет","Solid"),L.pair("Линейный","Linear"),L.pair("Радиальный","Radial")]:kind.add_item(text)
	kind.tooltip_text=L.pair("Геометрия заливки или штриха","Fill or stroke geometry")
	kind.allow_reselect=true
	kind.item_selected.connect(change_kind)
	screen.context_row(bar)
	bar.add_child(falloff)
	falloff.fit_to_longest_item=false
	falloff.custom_minimum_size.x=116*EditorInterface.get_editor_scale()
	for text in [L.pair("Равномерно","Linear fade"),L.pair("Плавно","Smooth"),L.pair("По Гауссу","Gaussian")]:falloff.add_item(text)
	falloff.tooltip_text=L.pair("Переход цвета и альфа-канала между соседними точками","Color and alpha transition between adjacent stops")
	falloff.item_selected.connect(func(i):change_profile("falloff",i))
	bar.add_child(sigma)
	sigma.min_value=10
	sigma.prefix="σ"
	sigma.tooltip_text=L.pair("Ширина спада в процентах от расстояния между точками. Меньше — быстрее.","Gaussian width as a percentage of the stop interval. Smaller fades faster.")
	sigma.value_changed.connect(func(v):change_profile("sigma",v*0.01))
	bar.add_child(ramp)
	ramp.custom_minimum_size.x=115*EditorInterface.get_editor_scale()
	ramp.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bar.add_child(stops)
	stops.fit_to_longest_item=false
	stops.custom_minimum_size.x=96*EditorInterface.get_editor_scale()
	stops.item_selected.connect(func(i):stop_index=i;sync())
	bar.add_child(stop_color)
	stop_color.custom_minimum_size.x=42*EditorInterface.get_editor_scale()
	stop_color.tooltip_text=L.pair("Цвет и непрозрачность точки","Stop color and opacity")
	stop_color.get_popup().about_to_popup.connect(start_preview)
	stop_color.color_changed.connect(func(color):
		if not pen.preview:return
		var g=paint(pen.preview.shape)
		var source=paint(pen.preview.source)
		if not g or not source or g==source:return
		# Native RGB sliders return all four channels rounded to bytes.
		# Keep the original precision for components the picker did not move.
		var original=source.stops.get_color(stop_index)
		var bytes=Color.hex(original.to_rgba32())
		for i in 4:
			if color[i]==bytes[i]:color[i]=original[i]
		g.stops.set_color(stop_index,color)
		opacity.set_value_no_signal(100*color.a)
		ramp.texture.gradient=g.ramp()
		show_draft())
	stop_color.popup_closed.connect(commit_preview)
	bar.add_child(opacity)
	opacity.prefix="α"
	opacity.tooltip_text=L.pair("Непрозрачность точки. Цвет сохраняется.","Stop opacity. Keeps the stop RGB.")
	opacity.value_changed.connect(func(v):change_stop(2,v*0.01))
	bar.add_child(location)
	location.prefix=L.pair("Поз.","Pos.")
	location.tooltip_text=L.pair("Положение точки между началом и концом градиента","Stop position along the gradient")
	for field in [sigma,opacity,location]:
		field.max_value=100
		field.suffix="%"
		field.step=0.1 if field!=sigma else 1.0
		field.custom_minimum_size.x=(115 if field==opacity else (130 if field==location else 98))*EditorInterface.get_editor_scale()
	location.value_changed.connect(func(v):change_stop(0,v*0.01))
	add_stop=screen.button(bar,"+",func():change_stop(1))
	add_stop.tooltip_text=L.pair("Добавить точку в самый длинный интервал","Add a stop in the widest interval")
	remove_stop=screen.button(bar,"−",func():change_stop(-1))
	remove_stop.tooltip_text=L.pair("Удалить выбранную точку","Remove the selected stop")
	handles.text=L.pair("Ручки","Handles")
	handles.toggle_mode=true
	handles.tooltip_text=L.pair("Тяните начало и конец. Для фокуса в центре удерживайте Alt.","Drag endpoints. Alt-drag a centered radial focus.")
	handles.toggled.connect(func(on):
		if not on:cancel()
		canvas.queue_redraw())
	bar.add_child(handles)
	bar.hide()

func resize_palette():
	var scale=EditorInterface.get_editor_scale()
	var compact=screen.size.x<1050*scale
	tiles.columns=10 if compact else 20
	for tile in colors:tile.custom_minimum_size=Vector2(17,16)*scale if compact else Vector2(21,27)*scale

func set_paper(color):
	bg.color=Color(color,1)
	EditorInterface.get_editor_settings().set_project_metadata(PREF,"paper",bg.color)
	_show_paper(Paper.WHITE if bg.color==Color.WHITE else Paper.CUSTOM)

func _show_paper(mode:int,save:=true):
	paper_mode=clampi(mode,Paper.WHITE,Paper.CUSTOM)
	backdrop.text=[L.pair("Белый","White"),L.pair("Шахматка","Checkerboard"),"Godot",L.pair("Свой цвет","Custom")][paper_mode]
	checker.visible=paper_mode==Paper.CHECKER
	canvas.paint_paper=paper_mode==Paper.WHITE or paper_mode==Paper.CUSTOM
	# Only contrast guides need a reference color when the editor shows through.
	canvas.paper=bg.color if paper_mode==Paper.CUSTOM else Color.WHITE
	if paper_mode==Paper.GODOT:canvas.paper=EditorInterface.get_base_control().get_theme_color("base_color","Editor")
	if save:EditorInterface.get_editor_settings().set_project_metadata(PREF,"paper_mode",paper_mode)
	canvas.queue_redraw()

func _choose_channel(index:int):
	channel_intent=index
	stop_index=0
	sync()
	if screen.color_tools.sampling:screen.refresh()
	if bar.visible:reveal_gradient()

func reveal_gradient():
	# Wait for the optional sigma field and tint captions to take their space.
	var scroll=screen.toolbar_view.scroll
	var before=scroll.scroll_horizontal
	await screen.get_tree().process_frame
	if not bar.is_visible_in_tree():return
	# Leave room for the entire Handles button in either locale. At narrow
	# widths keep the preview legible and let the existing row scroll.
	var scale=EditorInterface.get_editor_scale()
	var fixed=handles.get_global_rect().end.x-channel.global_position.x-ramp.size.x
	ramp.custom_minimum_size.x=clampf(floorf(scroll.size.x-fixed),80*scale,180*scale)
	if scroll.scroll_horizontal==before:scroll.scroll_horizontal=int(channel.position.x)

func paint(s):
	return (s.fill_gradient if channel.selected==0 else s.stroke_gradient) if s else null

func swatch(color):
	var index=1 if Input.is_key_pressed(KEY_SHIFT) else channel.selected
	var field=pen.fill if index==0 else pen.stroke
	if field.disabled:return
	if index!=channel.selected:
		channel.select(index)
		sync()
	if paint(pen.style_target()):
		change_kind(0,color)
		return
	field.color=color
	field.color_changed.emit(color)

func refresh_layers():
	var entries=[]
	if is_instance_valid(canvas.scene):
		for n in screen.host.picking.artwork():entries.append([n.get_instance_id(),str(n.name)])
	if entries!=last or layers.item_count==0:
		last=entries
		layers.clear()
		layers.add_item(L.t("Слои"))
		for row in entries:
			layers.add_item(row[1])
			layers.set_item_metadata(layers.item_count-1,row[0])
	select_current()

func select_current():
	layers.select(0)
	var owner=pen.style_owner()
	if is_instance_valid(owner):
		for i in last.size():
			if last[i][0]==owner.get_instance_id():layers.select(i+1)

func sync():
	if not visible:
		handles.button_pressed=false
		bar.hide()
		channel.hide()
		kind.hide()
		return
	var owner=pen.style_owner()
	var shape=pen.style_target()
	if not layers.item_count or (owner and not [owner.get_instance_id(),str(owner.name)] in last):refresh_layers()
	else:select_current()
	layers.disabled=screen.locked or screen.gesture_active()
	# Also accept existing callers that select the option programmatically.
	if forced_channel<0 or channel.selected!=forced_channel:channel_intent=channel.selected
	var bucket=screen.color_tools.active=="bucket"
	var stroke_only=pen.stroke_only(shape)
	var caption=pen.stroke_caption()
	if channel.get_item_text(1)!=caption:channel.set_item_text(1,caption)
	forced_channel=int(screen.color_tools.stroke_bucket) if bucket else (1 if stroke_only else -1)
	channel.visible=screen.style_slot.visible or screen.color_tools.sampling
	channel.disabled=screen.mode=="pencil" or bucket
	channel.set_item_disabled(0,not bucket and stroke_only)
	channel.select(forced_channel if forced_channel>=0 else channel_intent)
	var disabled=not screen.style_slot.visible or not pen.style_row.visible or (pen.fill.disabled if channel.selected==0 else pen.stroke.disabled)
	for tile in colors:tile.disabled=disabled
	width_policy.visible=shape!=null and channel.selected==1
	width_policy.disabled=disabled or not owner or screen.gesture_active()
	if width_policy.visible and owner:width_policy.select(int(owner.preserve_stroke_width))
	kind.visible=screen.style_slot.visible and shape!=null
	kind.disabled=disabled or not shape
	var g=paint(shape)
	kind.select(1+g.kind if g else 0)
	bar.visible=visible and not kind.disabled and g!=null and g.stops!=null and g.stops.get_point_count()>0
	bar.get_parent().visible=bar.visible
	if not bar.visible:
		handles.button_pressed=false
		return
	if drag and (owner!=drag.owner or shape!=drag.source):cancel()
	if drag or pen.preview:return
	var signature=[g,stop_index,g.signature()]
	if cached==signature:return
	cached=signature
	var texture=GradientTexture1D.new()
	texture.gradient=g.ramp()
	falloff.select(g.falloff)
	sigma.visible=g.falloff==Paint.Falloff.Mode.GAUSSIAN
	sigma.set_value_no_signal(100*g.sigma)
	ramp.texture=texture
	stops.clear()
	for i in g.stops.get_point_count():stops.add_item("%s %d"%[L.pair("Точка","Stop"),i+1])
	stop_index=clampi(stop_index,0,stops.item_count-1)
	stops.select(stop_index)
	remove_stop.disabled=stops.item_count<=2
	stop_color.color=g.stops.get_color(stop_index)
	opacity.set_value_no_signal(100*stop_color.color.a)
	location.set_value_no_signal(100*g.stops.get_offset(stop_index))

func change_kind(k,color=null):
	var s=pen.style_target()
	if not s or kind.disabled or pen.preview:return
	var current=paint(s)
	if color==null and k==(1+current.kind if current else 0):
		if current:
			handles.button_pressed=true
			reveal_gradient()
		return
	var next=C.copy_shape(s)
	set_kind(next,"fill" if channel.selected==0 else "stroke",k,pen.style_owner(),s,color)
	pen._save_style(s,next)
	sync()
	handles.button_pressed=k!=0
	if k!=0:reveal_gradient()

# Both the top row and the line panel edit a private copy of the selected
# channel. An imported transform, spread and nonlinear ramp survive conversion.
func set_kind(s,field,k,owner,source,color=null):
	var old=s.get(field+"_gradient")
	var tint=s.get(field)
	if k==0:
		if color==null:color=old.sample(0.5)*tint if old and old.stops else tint
		s.set(field,color)
		s.set(field+"_gradient",null)
		return
	if old and old.kind==k-1:return
	var g=old.duplicate(true) if old else Paint.new()
	if not g.stops:
		g.stops=Gradient.new()
		g.stops.colors=PackedColorArray([Color(tint,1.0) if tint.a>0 else Color.BLACK,Color.BLACK if tint.get_luminance()>0.8 and tint.a>0 else Color.WHITE])
		s.set(field,Color(Color.WHITE,tint.a) if tint.a>0 else Color.WHITE)
	var center=Vector2(0.5,0.5)
	var axis=Vector2.RIGHT
	var path=owner.contour(source)
	if path.size()>1:
		var bounds=owner.paint_bounds(path)
		# A horizontal or vertical open stroke has a singular object box.
		if is_zero_approx(bounds.get_area()):
			if is_zero_approx(bounds.size.x):axis=Vector2.DOWN
			if not old:
				g.object_bounds=false
				center=bounds.get_center()
				g.radius=maxf(0.001,bounds.size.length()*0.5)
	if old:
		center=old.start
		if old.kind==Paint.Kind.LINEAR:
			center=old.start.lerp(old.end,0.5)
			g.radius=maxf(0.001,old.start.distance_to(old.end)*0.5)
	g.kind=k-1
	g.start=center-axis*g.radius if k==1 else center
	g.end=center+axis*g.radius if k==1 else center
	s.set(field+"_gradient",g)

func change_profile(field,value):
	var s=pen.style_target()
	var old=paint(s)
	if kind.disabled or pen.preview or not old or old.get(field)==value:return
	var next=C.copy_shape(s)
	var g=old.duplicate(true)
	g.set(field,value)
	next.set("fill_gradient" if channel.selected==0 else "stroke_gradient",g)
	pen._save_style(s,next)
	sync()
	if field=="falloff":reveal_gradient()

func change_stop(op,value=0.0):
	var s=pen.style_target()
	if kind.disabled or pen.preview or not paint(s):return
	var next=C.copy_shape(s)
	var g=paint(s).duplicate(true)
	var gradient=g.stops
	if op==1:
		var pos=0.5
		var gap=0.0
		if gradient.get_point_count()==1:stop_index=int(gradient.get_offset(0)<pos)
		for i in gradient.get_point_count()-1:
			var d=gradient.get_offset(i+1)-gradient.get_offset(i)
			if d>gap:
				gap=d
				pos=gradient.get_offset(i)+d*0.5
				stop_index=i+1
		gradient.add_point(pos,g.sample(pos))
	elif op==2:
		var color=gradient.get_color(stop_index)
		if is_equal_approx(color.a,value):return
		color.a=value
		gradient.set_color(stop_index,color)
	elif op==-1:
		if gradient.get_point_count()<=2:return
		gradient.remove_point(stop_index)
	else:
		var lo=gradient.get_offset(stop_index-1) if stop_index>0 else 0.0
		var hi=gradient.get_offset(stop_index+1) if stop_index+1<gradient.get_point_count() else 1.0
		var position_value=clampf(value,lo,hi)
		if is_equal_approx(gradient.get_offset(stop_index),position_value):
			location.set_value_no_signal(100*gradient.get_offset(stop_index))
			return
		gradient.set_offset(stop_index,position_value)
	next.set("fill_gradient" if channel.selected==0 else "stroke_gradient",g)
	pen._save_style(s,next)
	sync()

func start_preview():
	pen.begin_preview()
	if not pen.preview:return
	var g=paint(pen.preview.source)
	if g:pen.preview.shape.set("fill_gradient" if channel.selected==0 else "stroke_gradient",g.duplicate(true))

func show_draft():
	pen.preview.owner.pen_preview=pen.preview.shape
	pen.preview.owner.queue_redraw()
	screen.host.redraw_atelier()

func commit_preview():
	var state=pen.preview
	if not state:return
	var valid=state.owner==pen.style_owner() and state.source==pen.style_target() and state.owner.pen_preview==state.shape
	pen.finish_preview(false)
	cached=[]
	# ColorPickerButton can emit the original color when dismissed with Esc.
	var original=paint(state.source)
	var draft=paint(state.shape)
	var changed=original and draft and original.signature()!=draft.signature()
	if valid and changed and screen.host.workspace.layers.guard("fill"):
		pen._save_style(state.source,state.shape)
	sync()

func cancel():
	if drag:
		drag={}
		pen.finish_preview(false)
	canvas.queue_redraw()

func geometry():
	if not handles.button_pressed or not bar.visible:return {}
	var s=pen.style_target()
	var owner=pen.style_owner()
	if drag:s=pen.preview.get("shape")
	var g=paint(s)
	if not owner or not g:return {}
	var xf=screen.host.canvas_for(owner)*s.matrix
	if g.object_bounds:
		var path=owner.contour(s)
		if path.size()<2:return {}
		var b=owner.paint_bounds(path)
		xf=xf*Transform2D(Vector2(b.size.x,0),Vector2(0,b.size.y),b.position)
	xf=xf*g.transform
	if absf(xf.determinant())<0.00000001:return {}
	var pts=[xf*g.start,xf*g.end]
	if g.kind==1:pts.append(xf*(g.start+Vector2.RIGHT*g.radius))
	return {"xf":xf,"pts":pts}

func draw_handles():
	var geo=geometry()
	if not geo:return
	for i in range(1,geo.pts.size()):
		canvas.draw_line(geo.pts[0],geo.pts[i],Color.BLACK,3,true)
		canvas.draw_line(geo.pts[0],geo.pts[i],Color.WHITE,1,true)
	for i in geo.pts.size():
		canvas.draw_circle(geo.pts[i],7-i,Color.BLACK)
		canvas.draw_circle(geo.pts[i],5-i,[Color.WHITE,Color.ORANGE,Color.CYAN][i])

func input(event):
	if drag:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			cancel()
			return true
		if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed):
			if not pen.preview or drag.owner!=pen.style_owner() or drag.source!=pen.style_target() or (event is InputEventMouseMotion and not event.button_mask&MOUSE_BUTTON_MASK_LEFT):
				cancel()
				return true
			var g=paint(pen.preview.shape)
			var p=drag.inverse*event.position+drag.offset
			if drag.index==0:
				if g.kind==1:g.end+=p-g.start
				g.start=p
			elif drag.index==1:g.end=p
			else:g.radius=maxf(0.0001,p.distance_to(g.start))
			if event.position.distance_to(drag.press)>1:show_draft()
			if event is InputEventMouseButton:
				drag={}
				commit_preview()
			return true
		return event is InputEventMouseButton
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return false
	var geo=geometry()
	if not geo:return false
	for i in geo.pts.size():
		if geo.pts[i].distance_to(event.position)>10 or (i==0 and event.alt_pressed):continue
		start_preview()
		if not pen.preview:return false
		var inv=geo.xf.affine_inverse()
		drag={"source":pen.preview.source,"owner":pen.preview.owner,"inverse":inv,"index":i,"offset":inv.basis_xform(geo.pts[i]-event.position),"press":event.position}
		return true
	return false
