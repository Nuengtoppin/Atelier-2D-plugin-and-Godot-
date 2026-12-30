@tool
extends RefCounted
const L=preload("localization.gd")
const Giz=preload("gizmos.gd")

enum { DETAIL, BROAD, FRAME }
enum { MOVE, SCALE, ROTATE }
var bar=HBoxContainer.new()
var level=OptionButton.new()
var strength=SpinBox.new()
var falloff=OptionButton.new()
var dx=SpinBox.new()
var dy=SpinBox.new()
var move_button=Button.new()
var radius=SpinBox.new()
var selected=[]
var available=[]
var start:Vector2
var cursor:Vector2
var pivot:Vector2
var boxing=false
var mode=MOVE
var base:PackedVector2Array
var influence:PackedFloat32Array
var layout=[]
var previous=[]
# Only a Warp lattice has ordered rows. Mesh and arbitrary selections stay axis aligned.
var frame_columns := 0

func setup(panel,host):
	panel.add_child(bar)
	for name in [L.pair("Узлы","Nodes"),L.pair("Грубо · 3×3","Broad · 3×3"),L.pair("Вся рамка","Frame")]:
		level.add_item(name)
	bar.add_child(level)
	radius.prefix=L.pair("Радиус ","Radius ")
	radius.suffix="%"
	radius.max_value=150
	radius.tooltip_text=L.pair("Влияние соседей в % длинной стороны. 0 — только выделение.","Falloff as % of longest side. 0 moves only selected points.")
	bar.add_child(radius)
	strength.prefix=L.pair("Сила ","Strength ")
	strength.suffix="%"
	strength.value=100
	strength.tooltip_text=L.pair("Сила влияния на соседей. Выбранные узлы идут за рукой.","Strength on neighbours. Selected handles always follow the pointer.")
	bar.add_child(strength)
	for name in [L.pair("Плавно","Smooth"),L.pair("Линейно","Linear"),L.pair("Мягкий край","Soft edge")]:falloff.add_item(name)
	bar.add_child(falloff)
	for field in [dx,dy]:
		field.prefix="ΔX " if field==dx else "ΔY "
		field.min_value=-10000
		field.max_value=10000
		field.step=0.1
		field.custom_minimum_size.x=96
		bar.add_child(field)
	move_button.text=L.pair("Сдвинуть","Move")
	move_button.tooltip_text=L.pair("Сдвиг выделения в координатах решётки, в пределах безопасного изгиба.","Move selected points in grid coordinates within the safe bend limit.")
	bar.add_child(move_button)
	level.tooltip_text=L.pair("Уровень ручек. Узлы, треугольники и веса сохраняются.","Handle level. Keeps all nodes, triangles and weights.")
	var label=Label.new()
	label.text=L.pair("Shift + узел / рамка · угол — масштаб · верх — поворот","Shift + node / box · corner scales · top rotates")
	label.clip_text=true
	label.tooltip_text=label.text
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(label)
	level.item_selected.connect(func(i):
		selected.clear()
		layout=[]
		radius.editable=i!=FRAME
		strength.editable=i!=FRAME
		falloff.disabled=i==FRAME
		radius.value=55 if i==BROAD else 0
		host.redraw_atelier())

# A sparse view over actual material vertices. Never resample stored weights.
func prepare(target,rest:PackedVector2Array,blocked:Array):
	var key=[target.get_instance_id(),rest,level.selected,blocked]
	if key==layout:return
	layout=key
	selected.clear()
	available.clear()
	var box=Rect2(rest[0],Vector2.ZERO)
	for p in rest:box=box.expand(p)
	if level.selected==DETAIL:
		for i in rest.size():
			if i not in blocked:available.append(i)
	else:
		var steps=2 if level.selected==BROAD else 1
		for y in steps+1:
			for x in steps+1:
				var goal=box.position+box.size*Vector2(x,y)/steps
				var best=INF
				var id=-1
				for i in rest.size():
					var d=rest[i].distance_squared_to(goal)
					if d<best:
						best=d
						id=i
				if id>=0 and id not in blocked and id not in available:available.append(id)
		if level.selected==FRAME:
			for i in rest.size():
				if i not in blocked:selected.append(i)

func bounds(pts):
	var box=Rect2(pts[selected[0]],Vector2.ZERO)
	for i in selected:box=box.expand(pts[i])
	return box

func frame_layout(pts: PackedVector2Array) -> Dictionary:
	var xf := Transform2D.IDENTITY
	if level.selected == FRAME and frame_columns > 1 and pts.size() >= frame_columns:
		var top := pts[frame_columns - 1] - pts[0]
		var axis := top + pts[-1] - pts[-frame_columns]
		if axis.is_zero_approx(): axis = top
		if not axis.is_zero_approx(): xf = Transform2D(axis.angle(), pts[0])
	var inverse := xf.affine_inverse()
	var box: Rect2 = bounds(pts if xf == Transform2D.IDENTITY else inverse * pts)
	var u: float = Giz.scale_ui()
	var center := box.get_center()
	return {
		"xf": xf, "box": box, "pivot": xf * center,
		"rotate": xf * Vector2(center.x, box.position.y - 24 * u),
		"scale": xf * (box.end + Vector2.ONE * 12 * u)
	}


