@tool
extends RefCounted
## Baseline transaction, not a live brush. Never touch height/color maps.
const MAX_CELLS:=4096
const PAINT_MASK:int=(31<<27)|(31<<22)|(255<<14)|1
const UINT32_MAX:int=4294967295
const TYPE_CONTROL:=1

static func plan(node: Node3D, points: Array[Vector2i], slot: int) -> Dictionary:
	var changes: Dictionary={}
	if not is_instance_valid(node) or points.size()>MAX_CELLS:
		return {}
	var data: Object=node.get("data")
	var assets: Object=node.get("assets")
	var spacing:=float(node.get("vertex_spacing"))
	if data==null or assets==null or spacing<=0.0 or slot<0 or slot>=mini(6,int(assets.call("get_texture_count"))):
		return {}
	for key in points:
		var p:=Vector3(key.x*spacing,0,key.y*spacing)
		if int(data.call("get_region_idp",p))<0:
			continue
		var before:=int(data.call("get_control",p))
		if before==UINT32_MAX or (before&4)!=0:
			continue
		var after: int=(before & ~PAINT_MASK)|(slot<<27)|(slot<<22)
		if before!=after:
			changes[key]=[before,after]
	return changes

# Explicit material pair and 8-bit blend; does not change ordinary solid painting.
static func plan_blend(node: Node3D, points: Array[Vector2i], base_slot: int, overlay_slot: int, blend: int) -> Dictionary:
	if not is_instance_valid(node) or points.size()>MAX_CELLS or blend<0 or blend>255 or base_slot==overlay_slot:
		return {}
	var assets: Object=node.get("assets")
	var data: Object=node.get("data")
	var spacing:=float(node.get("vertex_spacing"))
	if assets==null or data==null or spacing<=0.0:
		return {}
	var count:=mini(6,int(assets.call("get_texture_count")))
	if base_slot<0 or overlay_slot<0 or base_slot>=count or overlay_slot>=count:
		return {}
	var changes: Dictionary={}
	for key: Vector2i in points:
		var pos:=Vector3(key.x*spacing,0,key.y*spacing)
		if int(data.call("get_region_idp",pos))<0:
			continue
		var before:=int(data.call("get_control",pos))
		if before==UINT32_MAX or (before&4)!=0:
			continue
		var after: int=(before & ~PAINT_MASK)|(base_slot<<27)|(overlay_slot<<22)|(blend<<14)
		if after!=before:
			changes[key]=[before,after]
	return changes

static func apply(node: Node3D, changes: Dictionary, reverse: bool=false) -> bool:
	if not is_instance_valid(node) or changes.is_empty() or changes.size()>MAX_CELLS:
		return false
	var data: Object=node.get("data")
	var spacing:=float(node.get("vertex_spacing"))
	if data==null or spacing<=0.0:
		return false
	var from:=1 if reverse else 0
	var to:=0 if reverse else 1
	# Validate ALL expected words before mutating any region.
	for key: Vector2i in changes:
		var p:=Vector3(key.x*spacing,0,key.y*spacing)
		var words: Array=changes[key]
		if words.size()!=2 or ((int(words[0])^int(words[1])) & ~PAINT_MASK)!=0 or int(data.call("get_region_idp",p))<0 or int(data.call("get_control",p))!=int(words[from]):
			return false
	var written: Array[Vector2i]=[]
	for key: Vector2i in changes:
		var p:=Vector3(key.x*spacing,0,key.y*spacing)
		data.call("set_control",p,int(changes[key][to]))
		written.append(key)
		if int(data.call("get_control",p))!=int(changes[key][to]):
			for restore: Vector2i in written:
				data.call("set_control",Vector3(restore.x*spacing,0,restore.y*spacing),int(changes[restore][from]))
			data.call("update_maps",TYPE_CONTROL,true,false)
			return false
	_publish_dirty(data,changes,spacing)
	return true

# Native update_maps(TYPE_CONTROL,false,false) uses only edited layers.
# Existing editor flags are restored; unrelated pending edits are not discarded.
static func _publish_dirty(data: Object, changes: Dictionary, spacing: float) -> void:
	var rid: RID=data.call("get_control_maps_rid")
	if not rid.is_valid():
		data.call("update_maps",TYPE_CONTROL,true,false)
		return
	var regions: Dictionary={}
	for key: Vector2i in changes:
		var p:=Vector3(key.x*spacing,0,key.y*spacing)
		var loc: Vector2i=data.call("get_region_location",p)
		if not regions.has(loc):
			var region: Object=data.call("get_region",loc)
			if region==null:
				data.call("update_maps",TYPE_CONTROL,true,false)
				return
			regions[loc]=region
	var original: Dictionary={}
	for loc: Vector2i in regions:
		var region: Object=regions[loc]
		original[loc]=bool(region.call("is_edited"))
		region.call("set_edited",true)
	data.call("update_maps",TYPE_CONTROL,false,false)
	for loc: Vector2i in regions:
		regions[loc].call("set_edited",original[loc])
