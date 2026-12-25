@tool
extends RefCounted

class Sink:
	extends RefCounted
	var xf=Transform2D.IDENTITY
	var ink=[]
	var strokes=[]
	var fills=[]
	func draw_set_transform_matrix(value):xf=value
	func shade_triangles(indices,points,colors):ink.append({"points":xf*points,"indices":indices,"colors":colors})
	func draw_polyline(points,color,width,aa):strokes.append([xf*points,color,width,aa])
	func draw_colored_polygon(points,color):fills.append([xf*points,color])
	func draw_texture(_texture,_p):pass

static func has_hit(picker,paths,p):
	for path in paths:
		if picker.touches(path,p,PackedVector2Array()):return true
	return false

static func actual_geometry(host,art):
	var sink=Sink.new()
	art.render_to(sink,true)
	var fresh=host.picking.geometry(art)
	var cached=host.picking.visible_geometry(art)
	assert(art.overlay_ready and fresh==cached)
	var i=0
	var canvas=art.get_viewport_transform()*art.global_transform
	for path in cached:
		if path.size()<=4:continue
		assert(path[4].indices==sink.ink[i].indices)
		# Same full mesh forwarded to renderer, in the same drawing space.
		var a=path[4].points
		var b=canvas*sink.ink[i].points
		assert(a.size()==b.size())
		for j in a.size():assert(a[j].distance_to(b[j])<0.0001)
		var tri=path[4].indices
		var point=(a[tri[0]]+a[tri[1]]+a[tri[2]])/3.0
		assert(host.picking.touches(path,point,PackedVector2Array()))
		i+=1
	assert(i==sink.ink.size() and i>0)
	return fresh

static func check_taper(host,thread):
	var shape=thread.document.shapes[0]
	var marks=[]
	var path=thread.contour(shape,marks)
	var cut=thread.Patch.cut(path,marks,thread.patch_rule.spans,thread.mask_for(shape))
	assert(cut.removed>0)
	var paths=actual_geometry(host,thread)
	assert(paths.all(func(p):return p[3]==0))
	var xf=thread.get_viewport_transform()*thread.global_transform*shape.matrix
	var hidden_misses=0
	for piece in cut.pieces:
		if not piece[3]:continue
		var pos=xf*((piece[0]+piece[1])*0.5)
		if not has_hit(host.picking,paths,pos):hidden_misses+=1
	assert(hidden_misses>0)
	var thin_misses=0
	var wide_hits=0
	for ri in cut.runs.size():
		var run=cut.runs[ri]
		var material=cut.run_marks[ri]
		for j in range(1,run.size()):
			var center=(run[j-1]+run[j])*0.5
			var normal=(run[j]-run[j-1]).normalized().orthogonal()
			var strength=thread.VariableStroke.width(shape,(material[j-1]+material[j])*0.5)/shape.width
			if strength<0.15:
				# This point would hit the old uniform stroke, not the actual tapered ribbon.
				var pos=xf*(center+normal*shape.width*0.4)
				if not has_hit(host.picking,paths,pos):thin_misses+=1
			elif strength>0.8:
				if has_hit(host.picking,paths,xf*(center+normal*shape.width*0.2)):wide_hits+=1
	assert(thin_misses>0 and wide_hits>0)
	print("PASS T13d exact renderer/taper pick/overlay: wide hits ",wide_hits," thin former-stroke misses ",thin_misses," hidden AutoPatch misses ",hidden_misses)
