extends SceneTree
const F=preload("res://pbr_integrated_fragment_variants.gd")
const BASE=preload("res://pbr_integrated_static.gdshader")

func _initialize() -> void:
	var code:=F.variants(BASE.code)
	var cases: Array[bool]=[
		code.size()==3,
		code.get("p6_math","").contains("sqrt(rho2)"),
		code.get("p6_height_r8","").contains("textureGrad(p6_height,tuv,dx,dy).r"),
		code.get("p6_surface_filter","").contains("raw_surface : filter_linear_mipmap,"),
		code.values().all(func(s: String) -> bool: return s.contains("NORMAL_MAP =") and s.contains("ROUGHNESS =") and s.contains("AO =") and s.contains("SPECULAR =") and s.contains("vec3(uvp,0.0)")),
		F.variants("").is_empty(),
		F.extract_alpha_rgba8(PackedByteArray([0,9,3,201,1,4,7,17]))==PackedByteArray([201,17]),
		F.extract_alpha_rgba8(PackedByteArray([3,4,5])).is_empty()
	]
	for i in cases.size():
		if not cases[i]:
			push_error("STOCK_GRASS_FAIL P6 variant case %d"%i)
			quit(1)
			return
	print("STOCK_P6_FRAGMENT_READY %d"%cases.size())
	quit()
