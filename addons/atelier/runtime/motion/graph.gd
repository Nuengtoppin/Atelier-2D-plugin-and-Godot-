@tool
extends RefCounted

const XY = preload("xy_mesh.gd")
var base: Dictionary
var clips: Dictionary
var motors: Dictionary
var groups := {}
var order := []
var error := ""

# Build once. Source IDs share a namespace with output channels.
func _init(data: Dictionary):
	base = data.base.duplicate(true)
	clips = data.clips.duplicate(true)
	motors = data.motors.duplicate(true)
	error = compile_tracks(data.tracks.duplicate(true))

func compile_tracks(tracks: Array) -> String:
	var deps := {}
	var ids := {}
	for name in base:
		deps[name] = []
		groups[name] = []
	for name in clips:
		if not is_finite(clips[name]) or clips[name] <= 0:
			return "Invalid duration"
	for m in motors:
		if not clips.has(motors[m]):
			return "Unknown clip"
	for t in tracks:
		if ids.has(t.id) or not base.has(t.target) or t.samples.is_empty():
			return "Invalid track " + t.id
		ids[t.id] = true
		t.mode = t.get("mode","add")
		t.priority = t.get("priority",0)
		if t.mode not in ["add","replace"]:
			return "Invalid mode"
		var count := 0
		match t.source:
			"time":
				if not motors.has(t.motor) or not clips.has(t.clip):
					return "Unknown motor or clip"
			"input": count = 1
			"xy": count = 2
			_: return "Unknown source"
		t.inputs = t.get("inputs",[])
		if t.inputs.size() != count:
			return "Wrong input count"
		for name in t.inputs:
			if not base.get(name) is float:
				return "Expected scalar " + name
			deps[t.target].append(name)
		var ref = base[t.target]
		for pos in t.samples:
			var value = t.samples[pos]
			if typeof(value) != typeof(ref) or (ref is PackedVector2Array and value.size()!=ref.size()):
				return "Incompatible value " + t.id
			if count == 2:
				if not pos is Vector2 or not pos.is_finite(): return "Invalid XY key"
			elif not (pos is float or pos is int) or not is_finite(pos):
				return "Invalid key"
		t.stops = t.samples.keys()
		if count == 2:
			if not XY.valid_axes(t.axes): return "Invalid axes"
			t.field = {"axes":t.axes,"points":[],"faces":t.get("faces",[]),"manual":[]}
			for pos in t.stops:
				var p := XY.normalize(t.field,pos.x,pos.y)
				t.field.points.append([p.x,p.y])
			if not t.has("faces"):
				XY.rebuild(t.field)
			for face in t.field.faces:
				if face.size()!=3: return "Invalid face"
				for i in face:
					if i<0 or i>=t.stops.size(): return "Unknown XY key"
		else:
			t.stops.sort()
		groups[t.target].append(t)
	while not deps.is_empty():
		var before := deps.size()
		for name in deps.keys():
			if deps[name].all(func(d): return order.has(d)):
				order.append(name)
				deps.erase(name)
		if before == deps.size():
			return "Dependency cycle"
	return ""

static func combine(a,b,w: float):
	if a is PackedVector2Array:
		var result: PackedVector2Array = a.duplicate()
		for i in a.size():
			result[i] += b[i]*w
		return result
	return a + b*w

static func sample(t: Dictionary, args: Array):
	var k: Array = t.stops
	if t.source == "xy":
		var field: Dictionary = t.field.duplicate()
		var p := XY.normalize(field,args[0],args[1])
		field.at = [p.x,p.y]
		var weights := XY.weights(field)
		var result = t.samples[k[0]]
		result = combine(result,result,-1.0)
		for i in weights:
			result = combine(result,t.samples[k[i]],weights[i])
		return result
	var i := k.bsearch(args[0])
	if i == 0: return t.samples[k[0]]
	if i == k.size(): return t.samples[k[-1]]
	if k[i] == args[0]: return t.samples[k[i]]
	var a = t.samples[k[i-1]]
	var b = t.samples[k[i]]
	var u := inverse_lerp(k[i-1],k[i],args[0])
	return combine(combine(a,a,-u),b,u)

# Convert one Art.parameters entry for one shape, preserving implicit rest.
static func from_art(id: String, entry: Dictionary, svg_id: String, count: int) -> Dictionary:
	var keys := {}
	for x in entry.tracks.get(svg_id,{}):
		var delta = entry.tracks[svg_id][x]
		if x != 0 and delta.size()==count:
			keys[float(x)] = delta.duplicate()
	var zero := PackedVector2Array()
	zero.resize(count)
	keys[0.0] = zero
	return {"id":id+"/"+svg_id,"source":"input","inputs":[id],"target":svg_id,"samples":keys}

