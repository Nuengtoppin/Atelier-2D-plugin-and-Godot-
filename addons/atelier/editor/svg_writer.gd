@tool
extends RefCounted

## SVG is an exchange copy. Read immutable authoring curves, never the active
## editor overlays or a rasterized screenshot. Reject a lossy operation before
## touching the requested path. Re-open the exact bytes with the normal reader.
const L=preload("localization.gd")
const Reader=preload("importer.gd")
const Stroke=preload("../runtime/variable_stroke.gd")
const Shape=preload("../runtime/shape.gd")
const Paint=preload("../runtime/svg_paint.gd")
var definitions=PackedStringArray()
var paint_ids={}
var rows=PackedStringArray()
var names={}
var expected=[]
var warnings=PackedStringArray()
var failures=PackedStringArray()
var bounds
var outline_count=0
var hidden_count=0
var allow_outlines=false
var current=""
var safe_id=RegEx.create_from_string("[^A-Za-z0-9_.-]")

static func f(x):
	return String.num(float(x),9)

static func pair(v):
	return f(v.x)+" "+f(v.y)

static func matrix(xf):
	return "matrix(%s %s %s)"%[pair(xf.x),pair(xf.y),pair(xf.origin)]

func unique(raw):
	var base=safe_id.sub(raw,"_",true)
	if base=="" or not base[0].is_valid_identifier():base="Ink_"+base
	var id=base
	var n=2
	while names.has(id):
		id=base+"_"+str(n)
		n+=1
	names[id]=true
	return id

func reject(reason):
	var line=current+" · "+reason
	if not failures.has(line):failures.append(line)

func path(c,closed,xf,margin):
	var data=PackedStringArray()
	if not c or c.point_count<2:
		reject(L.pair("Слишком мало узлов","Too few nodes"))
		return ""
	if closed and c.get_point_position(0)!=c.get_point_position(c.point_count-1) and (c.get_point_in(0)!=Vector2.ZERO or c.get_point_out(c.point_count-1)!=Vector2.ZERO):
		reject(L.pair("Замыкающий сегмент требует явного узла","Closing curve needs an explicit endpoint"))
		return ""
	var box=Rect2(xf*c.get_point_position(0),Vector2.ZERO)
	for i in c.point_count:
		var p=c.get_point_position(i)
		if not p.is_finite() or not c.get_point_in(i).is_finite() or not c.get_point_out(i).is_finite():
			reject(L.pair("Некорректная кривая","Invalid curve"))
			return ""
		box=box.expand(xf*p)
		if i==0:
			data.append("M "+pair(p))
			continue
		if c.get_point_out(i-1)==Vector2.ZERO and c.get_point_in(i)==Vector2.ZERO:
			data.append("L "+pair(p))
		else:
			var a=c.get_point_position(i-1)+c.get_point_out(i-1)
			var b=p+c.get_point_in(i)
			box=box.expand(xf*a).expand(xf*b)
			data.append("C "+pair(a)+" "+pair(b)+" "+pair(p))
	if closed:data.append("Z")
	box=box.grow(margin)
	bounds=box if bounds==null else bounds.merge(box)
	return " ".join(data)

