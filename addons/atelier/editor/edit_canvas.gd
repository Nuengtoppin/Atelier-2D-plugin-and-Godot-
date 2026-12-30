@tool
extends Control
const L10n = preload("localization.gd")

const Giz=preload("gizmos.gd")
const LayerStack = preload("layer_stack.gd")
const SceneLink=preload("scene_link.gd")
## Editor-only viewport. It draws the actual scene's Art through render_to();
## no copy of an editable document, bone, shape, or solver lives here.
const Art=preload("../runtime/art.gd")

# CanvasItem draw commands accept shape-local coordinates. This adapter adds
# the independent view and actual Art world transform to the existing renderer.
const Sink=preload("../runtime/screen_renderer.gd")

var host
var screen
var scene:Node
var mirrored:=false
var zoom=1.0
var offset=Vector2.ZERO
var pan_button: MouseButton = MOUSE_BUTTON_NONE
var panning: bool:
	get: return pan_button != MOUSE_BUTTON_NONE
var space_down=false
var last_pointer=Vector2.ZERO
# Only a tool press latches the view. Hand-tool pans do not own a tool gesture.
var held := false
var press_camera=Transform2D.IDENTITY
var routing=false
var paper=Color.WHITE
var paint_paper:=true
var show_grid=false
var grid_snap:=false
var spacing=32
var guides={"frame":true,"rulers":true,"axes":false,"safe":false,"shade":false,"camera":false}
var view_menu=MenuButton.new()
var ruler_button := Button.new()
var ruler_origin := Vector2.ZERO
var ruler_cursor := CURSOR_ARROW
var ruler_px := 11
var ruler_gutter := 22.0
const FRAME_KEY=&"atelier_document_frame"
var frame_options=ConfirmationDialog.new()
var frame_fields=[]
var frame_scene
var inherited_frame=CheckBox.new()

func document_rect():
	if is_instance_valid(scene):
		var custom=scene.get_meta(FRAME_KEY,Rect2())
		if custom is Rect2 and custom.is_finite() and custom.has_area():return custom
		var extent=scene.get_meta("atelier_document_size",scene.get_meta("animate_stage",Vector2.ZERO))
		if extent is Vector2 and extent.is_finite() and extent.x>0 and extent.y>0:return Rect2(Vector2.ZERO,extent)
	return stage_rect()

func configure_frame():
	if not is_instance_valid(scene) or screen.gesture_active():return
	frame_scene=scene
	var rect=document_rect()
	inherited_frame.button_pressed=not scene.has_meta(FRAME_KEY)
	for i in frame_fields.size():
		frame_fields[i].editable=not inherited_frame.button_pressed
		frame_fields[i].value=[rect.position.x,rect.position.y,rect.size.x,rect.size.y][i]
	frame_options.popup_centered()

func save_frame():
	if not is_instance_valid(scene) or scene!=frame_scene or scene!=EditorInterface.get_edited_scene_root():return
	var old=scene.get_meta(FRAME_KEY) if scene.has_meta(FRAME_KEY) else null
	var value=null if inherited_frame.button_pressed else Rect2(frame_fields[0].value,frame_fields[1].value,frame_fields[2].value,frame_fields[3].value)
	if old==value:return
	var history=host.get_undo_redo()
	history.create_action(frame_options.title,UndoRedo.MERGE_DISABLE,scene)
	history.add_do_method(scene,"set_meta",FRAME_KEY,value)
	history.add_undo_method(scene,"set_meta",FRAME_KEY,old)
	history.add_do_method(self,"queue_redraw")
	history.add_undo_method(self,"queue_redraw")
	history.commit_action()


func stage_rect():
	var width=ProjectSettings.get_setting("display/window/size/viewport_width",960)
	var height=ProjectSettings.get_setting("display/window/size/viewport_height",640)
	return Rect2(Vector2.ZERO,Vector2(width,height))

func camera_outline():
	if not is_instance_valid(scene):return PackedVector2Array()
	var current=scene.get_viewport().get_camera_2d()
	if not current or not scene.is_ancestor_of(current):
		current=null
		for node in scene.find_children("*","Camera2D",true,false):
			if node.enabled:
				if current:return PackedVector2Array()
				current=node
	if not current or current.zoom.x==0 or current.zoom.y==0:return PackedVector2Array()
	var half=stage_rect().size*0.5/current.zoom
	var center=current.global_position+current.offset
	var xf=Transform2D(0.0 if current.ignore_rotation else current.global_rotation,center)
	var start=Vector2.ZERO if current.anchor_mode==Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT else -half
	return xf*PackedVector2Array([start,start+Vector2(2*half.x,0),start+2*half,start+Vector2(0,2*half.y),start])

