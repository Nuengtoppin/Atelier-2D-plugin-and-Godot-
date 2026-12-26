@tool
extends Node
const L10n = preload("../localization.gd")

signal marker_reached(label)
signal action_finished(id)
const Actions=preload("actions.gd")
var actions=Actions.new()
var managed=false
var channels=preload("channels.gd").new()
const Cels=preload("cels.gd")
const Field=preload("pose_field.gd")
const Graph=preload("graph.gd")
const Player=preload("player.gd")
const Art=preload("../art.gd")
const Layer=preload("../layer.gd")
const UID=&"atelier_motion_id"
var watched_names={}
var retargeting=false
@export_storage var clips:Dictionary={}:
	set(value):
		if not retargeting:stop()
		clips=normalize_channel_paths(value)
		if is_inside_tree():watch_channels()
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
var shared_motor_nodes={}
var player
var current=""
var axes=Vector2.ZERO
var preview_axes=false
# Per-clip XY inputs are transient. They share the normal track compiler but
# have no timeline, actions, cels or channel bindings of their own.
var field_players={}
var bindings={}
var message=""
var overrides={}

# Channel targets are relative to the Figure. The Godot scene dock resolves
# NodePath values relative to the controller itself on rename and reparent.
# Keep these logical paths as strings. Convert legacy scenes on assignment
# without modifying shared data in a PackedScene or the undo history.
static func normalize_channel_paths(data:Dictionary) -> Dictionary:
	for clip in data.values():
		for channel in clip.get("channels",[]):
			if channel.get("path") is NodePath:
				var copy=data.duplicate(true)
				for item in copy.values():
					for row in item.get("channels",[]):
						if row.get("path") is NodePath:row.path=str(row.path)
				return copy
	return data

func _init():
	# A controller added after the artwork must still pose bones before
	# Layer._process reads them for rigid bindings and weighted meshes.
	process_priority = -1

func _enter_tree():
	watch_channels()

# Only watch authored targets, their ancestors and the drawing alternatives.
# The same notification runs on a native rename, Undo and Redo.
func watch_channels():
	watched_names.clear()
	var root=get_parent()
	for clip in clips.values():
		for channel in clip.get("channels",[]):
			if channel.kind in ["audio","event"]:continue
			var path=str(channel.path)
			if path.begins_with("/") or ".." in path.split("/") or ":" in path:continue
			var n=root.get_node_or_null(channel.path)
			if not n:continue
			if channel.kind=="drawing":
				for child in n.get_children():
					if child is Node2D:watched_names[child.get_instance_id()]=str(child.name)
			while n and n!=root:
				watched_names[n.get_instance_id()]=str(n.name)
				n=n.get_parent()
	if not watched_names.is_empty() and not get_tree().node_renamed.is_connected(retarget):
		get_tree().node_renamed.connect(retarget)

func retarget(node):
	var before=watched_names.get(node.get_instance_id())
	var root=get_parent()
	if before==null or before==str(node.name) or not root.is_ancestor_of(node):return
	var folder=str(root.get_path_to(node.get_parent()))
	var old=before if folder=="." else folder+"/"+before
	var path=str(root.get_path_to(node))
	# Copy on rename to preserve other instances and editor history snapshots.
	var data=clips.duplicate(true)
	for id in data:
		var clip=data[id]
		var moved={}
		for i in clip.get("channels",[]).size():
			var row=clip.channels[i]
			var target=str(row.path)
			if target==old or target.begins_with(old+"/"):
				var was=Actions.channel_id(row)
				row.path=path+target.substr(old.length())
				moved[was]=Actions.channel_id(row)
			elif target==folder and row.kind=="drawing":
				for time in row["keys"]:
					if row["keys"][time]==before:row["keys"][time]=str(node.name)
			if id==current:
				for pair in channels.bindings:
					if is_same(pair[1],clips[id].channels[i]):pair[1]=row
		for action in clip.get("actions",{}).values():
			for j in action.links.size():
				var link=action.links[j]
				if moved.has(link):action.links[j]=moved[link]
		if id==current:
			if actions.definitions:actions.definitions=clip.actions
			for key in moved:
				if actions.times.has(key):
					actions.times[moved[key]]=actions.times[key]
					actions.times.erase(key)
	retargeting=true
	clips=data
	retargeting=false

func _ready():
	set_process(false)
	if clips.has("Timeline") and clips.Timeline.has("cels"):
		Cels.set_frame(get_parent(),clips.Timeline,0)
		if get_parent().get_meta("animate_play",{}).get("kind","movie clip")!="movie clip":
			return
	if not Engine.is_editor_hint() and not managed:
		if auto_motors and motors:run_motors()
		elif clips.has(autoplay):play_clip(autoplay,speed,repeat)

func _exit_tree():
	if get_tree().node_renamed.is_connected(retarget):get_tree().node_renamed.disconnect(retarget)
	watched_names.clear()
	current=""
	stop()

