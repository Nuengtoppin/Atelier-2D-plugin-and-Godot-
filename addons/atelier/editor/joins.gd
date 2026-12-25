@tool
extends VBoxContainer

const Art=preload("../runtime/art.gd")
const Heat=preload("../runtime/line_heat.gd")
var host
var art
var sources=OptionButton.new()
var guides=OptionButton.new()
var rules=OptionButton.new()
var flip=CheckBox.new()
var enabled=CheckBox.new()
var priority=SpinBox.new()
var travel=SpinBox.new()
var status=Label.new()
var nums=[]
var pick=Button.new()
var cursor=0
var consume_release=false

func row():
	var r=HBoxContainer.new()
	add_child(r)
	return r

func dropdown(r,p,w):
	p.fit_to_longest_item=false
	p.custom_minimum_size.x=w
	r.add_child(p)

func spin(r,p,text,limit):
	p.prefix=text
	p.max_value=limit
	p.custom_minimum_size.x=96
	r.add_child(p)
	p.value_changed.connect(func(_v):host.update_overlays())

func setup(plugin):
	host=plugin
	var a=row()
	dropdown(a,rules,190)
	dropdown(a,sources,174)
	dropdown(a,guides,194)
	enabled.text="Включён"
	a.add_child(enabled)
	flip.text="Развернуть"
	a.add_child(flip)
	var b=row()
	for text in ["От","До","Путь от","До"]:
		var p=SpinBox.new()
		spin(b,p,text,2)
		p.min_value=1
		nums.append(p)
	spin(b,priority,"Приоритет",100)
	spin(b,travel,"Ход %",100)
	var c=row()
	pick.text="Выбрать 4 точки"
	pick.toggle_mode=true
	pick.toggled.connect(func(_v):
		cursor=0
		host.update_overlays())
	c.add_child(pick)
	for pair in [["Сохранить стык",save],["Удалить стык",remove]]:
		var btn=Button.new()
		btn.text=pair[0]
		btn.pressed.connect(pair[1])
		c.add_child(btn)
	status.clip_text=true
	add_child(status)
	rules.item_selected.connect(choose)
	sources.item_selected.connect(func(_i):limits())
	guides.item_selected.connect(func(_i):limits())
	host.workspace.add_page(self,"Стыки")
	visibility_changed.connect(func():
		if is_visible_in_tree():
			host.workspace.stop()
			sync()
		else:
			pick.button_pressed=false
			consume_release=false
		host.update_overlays())

func close():
	host.workspace.pages.remove_child(self)
	queue_free()

func valid():
	if not is_instance_valid(art) or not art.is_inside_tree() or art.owner!=EditorInterface.get_edited_scene_root() or sources.selected<0 or guides.selected<0:return false
	var source=pair(0)
	var guide=pair(1)
	return source[0]==art and source[1] in art.document.get("shapes",[]) and source[1].closed and source[1].curve and source[1].point_ids.size()==source[1].curve.point_count and is_instance_valid(guide[0]) and guide[0].is_inside_tree() and guide[0].figure==art.figure and guide[1] in guide[0].document.get("shapes",[]) and guide[1].curve and guide[1].point_ids.size()==guide[1].curve.point_count

func writable():
	return is_instance_valid(art) and art.is_inside_tree() and art.owner==EditorInterface.get_edited_scene_root() and is_visible_in_tree() and art==host.chosen and not host.workspace.layers.protected(art) and host.workspace.layers.pose_lock_reason().is_empty()

func pair(i):
	return sources.get_item_metadata(sources.selected) if i==0 else guides.get_item_metadata(guides.selected)