func setup_view(parent):
	parent.add_child(view_menu)
	ruler_button.text = L10n.pair("Линейка", "Ruler")
	ruler_button.accessibility_name = L10n.pair("Режим линейки", "Ruler Mode")
	ruler_button.tooltip_text = L10n.pair(
		"Линейка (R) · тяните ЛКМ для измерения\nОтпустите ЛКМ или нажмите ПКМ, чтобы убрать замер. Esc — выйти.",
		"Ruler Mode (R) · drag with LMB to measure\nRelease LMB or right-click to clear. Esc to exit.")
	ruler_button.toggle_mode = true
	ruler_button.focus_mode = FOCUS_NONE
	ruler_button.toggled.connect(_ruler_toggled)
	parent.add_child(ruler_button)
	var base := EditorInterface.get_base_control()
	if base.has_theme_icon("Ruler", "EditorIcons"):
		ruler_button.icon = base.get_theme_icon("Ruler", "EditorIcons")
		ruler_button.text = ""
	_sync_ruler_size()
	EditorInterface.get_editor_settings().settings_changed.connect(_sync_ruler_size)
	view_menu.text=L10n.pair("Вид","View")
	var menu=view_menu.get_popup()
	menu.hide_on_checkable_item_selection=false
	var labels=[L10n.pair("Рамка сцены","Scene frame"),L10n.pair("Линейки (px)","Rulers (px)"),L10n.pair("Оси","Axes"),L10n.pair("Безопасная зона 90%","90% safe area"),L10n.pair("Затемнить снаружи","Shade outside"),L10n.pair("Рамка Camera2D (статическая)","Camera2D bounds (static)")]
	var settings=EditorInterface.get_editor_settings()
	for i in labels.size():
		var key=guides.keys()[i]
		guides[key]=settings.get_project_metadata("atelier_canvas",key,guides[key])
		menu.add_check_item(labels[i],i)
		menu.set_item_checked(i,guides[key])
	menu.add_check_item(L10n.pair("Зеркальный вид по горизонтали","Mirror canvas horizontally"),16)
	menu.add_separator()
	menu.add_item(L10n.pair("Вписать рисунки (F)","Fit artwork (F)"),10)
	menu.add_item(L10n.pair("Вписать сцену","Fit scene"),11)
	menu.add_item(L10n.pair("Вписать выделение","Fit selection"),12)
	menu.add_item(L10n.pair("Вписать документ","Fit document"),13)
	menu.add_item(L10n.pair("Рамка документа…","Document frame…"),14)
	menu.add_separator()
	menu.add_check_item(L10n.pair("Холст без доков","Distraction-free canvas"),15)
	menu.about_to_popup.connect(func():menu.set_item_checked(menu.get_item_index(15),EditorInterface.distraction_free_mode))
	menu.id_pressed.connect(view_command)
	parent.add_child(frame_options)
	frame_options.title=L10n.pair("Рамка документа","Document frame")
	var box=VBoxContainer.new()
	frame_options.add_child(box)
	inherited_frame.text=L10n.pair("Использовать размер источника или проекта","Use source or project dimensions")
	box.add_child(inherited_frame)
	var grid=GridContainer.new()
	grid.columns=2
	box.add_child(grid)
	for title in ["X","Y","W","H"]:
		var field=SpinBox.new()
		field.prefix=title
		field.min_value=1 if title in ["W","H"] else -1000000
		field.max_value=1000000
		field.step=0.1
		field.custom_minimum_size.x=165*EditorInterface.get_editor_scale()
		grid.add_child(field)
		frame_fields.append(field)
	inherited_frame.toggled.connect(func(on):
		for field in frame_fields:field.editable=not on)
	var note=Label.new()
	note.text=L10n.pair("Бирюзовая рамка хранится в сцене. Размер игры и экспорт не меняются.","The teal guide is saved in the scene. Game size and export stay unchanged.")
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	frame_options.confirmed.connect(save_frame)

func view_command(id):
	if id<guides.size():
		var key=guides.keys()[id]
		guides[key]=not guides[key]
		view_menu.get_popup().set_item_checked(id,guides[key])
		EditorInterface.get_editor_settings().set_project_metadata("atelier_canvas",key,guides[key])
		queue_redraw()
	elif not screen.gesture_active():
		if id==16 and not held and not panning:
			mirrored=not mirrored
			var popup=view_menu.get_popup()
			popup.set_item_checked(popup.get_item_index(id),mirrored)
			queue_redraw()
		if id==10:fit()
		if id==11:fit_rect(stage_rect())
		if id==13:fit_rect(document_rect())
		if id==14:configure_frame()
		if id==15:EditorInterface.distraction_free_mode=not EditorInterface.distraction_free_mode
		if id==12:
			var box=null
			for n in host.picking.roots:
				if not is_instance_valid(n):continue
				var rect=host.frame.bounds(n,true)
				if rect:box=rect if box==null else box.merge(rect)
			if box:fit_rect(box)

