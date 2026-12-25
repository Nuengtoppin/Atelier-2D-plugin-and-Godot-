@tool
extends Node

const Graph=preload("graph.gd")
const Player=preload("player.gd")
const Art=preload("../art.gd")
const UID=&"atelier_motion_id"
@export_storage var clips:Dictionary={}:
	set(value):
		stop()
		clips=value
@export var autoplay=""
@export var speed=1.0
@export var repeat=true
@export var axis_x:Bone2D
@export var axis_y:Bone2D
const Bank=preload("motor_bank.gd")
@export_storage var motors:Dictionary={}
@export var auto_motors=false
var bank=Bank.new()
var active_motors={}
var motor_values={}
var motor_nodes={}
var player
var current=""
var axes=Vector2.ZERO
var preview_axes=false
var bindings={}
var message=""
var overrides={}

func _ready():
	set_process(false)
	if not Engine.is_editor_hint():
		if auto_motors and motors:run_motors()
		elif clips.has(autoplay):play_clip(autoplay,speed,repeat)

func _exit_tree():
	stop()

func stop():
	set_process(false)
	for n in motor_nodes:
		if is_instance_valid(n):n.drive({})
	motor_nodes.clear()
	bank.states.clear()
	preview_axes=false
	active_motors.clear()
	motor_values.clear()
	for node in bindings:
		if is_instance_valid(node):node.drive({})
	bindings.clear()
	overrides.clear()
	player=null
	current=""
	message=""

func open(name):
	if player and current==name:return true
	if not clips.has(name) or not is_inside_tree():return false
	stop()
	var clip=clips[name]
	var spec={"base":{"x":0.0,"y":0.0},"clips":{name:float(clip.duration)},"motors":{"main":name},"tracks":[]}
	var seen={}
	var root=get_parent()
	var drawings=[]
	for node in root.find_children("*","Node2D",true,false):
		if node is Art and node.figure==root:drawings.append(node)
		if node.has_meta(UID):
			var id=node.get_meta(UID)
			if seen.has(id):seen[id]=null
			else:seen[id]=node
	for key in clip.tracks:
		var t=clip.tracks[key]
		var subject=seen.get(t.id)
		if not subject:
			message+="Потерян или повторён ID · "+t.label+"  "
			continue
		var active=false
		for art in drawings:
			if (t.kind=="warp" and art.warp and art.warp_space==subject) or (art==subject and t.kind!="warp"):
				if not bindings.has(art):bindings[art]={}
				bindings[art][t.kind]=key
				active=true
		if not active:
			message+="Проверьте назначение · "+t.label+"  "
			continue
		spec.base[key]=0.0
		var item={"id":key,"target":key,"source":t.source,"mode":"replace","samples":t.samples}
		if t.source=="time":
			item.motor="main"
			item.clip=name
		else:
			item.inputs=["x","y"]
			item.axes=[-100.0,100.0,-100.0,100.0]
			if t.has("triangles"):item.faces=preload("pose_field.gd").mesh(t).faces
		spec.tracks.append(item)
	var graph=Graph.new(spec)
	if graph.error!="":
		message=graph.error
		return false
	player=Player.new(graph)
	current=name
	set_process(true)
	apply_axes()
	return true

func apply_axes():
	if not player:return
	player.manual.x=Art.Param.angle(axis_x) if is_instance_valid(axis_x) else axes.x
	player.manual.y=Art.Param.angle(axis_y) if is_instance_valid(axis_y) else axes.y
	player.evaluate()
	apply()

func set_axes(point:Vector2):
	axes=point
	apply_axes()

func apply(xy_only=false):
	for node in bindings:
		if not is_instance_valid(node) or not node.is_inside_tree():continue
		var state={}
		for kind in bindings[node]:
			var key=bindings[node][kind]
			if xy_only and clips[current].tracks[key].source!="xy":continue
			state[kind]=overrides.get(key,player.values[key])
		node.drive(state)

func play_clip(name,rate=1.0,loop=true):
	if not open(name):return false
	player.play("main",float(rate),loop)
	apply()
	return true

func seek(name,seconds):
	if not open(name):return false
	player.seek("main",seconds)
	apply()
	return true

func pause():
	if player:player.clocks.main.playing=false

# The same bank is used by the editor preview and standalone instances.
func setup_motors(configs,targets):
	stop()
	var clip=""
	for key in configs:
		if configs[key].kind in ["axis_x","axis_y"]:
			clip=configs[key].clip
			break
	if clip!="" and clips.has(clip):open(clip)
	active_motors=configs.duplicate(true)
	for key in configs:
		for n in targets.get(key,[]):
			if not motor_nodes.has(n):motor_nodes[n]={}
			motor_nodes[n][configs[key].kind]=key
	set_process(true)
	evaluate_motors()

func run_motors():
	var targets={}
	var root=get_parent()
	var nodes=root.find_children("*","Node2D",true,false)
	for key in motors:
		var config=motors[key]
		var found=nodes.filter(func(n):return n.get_meta(UID,"")==config.id)
		if found.size()!=1:continue
		if config.kind=="warp":
			targets[key]=nodes.filter(func(n):return n is Art and n.warp and n.warp_space==found[0])
		elif found[0] is Art:targets[key]=found
	setup_motors(motors,targets)
	for key in motors:bank.start(key)
	evaluate_motors()

func evaluate_motors():
	motor_values.clear()
	var use_xy=preview_axes
	var point=axes
	for key in bank.states:
		if not active_motors.has(key):continue
		var setting=active_motors[key]
		var v=Bank.sample(setting,bank.phase(key))
		motor_values[key]=v
		if setting.kind in ["axis_x","axis_y"]:use_xy=true
		if setting.kind=="axis_x":point.x=v
		if setting.kind=="axis_y":point.y=v
	if player and not use_xy:
		for n in bindings:
			if is_instance_valid(n):n.drive({})
	if player and use_xy:
		player.manual.x=point.x
		player.manual.y=point.y
		player.evaluate()
		apply(true)
	for node in motor_nodes:
		if not is_instance_valid(node) or not node.is_inside_tree():continue
		var state=node.driven.duplicate() if bindings.has(node) else {}
		for kind in motor_nodes[node]:
			var key=motor_nodes[node][kind]
			if motor_values.has(key):state[kind]=motor_values[key]
		node.drive(state)

func _process(dt):
	if Engine.is_editor_hint() and get_tree().edited_scene_root!=owner:return
	if active_motors:
		if bank.advance(active_motors,dt):evaluate_motors()
		return
	if not player:return
	if player.clocks.main.playing:
		player.advance(dt)
		apply()
	if is_instance_valid(axis_x) or is_instance_valid(axis_y):
		var x=Art.Param.angle(axis_x) if is_instance_valid(axis_x) else axes.x
		var y=Art.Param.angle(axis_y) if is_instance_valid(axis_y) else axes.y
		if player.manual.x!=x or player.manual.y!=y:apply_axes()