func paint(channel,color,g,tint):
	var rgba:Color=color*tint
	var value="#"+rgba.to_html(false)
	if g:
		# One SVG server per shared resource and RGB tint. Channel opacity
		# remains on the path and independent copies must stay independent.
		var key=[g,Color(rgba,1.0)]
		if paint_ids.has(key):
			return '%s="url(#%s)" %s-opacity="%s"'%[channel,paint_ids[key],channel,f(rgba.a)]
		var id=unique("paint_"+str(definitions.size()+1))
		if not g.stops or g.stops.get_point_count()<2 or g.stops.interpolation_mode!=Gradient.GRADIENT_INTERPOLATE_LINEAR or g.stops.interpolation_color_space==Gradient.GRADIENT_COLOR_SPACE_OKLAB:
			reject(L.pair("Интерполяция градиента не поддерживается SVG","Unsupported SVG gradient interpolation"))
			return ""
		var tag="linearGradient" if g.kind==Paint.Kind.LINEAR else "radialGradient"
		var attrs='gradientUnits="%s" gradientTransform="%s" spreadMethod="%s"'%["objectBoundingBox" if g.object_bounds else "userSpaceOnUse",matrix(g.transform),["pad","reflect","repeat"][g.spread]]
		if g.stops.interpolation_color_space==Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB:attrs+=' color-interpolation="linearRGB"'
		if g.kind==Paint.Kind.LINEAR:
			attrs+=' x1="%s" y1="%s" x2="%s" y2="%s"'%[f(g.start.x),f(g.start.y),f(g.end.x),f(g.end.y)]
		else:
			attrs+=' cx="%s" cy="%s" fx="%s" fy="%s" r="%s"'%[f(g.start.x),f(g.start.y),f(g.end.x),f(g.end.y),f(g.radius)]
		var gradient=g.stops
		var nonlinear=g.falloff!=Paint.Falloff.Mode.LINEAR
		if nonlinear:
			# SVG only has linear segments. Sample the same ramp from the
			# actual 8-bit anchors, so the reader can validate the extension.
			if g.ramp_size()>1024:
				reject(L.pair("Более 1024 точек после расчёта перехода","Falloff requires more than 1024 SVG stops"))
				return ""
			var server=g.duplicate(true)
			for i in gradient.get_point_count():
				var c=gradient.get_color(i)
				server.stops.set_color(i,Color(Color((c*rgba).to_html(false)),c.a))
			gradient=server.ramp()
			attrs+=' data-atelier-falloff="%s"'%("smooth" if g.falloff==Paint.Falloff.Mode.SMOOTH else "gaussian")
			if g.falloff==Paint.Falloff.Mode.GAUSSIAN:attrs+=' data-atelier-sigma="%s"'%f(g.sigma)
		definitions.append('<%s id="%s" %s>'%[tag,id,attrs])
		var anchor=0
		for i in gradient.get_point_count():
			var stop=gradient.get_color(i)
			var mark=""
			if not nonlinear:stop*=Color(rgba,1.0)
			elif anchor<g.stops.get_point_count() and gradient.get_offset(i)==g.stops.get_offset(anchor):
				mark=' data-atelier-anchor="1"'
				anchor+=1
			definitions.append('<stop offset="%s" stop-color="#%s" stop-opacity="%s"%s/>'%[f(gradient.get_offset(i)),stop.to_html(false),f(stop.a),mark])
		definitions.append("</"+tag+">")
		paint_ids[key]=id
		value="url(#"+id+")"
	return '%s="%s" %s-opacity="%s"'%[channel,value,channel,f(rgba.a)]

static func needs_outline(s):
	var style=s.line_style
	if s.width_profile or style.get("profile",[]) or style.get("corners",{}) or style.get("preset") or style.get("dash",0.0)>0.0:return true
	var start=style.get("start",{})
	var end=style.get("end",{})
	for tip in [start,end]:
		if tip.get("cap","butt")=="taper" or tip.get("alpha",false) or not is_equal_approx(tip.get("tip",1.0),1.0):return true
	return start.get("cap","butt")!=end.get("cap","butt")