func stop():
	actions.clear()
	var shared_changed=not shared_motor_nodes.is_empty()
	for n in shared_motor_nodes:
		if is_instance_valid(n):n.value=shared_motor_nodes[n].base
	shared_motor_nodes.clear()
	var driven_pose=not channels.bindings.is_empty()
	channels.reset()
	if (driven_pose or shared_changed) and is_inside_tree():
		for n in get_parent().find_children("*","Node2D",true,false):
			if n is Layer and n.figure==get_parent():n.solve()
	if is_inside_tree() and clips.has(current) and clips[current].has("cels") and not get_parent().is_queued_for_deletion():
		Cels.set_frame(get_parent(),clips[current],0)
	set_process(false)
	for n in motor_nodes:
		if is_instance_valid(n):n.drive({})
	motor_nodes.clear()
	bank.states.clear()
	preview_axes=false
	clear_fields(false)
	active_motors.clear()
	motor_values.clear()
	for node in bindings:
		if is_instance_valid(node):node.drive({})
	bindings.clear()
	overrides.clear()
	player=null
	current=""
	message=""

func build_graph(name,targets,only_xy):
	var clip=clips[name]
	var bounds=Field.bounds(clip)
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
		if only_xy and t.source!="xy":continue
		var subject=seen.get(t.id)
		if not subject:
			message+=L10n.t("Потерян или повторён ID · ")+t.label+"  "
			continue
		var active=false
		for art in drawings:
			if (t.kind=="warp" and art.warp and art.warp_space==subject) or (art==subject and t.kind!="warp"):
				if not targets.has(art):targets[art]={}
				targets[art][t.kind]=key
				active=true
		if not active:
			message+=L10n.t("Проверьте назначение · ")+t.label+"  "
			continue
		spec.base[key]=0.0
		var item={"id":key,"target":key,"source":t.source,"mode":"replace","samples":t.samples}
		if t.source=="time":
			item.motor="main"
			item.clip=name
		else:
			item.inputs=["x","y"]
			item.axes=bounds
			if t.has("triangles"):item.faces=Field.mesh(t,bounds).faces
		spec.tracks.append(item)
	return Graph.new(spec)

func open(name):
	if player and current==name:return true
	if not clips.has(name) or not is_inside_tree():return false
	stop()
	var clip=clips[name]
	var graph=build_graph(name,bindings,false)
	if graph.error!="":
		message=graph.error
		return false
	channels.bind(self,clip)
	if channels.skipped:message+=L10n.t("Нет цели: ")+", ".join(channels.skipped)
	actions.configure(clip)
	if actions.definitions:
		actions.errors.append_array(Actions.check_targets(get_parent(),clip))
		if actions.errors or message!="":actions.definitions={}
	for issue in actions.errors:message+=issue+"  "
	player=Player.new(graph)
	player.local_times=actions.times
	current=name
	set_process(true)
	apply_axes()
	return true

func field_points():
	var result={}
	for id in field_players:result[id]=field_players[id].point
	return result

func preview_field(id,point):
	if not is_inside_tree() or not clips.has(id) or not active_motors.is_empty():return false
	var entry=field_players.get(id)
	if entry==null:
		var targets={}
		var graph=build_graph(id,targets,true)
		if graph.error!="" or targets.is_empty():return false
		entry={"player":Player.new(graph),"targets":targets}
	entry.point=Field.clamp_point(Field.bounds(clips[id]),point)
	entry.player.manual.x=entry.point.x
	entry.player.manual.y=entry.point.y
	entry.player.evaluate()
	# Moving one card takes priority only for the properties it actually owns.
	field_players.erase(id)
	field_players[id]=entry
	drive_tracks()
	return true

func release_field(id):
	if not field_players.has(id):return
	var released=field_players[id].targets.keys()
	field_players.erase(id)
	drive_tracks(false,released)

func clear_fields(reapply=true):
	if field_players.is_empty():return
	var released={}
	for entry in field_players.values():
		for node in entry.targets:released[node]=true
	field_players.clear()
	if reapply:drive_tracks(false,released.keys())
	else:
		for node in released:
			if is_instance_valid(node):node.drive({})

func apply_axes():
	if not player:return
	player.manual.x=Art.Param.angle(axis_x) if is_instance_valid(axis_x) else axes.x
	player.manual.y=Art.Param.angle(axis_y) if is_instance_valid(axis_y) else axes.y
	player.evaluate()
	apply()

func set_axes(point:Vector2):
	axes=point
	apply_axes()

func apply(xy_only=false,advance=false):
	var events=channels.apply_clock(player.clocks.main,advance,actions.times) if player else []
	if player and clips.has(current):Cels.set_frame(get_parent(),clips[current],player.clocks.main.time)
	drive_tracks(xy_only)
	if not Engine.is_editor_hint():
		for label in events:marker_reached.emit(label)

