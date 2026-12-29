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
	art.preserve_stroke_width=false
	for zoom in [1.0,4.0]:
		for opacity in [0.1,0.5,1.0]:
			for join in ["round","miter"]:
				await coverage(a,b,art,edit,zoom,opacity,join)
	for zoom in [0.5,1.0,4.0]:
		await world_caps(a,b,art,edit,zoom)
	art.transform = Transform2D.IDENTITY
	for row in [[48, 64], [96, 64], [48, 16]]:
		# A 336 px line pulled 72 px along and 48 or 12 px across. Test a
		# near-coincident cap sample and a bend tighter than the half-width.
		var arc = path([Vector2(118, 103), Vector2(454, 103)], row[0])
		var lift = row[1]
		arc.curve.set_point_out(0, Vector2(208, lift))
		arc.curve.set_point_in(1, Vector2(-16, lift))
		arc.line_style = {"join":"round", "start":{"cap":"round"}, "end":{"cap":"round"}}
		art.document = {"shapes":[arc]}
		art.queue_redraw()
		edit.queue_redraw()
		await settle()
		image = a.get_texture().get_image()
		other = b.get_texture().get_image()
		peak = 0.0
		for y in range(45, 205):
			for x in range(60, 512): peak = maxf(peak, image.get_pixel(x, y).a)
		verify(image.get_data() == other.get_data() and absf(peak - 0.5) < 0.011,
				"Diagonal bend at width %s and control height %s blends once. Peak %s" % [row[0], lift, peak])
	quit(1 if bad else 0)

# Keep a real 24-unit pen width at every zoom. Pixel centers more than
# one AA pixel away from its analytical capsule must be fully in or out.
func world_caps(a,b,art,edit,zoom:float):
	var shapes=[]
	var start=Vector2(140,80)
	var end=Vector2(490,80)
	for points in [[start,end],[Vector2(76,218),Vector2(156,312),Vector2(236,218)],
			[Vector2(364,222),Vector2(551,246),Vector2(367,263)]]:
		var pts=PackedVector2Array()
		for p in points:pts.append(p/zoom)
		var s=path(pts,24.0)
		s.line_style={"join":"round","start":{"cap":"round"},"end":{"cap":"round"}}
		shapes.append(s)
	art.transform=Transform2D.IDENTITY.scaled(Vector2.ONE*zoom)
	art.document={"shapes":shapes}
	art.queue_redraw()
	edit.queue_redraw()
	await settle()
	var image=a.get_texture().get_image()
	var other=b.get_texture().get_image()
	var radius=12.0*zoom
	var peak:=0.0
	var inside:=1.0
	var outside:=0.0
	var diameter:=0
	var edge_samples:=0
	var edge_error:=0.0
	for y in Size.y:
		for x in Size.x:
			var alpha:float=image.get_pixel(x,y).a
			peak=maxf(peak,alpha)
			if y>=154:continue
			# The two exterior AA samples are half-coverage, quantized to
			# 64/255 for this opacity. Count the solid body independently.
			if x==310:
				if absf(alpha-0.5)<0.011:diameter+=1
				elif absf(alpha-0.25)<0.011:edge_samples+=1
			var p:=Vector2(x+0.5,y+0.5)
			var distance:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,start,end))
			var expected:=clampf(radius+1.0-distance,0.0,1.0)
			edge_error=maxf(edge_error,absf(expected-2.0*alpha))
			if distance <= radius-1.0:inside=minf(inside,alpha)
			if distance >= radius+1.0:outside=maxf(outside,alpha)
	var joint:float=image.get_pixel(156,310).a
	var turn:float=image.get_pixel(550,246).a
	verify(image.get_data()==other.get_data() and absf(peak-0.5)<0.011 and absf(inside-0.5)<0.011 and outside<0.011 and diameter==roundi(2*radius) and edge_samples==2 and edge_error<0.26 and absf(joint-0.5)<0.011 and absf(turn-0.5)<0.011,
		"world cap x%s diameter=%d fringe=%d error=%s min=%s max=%s outside=%s V=%s turn=%s"%[zoom,diameter,edge_samples,edge_error,inside,peak,outside,joint,turn])
	if zoom==4.0:
		var file="user://stroke-24px-400.png"
		assert(image.save_png(file)==OK)
		print("SHOT ",ProjectSettings.globalize_path(file))


# Transparent render targets expose double coverage even when the same
# RGB would mask it on a white background. Keep two independent strokes
# on the right as a positive control for real source-over compositing.
func coverage(a,b,art,edit,zoom:float,opacity:float,join:String):
	var shapes=[]
	for points in [
		[Vector2(35,40),Vector2(100,320),Vector2(165,40)],
		[Vector2(220,105),Vector2(420,105)],
		[Vector2(230,224),Vector2(405,224),Vector2(315,340)],
		[Vector2(465,176),Vector2(611,176)],
		[Vector2(538,80),Vector2(538,290)]
	]:
		var pts=PackedVector2Array()
		for p in points:pts.append(p/zoom)
		var s=path(pts,26.0/zoom,shapes.size()==2)
		s.stroke.a=opacity
		s.line_style={"join":join}
		if not s.closed:
			s.line_style.start={"cap":"round"}
			s.line_style.end={"cap":"round"}
		shapes.append(s)
	var arc=shapes[1]
	arc.curve.set_point_out(0,Vector2(70,-96)/zoom)
	arc.curve.set_point_in(1,Vector2(-70,96)/zoom)
	arc.line_style.profile=[P.new_pin(arc,0.5,Vector3(1.3,0.8,1.0))]
	art.transform=Transform2D.IDENTITY.scaled(Vector2.ONE*zoom)
	art.document={"shapes":shapes}
	art.queue_redraw()
	edit.queue_redraw()
	await settle()
	var image=a.get_texture().get_image()
	var other=b.get_texture().get_image()
	var peak:=0.0
	var low:=1.0
	var fringe:=0
	for y in Size.y:
		for x in 448:
			var alpha:float=image.get_pixel(x,y).a
			peak=maxf(peak,alpha)
			if alpha>0.005 and alpha<opacity-0.01:fringe+=1
	for i in 3:
		var c=shapes[i].curve
		for j in c.point_count-1:
			for k in range(2,99):
				var pos:Vector2=c.sample(j,k*0.01)*zoom
				for delta in [Vector2.ZERO,Vector2.LEFT*3,Vector2.DOWN*3]:
					var p:=Vector2i(pos+delta)
					low=minf(low,image.get_pixelv(p).a)
	var overlap:float=image.get_pixel(538,176).a
	var cap:float=image.get_pixel(35,32).a
	var label="coverage %s x%s a=%s min=%s peak=%s overlap=%s fringe=%s cap=%s"%[join,zoom,opacity,low,peak,overlap,fringe,cap]
	verify(image.get_data()==other.get_data() and absf(peak-opacity)<0.011 and absf(low-opacity)<0.011 and absf(cap-opacity)<0.011 and absf(overlap-(1.0-pow(1.0-opacity,2)))<0.012 and fringe>0,label)
	if opacity==0.5 and zoom==1.0:
		var file="user://stroke-coverage-"+join+".png"
		assert(image.save_png(file)==OK)
		print("SHOT ",ProjectSettings.globalize_path(file))
