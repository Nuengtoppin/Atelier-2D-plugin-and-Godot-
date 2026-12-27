@tool
extends RefCounted
const L10n = preload("../localization.gd")

# A single clock for drawing changes, numeric properties, events and audio.
const Actions=preload("actions.gd")
const Shared=preload("../shared_parameter.gd")
const Layer=preload("../layer.gd")
const Art=preload("../art.gd")
static var NAMES={"drawing":L10n.t("Рисунок"),"rotation":L10n.t("Поворот °"),"x":"X","y":"Y","sx":L10n.t("Масштаб X"),"sy":L10n.t("Масштаб Y"),"visible":L10n.t("Видимость"),"alpha":L10n.t("Альфа %"),"color":L10n.t("Цвет"),"parameter":L10n.t("Параметр"),"event":L10n.t("Событие"),"audio":L10n.t("Звук")}
const DISCRETE=["drawing","visible","event","audio"]
const CONTINUOUS=["parameter","x","y","sx","sy","rotation","alpha","color"]
var rest={}
var masked={}
var bindings=[]
var speakers={}
var previous=-1.0
var skipped=[]

static func compatible(n,kind):
	if kind in ["event","audio"]:return true
	if kind=="parameter":return n is Shared
	if kind=="drawing":return n is Layer and not n is Art and not n.has_meta("animate_index")
	return n is Node2D and kind in NAMES

# Public sampler for preview, playback and AnimationLibrary baking. Keys are
# in seconds. Each transition belongs to the key starting the interval.
static func fraction(mode,u:float)->float:
	if mode is Curve:return clampf(mode.sample(u),0.0,1.0)
	match mode:
		"hold":return 0.0 if u<1.0 else 1.0
		"ease_in":return u*u
		"ease_out":return u*(2.0-u)
		"ease_in_out":return smoothstep(0.0,1.0,u)
	return u

static func sample(track,t):
	var keys=track["keys"]
	var times=keys.keys()
	times.sort()
	var i=times.bsearch(t+0.000001,false)
	if i==0:return null
	var a=times[i-1]
	if i==times.size() or track.kind in DISCRETE:return keys[a]
	var u=clampf(inverse_lerp(a,times[i],t),0,1)
	u=fraction(track.get("transitions",{}).get(a,"linear"),u)
	# Imported and hand-authored numeric keys may mix integers and floats.
	if track.kind in CONTINUOUS and track.kind!="color":return lerpf(float(keys[a]),float(keys[times[i]]),u)
	return lerp(keys[a],keys[times[i]],u)

func remember(n):
	if rest.has(n):return
	if n is Shared:rest[n]=[n.value]
	else:rest[n]=[n.transform,n.modulate]

func bind(host,clip):
	previous=-1.0
	skipped.clear()
	for t in clip.get("channels",[]):
		var path=str(t.path)
		if path.begins_with("/") or ".." in path.split("/") or ":" in path:continue
		var n=host.get_parent().get_node_or_null(t.path)
		if not n or not compatible(n,t.kind):
			skipped.append(t.label)
			continue
		if t.kind=="audio":
			var audio=AudioStreamPlayer.new()
			host.add_child(audio,false,Node.INTERNAL_MODE_BACK)
			speakers[bindings.size()]=[audio,null]
		elif t.kind=="drawing":
			for child in n.get_children():
				if child is Node2D:remember(child)
		elif t.kind!="event":remember(n)
		bindings.append([n,t])

func halt_audio():
	for pair in speakers.values():
		if is_instance_valid(pair[0]):pair[0].stop()
		pair[1]=null

# Visibility and drawing switches are temporary alpha masks, applied after tint.
func unmask():
	for n in masked:
		if is_instance_valid(n) and n.modulate.a==0:n.modulate.a=masked[n]
	masked.clear()

