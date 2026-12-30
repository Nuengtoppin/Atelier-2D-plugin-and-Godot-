@tool
extends RefCounted
## One renderer for the native CanvasItem and the Edit canvas. Geometry remains
## in shape coordinates. Only display coverage is converted to viewport pixels.
const QUALITY_SETTING = "atelier/rendering/edge_smoothing"
const FRINGE = 1.0
var item:CanvasItem
var base:Transform2D
var active:Transform2D
var to_screen:Transform2D
var tint:Color
var aa:bool
func _init(canvas:CanvasItem,xf:Transform2D,color:Color,smoothing:=true):
	item=canvas
	base=xf
	active=base
	to_screen=item.get_global_transform_with_canvas()
	tint=color
	aa=smoothing
func draw_set_transform_matrix(xf:Transform2D):
	active=base*xf
	item.draw_set_transform_matrix(active)
func screen_transform(shape_xf:Transform2D)->Transform2D:
	return to_screen*base*shape_xf
func can_screen()->bool:
	return absf(to_screen.determinant())>0.00000001
# Editor-only early clipping for plain, opaque open strokes. The authoring
# outline is still retained in Art.overlay_paths. Include surrounding segments
# so the true join at the window edge is tessellated, not replaced by a cap.
# Never use this for translucent, gradient, profiled or closed strokes.
func visible_open_runs(points:PackedVector2Array,width:float)->Array:
	if not item.has_method("drawable_rect") or points.size()<64:return [points]
	var margin=width*1.5*(active.x.length()+active.y.length())+4.0
	var view:Rect2=item.drawable_rect().grow(margin)
	var ranges=[]
	var prev=active*points[0]
	for i in range(1,points.size()):
		var here=active*points[i]
		if Rect2(prev,Vector2.ZERO).expand(here).grow(0.01).intersects(view,true):
			var lo=maxi(0,i-2)
			var hi=mini(points.size()-1,i+1)
			if not ranges.is_empty() and lo<=ranges[-1].y:ranges[-1].y=maxi(hi,ranges[-1].y)
			else:ranges.append(Vector2i(lo,hi))
		prev=here
	var result=[]
	for r in ranges:result.append(points.slice(r.x,r.y+1))
	return result

func draw_polyline(points:PackedVector2Array,color:Color,width:float,antialias:bool):
	var xf:=to_screen*active
	# Use explicit offsets on open joins too. Native AA polyline joins
	# otherwise depend on the viewport scale and renderer backend.
	var open_join=points.size()>2 and not points[0].is_equal_approx(points[-1])
	if width>0 and (open_join or needs_bevel(points)):
		if open_join and color.a*tint.a>=0.999 and item.has_method("drawable_rect"):
			for run in visible_open_runs(points,width):paint_line(run,color,width,null,Rect2())
		else:paint_line(points,color,width,null,Rect2())
		return
	var sx:=xf.x.length()
	var sy:=xf.y.length()
	var uniform:=sx>0.00001 and absf(sx-sy)<=maxf(sx,sy)*0.0001 and absf(xf.x.dot(xf.y))<=sx*sy*0.0001
	if aa and antialias and width>0.0 and uniform and can_screen():
		item.draw_set_transform_matrix(to_screen.affine_inverse())
		item.draw_polyline(xf*points,color*tint,width*sx,true)
		item.draw_set_transform_matrix(active)
	elif aa and antialias and width>0.0 and can_screen() and absf(xf.determinant())>0.00000001:
		draw_affine_polyline(points,color*tint,width,xf)
	else:
		item.draw_polyline(points,color*tint,width,aa and antialias)
# Beyond three half-widths a capped bisector shrinks BOTH edges of the
# strip. Keep full-width outer endpoints and share the inner intersection.
const MITER_LIMIT=3.0
static func needs_bevel(path:PackedVector2Array)->bool:
	var prev=Vector2.ZERO
	var first=Vector2.ZERO
	for i in range(1,path.size()):
		var d=(path[i]-path[i-1]).normalized()
		if d.is_zero_approx():continue
		if first.is_zero_approx():first=d
		if prev.dot(d)<2.0/(MITER_LIMIT*MITER_LIMIT)-1:return true
		prev=d
	return path.size()>2 and path[0].is_equal_approx(path[-1]) and first.dot(prev)<2.0/(MITER_LIMIT*MITER_LIMIT)-1

