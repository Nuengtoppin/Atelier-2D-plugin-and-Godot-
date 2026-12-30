extends SceneTree
## Run with a graphics driver. Compare actual Art.draw() against the Edit
## renderer using the same imported figure, including subpath transparency.
const Reader=preload("res://addons/atelier/editor/importer.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
const Manifest=preload("res://addons/atelier/editor/svg_manifest.gd")
const Falloff=preload("res://addons/atelier/runtime/paint_falloff.gd")
const SOURCE='''<svg width="240" height="100" viewBox="0 0 240 100">
<defs>
<linearGradient id="warm"><stop offset="0" stop-color="#f00"/><stop offset="1" stop-color="#00f"/></linearGradient>
<radialGradient id="spot" cx="50%" cy="50%" fx="25%" r="50%" href="#warm"/>
<linearGradient id="repeat" href="#warm" x2="25%" spreadMethod="repeat"/>
<radialGradient id="centered" href="#warm"/>
<linearGradient id="green"><stop offset="0" stop-color="#0f0"/><stop offset="1" stop-color="#ff0"/></linearGradient>
</defs>
<g id="tiles">
<rect id="fade" x="5" y="5" width="70" height="85" fill-opacity="0.5" fill="url(#warm)"/>
<rect id="glow" x="85" y="5" width="70" height="85" fill="url(#spot)"/>
<path id="ring" d="M165 5H235V90H165Z M180 25H220V70H180Z" fill-rule="evenodd" fill="url(#warm)" stroke-width="4" stroke="url(#green)"/>
<rect id="echo" x="5" y="92" width="72" height="8" fill="url(#repeat)"/>
<rect id="center" x="85" y="92" width="70" height="8" fill="url(#centered)"/>
</g></svg>'''

class Preview:
	extends Node2D
	var objects=[]
	func _draw():
		for art in objects:art.render_to(Sink.new(self,art.transform,art.modulate),true)

var failures=0
func check(ok:bool,message:String):
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+message)

func canvas()->SubViewport:
	var target=SubViewport.new()
	target.transparent_bg=true
	target.size=Vector2i(240,100)
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	return target

func _initialize():run.call_deferred()

func run():
	if DisplayServer.get_name()=="headless":
		print("FAIL Requires a GPU display driver")
		quit(1)
		return
	var file="user://atelier_gradient_fixture.svg"
	var out=FileAccess.open(file,FileAccess.WRITE)
	out.store_string(SOURCE)
	out.close()
	var reader=Reader.new()
	var doc=reader.read(file)
	if doc.is_empty():
		print("FAIL ",reader.error)
		quit(1)
		return
	var meta=Manifest.create(file,doc)
	var runtime=canvas()
	var edit=canvas()
	var preview=Preview.new()
	for s in doc.shapes:
		var art=Art.new()
		Manifest.register_shape(meta,art,s)
		runtime.add_child(art)
		preview.objects.append(art)
	edit.add_child(preview)
	for i in 6:await process_frame
	var frame=runtime.get_texture().get_image()
	var mirror=edit.get_texture().get_image()
	check(frame.get_data()==mirror.get_data(),"Edit and runtime pixels agree")
	var left=frame.get_pixel(10,48)
	var right=frame.get_pixel(70,48)
	check(left.r>0.4 and left.b<0.1 and right.r<0.1 and right.b>0.4 and absf(left.a-0.5)<0.02,"Linear gradient direction and fill opacity")
	check(frame.get_pixel(102,47).r>0.95 and frame.get_pixel(152,47).b>0.90,"Off-center radial focus and last-stop pad")
	check(frame.get_pixel(200,40).a<0.01 and frame.get_pixel(173,40).r>0.75,"Even-odd ring exposes background in the hole")
	check(frame.get_pixel(165,50).g>0.95 and frame.get_pixel(235,50).r>0.90,"Independent stroke gradient")
	check(frame.get_pixel(7,96).r>0.75 and frame.get_pixel(25,96).r>0.75 and frame.get_pixel(20,96).b>0.75,"Repeating gradient restarts at each quarter")
	check(frame.get_pixel(119,96).r>0.8 and frame.get_pixel(86,96).b>0.85,"Centered radial paint across unequal dimensions")
	var gradient=preview.objects[0].fill_gradient
	gradient.stops.set_color(0,Color.GREEN)
	preview.queue_redraw()
	for i in 4:await process_frame
	frame=runtime.get_texture().get_image()
	mirror=edit.get_texture().get_image()
	check(frame.get_pixel(10,48).g>0.40 and frame.get_data()==mirror.get_data(),"Stop edits redraw in both renderers")
	for art in preview.objects:
		art.preserve_stroke_width=true
		art.scale=Vector2(0.5,0.8)
	preview.queue_redraw()
	for i in 5:await process_frame
	frame=runtime.get_texture().get_image()
	mirror=edit.get_texture().get_image()
	check(frame.get_data()==mirror.get_data(),"Preserved stroke gradient agrees through Edit and runtime")
	check(frame.get_pixel(81,40).g>0.95 and frame.get_pixel(118,40).r>0.9,"Preserved compound stroke extends two world units each side")
	check(frame.get_pixel(100,40).a<0.01 and frame.get_pixel(89,40).g>0.95,"Preserved inner contour and clear compound hole")
	for art in preview.objects:art.scale=Vector2.ONE
	gradient.stops.colors=PackedColorArray([Color.RED,Color(Color.BLUE,0.35)])
	gradient.falloff=Falloff.Mode.GAUSSIAN
	gradient.sigma=0.25
	for i in [1,4]:
		preview.objects[i].fill_gradient.falloff=Falloff.Mode.GAUSSIAN
		preview.objects[i].fill_gradient.sigma=0.2
	preview.objects[2].stroke_gradient.falloff=Falloff.Mode.GAUSSIAN
	preview.objects[2].stroke_gradient.sigma=0.25
	preview.objects[3].fill_gradient.falloff=Falloff.Mode.SMOOTH
	preview.queue_redraw()
	for i in 5:await process_frame
	frame=runtime.get_texture().get_image()
	mirror=edit.get_texture().get_image()
	check(frame.get_data()==mirror.get_data(),"Nonlinear fill and stroke match in Edit and runtime")
	var pixel=frame.get_pixel(22,48)
	var expected=gradient.sample(0.25)
	var alpha=expected.a*0.5
	check(absf(pixel.a-alpha)<0.02 and absf(pixel.r-expected.r*alpha)<0.02 and absf(pixel.b-expected.b*alpha)<0.02,"Gaussian RGB and stop alpha multiplied by channel opacity once")
	check(absf(frame.get_pixel(116,47).b-0.59)<0.04 and frame.get_pixel(136,96).b>0.9,"Gaussian focus and centered radial falloff")
	check(absf(frame.get_pixel(182,5).r-0.394)<0.04,"Gaussian stroke gradient")
	check(absf(frame.get_pixel(9,96).b-0.156)<0.025 and absf(frame.get_pixel(27,96).b-0.156)<0.025,"Smooth ramp restarts on each repeat")
	quit(1 if failures>0 else 0)
