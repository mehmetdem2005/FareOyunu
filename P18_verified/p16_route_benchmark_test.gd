extends SceneTree
const B=preload("res://p16_route_benchmark.gd")
func _initialize() -> void:
	var rows: Array[Dictionary]=[]
	var slots:={}
	var edges:={}
	for r in range(B.ORDERS.size()):
		for i in range(3):
			var tier: String=B.ORDERS[r][i]
			var key: String=tier+str(i)
			slots[key]=slots.get(key,0)+1
			if i>0:
				var edge: String=B.ORDERS[r][i-1]+">"+tier
				edges[edge]=edges.get(edge,0)+1
			var samples: Array[float]=[]
			if tier=="off": samples.assign([20.0,20.0])
			else: samples.assign([16.0,16.0])
			rows.append({"round":r,"tier":tier,"frame":B.stats(samples)})
	var xs: Array[float]=[1.0,2.0,3.0,4.0,5.0]
	var st:=B.stats(xs)
	var probes: Array[Dictionary]=[]
	for i in range(4):
		probes.append({"tier":"off","diagnostic_only":i==1 or i==2,"frame":{"n":60,"mean_ms":22.0 if i==1 or i==2 else 20.0},"interrupted":false,"settings_before":{},"settings_after":{}})
	var overhead:=B.overhead_report(probes)
	var cases: Array[bool]=[slots.size()==9 and slots.values().all(func(v):return v==2),edges.size()==6 and edges.values().all(func(v):return v==2),is_equal_approx(st.p99_ms,4.96),B.compare(rows,"32",true).verdict=="candidate_improvement",B.compare(rows,"32",false).verdict=="inconclusive",B.is_software("llvmpipe"),not B.is_software("Mali-G76 MC4"),B.stable_reference(25.0,25.1,25.4),not B.stable_reference(25.0,25.0,39.8),not B.stable_reference(25.0,27.0,27.0),not B.stable_reference(25.0,24.0,26.0),not B.stable_reference(0.0,25.0,25.0),not B.telemetry().thermal_state_verified,not B.telemetry().thermal_access and B.telemetry().thermal_raw.is_empty() and B.telemetry().cpu_frequency_khz_reported.is_empty() and B.telemetry().gpu_frequency_raw.is_empty(),overhead.available and overhead.reference_stable and is_equal_approx(overhead.observed_delta_pct,10.0),not overhead.causal_cost_verified,not B.overhead_report([]).available]
	for i in range(cases.size()):
		if not cases[i]:
			push_error("P16 case failed %d"%i)
			quit(1)
			return
	print("P16_ROUTE_UNIT_READY ",cases.size())
	quit(0)
