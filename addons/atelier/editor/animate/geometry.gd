@tool
extends RefCounted
const L10n = preload("../localization.gd")
const S=preload("source.gd")
const Difference = preload("../path_difference.gd")
const Shape=preload("../../runtime/shape.gd")
var token=RegEx.new()
var selection=RegEx.create_from_string("S[1-7](?=[!|\\[\\]/\\s]|$)")
var src
const Paint=Shape.SvgPaint

func _init(source):
	src=source
	token.compile(r"[!|\[\]/]|#[0-9a-fA-F]+(?:\.[0-9a-fA-F]+)?|[-+]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)")

func number(t):
	if not t.begins_with("#"):return float(t)/20.0
	var parts=t.substr(1).split(".")
	var v=float(parts[0].hex_to_int())
	if parts.size()>1:v+=float(parts[1].hex_to_int())/pow(16,parts[1].length())
	if v>=8388608:v-=16777216
	return v/20.0

func segments(text):
	if text.length()>200000:return []
	# Animate inserts selection flags between a coordinate and the next edge.
	if "S" in text:text=selection.sub(text," ",true)
	if token.sub(text,"",true).replace(" ","").replace("\n","").replace("\t","").replace("\r","")!="":return []
	var tokens=token.search_all(text)
	var i=0
	var p=Vector2.INF
	var draws=[]
	while i<tokens.size():
		var op=tokens[i].get_string()
		i+=1
		if not op in ["!","|","[","]","/"]:return []
		var vals=[]
		for j in (4 if op in ["[","]"] else 2):
			if i>=tokens.size():return []
			var t=tokens[i].get_string()
			if not t.is_valid_float() and not t.begins_with("#"):return []
			var v=number(t)
			if not is_finite(v) or absf(v)>1000000:return []
			vals.append(v)
			i+=1
		var q=Vector2(vals[-2],vals[-1])
		if op!="!":
			if not p.is_finite():return []
			draws.append([p,Vector2(vals[0],vals[1]) if vals.size()==4 else null,q])
		p=q
	return draws

func color(style):
	var paint=S.child(style,"SolidColor")
	if not paint.has("tag"):
		src.warn(L10n.t("Градиент или текстура пропущены"))
		return Color.TRANSPARENT
	var c=Color.from_string(paint.a.get("color","#000000"),Color.BLACK)
	c.a=float(paint.a.get("alpha",1))
	return c

func gradient(style):
	var node=S.child(style,"RadialGradient")
	var radial=node.has("tag")
	if not radial:node=S.child(style,"LinearGradient")
	if not node.has("tag"):return null
	var paint=Paint.new()
	paint.object_bounds=false
	paint.transform=S.matrix(node)
	if not paint.transform.is_finite() or absf(paint.transform.determinant())<0.000000000001:return null
	# Animate gradient coordinates span 16384 twips on either side of zero.
	var unit=16384.0/20.0
	paint.kind=Paint.Kind.RADIAL if radial else Paint.Kind.LINEAR
	paint.start=Vector2.ZERO if radial else Vector2.LEFT*unit
	paint.end=Vector2.RIGHT*unit*(clampf(float(node.a.get("focalPointRatio",0)),-0.999,0.999) if radial else 1.0)
	paint.radius=unit
	match node.a.get("spreadMethod","pad"):
		"reflect":paint.spread=Paint.Spread.REFLECT
		"repeat":paint.spread=Paint.Spread.REPEAT
	var colors=PackedColorArray()
	var ratios=PackedFloat32Array()
	for entry in node.kids:
		if entry.tag!="GradientEntry":continue
		var c=Color.from_string(entry.a.get("color","#000000"),Color.BLACK)
		c.a=clampf(float(entry.a.get("alpha",1)),0,1)
		var ratio=clampf(float(entry.a.get("ratio",0)),0,1)
		if not is_finite(c.a) or not is_finite(ratio) or (not ratios.is_empty() and ratio<ratios[-1]-0.000001) or colors.size()>=256:return null
		colors.append(c)
		ratios.append(ratio)
	if colors.size()<2:return null
	paint.stops=Gradient.new()
	paint.stops.offsets=ratios
	paint.stops.colors=colors
	return paint

