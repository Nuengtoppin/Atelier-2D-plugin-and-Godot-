extends SceneTree
const Reader=preload("res://addons/atelier/editor/importer.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+msg)
func _initialize():
	run.call_deferred()
func write_svg(name:String,body:String)->String:
	var path="user://atelier_svg_"+name+".svg"
	var f=FileAccess.open(path,FileAccess.WRITE)
	f.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">'+body+'</svg>')
	f.close()
	return path
func run():
	var reader=Reader.new()
	var path=write_svg("independent",'<path id="parts" fill="#3499aa" d="M 5 5 L 20 5 L 20 20 L 5 20 Z M 50 50 L 65 50 L 65 65 L 50 65 Z"/>')
	var doc=reader.read(path)
	check(not doc.is_empty(),"Independent filled compound path accepted: "+reader.error)
	if not doc.is_empty():
		check(doc.shapes.size()==2 and doc.shapes[0].svg_id=="parts__1" and doc.shapes[1].svg_id=="parts__2","Deterministic derived IDs and independent fills")
		var warnings=reader.warnings.duplicate()
		var second=reader.read(path,doc)
		check(not second.is_empty() and reader.same_relink_warnings(warnings),"Identical source warnings permit relink")
		if not second.is_empty():check(doc.shapes[0].point_ids==second.shapes[0].point_ids,"Re-read preserves point IDs")
	var overlap=write_svg("overlap",'<path id="overlap" fill="#3499aa" d="M 5 5 L 30 5 L 30 30 L 5 30 Z M 15 15 L 45 15 L 45 45 L 15 45 Z"/>')
	check(reader.read(overlap).is_empty() and reader.error.contains("overlap"),"Overlap rejected with actionable ID")
	var hole=write_svg("hole",'<path id="hole" fill-rule="evenodd" d="M 5 5 L 90 5 L 90 90 L 5 90 Z M 30 30 L 50 30 L 50 50 L 30 50 Z"/>')
	check(reader.read(hole).is_empty() and reader.error.contains("hole"),"Hole is not silently filled")
	var relative=write_svg("relative",'<path id="relative" fill="none" stroke="#111" d="M 2 2 L 10 10 m 15 0 l 5 5"/>')
	check(reader.read(relative).is_empty() and reader.error.contains("relative"),"Relative compound move rejected with ID")
	var gradient=write_svg("gradient",'<defs><linearGradient id="g"><stop offset="0" stop-color="#f00"/><stop offset="1" stop-color="#00f"/></linearGradient></defs><rect id="grad" x="5" y="5" width="70" height="70" fill="url(#g)"/>')
	check(reader.read(gradient).is_empty() and not reader.error.is_empty(),"Gradient is not silently flattened into editable solid geometry")
	var caps=write_svg("caps",'<path id="line" fill="none" stroke="#111" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M 2 2 L 10 10"/>')
	TranslationServer.set_locale("ru")
	var a=reader.read(caps)
	var russian=reader.warnings.duplicate()
	TranslationServer.set_locale("en")
	var b=reader.read(caps)
	check(not a.is_empty() and not b.is_empty() and reader.same_relink_warnings(russian),"RU/EN cap and join warnings preserve relink identity")
	print("RESULT %d checks, %d failed" % [checks,failures])
	quit(1 if failures>0 else 0)