static func append_join(left:PackedVector2Array,right:PackedVector2Array,p:Vector2,a:Vector2,b:Vector2,radius:float,room:float,continuous=true):
	var m=(a+b).normalized()
	var cosine=clampf(m.dot(b),0.0,1.0)
	var threshold=1.0/MITER_LIMIT
	if cosine>0.99999:
		var v=m*radius
		left.append(p+v)
		right.append(p-v)
		return
	var weight=1.0 if cosine>=threshold else 0.0
	if continuous:
		var reach=radius*sqrt(maxf(0.0,1.0-cosine*cosine))/maxf(cosine,0.00001)
		# Same transition as ProfileMesh, without sampling a material profile
		# for an unstyled solid stroke. It remains continuous approaching the
		# miter threshold from either direction and also with a short segment.
		weight=smoothstep(threshold,minf(1.0,threshold+0.08),cosine)*(1.0 if reach<=0.00001 else smoothstep(1.0,1.15,room/reach))
	if cosine>0.99999 or weight>=0.99999:
		var v=m*(radius/maxf(cosine,0.00001))
		left.append(p+v)
		right.append(p-v)
		return
	var sign_side=1.0 if a.cross(b)>0 else -1.0
	var outer=left if sign_side>0 else right
	var inner=right if sign_side>0 else left
	var inner_limit=sqrt(radius*radius+room*room) if continuous else room
	var corner=p-m*sign_side*minf(radius/maxf(cosine,0.00001),inner_limit)
	var apex=p+m*sign_side*minf(radius/maxf(cosine,0.00001),radius*MITER_LIMIT)
	for normal in [a,b]:
		outer.append((p+normal*radius*sign_side).lerp(apex,weight))
		inner.append(corner)

static func affine_stroke_sides(points:PackedVector2Array,width:float)->Dictionary:
	var p:=PackedVector2Array()
	for v in points:
		if p.is_empty() or not p[-1].is_equal_approx(v):p.append(v)
	if p.size()<2:return {}
	var loop:=p.size()>2 and p[0].is_equal_approx(p[-1])
	if loop:p.resize(p.size()-1)
	if p.size()<2:return {}
	var left:=PackedVector2Array()
	var right:=PackedVector2Array()
	for i in p.size():
		var before:=posmod(i-1,p.size()) if loop else maxi(0,i-1)
		var after:=(i+1)%p.size() if loop else mini(p.size()-1,i+1)
		var incoming:Vector2=(p[i]-p[before]).normalized()
		var outgoing:Vector2=(p[after]-p[i]).normalized()
		if incoming.is_zero_approx():incoming=outgoing
		if outgoing.is_zero_approx():outgoing=incoming
		var n0:=Vector2(incoming.y,-incoming.x)
		var n1:=Vector2(outgoing.y,-outgoing.x)
		var room=minf(p[i].distance_to(p[before]),p[i].distance_to(p[after]))
		append_join(left,right,p[i],n0,n1,width*0.5,room,not loop)
	return {"left":left,"right":right,"closed":loop}

func draw_affine_polyline(points:PackedVector2Array,c:Color,width:float,xf:Transform2D):
	# Keep the engine's exact no-AA stroke as the opaque body, including
	# stroke width in document space. Only the fringe is generated here.
	item.draw_polyline(points,c,width,false)
	if c.a<=0.0:return
	var sides:=affine_stroke_sides(points,width)
	if sides.is_empty():return
	var left:PackedVector2Array=xf*sides.left
	var right:PackedVector2Array=xf*sides.right
	# The side outside the original strip is determined by the boundary
	# traversal and transform determinant, not by whether the path winds CW.
	# This also handles reflected figures and the inner edge of a closed ring.
	var winding:=1.0 if xf.determinant()>0.0 else -1.0
	# Under extreme compression, do not add more coverage than the width.
	var min_scale:=absf(xf.determinant())/maxf(xf.x.length()+xf.y.length(),0.000001)
	var feather:=minf(FRINGE,maxf(0.01,width*min_scale))
	if sides.closed:
		emit_fringe(left,c,winding,feather)
		emit_fringe(right,c,-winding,feather)
	else:
		right.reverse()
		left.append_array(right)
		emit_fringe(left,c,winding,feather)
func draw_texture(texture:Texture2D,position:Vector2):
	item.draw_texture(texture,position,tint)
func draw_colored_polygon(points:PackedVector2Array,color:Color):
	var c:=color*tint
	item.draw_colored_polygon(points,c)
	if aa and can_screen() and c.a>0.0:
		emit_fringe((to_screen*active)*points,c)
