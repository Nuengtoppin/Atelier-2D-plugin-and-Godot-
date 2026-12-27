@tool
extends RefCounted
const L10n = preload("localization.gd")

var host
var bar=HFlowContainer.new()
var title=Label.new()
var radius_label=Label.new()
var power_label=Label.new()
var radius=SpinBox.new()
var power=SpinBox.new()
var radius_source
var power_source

func setup(plugin):
	host=plugin
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("h_separation",6)
	host.add_control_to_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,bar)
	bar.add_child(title)
	title.tooltip_text=L10n.t("Кисть: быстрые настройки того же активного инструмента, что и в свойствах")
	# Labels outside numeric fields never scroll out of a focused SpinBox.
	radius_label.text=L10n.t("Радиус")
	radius_label.tooltip_text=L10n.t("Радиус кисти в экранных пикселях")
	power_label.text=L10n.t("Сила")
	power_label.tooltip_text=L10n.t("Сила кисти в процентах")
	for pair in [[radius_label,radius],[power_label,power]]:
		pair[0].mouse_filter=Control.MOUSE_FILTER_IGNORE
		bar.add_child(pair[0])
		pair[1].custom_minimum_size.x=86
		bar.add_child(pair[1])
	radius.prefix=""
	power.prefix=""
	power.suffix="%"
	radius.tooltip_text=L10n.t("То же значение радиуса, что в свойствах активной кисти")
	power.tooltip_text=L10n.t("То же значение силы, что в свойствах активной кисти")
	bar.hide()

func refresh():
	var r=null
	var p=null
	var caption=""
	if host.workspace.enabled.button_pressed and (host.menu.visible or (host.edit_screen.active and host.edit_screen.mode in ["weights","fx","patch","surface"])) and not host.workspace.key_held() and not host.group_keys.active:
		if host.weights.paint.button_pressed and host.weights.available():
			r=host.weights.radius
			p=host.weights.power
			caption=L10n.t("Веса")
		elif host.influences.editing() and host.influences.heat.button.button_pressed and not host.influences.heat.level.whole.button_pressed:
			r=host.influences.heat.radius
			p=host.influences.heat.power
			caption=L10n.t("Температура")
		elif host.patch_tool.editing():
			r=host.patch_tool.size
			caption=L10n.t("Автопатч")
		elif host.surface.active():
			r=host.surface.radius
			p=host.surface.strength
			caption=L10n.t("Поверхность")
	bar.visible=r!=null
	if radius_source!=r:
		radius.unshare()
		radius_source=r
		if r:r.share(radius)
	if power_source!=p:
		power.unshare()
		power_source=p
		if p:p.share(power)
	power.visible=p!=null
	power_label.visible=p!=null
	title.text=L10n.t("Кисть · ")+caption if caption!="" else ""

func close():
	radius.unshare()
	power.unshare()
	host.remove_control_from_container(EditorPlugin.CONTAINER_CANVAS_EDITOR_BOTTOM,bar)
	bar.queue_free()

