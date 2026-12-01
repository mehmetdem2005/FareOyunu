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
# Applied after native_clip_patch.py and native_physics_patch.py.
edit("src/terrain_3d_mesher.h", [
    ("PackedInt32Array _mobile_region_map;", """PackedInt32Array _mobile_region_map;
	// Integral occupancy grid: 33 x 33, row/column zero are sentinels.
	int _mobile_region_prefix[33 * 33] = {};
	uint64_t _mobile_prefix_queries = 0;""")
])
edit("src/terrain_3d_mesher.cpp", [
    ("_mobile_region_map = region_map;", """if (region_changed && region_map.size() == 1024) {
			for (int x = 0; x < 33; x++) _mobile_region_prefix[x] = 0;
			for (int z = 1; z <= 32; z++) {
				_mobile_region_prefix[z * 33] = 0;
				int row_sum = 0;
				for (int x = 1; x <= 32; x++) {
					row_sum += int(region_map[(z-1)*32+x-1] != 0);
					_mobile_region_prefix[z*33+x] = _mobile_region_prefix[(z-1)*33+x] + row_sum;
				}
			}
		}
		_mobile_region_map = region_map;"""),
    ("""keep = false;
						for (int z = z0; z <= z1 && !keep; z++) {
							for (int x = x0; x <= x1; x++) {
								if (region_map[(z + 16) * 32 + x + 16] != 0) {
									keep = true;
									break;
								}
							}
						}""", """// Same nonzero region predicate, including negative dummy values.
						// Empty/clipped rectangles remain empty; all indices valid.
						keep = false;
						if (x0 <= x1 && z0 <= z1) {
							const int a = x0 + 16, b = z0 + 16;
							const int c = x1 + 17, d = z1 + 17;
							const int count = _mobile_region_prefix[d*33+c] - _mobile_region_prefix[b*33+c]
									- _mobile_region_prefix[d*33+a] + _mobile_region_prefix[b*33+a];
							keep = count > 0;
							_mobile_prefix_queries++;
						}"""),
    ('stats["tile_strips"] = _mobile_tile_strips;', '''stats["tile_strips"] = _mobile_tile_strips;
		stats["prefix_queries"] = int64_t(_mobile_prefix_queries);'''),
    ("_mobile_transforms.clear();\n\t_mobile_visibility.clear();", "_mobile_prefix_queries = 0;\n\t_mobile_transforms.clear();\n\t_mobile_visibility.clear();")
])
print("MOBILE_OCCUPANCY_PREFIX_OK")
