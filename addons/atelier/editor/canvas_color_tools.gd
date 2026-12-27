@tool
extends RefCounted

const L=preload("localization.gd")
const Contour=preload("contour.gd")
const Topology=preload("topology.gd")
const Paint=preload("../runtime/svg_paint.gd")
const ImageLayer=preload("../runtime/image_layer.gd")

# One-shot sampling can temporarily override the bucket, Pen or Pencil.
var active=""
var sampling=false
var consume_release=false
var feedback=""

func clear(w):
	active=""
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
	elif active==id:clear(w)
	else:
		clear(w)
		if id=="bucket":
			w.choose("pick")
			w.show_category("draw")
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
	w.notice.text=feedback if feedback!="" else tool.accessibility_name
	w.notice.tooltip_text=w.notice.text

func input(w,event):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and consume_release:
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
	feedback=paint_at(w,event.position)
	if feedback!="":w.host.workspace.layers.status.text=feedback
	w.refresh()
	return true

func paint_at(w,point):
	var picking=w.host.picking
	var artworks=w.canvas.visible_art()
	artworks.reverse()
	for art in artworks:
		if w.canvas.tint_for(art).a<=0:continue
		var paths=picking.geometry(art,not sampling)
		paths.reverse()
		for path in paths:
			if not picking.touches(path,point,[]):continue
			if path[3]<0:
				if not sampling or not art is ImageLayer:return L.pair("Нужен векторный контур","Choose a vector path")
				if art.has_warp() or art.skin_owner():return L.pair("Снимите деформацию изображения","Choose an undeformed image")
				var xf=picking.art_canvas(art)
				if is_zero_approx(xf.determinant()):continue
				var pixel=pixel_at(art.source.texture,art.source.rect,xf.affine_inverse()*point)
				if pixel.a>0:return apply_color(w,pixel)
				break
			var s=art.document.shapes[path[3]]
			if sampling:return sample(w,art,s,path[1],point)
			if not s.closed:return L.pair("Сначала замкните контур","Close the path first")
			if w.host.workspace.layers.protected(art) or not picking.inside(art):
				return L.pair("Слой защищён или вне группы","Locked layer or outside group")
			var color=w.host.pen.fill.color
			if color.a<=0:return L.pair("Выберите непрозрачный цвет","Choose a visible color")
			if s.fill==color and not s.fill_gradient:return ""
			var next=Contour.copy_shape(s)
			next.fill=color
			next.fill_gradient=null
			return Topology.new().commit(w.host,art,next,L.pair("Залить контур","Fill path"))
	var ref=w.reference
	if sampling and ref.shown.button_pressed and ref.texture and ref.opacity.value>0:
		var pixel=pixel_at(ref.texture,ref._rect(w.canvas),point)
		if pixel.a>0:return apply_color(w,pixel)
	return L.pair("Укажите цвет на рисунке","Click a painted path") if sampling else L.pair("Щёлкните внутри замкнутого контура","Click inside a closed path")

func pixel_at(texture,rect,point):
	if not texture or not rect.has_point(point):return Color.TRANSPARENT
	var image=texture.get_image()
	if not image or image.is_empty():return Color.TRANSPARENT
	var pixel=Vector2i((point-rect.position)/rect.size*Vector2(image.get_size()))
	return image.get_pixelv(pixel.min(image.get_size()-Vector2i.ONE))

func sample(w,art,s,fill,point):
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
	return apply_color(w,color)

func apply_color(w,color):
	var pen=w.host.pen
	var target=pen.style_target()
	var use_fill=w.strip.channel.selected==0
	if target and (target.fill_gradient if use_fill else target.stroke_gradient):
		return L.pair("Сначала выберите сплошной цвет","Choose Solid first")
	if target and use_fill and not target.closed:return L.pair("Выберите штрих","Select Stroke")
	if not target and not pen.creating():
		if pen.style_owner() or EditorInterface.get_selection().get_selected_nodes().size()>1:
			return L.pair("Выберите один путь для цвета","Choose one target path")
		pen.remember(0 if use_fill else 1,color)
	else:
		var problem=pen.apply_sample(use_fill,color)
		if problem!="":return problem
	sampling=false
	w.canvas.mouse_default_cursor_shape=Control.CURSOR_ARROW
	return "#"+color.to_html(true)
