@tool
extends RefCounted

# Both key editors work in the same pre-Warp canvas plane. A gesture freezes
# that plane and its selection until release, never touching the document.
const L = preload("localization.gd")
const Gesture = preload("gesture.gd")
enum { POINT, HANDLE, MOVE, ROTATE, SCALE, WIDTH, HEIGHT }
var row = HBoxContainer.new()
var tool = OptionButton.new()
var clear = Button.new()
var info = Label.new()
var selected = {}

func setup(panel, redraw):
	panel.add_child(row)
	row.add_child(tool)
	for label in [L.pair("Узлы", "Points"), L.pair("Ручки", "Handles"),
			L.pair("Переместить", "Move"), L.pair("Повернуть", "Rotate"),
			L.pair("Масштаб", "Scale"), L.pair("Ширина", "Width"), L.pair("Высота", "Height")]:
		tool.add_item(label)
	tool.item_selected.connect(func(_i): update(); redraw.call())
	clear.text = L.pair("Вся форма", "Whole form")
	clear.pressed.connect(func(): selected.clear(); update(); redraw.call())
	row.add_child(clear)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.clip_text = true
	row.add_child(info)
	reset()

func reset():
	selected.clear()
	tool.select(POINT)
	update()

func update():
	var count = 0
	for points in selected.values(): count += points.size()
	clear.disabled = not count
	var message = L.pair("Shift + щелчок выбирает узлы. Тяните внутри для сдвига.", "Shift-click points. Drag inside to move.")
	if tool.selected == HANDLE:
		message = L.pair("Тяните конец ручки Bézier.", "Drag a Bézier handle tip.")
	elif tool.selected >= MOVE:
		message = (L.pair("Узлов выбрано %d", "%d points selected") % count if count else L.pair("Все участники", "All members"))
		if tool.selected > MOVE: message += L.pair(" · тяните от края вокруг центра", " · drag from an edge around the center")
	info.text = message
	info.tooltip_text = message

func toggle(a, i):
	var points = selected.get(a, [])
	if points.has(i): points.erase(i)
	else: points.append(i)
	if points.is_empty(): selected.erase(a)
	else: selected[a] = points
	update()

func draw(o, a, s, xf, pts):
	var curve = a.pose_curve(s)
	for i in pts.size():
		if selected.get(a, []).has(i):
			o.draw_arc(pts[i], 8, 0, TAU, 24, Color("ffbc45"), 2)
		if tool.selected != HANDLE: continue
		for vector in [curve.get_point_in(i),curve.get_point_out(i)]:
			if vector.is_zero_approx(): continue
			var tip = pts[i] + xf.basis_xform(vector)
			o.draw_line(pts[i], tip, Color("ffe184"), 1.5)
			o.draw_rect(Rect2(tip-Vector2(4,4),Vector2(8,8)), Color("ffe184"))

func begin(e, items, hit):
	var mode = tool.selected
	var parts = []
	var box
	var handle = -1
	var best = 9.0
	for item in items:
		var a = item.art
		var s = item.shape
		var curve = a.pose_curve(s)
		var xf = item.xf
		var pts = xf * item.anchors
		if mode == HANDLE:
			for i in pts.size():
				for side in 2:
					var v = curve.get_point_in(i) if side == 0 else curve.get_point_out(i)
					var d = e.position.distance_to(pts[i] + xf.basis_xform(v))
					if not v.is_zero_approx() and d < best:
						best = d
						handle = i*2 + side
						parts = [item]
			continue
		var indices = range(pts.size())
		if mode == POINT and hit.is_empty():
			if not s.closed or not Geometry2D.is_point_in_polygon(e.position, pts): continue
			# Interior drag in point mode moves a single drawing.
			parts.clear()
		elif mode == POINT and not selected.get(hit.art, []).has(hit.point):
			if hit.art != a: continue
			indices = [hit.point]
		elif selected:
			indices = selected.get(a, []).duplicate()
		if indices.is_empty(): continue
		if Gesture.joined(s) and indices.has(0) and not indices.has(pts.size()-1):
			indices.append(pts.size()-1)
		item.indices = indices
		item.curve = curve
		for i in indices:
			box = Rect2(pts[i], Vector2.ZERO) if box == null else box.expand(pts[i])
		parts.append(item)
	if parts.is_empty(): return {}
	var pivot = box.get_center() if box != null else Vector2.ZERO
	return {"mode":mode, "start":e.position, "parts":parts, "pivot":pivot, "handle":handle}

func evaluate(drag, p):
	var mode = drag.mode
	var start = drag.start - drag.pivot
	var end = p - drag.pivot
	var basis = Transform2D.IDENTITY
	if mode == ROTATE:
		basis = Transform2D(start.angle_to(end), Vector2.ZERO)
	elif mode >= SCALE:
		var scale = end.length()/maxf(start.length(), 1.0)
		if mode == WIDTH: scale = end.x/start.x if absf(start.x)>1 else 1.0
		if mode == HEIGHT: scale = end.y/start.y if absf(start.y)>1 else 1.0
		scale = clampf(scale, 0.01, 100.0)
		basis = basis.scaled(Vector2(1.0 if mode==HEIGHT else scale, 1.0 if mode==WIDTH else scale))
	var result = {}
	for part in drag.parts:
		var inv = part.xf.affine_inverse()
		var points = {}
		var handles = {}
		if mode == HANDLE:
			handles[drag.handle] = inv.basis_xform(p-drag.start)
		else:
			for i in part.indices:
				if mode <= MOVE:
					points[i] = inv.basis_xform(p-drag.start)
					continue
				var arm = part.xf * part.anchors[i] - drag.pivot
				points[i] = inv.basis_xform(basis*arm-arm)
				for side in 2:
					var v = part.curve.get_point_in(i) if side == 0 else part.curve.get_point_out(i)
					handles[i*2+side] = inv.basis_xform(basis * part.xf.basis_xform(v)) - v
		result[part.art] = {"points":points,"handles":handles}
	return result
