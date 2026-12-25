extends SceneTree
const Reader=preload("res://addons/atelier/editor/importer.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")

func _initialize():
	var r=Reader.new()
	var a=r.read("res://tests/animate/neutral_fixture.svg")
	assert(not a.is_empty(),r.error)
	assert(a.shapes.size()==5)
	var raw={}
	for s in a.shapes:
		assert(s.has_meta("generated_svg_id"))
		raw[s.svg_id]=s
	var b=r.read("res://tests/animate/neutral_xfl_mapped.svg")
	assert(not b.is_empty(),r.error)
	assert(b.shapes.size()==3)
	for s in b.shapes:assert(not s.has_meta("generated_svg_id"))
	var mapping={"badge_base__shape":["Layer2_0_FILL","Layer2_0_1_STROKES"],"badge_light__shape":["Layer1_0_FILL","Layer1_0_1_STROKES"],"badge_detail__shape":["","Layer0_0_1_STROKES"]}
	for s in b.shapes:
		var pair=mapping[s.svg_id]
		var line=raw[pair[1]]
		assert(Diff.equal(Diff.signature(s).geometry,Diff.signature(line).geometry),s.svg_id)
		assert(s.matrix.is_equal_approx(line.matrix) and s.stroke.is_equal_approx(line.stroke) and is_equal_approx(s.width,line.width))
		if pair[0]!="":
			assert(s.fill.is_equal_approx(raw[pair[0]].fill) and s.closed)
		else:assert(s.fill.a==0.0 and not s.closed)
	print("PASS Animate 2024 actual SVG: 5 fill/stroke paths via local defs/use")
	print("PASS Animate-authored XFL bridged SVG: 3 named canonical curves, exact stroke points/Bezier geometry, matrices and color/alpha match Adobe export")
	quit()
