@tool
extends RefCounted
const Mobile=preload("res://addons/terrain_3d/extras/shaders/mobile_safe.gdshader")
const MobileV2=preload("res://addons/terrain_3d/extras/shaders/mobile_safe_v2.gdshader")
const Single=preload("res://addons/terrain_3d/extras/shaders/mobile_safe_v2_single.gdshader")
static func apply(t: Terrain3D, mode: String="v2") -> Dictionary:
	if not is_instance_valid(t) or t.material==null or t.data==null:
		return {"ok":false,"reason":"missing terrain"}
	if t.data.get_region_count()>64 or t.tessellation_level!=0:
		return {"ok":false,"reason":"mobile profile supports 64 regions and tessellation 0"}
	var selected: Shader=MobileV2
	var name: String="mobile_safe_v2"
	if mode=="v1":
		selected=Mobile
		name="mobile_safe_v1"
	elif mode=="single":
		if Engine.is_editor_hint() or t.assets.get_texture_count()!=1:
			return {"ok":false,"reason":"single-slot runtime fixture required"}
		selected=Single
		name="mobile_safe_v2_single"
	t.material.shader_override_enabled=false
	t.material.max_regions=64
	t.material.shader_override=selected.duplicate()
	t.material.shader_override_enabled=true
	t.material.set_shader_param("macro_variation_enabled",false)
	return {"ok":true,"profile":name,"shader_sha256":selected.code.sha256_text(),"region_limit":64,"layers":t.data.get_region_count(),"tessellation":t.tessellation_level}
