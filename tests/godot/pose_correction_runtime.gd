extends SceneTree

const SCENE="res://tests/proof/PoseCorrections.tscn"
const Param=preload("res://addons/atelier/runtime/parameter.gd")

func _initialize():
	call_deferred("check")

func at(art,s):
	art.refresh_values()
	return art.anchors(s)[1]

func mark(art,s):
	var marks=[]
	var path=art.rendered_contour(s,marks,Transform2D.IDENTITY)
	for i in marks.size():
		if is_equal_approx(marks[i],1.0):return path[i]
	return Vector2.INF

func check():
	var scene=load(SCENE)
	var fig=scene.instantiate()
	var other=scene.instantiate()
	root.add_child(fig)
	root.add_child(other)
	var a=fig.get_node("RightPupil")
	var b=other.get_node("RightPupil")
	var s=a.document.shapes[0]
	var t=b.document.shapes[0]
	var saved=a.pose_corrections.duplicate(true)
	var offset=saved.RightPupil[0].points.p1
	b.pose_corrections={}
	var at_a=at(a,s)
	var base=at(b,t)
	assert((at_a-base).distance_to(Vector2(6,-4))<0.01)
	assert(at_a.distance_to(mark(a,s))<0.001)
	assert((a.pose_curve(s).get_point_out(1)-s.curve.get_point_out(1)).distance_to(Vector2(4,3))<0.01)
	assert(a.pose_corrections==saved and not b.pose_corrections)
	print("PASS saved point, tangent and rendered path; independent instances")
	var head=fig.get_node("HeadX")
	var x=fig.get_node("GazeX")
	var y=fig.get_node("GazeY")
	var old=head.name
	head.name="Renamed"
	assert(at(a,s).is_equal_approx(at_a))
	head.name=old
	for sample in [0.0,0.4,1.0]:
		x.value=sample
		a.refresh_values()
		assert(a.Corrections.field(a,s.svg_id).is_empty())
		assert(a.pose_curve(s).get_point_out(1)==s.curve.get_point_out(1))
	x.value=0.7
	y.value=0.0
	a.refresh_values()
	assert(a.Corrections.field(a,s.svg_id).is_empty())
	y.value=-0.104
	head.value=-0.001
	a.refresh_values()
	assert(a.Corrections.field(a,s.svg_id).is_empty())
	assert(at(b,t).is_equal_approx(base))
	print("PASS neutral, opposite side, next key, stable ID and idle second actor")
	head.value=12.375
	var point=at(a,s)
	assert(point.is_equal_approx(at_a))
	var original=a.effects
	a.effects={"rules":{s.svg_id:{"gaze_x":{"enabled":true,"priority":0,"strength":100.0,"mix":false}}}}
	assert(at(a,s).distance_to(point)<0.001)
	var traced=a.FX.solve(a,s,1)
	assert(traced.trace[-1][1].distance_to(offset[0])<0.001)
	assert(a.contour(s).size()>4 and at(a,s).distance_to(mark(a,s))<0.001)
	a.effects=original
	print("PASS post-mix correction applied exactly once before constraints")
	var previous=Vector2.ZERO
	for index in 201:
		head.value=lerpf(12.375,15.5,index/200.0)
		a.refresh_values()
		var value=a.Corrections.field(a,s.svg_id).p1[0]
		assert(value.is_finite())
		if index>0:assert(previous.distance_to(value)<0.1)
		previous=value
	assert(previous.is_equal_approx(saved.RightPupil[1].points.p1[0]))
	print("PASS 201 samples across neighbouring authored combinations without a jump")
	head.value=12.375
	var clone=x.duplicate()
	fig.add_child(clone)
	a.refresh_values()
	assert(a.Corrections.field(a,s.svg_id).is_empty())
	clone.free()
	assert(at(a,s).distance_to(point)<0.001)
	var key=str(x.get_meta(Param.ID))
	x.remove_meta(Param.ID)
	a.refresh_values()
	assert(a.Corrections.field(a,s.svg_id).is_empty())
	x.set_meta(Param.ID,key)
	assert(at(a,s).distance_to(point)<0.001)
	print("PASS missing or duplicate driver suppresses residual, restoring ID restores pose")
	var player=AnimationPlayer.new()
	fig.add_child(player)
	var library=AnimationLibrary.new()
	var anim=Animation.new()
	var track=anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(track,NodePath("GazeX:value"))
	anim.track_insert_key(track,0.0,0.4)
	anim.track_insert_key(track,1.0,0.7)
	library.add_animation("Pose",anim)
	player.add_animation_library("",library)
	player.play("Pose")
	player.seek(0.5,true)
	a.refresh_values()
	# Both saved samples influence this frame. First has half coverage,
	# second has the same Gaze coverage attenuated by the Head distance.
	assert(is_equal_approx(x.value,0.55))
	var other_weight=0.5*(1.0-smoothstep(0.0,15.5,15.5-12.375))
	var odds=other_weight/(1.0-other_weight)
	var expected=(offset[0]+saved.RightPupil[1].points.p1[0]*odds)/(2.0+odds)
	assert(a.Corrections.field(a,s.svg_id).p1[0].distance_to(expected)<0.001)
	player.seek(1.0,true)
	assert(at(a,s).distance_to(point)<0.001)
	assert(at(b,t).distance_to(base)<0.001)
	print("PASS native AnimationPlayer drives the existing shared value through overlapping corrections")
	quit()