func draw_guides(contrast):
	var rect=camera()*stage_rect()
	var ink=Color(contrast,0.55)
	if guides.shade:
		var a=rect.position.clamp(Vector2.ZERO,size)
		var b=rect.end.clamp(Vector2.ZERO,size)
		for part in [Rect2(0,0,size.x,a.y),Rect2(0,b.y,size.x,size.y-b.y),Rect2(0,a.y,a.x,b.y-a.y),Rect2(b.x,a.y,size.x-b.x,b.y-a.y)]:
			if part.has_area():draw_rect(part,Color(0,0,0,0.12))
	if guides.frame:
		draw_rect(rect,ink,false,1)
		var document=document_rect()
		if document!=stage_rect():draw_rect(camera()*document,Color("008779"),false,1.5)
	if guides.safe:draw_rect(Rect2(rect.position+rect.size*0.05,rect.size*0.9),Color("a036a3cf"),false,1)
	if guides.axes:
		draw_dashed_line(Vector2(camera().origin.x,0),Vector2(camera().origin.x,size.y),ink,1,5)
		draw_dashed_line(Vector2(0,offset.y),Vector2(size.x,offset.y),ink,1,5)
	var font=get_theme_default_font()
	var px=roundi(11*EditorInterface.get_editor_scale())
	if guides.camera:
		var outline=camera_outline()
		if outline.size()>0:draw_polyline(camera()*outline,Color("f79029"),1.5,true)
		else:draw_string(font,Vector2(52,65),L10n.pair("Нет однозначной Camera2D","No unambiguous Camera2D"),HORIZONTAL_ALIGNMENT_LEFT,-1,px,contrast)

# The same inset bounds every ruler, pointer hit and mirrored camera.
# Reference: Godot 4.7.2, CanvasItemEditor::_draw_rulers / _draw_ruler_tool.
func _sync_ruler_size():
	var width := float(EditorInterface.get_editor_settings().get_setting("editors/2d/ruler_width"))
	var base := EditorInterface.get_base_control()
	ruler_px = maxi(8, int(base.get_theme_font_size("rulers_size", "EditorFonts") * width / 15.0))
	ruler_gutter = maxf(ceilf(width * EditorInterface.get_editor_scale()), 2.0 * ruler_px)
	queue_redraw()

func drawable_rect() -> Rect2:
	var start := Vector2.ONE * ruler_gutter if guides.rulers else Vector2.ZERO
	return Rect2(start, (size - start).max(Vector2.ZERO))

func draw_rulers():
	if not screen or not screen.active:
		return
	if ruler_button.button_pressed and held:
		_draw_measurement()
	if not guides.rulers:
		return
	var base := EditorInterface.get_base_control()
	var bg := base.get_theme_color("ruler_color", "Editor")
	var color := base.get_theme_color("font_color", "Editor")
	var ink := color.lerp(bg, 0.5)
	var font := base.get_theme_font("rulers", "EditorFonts")
	var line := maxf(1.0, roundf(EditorInterface.get_editor_scale()))
	var baseline := font.get_ascent(ruler_px) + line
	var inset := drawable_rect().position.x
	var view := camera()
	var unit := 100.0
	if show_grid and spacing > 0:
		unit = spacing
		while unit * zoom < inset * 50.0 / 15.0:
			unit *= 2.0
	else:
		var factor := 2.0
		while unit * zoom > inset * 100.0 / 15.0:
			unit /= factor
			factor = 10.0 / factor
		factor = 5.0
		while unit * zoom < inset * 60.0 / 15.0:
			unit *= factor
			factor = 10.0 / factor
	for axis in 2:
		var strip := Vector2(size.x, inset) if axis == 0 else Vector2(inset, size.y)
		ruler_overlay.draw_rect(Rect2(Vector2.ZERO, strip), bg)
		var origin := view.origin[axis]
		var step := view[axis][axis] * unit / 10.0
		var a := (inset - origin) / step
		var b := (size[axis] - origin) / step
		for i in range(ceili(minf(a, b)), floori(maxf(a, b)) + 1):
			var at := roundf(origin + i * step)
			var mark := Vector2(at, inset) if axis == 0 else Vector2(inset, at)
			var depth := 1.0 if i % 10 == 0 else (0.67 if i % 5 == 0 else 0.25)
			var direction := Vector2.DOWN if axis == 0 else Vector2.RIGHT
			ruler_overlay.draw_line(mark, mark - direction * inset * depth, ink, line)
			if i % 10 != 0:
				continue
			var label := str(roundi(i * unit / 10.0))
			var anchor := Vector2(at + 2, baseline) if axis == 0 else Vector2(baseline, at - 2)
			# Reflect tick positions, never glyphs. Text runs bottom to top at the left.
			ruler_overlay.draw_set_transform(anchor, 0.0 if axis == 0 else -PI / 2.0)
			ruler_overlay.draw_string(font, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, ruler_px, color)
			ruler_overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
	ruler_overlay.draw_rect(Rect2(Vector2.ZERO, Vector2.ONE * inset), ink)

func _measure_label(text: String, center: Vector2, px: int, color: Color):
	var font := EditorInterface.get_base_control().get_theme_font("bold", "EditorFonts")
	var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var area := drawable_rect().grow(-4.0)
	var pos := (center - extent / 2.0).clamp(area.position, (area.end - extent).max(area.position))
	var origin := (pos + Vector2(0, font.get_ascent(px))).round()
	ruler_overlay.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(3, roundi(px * 0.25)), Color.BLACK)
	ruler_overlay.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _measure_delta() -> Vector2:
	return camera().affine_inverse() * last_pointer - ruler_origin

