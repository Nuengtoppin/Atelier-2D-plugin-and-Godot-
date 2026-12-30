@tool
extends RefCounted

const I=preload("edit09_check.gd")
const UI=preload("xy_pin_check.gd")
const T=preload("res://addons/atelier/editor/topology.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")
const C=preload("res://addons/atelier/editor/contour.gd")
const Writer=preload("res://addons/atelier/editor/svg_writer.gd")
const Adapter=preload("res://addons/atelier/editor/file_adapter.gd")
const Paint=preload("res://addons/atelier/runtime/svg_paint.gd")

static func grad(radial):
	var g=Paint.new()
	g.stops=Gradient.new()
	g.stops.colors=PackedColorArray([Color("fe8638"),Color("30bbd2")])
	g.stops.add_point(0.45,Color(0.4,0.8,0.3,0.5))
	g.falloff=Paint.Falloff.Mode.GAUSSIAN if radial else Paint.Falloff.Mode.SMOOTH
	if radial:
		g.sigma=0.27
		g.stops.interpolation_color_space=Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB
		g.start=Vector2(0.5,0.5)
		g.end=Vector2(0.6,0.5)
		g.kind=Paint.Kind.RADIAL
	return g

static func check(h):
	var tree=h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root():break
	tree.root.size=Vector2i(1920,1080)
	await UI.frames(tree,50)
	EditorInterface.set_main_screen_editor("Edit")
	await UI.frames(tree,18)
	var root=EditorInterface.get_edited_scene_root()
	var w=h.edit_screen
	var canvas=w.canvas
	w.create_figure.pressed.emit()
	w.modes.pen.pressed.emit()
	await UI.frames(tree,5)
	var art=h.chosen
	assert(w.active and art and art==h.pen.target)
	canvas.zoom=1.0
	canvas.offset=Vector2(60,40)
	var a=Vector2(160,150)
	var b=a+Vector2(120,-30)
	var c=b+Vector2(120,60)
	I.click(canvas,a)
	I.mouse(canvas,b,1,true)
	I.motion(canvas,b+Vector2(30,0),1)
	I.mouse(canvas,b+Vector2(30,0),1,false)
	I.click(canvas,c)
	w.pen_finish.pressed.emit()
	w.pen_new.pressed.emit() # Explicitly start the separate fill on this layer.
	for q in [a+Vector2(0,100),b+Vector2(0,100),c+Vector2(0,100),a+Vector2(0,100)]:I.click(canvas,q)
	w.modes.pick.pressed.emit()
	var styled=C.copy_shape(art.document.shapes[0])
	styled.contour_name='Ink & "twig"'
	styled.curve.set_point_in(0,Vector2(-20,10))
	styled.curve.set_point_out(2,Vector2(12,-5))
	styled.stroke=Color(1.0,0.91,0.73,0.8)
	styled.width=7.25
	styled.stroke_gradient=grad(false)
	styled.line_style={"start":{"cap":"round"},"end":{"cap":"round"},"join":"bevel","limit":4}
	assert(T.new().commit(h,art,styled,"Stroke style")=="")
	var filled=C.copy_shape(art.document.shapes[1])
	filled.fill=Color.WHITE
	filled.fill_gradient=grad(true)
	filled.even_odd=true
	filled.matrix=Transform2D(0.11,Vector2(-1,1.3),0.0,Vector2(280,-70))
	assert(T.new().commit(h,art,filled,"Fill style")=="")
	canvas.fit()
	await UI.frames(tree,5)
	var files=w.add_file
	var output=files.svg_output
	var history=h.get_undo_redo().get_history_undo_redo(h.get_undo_redo().get_object_history_id(root))
	var version=history.get_version()
	files.file_menu.id_pressed.emit(9)
	assert(output.confirm.visible and not output.confirm.get_ok_button().disabled,output.summary.text)
	if DisplayServer.get_name()!="headless" and "--atelier-evidence" in OS.get_cmdline_user_args():
		await UI.frames(tree,5)
		var screenshot=tree.root.get_texture().get_image()
		assert(screenshot.save_png("res://tests/proof/C06-SVG.png")==OK)
		var dialog=output.confirm.get_texture().get_image()
		assert(dialog and dialog.save_png("res://tests/proof/C06-SVG-dialog.png")==OK)
	output.confirm.hide()
	output.confirm.confirmed.emit()
	assert(output.picker.visible)
	var path="user://C06-"+str(Time.get_ticks_usec())+".svg"
	output.picker.hide()
	output.picker.file_selected.emit(path)
	assert(FileAccess.file_exists(path),files.last_report)
	assert(history.get_version()==version and art.document.shapes[0]==styled)
	var text=FileAccess.get_file_as_string(path)
	assert("<svg" in text and "data-atelier-points" in text and "<image" not in text)
	var writer=Writer.new()
	var plan=writer.compose(canvas)
	assert(writer.write(plan,path)!="" and FileAccess.get_file_as_string(path)==text)
	# Valid XML with unexpected style must not escape the temporary file.
	var changed=plan.duplicate()
	changed.xml=plan.xml.replace('stroke-linecap="round"','stroke-linecap="square"')
	var bad=path.get_basename()+"-changed.svg"
	assert(changed.xml!=plan.xml and writer.write(changed,bad)!="" and not FileAccess.file_exists(bad))
	print("PASS C06 File menu exports a new SVG, rejects overwrite and preserves document history")
	var imported=Adapter.prepare(path,"auto")
	assert(imported.mode=="vector" and not imported.choice and imported.doc.shapes.size()==2)
	var group=Adapter.svg_tree(path,imported.doc)
	var shapes=imported.doc.shapes
	assert(shapes[0].point_ids==styled.point_ids and shapes[0].contour_name==styled.contour_name)
	assert(Writer.equal_curve(shapes[0].curve,styled.curve) and shapes[0].line_style.start.cap=="round" and shapes[0].line_style.join=="bevel")
	assert(shapes[0].curve.get_point_in(0)==Vector2(-20,10) and shapes[0].curve.get_point_out(2)==Vector2(12,-5))
	assert(is_equal_approx(shapes[0].stroke.a,0.8) and is_equal_approx(shapes[0].width,7.25))
	assert(shapes[0].stroke_gradient.stops.get_point_count()==3 and shapes[1].fill_gradient.kind==Paint.Kind.RADIAL)
	assert(shapes[0].stroke_gradient.falloff==Paint.Falloff.Mode.SMOOTH and text.count("<stop ")>6)
	var radial=shapes[1].fill_gradient
	assert(radial.falloff==Paint.Falloff.Mode.GAUSSIAN and is_equal_approx(radial.sigma,0.27))
	assert(radial.stops.get_point_count()==3 and radial.stops.get_color(1).a==0.5 and radial.stops.interpolation_color_space==Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB)
	print("PASS C06 standard SVG samples and editable Smooth / Gaussian anchor metadata")
	assert(shapes[1].closed and shapes[1].even_odd and shapes[1].matrix.determinant()<0)
	group.free()
	print("PASS C06 strict import restores editable IDs, labels, curves, gradient stops, caps, joins, opacity and reflected transform")
	var stroke=C.copy_shape(styled)
	stroke.stroke_gradient=null
	stroke.line_style={"profile":[P.new_pin(stroke,1.3,Vector3(1.2,0.9,1.0))],"end":{"cap":"taper","length":20.0,"tip":0.0}}
	assert(T.new().commit(h,art,stroke,"Width profile")=="")
	assert(Writer.new().compose(canvas,art).has("error"))
	var bake=Writer.new()
	var baked=bake.compose(canvas,art,true)
	assert(not baked.has("error"),baked.get("error",""))
	assert(bake.outline_count==1 and art.document.shapes[0]==stroke and stroke.curve.point_count==3)
	var target=path.get_basename()+"-outlined.svg"
	var status=bake.write(baked,target)
	assert(status=="",str(status))
	var report=Adapter.prepare(target,"auto")
	assert(report.mode=="vector" and report.doc.shapes[0].closed and report.doc.shapes[0].curve.point_count>3)
	var fading=C.copy_shape(stroke)
	fading.line_style=stroke.line_style.duplicate(true)
	fading.line_style.profile[0].alpha=0.1
	assert(T.new().commit(h,art,fading,"Local alpha")=="")
	assert(Writer.new().compose(canvas,art,true).has("error"))
	print("PASS C06 explicit stroke outline copy reimports, local alpha refused with no raster fallback")
	if "--atelier-evidence" in OS.get_cmdline_user_args():
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path("res://tests/proof/C06-original.svg"))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(target),ProjectSettings.globalize_path("res://tests/proof/C06-outlines.svg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	tree.quit()
