@tool
extends RefCounted
## Only loaded by the temporary profiling project. Durations overlap where noted.
static var render := 0
static var contour := 0
static var submit := 0
static var tick := 0
static var parameters := 0
static var refresh := 0
static var canvas := 0
static var fringe := 0
static var mesh := 0
static var shapes := 0
static var sources := 0
static var calls := 0
static var triangles := 0
static var input := 0

static func reset():
	render = 0
	contour = 0
	submit = 0
	tick = 0
	parameters = 0
	refresh = 0
	canvas = 0
	fringe = 0
	mesh = 0
	shapes = 0
	sources = 0
	calls = 0
	triangles = 0
	input = 0

static func sample(view: RID, elapsed: int) -> Dictionary:
	return {
		"frame": elapsed / 1000.0, "input": input / 1000.0, "refresh": refresh / 1000.0,
		"tick": tick / 1000.0, "params": parameters / 1000.0, "source_map": sources / 1000.0,
		"geometry": (render - submit) / 1000.0, "contour": contour / 1000.0, "fringe": fringe / 1000.0,
		"profile_mesh": mesh / 1000.0, "submit": submit / 1000.0, "canvas": canvas / 1000.0,
		"viewport_cpu": RenderingServer.viewport_get_measured_render_time_cpu(view),
		"viewport_gpu": RenderingServer.viewport_get_measured_render_time_gpu(view),
		"draw_calls": calls, "triangles": triangles, "rendered_art": shapes
	}

static func report(label: String, rows: Array):
	var report = {"case": label, "n": rows.size()}
	for key in rows[0]:
		var data := []
		for row in rows:
			data.append(row[key])
		report[key] = percentiles(data)
	print("BENCH ", JSON.stringify(report))

static func percentiles(data: Array) -> Array:
	data.sort()
	return [data[ceili(0.5 * data.size()) - 1], data[ceili(0.95 * data.size()) - 1], data[-1]]

static func comparing_frames() -> bool:
	return "--compare-frames" in OS.get_cmdline_user_args()

static func digest(data: PackedByteArray) -> String:
	assert(not data.is_empty())
	var hash := HashingContext.new()
	var started := hash.start(HashingContext.HASH_SHA256)
	var updated := hash.update(data)
	assert(started == OK and updated == OK)
	return hash.finish().hex_encode()
