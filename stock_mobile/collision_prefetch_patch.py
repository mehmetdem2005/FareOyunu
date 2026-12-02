from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,pairs):
    p=root/path
    s=p.read_text()
    for old,new in pairs:
        if s.count(old)!=1: raise RuntimeError(f"{path}: {old[:100]}")
        s=s.replace(old,new,1)
    p.write_text(s)
edit("src/terrain_3d_collision.h",[
    ("uint64_t _mobile_fast_shapes = 0;", """// Speculative data only; never installs or disables physics shapes.
	Dictionary _mobile_prefetched;
	std::vector<Vector2i> _mobile_prefetch_queue;
	uint64_t _mobile_prefetch_attempts = 0;
	uint64_t _mobile_prefetch_prepared = 0;
	uint64_t _mobile_prefetch_hits = 0;
	uint64_t _mobile_prefetch_wasted = 0;
	uint64_t _mobile_prefetch_max_us = 0;
	uint64_t _mobile_fast_shapes = 0;""")
])
edit("src/terrain_3d_collision.cpp",[
    ("if (p_rebuild || !cache_enabled) {\n\t\t\t_mobile_shape_cache.clear();\n\t\t}", """const bool prefetch_enabled = cache_enabled &&
				bool(_terrain->get_meta("mobile_fast_rf_collision_verified",false)) &&
				bool(_terrain->get_meta("mobile_collision_prefetch",false));
		if (p_rebuild || !cache_enabled) {
			_mobile_shape_cache.clear();
		}
		if (p_rebuild || !prefetch_enabled) {
			_mobile_prefetch_queue.clear();
			_mobile_prefetch_wasted += _mobile_prefetched.size();
			_mobile_prefetched.clear();
		}"""),
    ("if (!p_rebuild && (_last_snapped_pos - snapped_pos).length_squared() == 0) {\n\t\t\treturn;\n\t\t}", """if (!p_rebuild && (_last_snapped_pos - snapped_pos).length_squared() == 0) {
			// At most one speculative cell per unchanged update; no physics
			// server calls. Work is optional and never blocks required coverage.
			if (prefetch_enabled && !_mobile_prefetch_queue.empty()) {
				const Vector2i key = _mobile_prefetch_queue.back();
				_mobile_prefetch_queue.pop_back();
				if (!_mobile_shape_cache.has(key) && !_mobile_prefetched.has(key)) {
					const uint64_t begin = Time::get_singleton()->get_ticks_usec();
					_mobile_prefetch_attempts++;
					Dictionary prepared = _get_shape_data(key,_shape_size);
					if (!prepared.is_empty()) {
						_mobile_prefetched[key] = prepared;
						_mobile_prefetch_prepared++;
					}
					const uint64_t elapsed = Time::get_singleton()->get_ticks_usec()-begin;
					_mobile_prefetch_max_us = MAX(_mobile_prefetch_max_us,elapsed);
				}
			}
			return;
		}"""),
    ("shape_data = _get_shape_data(shape_pos, _shape_size);\n\t\t\t\tif (cache_enabled)", """if (prefetch_enabled && _mobile_prefetched.has(shape_pos)) {
					shape_data = _mobile_prefetched[shape_pos];
					_mobile_prefetched.erase(shape_pos);
					_mobile_prefetch_hits++;
				} else {
					shape_data = _get_shape_data(shape_pos, _shape_size);
				}
				if (cache_enabled)"""),
    ("_last_snapped_pos = snapped_pos;\n\t\tif (cache_enabled)", """// Predict one adjacent snap in the direction of the last actual move.
		// Drop unused speculation after real coverage has been installed.
		_mobile_prefetch_wasted += _mobile_prefetched.size();
		_mobile_prefetched.clear();
		_mobile_prefetch_queue.clear();
		if (prefetch_enabled && !p_rebuild && _last_snapped_pos != V2I_MAX) {
			const Vector2i delta = snapped_pos-_last_snapped_pos;
			const Vector2i step(SIGN(delta.x)*int(_shape_size),SIGN(delta.y)*int(_shape_size));
			const Vector2i next = snapped_pos+step;
			const Vector2i next_corner = next+grid_offset*_shape_size;
			// Only cells newly entering the circle; never expand active radius.
			for (int i=0; i<grid.size() && _mobile_prefetch_queue.size()<32; i++) {
				const Vector2i key=next_corner+Vector2i(i%grid_width,i/grid_width)*_shape_size;
				const Vector2i center=key+shape_offset;
				if (center.distance_squared_to(next)<=radius_sqr &&
						center.distance_squared_to(snapped_pos)>radius_sqr &&
						!_mobile_shape_cache.has(key)) {
					_mobile_prefetch_queue.push_back(key);
				}
			}
		}
		_last_snapped_pos = snapped_pos;
		if (cache_enabled)"""),
    ('stats["fast_rf_shapes"] = int64_t(_mobile_fast_shapes);', '''stats["fast_rf_shapes"] = int64_t(_mobile_fast_shapes);
			stats["prefetch_attempts"] = int64_t(_mobile_prefetch_attempts);
			stats["prefetch_prepared"] = int64_t(_mobile_prefetch_prepared);
			stats["prefetch_hits"] = int64_t(_mobile_prefetch_hits);
			stats["prefetch_wasted"] = int64_t(_mobile_prefetch_wasted);
			stats["prefetch_pending"] = int64_t(_mobile_prefetch_queue.size());
			stats["prefetch_max_us"] = int64_t(_mobile_prefetch_max_us);'''),
    ("_mobile_fast_shapes = _mobile_fast_samples = 0;", """_mobile_prefetched.clear();
	_mobile_prefetch_queue.clear();
	_mobile_prefetch_attempts = _mobile_prefetch_prepared = _mobile_prefetch_hits = 0;
	_mobile_prefetch_wasted = _mobile_prefetch_max_us = 0;
	_mobile_fast_shapes = _mobile_fast_samples = 0;""")
])
print("MOBILE_COLLISION_PREFETCH_OK")