func build(n):
	var fills={}
	var strokes={}
	var gradients={}
	for item in S.children(n,"fills"):
		var id=item.a.get("index","1")
		var paint=gradient(item)
		if paint:gradients[id]=paint
		fills[id]=Color.WHITE if paint else color(item)
	for item in S.children(n,"strokes"):
		var st=S.child(item,"SolidStroke")
		strokes[item.a.get("index","1")]=[color(S.child(st,"fill")),float(st.a.get("weight",1))]
	var bins={}
	var edges=S.children(n,"edges")
	var painted=edges.filter(func(item):return item.a.has("edges"))
	if not edges.is_empty() and painted.is_empty():src.warn(L10n.t("Неподдерживаемая запись Edge"))
	var complete := true
	for edge in painted:
		var a=edge.a
		var parts=segments(a.get("edges",""))
		if not parts:
			complete = false
			src.warn(L10n.t("Неподдерживаемая запись Edge"))
			continue
		var sides=[a.get("fillStyle0","0"),a.get("fillStyle1","0")]
		var stroke=a.get("strokeStyle","0")
		var simple=painted.size()==1 and sides.has("0")
		for side in 2:
			if sides[side]=="0":continue
			var key=sides[side]+":"+(stroke if simple else "0")
			if not bins.has(key):bins[key]=[]
			for e in parts:bins[key].append(e if side==1 else [e[2],e[1],e[0]])
		if stroke!="0" and (not simple or sides==["0","0"]):
			var key="0:"+stroke
			if not bins.has(key):bins[key]=[]
			bins[key].append_array(parts)
	var shapes=[]
	var budget := [0]
	for key in bins:
		var fill=fills.get(key.get_slice(":",0),Color.TRANSPARENT)
		var pen=strokes.get(key.get_slice(":",1),[Color.TRANSPARENT,0.0])
		var starts={}
		for e in bins[key]:
			if not starts.has(e[0]):starts[e[0]]=[]
			starts[e[0]].append(e)
		var paths := []
		var closed_bin := complete
		for start in starts:
			while starts[start]:
				var c=Curve2D.new()
				c.add_point(start)
				var p=start
				while starts.has(p) and starts[p]:
					var e=starts[p].pop_back()
					var incoming=Vector2.ZERO
					if e[1]!=null:
						c.set_point_out(c.point_count-1,(e[1]-p)*(2.0/3))
						incoming=(e[1]-e[2])*(2.0/3)
					p=e[2]
					c.add_point(p,incoming)
					if p==start:break
				var s=Shape.new()
				s.closed=p==start
				s.fill=fill if s.closed else Color.TRANSPARENT
				if s.closed:s.fill_gradient=gradients.get(key.get_slice(":",0))
				if fill.a and not s.closed:src.warn(L10n.t("Незамкнутая заливка пропущена"))
				if fill.a and not s.closed:closed_bin = false
				if s.fill.a:paths.append(s)
				s.stroke=pen[0]
				s.width=pen[1]
				s.curve=c
				s.svg_id="Path_"+str(shapes.size()+1)
				s.ensure_ids()
				if s.fill.a or s.stroke.a:shapes.append(s)
		if paths.size()>1 and (not closed_bin or not _nested_fill(paths, budget)):
			src.warn(L10n.t("Составные области разделены. Проверьте отверстия."))
	return shapes

# fillStyle0 was reversed above. A Punch hole therefore winds opposite
# to its parent even when Animate serializes the inner contour first.
# Validate the whole paint bin before assigning any owners. Keep separate
# strokes and disjoint painted components in their original draw order.
static func _nested_fill(paths: Array, budget: Array) -> bool:
	if paths.size() > 32 or paths[0].fill_gradient:
		return false
	var loops := []
	var parents := []
	for s in paths:
		var outline := Difference.loop(s, budget)
		if outline.is_empty():
			return false
		loops.append(outline)
		parents.append([])
	for i in loops.size():
		for j in i:
			var a = loops[i]
			var b = loops[j]
			if not Difference.separate(a, b):
				return false
			if Geometry2D.is_point_in_polygon(a.poly[0], b.poly):
				parents[i].append(j)
			elif Geometry2D.is_point_in_polygon(b.poly[0], a.poly):
				parents[j].append(i)
	var owners := {}
	for i in loops.size():
		for j in parents[i]:
			if parents[j].is_empty():
				owners[i] = j
			if parents[j].size()+1 == parents[i].size() and Geometry2D.is_polygon_clockwise(loops[i].poly) == Geometry2D.is_polygon_clockwise(loops[j].poly):
				return false
	for i in owners:
		var outer = paths[owners[i]]
		outer.compound_owner = outer.svg_id
		paths[i].compound_owner = outer.svg_id
	return true
