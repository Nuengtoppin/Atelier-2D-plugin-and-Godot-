@tool
extends RefCounted

# Layout is local to the editor and keyed by scene and Figure. All cards are
# direct canvas children, so camera transforms never affect drag coordinates.
signal dropped
signal scrolled
var cards={}
var layout={}
var moving=""
var grip=Vector2.ZERO
var origin=Vector2.ZERO
var sc=1.0
var right=0.0
var left=0.0
var right_span=0.0
var left_span=0.0
var left_scroll=VScrollBar.new()
var scroll=VScrollBar.new()
var wheels={}
# Temporary one-column projection when both lanes cannot fit their controls.
# The stored left/right memberships are kept for the next wider viewport.
var combined=false
# All coordinates remain canvas-local; the live drawable bounds exclude the ruler strips.
var viewport:=Rect2()
var marker=ColorRect.new()

func setup(canvas):
	for bar in [scroll,left_scroll]:
		canvas.add_child(bar)
		bar.hide()
		bar.mouse_force_pass_scroll_events=false
		bar.value_changed.connect(func(_v):scrolled.emit())
	canvas.add_child(marker)
	marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	marker.color=Color("69dfc4")
	marker.z_index=3
	marker.hide()

func close():
	if is_instance_valid(left_scroll):left_scroll.queue_free()
	if is_instance_valid(scroll):scroll.queue_free()
	if is_instance_valid(marker):marker.queue_free()

func cancel(restore=true):
	if is_instance_valid(cards.get(moving)):
		cards[moving].z_index=0
		if restore:cards[moving].position=origin
	moving=""
	marker.hide()

func title_input(e,id,handle):
	if not e is InputEventMouse or not cards.has(id):return
	var card=cards[id]
	var at=e.position+handle.global_position-card.get_parent().global_position
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			cancel()
			card.get_parent().grab_focus()
			moving=id
			origin=card.position
			grip=at-origin
			card.z_index=2
		elif moving==id:
			cancel(false)
			if origin.distance_to(card.position)<3*sc:
				card.position=origin
				return
			var side=snap_side(card)
			var keep_left=combined and layout.left.has(id)
			layout.left.erase(id)
			if side!="":
				if side=="left" or keep_left:layout.left.append(id)
				layout.loose.erase(id)
				layout.stack.erase(id)
				var before=next_card(card)
				if before=="":layout.stack.append(id)
				else:layout.stack.insert(layout.stack.find(before),id)
			else:
				layout.loose[id]=card.position/sc
			dropped.emit()
	elif e is InputEventMouseMotion and moving==id:
		if not (e.button_mask&MOUSE_BUTTON_MASK_LEFT):
			cancel()
			return
		var limit=viewport.end-card.size-Vector2(0,roundf(12*sc))
		card.position=(at-grip).round().clamp(viewport.position,limit.max(viewport.position))
		var side=snap_side(card)
		marker.visible=side!=""
		if marker.visible:
			var before=next_card(card)
			var y=viewport.position.y+12*sc
			for other in layout.stack:
				if uses_left(other)!=(side=="left"):continue
				if not cards.has(other) or layout.loose.has(other) or cards[other]==card:continue
				if other==before:
					y=cards[other].position.y
					break
				y=cards[other].get_rect().end.y+8*sc
			marker.size=Vector2(card.size.x,3*sc).min(viewport.size)
			marker.position=Vector2(left if side=="left" else right-card.size.x,y-5*sc).clamp(viewport.position,(viewport.end-marker.size).max(viewport.position))

func uses_left(id):
	return not combined and layout.left.has(id)

func snap_side(card):
	var l=card.position.x-left
	var r=right-card.get_rect().end.x
	# The inner card of an XY pair is still in the dock column. Reordering it
	# vertically must not detach it merely because its outer edge is not at
	# the rail. Recognize the opposite slot edge using the current column span.
	if not card is PanelContainer:
		if left_span>card.size.x:l=minf(l,absf(card.get_rect().end.x-(left+left_span)))
		if right_span>card.size.x:r=minf(r,absf(card.position.x-(right-right_span)))
	if combined:return "right" if r<=30*sc else ""
	if minf(l,r)>30*sc:return ""
	return "left" if l<r else "right"

func next_card(card):
	var on_left=snap_side(card)=="left"
	for id in layout.stack:
		if uses_left(id)!=on_left:continue
		if not cards.has(id) or layout.loose.has(id) or cards[id]==card:continue
		var row=cards[id].get_rect()
		if card.position.y+grip.y<row.get_center().y:return id
		# A slider dropped just below a paired row splits the two XY cards.
		if card is PanelContainer and id.begins_with("xy:") and card.position.y+grip.y<row.end.y+32*sc:
			var previous=layout.stack.find(id)-1
			if previous>=0:
				var peer=cards.get(layout.stack[previous])
				if peer and peer!=card and peer.position.y==row.position.y:return id
	return ""

