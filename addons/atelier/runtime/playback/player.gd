@tool
extends Node2D
# Sampled vector playback. No editor, source SVG, rig or motion graph required.
@export_storage var sequences:Dictionary={}
@export_storage var commands:Array=[]
@export var autoplay=""
@export var speed=1.0
@export var repeat=true
var clip=""
var time=0.0
var frame=-1
var playing=false
var draws=0

func _ready():
	set_process(false)
	if sequences.is_empty():return
	var first=autoplay if sequences.has(autoplay) else sequences.keys()[0]
	select(first)
	if not Engine.is_editor_hint() and autoplay!="":resume()

func select(id):
	if not sequences.has(id):return false
	clip=id
	pause()
	frame=-1
	return seek(0)

func play(id,start=0.0):
	if not select(id):return false
	seek(start)
	resume()
	return true

func pause():
	playing=false
	set_process(false)

func resume():
	playing=sequences.has(clip)
	set_process(playing)

func seek(seconds):
	if not sequences.has(clip) or not is_finite(seconds):return false
	var track=sequences[clip]
	time=clampf(seconds,0,track.duration)
	var next=roundi(time/track.duration*(track.frames.size()-1))
	if next!=frame:
		frame=next
		queue_redraw()
	return true

func set_parameter(percent):
	if not sequences.has(clip) or not is_finite(percent):return false
	pause()
	return seek(sequences[clip].duration*clampf(percent,0,100)*0.01)

func _process(dt):
	if not playing or speed==0:return
	var end=sequences[clip].duration
	var next=time+speed*dt
	if repeat:next=fposmod(next,end)
	elif next>=end or next<=0:pause()
	seek(next)

func _draw():
	if frame<0 or not sequences.has(clip):return
	draws+=1
	for id in sequences[clip].frames[frame]:
		var cmd=commands[id]
		draw_set_transform_matrix(cmd[1])
		match cmd[0]:
			0:draw_colored_polygon(cmd[2],cmd[3])
			1:draw_polyline(cmd[2],cmd[3],cmd[4],cmd[5])
			2:RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),cmd[4],cmd[2],cmd[3])
	draw_set_transform_matrix(Transform2D.IDENTITY)

