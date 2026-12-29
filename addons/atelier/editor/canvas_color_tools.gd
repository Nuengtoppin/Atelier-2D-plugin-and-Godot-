@tool
extends RefCounted

const L=preload("localization.gd")
const Contour=preload("contour.gd")
const Topology=preload("topology.gd")
const Paint=preload("../runtime/svg_paint.gd")
const ImageLayer=preload("../runtime/image_layer.gd")
const Art=preload("../runtime/art.gd")
const Layer=preload("../runtime/layer.gd")
const RegionFill=preload("region_fill.gd")

# One-shot sampling can temporarily override the bucket, Pen or Pencil.
var active=""
var sampling=false
var consume_release=false
var feedback=""
var fill_focus_mode=Control.FOCUS_ALL
var stroke_focus_mode=Control.FOCUS_ALL
# Reuse Bucket's pointer, cancellation and Undo contracts for sampled ink.
var stroke_bucket=false
var sampled_width:=0.0

func clear(w):
	if active=="bucket" and is_instance_valid(w.host) and is_instance_valid(w.host.pen.fill):
		w.host.pen.fill.focus_mode=fill_focus_mode
		w.host.pen.stroke.focus_mode=stroke_focus_mode
		# Focus loss can clear Bucket without a subsequent screen refresh.
		w.host.pen.style_sync.call_deferred()
	active=""
	stroke_bucket=false
	sampled_width=0.0
	sampling=false
	feedback=""
	if not is_instance_valid(w.bucket):return
	for button in [w.bucket,w.dropper,w.magnifier]:button.set_pressed_no_signal(false)
	w.canvas.mouse_default_cursor_shape=Control.CURSOR_ARROW

func toggle(w,id):
	if w.gesture_active():
		w.refresh()
		return
	w.reference.cancel_sample()
	w.strip.handles.button_pressed=false
	w.hand_tool.set_pressed_no_signal(false)
	feedback=""
	if id=="dropper":
		sampling=not sampling
		if not sampling:w.canvas.mouse_default_cursor_shape=Control.CURSOR_ARROW
	elif id=="bucket" and stroke_bucket:
		stroke_bucket=false
		sampling=false
	elif active==id:clear(w)
	else:
		clear(w)
		if id=="bucket":
			w.choose("pick")
			# Keep the canvas focused when clicking the top brush color.
			fill_focus_mode=w.host.pen.fill.focus_mode
			stroke_focus_mode=w.host.pen.stroke.focus_mode
			w.host.pen.fill.focus_mode=Control.FOCUS_NONE
			w.host.pen.stroke.focus_mode=Control.FOCUS_NONE
		active=id
	w.canvas.grab_focus()
	w.refresh()

func sync(w,preview,base_locked):
	if not is_instance_valid(w.bucket):return
	w.bucket.disabled=base_locked or preview or w.gesture_active()
	w.dropper.disabled=w.locked or preview or w.gesture_active()
	w.magnifier.disabled=w.gesture_active()
	if (sampling and w.dropper.disabled) or (active=="bucket" and w.bucket.disabled):clear(w)
	w.bucket.set_pressed_no_signal(active=="bucket")
	w.dropper.set_pressed_no_signal(sampling)
	w.magnifier.set_pressed_no_signal(active=="zoom")
	var tool=w.dropper if sampling else (w.bucket if active=="bucket" else w.magnifier)
	if sampling or active!="" or w.hand_tool.button_pressed:
		if w.modes.has(w.mode):w.modes[w.mode].set_pressed_no_signal(false)
		elif w.draw_buttons.has(w.mode):w.draw_buttons[w.mode].set_pressed_no_signal(false)
	if not sampling and active=="":
		if w.hand_tool.button_pressed:w.mode_caption.text=w.hand_tool.accessibility_name
		return
	w.canvas.mouse_default_cursor_shape=Control.CURSOR_CROSS
	w.mode_caption.text=tool.accessibility_name.get_slice(" · ",0)
	w.mode_caption.tooltip_text=tool.accessibility_name
	if sampling:
		var destination=w.strip.channel.get_item_text(w.strip.channel.selected)
		var label=L.pair("Взять цвет · Shift — сразу в ","Pick color · Shift to set ")+destination
		w.notice.text=feedback if feedback!="" else label
	elif active=="bucket":
		var action=L.pair("Нанести обводку","Apply stroke") if stroke_bucket else L.pair("Нанести заливку","Apply fill")
		var hint=L.pair("щёлкните по цели","click target")
		if feedback!="" and not feedback.begins_with("#"):hint=feedback
		w.notice.text=action+" · "+hint
	else:w.notice.text=feedback if feedback!="" else tool.accessibility_name
	if active=="bucket" and not sampling and not stroke_bucket and feedback=="":
		w.notice.text+=L.pair(" · Shift — область между пересекающимися штрихами"," · Shift for a region between crossing strokes")
	w.notice.tooltip_text=w.notice.text

