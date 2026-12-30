extends SceneTree

const Adapter = preload("res://addons/atelier/editor/file_adapter.gd")
const Art = preload("res://addons/atelier/runtime/art.gd")
const SPLIT = "Составные области разделены. Проверьте отверстия."
const L = preload("res://addons/atelier/editor/localization.gd")

# Neutral 460 × 270 rectangle and r=80 disk. Edge order, fill sides and
# quadratic controls from Animate 2024 Modify > Combine Objects > Punch.
const RECT = '<Edge fillStyle1="1" edges="!1600 1600|10800 1600!10800 1600|10800 7000!10800 7000|1600 7000!1600 7000|1600 1600"/>'
const DISK = '<Edge fillStyle0="1" edges="!7800 4200[7800 4863 7331 5331!7331 5331[6863 5800 6200 5800!6200 5800[5537 5800 5069 5331!5069 5331[4600 4863 4600 4200!4600 4200[4600 3537 5069 3069!5069 3069[5537 2600 6200 2600!6200 2600[6863 2600 7331 3069!7331 3069[7800 3537 7800 4200"/>'
const ISLAND = '<Edge fillStyle1="1" edges="!5800 3800|6600 3800|6600 4600|5800 4600|5800 3800"/>'
const OTHER = '<Edge fillStyle1="1" edges="!12000 2000|13400 2000|13400 3400|12000 3400|12000 2000"/>'
const DOC = """<DOMDocument width="720" height="460"><timelines><DOMTimeline name="Test"><layers><DOMLayer name="Punch">
<frames><DOMFrame><elements><DOMShape isDrawingObject="true"><fills><FillStyle index="1"><SolidColor color="#348CA7" alpha="0.650980392156863"/></FillStyle></fills>
<edges>%s</edges></DOMShape></elements></DOMFrame></frames></DOMLayer></layers></DOMTimeline></timelines></DOMDocument>"""


static func fixture(edges: String) -> Dictionary:
	var path := "user://scissors-%d.fla" % Time.get_ticks_usec()
	var writer := ZIPPacker.new()
	assert(writer.open(path) == OK)
	assert(writer.start_file("DOMDocument.xml") == OK)
	assert(writer.write_file((DOC % edges).to_utf8_buffer()) == OK)
	assert(writer.close_file() == OK and writer.close() == OK)
	var plan := Adapter.prepare(path, "auto")
	assert(DirAccess.remove_absolute(path) == OK)
	return plan


static func artwork(plan: Dictionary) -> Array:
	assert(plan.has("scenes") and plan.has_stage, str(plan))
	var stage = plan.scenes[0].instantiate()
	var arts = stage.find_children("*", "Node2D", true, false).filter(func(n):return n is Art)
	assert(arts.size() == 1)
	var paths = arts[0].document.shapes
	print("TRACE FLA ", plan.path.get_file(), " IDs ", paths.map(func(s):return [s.svg_id,s.compound_owner]), " warnings ", plan.warnings)
	stage.free()
	return paths


static func covers(paths: Array, p: Vector2) -> bool:
	var art := Art.new()
	art.document = {"shapes": paths}
	var inside := false
	for s in paths:
		if s.compound_owner != "" and s.compound_owner != s.svg_id:
			continue
		var ink = art.compound_ink(s, art.contour(s), art.subpaths(s))
		for i in range(0, ink.indices.size(), 3):
			if Geometry2D.is_point_in_polygon(p, PackedVector2Array([ink.points[ink.indices[i]], ink.points[ink.indices[i+1]], ink.points[ink.indices[i+2]]])):
				inside = true
	art.free()
	return inside


func _initialize():
	var args := OS.get_cmdline_user_args()
	var plan := Adapter.prepare(args[0], "auto") if args.size() > 0 else fixture(DISK + RECT)
	var paths := artwork(plan)
	var center := Vector2(310,210)
	print("TRACE coverage band ", covers(paths, Vector2(115,168)), " center ", covers(paths, center))
	assert(paths.size() == 2 and not plan.warnings.has(L.t(SPLIT)))
	assert(paths[0].compound_owner == paths[1].svg_id and paths[1].compound_owner == paths[1].svg_id)
	assert(paths[0].curve.point_count == 9 and paths[1].curve.point_count == 5)
	assert(not paths[1].even_odd and is_equal_approx(paths[1].fill.a,166.0/255.0))
	assert(covers(paths, Vector2(115,168)) and not covers(paths, center))
	print("PASS Adobe Punch retains a transparent inner disk, alpha and editable quadratic controls")
	if args.size() > 1:
		var notch := artwork(Adapter.prepare(args[1], "auto"))
		assert(notch.size() == 1 and notch[0].compound_owner.is_empty())
		assert(not covers(notch, Vector2(500,210)) and covers(notch, center))
		print("PASS Adobe Punch notch remains a single contour")
	var nested := fixture(ISLAND + OTHER + RECT + DISK)
	var three := artwork(nested)
	assert(nested.warnings.is_empty() and three.size() == 4)
	assert(three[1].compound_owner == "" and three[0].compound_owner == three[2].svg_id)
	assert(covers(three, center) and covers(three, Vector2(621,123)) and not covers(three, Vector2(263,210)))
	print("PASS nested island and disjoint panel retain separate paint")
	for bad in [DISK.replace("fillStyle0","fillStyle1"),
			'<Edge fillStyle0="1" edges="!9000 2100|12000 2100|12000 4300|9000 4300|9000 2100"/>',
			'<Edge fillStyle0="1" edges="!9000 2100|10800 2100|10800 4300|9000 4300|9000 2100"/>']:
		var ambiguous := fixture(RECT + bad)
		var separate := artwork(ambiguous)
		assert(separate.size() == 2 and ambiguous.warnings.has(L.t(SPLIT)))
		assert(separate.all(func(s):return s.compound_owner.is_empty()))
	print("PASS ambiguous winding, crossings and touching loops retain import warning")
	quit()