func sync():
	if not is_visible_in_tree():return
	pick.button_pressed=false
	for p in [sources,guides,rules]:p.clear()
	art=host.chosen if host.chosen is Art else null
	if not art or not is_instance_valid(art.figure):
		status.text="Выберите замкнутый рисунок в дереве."
		return
	for node in art.figure.find_children("*","Node2D",true,false):
		if not node is Art or node.figure!=art.figure:continue
		for s in node.document.get("shapes",[]):
			if not s.curve or s.curve.point_count<2 or (node==art and not s.closed):continue
			var p=sources if node==art else guides
			p.add_item(("Форма · " if node==art else "Путь · ")+str(node.name)+" / "+s.svg_id)
			p.set_item_metadata(p.item_count-1,[node,s])
			p.set_item_tooltip(p.item_count-1,str(art.figure.get_path_to(node)))
	rules.add_item("+ Новый стык")
	for r in art.seam_rules:rules.add_item(str(rules.item_count)+" · "+r.source+" → "+r.shape)
	choose(0)

func limits():
	if not valid():return
	for i in 4:
		nums[i].max_value=Heat.count(pair(i/2)[1])+1
		nums[i].value=1 if i%2==0 else nums[i].max_value
	nums[1].value=2
	cursor=0
	host.update_overlays()

func choose(idx):
	pick.button_pressed=false
	if not valid():
		status.text="Нужны замкнутая форма и второй рисунок с направляющей."
		return
	enabled.button_pressed=true
	priority.value=50
	travel.value=50
	flip.button_pressed=false
	if idx==0:
		limits()
		status.text="Сначала начало и конец участка формы, затем начало и конец пути. Одинаковые номера формы дают точечный шов."
		return
	var r=art.seam_rules[idx-1]
	var g=art.seam_guides[idx-1] if idx<=art.seam_guides.size() else null
	for p in [sources,guides]:
		p.select(-1)
		for j in p.item_count:
			var item=p.get_item_metadata(j)
			if (p==sources and item[1].svg_id==r.source) or (p==guides and item[0]==g and item[1].svg_id==r.shape):p.select(j)
	if not valid():
		status.text="Направляющая потеряна. Удалите стык или выберите путь."
		return
	limits()
	var s=pair(0)[1]
	var t=pair(1)[1]
	nums[0].value=s.point_ids.find(r.a)+1
	nums[1].value=nums[1].max_value if r.end_wrap else s.point_ids.find(r.b)+1
	nums[2].value=t.point_ids.find(r.c)+1
	nums[3].value=nums[3].max_value if r.guide_wrap else t.point_ids.find(r.d)+1
	priority.value=r.priority
	travel.value=r.travel*100
	flip.button_pressed=r.reverse
	enabled.button_pressed=r.enabled
	art.contour(s)
	status.text=art.seam_warning if art.seam_warning!="" else "Общая граница после Warp. При пересечении участков выигрывает больший приоритет."

func save():
	if not writable() or not valid():return
	var s=pair(0)[1]
	var t=pair(1)[1]
	var guide=pair(1)[0]
	if guide.has_meta(Art.JOIN_ID):
		var tag=guide.get_meta(Art.JOIN_ID)
		var duplicates=art.figure.find_children("*","Node2D",true,false).filter(func(n):return n is Art and n.figure==art.figure and n.get_meta(Art.JOIN_ID,null)==tag)
		if duplicates.size()!=1:
			status.text="Идентификатор направляющей дублируется. Удалите повреждённую связь или выберите другую."
			return
	var a=int(nums[0].value)-1
	var b=int(nums[1].value)-1
	var c=int(nums[2].value)-1
	var d=int(nums[3].value)-1
	if a>b or c>=d or a==Heat.count(s) or (a==0 and b==Heat.count(s)):
		status.text="Укажите участок по порядку узлов. Для встречного направления включите «Развернуть»."
		return
	var next=art.seam_rules.duplicate(true)
	var nodes=art.seam_guides.duplicate()
	var rule={"source":s.svg_id,"shape":t.svg_id,"a":s.point_ids[a],"b":s.point_ids[b%s.point_ids.size()],
		"c":t.point_ids[c],"d":t.point_ids[d%t.point_ids.size()],"end_wrap":s.closed and b==Heat.count(s),
		"guide_wrap":t.closed and d==Heat.count(t),"enabled":enabled.button_pressed,"priority":priority.value,
		"travel":travel.value/100.0,"reverse":flip.button_pressed}
	var idx=rules.selected-1
	if idx<0:
		idx=next.size()
		next.append(rule)
		nodes.append(pair(1)[0])
	else:
		next[idx]=rule
		nodes[idx]=pair(1)[0]
	if not commit(next,nodes):return
	rules.select(idx+1)
	choose(idx+1)