func write_path(s,xf,tint,extra,stroke_width):
	var id=unique(s.svg_id)
	if id!=s.svg_id:warnings.append(s.svg_id+" → "+id)
	var label=s.contour_name
	var attrs=PackedStringArray(['id="'+id+'"','data-atelier-ink="1"','transform="'+matrix(xf)+'"'])
	if label!="":attrs.append('inkscape:label="'+label.xml_escape(true)+'"')
	if s.point_ids.size():attrs.append('data-atelier-points="'+" ".join(s.point_ids).xml_escape(true)+'"')
	# The two dormant handles have no SVG command on an open path.
	# Preserve them for the next Pen continuation in Atelier.
	if s.curve.point_count>=2:
		var head=s.curve.get_point_in(0)
		var tail=s.curve.get_point_out(s.curve.point_count-1)
		if head!=Vector2.ZERO or tail!=Vector2.ZERO:
			attrs.append('data-atelier-tails="'+pair(head)+" "+pair(tail)+'"')
	var limit=float(s.line_style.get("limit",3.0))
	if not is_finite(limit) or limit<1 or limit>20:
		reject(L.pair("Предел острого угла должен быть от 1 до 20.","Miter limit must be between 1 and 20."))
		return
	var cap=s.line_style.get("start",{}).get("cap","butt")
	var join=s.line_style.get("join","miter")
	var width=stroke_width
	if width>0 and s.stroke.a>0:
		attrs.append('stroke-linecap="%s" stroke-linejoin="%s" stroke-miterlimit="%s"'%[str(cap).xml_escape(true),str(join).xml_escape(true),f(limit)])
	attrs.append('stroke-width="'+f(width)+'"')
	attrs.append(paint("fill",s.fill,s.fill_gradient,tint))
	attrs.append(paint("stroke",s.stroke,s.stroke_gradient,tint))
	if s.even_odd:attrs.append('fill-rule="evenodd"')
	var margin=(width*limit*maxf(xf.x.length(),xf.y.length())) if s.stroke.a>0 else 0.0
	var d=path(s.curve,s.closed,xf,margin)
	for item in extra:d+=" "+path(item[0],item[1],xf,margin)
	rows.append('<path %s d="%s"/>'%[" ".join(attrs),d])
	expected.append({"s":s,"xf":xf,"extra":extra,"width":width,"id":id,"tint":tint})

func bake(art,s,xf,tint):
	if not allow_outlines:
		reject(L.pair("Переменный штрих. Выберите «В контуры» для копии.","Variable stroke. Choose Outlines for the copy."))
		return
	if s.stroke_gradient or s.fill.a>0 and s.line_style.get("corners",{}):
		reject(L.pair("Запекание градиента штриха и скруглённой заливки не поддерживается.","Cannot outline gradient strokes or rounded fills."))
		return
	var marks=[]
	var center=art.contour(s,marks)
	center=Stroke.fillet(s,center,marks)
	var ink=Stroke.scene_width(s,center,marks,xf) if art.preserve_stroke_width else Stroke.representation(s,center,marks)
	if ink.kind!="mesh":
		reject(L.pair("Нет видимой границы штриха.","No visible stroke boundary."))
		return
	for color in ink.ink.colors:
		if not is_equal_approx(color.a,s.stroke.a):
			reject(L.pair("Локальная прозрачность потребует маски SVG.","Variable alpha would require an SVG mask."))
			return
	var outline=Stroke.editor_ink(ink.ink)
	var paths=[]
	for indices in outline.outlines:
		if indices.size()<4 or not outline.points[indices[0]].is_equal_approx(outline.points[indices[-1]]):
			reject(L.pair("Граница штриха разомкнута.","Open stroke boundary."))
			return
		var c=Curve2D.new()
		for i in indices:c.add_point(outline.points[i])
		paths.append([c,true])
	if paths.is_empty():
		reject(L.pair("Не найден силуэт штриха.","Stroke outline not found."))
		return
	if s.fill.a>0:
		var fill_only=s.duplicate()
		fill_only.line_style={}
		fill_only.stroke=Color.TRANSPARENT
		fill_only.width=0
		write_path(fill_only,xf,tint,[],0)
	var expanded=Shape.new()
	expanded.svg_id=s.svg_id+"_stroke"
	expanded.contour_name=(s.contour_name if s.contour_name!="" else s.svg_id)+" · SVG"
	expanded.curve=paths.pop_front()[0]
	expanded.closed=true
	expanded.even_odd=true
	expanded.fill=s.stroke
	expanded.stroke=Color.TRANSPARENT
	write_path(expanded,xf,tint,paths,0)
	outline_count+=1

