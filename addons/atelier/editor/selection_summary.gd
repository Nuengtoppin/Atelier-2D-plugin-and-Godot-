@tool
extends RefCounted

## A read-only view over the same base paint used by the single-path fields.
## Compare stored values first. Equal swatches can conceal different gradients.
const L = preload("localization.gd")
const Art = preload("../runtime/art.gd")
const Shape = preload("../runtime/shape.gd")
const Paint = preload("../runtime/svg_paint.gd")

var values: Dictionary[String, Variant] = {}
var count := 0


static func title(host) -> String:
	var paths: int = host.pen.selected_path_count()
	if paths > 1:
		return L.pair("Контуров %d", "Paths %d") % paths
	return L.pair("Слоёв %d", "Layers %d") % host.picking.roots.size()


static func layers_only(nodes: Array) -> bool:
	return nodes.size() > 1 and nodes.all(func(node): return is_instance_valid(node) and node is Art)


func describe(host, nodes: Array) -> String:
	values.clear()
	count = 0
	if nodes.size() != host.picking.roots.size() or not nodes.all(func(node): return host.picking.valid(node) and node in host.picking.roots):
		return ""
	if host.picking.path_intent():
		var paths: Array = host.picking.selected_paths()
		if paths.is_empty() or paths.size() != host.pen.selected_path_count():
			return L.pair("Выберите контуры заново.", "Reselect the paths.")
		for row in paths:
			if row.art not in nodes:
				return ""
			var owner: Shape = row.shape
			if owner.compound_owner not in ["", owner.svg_id]:
				owner = host.pen.paintable_shape(row.art, row.id)
			if not owner:
				return L.pair("Нет однозначной цели оформления.", "Paint target is ambiguous.")
			_add(owner)
	else:
		for art in nodes:
			for shape in art.document.get("shapes", []):
				if host.pen.visible_path_for(art, shape) and shape.compound_owner in ["", shape.svg_id]:
					_add(shape)
	var lines := PackedStringArray()
	if count > 0:
		if not host.picking.path_intent():
			lines.append(L.pair("Видимые контуры · %d", "Visible paths · %d") % count)
		lines.append(L.pair("Заливка", "Fill") + " · " + _color(values.fill))
		lines.append(L.pair("Штрих", "Stroke") + " · " + _color(values.stroke))
		var width: String = _mixed() if values.width == null else str(values.width) + " px"
		lines.append(L.pair("Базовая толщина", "Base width") + " · " + width)
	if nodes.size() > 1:
		for art in nodes:
			_merge("bone", art.driver.get_instance_id() if is_instance_valid(art.driver) else 0)
			_merge("opacity", art.modulate.a)
		var driver: String = _mixed()
		if values.bone != null:
			driver = str(nodes.front().driver.name) if values.bone else L.pair("нет", "none")
		lines.append(L.pair("Кость", "Bone") + " · " + driver)
		var opacity: String = _mixed() if values.opacity == null else str(snappedf(100 * values.opacity, 0.1)) + "%"
		lines.append(L.pair("Непрозрачность", "Opacity") + " · " + opacity)
	return "\n".join(lines)


func _merge(field: String, value: Variant):
	if not values.has(field):
		values[field] = value
	elif values[field] != null and values[field] != value:
		values[field] = null


func _add(shape: Shape):
	count += 1
	_merge("fill", _paint(shape.fill, shape.fill_gradient) if shape.closed else [])
	_merge("stroke", _paint(shape.stroke, shape.stroke_gradient) if shape.width > 0 else [])
	_merge("width", shape.width)


static func _paint(tint: Color, gradient: Paint) -> Array:
	if tint.a <= 0:
		return []
	return [tint, gradient.signature()] if gradient else [tint]


static func _color(value: Variant) -> String:
	if value == null:
		return _mixed()
	if value.is_empty():
		return L.pair("нет", "none")
	var prefix := L.pair("градиент ", "gradient ") if value.size() == 2 else ""
	return prefix + "#" + value[0].to_html(value[0].a < 1).to_upper()


static func _mixed() -> String:
	return L.pair("различается", "varies")
