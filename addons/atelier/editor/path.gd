@tool
extends RefCounted
const L10n = preload("localization.gd")

const NUMBER = "[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?"
const COUNTS = {"M":2, "L":2, "H":1, "V":1, "C":6, "S":4, "Q":4, "T":2, "A":7, "Z":0}

static func tokens(data: String) -> Array:
	var regex := RegEx.create_from_string(NUMBER + "|[A-Za-z]|[^,\\s]")
	var result := []
	for match_token in regex.search_all(data):
		result.append(match_token.get_string())
	return result

static func cubic(curve:Curve2D,p:Vector2,a:Vector2,b:Vector2,end:Vector2):
	curve.set_point_out(curve.point_count-1,a-p)
	curve.add_point(end,b-end)

# SVG endpoint-to-center conversion. At most 90 degrees per cubic,
# exact endpoints, finite checks, no additional topology if radius is zero.
# Arc control polygon is an approximation (Curve2D is cubic).
static func arc(curve:Curve2D,p:Vector2,end:Vector2,v:PackedFloat64Array)->String:
	if v[3] not in [0.0,1.0] or v[4] not in [0.0,1.0]:
		return L10n.t("Флаги A должны быть 0/1 и разделены.")
	if p==end:return ""
	var rx=absf(v[0])
	var ry=absf(v[1])
	if rx==0.0 or ry==0.0:
		curve.add_point(end)
		return ""
	var phi=deg_to_rad(fposmod(v[2],360))
	var d=((p-end)/2.0).rotated(-phi)
	var k=d.x*d.x/(rx*rx)+d.y*d.y/(ry*ry)
	if not is_finite(k):return L10n.t("Слишком большая дуга A.")
	if k>1.0:
		rx*=sqrt(k)
		ry*=sqrt(k)
	var ux=d.x/rx
	var uy=d.y/ry
	var den=ux*ux+uy*uy
	if den<=0.0:return L10n.t("Некорректная дуга A.")
	var ratio=sqrt(maxf(0.0,(1.0-den)/den))
	if v[3]==v[4]:ratio=-ratio
	var local=Vector2(rx*ratio*uy,-ry*ratio*ux)
	var center=(p+end)/2.0+local.rotated(phi)
	var first=Vector2((d.x-local.x)/rx,(d.y-local.y)/ry)
	var last=Vector2((-d.x-local.x)/rx,(-d.y-local.y)/ry)
	var start=first.angle()
	var sweep=first.angle_to(last)
	if v[4]==0.0 and sweep>0.0:sweep-=TAU
	elif v[4]==1.0 and sweep<0.0:sweep+=TAU
	var count=maxi(1,ceili(absf(sweep)/(PI/2.0)-0.000001))
	var step=sweep/count
	var from=p
	for i in count:
		var t=start+step*i
		var u=t+step
		var f=4.0/3.0*tan(step/4.0)
		var a=from+Vector2(-rx*sin(t),ry*cos(t)).rotated(phi)*f
		var to=end if i==count-1 else center+Vector2(rx*cos(u),ry*sin(u)).rotated(phi)
		var b=to-Vector2(-rx*sin(u),ry*cos(u)).rotated(phi)*f
		if not a.is_finite() or not b.is_finite() or not to.is_finite():return L10n.t("Некорректные координаты дуги A.")
		cubic(curve,from,a,b,to)
		from=to
	return ""

static func parse(shape, data: String) -> String:
	var parts := tokens(data)
	var cmd := ""
	var i := 0
	var curve := Curve2D.new()
	var p := Vector2.ZERO
	var previous := ""
	var closed=false
	var control := Vector2.ZERO
	shape.closed=false
	while i < parts.size():
		if not parts[i].is_valid_float():
			cmd = parts[i]
			i += 1
		var op := cmd.to_upper()
		if not COUNTS.has(op):
			return L10n.t("Неизвестная команда «%s»") % cmd
		if curve.point_count == 0 and op != "M":
			return L10n.t("Ожидается M")
		if op=="M" and curve.point_count>0:
			if curve.point_count<2:return L10n.t("Пустой контур")
			_store_curve(shape,curve,closed)
			curve=Curve2D.new()
			closed=false
		if op=="Z":
			if closed or (i<parts.size() and parts[i] not in ["m","M"]):
				return L10n.t("Составной контур после Z")
			closed=true
			p=curve.get_point_position(0)
			previous=op
			continue
		if curve.point_count>16384:return L10n.pair("Слишком много узлов SVG","Too many SVG anchors")
		var n: int = COUNTS[op]
		var values := PackedFloat64Array()
		for j in n:
			if i >= parts.size() or not parts[i].is_valid_float() or not is_finite(float(parts[i])):
				return L10n.t("Ошибка координат ") + cmd
			values.append(float(parts[i]))
			i += 1
		var base := Vector2.ZERO if cmd == op else p
		var end := p
		if op == "H":
			end.x = base.x + values[0]
		elif op == "V":
			end.y = base.y + values[0]
		else:
			end = base + Vector2(values[-2], values[-1])
		if not end.is_finite():return L10n.t("Некорректные координаты ") + cmd
		match op:
			"C","S":
				var a:=base+Vector2(values[0],values[1]) if op=="C" else (2*p-control if previous in ["C","S"] else p)
				var b:=base+Vector2(values[-4],values[-3])
				if not a.is_finite() or not b.is_finite():return L10n.t("Некорректные ручки ") + cmd
				cubic(curve,p,a,b,end)
				control=b
			"Q","T":
				var a:=base+Vector2(values[0],values[1]) if op=="Q" else (2*p-control if previous in ["Q","T"] else p)
				if not a.is_finite():return L10n.t("Некорректные ручки ") + cmd
				cubic(curve,p,p.lerp(a,2.0/3.0),end.lerp(a,2.0/3.0),end)
				control=a
			"A":
				var reason=arc(curve,p,end,values)
				if reason!="":return reason
			_:
				curve.add_point(end)
		p = end
		previous=op
		if op == "M":
			cmd = "L" if cmd == "M" else "l"
	if curve.point_count < 2:
		return L10n.t("Пустой контур")
	_store_curve(shape,curve,closed)
	return ""

static func _store_curve(shape,curve:Curve2D,closed:bool):
	if shape.curve==null:
		shape.curve=curve
		shape.closed=closed
	else:
		shape.compound_curves.append(curve)
		shape.compound_closed.append(int(closed))
