extends RefCounted
## P5.2c: conservative XZ dirty-region gate, independent of render/terrain chunks.
## No implicit certification. Unknown/oversized edits revoke globally.
const CELL_SIZE:float=16.0
const MAX_CELLS_PER_REQUEST:int=256
const MAX_TRACKED_CELLS:int=8192
const EDGE_PAD:float=.02
var epoch:int=0
var serial:int=0
var next_token:int=0
var versions:Dictionary={}
var certified:Dictionary={}
var pending_counts:Dictionary={}
var edits:Dictionary={}
var global_pending:int=0
func _cells(bounds:AABB)->Dictionary:
	if not bounds.position.is_finite() or not bounds.size.is_finite():return {"ok":false}
	if bounds.size.x<0 or bounds.size.y<0 or bounds.size.z<0:return {"ok":false}
	var end:=bounds.end
	if not end.is_finite():return {"ok":false}
	if maxf(maxf(absf(bounds.position.x),absf(bounds.position.z)),maxf(absf(end.x),absf(end.z)))>10000000.0:return {"ok":false}
	var x0:=floori((bounds.position.x-EDGE_PAD)/CELL_SIZE)
	var z0:=floori((bounds.position.z-EDGE_PAD)/CELL_SIZE)
	var x1:=floori((end.x+EDGE_PAD)/CELL_SIZE)
	var z1:=floori((end.z+EDGE_PAD)/CELL_SIZE)
	if (x1-x0+1)*(z1-z0+1)>MAX_CELLS_PER_REQUEST:return {"ok":false}
	var keys:Array[Vector2i]=[]
	for z in range(z0,z1+1):
		for x in range(x0,x1+1):keys.append(Vector2i(x,z))
	return {"ok":true,"keys":keys}
func revoke_all():
	epoch+=1
	certified.clear()
	versions.clear()
	# Outstanding local edits remain blocked, even across a global revoke.
func _has_capacity(keys:Array)->bool:
	var extra:int=0
	for key in keys:
		if not versions.has(key):extra+=1
	return versions.size()+extra<=MAX_TRACKED_CELLS
func begin_unknown_edit()->int:
	next_token+=1
	global_pending+=1
	edits[next_token]={"global":true}
	revoke_all()
	return next_token
func begin_move(old_bounds:AABB,new_bounds:AABB)->int:
	var a:=_cells(old_bounds)
	var b:=_cells(new_bounds)
	if not a.ok or not b.ok:return begin_unknown_edit()
	var union:Dictionary={}
	for key in a.keys:union[key]=true
	for key in b.keys:union[key]=true
	var keys:=union.keys()
	if keys.size()>MAX_CELLS_PER_REQUEST or not _has_capacity(keys):return begin_unknown_edit()
	next_token+=1
	serial+=1
	for key in keys:
		versions[key]=serial
		certified.erase(key)
		pending_counts[key]=int(pending_counts.get(key,0))+1
	edits[next_token]={"global":false,"keys":keys}
	return next_token
func begin_edit(bounds:AABB)->int:
	return begin_move(bounds,bounds)
func finish_edit(token:int)->bool:
	if not edits.has(token):return false
	var edit:Dictionary=edits[token]
	edits.erase(token)
	if edit.global:
		global_pending-=1
		revoke_all()
		return true
	serial+=1
	# If global invalidation cleared versions, remain conservative without
	# allowing the tracking map to grow beyond its budget.
	var capacity_ok:=_has_capacity(edit.keys)
	if not capacity_ok:revoke_all()
	for key in edit.keys:
		var count:=int(pending_counts[key])-1
		if count==0:pending_counts.erase(key)
		else:pending_counts[key]=count
		if capacity_ok:versions[key]=serial
		certified.erase(key)
	return true
func snapshot(bounds:AABB)->Dictionary:
	if global_pending>0:return {}
	var cells:=_cells(bounds)
	if not cells.ok:return {}
	var stamps:Dictionary={}
	for key in cells.keys:
		if pending_counts.has(key):return {}
		stamps[key]=int(versions.get(key,0))
	return {"epoch":epoch,"stamps":stamps}
func _current(ticket:Dictionary)->bool:
	if global_pending>0 or ticket.is_empty() or ticket.get("epoch",-1)!=epoch:return false
	var stamps:Dictionary=ticket.get("stamps",{})
	if stamps.is_empty() or stamps.size()>MAX_CELLS_PER_REQUEST:return false
	for key in stamps:
		if not key is Vector2i or pending_counts.has(key) or stamps[key]!=int(versions.get(key,0)):return false
	return true
func certify(bounds:AABB,ticket:Dictionary)->bool:
	# Recompute expected coverage; never accept partial or wrong-region tickets.
	var now:=snapshot(bounds)
	if now.is_empty() or now!=ticket or not _current(ticket):return false
	var stamps:Dictionary=ticket.stamps
	if not _has_capacity(stamps.keys()):
		revoke_all()
		return false
	for key in stamps:
		versions[key]=stamps[key]
		certified[key]=stamps[key]
	return true
func allows(bounds:AABB)->bool:
	var now:=snapshot(bounds)
	if now.is_empty():return false
	for key in now.stamps:
		if not certified.has(key) or certified[key]!=now.stamps[key]:return false
	return true
func diagnostics()->Dictionary:
	return {"epoch":epoch,"tracked":versions.size(),"certified":certified.size(),"pending_cells":pending_counts.size(),"pending_edits":edits.size(),"global_pending":global_pending}
