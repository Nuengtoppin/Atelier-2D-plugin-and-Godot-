@tool
extends Control
const L10n = preload("localization.gd")

const Topology=preload("topology.gd")
const Contour=preload("contour.gd")
var old
var fresh
var pairs={}
var pending=-1
var hits=[[],[]]
signal edited

func begin(a,b):
	old=a
	fresh=b
	pending=-1
	pairs={}
	for i in Contour.count(a):
		for j in Contour.count(b):
			if a.curve.get_point_position(i).is_equal_approx(b.curve.get_point_position(j)) and not pairs.values().has(j):
				pairs[i]=j
				break
	queue_redraw()

func _draw():
	if not old:return
	hits=[[],[]]
	for side in 2:
		var s=fresh if side else old
		var path=s.curve.tessellate(6,2)
		if s.closed:path.append(path[0])
		var box=Rect2(path[0],Vector2.ZERO)
		for p in path:box=box.expand(p)
		var scale_factor=minf((size.x/2-70)/maxf(1,box.size.x),(size.y-70)/maxf(1,box.size.y))
		var offset=Vector2(size.x*(0.25+side*0.5),size.y/2)-box.get_center()*scale_factor
		var xf=Transform2D(0,Vector2.ONE*scale_factor,0,offset)
		draw_polyline(xf*path,Color("98aaca"),2,true)
		for i in Contour.count(s):
			var p=xf*s.curve.get_point_position(i)
			hits[side].append(p)
			var key=pairs.find_key(i) if side else i
			var linked=key!=null and pairs.has(key)
			var color=Color.from_hsv(fmod(key*0.618,1),0.58,1) if linked else Color("939bac")
			draw_circle(p,8,color)
			if not side and pending==i:draw_arc(p,12,0,TAU,30,Color.WHITE,2)
			draw_string(get_theme_default_font(),p+Vector2(11,5),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)
	for k in pairs:
		draw_line(hits[0][k],hits[1][pairs[k]],Color(0.5,0.8,1,0.28),1,true)

func _gui_input(e):
	if not e is InputEventMouseButton or not e.pressed:return
	var side=int(e.position.x>size.x/2)
	var dist=15.0
	var idx=-1
	for i in hits[side].size():
		var d=e.position.distance_to(hits[side][i])
		if d<dist:
			dist=d
			idx=i
	if idx<0:return
	if e.button_index==MOUSE_BUTTON_RIGHT:
		pairs.erase(pairs.find_key(idx) if side else idx)
		pending=-1
	elif e.button_index==MOUSE_BUTTON_LEFT:
		if not side:pending=idx
		elif pending>=0:
			pairs.erase(pairs.find_key(idx))
			pairs[pending]=idx
			pending=-1
	queue_redraw()
	edited.emit()

static func map_points(a,b,links):
	var n=Contour.count(a)
	var m=Contour.count(b)
	if a.closed!=b.closed or Contour.joined(a)!=Contour.joined(b):return L10n.t("Изменилось замыкание контура.")
	if links.get(0,-1)!=0:return L10n.t("Соедините первые точки. При смене начала пути исправьте SVG.")
	if not a.closed and links.get(n-1,-1)!=m-1:return L10n.t("Соедините концы открытой линии.")
	if links.size()<(3 if a.closed else 2):return L10n.t("Недостаточно пар.")
	var topo=Topology.new()
	var order=links.keys()
	order.sort()
	b.point_ids=PackedStringArray()
	for i in m:b.point_ids.append(b.new_point_id())
	for i in order:
		var j=links[i]
		if i<0 or i>=n or j<0 or j>=m or (topo.new_marks and j<=topo.new_marks[-1]):return L10n.t("Пары пересекаются или повторяются.")
		b.point_ids[j]=a.point_ids[i]
		topo.old_marks.append(i)
		topo.new_marks.append(j)
	if a.closed:
		topo.old_marks.append(n)
		topo.new_marks.append(m)
		if Contour.joined(a):b.point_ids.append(a.point_ids[-1])
	for k in range(1,topo.new_marks.size()):
		var first=topo.new_marks[k-1]
		var last=topo.new_marks[k]
		var lengths=[0.0]
		for j in range(first,last):lengths.append(lengths[-1]+Topology.segment_length(b.curve,j))
		if lengths[-1]<0.001:return L10n.t("Нулевая длина участка.")
		for j in range(first+1,last):
			topo.blends[j]=[topo.old_marks[k-1],topo.old_marks[k]%n,lengths[j-first]/lengths[-1]]
	return topo

