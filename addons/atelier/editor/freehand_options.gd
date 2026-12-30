@tool
extends RefCounted

const L=preload("localization.gd")
const PRESETS=[[0.0,0.0],[0.75,55.0],[2.5,0.0]]
var simplicity=0.75
var smoothing=PRESETS[1][1]
var preserve=true
var preset=1
var dialog:ConfirmationDialog
var modes:OptionButton
var tolerance:SpinBox
var amount:SpinBox
var corners:CheckBox
var pressure:CheckBox
var pressure_enabled:=false
# The two fixed presets never own the user's Smooth settings.
var smooth_values := Vector2(PRESETS[1][0], PRESETS[1][1])
var pending_smooth := Vector2.ZERO

func _init():
	var config=EditorInterface.get_editor_settings().get_project_metadata("atelier_pen","pencil_options",{})
	load_options(config)

func load_options(config):
	preset=clampi(config.get("preset",preset),0,2)
	simplicity=clampf(config.get("tolerance",simplicity),0,12)
	smoothing=clampf(config.get("amount",smoothing),0,100)
	preserve=config.get("corners",preserve)
	pressure_enabled=config.get("pressure",false)
	if preset == 1:
		smooth_values = Vector2(simplicity, smoothing)
	elif config.get("smooth") is Vector2:
		smooth_values = config.smooth.clamp(Vector2.ZERO, Vector2(12, 100))

func open(parent):
	if not is_instance_valid(dialog):
		dialog=ConfirmationDialog.new()
		dialog.title=L.pair("Карандаш","Pencil")
		var pane=VBoxContainer.new()
		pane.custom_minimum_size.x=270
		dialog.add_child(pane)
		modes=OptionButton.new()
		pane.add_child(modes)
		for name in [L.pair("Точный","Precise"),L.pair("Сглаженный","Smooth"),L.pair("Прямой отрезок","Straight line")]:modes.add_item(name)
		modes.allow_reselect=true
		modes.item_selected.connect(choose)
		tolerance=field(pane,L.pair("Упрощение","Simplify"),12,0.05,"px")
		amount=field(pane,L.pair("Сглаживание","Smoothing"),100,1,"%")
		corners=CheckBox.new()
		corners.text=L.pair("Сохранить резкие углы","Keep sharp corners")
		pane.add_child(corners)
		pressure=CheckBox.new()
		pressure.text=L.pair("Толщина по нажиму пера","Pen pressure controls width")
		pressure.tooltip_text=L.pair("При изменении нажима — от 10 до 100% толщины. Изменить профиль можно инструментом «Ширина».","Varying pressure uses 10–100% of the stroke width. Edit it with the Width tool.")
		pane.add_child(pressure)
		dialog.confirmed.connect(accept)
		parent.add_child(dialog)
	modes.select(preset)
	pending_smooth = Vector2(simplicity, smoothing) if preset == 1 else smooth_values
	amount.editable = false
	choose(preset)
	corners.button_pressed=preserve
	pressure.button_pressed=pressure_enabled
	pressure.disabled=draw_fill
	dialog.popup_centered()

func field(parent,title,limit,step,suffix):
	var row=HBoxContainer.new()
	var label=Label.new()
	var spin=SpinBox.new()
	label.text=title
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	row.add_child(label)
	row.add_child(spin)
	spin.min_value=0
	spin.max_value=limit
	spin.step=step
	spin.suffix=suffix
	return spin

func choose(i):
	if amount.editable:
		pending_smooth = Vector2(tolerance.value, amount.value)
	tolerance.value = pending_smooth.x if i == 1 else PRESETS[i][0]
	amount.value = pending_smooth.y if i == 1 else PRESETS[i][1]
	amount.editable=i==1
	tolerance.editable=i==1
	corners.disabled=i!=1

func accept():
	preset=modes.selected
	simplicity=tolerance.value
	smoothing=amount.value
	smooth_values = Vector2(simplicity, smoothing) if preset == 1 else pending_smooth
	preserve=corners.button_pressed
	pressure_enabled=pressure.button_pressed
	EditorInterface.get_editor_settings().set_project_metadata("atelier_pen","pencil_options",snapshot())

