extends RefCounted
## Measures what the engine reports, not a GPU/CPU time inferred from refresh.
const DISABLED := 0

static func context(fps_cap: int, vsync: int, refresh_hz: float) -> Dictionary:
	var hz := refresh_hz if is_finite(refresh_hz) and refresh_hz > 0.0 else 0.0
	return {
		"fps_cap": fps_cap, "reported_vsync_mode": vsync,
		"refresh_hz": hz if hz > 0.0 else null,
		"refresh_period_ms": 1000.0 / hz if hz > 0.0 else null,
	}

static func classify(start: Dictionary, end: Dictionary, gpu_samples: int, frames: int) -> Dictionary:
	var changed: bool = start != end
	var caps_disabled: bool = not changed and int(start.fps_cap) == 0 and int(start.reported_vsync_mode) == DISABLED
	var gpu_complete: bool = frames > 0 and gpu_samples == frames
	var source := "presentation_only"
	if changed or frames <= 0:
		source = "invalid"
	elif gpu_complete:
		source = "gpu_timestamp_and_presentation"
	elif caps_disabled:
		source = "uncapped_requested_and_reported"
	return {
		"start": start, "end": end, "changed": changed,
		"engine_cap_and_vsync_reported_off": caps_disabled,
		"gpu_samples": gpu_samples, "frame_samples": frames, "source": source,
		"fixed_60_budget_ms": 1000.0 / 60.0,
	}
