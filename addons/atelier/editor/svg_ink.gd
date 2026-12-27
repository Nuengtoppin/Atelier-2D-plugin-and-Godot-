@tool
extends RefCounted

# Optional, bounded metadata for Atelier's own SVG files. Do not deserialize
# arbitrary Variant strings or resources supplied by a vector file.
static func apply(s,attrs,style)->String:
	var ids=PackedStringArray()
	var raw=attrs.get("data-atelier-points","")
	if raw!="":
		ids=raw.split(" ",false)
		if ids.size()!=s.curve.point_count:return "data-atelier-points · "+s.svg_id
		var seen={}
		var safe=RegEx.create_from_string("^[A-Za-z0-9._:-]{1,128}$")
		for id in ids:
			if not safe.search(id) or seen.has(id):return "data-atelier-points · "+s.svg_id
			seen[id]=true
		s.point_ids=ids
	s.contour_name=attrs.get("inkscape:label","")
	if attrs.has("data-atelier-tails"):
		var tips=attrs["data-atelier-tails"].split(" ",false,5)
		if tips.size()!=4 or s.curve.point_count<2:return "data-atelier-tails · "+s.svg_id
		for number in tips:
			if not number.is_valid_float() or not is_finite(float(number)) or absf(float(number))>1.0e8:return "data-atelier-tails · "+s.svg_id
		s.curve.set_point_in(0,Vector2(float(tips[0]),float(tips[1])))
		s.curve.set_point_out(s.curve.point_count-1,Vector2(float(tips[2]),float(tips[3])))
	return apply_stroke_style(s,style)

# Used for ordinary SVG too; metadata parsing stays confined to Atelier exports.
static func apply_stroke_style(s,style)->String:
	if style.has("stroke-linecap") or style.has("stroke-linejoin") or style.has("stroke-miterlimit"):
		var cap=style.get("stroke-linecap","butt")
		var join=style.get("stroke-linejoin","miter")
		var raw_limit=style.get("stroke-miterlimit","4")
		if cap not in ["butt","square","round"] or join not in ["round","miter","bevel"]:
			return "stroke-linecap / stroke-linejoin · "+s.svg_id
		if not raw_limit.is_valid_float() or not is_finite(float(raw_limit)) or float(raw_limit)<1 or float(raw_limit)>20:
			return "stroke-miterlimit · "+s.svg_id
		# An ordinary legacy stroke needs no profile mesh. The SVG miter
		# limit is explicit to match the renderer's default of three.
		if cap!="butt" or join!="miter" or float(raw_limit)!=3:
			s.line_style={"version":1,"join":join,"limit":float(raw_limit),"start":{"cap":cap},"end":{"cap":cap}}
	return ""
