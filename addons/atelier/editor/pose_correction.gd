@tool
extends RefCounted

const L=preload("localization.gd")
const Param=preload("../runtime/parameter.gd")
const Correction=preload("../runtime/pose_corrections.gd")

static func title():
	return L.pair("Поправка текущей позы","Correct current pose")

# A settled contour owns its axes. A gaze control on another drawing does
# not silently become part of a mouth pose. Include the neutral positions of
# other *keyed* axes of this same path so neighbouring combinations interpolate.
static func capture(art,s):
	var axes={}
	var active=0
	for id in art.parameters:
		if not Correction.readable(art,s.svg_id,id):continue
		var src=art.sources.get(id)
		var is_shared=src is Param.Shared
		var zero=src.domain[1] if is_shared else 0.0
		var step=src.increment() if is_shared else 1.0
		var at=Correction.position(art,id)
		var left=INF
		var right=INF
		var ticks=art.parameters[id].tracks[s.svg_id].keys()
		ticks.append(0)
		for tick in ticks:
			var d=zero+tick*step-at
			if d< -0.000001:left=minf(left,-d)
			if d>0.000001:right=minf(right,d)
		if left==INF:left=right
		if right==INF:right=left
		if left==INF:continue
		if absf(at-zero)>0.000001:active+=1
		axes[id]={"at":at,"left":left,"right":right}
		if is_shared:axes[id].neutral=zero
	return {"axes":axes,"active":active}

static func blocker(state):
	if state.axes.size()<2:
		return L.pair("Нужны два параметра с ключами на этом контуре","This path needs two keyed drivers")
	if state.active<2:
		return L.pair("Сдвиньте хотя бы два параметра от нейтрали","Move at least two drivers away from neutral")
	return ""

static func at_pose(art,path):
	var records=art.pose_corrections.get(path,[])
	for i in records.size():
		var entry=records[i]
		if not Correction.available(art,path,entry):continue
		var matches=true
		for id in entry.axes:
			if absf(Correction.position(art,id)-entry.axes[id].at)>0.000001:
				matches=false
				break
		if matches:return i
	return -1

static func describe(art,axes):
	var parts=[]
	for id in axes:
		var src=art.sources.get(id)
		var unit=src.unit() if src is Param.Shared else "°" if src is Bone2D else "%"
		var caption=src.parameter_title if src is Param.Shared else art.parameters.get(id,{}).get("title",id)
		parts.append("%s %s%s"%[caption,String.num(axes[id].at,3).trim_suffix(".0"),unit])
	return " · ".join(parts)

static func commit(n,drag,points,handles):
	var art=drag.a
	var s=drag.s
	var path=s.svg_id
	var data=art.pose_corrections.duplicate(true)
	var records=data.get(path,[])
	var index=at_pose(art,path)
	if index<0:
		# A second sample starts from what was visible before the drag, so a
		# nearby correction is neither lost nor applied twice on mouse-up.
		index=records.size()
		records.append({"axes":drag.capture.axes,"radius":drag.radius,"points":Correction.field(art,path)})
	var stored=records[index].points
	for i in s.point_ids.size():
		if not (points.has(i) or handles.has(i*2) or handles.has(i*2+1)):continue
		var id=s.point_ids[i]
		var entry=stored.get(id,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
		entry[0]+=points.get(i,Vector2.ZERO)
		entry[1]+=handles.get(i*2,Vector2.ZERO)
		entry[2]+=handles.get(i*2+1,Vector2.ZERO)
		stored[id]=entry
	data[path]=records
	n.host.change(art,"pose_corrections",art.pose_corrections,data,title())
	n.host.edit_screen.refresh()
	return L.pair("Поправка №%d записана","Saved correction #%d")%(index+1)
