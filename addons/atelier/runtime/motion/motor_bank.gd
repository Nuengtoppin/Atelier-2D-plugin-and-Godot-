@tool
extends RefCounted
const L10n = preload("../localization.gd")

# A target key is independent of the order of the parameters and of their drawings.
static var CURVES = {"linear":L10n.t("Линейно"),"ease":L10n.t("Плавно"),"pulse":L10n.t("Импульс"),"hold":L10n.t("С задержкой"),"custom":L10n.t("Своя")}
static var MODES = {"once":L10n.t("Один раз"),"cycle":L10n.t("Цикл"),"swing":L10n.t("Туда и обратно")}
const PULSE = preload("blink.tres")
const HOLD = preload("hold.tres")

var states := {}

static func sample(config: Dictionary,phase: float) -> float:
	var t := clampf(phase,0,1)
	match config.curve:
		"ease": t = smoothstep(0,1,t)
		"pulse": t = PULSE.sample(t)
		"hold": t = HOLD.sample(t)
		"custom":
			if config.get("path") is Curve:t=clampf(config.path.sample(t),0,1)
	return lerpf(config.low,config.high,t)

func sync(configs: Dictionary):
	for id in states.keys():
		if not configs.has(id):
			states.erase(id)

func start(id: String):
	if not states.has(id) or states[id].done:
		states[id] = {"time":0.0,"playing":true,"done":false}
	states[id].playing = true

func pause(id: String):
	if states.has(id):
		states[id].playing = false

func reset(id: String):
	states.erase(id)

func seek(id: String,t: float):
	states[id] = {"time":clampf(t,0,1),"playing":false,"done":false}

func advance(configs: Dictionary,delta: float) -> bool:
	var changed := false
	for id in states:
		var s = states[id]
		if not s.playing or not configs.has(id):
			continue
		var c = configs[id]
		changed = true
		s.time += maxf(delta,0)/c.seconds
		match c.mode:
			"once":
				if s.time>=1.0:
					s.time = 1.0
					s.playing = false
					s.done = true
			"cycle": s.time = fposmod(s.time,1.0)
			"swing": s.time = fposmod(s.time,2.0)
	return changed

func phase(id: String) -> float:
	if not states.has(id):
		return 0
	var t: float = states[id].time
	return 2.0-t if t>1.0 else t