func _draw_measurement():
	var scale_ui := EditorInterface.get_editor_scale()
	var px := roundi(15 * scale_ui)
	var accent := EditorInterface.get_base_control().get_theme_color("accent_color", "Editor")
	var a := camera() * ruler_origin
	var b: Vector2 = last_pointer
	var delta := _measure_delta()
	var d := b - a
	var middle := (a + b) / 2.0
	var pad := 1.5 * px
	ruler_overlay.draw_circle(a, 4 * scale_ui, accent, true, -1.0, true)
	if delta.is_zero_approx():
		_measure_label("X %.1f   Y %.1f" % [ruler_origin.x, ruler_origin.y], a - Vector2(0, pad), px, Color.WHITE)
		return
	var angle := rad_to_deg(delta.abs().angle())
	var corner := Vector2(a.x, b.y)
	if absf(d.x) > 0.5 and absf(d.y) > 0.5:
		var legs := PackedVector2Array([a, corner, b])
		ruler_overlay.draw_polyline(legs, Color(accent, 0.65), scale_ui, true)
		for point in [a, b]:
			var side: Vector2 = corner - point
			var diagonal: Vector2 = middle - point
			var radius := minf(50 * scale_ui, minf(d.length() * 0.1, side.length()))
			var start := side.angle()
			ruler_overlay.draw_arc(point, radius, start, start + side.angle_to(diagonal), 12, accent, 2 * scale_ui, true)
	ruler_overlay.draw_line(a, b, accent, 3 * scale_ui, true)
	# Keep short and axis-aligned measurements readable at any zoom.
	if absf(d.x) < 12 * px or absf(d.y) < 7 * px:
		var pos := Vector2(middle.x, minf(a.y, b.y) - 2 * pad)
		if pos.y < drawable_rect().position.y + px:
			pos.y = maxf(a.y, b.y) + pad
			if pos.y + pad + px > size.y:
				pos = middle + Vector2(7 * px if middle.x < size.x / 2.0 else -7 * px, -0.5 * pad)
		pos.y = minf(pos.y, size.y - 2.5 * px)
		_measure_label("%.1f px   %.1f°" % [delta.length(), angle], pos, px, Color.WHITE)
		_measure_label("ΔX %.1f   ΔY %.1f" % [delta.x, delta.y], pos + Vector2(0, pad), px, Color.WHITE)
		return
	var side := d.sign() * pad
	_measure_label("%.1f px" % delta.length(), middle - Vector2(0, side.y), px, Color.WHITE)
	_measure_label("ΔX %.1f px" % delta.x, Vector2(middle.x, b.y + side.y), px, Color.WHITE)
	_measure_label("ΔY %.1f px" % delta.y, Vector2(a.x - 3 * side.x, middle.y), px, Color.WHITE)
	_measure_label("%.1f°" % (90.0 - angle), a - Vector2(0, side.y), px, Color.WHITE)
	_measure_label("%.1f°" % angle, b + Vector2(0, side.y), px, Color.WHITE)

var last_pan=Vector2.ZERO
var last_stamp=[]
var poll=0.0
var draw_pass=0
var rendered_ids=[]
var observed=[]
var area_trace_overlay=Node2D.new()
var ruler_overlay=Node2D.new()
var redraw_trace_only=false

func setup(plugin,owner_screen):
	host=plugin
	screen=owner_screen
	mouse_exited.connect(func():
		if is_instance_valid(host):host.nodes.clear_hover()
		queue_redraw())
	area_trace_overlay.draw.connect(draw_area_trace)
	add_child(area_trace_overlay)
	ruler_overlay.draw.connect(draw_rulers)
	add_child(ruler_overlay)
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_ALL
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	custom_minimum_size=Vector2(260,220)
	resized.connect(queue_redraw)
	focus_exited.connect(cancel_interaction)
	set_process(false)

func camera()->Transform2D:
	# Gesture solvers cache their inverse at press time. Only input uses
	# that coordinate system. Painting always uses the live view.
	if routing:return press_camera
	# Keep the unmirrored offset for view persistence and native 2D.
	var view=Transform2D(Vector2(zoom,0),Vector2(0,zoom),offset)
	if mirrored:
		view.x.x=-zoom
		view.origin.x=2*drawable_rect().get_center().x-offset.x
	return view

func gesture_view():
	return camera()*press_camera.affine_inverse() if held and not ruler_button.button_pressed else Transform2D.IDENTITY

func visible_art():
	var list=[]
	if not is_instance_valid(scene):return list
	var all=scene.find_children("*","Node2D",true,false)
	all.push_front(scene)
	for n in all:
		if n is Art and n.is_visible_in_tree() and (n==scene or n.owner==scene or SceneLink.root(n,scene)!=null):list.append(n)
	# Reverse painter's order of the existing hit test, but also draw locked
	# layers. Locks are authoring restrictions, not a visibility operation.
	LayerStack.sort_front_first(list, LayerStack.paint_depth)
	list.reverse()
	return list

func tint_for(art):
	var result=art.self_modulate
	var n=art
	while n is CanvasItem:
		result*=n.modulate
		if n==scene:break
		n=n.get_parent()
	return result

func sync_scene(next):
	if scene==next:
		queue_redraw()
		return
	cancel_interaction()
	scene=next
	last_stamp=[]
	queue_redraw()
	# First fit waits for scene and canvas readiness in EditScreen.

func set_active(on):
	set_process(on)
	if not on:
		cancel_interaction()
		observe([])
	else:
		last_stamp=[]
		queue_redraw()

