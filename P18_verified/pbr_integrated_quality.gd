extends RefCounted
## All candidates are independently compared to original, never to packed.
## Device diagnostic completion and strict release acceptance are separate.
static func plan(candidates: Array[String], accepted: Dictionary, reference_ok: bool) -> Dictionary:
	var ids: Array[String]=["original"]
	var rejected: Array[String]=[]
	for id in candidates:
		if bool(accepted.get(id,false)):
			ids.append(id)
		else:
			rejected.append(id)
	return {"ids":ids,"rejected":rejected,"measure":reference_ok,
		"probe_reference":"k4" if bool(accepted.get("k4",false)) else "original",
		"strict_baseline_pass":reference_ok and bool(accepted.get("packed",false)) and bool(accepted.get("k4",false))}