func input(w,event):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		# A lost release (for example changing tools outside the canvas) must
		# never consume the release of the next, unrelated selection drag.
		if event.pressed:consume_release=false
		elif consume_release:
			consume_release=false
			return true
	if not sampling and active=="":return false
	if (event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE) or (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT):
		clear(w)
		w.refresh()
		return true
	if not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return event is InputEventMouse
	consume_release=true
	if active=="zoom" and not sampling:
		w.canvas.zoom_at(event.position,0.8 if event.shift_pressed else 1.25)
		return true
	feedback=fill_region(w,event.position,true) if active=="bucket" and not sampling and not stroke_bucket and event.shift_pressed else paint_at(w,event.position,event.shift_pressed)
	if feedback!="":w.host.workspace.layers.status.text=L.pair("Образец ","Sample ")+feedback if feedback.begins_with("#") else feedback
	w.refresh()
	return true

func paint_at(w,point,direct=false):
	var picking=w.host.picking
	var artworks=w.canvas.visible_art()
	artworks.reverse()
	var nearby=[]
	for art in artworks:
		if w.canvas.tint_for(art).a<=0:continue
		var paths=picking.geometry(art,not sampling)
		paths.reverse()
		for path in paths:
			if not picking.touches(path,point,[]):
				if nearby.is_empty() and (sampling or stroke_bucket) and picking.near_line(art,path,point):
					nearby=[art,path]
				continue
			if path[3]<0:
				if not sampling or not art is ImageLayer:return L.pair("Нужен векторный контур","Choose a vector path")
				if art.has_warp() or art.skin_owner():return L.pair("Снимите деформацию изображения","Choose an undeformed image")
				var xf=picking.art_canvas(art)
				if is_zero_approx(xf.determinant()):continue
				var pixel=pixel_at(art.source.texture,art.source.rect,xf.affine_inverse()*point)
				if pixel.a>0:return pick_color(w,pixel,w.strip.channel.selected,direct)
				break
			return _paint_path(w,art,path,point,direct)
	var ref=w.reference
	if sampling and ref.shown.button_pressed and ref.texture and ref.opacity.value>0:
		var pixel=pixel_at(ref.texture,ref._rect(w.canvas),point)
		if pixel.a>0:return pick_color(w,pixel,w.strip.channel.selected,direct)
	if not nearby.is_empty():return _paint_path(w,nearby[0],nearby[1],point,direct)
	if sampling:return L.pair("Укажите цвет на рисунке","Click a painted path")
	if stroke_bucket:return L.pair("Укажите векторный контур","Click a vector path")
	return fill_region(w,point)

func _paint_path(w,art,path,point,direct):
	var s=art.document.shapes[path[3]]
	if sampling:return sample(w,art,s,path[1],point,direct)
	if not stroke_bucket and not s.closed:return L.pair("Щёлкните внутри области, а не по открытой линии.","Click inside the region, not on an open stroke.")
	if w.host.pen.paintable_shape(art,s.svg_id)!=s:
		return L.pair("Контур скрыт или его ID неоднозначен.","Path hidden or its ID is ambiguous.")
	if w.host.workspace.layers.protected(art) or not w.host.picking.inside(art):
		return L.pair("Слой защищён или вне группы","Locked layer or outside group")
	var color=w.host.pen.stroke.color if stroke_bucket else w.host.pen.fill.color
	if color.a<=0:return L.pair("Выберите непрозрачный цвет","Choose a visible color")
	if stroke_bucket:
		if s.stroke==color and not s.stroke_gradient and s.width>0:return ""
		var ink=Contour.copy_shape(s)
		ink.stroke=color
		ink.stroke_gradient=null
		if ink.width<=0:ink.width=sampled_width if sampled_width>0 else w.host.pen.width.value
		if ink.width<=0:ink.width=EditorInterface.get_editor_settings().get_project_metadata("atelier_pen","last_width",4.0)
		return Topology.new().commit(w.host,art,ink,L.pair("Обвести контур","Stroke path"))
	if s.fill==color and not s.fill_gradient:return ""
	var next=Contour.copy_shape(s)
	next.fill=color
	next.fill_gradient=null
	return Topology.new().commit(w.host,art,next,L.pair("Залить контур","Fill path"))