func snapshot() -> Dictionary:
	var smooth = Vector2(simplicity, smoothing) if preset == 1 else smooth_values
	return {
		"preset":preset,"tolerance":simplicity,"amount":smoothing,"smooth":smooth,"corners":preserve,"pressure":pressure_enabled}

# Iterative Douglas-Peucker in the original press view. A later zoom does
# not change the distance threshold or either endpoint.
func simplify(samples: PackedVector2Array) -> PackedVector2Array:
	# The cubic fitter needs every original sample to bound the final error.
	if samples.size() < 3 or preset == 0 or simplicity == 0 or (preset==1 and smoothing>0):
		return samples.duplicate()
	if preset == 2:
		return PackedVector2Array([samples[0], samples[-1]])

	var keep := PackedByteArray()
	keep.resize(samples.size())
	keep[0] = 1
	keep[-1] = 1
	var spans: Array[Vector2i] = [Vector2i(0, samples.size() - 1)]
	while not spans.is_empty():
		var span: Vector2i = spans.pop_back()
		var a := samples[span.x]
		var b := samples[span.y]
		var best: float = simplicity * simplicity
		var split := -1
		for i in range(span.x + 1, span.y):
			var q := a if a == b else Geometry2D.get_closest_point_to_segment(samples[i], a, b)
			var distance := samples[i].distance_squared_to(q)
			if distance > best:
				split = i
				best = distance
		if split >= 0:
			keep[split] = 1
			spans.append(Vector2i(span.x, split))
			spans.append(Vector2i(split, span.y))

	var points := PackedVector2Array()
	for i in samples.size():
		if keep[i]:
			points.append(samples[i])
	return points

func sharp(points,i):
	var prev=points[i]-points[i-1]
	var next=points[i+1]-points[i]
	return absf(prev.angle_to(next))>deg_to_rad(50)

func build(c,points,inverse):
	# A straight gesture always uses both original endpoints. Smoothing
	# works in the camera of the press, independent of later pan and zoom.
	if preset==2:
		c.add_point(inverse*points[0])
		c.add_point(inverse*points[-1])
		return
	if preset==1 and smoothing>0 and simplicity>0 and points.size()>2:
		fit(c,points,inverse)
		return
	for p in points:c.add_point(inverse*p)

# Fit in press pixels. Chord-length time makes the error test independent
# of tablet sample frequency. The endpoints of each span are fixed.
static func _candidate(p: PackedVector2Array, a: int, b: int, times: PackedFloat64Array, gain: float) -> Array:
	var left := (p[b]-p[a])/3.0
	var right := -left
	var xx := 0.0
	var xy := 0.0
	var yy := 0.0
	var u := Vector2.ZERO
	var v := Vector2.ZERO
	var length := times[b]-times[a]
	if length<=0.0:return [left,right]
	for i in range(a+1,b):
		var t := (times[i]-times[a])/length
		var x := 3*t*(1-t)*(1-t)
		var y := 3*t*t*(1-t)
		var offset := p[i]-p[a].lerp(p[b],t)
		xx+=x*x
		xy+=x*y
		yy+=y*y
		u+=x*offset
		v+=y*offset
	var det := xx*yy-xy*xy
	if det>1e-10:
		left+=(u*yy-v*xy)*(gain/det)
		right+=(v*xx-u*xy)*(gain/det)
	elif xx+yy>1e-10:
		left+=u*(gain/(xx+yy))
		right+=v*(gain/(xx+yy))
	return [left,right]

