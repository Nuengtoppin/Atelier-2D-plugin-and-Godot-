extends SceneTree
const Sink=preload("curve_hit_checks.gd").Sink
const FILE="res://tests/proof/SurfaceXY.tscn"
const REF="res://tests/proof/SurfaceXY.bin"
const COLOR=Color("1562ef")

static func measure(ink):
	var art=ink.surface_target
	var s=ink.document.shapes[0]
	assert(ink.has_surface() and s.closed and s.fill.is_equal_approx(COLOR) and not art.relief.light)
	var field=art.surface_field()
	assert(field.prepare(art) and field.gain>0.0 and field.positive())
	var path=ink.contour(s)
	var sink=Sink.new()
	ink.render_to(sink,true)
	assert(sink.fills.size()==1 and sink.fills[0][1].is_equal_approx(COLOR))
	var polygon=sink.fills[0][0]
	assert(polygon==path.slice(0,-1) and path[0]==path[-1],str([path.size(),polygon.size(),path[0].distance_to(path[-1])]))
	assert(not sink.ink.is_empty() or not sink.strokes.is_empty())
	assert(ink.overlay_paths.size()==2 and ink.overlay_paths[1][1]==path)
	for i in s.curve.point_count:
		var q=field.field.map(s.curve.get_point_position(i))
		assert(Array(path).any(func(p):return p.distance_to(q)<0.01))
	return path

func _initialize():run.call_deferred()

func run():
	var data=FileAccess.open(REF,FileAccess.READ).get_var()
	var scene=load(FILE).instantiate()
	root.add_child(scene)
	var ink=scene.get_node(data.ink)
	assert(ink.document.shapes[0].point_ids==data.ids)
	for point in data.cases:
		for i in 2:scene.get_node(data.axes[i]).value=point[i]
		for frame in 4:await process_frame
		var path=measure(ink)
		var ref=data.cases[point]
		assert(ref.size()==path.size())
		for i in path.size():assert(path[i].distance_to(ref[i])<0.01)
	print("PASS Surface XY runtime fill, IDs and projected contour agree with Edit for ",data.cases.size()," poses")
	quit()
