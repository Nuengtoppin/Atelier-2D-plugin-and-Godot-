@tool
extends RefCounted
const L10n = preload("localization.gd")

const Art=preload("../runtime/art.gd")
const Contour=preload("contour.gd")
const Giz=preload("gizmos.gd")
var host
var magnet=Button.new()
var radius=SpinBox.new()
var options=MenuButton.new()
var grid_step=SpinBox.new()
var anchors=true
var segments=true
var grid=false
var marker=Vector2.INF
var kind=""

func setup(plugin,row):
	host=plugin
	magnet.text=L10n.t("Магнит")
	magnet.toggle_mode=true
	magnet.tooltip_text=L10n.t("Магнит (Alt+M) для создания/перемещения узла. Не создаёт шов, соединение или зависимость.")
	row.add_child(magnet)
	magnet.toggled.connect(func(_on):clear())
	radius.min_value=2
	radius.max_value=48
	radius.step=1
	radius.value=12
	radius.suffix=" px"
	radius.custom_minimum_size.x=65
	radius.tooltip_text=L10n.t("Радиус захвата в экранных пикселях")
	row.add_child(radius)
	options.text=L10n.t("Цели ▾")
	options.tooltip_text=L10n.t("Отдельные цели магнита")
	row.add_child(options)
	var popup=options.get_popup()
	for s in [L10n.t("Опорные точки"),L10n.t("Линии (кривые)"),L10n.t("Сетка сцены")]:popup.add_check_item(s)
	popup.set_item_checked(0,true)
	popup.set_item_checked(1,true)
	popup.hide_on_checkable_item_selection=false
	popup.index_pressed.connect(func(i):
		popup.set_item_checked(i,not popup.is_item_checked(i))
		anchors=popup.is_item_checked(0)
		segments=popup.is_item_checked(1)
		grid=popup.is_item_checked(2)
		grid_step.visible=grid
		clear())
	grid_step.min_value=1
	grid_step.max_value=1000
	grid_step.step=1
	grid_step.value=20
	grid_step.custom_minimum_size.x=64
	grid_step.tooltip_text=L10n.t("Шаг сетки в координатах сцены")
	grid_step.hide()
	row.add_child(grid_step)

func clear():
	marker=Vector2.INF
	kind=""
	if is_instance_valid(host):host.update_overlays()

# Reuse the exact authored anchor in the same coordinate space. A round
# trip through screen pixels can open a microscopic gap in a fill boundary.
func point(p,skip_art=null,skip_id="",local_to_screen=null):
	marker=Vector2.INF
	kind=""
	if not magnet.button_pressed:return local_to_screen.affine_inverse()*p if local_to_screen!=null else p
	var scene=EditorInterface.get_edited_scene_root()
	if not is_instance_valid(scene):return local_to_screen.affine_inverse()*p if local_to_screen!=null else p
	var best=float(radius.value)+0.00001
	var canvas=host.edit_screen.canvas
	if host.edit_screen.active and canvas.routing:best*=canvas.press_camera.x.length()/canvas.zoom
	var result=p
	var exact=Vector2.INF
	# Snap in screen space, to authored curve positions. Ignore hidden,
	# protected or genuinely deformed drawings; no inferred topology.
	for a in host.picking.artwork():
		if not a is Art or a.has_warp() or a.skin_owner()!=null or not a.parameters.is_empty() or not a.effects.is_empty() or not a.seam_rules.is_empty() or a.has_surface():continue
		for s in a.document.get("shapes",[]):
			if not s.curve or s.curve.point_count<1 or (a==skip_art and s.svg_id==skip_id):continue
			if a.preview_layer!="" and (s.layers.is_empty() or s.layers[0]!=a.preview_layer):continue
			if s.fill.a<=0.0 and (s.stroke.a<=0.0 or s.width<=0):continue
			var xf=host.canvas_for(a)*s.matrix
			if anchors:
				for i in Contour.count(s):
					var q=xf*s.curve.get_point_position(i)
					var d=p.distance_to(q)
					if d<best:
						best=d
						result=q
						kind=L10n.t("Узел")
						exact=s.curve.get_point_position(i) if local_to_screen!=null and xf==local_to_screen else Vector2.INF
			if segments:
				for edge in Giz.Heat.count(s):
					var controls=Giz.segment_controls(s,xf,edge)
					if not Giz.hull_intersects(controls,Rect2(p-Vector2.ONE*best,Vector2.ONE*best*2)):continue
					var q=nearest_cubic(controls,p)
					var d=p.distance_to(q)
					if d<best and (kind!=L10n.t("Узел") or d<best-3.0):
						best=d
						result=q
						kind=L10n.t("Кривая")
	if grid and scene is Node2D:
		var x=host.viewport_for(scene)
		if absf(x.determinant())>0.000001:
			var q=x*((x.affine_inverse()*p).snapped(Vector2.ONE*grid_step.value))
			if p.distance_to(q)<best:
				result=q
				kind=L10n.t("Сетка")
	if kind!="":marker=result
	if local_to_screen!=null:
		if exact.is_finite() and kind==L10n.t("Узел"):return exact
		return local_to_screen.affine_inverse()*result
	return result

# Stationary points of squared distance satisfy (B-p) dot B' = 0.
# Multiply the cubic and quadratic in Bernstein form. Sign variation
# bounds roots on each half, even on loops where one Newton seed fails.
static func _isolate(coef: PackedFloat64Array, lo: float, hi: float, roots: Array) -> void:
	var positive := false
	var negative := false
	for x in coef:
		positive = positive or x>0
		negative = negative or x<0
	if not positive or not negative:return
	var mid := (lo+hi)*0.5
	if hi-lo<1.0e-8:
		roots.append(mid)
		return
	var row := coef.duplicate()
	var left := coef.duplicate()
	var right := coef.duplicate()
	for level in range(1,6):
		for i in 6-level:row[i]=(row[i]+row[i+1])*0.5
		left[level]=row[0]
		right[5-level]=row[5-level]
	if row[0]==0.0:roots.append(mid)
	_isolate(left,lo,mid,roots)
	_isolate(right,mid,hi,roots)

static func nearest_cubic(c: Array, p: Vector2) -> Vector2:
	var coef := PackedFloat64Array()
	coef.resize(6)
	const BINOM3 = [1,3,3,1]
	const BINOM2 = [1,2,1]
	const BINOM5 = [1,5,10,10,5,1]
	for i in 4:
		var r: Vector2 = c[i]-p
		for j in 3:
			var d: Vector2 = c[j+1]-c[j]
			coef[i+j]+=(r.x*d.x+r.y*d.y)*BINOM3[i]*BINOM2[j]/BINOM5[i+j]
	var roots := [1.0]
	_isolate(coef,0.0,1.0,roots)
	var result: Vector2 = c[0]
	for t in roots:
		var q: Vector2 = c[0].bezier_interpolate(c[1],c[2],c[3],t)
		if p.distance_squared_to(q)<p.distance_squared_to(result):result=q
	return result

func paint(overlay):
	if not magnet.button_pressed or not marker.is_finite():return
	var display=overlay.gesture_view()*marker if overlay.has_method("gesture_view") else marker
	overlay.draw_circle(display,4,Color("193147"),false,3,true)
	overlay.draw_circle(display,4,Color("ffb64f"),false,1.5,true)
