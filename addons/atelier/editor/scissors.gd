@tool
extends RefCounted

## Select family. A click splits an open stroke. On a closed fill the
## drag is a disposable cutter, never a new layer or a live mask.
const L = preload("localization.gd")
const Art = preload("../runtime/art.gd")
const C = preload("contour.gd")
const Giz = preload("gizmos.gd")
const Ops = preload("path_ops.gd")
const Difference = preload("path_difference.gd")

var drag := {}
var message := ""


func cancel():
	drag = {}
	message = ""


func hint(h) -> String:
	if not message.is_empty():
		return message
	var row := _target(h)
	if row.is_empty():
		return L.pair("Выберите контур через V → Кривая", "Choose one path via V → Curve")
	if row.shape.closed:
		return L.pair("Тяните рамку · Ctrl овал · Shift 1×1", "Drag box · Ctrl ellipse · Shift 1×1")
	return L.pair("Щёлкните по линии для разреза", "Click the stroke to split it")


# Never infer one path from the last brush when a layer contains several.
static func _target(h) -> Dictionary:
	var art = h.chosen
	if not art is Art or EditorInterface.get_selection().get_selected_nodes() != [art]:
		return {}
	var pick = h.picking
	var paths = art.document.get("shapes", [])
	if pick.path_intent():
		if pick.path_targets.size() != 1 or pick.path_targets[0].art != art:
			return {}
		return pick.path_primary()
	if paths.size() == 1:
		return pick.resolve_path({"art": art, "id": paths[0].svg_id})
	return {}


# Run on press and release, not on every hover. Structural edits have a
# narrower contract than adding a knot to an animated or rigged curve.
static func _reason(h, row: Dictionary) -> String:
	if row.is_empty():
		return L.pair("Выберите один контур через V → Кривая или слой с одной линией.", "Use V → Curve to select one path, or select a single-path layer.")
	var art = row.art
	var s = row.shape
	if s.compound_owner != "" or s.compound_curves or s.fill_gradient or s.stroke_gradient:
		return L.pair("Нужен простой контур без общей заливки и градиента.", "Choose a simple path without shared paint or gradients.")
	if art.pen_preview or not art.preview_layer.is_empty() or art.symbol or art.svg_source or art.document.get("source","") != "":
		return L.pair("Выберите независимый рисунок без импорта и предпросмотра.", "Select independent artwork without imports or preview.")
	var error = Ops.blocker(art, s)
	if error != "":
		if art.effects.get("slide", {}).get("source") == s.svg_id:
			var reason = h.influences.travel_lock_reason(art)
			if reason != "":
				return L.pair("Шов защищён параметром. ", "A parameter protects this seam. ") + reason
		return error
	if not s.is_built_in() or not s.curve.is_built_in() or art.scene_file_path != "":
		return L.pair("Сначала сделайте внешний ресурс независимым.", "Make the external resource local first.")
	if not s.closed:
		var style = s.line_style
		if s.curve_smoothing or style.get("fork_width") or style.get("corners",{}).values().any(func(k):return k.get("radius",0)>0):
			return L.pair("Сначала снимите радиусы и поправки штриха.", "Remove corner radii and curve corrections first.")
		for end in ["start","end"]:
			var tip = style.get(end,{})
			if tip.get("cap") == "taper" or tip.get("alpha",false) or tip.get("tip",1.0) != 1.0:
				return L.pair("Сначала снимите сужение и затухание конца.", "Remove the endpoint taper or fade first.")
	var w = h.edit_screen
	if w.color_tools.region_subject_reason(w, art) != "":
		return L.pair("Ножницы требуют видимый свободный слой без связей, деформации или анимации.",
				"Scissors needs a visible, unlocked layer without bindings, deformation or animation.")
	var root = EditorInterface.get_edited_scene_root()
	for node in [root] + root.find_children("*", "Node2D", true, false):
		if not node is Art:
			continue
		for other in node.document.get("shapes", []):
			if (node != art or other != s) and (other == s or other.curve == s.curve or s.curve in other.compound_curves):
				return L.pair("Сначала сделайте общую кривую независимой.", "Make the shared curve independent first.")
	if s.closed:
		if s.fill.a <= 0 or not C.simple_stroke(s) or s.curve_smoothing:
			return L.pair("Выберите замкнутую заливку без профиля и поправок.", "Select a closed fill without custom profiles or corrections.")
	elif s.stroke.a <= 0 or s.width <= 0 or s.fill.a > 0:
		return L.pair("Выберите открытый штрих без заливки.", "Select an open stroke without a fill.")
	return ""