# Gradient UVs are evaluated in shape coordinates. The same transform and
# CanvasItem tint therefore apply in Edit, on the stage and at runtime.
func paint_mesh(ink:Dictionary,color:Color,paint:Resource,bounds:Rect2):
	var colors:=PackedColorArray([color*tint])
	if ink.get("profile",false):
		colors=ink.colors.duplicate()
		for i in colors.size():colors[i]*=tint
	if not paint or not paint.stops:
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),ink.indices,ink.points,colors)
		return
	var field=paint.coordinates(ink.points,bounds)
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),ink.indices,ink.points,colors,field.uv,PackedInt32Array(),PackedFloat32Array(),field.texture.get_rid())

func paint_polygon(points: PackedVector2Array, color: Color, paint: Resource, bounds: Rect2):
	var indices := Geometry2D.triangulate_polygon(points)
	if not indices.is_empty():
		paint_indexed_fill(points, indices, color, paint, bounds)

const FillCache = preload("fill_cache.gd")

# Art validates the local polygon before handing over its entry. Its pixel
# border also depends on the exact view and color. The gradient coordinates
# and draw commands are always computed for the current paint and target.
static func _fill_fringe(points: PackedVector2Array, xf: Transform2D, color: Color, saved: FillCache.Entry) -> Dictionary:
	if saved and not saved.ring.is_empty() and saved.view == xf and saved.tint == color:
		return saved.ring
	var ring := fringe_mesh(xf * points, color)
	if saved:
		saved.ring = ring
		saved.view = xf
		saved.tint = color
	return ring

# Reuse the triangles that Art already validated. Positions, gradient UVs,
# tint and one-pixel exterior coverage still follow the live transform.
func paint_indexed_fill(points: PackedVector2Array, indices: PackedInt32Array, color: Color,
		paint: Resource, bounds: Rect2, saved: FillCache.Entry = null):
	paint_mesh({"points": points, "indices": indices}, color, paint, bounds)
	if not aa or not can_screen():
		return
	var xf := to_screen * active
	if not paint:
		if color.a * tint.a > 0.0:
			_draw_fringe(_fill_fringe(points, xf, color * tint, saved))
		return
	if color.a <= 0.0 or not paint.stops or absf(xf.determinant()) < 0.00000001:
		return
	var ring := _fill_fringe(points, xf, color * tint, saved)
	if ring.is_empty():
		return
	var local: PackedVector2Array = xf.affine_inverse() * ring.points
	var field = paint.coordinates(local, bounds)
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),ring.indices,local,ring.colors,field.uv,PackedInt32Array(),PackedFloat32Array(),field.texture.get_rid())

func paint_line(path:PackedVector2Array,color:Color,width:float,paint:Resource,bounds:Rect2):
	var sides=affine_stroke_sides(path,width)
	if sides.is_empty():return
	paint_strip(strip_mesh(sides),sides,color,paint,bounds,1.0)

static func strip_mesh(sides:Dictionary):
	var count=sides.left.size()
	var vertices=PackedVector2Array()
	var indices=PackedInt32Array()
	for i in count:
		vertices.append(sides.left[i])
		vertices.append(sides.right[i])
	for i in count:
		if i+1==count and not sides.closed:break
		var a=2*i
		var b=2*((i+1)%count)
		for tri in [[a,a+1,b],[b,b+1,a+1]]:
			for j in 3:
				var k=tri[j]
				if k>=2 and vertices[k]==vertices[k-2]:tri[j]=k-2
			if tri[0]!=tri[2] and tri[1]!=tri[2] and tri[0]!=tri[1]:indices.append_array(tri)
	return {"points":vertices,"indices":indices}

# Keep the two sides of a closed strip distinct: the inner fringe faces
# into the hole, including after a negative scale or a world-space offset.
func paint_strip(ink,sides,color,paint,bounds,orientation):
	paint_mesh(ink,color,paint,bounds)
	if not aa or not can_screen():return
	var xf=to_screen*active
	if absf(xf.determinant())<0.00000001:return
	var winding=orientation*signf(xf.determinant())
	if sides.closed:
		line_fringe(sides.left,xf,color,paint,bounds,winding)
		line_fringe(sides.right,xf,color,paint,bounds,-winding)
	else:
		sides.right.reverse()
		line_fringe(sides.left+sides.right,xf,color,paint,bounds,winding)

