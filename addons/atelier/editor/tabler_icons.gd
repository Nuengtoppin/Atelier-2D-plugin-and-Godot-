@tool
extends RefCounted

# Tabler Icons, MIT license. Original link and transform-point path geometry.
# See TABLER-LICENSE.txt for complete notice and source blob identifiers.
const PATHS={
	"link":"M9 15l6 -6 M11 6l.463 -.536a5 5 0 0 1 7.071 7.072l-.534 .464 M13 18l-.397 .534a5.068 5.068 0 0 1 -7.127 0a4.972 4.972 0 0 1 0 -7.071l.524 -.463",
	"transform_point":"M3 4a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -2 M3 18a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -2 M17 4a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -2 M17 18a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v2a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -2 M11 5h2 M5 11v2 M19 11v2 M11 19h2",
}
static var cache={}

static func icon(key:String,pixels:int,color:Color=Color.WHITE,scale:float=1.0):
	var cache_key=[key,pixels,color,scale]
	if cache.has(cache_key):return cache[cache_key]
	if not PATHS.has(key):return null
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><path d="%s" stroke="#%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>'%[pixels,pixels,PATHS[key],color.to_html(false)]
	var img=Image.new()
	if img.load_svg_from_string(svg,scale)!=OK:return null
	var texture=ImageTexture.create_from_image(img)
	cache[cache_key]=texture
	return texture
