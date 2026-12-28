@tool
extends RefCounted

const L=preload("localization.gd")
const PRESETS=[[0.0,0.0],[0.75,55.0],[2.5,0.0]]
var simplicity=0.75
var smoothing=0.0
var preserve=true
var preset=1
var dialog:ConfirmationDialog
var modes:OptionButton
var tolerance:SpinBox
var amount:SpinBox
var corners:CheckBox

func _init():
	var config=EditorInterface.get_editor_settings().get_project_metadata("atelier_pen","pencil_options",{})
	preset=clampi(config.get("preset",preset),0,2)
	simplicity=clampf(config.get("tolerance",simplicity),0,12)
	smoothing=clampf(config.get("amount",smoothing),0,100)
	preserve=config.get("corners",preserve)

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
		dialog.confirmed.connect(accept)
		parent.add_child(dialog)
	modes.select(preset)
	choose(preset)
	tolerance.value=simplicity
	amount.value=smoothing
	corners.button_pressed=preserve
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
	tolerance.value=PRESETS[i][0]
	amount.value=PRESETS[i][1]
	amount.editable=i==1
	tolerance.editable=i==1
	corners.disabled=i!=1

func accept():
	preset=modes.selected
	simplicity=tolerance.value
	smoothing=amount.value
	preserve=corners.button_pressed
	EditorInterface.get_editor_settings().set_project_metadata("atelier_pen","pencil_options",{
		"preset":preset,"tolerance":simplicity,"amount":smoothing,"corners":preserve})

# Iterative Douglas-Peucker in the original press view. A later zoom does
# not change the distance threshold or either endpoint.
func simplify(samples: PackedVector2Array) -> PackedVector2Array:
	if samples.size() < 3 or preset == 0 or simplicity == 0:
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
	var gain=smoothing*0.01 if preset==1 else 0.0
	var corrected=points.duplicate()
	for i in range(1,points.size()-1):
		if preserve and sharp(points,i):continue
		corrected[i]=points[i].lerp((points[i-1]+points[i+1])*0.5,gain*0.5)
	for i in corrected.size():
		var a=corrected[i]
		var incoming=Vector2.ZERO
		var outgoing=Vector2.ZERO
		if i>0 and i+1<corrected.size() and gain>0.0 and not (preserve and sharp(points,i)):
			var left=a-corrected[i-1]
			var right=corrected[i+1]-a
			var tangent=(left.normalized()+right.normalized()).normalized()*gain/3.0
			incoming=inverse.basis_xform(-tangent*left.length())
			outgoing=inverse.basis_xform(tangent*right.length())
		c.add_point(inverse*a,incoming,outgoing)
