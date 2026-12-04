extends RefCounted
## Native static CPU occlusion. No per-object rays, no gameplay visibility changes.
## This proxy deliberately stays below every source sample potentially used by
## the current six-level, 1m Terrain3D morph shader. Missing/hole blocks are excluded.
## Each native triangle spans one grid cell; on the symmetric LOD grid only
## one parity on each axis moves, by at most two steps. Thus its combined
## original/morph sample interval spans <=3*32m, plus rounding. PAD covers
## 112m on either side of every 16m cell. LOD0 displacement is smaller.
const BLOCK:int=16
const GRID:int=96
const PAD:int=7
const CLEARANCE:float=2.0
const DATA_SIZE:int=512
const REGION_BLOCKS:int=32
const HOLE_BIT:int=4
const MIN_ELEVATION:float=1.0
static func block_minima(terrain:Terrain3D)->PackedFloat32Array:
	var minima:=PackedFloat32Array();minima.resize(GRID*GRID);minima.fill(-INF)
	if terrain.mesh_lods>6 or terrain.tessellation_level!=0 or not is_equal_approx(terrain.vertex_spacing,1.0):return minima
	if terrain.material.world_background!=0:return minima
	for loc:Vector2i in terrain.data.get_region_locations():
		if loc.x<0 or loc.y<0 or loc.x>=3 or loc.y>=3:continue
		var region=terrain.data.get_region(loc)
		var height:Image=region.get_height_map();var control:Image=region.get_control_map()
		if height.get_size()!=Vector2i(DATA_SIZE,DATA_SIZE) or control.get_size()!=height.get_size():continue
		if height.get_format()!=Image.FORMAT_RF or control.get_format()!=Image.FORMAT_RF:continue
		var h:=height.get_data().to_float32_array();var c:=control.get_data().to_int32_array()
		if h.size()!=DATA_SIZE*DATA_SIZE or c.size()!=h.size():continue
		for bz in range(REGION_BLOCKS):
			for bx in range(REGION_BLOCKS):
				var low:float=INF
				for z in range(bz*BLOCK,(bz+1)*BLOCK):
					for x in range(bx*BLOCK,(bx+1)*BLOCK):
						var idx:int=z*DATA_SIZE+x
						if not is_finite(h[idx]) or (c[idx]&HOLE_BIT)!=0:low=-INF
						else:low=minf(low,h[idx])
				minima[(loc.y*REGION_BLOCKS+bz)*GRID+loc.x*REGION_BLOCKS+bx]=low
	return minima
static func safe_height(minima:PackedFloat32Array,x:int,z:int)->float:
	if minima.size()!=GRID*GRID or x<PAD or z<PAD or x>=GRID-PAD or z>=GRID-PAD:return -INF
	var low:float=INF
	for zz in range(z-PAD,z+PAD+1):
		for xx in range(x-PAD,x+PAD+1):low=minf(low,minima[zz*GRID+xx])
	return low-CLEARANCE
static func build(minima:PackedFloat32Array)->ArrayOccluder3D:
	if minima.size()!=GRID*GRID:return null
	var horizontal:=PackedFloat32Array()
	horizontal.resize(GRID*GRID)
	for z in range(GRID):
		for x in range(PAD,GRID-PAD):
			var low:=INF
			for xx in range(x-PAD,x+PAD+1):low=minf(low,minima[z*GRID+xx])
			horizontal[z*GRID+x]=low
	var v:=PackedVector3Array();var ix:=PackedInt32Array()
	for z in range(PAD,GRID-PAD):
		for x in range(PAD,GRID-PAD):
			var h:=INF
			for zz in range(z-PAD,z+PAD+1):h=minf(h,horizontal[zz*GRID+x])
			h-=CLEARANCE
			if not is_finite(h) or h<MIN_ELEVATION:continue
			var b:int=v.size();var p:=Vector3(x*BLOCK,h,z*BLOCK)
			v.append_array(PackedVector3Array([p,p+Vector3(BLOCK,0,0),p+Vector3(0,0,BLOCK),p+Vector3(BLOCK,0,BLOCK)]))
			ix.append_array(PackedInt32Array([b,b+2,b+1,b+1,b+2,b+3]))
	if ix.is_empty():return null
	var o:=ArrayOccluder3D.new();o.set_arrays(v,ix);return o