# Region discovery is deliberately scoped to one explicitly selected neutral
# Art. It is not a flood fill of the entire canvas. Existing closed-path
# painting above remains the ordinary fast, direct operation.
func region_subject_reason(w,art)->String:
	var h=w.host
	var scene=EditorInterface.get_edited_scene_root()
	var layers=h.workspace.layers
	if not is_instance_valid(art) or not art is Art or art is ImageLayer or (art!=scene and art.owner!=scene):
		return L.pair("Для заливки между линиями выберите один векторный слой.","Select one vector layer to fill between lines.")
	if layers.protected(art) or not h.picking.allowed(art) or not h.picking.inside(art) or not w.canvas.visible_art().has(art) or w.canvas.tint_for(art).a<=0:
		return L.pair("Слой скрыт, защищён или вне группы.","Layer hidden, locked or outside group.")
	if not layers.guard("fill"):return layers.status.text
	if art.symbol or art.svg_source or art.document.get("source","")!="" or art.document.get("bindings",{}) or art.preview_layer!="":
		return L.pair("Заливка области пока только в независимом слое без импорта.","Region fill currently requires an independent, non-imported layer.")
	if art.parameters or art.pose_corrections or art.effects or art.soft_settings or art.seam_rules or art.branch_rules or art.patch_rule or art.relief or art.warp or art.warp_space or art.slide_guide or art.patch_mask or art.patch_masks or art.surface_target:
		return L.pair("Заливка области пока не поддерживает назначения и деформации.","Region fill currently does not support assignments or deformation.")
	var parent:Node=art
	while is_instance_valid(parent) and parent!=scene:
		if parent.has_meta("animate_index") or parent.has_meta("animate_slot") or parent.has_meta("animate_stage"):
			return L.pair("Заливка области пока недоступна на анимированном слое.","Region fill currently is unavailable on an animated layer.")
		if parent is Layer and (parent.driver or parent.skin_data or parent.svg_source):
			return L.pair("Заливка области пока не поддерживает унаследованные кости, сетку и импорт.","Region fill currently does not support inherited bones, skin or import.")
		parent=parent.get_parent()
	if animated_subject(scene,art):
		return L.pair("Слой или его группа используются в AnimationPlayer.","Layer or its group is driven by an AnimationPlayer.")
	for node in scene.find_children("*","Node2D",true,false):
		if node is Art and node!=art and (node.slide_guide==art or node.patch_mask==art or art in node.patch_masks or node.surface_target==art or art in node.seam_guides):
			return L.pair("Слой служит опорой другому рисунку.","Another drawing uses this layer as a guide.")
	return ""

func animated_subject(scene,art)->bool:
	for player in scene.find_children("*","AnimationPlayer",true,false):
		var root=player.get_node_or_null(player.root_node)
		if not root:continue
		for animation_name in player.get_animation_list():
			var animation=player.get_animation(animation_name)
			if not animation:continue
			for i in animation.get_track_count():
				var path=str(animation.track_get_path(i)).get_slice(":",0)
				var node=root.get_node_or_null(NodePath(path)) if path!="" else root
				if node==art or (node and node.is_ancestor_of(art)):return true
	return false

