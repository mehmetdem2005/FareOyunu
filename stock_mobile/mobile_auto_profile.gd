@tool
extends RefCounted

const MODE_KEY := "stock_native_mode"
const AUTO_KEY := "terrain3d_mobile_auto_mode"
const RENDERER := "rendering/renderer/rendering_method"

static func propose(renderer: String, finite_confirmed: bool, background_none: bool, tessellation: int, existing, previous) -> Dictionary:
	if existing != null and (previous == null or int(existing)!=int(previous)):
		return {"apply":false,"reason":"explicit_mode","mode":int(existing)}
	if renderer!="mobile":
		return {"apply":false,"reason":"renderer_not_mobile","mode":0}
	# Mode 1 avoids redundant native instance transforms. Mode 3 also uses
	# region-map-aware culling. Neither relies on baked height bounds.
	var mode:=3 if finite_confirmed and background_none and tessellation==0 else 1
	return {"apply":true,"reason":"finite_live_region_map" if mode==3 else "exact_transform_reuse","mode":mode}

static func configure_new(t: Terrain3D, finite_confirmed: bool) -> Dictionary:
	if not is_instance_valid(t) or t.material==null:
		return {"apply":false,"reason":"missing_terrain","mode":0}
	var r:=propose(str(ProjectSettings.get_setting(RENDERER,"")),finite_confirmed,
		t.material.world_background==Terrain3DMaterial.NONE,t.tessellation_level,
		t.get_meta(MODE_KEY) if t.has_meta(MODE_KEY) else null,t.get_meta(AUTO_KEY) if t.has_meta(AUTO_KEY) else null)
	if r.apply:
		t.set_meta(MODE_KEY,int(r.mode))
		t.set_meta(AUTO_KEY,int(r.mode))
	return r