func observe(items):
	for a in observed:
		if is_instance_valid(a) and not items.has(a) and a.draw.is_connected(source_drawn):a.draw.disconnect(source_drawn)
	for a in items:
		if not observed.has(a) and not a.draw.is_connected(source_drawn):a.draw.connect(source_drawn)
	observed=items

func source_drawn():
	if screen.active:queue_redraw()

# Scope is editor presentation only. Never feed this tint to exported artwork,
# hit testing or the scene's saved modulate. Outside geometry stays as context
# and the active rig/seam overlay continues to show its actual anchors.
func focus_tint_for(art):
	var tint=tint_for(art)
	if host.picking.canvas_scene==scene and host.picking.valid(host.picking.scope):
		var linked=SceneLink.root(art,scene)
		if not host.picking.inside(linked if linked else art):tint.a*=0.35
	return tint

func _view_stamp(items: Array) -> Array:
	var stamp := [camera_outline()] if guides.camera else []
	for art in items:
		stamp.append([
			art.get_instance_id(), art.motion_version, art.global_transform,
			focus_tint_for(art), art.preview_layer, art.smoothing_enabled()
		])
	return stamp

# The editor may not render the native canvas while this tab is active.
# Independently notice real document/pose revisions and transforms, without
# repeatedly tessellating a static unchanged scene.
func _process(delta):
	if not screen.active:return
	if screen.mode=="fx" and host.influences.soft.grab.button_pressed:
		var subject=host.influences.art
		if is_instance_valid(subject) and subject.bodies.values().any(func(body):return not body.sleeping):queue_redraw()
	poll+=delta
	if poll<0.08:return
	poll=0.0
	host.workspace.desk.refresh_pins()
	var items=visible_art()
	var stamp := _view_stamp(items)
	if stamp!=last_stamp:
		last_stamp=stamp
		if screen.mode=="nodes" and not host.nodes.drag:
			host.context_inspector.schedule()
			if screen.corrections.visible:screen.corrections.sync()
		queue_redraw()
	observe(items)

func fit(reserve=0.0):
	if not screen.active or not is_instance_valid(scene) or not scene is Node2D:return
	var box=host.frame.bounds(scene,true)
	fit_rect(box if box else stage_rect(),reserve)

func fit_rect(box,reserve=0.0):
	if box==null:
		zoom=1.0
		offset=size*0.5
	else:
		var area=size-Vector2(0,reserve)
		var available=(area-Vector2(90,90)).max(Vector2(80,80))
		zoom=clampf(minf(available.x/maxf(1,box.size.x),available.y/maxf(1,box.size.y)),0.001,8.0)
		offset=area*0.5-box.get_center()*zoom
	screen.update_view_label()
	queue_redraw()

func zoom_at(pos:Vector2,factor:float):
	var world=camera().affine_inverse()*pos
	zoom=clampf(zoom*factor,0.001,8.0)
	offset=pos-world*zoom
	if mirrored:offset.x+=2*(drawable_rect().get_center().x-pos.x)
	screen.update_view_label()
	queue_redraw()

func draw_area_trace():
	if is_instance_valid(screen) and screen.active and host.picking.area_mode() and host.picking.canvas_scene==scene:
		host.picking.paint_trace(area_trace_overlay,gesture_view())

func redraw_area_trace(event):
	if not host.picking.area_mode() or host.picking.dragging_frame or host.picking.trace.is_empty():return false
	if not event is InputEventMouseMotion or not (event.button_mask&MOUSE_BUTTON_MASK_LEFT):return false
	redraw_trace_only=true
	area_trace_overlay.queue_redraw()
	return true

func grid_pixels()->float:
	var step:float=maxi(1,spacing)*maxf(camera().x.length(),0.001)
	while step<10.0:step*=2.0
	return step

