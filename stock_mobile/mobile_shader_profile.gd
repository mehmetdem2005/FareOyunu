@tool
extends RefCounted
const Mobile=preload("res://addons/terrain_3d/extras/shaders/mobile_safe.gdshader")
static func apply(t: Terrain3D) -> Dictionary:
	if not is_instance_valid(t) or t.material==null or t.data==null:
		return {"ok":false,"reason":"missing terrain"}
	if t.data.get_region_count()>64 or t.tessellation_level!=0:
		return {"ok":false,"reason":"mobile profile supports 64 regions and tessellation 0"}
	t.material.shader_override_enabled=false
	t.material.max_regions=64
	t.material.shader_override=Mobile.duplicate()
	t.material.shader_override_enabled=true
	t.material.set_shader_param("macro_variation_enabled",false)
	return {"ok":true,"profile":"mobile_safe_v1","shader_sha256":Mobile.code.sha256_text(),"region_limit":64,"layers":t.data.get_region_count(),"tessellation":t.tessellation_level}