func remove():
	if not writable() or rules.selected<1:return
	var next=art.seam_rules.duplicate(true)
	var nodes=art.seam_guides.duplicate()
	next.remove_at(rules.selected-1)
	nodes.remove_at(rules.selected-1)
	commit(next,nodes)

func commit(next,nodes):
	if not writable() or next.size()!=nodes.size():return false
	if nodes.any(func(n):return is_instance_valid(n) and (not n is Art or n==art or n.figure!=art.figure or n.owner!=EditorInterface.get_edited_scene_root() or host.workspace.layers.protected(n))):return false
	var h=host.get_undo_redo()
	h.create_action("Стыки контура",UndoRedo.MERGE_DISABLE,art)
	var ids={}
	for i in nodes.size():
		var node=nodes[i]
		if not is_instance_valid(node):continue
		if not ids.has(node):
			if node.has_meta(Art.JOIN_ID):ids[node]=node.get_meta(Art.JOIN_ID)
			else:
				ids[node]=Resource.generate_scene_unique_id()
				h.add_do_method(node,"set_meta",Art.JOIN_ID,ids[node])
				h.add_undo_method(node,"remove_meta",Art.JOIN_ID)
		next[i].guide_id=ids[node]
	for p in [["seam_rules",next]]:
		h.add_do_property(art,p[0],p[1])
		h.add_undo_property(art,p[0],art.get(p[0]))
	h.commit_action()
	sync()
	return true

func points(side):
	var item=pair(side)
	var marks=[]
	var path=item[0].get_viewport_transform()*item[0].global_transform*item[1].matrix*item[0].free_contour(item[1],marks)
	var result={}
	for i in marks.size():
		if absf(marks[i]-roundf(marks[i]))<0.00001:result[roundi(marks[i])]=path[i]
	return result

func draw(overlay):
	if not is_visible_in_tree() or not valid():return
	for side in 2:
		var pts=points(side)
		for i in pts:
			var color=Color("50d9de") if side==0 else Color("fdb95d")
			var chosen=i+1 in [nums[2*side].value,nums[2*side+1].value]
			overlay.draw_circle(pts[i],6 if chosen else 3,color)
			var label=Vector2(9,-9) if side==0 else Vector2(-19,18)
			if i and pts.has(0) and pts[i]==pts[0]:label.x+=18
			overlay.draw_string_outline(get_theme_default_font(),pts[i]+label,str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,13,4,Color("192739"))
			overlay.draw_string(get_theme_default_font(),pts[i]+label,str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)

func input(e):
	if consume_release and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
		consume_release=false
		return true
	if not writable() or not valid() or not pick.button_pressed:return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		pick.button_pressed=false
		return true
	if not e is InputEventMouseButton or e.button_index!=1:return false
	if e.pressed:
		var pts=points(cursor/2)
		var best=16.0
		var idx=-1
		for i in pts:
			var dist=pts[i].distance_to(e.position)
			if dist<best or (dist==best and cursor%2 and nums[cursor-1].value>1):
				best=dist
				idx=i
		if idx>=0:
			nums[cursor].value=idx+1
			cursor+=1
			if cursor==4:
				consume_release=true
				pick.button_pressed=false
				status.text="Проверьте направление и нажмите «Сохранить стык»."
			else:status.text=["","Конец формы","Начало направляющей","Конец направляющей"][cursor]
	return true

