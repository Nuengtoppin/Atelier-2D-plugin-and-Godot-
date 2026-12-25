@tool
extends RefCounted
const Art=preload("res://addons/atelier/runtime/art.gd")
const Diff=preload("res://addons/atelier/editor/source_diff.gd")

static func find_art(unit,id):
	for n in unit.find_children("*","Node2D",true,false):
		if n is Art and n.document.shapes[0].svg_id==id:return n
	return null
static func check(host):
	var tree=host.get_tree()
	for i in 45:await tree.process_frame
	var file="res://tests/animate/neutral_xfl_mapped.svg"
	var rev="res://tests/animate/neutral_xfl_mapped_revised.svg"
	host.workspace.layers.show()
	host.choose()
	host.dialog.hide()
	host.dialog.file_selected.emit(file)
	await tree.process_frame
	var unit=host.chosen
	assert(unit and unit.svg_source.items.size()==3)
	var base=find_art(unit,"badge_base__shape")
	var detail=find_art(unit,"badge_detail__shape")
	assert(base and detail and base.document.shapes[0].closed and not detail.document.shapes[0].closed)
	assert(str(base.get_parent().name)=="BadgeBase")
	var base_id=base.document.item_id
	var ids=detail.document.shapes[0].point_ids.duplicate()
	host.focus(unit)
	host.workspace.run("import")
	var r=host.reimporter
	r.refresh()
	r.dialog.file_selected.emit(rev)
	assert(not r.accept.disabled,r.report.text)
	r.accept.pressed.emit()
	assert(unit.svg_source.file==rev,r.report.text)
	assert(base.document.item_id==base_id and detail.document.shapes[0].point_ids==ids)
	assert(base.document.shapes[0].fill.is_equal_approx(Color("#227799")))
	assert(detail.document.shapes[0].curve.get_point_position(1).is_equal_approx(Vector2(211,82)))
	print("PASS actual XFL-converted explicit mapping import/reimport, stable IDs on renamed output, edited fill and endpoint")
	var h=host.get_undo_redo()
	var root=EditorInterface.get_edited_scene_root()
	var hist=h.get_history_undo_redo(h.get_object_history_id(root))
	assert(hist.undo() and unit.svg_source.file==file)
	assert(detail.document.shapes[0].curve.get_point_position(1).is_equal_approx(Vector2(210,82)))
	assert(hist.redo() and unit.svg_source.file==rev)
	print("PASS XFL bridge import reimport single Undo/Redo")
	host.workspace.run("pick")
	host.choose()
	host.dialog.hide()
	host.dialog.file_selected.emit("res://tests/animate/neutral_fixture.svg")
	await tree.process_frame
	var raw_unit=host.chosen
	assert(raw_unit and raw_unit.svg_source.items.size()==5)
	for k in raw_unit.svg_source.items:assert(raw_unit.svg_source.items[k].auto)
	host.focus(raw_unit)
	host.workspace.run("import")
	r.refresh()
	r.dialog.file_selected.emit("res://tests/animate/neutral_fixture_revised_raw.svg")
	assert(r.accept.disabled,r.report.text)
	print("PASS generated raw Adobe ordinal IDs cannot silently accept even changed color on reimport")
	tree.quit(0)
