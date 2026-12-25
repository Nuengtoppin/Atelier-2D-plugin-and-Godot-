extends SceneTree
# Builds an independent Atelier project from the imported artwork. Never overwrites a scene.
const Layer=preload("res://addons/atelier/runtime/layer.gd")
const Art=preload("res://addons/atelier/runtime/art.gd")
const Controller=preload("res://addons/atelier/runtime/motion/controller.gd")
var fig=Node2D.new()
var rows=[]

func put(parent,n,title):
	n.name=title
	parent.add_child(n)
	n.owner=fig
	if n is Layer:n.set_meta("artwork",true)
	return n

func art(parent,title,original,origin=Vector2.ZERO):
	var node=put(parent,Art.new(),title)
	var shapes=[]
	for piece in original:
		var s=piece.document.shapes[0].duplicate(true)
		s.matrix=Transform2D(0,-origin)*piece.global_transform*s.matrix
		s.svg_id=title+"_"+str(shapes.size())
		shapes.append(s)
	node.document={"shapes":shapes,"item_id":Resource.generate_scene_unique_id(),"source_id":"Mole"}
	return node

func row(kind,n,label,frames):
	var samples={}
	for k in frames:samples[k/24.0]=frames[k]
	rows.append({"kind":kind,"label":label,"path":fig.get_path_to(n),"keys":samples})

func _initialize():
	build.call_deferred()

func build():
	var dst="res://examples/Mole/Studio.tscn"
	if FileAccess.file_exists(dst):
		print("Demo already exists")
		fig.free()
		quit()
		return
	var model=load("res://tests/imported/Mole/Scene_01.tscn").instantiate()
	root.add_child(model)
	fig.set_meta("atelier_group",true)
	fig.name="Studio"
	var origin=Vector2(320,200)
	art(fig,"Знак",model.get_node("Знак").get_children())
	var sk=put(fig,Skeleton2D.new(),"Rig")
	var bone=put(sk,Bone2D.new(),"Наклон")
	bone.set_autocalculate_length_and_angle(false)
	bone.length=65
	bone.position=origin
	bone.rest=bone.transform
	bone.set_meta("atelier_bone_id","mole_neck")
	var body=put(fig,Layer.new(),"Голова")
	body.position=origin
	body.driver=bone
	art(body,"Мордочка",model.get_node("Крот/Мордочка").get_children(),origin)
	art(body,"Каска",model.get_node("Крот/Каска").get_children(),origin)
	var lamp=art(body,"Фонарь",[model.get_node("Фонарь/Lamp/Свет").get_child(0)],origin)
	var glasses=model.get_node("Очки/Glasses")
	var rims=glasses.get_node("Мостик").get_children()
	var open=[]
	var shut=[]
	for eye in glasses.get_node("Глаза").get_children():
		rims.append_array(eye.get_node("Оправа").get_children())
		open.append_array(eye.get_node("Зрачок").get_children().slice(0,3))
		shut.append(eye.get_node("Зрачок").get_child(3))
	art(body,"Очки",rims,origin)
	var eyes=put(body,Layer.new(),"Глаза")
	art(eyes,"Открыты",open,origin)
	var half=art(eyes,"Прикрыты",open,origin)
	half.scale.y=0.45
	art(eyes,"Закрыты",shut,origin)
	var stars=art(fig,"Искры",model.get_node("Искры").get_children().slice(0,4))
	var motion=put(fig,Controller.new(),"AtelierMotion")
	row("drawing",eyes,"Глаза",{0:"Открыты",16:"Прикрыты",18:"Закрыты",21:"Прикрыты",23:"Открыты"})
	row("rotation",bone,"Кость · Наклон",{0:0.0,12:-9.0,24:6.0,36:2.0,47:0.0})
	row("alpha",stars,"Искры · Альфа %",{0:100.0,15:15.0,26:100.0,38:40.0,47:100.0})
	row("color",lamp,"Фонарь · Цвет",{0:Color.WHITE,18:Color("ff9933"),32:Color.WHITE})
	row("event",fig,"Событие",{18:"blink",23:"open"})
	var sound=AudioStreamWAV.new()
	sound.format=AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate=22050
	var bytes=PackedByteArray()
	bytes.resize(7500)
	var rng=RandomNumberGenerator.new()
	rng.seed=46
	var smooth=0.0
	for i in 3750:
		smooth=lerpf(smooth,rng.randf_range(-1,1),0.32)
		bytes.encode_s16(2*i,roundi(19000*smooth*exp(-i/820.0)))
	sound.data=bytes
	row("audio",fig,"Щелчок",{18:sound})
	var s=lamp.document.shapes[0]
	var offsets=PackedVector2Array()
	for i in s.curve.point_count:offsets.append(s.curve.get_point_position(i)*0.29)
	lamp.parameters={"@manual":{"title":"Свет","tracks":{s.svg_id:{100:offsets}}}}
	lamp.set_meta(Controller.UID,"lamp")
	var track={"id":"lamp","kind":"manual","source":"time","label":"Свет","samples":{0.0:0.0,0.5:100.0,1.0:0.0,1.5:100.0,2.0:0.0}}
	motion.clips={"Studio":{"duration":2.0,"frames":48,"fps":24.0,"tracks":{"lamp/manual":track},"channels":rows}}
	motion.clips.Studio.actions={
		"tilt":{"links":["node:Rig/Наклон:rotation"],"start":0.5,"end":1.0,"lo":-9.0,"hi":6.0},
		"lamp":{"links":["track:lamp/manual","node:Голова/Фонарь:color","node:Искры:alpha"],"start":0.0,"end":0.5,"lo":0.0,"hi":100.0},
		"blink":{"links":["node:Голова/Глаза:drawing"],"start":0.625,"end":1.0,"lo":0.0,"hi":100.0}}
	motion.autoplay="Studio"
	var packed=PackedScene.new()
	assert(packed.pack(fig)==OK)
	assert(ResourceSaver.save(packed,dst)==OK)
	print("PASS native demo")
	fig.free()
	model.free()
	quit()