func layer(art,tint):
	current=str(art.name)
	if art.has_meta("atelier_image"):
		reject(L.pair("Растровый слой","Raster layer"))
		return
	if art.driver or art.upstream() or art.skin_owner() or art.has_warp() or art.has_surface() or art.effects or art.parameters or art.soft_settings or art.seam_rules or art.patch_rule or ("branch_rules" in art and art.branch_rules):
		reject(L.pair("Риг, эффекты или ключи. Для игрового ресурса сохраните сцену.","Rig, effects or keys. Save the scene for game use."))
		return
	var group=unique("Ink_"+str(art.name))
	rows.append('<g id="%s" inkscape:label="%s">'%[group,str(art.name).xml_escape(true)])
	var all=art.document.get("shapes",[])
	for s in all:
		if s.compound_owner!="" and s.compound_owner!=s.svg_id:continue
		if not s.ink_visible or (art.preview_layer!="" and (not s.layers or s.layers[0]!=art.preview_layer)):
			hidden_count+=1
			continue
		current=str(art.name)+" / "+s.svg_id
		var xf=art.global_transform*s.matrix
		if not s.curve or s.png or not xf.is_finite() or absf(xf.determinant())<0.000001:
			reject(L.pair("Проверьте тип контура и масштаб.","Check path type and scale."))
			continue
		var extra=[]
		for i in s.compound_curves.size():extra.append([s.compound_curves[i],bool(s.compound_closed[i])])
		if s.compound_owner!="":
			for other in all:
				if other!=s and other.compound_owner==s.svg_id:
					if other.matrix!=s.matrix or not other.ink_visible:
						reject(L.pair("Части формы имеют разную матрицу или видимость.","Compound path parts differ in transform or visibility."))
					extra.append([other.curve,other.closed])
		if needs_outline(s):
			if extra:reject(L.pair("Составной переменный штрих.","Variable compound stroke."))
			else:bake(art,s,xf,tint)
			continue
		var width=s.width
		if art.preserve_stroke_width and width>0 and s.stroke.a>0:
			if not is_equal_approx(xf.x.length(),xf.y.length()) or absf(xf.x.normalized().dot(xf.y.normalized()))>0.00001:
				reject(L.pair("Постоянная толщина при неравномерном масштабе.","Constant width under non-uniform scaling."))
				continue
			width/=xf.x.length()
		write_path(s,xf,tint,extra,width)
	rows.append("</g>")

func compose(canvas,selection=null,outlines=false):
	allow_outlines=outlines
	var visible=canvas.visible_art()
	for art in visible:
		if selection!=null and selection!=art:continue
		layer(art,canvas.tint_for(art))
	if not failures and (not expected or bounds==null):failures.append(L.pair("Нет видимых путей.","No visible paths."))
	if failures:return {"error":"\n".join(failures)}
	var box=bounds.grow(2)
	box=Rect2(box.position.floor(),box.end.ceil()-box.position.floor())
	var header='<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" width="%d" height="%d" viewBox="%s %s">'%[box.size.x,box.size.y,pair(box.position),pair(box.size)]
	if definitions:header+="\n<defs>\n"+"\n".join(definitions)+"\n</defs>"
	var summary=L.pair("Путей %d · в контуры %d · скрыто %d","Paths %d · outlined %d · hidden %d")%[expected.size(),outline_count,hidden_count]
	var xml=header+"\n"+"\n".join(rows)+"\n</svg>\n"
	if xml.to_utf8_buffer().size()>Reader.MAX_BYTES:return {"error":L.pair("SVG превышает 16 МиБ.","SVG exceeds 16 MiB.")}
	return {"xml":xml,"summary":summary,"details":"\n".join(warnings),"origin":box.position}

static func equal_curve(a,b):
	if a.point_count!=b.point_count:return false
	for i in a.point_count:
		if a.get_point_position(i).distance_to(b.get_point_position(i))>0.001:return false
		if i>0 and a.get_point_in(i).distance_to(b.get_point_in(i))>0.001:return false
		if i+1<a.point_count and a.get_point_out(i).distance_to(b.get_point_out(i))>0.001:return false
	return true

static func same_rgb(a,b):
	const EPS=0.5/255.0+0.00001
	return absf(a.r-b.r)<=EPS and absf(a.g-b.g)<=EPS and absf(a.b-b.b)<=EPS