# Each raw sample interval is a line. Compare its four cubic controls
# with the exact restricted cubic's controls. Their difference is itself
# a Bezier curve inside the convex hull of those four residuals.
static func _split(p: PackedVector2Array, a: int, b: int, times: PackedFloat64Array, handles: Array, tolerance_px: float) -> int:
	var length := times[b]-times[a]
	if length<=0.0:return -1
	var q := p[a]
	var slope: Vector2 = handles[0]*3.0
	var x: Vector2 = p[a]+handles[0]
	var y: Vector2 = p[b]+handles[1]
	var best := tolerance_px*tolerance_px
	var cut := -1
	for i in range(a+1,b+1):
		var t := (times[i]-times[a])/length
		var dt := (times[i]-times[i-1])/(3.0*length)
		var end := p[a].bezier_interpolate(x,y,p[b],t)
		var tangent := p[a].bezier_derivative(x,y,p[b],t)
		var step := (p[i]-p[i-1])/3.0
		var error := maxf(end.distance_squared_to(p[i]),maxf(
			(q+slope*dt).distance_squared_to(p[i-1]+step),
			(end-tangent*dt).distance_squared_to(p[i]-step)))
		if error>best:
			best=error
			cut=mini(i,b-1)
		q=end
		slope=tangent
	return cut

func fit(c: Curve2D, p: PackedVector2Array, inverse: Transform2D):
	var times := PackedFloat64Array()
	times.resize(p.size())
	var cuts := [0]
	for i in range(1,p.size()):
		times[i]=times[i-1]+p[i-1].distance_to(p[i])
		if preserve and i<p.size()-1 and sharp(p,i):cuts.append(i)
	cuts.append(p.size()-1)
	var spans: Array[Vector2i]=[]
	for i in range(cuts.size()-1,0,-1):spans.append(Vector2i(cuts[i-1],cuts[i]))
	c.add_point(inverse*p[0])
	while not spans.is_empty():
		var span: Vector2i=spans.pop_back()
		var a := span.x
		var b := span.y
		if b-a==1:
			c.add_point(inverse*p[b])
			continue
		var handles := _candidate(p,a,b,times,smoothing*0.01)
		var cut := _split(p,a,b,times,handles,simplicity)
		if cut>=0:
			# Avoid quadratic behaviour on noisy sequences.
			var margin := maxi(1,(b-a)>>3)
			cut=clampi(cut,a+margin,b-margin)
			spans.append(Vector2i(cut,b))
			spans.append(Vector2i(a,cut))
		else:
			c.set_point_out(c.point_count-1,inverse.basis_xform(handles[0]))
			c.add_point(inverse*p[b],inverse.basis_xform(handles[1]))

# Tablet pressure is sampled separately from geometry. A long straight
# segment can carry interior width controls without extra curve anchors.
const Profile=preload("../runtime/ink_profile.gd")
var pressures:=PackedFloat32Array()
var varying:=false

func begin_pressure():
	pressures.clear()
	varying=false

func record_pressure(value: float):
	if not pressure_enabled:return
	# Godot can report constant 0 or 1 for a mouse. Neither should
	# manufacture a variable-width profile.
	var p:=clampf(value,0.0,1.0) if is_finite(value) else 0.0
	if pressures.is_empty():pressures.append(p)
	pressures.append(p)
	if absf(pressures[0]-p)>0.01:varying=true

func apply_pressure(shape, samples: PackedVector2Array, inverse: Transform2D):
	if not pressure_enabled or not varying or pressures.size()<3:return
	var distances:=PackedFloat64Array()
	distances.resize(samples.size())
	for i in range(1,samples.size()):
		distances[i]=distances[i-1]+inverse.basis_xform(samples[i]-samples[i-1]).length()
	if distances[-1]<=0:return
	var lengths=Profile.lengths(shape)
	var last:=samples.size()-1
	var keep: Array[int]=[0,last]
	# Add the strongest remaining change first, up to 64 editable pins.
	while keep.size()<64:
		var worst:=0.025
		var index:=-1
		for j in range(1,keep.size()):
			var a:=keep[j-1]
			var b:=keep[j]
			var span:=distances[b]-distances[a]
			if span<=0:continue
			for i in range(a+1,b):
				var t:=(distances[i]-distances[a])/span
				var guess:=lerpf(pressures[a],pressures[mini(b,pressures.size()-1)],t)
				var error:=absf(pressures[i]-guess)
				if error>worst:
					worst=error
					index=i
		if index<0:break
		keep.insert(keep.bsearch(index),index)
	var pins: Array=[]
	for i in keep:
		var factor:=lerpf(0.1,1.0,pressures[mini(i,pressures.size()-1)])
		var t:=Profile.at_arc(lengths,lengths[-1]*distances[i]/distances[-1])
		pins.append(Profile.new_pin(shape,t,Vector3(factor,factor,1)))
	shape.line_style["profile"]=pins
	shape.line_style["smooth"]=false