func line_fringe(points,xf,color,paint,bounds,winding):
	if not paint or not paint.stops:
		emit_fringe(xf*points,color*tint,winding)
		return
	var ring=fringe_mesh(xf*points,color*tint,winding)
	if ring.is_empty():return
	var local=xf.affine_inverse()*ring.points
	var field=paint.coordinates(local,bounds)
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),ring.indices,local,ring.colors,field.uv,PackedInt32Array(),PackedFloat32Array(),field.texture.get_rid())

func paint_gradient_ink(ink,outlines,color,paint,bounds):
	paint_mesh(ink,color,paint,bounds)
	if ink.get("profile",false):
		profile_fringe(ink,outlines,paint,bounds)
		return
	var xf=to_screen*active
	if not aa or not can_screen() or absf(xf.determinant())<0.00000001:return
	for outline in outlines:
		if outline.size()<4 or outline[0]!=outline[-1]:continue
		var poly=PackedVector2Array()
		for i in outline:poly.append(ink.points[i])
		line_fringe(poly,xf,color,paint,bounds,0.0)

func shade_triangles(indices:PackedInt32Array,points:PackedVector2Array,colors:PackedColorArray):
	var adjusted:=colors.duplicate()
	for i in adjusted.size():adjusted[i]*=tint
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),indices,points,adjusted)
# A variable-width strip already has its precise topology. Apply coverage
# only along its exterior edges, never along triangle joins.
func shade_ink(ink:Dictionary,outlines:Array):
	shade_triangles(ink.indices,ink.points,ink.colors)
	if ink.get("profile",false):
		profile_fringe(ink,outlines,null,Rect2())
		return
	if not aa or not can_screen() or ink.colors.is_empty():return
	var c:Color=ink.colors[0]*tint
	var xf:=to_screen*active
	for outline in outlines:
		if outline.size()<4 or outline[0]!=outline[-1]:continue
		var poly:=PackedVector2Array()
		for i in outline:poly.append(xf*ink.points[i])
		emit_fringe(poly,c)
func emit_fringe(points:PackedVector2Array,c:Color,winding:=0.0,feather:=FRINGE,limit_turns:=false):
	_draw_fringe(fringe_mesh(points, c, winding, feather, limit_turns))

func _draw_fringe(ring: Dictionary):
	if ring.is_empty():return
	item.draw_set_transform_matrix(to_screen.affine_inverse())
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),ring.indices,ring.points,ring.colors)
	item.draw_set_transform_matrix(active)

static func fringe_mesh(points:PackedVector2Array,c:Color,winding:=0.0,feather:=FRINGE,limit_turns:=false)->Dictionary:
	# Omit repeated vertices before computing normals. The entire feather
	# sits outside the fill, including when the fill itself is translucent.
	var p := PackedVector2Array()
	for v in points:
		if p.is_empty() or p[-1].distance_squared_to(v) > 0.000001:
			p.append(v)
	if p.size() > 2 and p[0].distance_squared_to(p[-1]) <= 0.000001:
		p.resize(p.size() - 1)
	var count := p.size()
	if count < 3:
		return {}
	var sign_w := winding
	if sign_w == 0.0:
		var area := 0.0
		for i in count:
			area += (p[i] - p[0]).cross(p[(i + 1) % count] - p[0])
		if absf(area) < 0.00001:
			return {}
		sign_w = signf(area)

	# Every corner contributes one inner and one outer vertex. Reuse the
	# outgoing unit edge at the next corner and fill both triangles directly.
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var ids := PackedInt32Array()
	verts.resize(2 * count)
	colors.resize(2 * count)
	ids.resize(6 * count)
	var transparent := Color(c, 0.0)
	var a := (p[0] - p[-1]).normalized()
	var n0 := Vector2(a.y, -a.x) * sign_w
	for i in count:
		var next := (i + 1) % count
		var b := (p[next] - p[i]).normalized()
		var n1 := Vector2(b.y, -b.x) * sign_w
		var m := (n0 + n1).normalized()
		if m.is_zero_approx():
			m = n1
		var out := m * feather / maxf(0.5, m.dot(n1))
		if limit_turns and a.cross(b) * sign_w < 0:
			# Limit reentrant corners to half of each edge to prevent
			# the adjacent strips folding through each other.
			var reach := maxf(absf(out.dot(a)), absf(out.dot(b)))
			var span := minf(p[i].distance_to(p[i - 1]), p[i].distance_to(p[next]))
			if reach > span * 0.5:
				out *= span * 0.5 / reach

		var j := 2 * i
		verts[j] = p[i]
		verts[j + 1] = p[i] + out
		colors[j] = c
		colors[j + 1] = transparent
		a = b
		n0 = n1
	_ring_indices(ids, 0, count)
	return {"points": verts, "colors": colors, "indices": ids}

