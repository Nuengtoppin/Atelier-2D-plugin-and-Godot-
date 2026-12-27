extends SceneTree
const Sink=preload("res://addons/atelier/runtime/screen_renderer.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Shape=preload("res://addons/atelier/runtime/shape.gd")
const W=600
const H=600
const WIDTH=2.8
const BG=Color(0.9,0.87,0.8)
const INK=Color(0.13,0.12,0.2)
const SOFT=Color(0.15,0.46,0.58,0.6)
var failures:=0
var checks:=0
var panels=[]
var draws=[]
var paths:Array[PackedVector2Array]=[]
class ProbePanel extends Node2D:
	var mode:int
	var art:Node2D
	var xf:=Transform2D.IDENTITY
	var paths:Array[PackedVector2Array]=[]
	func _draw():
		if mode==0:
			draw_set_transform_matrix(xf)
			draw_polyline(paths[0],INK,WIDTH,true)
			draw_polyline(paths[1],INK,WIDTH,true)
			draw_polyline(paths[2],SOFT,WIDTH,true)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		elif mode==1:
			var sink=Sink.new(self,xf,Color.WHITE,true)
			sink.draw_set_transform_matrix(Transform2D.IDENTITY)
			sink.draw_polyline(paths[0],INK,WIDTH,true)
			sink.draw_polyline(paths[1],INK,WIDTH,true)
			sink.draw_polyline(paths[2],SOFT,WIDTH,true)
		elif mode==2:
			draw_set_transform_matrix(xf)
			draw_polyline(paths[0],INK,WIDTH,false)
			draw_polyline(paths[1],INK,WIDTH,false)
			draw_polyline(paths[2],SOFT,WIDTH,false)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			if art:art.render_to(Sink.new(self,xf,Color.WHITE,art.smoothing_enabled()))
	func _ready():
		var bg:=ColorRect.new()
		bg.color=BG
		bg.size=Vector2(W,H)
		bg.z_index=-10
		add_child(bg)
func check(ok:bool,msg:String):
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+msg)
func _initialize():
	run.call_deferred()
func settle():
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
func make_view()->SubViewport:
	var v:=SubViewport.new()
	v.size=Vector2i(W,H)
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	return v
func make_art()->Node2D:
	var group:=Node2D.new()
	group.set_meta("atelier_group",true)
	var node:=Art.new()
	node.name="Ink"
	group.add_child(node)
	var shapes=[]
	for i in paths.size():
		var s:=Shape.new()
		s.curve=Curve2D.new()
		for q in paths[i]:s.curve.add_point(q)
		s.ensure_ids();s.svg_id=str(i)
		s.closed=(i==2)
		s.stroke=SOFT if i==2 else INK
		s.fill=Color(0,0,0,0);s.width=WIDTH
		shapes.append(s)
	node.document={"shapes":shapes}
	return group
func partial(img:Image,center:Vector2,normal:Vector2,radius:int)->Dictionary:
	# Count fractional/solid pixels across an axis-aligned ordinary gauge.
	var bg:=img.get_pixel(0,0)
	var count:=0
	var opaque:=0
	for k in range(-radius,radius+1):
		var p:Vector2i=Vector2i((center+normal*k).floor())
		if p.x<0 or p.x>=W or p.y<0 or p.y>=H:continue
		var c:=img.get_pixelv(p)
		if absf(c.r-INK.r)<0.008:opaque+=1
		elif absf(c.r-bg.r)>0.008:count+=1
	return {"partial":count,"opaque":opaque}
func compare_images(a:Image,b:Image)->Dictionary:
	var count:=0
	var max_err:=0.0
	for y in H:
		for x in W:
			var c:=a.get_pixel(x,y)
			var d:=b.get_pixel(x,y)
			if c!=d:
				count+=1
				max_err=maxf(max_err,maxf(absf(c.r-d.r),maxf(absf(c.g-d.g),maxf(absf(c.b-d.b),absf(c.a-d.a)))))
	return {"count":count,"lsb":roundi(max_err*255)}
