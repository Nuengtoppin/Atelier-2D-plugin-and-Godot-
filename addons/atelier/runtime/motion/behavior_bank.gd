@tool
extends RefCounted
const Preset=preload("behavior_preset.gd")
const Bank=preload("motor_bank.gd")

var slots: Dictionary = {}
var errors: PackedStringArray = []

## Settings are read-only. Only clocks and RNGs belong to each Actor.
func add(spec, targets: Array, claims: Array, seed_offset: int):
	var rng=RandomNumberGenerator.new()
	rng.seed=spec.seed+seed_offset
	slots[spec.id]={
		"preset":spec,"targets":targets,"claims":claims,"rng":rng,
		"state":"idle","left":0.0,"cooldown":0.0,"phase":0.0,
	}

func start(id: String) -> bool:
	var item=slots.get(id)
	if item==null or item.cooldown>0:
		return false
	item.state="play"
	item.left=period(item)
	item.phase=0.0
	return true

func release(id: String) -> bool:
	var item=slots.get(id)
	if item==null or item.state=="idle":
		return false
	item.state="idle"
	item.cooldown=item.preset.cooldown
	return true

func trigger(event: String) -> bool:
	var any_started=false
	for id in slots:
		var preset=slots[id].preset
		if preset.trigger==Preset.Trigger.EVENT and preset.event==event:
			if start(id):
				any_started=true
	return any_started

func period(item: Dictionary) -> float:
	var spec=item.preset
	return spec.duration/spec.rate * (2.0 if spec.playback==Preset.Playback.SWING else 1.0)

func step(dt: float) -> Array:
	var finished=[]
	for item in slots.values():
		item.cooldown=maxf(0,item.cooldown-dt)
		if item.state not in ["play","wait"]:
			continue
		var spec=item.preset
		var time=maxf(0,dt)
		var after_end=-1.0
		# Preserve phase through frame boundaries and waits, including overshoot.
		# Bound work if the application resumes after a very large delta.
		for edge in 1024:
			if time<item.left:
				item.left-=time
				break
			time-=item.left
			if item.state=="wait":
				item.state="play"
				item.left=period(item)
			elif spec.playback==Preset.Playback.ONCE or (spec.playback==Preset.Playback.SWING and spec.trigger!=Preset.Trigger.AUTO):
				item.state="hold" if spec.finish==Preset.Finish.HOLD else "idle"
				item.phase=0.0 if spec.playback==Preset.Playback.SWING else 1.0
				item.cooldown=maxf(0,spec.cooldown-time)
				after_end=time
				break
			else:
				item.state="wait"
				after_end=time
				item.left=maxf(spec.cooldown,item.rng.randf_range(spec.interval.x,spec.interval.y))
		if item.state=="play":
			var u=clampf(1.0-item.left/period(item),0.0,1.0)
			item.phase=1.0-absf(2.0*u-1.0) if spec.playback==Preset.Playback.SWING else u
		elif after_end>=0 and item.state!="hold" and after_end<spec.release_seconds:
			finished.append([item,after_end])
	return finished

func fraction(item: Dictionary) -> float:
	var spec=item.preset
	return fraction_at(spec,item.phase)

func fraction_at(spec, phase: float) -> float:
	return Bank.sample({"low":0.0,"high":1.0,"curve":spec.transition,"path":spec.curve},phase)