func _draw():
	area_trace_overlay.queue_redraw()
	ruler_overlay.queue_redraw()
	if paint_paper:draw_rect(Rect2(Vector2.ZERO,size),paper)
	var contrast=Color.BLACK if paper.get_luminance()>0.45 else Color.WHITE
	if show_grid:
		var step=grid_pixels()
		var grid_color=Color(contrast,0.14)
		var x=fposmod(camera().origin.x,step)
		while x<size.x:
			draw_line(Vector2(x,0),Vector2(x,size.y),grid_color,1)
			x+=step
		var y=fposmod(offset.y,step)
		while y<size.y:
			draw_line(Vector2(0,y),Vector2(size.x,y),grid_color,1)
			y+=step
	if not screen.active:return
	rendered_ids=[]
	var has_reference=screen.reference.paint(self)
	var items = visible_art()
	# Hover can use exactly what this pass painted, not the independent
	# runtime overlay from an earlier frame. This dictionary dies with _draw.
	var rendered_hover={}
	for a in items:
		var sink=Sink.new(self,camera()*a.global_transform,focus_tint_for(a),a.smoothing_enabled())
		var preview=screen.mode=="joins" and a==host.joins.art and host.joins.preview_ready()
		if preview:a.seam_preview=host.joins.draft()
		a.render_to(sink,true)
		if preview:a.seam_preview={}
		rendered_ids.append(a.get_instance_id())
		if a.overlay_ready:
			rendered_hover[a]=host.picking.hover_stamp(a)
	# A held node preview can be painted before the next scene poll. Record
	# exactly that view so the poll still catches later external changes.
	if held and screen.mode == "nodes" and host.nodes.drag != null:
		last_stamp = _view_stamp(items)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_guides(contrast)
	draw_pass+=1
	if rendered_ids.is_empty() and not has_reference:draw_string(get_theme_default_font(),Vector2(56,44),L10n.pair("Файл → Открыть файл… или перетащите файл сюда","File → Open File… or drop a file here"),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color(contrast,0.68))
	if host.picking.canvas_scene==scene and is_instance_valid(scene):
		var issue=selected_fill_issue()
		if issue and issue.preview.size()>1:Giz.path(self,issue.preview,Giz.BAD)
		if host.group_keys.active:host.group_keys.draw(self)
		elif host.keys.editing():host.keys.draw(self)
		elif screen.motion_visible():pass
		elif host.workspace.layers.draw_primitive(self):pass
		elif host.effect_context.has_method("overlay_visible") and not host.effect_context.overlay_visible() and screen.mode in ["chain","joint","bind","pose","warp","weights","fx","joins","patch","surface"]:pass
		elif host.warp_tool.active:host.warp_tool.paint(self)
		elif screen.mode=="weights":host.weights.draw(self)
		elif screen.mode=="fx":host.influences.draw(self)
		elif screen.mode=="joins":host.joins.draw(self)
		elif screen.mode=="patch":host.patch_tool.draw(self)
		elif screen.mode=="surface":host.surface.draw(self)
		elif host.rig.mode.selected>0:host.rig.draw_tools(self)
		elif host.pen.enabled.button_pressed and screen.mode=="pen":host.pen._forward_canvas_draw_over_viewport(self)
		elif host.nodes.toggle.button_pressed and screen.mode=="nodes":
			host.nodes._forward_canvas_draw_over_viewport(self)
			host.line_style.draw(self)
		else:
			host.picking.paint(self,false,rendered_hover)
			if screen.bones_visible and screen.mode in ["pick","marquee","lasso","frame"]:host.rig.draw_tools(self,true)
		host.snap.paint(self)
		host.effect_context.draw(self)
		if screen.motion_visible():host.clips.pad.draw(self)
		draw_fill_issue(issue)
		screen.strip.draw_handles()

# Inspect only the selected, rejected fill, using the renderer's posed samples.
# Edge i ends at vertex i (including the closing edge at zero).
static func first_crossing(p:PackedVector2Array):
	var edges=Art.Patch.EdgeBins.new(p)
	for i in p.size():
		var lo=edges.lows[i]
		var hi=edges.highs[i]
		for j in edges.candidates(lo,hi):
			if j<=i+1 or (i==0 and j==p.size()-1) or not edges.overlaps(j,lo,hi):continue
			var hit=Geometry2D.segment_intersects_segment(p[i-1],p[i],p[j-1],p[j])
			if hit!=null:return hit
	return null

func selected_fill_issue():
	var art=host.chosen
	if not is_instance_valid(art) or not art is Art or not rendered_ids.has(art.get_instance_id()):return {}
	if art.overlay_failed_fills.is_empty() or host.nodes.art!=art:return {}
	var index=host.nodes.active
	if screen.mode=="pen" and host.pen.target==art:
		index=art.document.shapes.find(host.pen._shape())
	if not art.overlay_failed_fills.has(index):return {}
	var s=art.document.shapes[index]
	var polygon=art.overlay_failed_fills[index]
	var xf=camera()*art.global_transform*s.matrix
	var hit=first_crossing(polygon)
	var message=L10n.pair("Нет заливки · не удалось выполнить триангуляцию. В «Узлах» проверьте точки и ручки.",
		"No fill · triangulation failed. Check points and handles in Nodes.")
	if hit!=null:
		message=L10n.pair("Нет заливки · самопересечение. В «Узлах» укоротите ручки или сдвиньте узел у отметки.",
			"No fill · self-intersection. In Nodes, shorten handles or move a node near the marker.")
	var preview=PackedVector2Array()
	if polygon.size()>1 and (s.stroke.a<=0 or s.width<=0):
		preview=xf*polygon
		preview.append(preview[0])
	return {"message":message,"marker":xf*hit if hit!=null else null,"preview":preview}

func draw_fill_issue(issue):
	if issue.is_empty():return
	if issue.marker!=null:Giz.ring(self,issue.marker,Giz.BAD,12)
	var u=Giz.scale_ui()
	var font=get_theme_default_font()
	var px=int(13*u)
	var width=clampf(size.x-32*u,1,420*u)
	var extent=font.get_multiline_string_size(issue.message,HORIZONTAL_ALIGNMENT_LEFT,width,px)
	var pos=Vector2(16*u,size.y-16*u-extent.y)
	if issue.marker!=null and Rect2(pos,extent).grow(20*u).has_point(issue.marker):pos.y=52*u
	draw_rect(Rect2(pos,extent).grow(6*u),Color(Giz.INK,0.94))
	draw_multiline_string(font,pos+Vector2(0,font.get_ascent(px)),issue.message,HORIZONTAL_ALIGNMENT_LEFT,width,px,-1,Giz.ACTIVE)

