@tool
extends RefCounted
const Paint=preload("res://addons/terraforge_native/control_paint.gd")
const MAX_CELLS:=4096

# Explicit bounded selection, not a whole-world background scan.
# Rules in descending priority, first match wins. Preserve manual paint by default.
static func plan(node: Node3D, points: Array[Vector2i], rules: Array[Dictionary], preserve_manual: bool=true) -> Dictionary:
	var changes: Dictionary={}
	if not is_instance_valid(node) or points.is_empty() or points.size()>MAX_CELLS or rules.is_empty() or rules.size()>6:
		return {"ok":false,"changes":changes}
	var data: Object=node.get("data")
	var assets: Object=node.get("assets")
	var spacing:=float(node.get("vertex_spacing"))
	if data==null or assets==null or not is_finite(spacing) or spacing<=0.0:
		return {"ok":false,"changes":changes}
	var slots:=mini(6,int(assets.call("get_texture_count")))
	for rule in rules:
		for name: String in ["slot","min_h","max_h","min_slope","max_slope"]:
			if not rule.has(name) or not (rule[name] is int or rule[name] is float) or not is_finite(float(rule[name])):
				return {"ok":false,"changes":changes}
		if int(rule["slot"])!=float(rule["slot"]) or int(rule["slot"])<0 or int(rule["slot"])>=slots or float(rule["min_h"])>float(rule["max_h"]) or float(rule["min_slope"])<0.0 or float(rule["max_slope"])>90.0 or float(rule["min_slope"])>float(rule["max_slope"]):
			return {"ok":false,"changes":changes}
	var grouped: Dictionary={}
	var skipped:=0
	for key in points:
		if abs(key.x)>10000000 or abs(key.y)>10000000:
			return {"ok":false,"changes":{}}
		var pos:=Vector3(key.x*spacing,0,key.y*spacing)
		if int(data.call("get_region_idp",pos))<0:
			skipped+=1
			continue
		var word:=int(data.call("get_control",pos))
		if word==Paint.UINT32_MAX or (word&4)!=0 or (preserve_manual and (word&1)==0):
			skipped+=1
			continue
		var h:=float(data.call("get_height",pos))
		var hx0:=float(data.call("get_height",pos-Vector3(spacing,0,0)))
		var hx1:=float(data.call("get_height",pos+Vector3(spacing,0,0)))
		var hz0:=float(data.call("get_height",pos-Vector3(0,0,spacing)))
		var hz1:=float(data.call("get_height",pos+Vector3(0,0,spacing)))
		if not is_finite(h) or not is_finite(hx0) or not is_finite(hx1) or not is_finite(hz0) or not is_finite(hz1):
			skipped+=1
			continue
		var gradient:=Vector2(hx1-hx0,hz1-hz0)/(2.0*spacing)
		var slope:=rad_to_deg(atan(gradient.length()))
		for rule in rules:
			if h>=float(rule["min_h"]) and h<=float(rule["max_h"]) and slope>=float(rule["min_slope"]) and slope<=float(rule["max_slope"]):
				var slot:=int(rule["slot"])
				if not grouped.has(slot):
					grouped[slot]=[]
				grouped[slot].append(key)
				break
	for slot in grouped:
		var selected: Array[Vector2i]=[]
		selected.assign(grouped[slot])
		changes.merge(Paint.plan(node,selected,int(slot)))
	return {"ok":true,"changes":changes,"skipped":skipped}
