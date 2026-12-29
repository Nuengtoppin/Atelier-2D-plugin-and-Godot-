@tool
extends RefCounted
const Bezier=preload("bezier_cage.gd")
const FRAME_BASIS = "smooth_frame_basis_v1"

# Cubic Hermite interpolation of *displacement*, not of the artist's
# contours. Zero slope at a reversal avoids ringing between control points.
static func slope(a:float,b:float)->float:
	return 0.0 if a*b<=0.0 else 2.0*a*b/(a+b)

static func refine(row:PackedVector2Array,steps:int)->PackedVector2Array:
	var d:=PackedVector2Array([row[1]-row[0]])
	for i in range(1,row.size()-1):
		var a:=row[i]-row[i-1]
		var b:=row[i+1]-row[i]
		d.append(Vector2(slope(a.x,b.x),slope(a.y,b.y)))
	d.append(row[-1]-row[-2])
	var result:=PackedVector2Array()
	for i in row.size()-1:
		var diff:=row[i+1]-row[i]
		var c:=3.0*diff-2.0*d[i]-d[i+1]
		var q:=d[i]+d[i+1]-2.0*diff
		for j in steps:
			var t:=float(j)/steps
			result.append(row[i]+t*(d[i]+t*(c+t*q)))
	result.append(row[-1])
	return result

static func dense(delta:PackedVector2Array,nx:int,ny:int,count:int)->PackedVector2Array:
	var rows:Array[PackedVector2Array]=[]
	for j in ny:rows.append(refine(delta.slice(j*nx,(j+1)*nx),count/(nx-1)))
	var column:=PackedVector2Array()
	column.resize(ny)
	var points:=PackedVector2Array()
	points.resize((count+1)*(count+1))
	for x in count+1:
		for j in ny:column[j]=rows[j][x]
		var values:=refine(column,count/(ny-1))
		for y in count+1:points[x+y*(count+1)]=values[y]
	return points

# Estimate only, for parallel displacements starting from rest. Per triangle
# the displacement gradient has rank one, so det(I + tD) = 1 + t trace(D).
# The regular area and rim checks still decide whether to publish the pose.
static func translation_limit(g:Dictionary,change:PackedVector2Array,count:int)->float:
	var d:=dense(change,g.x.size(),g.y.size(),count)
	var inv:=Vector2(count,count)/Vector2(g.box.size)
	var slope:=0.0
	for y in count:
		for x in count:
			var i:=x+y*(count+1)
			var j:=i+count+1
			slope=minf(slope,(d[i+1].x-d[i].x)*inv.x+(d[j].y-d[i].y)*inv.y)
			slope=minf(slope,(d[j+1].x-d[j].x)*inv.x+(d[j+1].y-d[i+1].y)*inv.y)
	return 0.998/-slope if slope < -0.998 else 1.0

static func build(g:Dictionary,field)->bool:
	var nx:int=g.x.size()
	var ny:int=g.y.size()
	var count:int=field.cells.x
	if count%(nx-1) or count%(ny-1):return false
	var delta: PackedVector2Array
	if not g.has(FRAME_BASIS):
		delta = dense(g.delta, nx, ny, count)
	else:
		# Component-wise slope limiting is not rotation invariant. Interpolate
		# the bend in its original axes, then return to the posed grid.
		var basis = g[FRAME_BASIS]
		if not basis is Transform2D or not basis.is_finite() or basis.determinant() <= 0.0000001: return false
		var inverse: Transform2D = basis.affine_inverse()
		var local: PackedVector2Array = g.delta.duplicate()
		var origin := local[0]
		for i in local.size():
			var rest: Vector2 = g.box.size * Vector2(g.x[i % nx], g.y[i / nx])
			local[i] = inverse.basis_xform(rest + local[i] - origin) - rest
		delta = dense(local, nx, ny, count)
		for i in delta.size():
			var rest: Vector2 = field.rest[i] - g.box.position
			delta[i] = basis.basis_xform(rest + delta[i]) - rest + origin
	if g.has(Bezier.KEY):
		if not Bezier.valid(g):return false
		if g.has(Bezier.NET):
			Bezier.add_net(delta,g[Bezier.NET],count,Bezier.divisions(g))
		else:Bezier.add_patch(delta,g[Bezier.KEY],count)
	var points:PackedVector2Array=field.rest.duplicate()
	for i in points.size():points[i]+=delta[i]
	# Convex coarse cells alone do not guarantee a valid cubic patch.
	var tri:PackedInt32Array=field.triangles
	for i in range(0,tri.size(),3):
		var a:=points[tri[i]]
		if (points[tri[i+1]]-a).cross(points[tri[i+2]]-a)<=0.000001:return false
	var rim:=PackedVector2Array()
	var stride:=count+1
	for i in count:rim.append(points[i])
	for i in count:rim.append(points[count+i*stride])
	for i in count:rim.append(points[-1-i])
	for i in count:rim.append(points[(count-i)*stride])
	# Test blocks of neighbouring segments before testing individual pairs.
	var boxes:Array[Rect2]=[]
	var blocks:Array[Rect2]=[]
	for i in rim.size():
		var rect:=Rect2(rim[i-1],Vector2.ZERO).expand(rim[i])
		for block in blocks.size():
			if not rect.intersects(blocks[block],true):continue
			for j in range(block*8,mini(i-1,block*8+8)):
				if i==rim.size()-1 and j==0:continue
				if rect.intersects(boxes[j],true) and Geometry2D.segment_intersects_segment(rim[i-1],rim[i],rim[j-1],rim[j])!=null:return false
		if i%8==0:blocks.append(rect)
		else:blocks[-1]=blocks[-1].merge(rect)
		boxes.append(rect)
	field.posed=points
	return true