# Ruler Mode temporarily owns pointer events, never the artwork or its history.
func _ruler_toggled(on: bool):
	if on:
		if held or panning or space_down or screen.gesture_active():
			ruler_button.set_pressed_no_signal(false)
			screen.report_unavailable(L10n.pair("Завершите текущий жест", "Finish the current gesture"))
			return
		ruler_cursor = mouse_default_cursor_shape
		grab_focus()
		_update_cursor()
	else:
		held = false
		ruler_origin = Vector2.ZERO
		pan_button = MOUSE_BUTTON_NONE
		space_down = false
		mouse_default_cursor_shape = ruler_cursor
	ruler_overlay.queue_redraw()

func _ruler_mouse(event: InputEventMouse):
	if not held:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				ruler_origin = camera().affine_inverse() * event.position
			else:
				held = false
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			held = false
	elif event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		held = false
	if not held:
		ruler_origin = Vector2.ZERO
	ruler_overlay.queue_redraw()

func reset_pointer():
	ruler_button.button_pressed = false
	held = false
	space_down = false
	pan_button = MOUSE_BUTTON_NONE
	_update_cursor()

func cancel_interaction():
	if ruler_button.button_pressed:
		ruler_button.button_pressed = false
		return
	if is_instance_valid(host) and is_instance_valid(screen) and screen.active:
		screen.cancel_gestures()
	else:
		reset_pointer()

func _notification(what: int):
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and (held or panning or space_down):
		cancel_interaction()

# FileSystem and OS drops share the same transaction. Keep existing library
# payloads for linked scenes and saved templates.
func _can_drop_data(pos,data):
	if not screen.active or not Rect2(Vector2.ZERO,size).has_point(pos):return false
	return host.workspace.layers.accepts_files(data) or host.workspace.library.accepts_drag(data)

func _drop_data(pos,data):
	if not _can_drop_data(pos,data):return
	if host.workspace.layers.accepts_files(data):
		screen.add_file.drop(PackedStringArray(data.files),null,camera().affine_inverse()*pos)
		return
	if host.workspace.library.drop_at(data,camera().affine_inverse()*pos):
		screen.refresh()
		queue_redraw()

# Space can suspend an active drag. It must not synthesize a fresh tool press
# or replace the camera in which the current tool captured its inverse.
func hand(on: bool):
	space_down = on
	if held and on and not panning:
		_start_pan(MOUSE_BUTTON_LEFT, last_pointer)
	elif held and not on and pan_button == MOUSE_BUTTON_LEFT:
		pan_button = MOUSE_BUTTON_NONE
	_update_cursor()

func _update_cursor():
	var hand_selected := is_instance_valid(screen) and is_instance_valid(screen.hand_tool) and bool(screen.hand_tool.button_pressed)
	if ruler_button.button_pressed:
		mouse_default_cursor_shape = CURSOR_DRAG if space_down or panning else CURSOR_CROSS
	else:
		mouse_default_cursor_shape = CURSOR_DRAG if space_down or panning or hand_selected else CURSOR_ARROW

func _space_input(event: InputEventKey, on_canvas: bool) -> bool:
	if event.keycode != KEY_SPACE:
		return false
	if event.pressed:
		if event.is_command_or_control_pressed() or event.alt_pressed or not on_canvas:
			return false
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return false
	elif not space_down:
		return false
	hand(event.pressed)
	return true

func _input(event):
	if not screen or not screen.active or not is_visible_in_tree() or not event is InputEventKey:
		return
	# Mouse capture may extend outside the canvas. A text field always keeps
	# its own Space, even when the pointer happens to be over the drawing.
	if _space_input(event, held or panning or get_viewport().gui_get_hovered_control() == self):
		get_viewport().set_input_as_handled()

func _navigation_key(event: InputEventKey) -> bool:
	if event.pressed and event.keycode == KEY_DELETE:
		return screen.detail_delete(event)
	if has_focus() and event.get_modifiers_mask() == 0 and (event.keycode == KEY_R or event.physical_keycode == KEY_R):
		if event.pressed and not event.echo:
			ruler_button.button_pressed = not ruler_button.button_pressed
		return true
	if ruler_button.button_pressed and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			ruler_button.button_pressed = false
			return true
		if event.get_modifiers_mask() == KEY_MASK_ALT and event.keycode == KEY_R and not held:
			ruler_button.button_pressed = false # Continue to the existing Alt+R marquee command.
	if not ruler_button.button_pressed and host.workspace.layers.clipboard_key(event):return true
	if _space_input(event, true):
		return true
	if not event.pressed or event.echo:
		return false
	if event.keycode == KEY_ESCAPE:
		var pan_only := panning and not held
		reset_pointer()
		if screen.hand_tool.button_pressed:
			screen.hand_tool.set_pressed_no_signal(false)
			screen.toggle_hand()
			return true
		return pan_only
	if event.keycode != KEY_F or event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	if not screen.gesture_active():
		if event.shift_pressed:
			screen.add_file.fit_selection()
		else:
			fit()
	return true

func _start_pan(button: MouseButton, at: Vector2):
	pan_button = button
	last_pan = at
	_update_cursor()

