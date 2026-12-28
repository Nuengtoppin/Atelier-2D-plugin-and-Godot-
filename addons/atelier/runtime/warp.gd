@tool
extends Resource

const Cage=preload("cage.gd")
const Field=preload("skin_field.gd")
const Bezier=preload("bezier_cage.gd")
const Smooth=preload("smooth_field.gd")
var limited=false
var field=Field.new()
var active=false
@export_storage var basis:=Transform2D.IDENTITY:
	set(value):
		basis=value
		emit_changed()
var committed:Dictionary={}
@export_storage var grid:Dictionary:
	get:return committed
	set(value):
		committed=value
		active=false
		limited=false
		if not grid.is_empty():
			active=grid.has(Bezier.KEY)
			for d in grid.delta:
				if not d.is_zero_approx():active=true
			if active:
				if grid.get("smooth",false):
					if field.bounds!=grid.box or field.cells.x!=64:field.setup(grid.box,Vector2i(64,64))
					limited=not Smooth.build(grid,field)
				if limited or not grid.get("smooth",false):
					if field.bounds!=grid.box or field.cells.x!=16:field.setup(grid.box,Vector2i(16,16))
					for i in field.rest.size():
						var p=field.rest[i]
						field.posed[i]=p+Cage.sample(grid,p)
		emit_changed()

# Editor trial. Failed smooth candidates must never be made observable
# as a linear pose. Smooth.build publishes posed points only on success.
func try_grid(candidate:Dictionary)->bool:
	if Cage.failure(candidate)>=0 or not Bezier.valid(candidate) or (limited and candidate.has(Bezier.KEY)):return false
	if not candidate.get("smooth",false) or limited:
		grid=candidate
		return true
	if field.bounds!=candidate.box or field.cells.x!=64:
		field.setup(candidate.box,Vector2i(64,64))
	if not Smooth.build(candidate,field):return false
	committed=candidate
	active=candidate.has(Bezier.KEY)
	for d in candidate.delta:
		if not d.is_zero_approx():
			active=true
			break
	emit_changed()
	return true

static func map_smooth(p:Vector2,box:Rect2,size:Vector2i,posed:PackedVector2Array)->Vector2:
	var count:=Vector2(size)
	var stride:=size.x+1
	var cell:=((p-box.position)/box.size).clamp(Vector2.ZERO,Vector2.ONE)*count
	var ij:=Vector2i(cell).min(size-Vector2i.ONE)
	var u:=cell-Vector2(ij)
	var i:=ij.x+ij.y*stride
	var j:=i+stride
	var q:Vector2
	if u.x+u.y<=1.0:
		q=posed[i]*(1-u.x-u.y)+posed[i+1]*u.x+posed[j]*u.y
	else:
		q=posed[j+1]*(u.x+u.y-1)+posed[i+1]*(1-u.y)+posed[j]*(1-u.x)
	return q+(p-p.clamp(box.position,box.end))

func map(p):
	if not active:return p
	if grid.get("smooth",false) and not limited:
		return map_smooth(p,field.bounds,field.cells,field.posed)
	# Continue boundary displacement outside the cage for later poses.
	if not field.bounds.has_point(p):return p+Cage.sample(grid,p)
	return field.map(p)

# Adapted from Release01/folder.gd. Split on both axes and every triangle
# diagonal before mapping. Opposite traversals use the same material edges.
const Heat=preload("line_heat.gd")
# A shared Warp visits several paths per frame. Cache only the exact
# subdivision in grid space. Gain, posed vertices, and the inverse transform
# stay live. Marked, masked and legacy paths always take the full route.
const MAX_SPLITS := 64
const MAX_SPLIT_POINTS := 65536
var _subdivisions: Dictionary[PackedVector2Array, PackedVector2Array] = {}
var _stored_points := 0
var last_input := PackedVector2Array()
var last_bounds := Rect2()
var last_cells := Vector2i()
var split := PackedVector2Array()

func _select_split(world: PackedVector2Array) -> bool:
	if field.cells != last_cells or field.bounds != last_bounds:
		_subdivisions.clear()
		_stored_points = 0
		last_cells = field.cells
		last_bounds = field.bounds
	last_input = world
	# Never clear a shared packed array in place. It may still belong to a
	# different contour on this same resource.
	split = _subdivisions.get(world, PackedVector2Array())
	return not split.is_empty()

func _remember_split():
	var cost := last_input.size() + split.size()
	if cost > MAX_SPLIT_POINTS:
		return
	while _subdivisions.size() >= MAX_SPLITS or _stored_points + cost > MAX_SPLIT_POINTS:
		var oldest: PackedVector2Array = _subdivisions.keys().front()
		_stored_points -= oldest.size() + _subdivisions[oldest].size()
		_subdivisions.erase(oldest)
	_subdivisions[last_input] = split
	_stored_points += cost

func mapped_split(gain:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	var posed:PackedVector2Array=field.posed
	var box:Rect2=field.bounds
	var size:Vector2i=field.cells
	for k in split.size():
		var p:=split[k]
		var q:=map_smooth(p,box,size,posed)
		if gain!=1.0:q=p.lerp(q,gain)
		if k==split.size()-1:
			if out.size()>1 and out[-1].distance_squared_to(q)<0.00000001:out.resize(out.size()-1)
		elif not out.is_empty() and out[-1].distance_squared_to(q)<0.00000001:continue
		out.append(q)
	return out

func deform(path,marks,xf:Transform2D,mask={},gain=1.0):
	if not active or path.size()<2 or absf(xf.determinant())<0.000001:return path
	var world:PackedVector2Array=xf*path
	var cacheable=marks==null and not mask and grid.get("smooth",false) and not limited and world.size()<=4096
	if cacheable and _select_split(world):
		return xf.affine_inverse() * mapped_split(gain)
	var out=PackedVector2Array()
	var ids=[]
	var keep=marks!=null and marks.size()==path.size()
	var scale=Vector2(field.cells)/field.bounds.size
	for i in range(1,world.size()):
		var a=(world[i-1]-field.bounds.position)*scale
		var b=(world[i]-field.bounds.position)*scale
		var cuts=[0.0]
		for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			var u=a.dot(axis)
			var v=b.dot(axis)
			for k in range(maxi(0,floori(minf(u,v))+1),mini(ceili(maxf(u,v)),int(axis.dot(Vector2(field.cells)))+1)):
				cuts.append(inverse_lerp(u,v,k))
		cuts.sort()
		for t in cuts:
			var p=world[i-1].lerp(world[i],t)
			if cacheable:
				if split.size() + world.size() + 1 >= MAX_SPLIT_POINTS:
					cacheable = false
					split = PackedVector2Array()
				else:
					split.append(p)
			var q=map(p)
			if gain!=1.0 or mask:q=p.lerp(q,gain*(Heat.weight(mask,lerpf(marks[i-1],marks[i],t)) if mask and keep else 1.0))
			if not out.is_empty() and out[-1].distance_squared_to(q)<0.00000001:continue
			out.append(q)
			if keep:ids.append(lerpf(marks[i-1],marks[i],t))
	if cacheable:
		split.append(world[-1])
		_remember_split()
	var last=map(world[-1])
	if gain!=1.0 or mask:last=world[-1].lerp(last,gain*(Heat.weight(mask,marks[-1]) if mask and keep else 1.0))
	if out.size()>1 and out[-1].distance_squared_to(last)<0.00000001:
		out.resize(out.size()-1)
		if keep:ids.pop_back()
	out.append(last)
	if keep:
		ids.append(marks[-1])
		marks.assign(ids)
	return xf.affine_inverse()*out
