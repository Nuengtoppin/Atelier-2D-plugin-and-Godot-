@tool
extends RefCounted

var local_times={}
var graph
var clocks := {}
var values := {}
var manual := {}
var signatures := {}
var contributions := {}
var calls := {}
var resolved := {}

func _init(shared):
	graph = shared
	assert(graph.error.is_empty(),graph.error)
	for id in graph.motors:
		clocks[id] = {"clip":graph.motors[id],"time":0.0,"speed":1.0,"loop":true,"playing":false}
	evaluate()

func select(id,clip):
	if not graph.clips.has(clip): return false
	var m = clocks[id]
	m.time = m.time / graph.clips[m.clip] * graph.clips[clip]
	m.clip = clip
	evaluate()
	return true

func seek(id,time: float):
	var m = clocks[id]
	m.playing = false
	m.time = clampf(time,0,graph.clips[m.clip])
	evaluate()

func play(id,speed := 1.0,loop := true):
	var m = clocks[id]
	m.speed = speed
	m.loop = loop
	m.playing = speed != 0
	if speed < 0 and m.time <= 0: m.time = graph.clips[m.clip]
	elif speed > 0 and m.time >= graph.clips[m.clip]: m.time = 0.0
	evaluate()

func advance(delta: float):
	var changed := false
	for m in clocks.values():
		if not m.playing: continue
		changed = true
		var length: float = graph.clips[m.clip]
		var next: float = m.time + delta*m.speed
		if m.loop:
			m.time = fposmod(next,length)
		else:
			m.time = clampf(next,0,length)
			if (next <= 0 and m.speed < 0) or (next >= length and m.speed > 0): m.playing = false
	if changed: evaluate()

func evaluate():
	for name in graph.order:
		var result = graph.base[name]
		var dirty = not resolved.has(name)
		var winner = null
		var adds := []
		for t in graph.groups[name]:
			var args := []
			if t.source == "time":
				var m = clocks[t.motor]
				if m.clip != t.clip:
					if contributions.erase(t.id): dirty = true
					signatures.erase(t.id)
					continue
				args.append(local_times.get("track:"+t.id,m.time))
			else:
				for dep in t.inputs: args.append(values[dep])
			if signatures.get(t.id) != args:
				dirty = true
				signatures[t.id] = args
				contributions[t.id] = graph.sample(t,args)
				calls[t.id] = calls.get(t.id,0)+1
			if t.mode == "add":
				adds.append(contributions[t.id])
			elif winner == null or winner.priority <= t.priority:
				winner = t
		if dirty:
			if winner != null: result = contributions[winner.id]
			for a in adds: result = graph.combine(result,a,1.0)
			resolved[name] = result.duplicate() if result is PackedVector2Array else result
		values[name] = manual.get(name,resolved[name])

