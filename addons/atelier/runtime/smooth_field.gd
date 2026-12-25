@tool
extends RefCounted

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

static func build(g:Dictionary,field)->bool:
	var nx:int=g.x.size()
	var ny:int=g.y.size()
	var count:int=field.cells.x
	if count%(nx-1) or count%(ny-1):return false
	var rows:Array[PackedVector2Array]=[]
	for j in ny:rows.append(refine(g.delta.slice(j*nx,(j+1)*nx),count/(nx-1)))
	var column:=PackedVector2Array()
	column.resize(ny)
	var points:PackedVector2Array=field.rest.duplicate()
	for x in count+1:
		for j in ny:column[j]=rows[j][x]
		var values:=refine(column,count/(ny-1))
		for y in count+1:points[x+y*(count+1)]+=values[y]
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
