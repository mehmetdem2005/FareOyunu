extends SceneTree
const Pacing=preload("res://pbr_integrated_pacing.gd")

func _initialize() -> void:
	var off := Pacing.context(0,0,60)
	var on := Pacing.context(0,1,60)
	var capped := Pacing.context(60,0,60)
	var unknown := Pacing.context(0,1,-1)
	var cases := [
		is_equal_approx(float(off.refresh_period_ms),1000.0/60.0),
		unknown.refresh_hz==null and unknown.refresh_period_ms==null,
		Pacing.classify(on,on,0,90).source=="presentation_only",
		Pacing.classify(on,on,89,90).source=="presentation_only",
		Pacing.classify(on,on,90,90).source=="presentation_only" and not Pacing.classify(on,on,90,90).gpu_capture_freshness_verified,
		Pacing.classify(off,off,0,90).source=="uncapped_requested_and_reported",
		not Pacing.classify(capped,capped,90,90).engine_cap_and_vsync_reported_off,
		Pacing.classify(on,off,90,90).source=="invalid",
		Pacing.classify(on,Pacing.context(0,1,59.94),90,90).changed,
		Pacing.classify(off,off,0,0).source=="invalid",
	]
	for i in cases.size():
		if not cases[i]:
			push_error("STOCK_GRASS_FAIL P4 pacing case %d" % i)
			quit(1)
			return
	print("STOCK_P4_PACING_READY %d" % cases.size())
	quit()
