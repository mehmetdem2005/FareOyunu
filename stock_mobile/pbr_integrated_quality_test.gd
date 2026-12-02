extends SceneTree
const Q=preload("res://pbr_integrated_quality.gd")
func _initialize() -> void:
	var candidates: Array[String]=["packed","k4","m1","n2","bounds","combined","integrated"]
	var accepted: Dictionary={}
	for id in candidates:
		accepted[id]=true
	var good:=Q.plan(candidates,accepted,true)
	accepted["packed"]=false
	var phone:=Q.plan(candidates,accepted,true)
	accepted["k4"]=false
	var fallback:=Q.plan(candidates,accepted,true)
	var invalid:=Q.plan(candidates,accepted,false)
	var cases: Array[bool]=[
		good.measure and good.strict_baseline_pass and good.ids.size()==8,
		phone.measure and not phone.strict_baseline_pass,
		not phone.ids.has("packed") and phone.rejected==["packed"],
		phone.ids.has("k4") and phone.ids.has("integrated") and phone.ids.size()==7,
		2*(phone.ids.size()*2+5)==38,
		fallback.measure and fallback.probe_reference=="original" and not fallback.ids.has("k4"),
		not invalid.measure and not invalid.strict_baseline_pass,
	]
	for i in range(cases.size()):
		if not cases[i]:
			push_error("STOCK_GRASS_FAIL P5 quality case "+str(i))
			quit(1)
			return
	print("STOCK_P5_QUALITY_READY ",cases.size())
	quit(0)
