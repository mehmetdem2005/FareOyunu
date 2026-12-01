from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,pairs):
    p=root/path
    s=p.read_text()
    for old,new in pairs:
        if s.count(old)!=1: raise RuntimeError(f"{path}: anchor {old[:100]}")
        s=s.replace(old,new,1)
    p.write_text(s)
edit("src/terrain_3d_collision.h",[
    ("bool _initialized = false;", """// Opt-in immutable-terrain shape data cache, not a cache of active RIDs.
	Dictionary _mobile_shape_cache;
	uint64_t _mobile_shape_hits = 0;
	uint64_t _mobile_shape_misses = 0;
	bool _initialized = false;""")
])
edit("src/terrain_3d_collision.cpp",[
    ('#include "terrain_3d_data.h"', '#include "terrain_3d_data.h"\n#include "terrain_3d_material.h"'),
    ("if (is_dynamic_mode()) {\n\t\t// Snap descaled position", """if (is_dynamic_mode()) {
		// Only an explicitly immutable, finite runtime world may reuse data.
		// Editor and editable worlds use upstream sampling unchanged.
		const bool cache_enabled = !IS_EDITOR && !is_editor_mode() &&
				bool(_terrain->get_meta("mobile_static_collision_cache", false)) &&
				_terrain->get_material().is_valid() &&
				_terrain->get_material()->get_world_background() == Terrain3DMaterial::NONE;
		if (p_rebuild || !cache_enabled) {
			_mobile_shape_cache.clear();
		}
		// Snap descaled position"""),
    ("Dictionary shape_data = _get_shape_data(shape_pos, _shape_size);", """Dictionary shape_data;
			if (cache_enabled && _mobile_shape_cache.has(shape_pos)) {
				shape_data = _mobile_shape_cache[shape_pos];
				_mobile_shape_hits++;
			} else {
				shape_data = _get_shape_data(shape_pos, _shape_size);
				if (cache_enabled) {
					_mobile_shape_misses++;
					if (!shape_data.is_empty()) {
						// Bound memory. Evict one oldest inserted key at capacity.
						if (_mobile_shape_cache.size() >= 128) {
							_mobile_shape_cache.erase(_mobile_shape_cache.keys()[0]);
						}
						_mobile_shape_cache[shape_pos] = shape_data;
					}
				}
			}"""),
    ("_last_snapped_pos = snapped_pos;", """_last_snapped_pos = snapped_pos;
		if (cache_enabled) {
			Dictionary stats;
			stats["entries"] = _mobile_shape_cache.size();
			stats["hits"] = int64_t(_mobile_shape_hits);
			stats["misses"] = int64_t(_mobile_shape_misses);
			_terrain->set_meta("mobile_collision_cache_stats", stats);
		}"""),
    ("_initialized = false;\n\t_last_snapped_pos", """_mobile_shape_cache.clear();
	_mobile_shape_hits = _mobile_shape_misses = 0;
	_initialized = false;
	_last_snapped_pos""")
])
print("MOBILE_COLLISION_CACHE_PATCH_OK")
