@tool
extends RefCounted
## Resolve the visible SVG drawing before allocating pixels. A page-only
## decoder may succeed while clipping the majority of an Inkscape drawing.
const L10n = preload("localization.gd")
const MAX_BYTES = 16 * 1024 * 1024
const MAX_PIXELS = 16 * 1024 * 1024
const MAX_SIDE = 8192
const MAX_DEPTH = 64
const MAX_NODES = 50000
const ELEMENTS = ["svg", "g", "defs", "symbol", "use", "path", "line", "rect", "circle",
	"ellipse", "polyline", "polygon", "linearGradient", "radialGradient", "stop", "clipPath"]
const GEOMETRY = ["id", "version", "d", "points", "x", "y", "x1", "x2", "y1", "y2",
	"cx", "cy", "rx", "ry", "r", "fx", "fy", "fr", "width", "height", "viewBox",
	"preserveAspectRatio", "transform", "gradientUnits", "gradientTransform", "spreadMethod",
	"offset", "clipPathUnits", "pathLength"]
const PAINT = ["display", "visibility", "color", "opacity", "fill", "fill-opacity", "fill-rule",
	"stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-dasharray",
	"stroke-dashoffset", "stroke-opacity", "stroke-miterlimit", "stop-opacity", "stop-color",
	"clip-path", "clip-rule", "overflow", "paint-order", "color-interpolation", "shape-rendering"]

var _page := Vector2.ZERO
var _warnings := PackedStringArray()
var _safe_xml := PackedStringArray()
var _ids := {}
var _graph := []
var _simple := true
var _animated := false
var _reason := ""
var _local_paint := RegEx.create_from_string("^url\\(\\s*['\"]?#([\\w.:-]+)['\"]?\\s*\\)$")

static func rasterize(path: String, scale: float = 1.0) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > MAX_BYTES or file.get_length() == 0:
		return _fail(L10n.pair("SVG пуст, недоступен или больше 16 МиБ.", "SVG missing, empty or over 16 MiB."))
	return from_bytes(file.get_buffer(file.get_length()), scale)

