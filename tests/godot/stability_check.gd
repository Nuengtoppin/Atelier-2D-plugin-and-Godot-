extends SceneTree

var failures=0
func _initialize():
	run.call_deferred()

func verify(ok,label):
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+label)

func run():
	var source=load("res://examples/Mole/Studio.tscn")
	var fig=source.instantiate()
	root.add_child(fig)
	var ctrl=fig.get_node("AtelierMotion")
	var head=fig.get_node("Rig/Наклон")
	var eyes=fig.get_node("Голова/Глаза")
	var closed=eyes.get_node("Закрыты")
	var origin=head.position
	var shift=origin+Vector2(7,-13)
	head.modulate=Color(0.6,0.3,0.2,0.38)
	head.position=shift
	ctrl.seek("Studio",0.5)
	verify(is_equal_approx(head.modulate.a,0.38),"rotation keeps external alpha during seek")
	ctrl.stop()
	verify(head.position.is_equal_approx(shift) and is_zero_approx(head.rotation),"stop keeps external translation and resets rotation")
	verify(head.modulate.is_equal_approx(Color(0.6,0.3,0.2,0.38)),"stop keeps external tint")
	ctrl.seek("Studio",0.1)
	closed.name="Сон"
	verify(ctrl.set_parameter("blink",50) and closed.modulate.a==1,"renamed drawing works during playback")
	ctrl.stop()
	eyes.name="Веки"
	fig.get_node("Голова").name="Head"
	fig.get_node("Rig").name="Bones"
	ctrl.open("Studio")
	verify(ctrl.message=="" and ctrl.set_parameter("blink",50) and closed.modulate.a==1 and ctrl.set_parameter("tilt",4.0) and is_equal_approx(head.rotation_degrees,4.0),"renamed ancestors preserve action paths on reopen")
	ctrl.stop()
	var packed=PackedScene.new()
	assert(packed.pack(fig)==OK)
	var copy=packed.instantiate()
	root.add_child(copy)
	var motor=copy.get_node("AtelierMotion")
	verify(motor.message=="" and motor.set_parameter("blink",50) and copy.get_node("Head/Веки/Сон").modulate.a==1,"PackedScene reload preserves renamed variant")
	copy.free()
	var other=source.instantiate()
	root.add_child(other)
	verify(other.get_node("AtelierMotion").message=="" and other.get_node("AtelierMotion").set_parameter("blink",50) and other.get_node("Голова/Глаза/Закрыты").modulate.a==1,"other instance unchanged")
	other.free()
	fig.free()
	var owner=Node2D.new()
	var n=Node2D.new()
	n.name="Target"
	n.modulate.a=0.6
	owner.add_child(n)
	var c=preload("res://addons/atelier/runtime/motion/controller.gd").new()
	owner.add_child(c)
	var rows=[]
	for k in ["x","color","visible"]:
		var keys={0.0:9.0}
		if k=="color":keys={0.0:Color.RED}
		if k=="visible":keys={0.0:true,0.5:false,1.0:true}
		rows.append({"kind":k,"path":NodePath("Target"),"label":k,"keys":keys})
	c.clips={"Test":{"duration":2.0,"tracks":{},"channels":rows}}
	root.add_child(owner)
	c.seek("Test",0.0)
	n.position.y=7
	n.modulate.a=0.4
	c.seek("Test",0.5)
	verify(n.modulate.a==0,"visibility masks target")
	c.seek("Test",1.0)
	verify(is_equal_approx(n.modulate.a,0.4),"visibility restores alpha from before masking")
	c.stop()
	verify(n.position==Vector2(0,7) and n.modulate.is_equal_approx(Color(1,1,1,0.4)),"x and color restore only authored components")
	owner.free()
	quit(1 if failures else 0)