static func same_paint(s,loaded,field,tint):
	var rgba=s.get(field)*tint
	var color=loaded.get(field)
	if not is_equal_approx(color.a,rgba.a):return false
	var a=s.get(field+"_gradient")
	var b=loaded.get(field+"_gradient")
	if not a:return not b and same_rgb(rgba,color)
	if not b or a.kind!=b.kind or a.spread!=b.spread or a.object_bounds!=b.object_bounds:return false
	if a.falloff!=b.falloff:return false
	if a.falloff==Paint.Falloff.Mode.GAUSSIAN and not is_equal_approx(a.sigma,b.sigma):return false
	if not a.transform.is_equal_approx(b.transform) or not a.start.is_equal_approx(b.start) or not a.end.is_equal_approx(b.end):return false
	if a.kind==Paint.Kind.RADIAL and not is_equal_approx(a.radius,b.radius):return false
	var g=a.stops
	var h=b.stops
	if g.get_point_count()!=h.get_point_count() or g.interpolation_color_space!=h.interpolation_color_space:return false
	for i in g.get_point_count():
		if not is_equal_approx(g.get_offset(i),h.get_offset(i)) or not is_equal_approx(g.get_color(i).a,h.get_color(i).a):return false
		if not same_rgb(g.get_color(i)*rgba,h.get_color(i)*color):return false
	return true

func validate(file,origin):
	var reader=Reader.new()
	var result=reader.read(file)
	if result.is_empty():return reader.error if reader.error!="" else L.pair("SVG пуст.","Empty SVG.")
	if result.shapes.size()!=expected.size():return L.pair("Количество путей изменилось.","Path count changed.")
	for i in expected.size():
		var entry=expected[i]
		var s=entry.s
		var loaded=result.shapes[i]
		var xf=entry.xf
		xf.origin-=origin
		var ok=loaded.svg_id==entry.id and loaded.contour_name==s.contour_name and loaded.closed==s.closed and loaded.matrix.is_equal_approx(xf) and is_equal_approx(loaded.width,entry.width)
		ok=ok and equal_curve(s.curve,loaded.curve) and s.point_ids==loaded.point_ids and s.even_odd==loaded.even_odd
		ok=ok and loaded.compound_curves.size()==entry.extra.size()
		if ok:
			for j in entry.extra.size():
				if not equal_curve(entry.extra[j][0],loaded.compound_curves[j]) or bool(loaded.compound_closed[j])!=entry.extra[j][1]:ok=false
		if not s.curve.get_point_in(0).is_equal_approx(loaded.curve.get_point_in(0)) or not s.curve.get_point_out(s.curve.point_count-1).is_equal_approx(loaded.curve.get_point_out(loaded.curve.point_count-1)):ok=false
		if s.stroke.a>0 and entry.width>0:
			for tip in ["start","end"]:
				if s.line_style.get(tip,{}).get("cap","butt")!=loaded.line_style.get(tip,{}).get("cap","butt"):ok=false
			if s.line_style.get("join","miter")!=loaded.line_style.get("join","miter") or not is_equal_approx(s.line_style.get("limit",3.0),loaded.line_style.get("limit",3.0)):ok=false
		for field in ["fill","stroke"]:
			if not same_paint(s,loaded,field,entry.tint):ok=false
		if not ok:return L.pair("Не прошла сверка SVG · ","SVG verification failed · ")+entry.id
	return ""

func write(plan,path):
	if plan.has("error"):return plan.error
	if path.get_extension().to_lower()!="svg":return L.pair("Требуется имя .svg","Choose a .svg filename")
	var target=ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(target):return L.pair("Выберите новое имя. Существующий файл сохранён.","Choose a new name. Existing file preserved.")
	var temp=target+".part-"+Resource.generate_scene_unique_id()
	var file=FileAccess.open(temp,FileAccess.WRITE)
	if not file:return error_string(FileAccess.get_open_error())
	file.store_string(plan.xml)
	file.flush()
	var err=file.get_error()
	file.close()
	var reason=validate(temp,plan.origin) if err==OK else error_string(err)
	if reason=="":
		if FileAccess.file_exists(target):reason=L.pair("Имя уже занято.","File already exists.")
		else:
			err=DirAccess.rename_absolute(temp,target)
			if err!=OK:reason=error_string(err)
	if reason!="":DirAccess.remove_absolute(temp)
	return reason
