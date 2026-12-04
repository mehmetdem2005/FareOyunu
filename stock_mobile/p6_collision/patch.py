"""Apply only after pinned native profiler patch. Fail closed on anchor drift."""
from pathlib import Path
import shutil, sys
root=Path(sys.argv[1])/"src"
here=Path(__file__).resolve().parent
shutil.copyfile(here/"fare_p6_collision.h", root/"fare_p6_collision.h")
def edit(name, pairs):
    p=root/name
    s=p.read_text()
    for old,new in pairs:
        if s.count(old)!=1:
            raise RuntimeError(f"P6 anchor drift in {name}: {old[:100]!r}")
        s=s.replace(old,new,1)
    p.write_text(s)
edit("terrain_3d_collision.h", [
    ("void build();", "void build();\n\tDictionary bake_full_collision_cache(const String &p_dir);")
])
edit("terrain_3d_collision.cpp", [
    ('#include "terrain_3d_util.h"', '#include "terrain_3d_util.h"\n#include "fare_p6_collision.h"'),
    ("// Full collision\n\t\tint shape_count", """// Full collision: opt-in only; never applies to editor or dynamic modes.
		const String p6_dir = (!IS_EDITOR && !is_editor_mode()) ?
				String(_terrain->get_meta("fare_p6_cache_dir", String())) : String();
		const bool p6_enabled = fare_p6::safe_dir(p6_dir) && fare_p6::supported(_terrain);
		int64_t p6_hits = 0, p6_misses = 0;
		const uint64_t p6_start = Time::get_singleton()->get_ticks_usec();
		int shape_count"""),
    ("""if (p_region_loc != V2I_MAX && region_loc != p_region_loc) {
				continue;
			}
			Vector2i shape_pos = region_loc * region_size;
			Dictionary shape_data = _get_shape_data(shape_pos, region_size);""", """if (p_region_loc != V2I_MAX && region_loc != p_region_loc) {
				// Only shapes whose positive edge samples touch the edited region.
				const Vector2i delta = p_region_loc - region_loc;
				if (!p6_enabled || delta.x < 0 || delta.x > 1 || delta.y < 0 || delta.y > 1) continue;
			}
			Vector2i shape_pos = region_loc * region_size;
			Dictionary shape_data;
			if (p6_enabled) {
				{ FARE_PROFILE(collision_cache_lookup);
					shape_data = fare_p6::read(p6_dir, fare_p6::key(_terrain, region_loc, region_size), shape_pos, region_size);
				}
				if (shape_data.is_empty()) ++p6_misses;
				else ++p6_hits;
			}
			if (shape_data.is_empty()) shape_data = _get_shape_data(shape_pos, region_size);"""),
    ("""		}
	}
	LOG(EXTREME, "Collision update time: """, """		}
		Dictionary p6_stats;
		p6_stats["enabled"] = p6_enabled;
		p6_stats["hits"] = p6_hits;
		p6_stats["misses"] = p6_misses;
		p6_stats["update_us"] = int64_t(Time::get_singleton()->get_ticks_usec() - p6_start);
		_terrain->set_meta("fare_p6_cache_stats", p6_stats);
	}
	LOG(EXTREME, "Collision update time: """),
    ('void Terrain3DCollision::_bind_methods() {', '''void Terrain3DCollision::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bake_full_collision_cache", "directory"), &Terrain3DCollision::bake_full_collision_cache);''')
])
with (root/"terrain_3d_collision.cpp").open("a") as f:
    f.write(r'''
// Offline bake invokes exactly the original sampler, including rotated indexing
// and NaN holes. No gameplay collision mode or RIDs are changed.
Dictionary Terrain3DCollision::bake_full_collision_cache(const String &p_dir) {
	Dictionary result;
	result["ok"] = false;
	if (IS_EDITOR || !fare_p6::supported(_terrain) || !fare_p6::safe_dir(p_dir) ||
			!p_dir.begins_with("user://")) return result;
	if (DirAccess::make_dir_recursive_absolute(p_dir) != OK) return result;
	const int n = _terrain->get_region_size();
	const TypedArray<Vector2i> locs = _terrain->get_data()->get_region_locations();
	Array entries;
	for (int i = 0; i < locs.size(); ++i) {
		const Vector2i loc = locs[i];
		const Vector2i pos = loc * n;
		const PackedByteArray k = fare_p6::key(_terrain, loc, n);
		if (k.size() != 32) return result;
		const Dictionary d = _get_shape_data(pos, n);
		if (!fare_p6::write(p_dir, k, d, pos, n)) return result;
		// Independent native bit comparison (NaN payload included).
		const Dictionary roundtrip = fare_p6::read(p_dir, k, pos, n);
		if (roundtrip.is_empty()) return result;
		PackedRealArray a = d["heights"], b = roundtrip["heights"];
		if (a.size() != b.size() || std::memcmp(a.ptr(), b.ptr(), a.size() * sizeof(real_t)) != 0) return result;
		Dictionary entry;
		entry["x"] = loc.x; entry["z"] = loc.y;
		entry["width"] = n + 1; entry["depth"] = n + 1;
		entry["file"] = k.hex_encode() + ".bin";
		entries.push_back(entry);
	}
	result["entries"] = entries;
	result["count"] = entries.size();
	result["ok"] = !entries.is_empty();
	return result;
}
''')
print("FARE_P6_PATCH_OK")