# Art.drive replaces its whole transient state. Merge per drawing AND channel
# before a single write, including empty states for the last released owner.
func drive_tracks(xy_only=false,released=[]):
	var states={}
	for node in released:states[node]={}
	for entry in field_players.values():
		for node in entry.targets:
			if not states.has(node):states[node]={}
			for kind in entry.targets[node]:
				states[node][kind]=entry.player.values[entry.targets[node][kind]]
	if player:
		for node in bindings:
			if not states.has(node):states[node]={}
			for kind in bindings[node]:
				var key=bindings[node][kind]
				if xy_only and clips[current].tracks[key].source!="xy":continue
				states[node][kind]=overrides.get(key,player.values[key])
	for node in states:
		if is_instance_valid(node) and node.is_inside_tree():node.drive(states[node])

func set_parameter(id,value):
	if not player or active_motors or not actions.place(id,value):return false
	player.evaluate()
	apply()
	return true

func play_action(id,rate=1.0,loop=false):
	if not player or active_motors or not actions.play(id,rate,loop):return false
	player.evaluate()
	apply()
	return true

func release_parameter(id):
	if not player or not actions.release(id):return false
	player.evaluate()
	apply()
	return true

func play_clip(name,rate=1.0,loop=true):
	if not open(name):return false
	player.play("main",float(rate),loop)
	channels.halt_audio()
	var start=player.clocks.main.time==0.0 and rate>0
	if start:channels.previous=-1.0
	apply(false,start)
	return true

func seek(name,seconds):
	if not open(name):return false
	player.seek("main",seconds)
	apply()
	return true

func pause():
	channels.halt_audio()
	if player:player.clocks.main.playing=false

# The same bank is used by the editor preview and standalone instances.
func setup_motors(configs,targets):
	stop()
	var clip=""
	var shared={ }
	# Shared drivers own one scalar for every affected drawing. Capture the
	# undriven value before any compatible XY preview opens its clock.
	for key in configs:
		if configs[key].kind!="shared":continue
		for n in targets.get(key,[]):
			if n is Art.Param.Shared and Art.Param.source_figure(n)==get_parent():
				shared[n]={"key":key,"base":n.value}
	for key in configs:
		if configs[key].kind in ["axis_x","axis_y"]:
			clip=configs[key].clip
			break
	if clip!="" and clips.has(clip):open(clip)
	shared_motor_nodes=shared
	active_motors=configs.duplicate(true)
	for key in configs:
		for n in targets.get(key,[]):
			if not n is Art:continue
			if not motor_nodes.has(n):motor_nodes[n]={}
			motor_nodes[n][configs[key].kind]=key
	set_process(true)
	evaluate_motors()

func run_motors():
	var targets={}
	var root=get_parent()
	var nodes=root.find_children("*","Node2D",true,false)
	var sources=root.find_children("*","",true,false).filter(func(n):return n is Art.Param.Shared and Art.Param.source_figure(n)==root)
	for key in motors:
		var config=motors[key]
		var pool=sources if config.kind=="shared" else nodes
		var found=pool.filter(func(n):return n.get_meta(UID,"")==config.id)
		if found.size()!=1:continue
		if config.kind=="warp":
			targets[key]=nodes.filter(func(n):return n is Art and n.warp and n.warp_space==found[0])
		elif found[0] is Art or (config.kind=="shared" and found[0] is Art.Param.Shared):targets[key]=found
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
		if clips[current].has("axes"):point=Field.clamp_point(clips[current].axes,point)
		player.manual.x=point.x
		player.manual.y=point.y
		player.evaluate()
		apply(true)
	for node in shared_motor_nodes:
		if not is_instance_valid(node) or not node.is_inside_tree() or Art.Param.source_figure(node)!=get_parent():continue
		var entry=shared_motor_nodes[node]
		if motor_values.has(entry.key):node.value=motor_values[entry.key]
		elif not (player and use_xy and channels.rest.has(node)):node.value=entry.base
	if not shared_motor_nodes.is_empty() and is_inside_tree():
		for a in get_parent().find_children("*","Node2D",true,false):
			if a is Art and a.figure==get_parent():a.refresh_values()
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
	var ticking=player.clocks.main.playing
	var moving=actions.active.values().any(func(a):return a.speed!=0)
	var done=actions.step(dt) if moving else []
	if ticking:player.advance(dt)
	elif moving:player.evaluate()
	if ticking or moving:apply(false,ticking)
	for id in done:action_finished.emit(id)
	if not player:return
	if is_instance_valid(axis_x) or is_instance_valid(axis_y):
		var x=Art.Param.angle(axis_x) if is_instance_valid(axis_x) else axes.x
		var y=Art.Param.angle(axis_y) if is_instance_valid(axis_y) else axes.y
		if player.manual.x!=x or player.manual.y!=y:apply_axes()