func reset():
	unmask()
	# Other systems may animate different components of the same target.
	for pair in bindings:
		var n=pair[0]
		if not is_instance_valid(n) or not rest.has(n):continue
		var base=rest[n][0]
		match pair[1].kind:
			"parameter":n.value=base
			"x":n.position.x=base.origin.x
			"y":n.position.y=base.origin.y
			"rotation":n.rotation=base.get_rotation()
			"sx":n.scale.x=base.get_scale().x
			"sy":n.scale.y=base.get_scale().y
			"alpha":n.modulate.a=rest[n][1].a
			"color":n.modulate=Color(rest[n][1],n.modulate.a)
	for pair in speakers.values():
		if is_instance_valid(pair[0]):
			pair[0].stop()
			pair[0].queue_free()
	speakers.clear()
	rest.clear()
	bindings.clear()
	previous=-1.0

func sound(pair,t,clock):
	var offset=-1.0
	for k in t["keys"]:
		if k<=clock.time and k>offset:offset=k
	var p=pair[0]
	if offset<0 or not clock.playing or clock.speed<=0:
		p.stop()
		pair[1]=null
		return
	if pair[1]==offset and previous<=clock.time and not clock.get("preview_wrapped",false) and p.pitch_scale==clock.speed:return
	p.stop()
	pair[1]=offset
	p.stream=t["keys"][offset]
	p.pitch_scale=clock.speed
	if clock.time-offset<p.stream.get_length():p.play(clock.time-offset)

func parameter_sample(node, time: float, local_times: Dictionary):
	for index in range(bindings.size()-1,-1,-1):
		var pair=bindings[index]
		if pair[0]==node and pair[1].kind=="parameter":
			var track=pair[1]
			return value_at(node,track,local_times.get(Actions.channel_id(track),time))
	return null

func value_at(node, track, at):
	var value=sample(track,at)
	if value!=null:return value
	match track.kind:
		"parameter":return rest[node][0]
		"x":return rest[node][0].origin.x
		"y":return rest[node][0].origin.y
		"sx":return rest[node][0].get_scale().x
		"sy":return rest[node][0].get_scale().y
		"rotation":return rad_to_deg(rest[node][0].get_rotation())
		"alpha":return rest[node][1].a*100.0
		"color":return rest[node][1]
	return null

func apply_clock(clock,advance=false,local_times={},parameter_values={},channel_returns={}):
	var signals=[]
	var hidden=[]
	unmask()
	for idx in bindings.size():
		var n=bindings[idx][0]
		if not is_instance_valid(n):continue
		var t=bindings[idx][1]
		if t.kind=="audio":
			sound(speakers[idx],t,clock)
			continue
		if t.kind=="event":
			if advance and clock.speed>0:
				var times=t["keys"].keys()
				times.sort()
				if clock.has("preview_range"):
					var bounds: Vector2=clock.preview_range
					if clock.get("preview_wrapped",false):
						for k in times:
							if k>=bounds.x and k>previous and k<bounds.y:signals.append(t["keys"][k])
					var from=previous if not clock.get("preview_wrapped",false) else -1.0
					for k in times:
						if k>=bounds.x and k>from and k<=clock.time and (k<bounds.y or not clock.loop):
							signals.append(t["keys"][k])
				else:
					for k in times:
						if (previous<k and k<=clock.time) or (clock.time<previous and (k>previous or k<=clock.time)):
							signals.append(t["keys"][k])
			continue
		if t.kind=="parameter" and parameter_values.has(n):
			n.value=parameter_values[n]
			continue
		var id=Actions.channel_id(t)
		var v=value_at(n,t,local_times.get(id,clock.time))
		if channel_returns.has(id):
			var transition=channel_returns[id]
			v=lerp(transition[0],v,transition[1]) if v is Color else lerpf(transition[0],v,transition[1])
		match t.kind:
			"parameter":n.value=v
			"x":n.position.x=v
			"y":n.position.y=v
			"sx":n.scale.x=v
			"sy":n.scale.y=v
			"rotation":n.rotation=deg_to_rad(v)
			"alpha":n.modulate.a=v*0.01
			"color":n.modulate=Color(v,n.modulate.a)
			"visible":
				if v==false:hidden.append(n)
			"drawing":
				for child in n.get_children():
					if child is Node2D and rest.has(child) and v!=null and str(child.name)!=v:hidden.append(child)
	for n in hidden:
		if not masked.has(n):masked[n]=n.modulate.a
		n.modulate.a=0
	previous=clock.time
	return signals
