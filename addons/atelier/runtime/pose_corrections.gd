@tool
extends RefCounted

const Param=preload("parameter.gd")

# Each drawing owns sparse residuals per contour and stable point ID.
# A sample stores the source values in artist units (relative degrees for FK).
# Source IDs, not translated labels, indices or node paths, identify its axes.
static func readable(art,path,id):
	if not art.parameters.get(id,{}).get("tracks",{}).get(path,{}):return false
	var rule=art.effects.get("rules",{}).get(path,{}).get(id,{})
	if not rule.get("enabled",true) or rule.get("strength",100.0)<=0:return false
	return id==Param.MANUAL or is_instance_valid(art.sources.get(id))

static func position(art,id):
	var source=art.sources.get(id)
	return source.value if source is Param.Shared else art.values.get(id,0.0)

static func available(art,path,record):
	for id in record.axes:
		if not readable(art,path,id):return false
		var axis=record.axes[id]
		var source=art.sources.get(id)
		if axis.has("neutral"):
			if not source is Param.Shared or source.domain[1]!=axis.neutral:return false
			if axis.at<source.domain[0] or axis.at>source.domain[2]:return false
		elif source is Param.Shared:return false
	return not record.axes.is_empty()

static func strength(art,path,record):
	if not available(art,path,record):return 0.0
	var weight=1.0
	for id in record.axes:
		var axis=record.axes[id]
		var delta=position(art,id)-axis.at
		if absf(delta)<0.000001:continue
		var reach=(axis.left if delta<0.0 else axis.right)*record.radius
		if absf(delta)>=reach:return 0.0
		weight*=1.0-smoothstep(0.0,reach,absf(delta))
	return weight

# Compact, interpolating weights with the uncorrected pose as the background.
# An isolated sample has exactly its smoothstep influence. Overlapping samples
# approach their own stored offsets at their centres without adding twice.
static func weights(art,path):
	var records=art.pose_corrections.get(path,[])
	var result={}
	var total=1.0
	for i in records.size():
		var w=strength(art,path,records[i])
		if w<=0.0:continue
		if w>=1.0:return {i:1.0}
		result[i]=w/(1.0-w)
		total+=result[i]
	for i in result:result[i]/=total
	return result

static func field(art,path):
	var result={}
	var blend=weights(art,path)
	for index in blend:
		var points=art.pose_corrections[path][index].points
		var factor=blend[index]
		for id in points:
			if not result.has(id):result[id]=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
			for k in 3:result[id][k]+=points[id][k]*factor
	return result

static func displace(art,s,delta):
	var offsets=field(art,s.svg_id)
	if offsets.is_empty():return
	for i in mini(s.point_ids.size(),delta.size()):
		var entry=offsets.get(s.point_ids[i])
		if entry:delta[i]+=entry[0]

static func handles(art,s,curve):
	var offsets=field(art,s.svg_id)
	var result=curve
	for i in mini(s.point_ids.size(),curve.point_count):
		var entry=offsets.get(s.point_ids[i])
		if not entry or (entry[1]==Vector2.ZERO and entry[2]==Vector2.ZERO):continue
		if result==curve:result=curve.duplicate()
		result.set_point_in(i,curve.get_point_in(i)+entry[1])
		result.set_point_out(i,curve.get_point_out(i)+entry[2])
	return result
