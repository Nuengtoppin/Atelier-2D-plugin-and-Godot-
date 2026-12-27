@tool
extends RefCounted
const L10n = preload("../localization.gd")

# A port samples a section of existing tracks. Only the cursor is per instance.
var active={}
var times={}
var errors=[]
var definitions={}

static func catalog(clip):
	var result={}
	for key in clip.tracks:
		var t=clip.tracks[key]
		if t.source=="time":result["track:"+key]=t.label+"  ·  "+t.kind
	for t in clip.get("channels",[]):
		if t.kind in ["audio","event"]:continue
		result[channel_id(t)]=t.label+"  ·  "+str(t.path)
	return result

static func channel_id(t):
	return "node:"+str(t.path)+":"+t.kind

static func validate(clip,defs):
	var issues=[]
	var choices=catalog(clip)
	var used={}
	for id in defs:
		var p=defs[id]
		if not id.is_valid_identifier() or p.links.is_empty():issues.append(L10n.t("Нужно имя и хотя бы одна дорожка · ")+id)
		if not (p.lo<p.hi and p.start>=0 and p.start<p.end and p.end<=clip.duration+0.000001):
			issues.append(L10n.t("Проверьте границы · ")+id)
		for key in p.links:
			if not choices.has(key):issues.append(L10n.t("Потеряна дорожка · ")+key)
			if used.has(key):issues.append(L10n.t("Дорожка занята · ")+str(used[key])+" / "+id)
			used[key]=id
	return issues

func configure(clip):
	clear()
	var defs=clip.get("actions",{})
	errors=validate(clip,defs) if defs else []
	if not errors:definitions=defs

func clear():
	active.clear()
	times.clear()
	definitions={}
	errors=[]

func place(id,value):
	if not definitions.has(id) or not is_finite(value):return false
	var p=definitions[id]
	var t=remap(clampf(value,p.lo,p.hi),p.lo,p.hi,p.start,p.end)
	active[id]={"t":t,"speed":0.0,"loop":false}
	for link in p.links:times[link]=t
	return true

func play(id,speed,loop,release_seconds=0.0):
	if not definitions.has(id) or not is_finite(speed) or speed==0:return false
	var p=definitions[id]
	place(id,p.lo if speed>0 else p.hi)
	active[id].speed=speed
	active[id].loop=loop
	active[id].release_seconds=release_seconds
	return true

func release(id):
	if not active.erase(id):return false
	for key in definitions[id].links:times.erase(key)
	return true

func value(id):
	if not active.has(id):return null
	var p=definitions[id]
	return remap(active[id].t,p.start,p.end,p.lo,p.hi)

func step(dt):
	var done=[]
	for id in active:
		var a=active[id]
		if a.speed==0 or dt<=0:continue
		var p=definitions[id]
		a.t+=dt*a.speed
		if a.loop:a.t=p.start+fposmod(a.t-p.start,p.end-p.start)
		elif a.t>=p.end or a.t<=p.start:
			var endpoint=clampf(a.t,p.start,p.end)
			a.overshoot=absf((a.t-endpoint)/a.speed)
			a.t=endpoint
			a.speed=0.0
			done.append(id)
		for link in p.links:times[link]=a.t
	return done

# Fail before publishing a control if one of its authored endpoints is gone.
static func check_targets(root,clip):
	var errors=[]
	var links={}
	for spec in clip.get("actions",{}).values():
		for key in spec.links:links[key]=true
	if links.is_empty():return errors
	for t in clip.get("channels",[]):
		if not links.has(channel_id(t)):continue
		var path=str(t.path)
		var target=null if path.begins_with("/") or ".." in path.split("/") or ":" in path else root.get_node_or_null(t.path)
		if not target:
			errors.append(L10n.t("Нет объекта · ")+path)
			continue
		if t.kind=="drawing":
			var names=[]
			for child in target.get_children():
				if child is Node2D:names.append(str(child.name))
			for variant in t["keys"].values():
				if variant!="" and not variant in names:errors.append(L10n.t("Нет рисунка · ")+path+"/"+variant)
	var ids={}
	for n in root.find_children("*","Node2D",true,false):
		if n.has_meta("atelier_motion_id"):
			var id=n.get_meta("atelier_motion_id")
			ids[id]=ids.get(id,0)+1
	for k in clip.tracks:
		if links.has("track:"+k) and ids.get(clip.tracks[k].id,0)!=1:errors.append(L10n.t("Проверьте ID · ")+k)
	return errors
