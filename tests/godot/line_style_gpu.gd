extends SceneTree

const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const P=preload("res://addons/atelier/runtime/ink_profile.gd")
const Size=Vector2i(640,384)
var bad=0

class Edit extends Node2D:
	const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
	var art
	func _draw():
		if art:art.render_to(Sink.new(self,art.global_transform,Color.WHITE,art.smoothing_enabled()),true)

func _initialize():
	run.call_deferred()

func viewport():
	var result=SubViewport.new()
	result.size=Size
	result.transparent_bg=true
	result.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(result)
	return result

func path(points,width,closed=false):
	var s=Shape.new()
	s.svg_id=Resource.generate_scene_unique_id()
	s.closed=closed
	s.width=width
	s.fill=Color.TRANSPARENT
	s.stroke=Color(0.3,0.65,0.92,0.5)
	s.curve=Curve2D.new()
	for p in points:s.curve.add_point(p)
	s.ensure_ids()
	return s

func verify(ok,label):
	if not ok:
		bad+=1
		print("FAIL ",label)
	else:print("PASS ",label)

func settle():
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw

func run():
	if DisplayServer.get_name()=="headless":
		print("SKIP C02 GPU needs graphical rendering")
		quit(2)
		return
	var a=viewport()
	var b=viewport()
	var art=Art.new()
	a.add_child(art)
	var edit=Edit.new()
	edit.art=art
	b.add_child(edit)
	var gradient=Shape.SvgPaint.new()
	gradient.stops=Gradient.new()
	gradient.stops.colors=PackedColorArray([Color("1465d3"),Color("13d4a0")])
	gradient.object_bounds=false
	gradient.start=Vector2(45,50)
	gradient.end=Vector2(595,50)
	var stroke=path([Vector2(45,50),Vector2(595,50)],24)
	stroke.stroke=Color(1,1,1,0.8)
	stroke.stroke_gradient=gradient
	stroke.line_style={"profile":[P.new_pin(stroke,0.5,Vector3(2.0,0.5,0.25))],"start":{"cap":"round"},"end":{"cap":"taper","length":80.0,"alpha":true}}
	var ring=path([Vector2(65,132),Vector2(278,132),Vector2(278,308),Vector2(65,308)],20,true)
	ring.line_style={"profile":[P.new_pin(ring,1.3,Vector3(1.5,0.65,1.0)),P.new_pin(ring,2.7,Vector3(0.8,1.45,0.6))],"join":"round","corners":{ring.point_ids[0]:{"radius":24.0}}}
	var sharp=path([Vector2(350,160),Vector2(575,160),Vector2(355,167)],20)
	sharp.line_style={"join":"bevel"}
	var dashes=path([Vector2(350,240),Vector2(575,280)],20)
	dashes.line_style={"dash":30.0,"gap":10.0,"phase":3.0,"start":{"cap":"round"},"end":{"cap":"square"}}
	art.document={"shapes":[stroke,ring,sharp,dashes]}
	await settle()
	var image=a.get_texture().get_image()
	var other=b.get_texture().get_image()
	verify(image.get_data()==other.get_data(),"C02 runtime and Edit pixel identity on gradient, fillet, joins and dashes")
	verify(absf(image.get_pixel(320,48).a-0.2)<0.02 and absf(image.get_pixel(320,26).a-0.2)<0.04 and image.get_pixel(320,57).a<0.02,"C02 half widths, sampled alpha and AA on gradient")
	verify(image.get_pixel(40,50).a>0.74 and image.get_pixel(593,50).a<0.04,"C02 round cap and faded taper")
	verify(image.get_pixel(170,220).a==0.0 and image.get_pixel(170,132).a>0.4,"C02 closed stroke keeps the hole clear")
	var ring_peak=0.0
	for x in range(25,304):
		for y in range(92,346):ring_peak=maxf(ring_peak,image.get_pixel(x,y).a)
	verify(ring_peak<=0.515,"C02 no extra opacity across closed joins. Peak "+str(ring_peak))
	var peak=0.0
	for x in range(310,630):
		for y in range(110,220):peak=maxf(peak,image.get_pixel(x,y).a)
	verify(peak>0.47 and peak<0.53,"C02 tight reversal single blend, alpha peak "+str(peak))
	var file="user://C02-runtime.png"
	image.save_png(file)
	print("SHOT ",ProjectSettings.globalize_path(file))
	var different=0
	var empty=0
	var cases=0
	for width in [1.0,5.0,20.0]:
		ring.width=width
		sharp.width=width
		for preserve in [false,true]:
			art.preserve_stroke_width=preserve
			for scale in [0.5,1.0,3.0,8.0]:
				for sign_x in [-1,1]:
					var xf=Transform2D(0.15,Vector2(scale*sign_x,scale*0.9),0.0,Vector2.ZERO)
					xf.origin=Vector2(320,192)-xf*Vector2(260,132)
					art.transform=xf
					art.queue_redraw()
					edit.queue_redraw()
					await settle()
					image=a.get_texture().get_image()
					other=b.get_texture().get_image()
					if image.get_data()!=other.get_data():different+=1
					if not image.get_used_rect().has_area():empty+=1
					cases+=1
	verify(different==0 and empty==0,"C02 "+str(cases)+" render comparisons, 50/100/300/800%, both signs and width policies. Differences "+str(different)+", blank "+str(empty))
	quit(1 if bad else 0)