# A union is already in one coordinate system and has positive directed
# exterior rings. Do not cover the original triangles individually.
func shade_union(ink:Dictionary,color:Color):
	paint_mesh(ink,color,null,Rect2())
	if not aa or not can_screen():return
	var outlines=preload("stroke_union.gd").extract(ink)
	var xf=to_screen*active
	for outline in outlines:
		var poly=PackedVector2Array()
		for idx in outline:poly.append(xf*ink.points[idx])
		emit_fringe(poly,color*tint,signf(xf.determinant()),FRINGE,true)

# Faces are consistently wound, but editor_ink can trace a boundary in
# either direction. Only triangles touching the first vertex of an outline
# can determine its direction. Keep both directed edges for mirrored art.
static func _boundary_signs(xy: PackedVector2Array, faces: PackedInt32Array, starts: Dictionary) -> Dictionary:
	var signs := {}
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if not (starts.has(a) or starts.has(b) or starts.has(c)):
			continue
		var direction := signf((xy[b] - xy[a]).cross(xy[c] - xy[a]))
		signs[Vector2i(a, b)] = direction
		signs[Vector2i(b, c)] = direction
		signs[Vector2i(c, a)] = direction
	return signs

# Inner and outer vertices are interleaved. Emit exactly two triangles for
# each edge and wrap to this ring's first vertex, including dashed profiles.
static func _ring_indices(ids: PackedInt32Array, start: int, count: int):
	var t := 3 * start
	for i in count:
		var j := start + 2 * i
		var k := start + 2 * ((i + 1) % count)
		ids[t] = j
		ids[t + 1] = j + 1
		ids[t + 2] = k
		ids[t + 3] = k
		ids[t + 4] = j + 1
		ids[t + 5] = k + 1
		t += 6

# Fade the per-vertex color on both the inner and outer boundaries.
# All rings share one draw call, including disconnected dash spans.
func profile_fringe(ink: Dictionary, outlines: Array, paint, bounds: Rect2):
	if not aa or not can_screen() or outlines.is_empty():
		return
	var xf: Transform2D = to_screen * active
	if absf(xf.determinant()) < 0.00000001:
		return
	var rings := []
	var starts := {}
	var count := 0
	for outline in outlines:
		if outline.size() >= 4 and outline[0] == outline[-1]:
			rings.append(outline)
			starts[outline[0]] = true
			count += outline.size() - 1
	if count == 0:
		return

	var xy: PackedVector2Array = xf * ink.points
	var source: PackedColorArray = ink.colors
	var contact: Dictionary = ink.get("contact", {})
	var orientation: float = ink.get("coverage_sign", 0.0) * signf(xf.determinant())
	var signs := _boundary_signs(xy, ink.indices, starts) if orientation == 0 else {}
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	vertices.resize(2 * count)
	colors.resize(2 * count)
	indices.resize(6 * count)
	var start := 0
	for outline in rings:
		var n: int = outline.size() - 1
		var first: int = outline[0]
		var second: int = outline[1]
		var sign_w := orientation
		if sign_w == 0:
			sign_w = signs.get(Vector2i(first, second), -signs.get(Vector2i(second, first), 0.0))
		var n0 := (xy[first] - xy[outline[n - 1]]).normalized().orthogonal() * sign_w
		for i in n:
			var idx: int = outline[i]
			var p := xy[idx]
			var n1 := (xy[outline[i + 1]] - p).normalized().orthogonal() * sign_w
			var m := (n0 + n1).normalized()
			if m.is_zero_approx():
				m = n1
			var j := start + i * 2
			vertices[j] = p
			# Continue side coverage to the cut plane, never across it.
			# The two triangles across a touching cap have zero area.
			if contact.has(idx):
				vertices[j + 1] = p + (p - xy[contact[idx]]).normalized() * FRINGE
			else:
				vertices[j + 1] = p + m * FRINGE / maxf(0.5, m.dot(n1))
			var col := source[idx] * tint
			colors[j] = col
			colors[j + 1] = Color(col, 0.0)
			n0 = n1
		_ring_indices(indices, start, n)
		start += 2 * n
	var local := xf.affine_inverse() * vertices
	if paint and paint.stops:
		var field = paint.coordinates(local, bounds)
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, local, colors, field.uv, PackedInt32Array(), PackedFloat32Array(), field.texture.get_rid())
	else:
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, local, colors)