static func from_bytes(bytes: PackedByteArray, scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale < 0.1 or scale > 16.0 or bytes.size() > MAX_BYTES:
		return _fail(L10n.pair("Превышен лимит SVG.", "SVG exceeds limits."))
	return new()._render(bytes, scale)

static func _fail(why: String) -> Dictionary:
	return {"error": why + L10n.pair(" Попробуйте экспортировать весь рисунок в PNG.",
		" Try exporting the entire drawing as PNG.")}

static func executable() -> String:
	var configured := OS.get_environment("ATELIER_INKSCAPE")
	var candidates := [configured] if configured != "" else [
		# Use the binary directly. The .com launcher can keep console handles
		# open after Godot has finished on Windows.
		OS.get_environment("ProgramFiles").path_join("Inkscape/bin/inkscape.exe"),
		OS.get_environment("ProgramFiles").path_join("Inkscape/bin/inkscape.com"),
		"/usr/bin/inkscape", "/usr/local/bin/inkscape", "/Applications/Inkscape.app/Contents/MacOS/inkscape"]
	for path in candidates:
		if path.is_absolute_path() and FileAccess.file_exists(path): return path
	return ""

func _render(bytes: PackedByteArray, scale: float) -> Dictionary:
	if not _parse(bytes):
		return _fail(_reason if _reason != "" else L10n.pair("Некорректный SVG или размеры.", "Invalid SVG or dimensions."))
	if _animated:
		_warnings.append(L10n.pair("SMIL — статический рисунок без анимации.", "SMIL — static artwork without animation."))
	var safe := "".join(_safe_xml).to_utf8_buffer()
	if _simple and _fits(_page, scale):
		var native := Image.new()
		if native.load_svg_from_buffer(safe, scale) == OK and native.get_size() == Vector2i((_page * scale).round()) and native.get_used_rect().has_area():
			return {"image": native, "size": _page, "origin": Vector2.ZERO, "warnings": _warnings}
	var program := executable()
	if program == "":
		return _fail(L10n.pair("Для проверки границ и отрисовки этого SVG нужен Inkscape 1.x.",
			"Inkscape 1.x is needed to check bounds and render this SVG."))
	# Only the rebuilt, static subset goes to the renderer. Never pass a source
	# file name, source XML, document-provided options or a shell command.
	var temp := OS.get_environment("TEMP") if OS.get_name() == "Windows" else OS.get_cache_dir()
	if not temp.is_absolute_path(): return _fail("SVG temporary directory")
	var dir := temp.path_join("atelier-svg-" + Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(dir) != OK: return _fail("SVG temporary directory")
	var source := dir.path_join("drawing.svg")
	var target := dir.path_join("drawing.png")
	var out := FileAccess.open(source, FileAccess.WRITE)
	var result := {}
	if out and out.store_buffer(safe):
		out.close()
		result = _convert(program, source, target, scale)
	else:
		if out: out.close()
		result = _fail("SVG temporary file")
	for path in [source, target, dir]:
		DirAccess.remove_absolute(path)
	return result

func _fits(size: Vector2, scale: float) -> bool:
	var pixels := (size * scale).ceil()
	return pixels.is_finite() and pixels.x > 0 and pixels.y > 0 and pixels.x <= MAX_SIDE and pixels.y <= MAX_SIDE and pixels.x * pixels.y <= MAX_PIXELS

func _convert(program: String, source: String, target: String, scale: float) -> Dictionary:
	var output := []
	var code := OS.execute(program, [source, "--query-x", "--query-y", "--query-width", "--query-height"], output)
	var values := "".join(output).strip_edges().replace("\r", "").split("\n", false)
	if code != 0 or values.size() != 4:
		return _fail(L10n.pair("Inkscape не определил границы рисунка.", "Inkscape could not measure the drawing."))
	for value in values:
		if not value.is_valid_float() or not is_finite(value.to_float()): return _fail("SVG bounds")
	var drawing := Rect2(values[0].to_float(), values[1].to_float(), values[2].to_float(), values[3].to_float())
	if not drawing.has_area() or not drawing.is_finite():
		return _fail(L10n.pair("Пустой рисунок SVG.", "Empty SVG drawing."))
	if drawing.position.abs().x > 1000000 or drawing.position.abs().y > 1000000 or not _fits(drawing.size, scale):
		return _fail(L10n.pair("Размер или координаты SVG превышают лимит.", "SVG size or coordinates exceed limits."))
	var area := Rect2(Vector2.ZERO, _page)
	var region := "--export-area-page"
	if not area.encloses(drawing):
		area.position = drawing.position.floor()
		area.end = drawing.end.ceil()
		region = "--export-area=%d:%d:%d:%d" % [area.position.x, area.position.y, area.end.x, area.end.y]
		_warnings.append(L10n.pair("За границей страницы SVG. Весь рисунок от %s, размер %s.",
			"Artwork outside SVG page. Full drawing from %s, size %s.") % [area.position, area.size])
	if not _fits(area.size, scale):
		return _fail(L10n.pair("Уменьшите разрешение SVG (до 8192 по стороне и 16 Мп).",
			"Reduce SVG resolution (up to 8192 per side and 16 MP)."))
	var pixels := Vector2i((area.size * scale).ceil())
	code = OS.execute(program, [source, region, "--export-background-opacity=0", "--export-filename=" + target,
		"--export-width=" + str(pixels.x), "--export-height=" + str(pixels.y)])
	var image := Image.new()
	if code != 0 or image.load(target) != OK or image.get_size() != pixels or not image.get_used_rect().has_area():
		return _fail(L10n.pair("Inkscape не создал изображение нужного размера.", "Inkscape could not render the requested image size."))
	return {"image": image, "origin": area.position, "size": area.size, "warnings": _warnings}

func _viewport(attrs: Dictionary) -> bool:
	var units = preload("importer.gd").new()
	var view = units._numbers(attrs.get("viewBox", ""))
	if attrs.has("viewBox") and (view.size() != 4 or view[2] <= 0 or view[3] <= 0): return false
	for i in 2:
		var key := "width" if i == 0 else "height"
		var value: String = attrs.get(key, "").strip_edges()
		if value in ["", "100%"]:
			if view.size() != 4: return false
			_page[i] = view[i + 2]
		else:
			_page[i] = units._length(value, key)
		if not is_finite(_page[i]) or _page[i] <= 0 or _page[i] > 100000: return false
		attrs[key] = str(_page[i])
	if not view.is_empty() and (view[0] != 0 or view[1] != 0 or view[2] != _page.x or view[3] != _page.y):
		_simple = false
	attrs["xmlns"] = "http://www.w3.org/2000/svg"
	attrs["xmlns:xlink"] = "http://www.w3.org/1999/xlink"
	return true

# Only flat, in-page primitives with solid fills use Godot directly. More
# complex files need a renderer that can measure the whole drawing first.
func _contained(tag: String, attrs: Dictionary) -> bool:
	if tag not in ["rect", "circle", "ellipse"]: return false
	for key in attrs:
		if key in ["id", "fill", "fill-opacity", "opacity"]: continue
		if key not in ["x", "y", "cx", "cy", "rx", "ry", "r", "width", "height"] or not attrs[key].is_valid_float(): return false
	var bounds := Rect2()
	if tag == "rect":
		bounds = Rect2(float(attrs.get("x", 0)), float(attrs.get("y", 0)), float(attrs.get("width", 0)), float(attrs.get("height", 0)))
	else:
		var radius := Vector2(float(attrs.get("rx", attrs.get("r", 0))), float(attrs.get("ry", attrs.get("r", 0))))
		bounds = Rect2(Vector2(float(attrs.get("cx", 0)), float(attrs.get("cy", 0))) - radius, radius * 2)
	return bounds.has_area() and Rect2(Vector2.ZERO, _page).encloses(bounds)

func _unsupported(key: String) -> bool:
	_reason = L10n.pair("Не поддерживается в безопасном SVG — ", "Unsupported in safe SVG — ") + key.left(80)
	return false

func _paint(key: String, value: String, edges: Array) -> bool:
	if key not in PAINT or value.contains("\\") or value.contains("/") or value.contains("@") or value.contains(";"):
		return _unsupported(key)
	if value.to_lower().contains("url"):
		var match_url := _local_paint.search(value)
		if not match_url: return _unsupported(key + " URL")
		edges.append(match_url.get_string(1))
		_simple = false
	return true

func _attributes(xml: XMLParser, attrs: Dictionary, edges: Array) -> bool:
	for i in xml.get_attribute_count():
		var key := xml.get_attribute_name(i)
		var value := xml.get_attribute_value(i).strip_edges()
		if key in ["xmlns", "xml:space", "class", "role"] or key.begins_with("xmlns:") or key.begins_with("inkscape:") or key.begins_with("sodipodi:") or key.begins_with("data-") or key.begins_with("aria-"):
			continue
		if key in ["href", "xlink:href"]:
			if not value.begins_with("#") or value.length() < 2: return _unsupported("href")
			key = "xlink:href"
			edges.append(value.substr(1))
			_simple = false
		elif key == "style":
			var clean := PackedStringArray()
			for pair in value.split(";", false):
				var field := pair.get_slice(":", 0).strip_edges()
				if field == "-inkscape-stroke": continue
				var paint := pair.substr(pair.find(":") + 1).strip_edges()
				if not pair.contains(":") or not _paint(field, paint, edges): return false
				clean.append(field + ":" + paint)
			value = ";".join(clean)
			_simple = false
		elif key == "id":
			if _ids.has(value) or value.is_empty(): return _unsupported("id")
			_ids[value] = _graph.size()
		elif key not in GEOMETRY and not _paint(key, value, edges): return false
		if attrs.has(key) and attrs[key] != value: return _unsupported(key)
		attrs[key] = value
	return true

func _parse(bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.has(0): return false
	var source := bytes.get_string_from_utf8()
	if source.contains("<!DOCTYPE") or source.contains("<!ENTITY") or source.contains("<?xml-stylesheet"):
		return _unsupported("DTD / XML stylesheet")
	var xml := XMLParser.new()
	# XMLParser can report corrupt EOF after trailing whitespace in otherwise
	# complete SVG files. Apply the same whitespace handling as editable SVG.
	if xml.open_buffer(source.strip_edges().to_utf8_buffer()) != OK: return false
	var stack := []
	var skip := 0
	var count := 0
	var result := xml.read()
	while result == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT:
			var tag := xml.get_node_name()
			count += 1
			if stack.size() >= MAX_DEPTH or count > MAX_NODES: return _unsupported("SVG limits")
			if stack.is_empty() and (count != 1 or tag != "svg"): return false
			if not skip and tag in ["metadata", "title", "desc", "sodipodi:namedview", "inkscape:path-effect", "animate", "animateTransform"]:
				skip = stack.size() + 1
				if tag in ["animate", "animateTransform"]: _animated = true
			if not skip:
				if tag not in ELEMENTS: return _unsupported(tag)
				var attrs := {}
				var edges := []
				if not _attributes(xml, attrs, edges): return false
				if stack.is_empty():
					if not _viewport(attrs): return false
					if attrs.has("transform") or attrs.has("stroke"): _simple = false
				else:
					if _simple and not _contained(tag, attrs): _simple = false
					_graph[stack.back().id].append(_graph.size())
				_graph.append(edges)
				_safe_xml.append("<" + tag)
				for key in attrs:
					_safe_xml.append(" " + key + "=\"" + str(attrs[key]).xml_escape(true) + "\"")
				_safe_xml.append("/>" if xml.is_empty() else ">")
			if not xml.is_empty(): stack.append({"tag": tag, "id": _graph.size() - 1})
			elif skip == stack.size() + 1: skip = 0
		elif xml.get_node_type() == XMLParser.NODE_ELEMENT_END:
			if stack.is_empty() or stack.back().tag != xml.get_node_name(): return false
			if not skip: _safe_xml.append("</" + xml.get_node_name() + ">")
			if skip == stack.size(): skip = 0
			stack.pop_back()
		result = xml.read()
	if result != ERR_FILE_EOF or not stack.is_empty() or _graph.is_empty(): return false
	if _cost(0, 0, {}).x < 0: return _unsupported("SVG use / href")
	return true

# Count expanded use/gradient references as well as physical XML nodes.
func _cost(index: int, depth: int, memo: Dictionary) -> Vector2i:
	if index < 0 or depth >= MAX_DEPTH: return -Vector2i.ONE
	if memo.has(index):
		return memo[index] if depth + memo[index].y <= MAX_DEPTH else -Vector2i.ONE
	memo[index] = -Vector2i.ONE
	var total := 1
	var height := 1
	for edge in _graph[index]:
		var n := _cost(edge if edge is int else _ids.get(edge, -1), depth + 1, memo)
		if n.x < 0 or n.x + total > MAX_NODES: return -Vector2i.ONE
		total += n.x
		height = maxi(height, n.y + 1)
	memo[index] = Vector2i(total, height)
	return memo[index]