func draw(overlay,pts):
	if selected.size()>1:
		var shape := frame_layout(pts)
		var xf: Transform2D = shape.xf
		var box: Rect2 = shape.box
		var u: float = Giz.scale_ui()
		if xf == Transform2D.IDENTITY:
			overlay.draw_rect(box, Color("63dbef"), false, 1.0)
		else:
			var corners := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y),
				box.end, Vector2(box.position.x, box.end.y), box.position])
			overlay.draw_polyline(xf * corners, Color("63dbef"), 1.0)
		overlay.draw_line(shape.rotate, shape.rotate + xf.y * 24 * u, Color("63dbef"), 1.0)
		Giz.ring(overlay, shape.rotate, Color("ffca70"), 6.0)
		overlay.draw_rect(Rect2(shape.scale - Vector2.ONE * 5 * u, Vector2.ONE * 10 * u), Color("ffca70"))
	for i in available:
		if i in selected:Giz.ring(overlay,pts[i],Color("ffca70"),7.0)
	if boxing:
		var rect=Rect2(start,cursor-start).abs()
		overlay.draw_rect(rect,Color("64e7fa32"))
		overlay.draw_rect(rect,Color("63dbef"),false,1.0)

func press(e,pts:PackedVector2Array,blocked:Array,hit:int,brush_radius:=-1.0):
	start=e.position
	cursor=start
	base=pts
	mode=MOVE
	previous=selected.duplicate()
	if selected.size() > 1 and (not e.shift_pressed or (level.selected == FRAME and frame_columns > 1)):
		var shape := frame_layout(pts)
		pivot = shape.pivot
		var u: float = Giz.scale_ui()
		if start.distance_to(shape.scale) < 9 * u: mode = SCALE
		elif start.distance_to(shape.rotate) < 9 * u: mode = ROTATE
		if mode != MOVE: hit = selected[0]
		elif level.selected == FRAME and shape.box.has_point(shape.xf.affine_inverse() * start): hit = selected[0]
	if hit<0:
		if level.selected==FRAME:return -1
		if not e.shift_pressed:selected.clear()
		boxing=e.shift_pressed
		return -1
	if level.selected!=FRAME and mode==MOVE:
		if e.shift_pressed and hit in selected:
			selected.erase(hit)
			return -1
		if hit not in selected:
			if not e.shift_pressed:selected.clear()
			selected.append(hit)
	if selected.is_empty():return -1
	weights_for(pts,blocked,brush_radius)
	return hit

func numeric(pts,blocked,brush_radius:=-1.0):
	if boxing or selected.is_empty() or (dx.value==0 and dy.value==0):return false
	start=Vector2.ZERO
	mode=MOVE
	base=pts
	weights_for(pts,blocked,brush_radius)
	return true

# A Mesh passes its posed owner-space vertices and axes. Rotation must
# not shrink the brush. Warp keeps its existing canvas-space convention.
func radius_in_pixels(pts:PackedVector2Array,xf:=Transform2D.IDENTITY) -> float:
	var area:=Rect2(pts[0],Vector2.ZERO)
	for p in pts:area=area.expand(p)
	return radius.value*maxf(area.size.x*xf.x.length(),area.size.y*xf.y.length())*0.01

func weights_for(pts,blocked,r:=-1.0):
	if r<0.0:r=radius_in_pixels(pts)
	influence.resize(pts.size())
	influence.fill(0.0)
	for i in pts.size():
		if i in blocked:continue
		if i in selected:influence[i]=1.0
		elif r>0:
			var distance=r
			for j in selected:distance=minf(distance,pts[i].distance_to(pts[j]))
			influence[i]=brush_weight(distance,r)

func brush_weight(distance: float, r: float) -> float:
	if r <= 0.0 or distance >= r:return 0.0
	var weight := 1.0 - smoothstep(0.0, r, distance)
	if falloff.selected == 1:weight = 1.0 - distance / r
	elif falloff.selected == 2:weight *= weight
	return weight * strength.value * 0.01

func box_event(e):
	if not boxing:return false
	if e is InputEventMouseMotion or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed):
		cursor=e.position
		var rect=Rect2(start,cursor-start).abs()
		selected=previous.duplicate()
		for i in available:
			if rect.has_point(base[i]) and i not in selected:selected.append(i)
		if e is InputEventMouseButton:boxing=false
		elif (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0:cancel()
		return true
	return false

func cancel():
	if boxing:selected=previous
	boxing=false

func linear_at(point: Vector2) -> Transform2D:
	var ray := start - pivot
	if mode == ROTATE:
		return Transform2D(ray.angle_to(point - pivot), Vector2.ZERO)
	if mode == SCALE:
		var ratio := maxf(0.02, point.distance_to(pivot) / maxf(ray.length(), 0.01))
		return Transform2D.IDENTITY.scaled(Vector2.ONE * ratio)
	return Transform2D.IDENTITY


func changes(p:Vector2,xf:Transform2D,axis=false)->PackedVector2Array:
	var d=p-start
	if axis:d[0 if absf(d.x)<absf(d.y) else 1]=0
	var inv=xf.affine_inverse()
	var linear := linear_at(p)
	var result:=PackedVector2Array()
	for i in base.size():
		var move=d
		if mode != MOVE:
			var ray := base[i] - pivot
			move = linear * ray - ray
		result.append(inv.basis_xform(move)*influence[i])
	return result