static func _hit(s, xf: Transform2D, at: Vector2) -> Dictionary:
	var i: int = Giz.edge_at(s, xf, at)
	if i < 0:
		return {}
	for j in [i, i+1]:
		var p: Vector2 = xf*s.curve.get_point_position(j)
		if p.distance_to(at) <= 4.0*Giz.scale_ui():
			return {"index": j, "t": -1.0, "point": p} if j > 0 and j < s.curve.point_count-1 else {}
	var t := Giz.nearest_parameter(Giz.segment_controls(s, xf, i), at)
	return {"index": i, "t": t, "point": xf*s.curve.sample(i,t)}


func _begin(h, e):
	cancel()
	var row := _target(h)
	message = _reason(h, row)
	if message != "":
		return
	var xf: Transform2D = h.picking.art_canvas(row.art)*row.shape.matrix
	if not xf.is_finite() or is_zero_approx(xf.determinant()):
		message = L.pair("Неверный масштаб рисунка.", "Invalid drawing scale.")
		return
	var hit := {}
	if not row.shape.closed:
		hit = _hit(row.shape, xf, e.position)
		if hit.is_empty():
			message = L.pair("Щёлкните на штрихе между концами.", "Click on the stroke between its endpoints.")
			return
	drag = {"shape": row.shape, "art": row.art, "doc": row.art.document, "xf": xf,
			"start": e.position, "rect": Rect2(e.position, Vector2.ZERO), "ellipse": e.ctrl_pressed, "hit": hit}


func _update(e):
	var d: Vector2 = e.position - drag.start
	if not drag.hit.is_empty():
		if d.length() > 5.0*Giz.scale_ui():
			cancel()
		return
	if e.shift_pressed:
		var side := maxf(absf(d.x), absf(d.y))
		d = Vector2(-side if d.x < 0 else side, -side if d.y < 0 else side)
	var rect := Rect2(drag.start, d).abs()
	if drag.rect == rect:
		return
	drag.rect = rect
	if minf(rect.size.x, rect.size.y) >= 5.0*Giz.scale_ui():
		var outline = C.primitive(rect, Transform2D.IDENTITY, drag.ellipse)
		drag.poly = outline.curve.tessellate(5, 3)
	else:
		drag.erase("poly")


func _finish(h) -> String:
	var pending := drag
	drag = {}
	var row := _target(h)
	var reason := _reason(h, row)
	if reason != "":
		return reason
	if row.art != pending.art or row.shape != pending.shape or not is_same(row.art.document, pending.doc):
		return L.pair("Выбор изменился. Повторите разрез.", "Selection changed. Repeat the cut.")
	if not pending.hit.is_empty():
		return Ops.cut(h, row.art, row.shape, pending.hit.index, pending.hit.t)
	var size: Vector2 = pending.rect.size
	if minf(size.x, size.y) < 5.0*Giz.scale_ui():
		return L.pair("Протяните прямоугольник или овал по заливке.", "Drag a rectangle or ellipse across the fill.")
	var cutter := C.primitive(pending.rect, pending.xf.affine_inverse(), pending.ellipse, pending.doc)
	var parts = Difference.subtract(row.shape, cutter)
	if parts is String:
		return parts
	return Ops.save(h, row.art, row.shape, parts, L.pair("Вырезать из заливки", "Cut out of fill"))


func input(h, e) -> bool:
	if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT):
		if drag.is_empty():
			h.edit_screen.invoke("pick")
		else:
			cancel()
		return true
	if e is InputEventMouseMotion and not drag.is_empty():
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_update(e)
		else:
			cancel()
		return true
	if not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT:
		return false
	if e.pressed:
		if not e.double_click:
			_begin(h, e)
	elif not drag.is_empty():
		_update(e)
		if not drag.is_empty():
			var stroke: bool = not drag.hit.is_empty()
			message = _finish(h)
			if message.is_empty():
				message = L.pair("Два контура · V — выбор, N — узлы", "Two paths · V to select, N to edit") if stroke else L.pair("Вырез готов · N — узлы", "Cut complete · N to edit")
	if message != "":
		h.workspace.layers.status.text = message
	return true


func paint(h, canvas):
	if not canvas.has_method("gesture_view"):
		return
	if drag.is_empty():
		var row := _target(h)
		if not row.is_empty() and not row.shape.closed:
			var hit := _hit(row.shape, h.picking.art_canvas(row.art)*row.shape.matrix, canvas.last_pointer)
			if not hit.is_empty():
				Giz.ring(canvas, hit.point, Giz.HOT, 6)
		return
	var view: Transform2D = canvas.gesture_view()
	if not drag.hit.is_empty():
		Giz.ring(canvas, view*drag.hit.point, Giz.ACTIVE, 6)
	elif drag.has("poly"):
		var poly: PackedVector2Array = view * drag.poly
		canvas.draw_colored_polygon(poly.slice(0,-1), Color(Giz.ACTIVE, 0.15))
		canvas.draw_polyline(poly, Giz.INK, 4.0, true)
		canvas.draw_polyline(poly, Giz.ACTIVE, 2.0, true)
