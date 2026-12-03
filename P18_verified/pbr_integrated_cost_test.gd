extends SceneTree
const C=preload("res://pbr_integrated_cost.gd")
const B=preload("res://pbr_exact_probe_k4_static.gdshader")
func _initialize() -> void:
	var v:=C.variants(B.code)
	var stable:={"fps_cap":0,"reported_vsync_mode":1}
	var other:={"fps_cap":0,"reported_vsync_mode":0}
	var cases: Array[bool]=[
		v.size()==3,
		v.get("p7_no_tex","").count("textureGrad")==0,
		v.get("p7_unlit","").count("textureGrad")==3 and v.get("p7_unlit","").contains("surface.b+surface.a"),
		v.get("p7_both","").count("textureGrad")==0 and v.get("p7_both","").contains("unshaded"),
		C.variants("").is_empty(),
		C.requested_vsync(true,0)==1 and C.requested_vsync(false,0)==0,
		C.anchor_ok(stable,{"start":stable,"end":stable,"changed":false}),
		not C.anchor_ok(stable,{"start":other,"end":other,"changed":false}),
		not C.anchor_ok(stable,{"start":stable,"end":other,"changed":true}),
		not C.anchor_ok({},{}),
	]
	for i in cases.size():
		if not cases[i]:
			push_error("STOCK_GRASS_FAIL P7 case %d"%i)
			quit(1)
			return
	print("STOCK_P7_COST_READY %d"%cases.size())
	quit()
