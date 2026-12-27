@tool
extends Resource

const Cage=preload("cage.gd")
const Field=preload("skin_field.gd")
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
	if Cage.failure(candidate)>=0:return false
	if not candidate.get("smooth",false) or limited:
		grid=candidate
		return true
	if field.bounds!=candidate.box or field.cells.x!=64:
		field.setup(candidate.box,Vector2i(64,64))
	if not Smooth.build(candidate,field):return false
	committed=candidate
	active=false
	for d in candidate.delta:
		if not d.is_zero_approx():
			active=true
			break
	emit_changed()
	return true

func map(p):
	if not active:return p
	if grid.get("smooth",false) and not limited:
		var cell:Vector2=((p-field.bounds.position)/field.bounds.size).clamp(Vector2.ZERO,Vector2.ONE)*Vector2(field.cells)
		var ij:=Vector2i(cell).min(field.cells-Vector2i.ONE)
		var u:=cell-Vector2(ij)
		var i:int=ij.x+ij.y*(field.cells.x+1)
		var j:int=i+field.cells.x+1
		var mapped:Vector2
		if u.x+u.y<=1.0:
			mapped=field.posed[i]*(1-u.x-u.y)+field.posed[i+1]*u.x+field.posed[j]*u.y
		else:mapped=field.posed[j+1]*(u.x+u.y-1)+field.posed[i+1]*(1-u.y)+field.posed[j]*(1-u.x)
		return mapped+(p-p.clamp(field.bounds.position,field.bounds.end))
	# Continue boundary displacement outside the cage for later poses.
	if not field.bounds.has_point(p):return p+Cage.sample(grid,p)
	return field.map(p)

# Adapted from Release01/folder.gd. Split on both axes and every triangle
# diagonal before mapping. Opposite traversals use the same material edges.
const Heat=preload("line_heat.gd")
func deform(path,marks,xf:Transform2D,mask={},gain=1.0):
	if not active or path.size()<2 or absf(xf.determinant())<0.000001:return path
	var world=xf*path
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
			var q=map(p)
			if gain!=1.0 or mask:q=p.lerp(q,gain*(Heat.weight(mask,lerpf(marks[i-1],marks[i],t)) if mask and keep else 1.0))
			if not out.is_empty() and out[-1].distance_squared_to(q)<0.00000001:continue
			out.append(q)
			if keep:ids.append(lerpf(marks[i-1],marks[i],t))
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
