extends SceneTree
## Run with --headless --script res://tests/godot/svg_raster_check.gd.
## Two groups are outside the nominal viewport. One is wholly invisible to
## page-only rendering. Their static centers must survive at both scales.
const Raster = preload("res://addons/atelier/editor/svg_raster.gd")
const EXAMPLE = """<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
	width="100" height="80" viewBox="0 0 100 80">
	<defs>
		<linearGradient id="warm"><stop stop-color="#ff0000" offset="0"/><stop stop-color="#ffff00" offset="1"/></linearGradient>
		<radialGradient id="blue"><stop stop-color="#00ffff" offset="0"/><stop stop-color="#0000ff" offset="1" stop-opacity=".5"/></radialGradient>
		<g id="disc"><circle cx="10" cy="10" r="10" fill="url(#blue)"/></g>
	</defs>
	<g transform="translate(-60,-40)"><g><rect width="40" height="20" fill="url(#warm)"/></g></g>
	<g transform="translate(30,20)"><use xlink:href="#disc"/></g>
	<g transform="translate(120,70)"><path fill="#00ff00" fill-rule="evenodd" d="M0 0H30V30H0Z M10 10H20V20H10Z"/></g>
</svg>"""

func _initialize():
	var raw := Image.new()
	assert(raw.load_svg_from_buffer(EXAMPLE.to_utf8_buffer()) == OK)
	assert(raw.get_size() == Vector2i(100, 80) and raw.get_used_rect() == Rect2i(30, 20, 20, 20))
	print("PASS page-only decoder returns OK for clipped artwork ", raw.get_used_rect())
	for content in [
		'<script>alert(1)</script>', '<foreignObject/>', '<style>@import "x";</style>',
		'<use href="file:///x"/>', '<rect style="fill:url(http://localhost/x)"/>',
		'<rect fill="url(#missing)"/>', '<g id="cycle"><use href="#cycle"/></g>',
		'<g onload="x"/>', '<path filter="url(#unknown)"/>', '<g>'.repeat(66) + '</g>'.repeat(66)
	]:
		var blocked := Raster.from_bytes(('<svg width="4" height="4">' + content + '</svg>').to_utf8_buffer())
		assert(blocked.has("error") and "PNG" in blocked.error, content)
	print("PASS active, external, unsupported, cyclic and deep input is rejected")
	var simple := Raster.from_bytes('<svg width="40" height="20"><rect fill="red" width="40" height="20"/></svg>'.to_utf8_buffer(), 2.0)
	assert(simple.has("image") and simple.image.get_size() == Vector2i(80, 40))
	assert(simple.size == Vector2(40, 20) and simple.origin == Vector2.ZERO)
	print("PASS simple in-page artwork preserves units under supersampling")
	if Raster.executable().is_empty():
		var refusal := Raster.from_bytes(EXAMPLE.to_utf8_buffer())
		assert(refusal.has("error") and "Inkscape" in refusal.error)
		print("PASS no compatible renderer gives an explicit PNG alternative")
		quit()
		return
	for factor in [1, 2]:
		var result := Raster.from_bytes(EXAMPLE.to_utf8_buffer(), factor)
		assert(result.has("image"), str(result.get("error", "Missing image")))
		assert(result.size == Vector2(210, 140) and result.origin == Vector2(-60, -40))
		assert(result.image.get_size() == Vector2i(210, 140) * factor and not result.warnings.is_empty())
		var red: Color = result.image.get_pixel(4 * factor, 10 * factor)
		var yellow: Color = result.image.get_pixel(36 * factor, 10 * factor)
		var blue: Color = result.image.get_pixel(100 * factor, 70 * factor)
		var green: Color = result.image.get_pixel(185 * factor, 115 * factor)
		assert(red.r > 0.9 and red.g < 0.2 and yellow.g > 0.8)
		assert(blue.b > 0.9 and blue.g > 0.8 and green.g > 0.9)
		assert(result.image.get_pixel(195 * factor, 125 * factor).a == 0)
		print("PASS all three groups, gradients, use and compound path at ", factor, "x")
	quit()