# Uniform circular nib. Offset the fitted centerline in layer coordinates
# with Godot's polygon union. Commit only one exterior and strictly nested
# holes. The drawing preview renders this same Shape, including even-odd ink.
const DisplayCurve=preload("../runtime/render_curve.gd")
var draw_fill:=false

func quick_preset(index):
	if index == preset or index < 0 or index >= PRESETS.size():return
	if preset == 1:
		smooth_values = Vector2(simplicity, smoothing)
	preset = index
	simplicity = smooth_values.x if index == 1 else PRESETS[index][0]
	smoothing = smooth_values.y if index == 1 else PRESETS[index][1]

func footprint(shape,frame):
	var radius=shape.width*0.5
	var c=shape.curve
	if not is_finite(radius) or radius<0.125 or radius>512 or c.point_count<2 or c.point_count>512:return null
	var path=PackedVector2Array([c.get_point_position(0)])
	var detail=clampf(maxf(frame.x.length(),frame.y.length()),4,32)
	var metric=Transform2D.IDENTITY.scaled(Vector2.ONE*detail)
	for i in c.point_count-1:
		var a=c.get_point_position(i)
		var b=c.get_point_position(i+1)
		var p=a+c.get_point_out(i)
		var q=b+c.get_point_in(i+1)
		for v in [a,b,p,q]:
			if not v.is_finite() or v.length_squared()>1e12:return null
		var segment=DisplayCurve.segment(a,p,q,b,metric)
		for j in range(1,segment.size()):
			if segment[j].distance_squared_to(path[-1])>0.00000001:path.append(segment[j])
		if path.size()>512:return null
	if path.size()<2:return null
	# Godot offsets use a fixed 0.25-unit arc tolerance. Work relative to the
	# first point in display units to bound cap error at the same scale as the fit.
	var origin: Vector2 = path[0]
	for i in path.size():
		path[i] = (path[i] - origin) * detail
	var rings = Geometry2D.offset_polyline(path, radius * detail, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	if rings.is_empty() or rings.size()>9:return null
	var outer=-1
	var count=0
	var seen={}
	for i in rings.size():
		var ring=rings[i]
		count+=ring.size()
		if ring.size()<3 or count>1024:return null
		for j in ring.size():
			var p: Vector2 = origin + ring[j] / detail
			if not p.is_finite() or seen.has(p):return null
			seen[p]=true
			ring[j] = p
		rings[i] = ring
		if not Geometry2D.is_polygon_clockwise(ring):
			if outer!=-1:return null
			outer=i
	if outer<0:return null
	if rings.size()>1:
		if preload("../runtime/svg_fill.gd").tessellate(rings,true).is_empty():return null
	elif Geometry2D.triangulate_polygon(rings[outer]).is_empty():return null
	for i in rings.size():
		var ring=rings[i]
		if i!=outer and not Geometry2D.is_point_in_polygon(ring[0],rings[outer]):return null
		var curve=Curve2D.new()
		for p in ring:curve.add_point(p)
		curve.add_point(ring[0])
		if i==outer:shape.curve=curve
		else:
			shape.compound_curves.append(curve)
			shape.compound_closed.append(1)
	shape.closed=true
	shape.even_odd=rings.size()>1
	shape.fill=shape.stroke
	shape.stroke=Color.TRANSPARENT
	shape.width=0
	shape.line_style={}
	shape.point_ids=PackedStringArray()
	shape.ensure_ids()
	return shape
