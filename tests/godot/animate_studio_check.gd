extends SceneTree
var events=[]
func _initialize():
	run.call_deferred()

func run():
	verify_properties()
	var fig=load("res://examples/Mole/Studio.tscn").instantiate()
	root.add_child(fig)
	var m=fig.get_node("AtelierMotion")
	m.marker_reached.connect(func(label):events.append(label))
	var eyes=fig.get_node("Голова/Глаза")
	assert(m.player and m.channels.bindings.size()==6)
	m.seek("Studio",0.5)
	assert(is_equal_approx(fig.get_node("Rig/Наклон").rotation_degrees,-9.0))
	assert(fig.get_node("Голова/Фонарь").driven.manual==100)
	assert(eyes.get_child(0).modulate.a==1 and eyes.get_child(2).modulate.a==0)
	m.play_clip("Studio")
	m._process(0.26)
	assert(eyes.get_child(2).modulate.a==1 and eyes.get_child(0).modulate.a==0)
	assert(events==["blink"] and m.channels.speakers[5][0].playing)
	m.pause()
	assert(not m.channels.speakers[5][0].playing)
	m.seek("Studio",1.01)
	assert(events==["blink"] and eyes.get_child(0).modulate.a==1)
	m.stop()
	assert(fig.get_node("Rig/Наклон").rotation==0 and fig.get_node("Искры").modulate.a==1)
	assert(eyes.get_child(0).modulate.a==1 and eyes.get_child(2).modulate.a==1)
	print("PASS Studio clock, shape, bone, drawing, events, audio transport, stop")
	fig.free()
	await create_timer(0.25).timeout
	quit()

func verify_properties():
	var n=Node2D.new()
	var l=Node2D.new()
	l.name="Test"
	n.add_child(l)
	var s=preload("res://addons/atelier/runtime/shared_parameter.gd").new()
	s.name="Shared"
	n.add_child(s)
	var c=preload("res://addons/atelier/runtime/motion/controller.gd").new()
	n.add_child(c)
	var rows=[]
	for k in ["x","y","sx","sy","visible","parameter"]:
		var keys={0.0:1.0,1.0:3.0}
		if k=="visible":keys={0.0:false,1.0:true}
		rows.append({"kind":k,"path":NodePath("Shared" if k=="parameter" else "Test"),"keys":keys,"label":k})
	c.clips={"Test":{"duration":2.0,"tracks":{},"channels":rows}}
	root.add_child(n)
	c.seek("Test",0.5)
	assert(l.position==Vector2(2,2) and l.scale==Vector2(2,2) and l.modulate.a==0 and s.value==2)
	c.seek("Test",1.25)
	assert(l.modulate.a==1 and s.value==3)
	c.stop()
	assert(l.transform.is_equal_approx(Transform2D.IDENTITY) and s.value==0)
	n.free()
	print("PASS transform, visibility, shared parameter, reset")
