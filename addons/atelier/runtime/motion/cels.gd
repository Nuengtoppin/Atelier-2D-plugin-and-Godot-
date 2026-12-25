@tool
extends RefCounted

# A key owns a range of frames. No node is allocated for a held or empty frame.
static func index_at(clip,seconds):
	return clampi(floori(seconds*clip.fps+0.00001),0,clip.frames-1)

static func at(keys,frame):
	var lo=0
	var hi=keys.size()
	while lo<hi:
		var mid=(lo+hi)>>1
		if keys[mid].at<=frame:lo=mid+1
		else:hi=mid
	if lo==0:return {}
	var k=keys[lo-1]
	return k if frame<k.at+k.span else {}

static func set_frame(root,clip,time):
	if not clip.has("cels"):return
	var frame=index_at(clip,time)
	var active={}
	for row in clip.cels:
		var k=at(row["keys"],frame)
		if k:active[k.slot]=frame-k.at
	show_children(root,active)

static func show_children(parent,active):
	for n in parent.get_children():
		if not n is Node2D:continue
		if n.has_meta("animate_index"):
			show_children(n,active)
			continue
		if not n.has_meta("animate_slot"):continue
		var slot=n.get_meta("animate_slot")
		var on=active.has(slot)
		if n.visible!=on:n.visible=on
		if not on or not n.has_meta("animate_play"):continue
		var play=n.get_meta("animate_play")
		var sub=n.get_node_or_null("AtelierMotion")
		if not sub or not sub.clips.has("Timeline"):continue
		# Independent clips own a runtime clock. Editor scrubbing is deterministic.
		if play.kind=="movie clip" and not Engine.is_editor_hint():continue
		var inner=sub.clips.Timeline
		var x=play.first+active[slot]
		if play.mode=="single frame" or play.kind=="button":x=play.first
		elif play.mode=="loop":x=posmod(x,inner.frames)
		sub.seek("Timeline",clampi(x,0,inner.frames-1)/inner.fps)