func _pan_to(at: Vector2):
	offset += (at-last_pan)*Vector2(-1 if mirrored else 1,1)
	last_pan = at
	queue_redraw()

# Godot sends wheel events to the control holding LMB/MMB, even when
# the pointer has crossed a panel. Only scroll the panel under the pointer.
# Do not replay a mouse event into the Viewport or change keyboard focus.
func _captured_panel_wheel(event: InputEventMouseButton) -> bool:
	if not (held or panning) or Rect2(Vector2.ZERO, size).has_point(event.position):
		return false
	var index := event.button_index
	if index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		return false
	if not event.pressed:
		return true
	var control := get_viewport().gui_get_hovered_control()
	while control:
		if control is ScrollContainer and (screen.is_ancestor_of(control) or control == host.workspace.bottom_view or control == EditorInterface.get_inspector()):
			if _scroll_panel(control, event):
				break
		control = control.get_parent_control()
	return true


static func _scroll_panel(panel: ScrollContainer, event: InputEventMouseButton) -> bool:
	var horizontal := event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
	if panel.scroll_horizontal_by_default != event.shift_pressed:
		horizontal = not horizontal
	var x := panel.get_h_scroll_bar()
	var y := panel.get_v_scroll_bar()
	var bar: ScrollBar = x if horizontal else y
	if not bar.visible:
		bar = y if horizontal else x
	if not bar.visible:
		return false
	var previous := bar.value
	var backwards := event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]
	# Same one-eighth-page wheel step as Godot's ScrollContainer.
	bar.value += (-1.0 if backwards else 1.0) * bar.page * event.factor / 8.0
	return bar.value != previous


func _navigation_button(event: InputEventMouseButton) -> bool:
	var button := event.button_index
	if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			var amount=event.factor if event.factor>0 else 1.0
			zoom_at(event.position,pow(1.15,amount if button==MOUSE_BUTTON_WHEEL_UP else -amount))
		return true

	if event.pressed:
		# An embedded popup can lose focus before Godot hides it. Its outside
		# click must not start a paint stroke or add a point under the menu.
		if button == MOUSE_BUTTON_LEFT and not held and not panning:
			for window: Window in get_viewport().get_embedded_subwindows():
				if window.popup_window and window.visible:
					return true
		var hand_selected: bool = screen.hand_tool.button_pressed and not ruler_button.button_pressed
		var pan := button == MOUSE_BUTTON_MIDDLE or (button == MOUSE_BUTTON_LEFT and (space_down or hand_selected))
		if not held and not pan and not drawable_rect().has_point(event.position):
			return true # Rulers cannot create points or paint weights.
		grab_focus()
		if pan:
			_start_pan(button, event.position)
			return true
		if button == MOUSE_BUTTON_LEFT:
			if panning:
				return true
			held = true
			press_camera = camera()
		return false

	if panning and (button == pan_button or (button == MOUSE_BUTTON_LEFT and held)):
		_pan_to(event.position)
		if button == pan_button:
			pan_button = MOUSE_BUTTON_LEFT if button == MOUSE_BUTTON_MIDDLE and space_down and held else MOUSE_BUTTON_NONE
		_update_cursor()
		# A suspended gesture still owns its release, in press coordinates.
		return not (button == MOUSE_BUTTON_LEFT and held)
	return button == MOUSE_BUTTON_LEFT and not held

func _navigation_motion(event: InputEventMouseMotion) -> bool:
	if panning:
		var mask := MOUSE_BUTTON_MASK_MIDDLE if pan_button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT
		if event.button_mask & mask:
			_pan_to(event.position)
			return true
		pan_button = MOUSE_BUTTON_NONE
		_update_cursor()
	if not held and not drawable_rect().has_point(event.position):
		host.nodes.clear_hover()
		host.snap.clear()
		queue_redraw()
		return true
	return false

func _stationary_interruption(event: InputEventMouseMotion) -> bool:
	# Windows may inject a zero-delta motion with no buttons from a second
	# device. Never move a held handle to that pointer. A real lost release
	# still reaches the tool when the global button is up.
	return (held and event.button_mask == 0 and event.relative == Vector2.ZERO
		and event.screen_relative == Vector2.ZERO and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))

func _gui_input(event: InputEvent):
	if not screen.active:
		return
	if event is InputEventMouseButton and _captured_panel_wheel(event):
		accept_event()
		return
	if event is InputEventMouseMotion and _stationary_interruption(event):
		accept_event()
		return
	if event is InputEventMouse:
		last_pointer = event.position
	if (event is InputEventKey and _navigation_key(event)
			or event is InputEventMouseButton and _navigation_button(event)
			or event is InputEventMouseMotion and _navigation_motion(event)):
		accept_event()
		return

	if ruler_button.button_pressed:
		if event is InputEventMouse:
			_ruler_mouse(event)
			accept_event()
		return

	var input := event
	if held and event is InputEventMouse and not press_camera.is_equal_approx(camera()):
		input = event.xformed_by(press_camera * camera().affine_inverse())
		routing = true
	redraw_trace_only = false
	var consumed: bool = screen.route(input)
	routing = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		held = false
	elif event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		held = false
	if consumed:
		accept_event()
	if not redraw_trace_only:
		queue_redraw()
