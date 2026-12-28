@tool
extends HBoxContainer
## Mirrors the same CanvasItem.modulate alpha as the Inspector and clip channels.
## Only the dragged node is previewed. Children inherit tint in the renderer.
const L10n=preload("localization.gd")

var layers
var slider=HSlider.new()
var number=SpinBox.new()
var empty := Label.new()
var target:CanvasItem
var drag={}
var cancelled=false
var elapsed=0.0

func setup(panel):
	layers=panel
	var caption=Label.new()
	var title=L10n.pair("Непрозрачность","Opacity")
	caption.text=title
	resized.connect(func():
		var width=size.x/EditorInterface.get_editor_scale()
		caption.text=title if width>=345 else L10n.pair("Непрозр.","Opacity")
		caption.visible=width>=226)
	caption.clip_text=true
	# Keep the dock shrinkable even when a vertical scrollbar appears.
	caption.custom_minimum_size.x=0
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	caption.mouse_filter=Control.MOUSE_FILTER_PASS
	add_child(caption)
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x=38*EditorInterface.get_editor_scale()
	slider.scrollable=false
	add_child(slider)
	number.suffix="%"
	# Include the decimal digit, suffix and step arrows at 100.0%.
	number.custom_minimum_size.x=108*EditorInterface.get_editor_scale()
	add_child(number)
	empty.text = L10n.pair("Выберите слой", "Choose one layer")
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.clip_text = true
	empty.mouse_filter = Control.MOUSE_FILTER_PASS
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty.custom_minimum_size = Vector2(114, 33) * EditorInterface.get_editor_scale()
	add_child(empty)
	_show_target(false)
	for control in [slider,number]:
		control.min_value=0
		control.max_value=100
		control.step=0.1
		control.accessibility_name=title
		control.editable=false
	var hint=title+" · "+L10n.pair(
		"Modulate → A. В группе умножает альфа-канал каждого рисунка. На пересечении они по-прежнему накладываются.",
		"Modulate → A. A group multiplies each drawing’s alpha. Overlapping drawings still blend individually.")
	for control in [caption,slider,number,number.get_line_edit()]:control.tooltip_text=hint
	slider.drag_started.connect(start)
	slider.drag_ended.connect(finish)
	slider.value_changed.connect(func(percent):
		if not cancelled:adjust(percent))
	number.value_changed.connect(adjust)
	visibility_changed.connect(func():
		if not is_visible_in_tree():cancel())

func writable():
	if not is_instance_valid(target) or not target.is_inside_tree() or not layers.alive:return false
	if layers.scene!=EditorInterface.get_edited_scene_root() or layers.protected(target):return false
	var selected=EditorInterface.get_selection().get_selected_nodes()
	if selected.size()!=1 or selected[0]!=target:return false
	return layers.pose_lock_reason()=="" and not layers.host.rig.has_preview() and (not drag.is_empty() or not layers.host.edit_screen.gesture_active())

func display(percent):
	slider.set_value_no_signal(percent)
	number.set_value_no_signal(percent)

func _show_target(present: bool):
	slider.visible = present
	number.visible = present
	empty.visible = not present
	if not present:
		var why: String = layers.whole_layer_reason()
		empty.tooltip_text = why if not why.is_empty() else empty.text


func sync(node):
	if target!=node:cancel()
	target=node
	var enabled=writable()
	if not drag.is_empty():
		if enabled and target.modulate==drag.last:return
		cancel()
	if slider.editable!=enabled:
		slider.editable=enabled
		number.editable=enabled
	# A contour or a multi-selection does not own one layer alpha. A
	# disabled zero would incorrectly suggest that the layer is transparent.
	var present := is_instance_valid(target)
	if not present or empty.visible:
		_show_target(present)
	if present:
		display(target.modulate.a * 100.0)

func _process(delta):
	# Animation and Inspector changes need not change selection or undo history.
	if not is_visible_in_tree() or not layers.alive:return
	elapsed+=delta
	if elapsed<0.08:return
	elapsed=0.0
	if is_instance_valid(target):sync(target)

func start():
	cancelled=false
	if writable():drag={"before":target.modulate,"last":target.modulate}

func adjust(percent):
	if not writable():
		cancel()
		return
	var color=Color(target.modulate,percent*0.01)
	if drag.is_empty():
		commit(target.modulate,color)
	elif target.modulate==drag.last:
		target.modulate=color
		drag.last=target.modulate
		layers.host.update_overlays()
	else:
		cancel()
		return
	display(percent)

func finish(_changed):
	if drag.is_empty():
		cancelled=false
		return
	if not writable() or target.modulate!=drag.last:
		cancel()
		return
	var before=drag.before
	drag.clear()
	commit(before,target.modulate)

func commit(before,after):
	layers.host.change(target,"modulate",before,after,L10n.pair("Непрозрачность слоя","Layer opacity"))
	layers.host.update_overlays()

func cancel():
	if drag.is_empty():return
	# Never overwrite an external Inspector, Undo or animation update.
	if is_instance_valid(target) and target.modulate==drag.last:target.modulate=drag.before
	cancelled=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	drag.clear()
	if is_instance_valid(target):display(target.modulate.a*100.0)