func fill_region(w,point,intersections=false)->String:
	var h=w.host
	var picked=EditorInterface.get_selection().get_selected_nodes()
	var art=picked[0] if picked.size()==1 else null
	var reason=region_subject_reason(w,art)
	if reason!="":return reason
	var paths=[]
	var shapes=art.document.get("shapes",[])
	var ids={}
	for shape in shapes:
		if not h.pen.vector_style_path(shape) or shape.svg_id=="" or ids.has(shape.svg_id) or shape.curve.point_count<2 or shape.compound_owner!="" or not shape.compound_curves.is_empty():
			return L.pair("Нужны видимые, независимые векторные контуры с однозначными ID.","Use visible, independent vector paths with unambiguous IDs.")
		ids[shape.svg_id]=true
		if not Contour.simple_stroke(shape):
			return L.pair("Заливка области пока не поддерживает изменённый профиль линии.","Region fill currently does not support custom line profiles.")
		var kind=h.workspace.layers.layer_icons.shape_kind(shape)
		if not shape.closed and kind!="line":
			return L.pair("Границы области должны быть видимыми открытыми штрихами.","Region boundaries must be visible open strokes.")
		paths.append({"curve":shape.curve,"transform":shape.matrix,"closed":shape.closed,"fill_only":shape.fill.a>0 and shape.width==0 and shape.stroke.a==0})
	var xf=h.picking.art_canvas(art)
	if not xf.is_finite() or is_zero_approx(xf.determinant()):
		return L.pair("Нулевой или некорректный масштаб слоя.","Zero or invalid layer scale.")
	var local_point=xf.affine_inverse()*point
	var found=RegionFill.intersection_face(paths,local_point,true) if intersections else RegionFill.find_region(paths,local_point)
	match found.status:
		"ok":pass
		"unsupported":return L.pair("Для Shift-заливки нужны открытые штрихи без замкнутых обводок.","Shift-fill needs open strokes without closed outlines.")
		"outside":return L.pair("Внутри одного выбранного слоя не найдена замкнутая область.","No closed region inside the selected layer.")
		"boundary":return L.pair("Щёлкните внутри области, не на границе.","Click inside the region, not on its boundary.")
		"nested","ambiguous","existing_closed":return L.pair("Граница неоднозначна или содержит вложения. Заливка не создана.","Ambiguous or nested boundary. No region fill created.")
		_:return L.pair("Область слишком сложна или содержит некорректные данные.","Region too complex or contains invalid geometry.")
	var boundary=found.path_indices
	if boundary.size()<1:return L.pair("Не определена граница.","No boundary found.")
	# Explicit path selection narrows rather than silently expands the target.
	if h.pen.selected_path_count()>0:
		var selection=h.picking.selected_paths()
		if selection.size()!=h.pen.selected_path_count() or not selection.all(func(ref):return ref.art==art):
			return L.pair("Выбор контуров изменился. Выберите слой или всю границу.","Path selection changed. Select the layer or entire boundary.")
		for i in boundary:
			if not h.picking.has_selected_path(art,shapes[i].svg_id):
				return L.pair("Выберите всю границу области или весь слой.","Select the entire region boundary or the entire layer.")
	var color=h.pen.fill.color
	if color.a<=0:return L.pair("Выберите видимый цвет заливки.","Choose a visible fill color.")
	var shape=Contour.fresh(art.document)
	shape.curve=found.curve
	if found.has("hole"):
		shape.compound_curves.append(found.hole)
		shape.compound_closed=PackedByteArray([1])
		shape.even_odd=true
	shape.closed=true
	shape.fill=color
	shape.stroke=Color.TRANSPARENT
	shape.width=0
	shape.ensure_ids()
	# The normal topology preparation allocates the independent shape. Move
	# JUST the new fill behind all source boundary strokes in the new array.
	# No source shape or point ID is rewritten; a single native Undo restores
	# the prior document exactly. Animated, linked or deformed targets were
	# explicitly refused above because insertion would need their mappings.
	var result=Topology.new().prepare(art,shape)
	if result is String:return result
	if result.size()!=1 or not result.has("document"):
		return L.pair("Не удалось сохранить границу области.","Could not preserve the region boundary.")
	var doc=result.document
	if doc.shapes.size()!=shapes.size()+1 or doc.shapes[-1]!=shape:
		return L.pair("Не удалось создать независимую заливку.","Could not create an independent fill.")
	var first:int=boundary[0]
	for i in boundary:first=mini(first,i)
	doc.shapes.pop_back()
	doc.shapes.insert(first,shape)
	var undo=h.get_undo_redo()
	undo.create_action(L.pair("Заливка области","Fill region"),UndoRedo.MERGE_DISABLE,art)
	undo.add_do_property(art,"document",doc)
	undo.add_undo_property(art,"document",art.document)
	undo.commit_action()
	h.workspace.layers.schedule()
	h.redraw_atelier()
	return L.pair("Отдельная заливка создана. Исходные штрихи сохранены.","Independent region fill created. Source strokes preserved.")