func wheel(event,card):
	var id=cards.find_key(card)
	if id==null:return
	if not event is InputEventMouseButton or not event.pressed or moving!="" or layout.loose.has(id):return
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:return
	var bar=left_scroll if uses_left(id) else scroll
	if not bar.visible:return
	var direction=1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
	var old=wheels.get(bar,{})
	var start=bar.value
	if old and old.tween.is_running():
		start=old.target
		old.tween.kill()
	var target=clampf(start+direction*48*sc*event.factor,0,bar.max_value-bar.page)
	var tween=bar.create_tween()
	wheels[bar]={"target":target,"tween":tween}
	tween.tween_property(bar,"value",target,0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar.get_viewport().set_input_as_handled()

func arrange(drawable:Rect2,data,active,factor,pad):
	viewport=drawable
	var canvas=drawable.size
	if moving!="" and active.get(moving)!=cards.get(moving):cancel()
	if not is_same(data,layout):
		for item in wheels.values():item.tween.kill()
		wheels.clear()
		for bar in [scroll,left_scroll]:bar.set_value_no_signal(0)
	if not data.has("left"):data.left=[]
	cards=active
	layout=data
	sc=factor
	if not data.has("stack"):
		data.stack=[]
		data.loose={}
		# Original clip pins used unscaled canvas coordinates.
		for id in data.positions:data.loose["xy:"+id]=data.positions[id]
	var inset=roundf(12*sc)
	var gap=roundf(8*sc)
	var occupied=[]
	if pad.has_area():occupied.append(pad)
	for id in cards:
		if not data.stack.has(id):data.stack.append(id)
		var card=cards[id]
		var callback=wheel.bind(card)
		if not card.gui_input.is_connected(callback):card.gui_input.connect(callback)
		var opacity=data.get("opacity",100)/100.0
		if card.get_meta("atelier_frame_opacity",-1.0)==opacity:continue
		card.set_meta("atelier_frame_opacity",opacity)
		if card is PanelContainer:
			set_opacity(card.get_theme_stylebox("panel"),opacity)
		else:
			set_opacity(card.panel,opacity)
			set_opacity(card.well,opacity,1.0)
			card.queue_redraw()
	var lanes=[[],[]]
	for id in data.stack:
		if cards.has(id) and not data.loose.has(id):lanes[int(data.left.has(id))].append(id)
	var split=not lanes[0].is_empty() and not lanes[1].is_empty()
	# Native slider controls have a hard minimum width. Two equal half lanes
	# used to overlap when the canvas narrowed (e.g. portrait editor + docks).
	# Fit unequal widths if possible, otherwise use one scrollable lane.
	var minimum=[0.0,0.0]
	for i in 2:
		var bar=left_scroll if i else scroll
		for id in lanes[i]:
			var card=cards[id]
			var card_min=card.get_combined_minimum_size().x if card is PanelContainer else minf(card.size.x,ceilf(card.CARD.x*0.58)+8)
			minimum[i]=maxf(minimum[i],card_min)
		minimum[i]+=maxf(inset,bar.get_combined_minimum_size().x+roundf(4*sc))
	var next_combined=split and minimum[0]+minimum[1]+gap>canvas.x
	if next_combined!=combined:
		for item in wheels.values():item.tween.kill()
		wheels.clear()
		for bar in [scroll,left_scroll]:bar.set_value_no_signal(0)
	combined=next_combined
	if combined:
		lanes=[data.stack.filter(func(id):return cards.has(id) and not data.loose.has(id)),[]]
		split=false
	var left_width=floorf((canvas.x-gap)/2)
	if split:left_width=clampf(left_width,minimum[1],canvas.x-gap-minimum[0])
	var safe=drawable.end-Vector2(0,inset)
	for i in 2:
		var bar=left_scroll if i else scroll
		var area=Rect2(drawable.position+Vector2(0,inset),(canvas-Vector2(0,2*inset)).max(Vector2.ZERO))
		if split:
			area.size.x=left_width if i else area.size.x-gap-left_width
			if not i:area.position.x=drawable.end.x-area.size.x
		var height=-gap
		var width=0.0
		var rail=maxf(inset,bar.get_combined_minimum_size().x+roundf(4*sc))
		# Reserve the scroll gutter before packing. Introducing another row
		# must not shift sliders or change the wrapping threshold.
		var rows=[]
		for id in lanes[i]:
			var size=cards[id].size
			if id.begins_with("xy:") and rows and rows[-1].ids.size()==1 and rows[-1].ids[0].begins_with("xy:") and rows[-1].width+gap+size.x<=area.size.x-rail:
				var previous=rows[-1]
				previous.ids.append(id)
				previous.width+=gap+size.x
				previous.height=maxf(previous.height,size.y)
			else:
				rows.append({"ids":[id],"width":size.x,"height":size.y})
		for row in rows:
			height+=row.height+gap
			width=maxf(width,row.width)
		var edge=area.position.x if i else area.end.x-minf(area.size.x,width+rail)
		if height>0 and area.has_area() and pad.has_area() and Rect2(edge,area.position.y,width+rail,minf(height,area.size.y)).intersects(pad):
			var room=area.end.x-pad.end.x if i else pad.position.x-area.position.x
			if room>=width+rail+gap:
				if i:area.position.x=pad.end.x+gap
				area.size.x=room-gap
			else:
				area.position.y=pad.end.y+gap
				area.size.y=safe.y-area.position.y
		bar.visible=height>area.size.y and area.size.y>0
		if bar.visible:
			bar.size=Vector2(bar.get_combined_minimum_size().x,area.size.y)
			bar.position=Vector2(area.position.x if i else area.end.x-bar.size.x,area.position.y)
			bar.set_block_signals(true)
			bar.max_value=height
			bar.page=area.size.y
			bar.set_block_signals(false)
			occupied.append(bar.get_rect())
		elif width+rail>area.size.x:rail=0
		if i:
			left=area.position.x+rail
			left_span=minf(width,maxf(0,area.size.x-rail))
		else:
			right=area.end.x-rail
			right_span=minf(width,maxf(0,area.size.x-rail))
		var y=area.position.y-(bar.value if bar.visible else 0.0)
		for row in rows:
			var x=left if i else right-row.width
			for id in row.ids:
				var card=cards[id]
				if moving!=id:
					if card is PanelContainer:
						var available=maxf(0,area.size.x-rail)
						card.size.x=minf(card.size.x,available)
						if card.get_combined_minimum_size().x>available:card.hide()
					elif card.size.x>area.size.x-rail or card.size.y>area.size.y:
						if not card.fit_card(Vector2(area.size.x-rail,area.size.y),sc):card.hide()
					card.position=Vector2(x if row.ids.size()==2 else (left if i else right-card.size.x),y).round()
					var rect=card.get_rect()
					# Direct canvas children have no lane clip mask. Never leave a partial
					# control over the ruler or outside the drawable/hit-test bounds.
					if not drawable.encloses(rect) or rect.end.y>safe.y or rect.end.y<=area.position.y or rect.intersects(pad):card.hide()
					if card.visible:occupied.append(rect)
				x+=card.size.x+gap
			y+=row.height+gap
	for id in data.stack:
		if not cards.has(id) or not data.loose.has(id):continue
		var card=cards[id]
		if moving!=id:
			if not place_free(card,safe,sc,data.loose[id],occupied,drawable.position):card.hide()
		occupied.append(Rect2(data.loose[id]*sc,card.size) if moving==id else card.get_rect())
	# If the viewport shrinks while a title is held, clamp the unsaved drag too.
	if is_instance_valid(cards.get(moving)):
		var card=cards[moving]
		card.position=card.position.clamp(drawable.position,(safe-card.size).max(drawable.position))

static func set_opacity(style:StyleBoxFlat,alpha:float,background:float=249.0/255.0):
	style.bg_color.a=background*alpha
	style.border_color.a=alpha
	style.shadow_color.a=72.0/255.0*alpha

static func place_free(card,canvas,scale_factor,saved,obstacles,minimum:=Vector2.ZERO):
	var size=card.size
	var limit=(canvas-size).floor()
	if limit.x<minimum.x or limit.y<minimum.y:return false
	var inset=Vector2.ONE*roundf(12*scale_factor)
	var preferred=saved*scale_factor if saved is Vector2 else minimum+inset
	preferred=preferred.round().clamp(minimum,limit)
	var gap=ceilf(8*scale_factor)
	var blocked=[]
	for rect in obstacles:blocked.append(rect.grow(gap))
	if vacant(size,preferred,blocked):
		card.position=preferred
		return true
	# Try the edges of occupied cards in both directions. Keep authored
	# positions on resize, and prefer the nearest available slot on screen.
	var xs=[preferred.x,minimum.x,limit.x]
	var ys=[preferred.y,minimum.y,limit.y]
	for rect in blocked:
		xs.append(ceilf(rect.end.x))
		xs.append(floorf(rect.position.x-size.x))
		ys.append(ceilf(rect.end.y))
		ys.append(floorf(rect.position.y-size.y))
	var best=INF
	for x in xs:
		if x<minimum.x or x>limit.x:continue
		for y in ys:
			if y<minimum.y or y>limit.y:continue
			var at=Vector2(x,y)
			var score=at.distance_squared_to(preferred)
			if score<best and vacant(size,at,blocked):
				card.position=at
				best=score
	return best<INF

static func vacant(size,at,blocked):
	var box=Rect2(at,size)
	for rect in blocked:
		if rect.intersects(box):return false
	return true