func run():
	root.title="Atelier affine stroke comparison"
	# Separate horizontal and vertical gauges, plus a semi-transparent closed path
	# with a sharp corner and a hole. All documents and widths are identical.
	paths=[PackedVector2Array([Vector2(-12,-14),Vector2(12,-14)]),PackedVector2Array([Vector2(-12,-7),Vector2(-12,10)]),PackedVector2Array([Vector2(-2,-5),Vector2(15,-3),Vector2(9,12),Vector2(2,7),Vector2(-2,-5)])]
	for i in 3:
		var v:=make_view()
		panels.append(v)
		var painter:=ProbePanel.new()
		painter.mode=i;painter.paths=paths
		v.add_child(painter)
		draws.append(painter)
		var sp:=Sprite2D.new()
		sp.texture=v.get_texture();sp.centered=false
		sp.position=Vector2(i*W,0)
		root.add_child(sp)
	var live:=make_view()
	var bg:=ColorRect.new();bg.color=BG;bg.size=Vector2(W,H);bg.z_index=-10
	live.add_child(bg)
	var fixture:=make_art()
	live.add_child(fixture)
	var art=fixture.get_node("Ink")
	var preview:=make_view()
	var ed:=ProbePanel.new();ed.mode=3;ed.art=art
	preview.add_child(ed)
	var cases:=[["stretch_x",Vector2(2,0),Vector2(0,1)],["stretch_y",Vector2(1,0),Vector2(0,2)],["shear",Vector2(1.45,0.3),Vector2(0.75,1.2)],["mirror",Vector2(-2,0),Vector2(0,1)],["compress_x",Vector2(0.55,0),Vector2(0,1.0)],["compress_y",Vector2(1.0,0),Vector2(0,0.55)]]
	for z in [1.0,3.0,8.0]:
		for spec in cases:
			var xf:=Transform2D(spec[1]*z,spec[2]*z,Vector2(300.25,300.25))
			for p in draws:p.xf=xf;p.queue_redraw()
			art.transform=xf
			ed.xf=xf;ed.queue_redraw()
			await settle()
			var imgs=[]
			for v in panels:imgs.append(v.get_texture().get_image())
			var native:Image=live.get_texture().get_image()
			var edit:Image=preview.get_texture().get_image()
			var diff:=compare_images(native,edit)
			check(diff.lsb<=1 and diff.count<=30,"%s %d%% actual Art vs Edit: %d / %d LSB" % [spec[0],int(z*100),diff.count,diff.lsb])
			if spec[0]!="shear":
				for gauge in [0,1]:
					var center:=xf*((paths[gauge][0]+paths[gauge][1])*0.5)
					var axis:=Vector2(0,1) if gauge==0 else Vector2(1,0)
					var scale:float=(absf(spec[2].y) if gauge==0 else absf(spec[1].x))*z
					var radius:=ceili(WIDTH*0.5*scale+maxf(1.5,1.4*scale)+0.5)
					var off:Dictionary=partial(imgs[2],center,axis,radius)
					var old:Dictionary=partial(imgs[0],center,axis,radius)
					var crisp:Dictionary=partial(imgs[1],center,axis,radius)
					# At high zoom the long line itself may cross the other
					# gauge if the scan extends too far. Sample within local
					# expected half width plus margin below.
					check(off.opaque>0 and crisp.opaque==off.opaque and crisp.partial<=4,"%s %d%% gauge %d old AA %d new AA %d opaque %d/%d" % [spec[0],int(z*100),gauge,old.partial,crisp.partial,crisp.opaque,off.opaque])
			# The hole of the closed ring remains clear. Alpha at the
			# midpoint of a solid stroke must be untouched by the fringe.
			var hole:=Vector2i((xf*Vector2(5,1)).floor())
			var body:=Vector2i((xf*Vector2(5,-4.1764706)).floor())
			if z>=3.0:
				check(imgs[1].get_pixelv(hole).is_equal_approx(imgs[2].get_pixelv(hole)),"%s %d%% closed-ring hole unchanged" % [spec[0],int(z*100)])
				check(imgs[1].get_pixelv(body).is_equal_approx(imgs[2].get_pixelv(body)),"%s %d%% semi-transparent stroke interior unchanged" % [spec[0],int(z*100)])
			if z==8.0:
				var proof:=Image.create(W*3,H,false,Image.FORMAT_RGBA8)
				for i in 3:
					imgs[i].convert(Image.FORMAT_RGBA8)
					proof.blit_rect(imgs[i],Rect2i(0,0,W,H),Vector2i(i*W,0))
				proof.save_png("user://atelier_qa_affine_%s.png"%spec[0])
	# Independent scene units and viewport zoom, including a reflected parent.
	bg.position=Vector2(-2000,-2000)
	bg.size=Vector2(4000,4000)
	art.preserve_stroke_width=true
	for z in [0.5,1.0,3.0,8.0]:
		live.canvas_transform=Transform2D(Vector2.RIGHT*z,Vector2.DOWN*z,Vector2(300,300))
		for flip in [1,-1]:
			fixture.transform=Transform2D(PI/4,Vector2(2*flip,0.5),0.0,Vector2.ZERO)
			art.transform=Transform2D.IDENTITY
			ed.xf=live.canvas_transform*art.global_transform
			ed.queue_redraw()
			await settle()
			var native=live.get_texture().get_image()
			var edit=preview.get_texture().get_image()
			var diff=compare_images(native,edit)
			check(diff.lsb<=1 and diff.count<=30,"Preserve native/Edit z=%s flip=%s diff=%s"%[z,flip,diff])
			for j in 3:
				var s=art.document.shapes[j]
				var r=art.stroke_representation(s,paths[j],null)
				var pts=ed.xf*r.ink.points
				# At a bevel the first cross-section belongs to the incoming
				# segment, the second to the outgoing one (shared inner point).
				var k=0
				for edge in paths[j].size()-1:
					var center=ed.xf*paths[j][edge]
					var axis=ed.xf.basis_xform(paths[j][edge+1]-paths[j][edge]).normalized()
					if k+3<pts.size() and (pts[k]==pts[k+2] or pts[k+1]==pts[k+3]):k+=2
					var next=(k+2)%pts.size()
					var error=0.0
					for pair in [k,next]:
						error=maxf(error,absf(absf((pts[pair+1]-pts[pair]).cross(axis))-WIDTH*z))
						for side in 2:
							error=maxf(error,absf(absf((pts[pair+side]-center).cross(axis))-WIDTH*z*0.5))
					check(error<0.001,"Preserve gauge %d edge %d z=%s flip=%s error=%s"%[j,edge,z,flip,error])
					k=next
			if flip==1:native.save_png("user://preserve_%s.png"%z)
	print("RESULT %d checks, %d failed" % [checks,failures])
	quit(1 if failures>0 else 0)