func pixel_at(texture,rect,point):
	if not texture or not rect.has_point(point):return Color.TRANSPARENT
	var image=texture.get_image()
	if not image or image.is_empty():return Color.TRANSPARENT
	var pixel=Vector2i((point-rect.position)/rect.size*Vector2(image.get_size()))
	return image.get_pixelv(pixel.min(image.get_size()-Vector2i.ONE))

func sample(w,art,s,fill,point,direct=false):
	var color=s.fill if fill else s.stroke
	var gradient=s.fill_gradient if fill else s.stroke_gradient
	if gradient and gradient.stops:
		var xf=w.host.picking.art_canvas(art)*s.matrix
		if is_zero_approx(xf.determinant()):return L.pair("Нулевой масштаб","Zero scale")
		var outline=art.rendered_contour(s,null,xf)
		var uv=gradient.mapping(art.paint_bounds(outline))*xf.affine_inverse()*point
		var t=uv.x
		if gradient.kind==Paint.Kind.RADIAL and gradient.radius>0:
			t=Paint.radial_t(uv,((gradient.end-gradient.start)/gradient.radius).limit_length(0.99999))
		if gradient.spread==Paint.Spread.REPEAT:t=fposmod(t,1.0)
		elif gradient.spread==Paint.Spread.REFLECT:t=pingpong(t,1.0)
		color*=gradient.stops.sample(clampf(t,0,1))
	return pick_color(w,color,0 if fill else 1,direct,s.width if not fill else 0.0)

# Ordinary Pick never edits the previous selection. Shift explicitly transfers
# a sample to the current channel, including the existing key/style guards.
func pick_color(w,color,channel,direct,width=0.0):
	var pen=w.host.pen
	if direct:return apply_color(w,color)
	if active!="bucket" and pen.creating() and (w.mode!="pen" or (not pen.finished_path and not pen._shape())):
		# A fresh drawing tool keeps its nib and its forced paint channel.
		return apply_color(w,color)
	pen.remember(channel,color)
	sampling=false
	var plain_nodes=w.mode=="nodes" and not pen.editing_line_key() and not w.host.nodes.in_pose()
	if plain_nodes or w.mode in ["pick","marquee","lasso","frame","rectangle","ellipse"] or (w.mode=="pen" and pen.finished_path):
		if active!="bucket":toggle(w,"bucket")
		if active=="bucket":
			stroke_bucket=channel==1
			sampled_width=width
			pen.use_brush()
	else:
		w.canvas.mouse_default_cursor_shape=Control.CURSOR_ARROW
	return "#"+color.to_html(true)

func apply_color(w,color):
	var pen=w.host.pen
	if pen.selected_path_count()>1 and active!="bucket":
		return L.pair("Выберите один контур для цвета.","Select one contour for color.")
	var target=pen.style_target()
	var use_fill=w.strip.channel.selected==0
	if target and (target.fill_gradient if use_fill else target.stroke_gradient):
		return L.pair("Сначала выберите сплошной цвет","Choose Solid first")
	if target and use_fill and not target.closed:return L.pair("Выберите штрих","Select Stroke")
	if not target and not pen.creating():
		if pen.style_owner() or pen.selected_path_count()>0 or EditorInterface.get_selection().get_selected_nodes().size()>1:
			return L.pair("Выберите один путь для цвета","Choose one target path")
		pen.remember(0 if use_fill else 1,color)
	else:
		var problem=pen.apply_sample(use_fill,color)
		if problem!="":return problem
	sampling=false
	w.canvas.mouse_default_cursor_shape=Control.CURSOR_ARROW
	return "#"+color.to_html(true)
