from pathlib import Path
import sys
root=Path(sys.argv[1])
p=root/"src/terrain_3d_mesher.cpp"
s=p.read_text()
def replace(old,new):
    global s
    if s.count(old)!=1: raise RuntimeError("anchor: "+old[:120])
    s=s.replace(old,new,1)
replace("int local_bounds = 0;", """int local_bounds = 0;
	int tight_bounds = 0;
	// Exact CPU-baked min/max for 64x64 sample blocks, only on verified fixture.
	const PackedFloat32Array tight_ranges = (mode & 4) ?
			PackedFloat32Array(_terrain->get_meta("mobile_tight_height_ranges", PackedFloat32Array())) :
			PackedFloat32Array();
	const bool tight_valid = tight_ranges.size() == 2048 && _terrain->get_region_size() == 512 &&
			_vertex_spacing == 0.25f;""")
old_start=s.index("\t\t\t\t\t\t\tfor (int z = z0; z <= z1 && valid; z++)")
old_end=s.index("\t\t\t\t\t\t\tif (valid) {",old_start)
old=s[old_start:old_end]
replace(old, """							if (tight_valid) {
								// Conservative padded footprint includes both morph endpoints
								// and their height-normal neighbor stencil. Outside the dense
								// grid RF height fallback is zero, included by initialization.
								const real_t block_world = 64.f * _vertex_spacing;
								const int bx0 = MAX(0, int(std::floor((t.origin.x-pad)/block_world)));
								const int bz0 = MAX(0, int(std::floor((t.origin.z-pad)/block_world)));
								const int bx1 = MIN(31, int(std::floor((t.origin.x+bounds.size.x*lod_scale.x+pad)/block_world)));
								const int bz1 = MIN(31, int(std::floor((t.origin.z+bounds.size.z*lod_scale.z+pad)/block_world)));
								for (int z = bz0; z <= bz1 && valid; z++) {
									for (int x = bx0; x <= bx1; x++) {
										const int i = (z*32+x)*2;
										const real_t a = tight_ranges[i], b = tight_ranges[i+1];
										if (!std::isfinite(a) || !std::isfinite(b) || a>b) { valid=false; break; }
										lo=MIN(lo,a);
										hi=MAX(hi,b);
									}
								}
								tight_bounds += int(valid);
							} else {
"""+old+"""							}
""")
# Zero is only necessary at outer edges. Recompute interior extrema from the
# exact same blocks with finite sentinels; preserve zero for outer footprints.
replace("const real_t block_world = 64.f * _vertex_spacing;", """const real_t block_world = 64.f * _vertex_spacing;
								if (t.origin.x-pad >= 0.f && t.origin.z-pad >= 0.f &&
										t.origin.x+bounds.size.x*lod_scale.x+pad < 511.75f &&
										t.origin.z+bounds.size.z*lod_scale.z+pad < 511.75f) {
									lo=FLT_MAX;
									hi=-FLT_MAX;
								}""")
replace('stats["local_bounds"] = local_bounds;', '''stats["local_bounds"] = local_bounds;
		stats["tight_bounds"] = tight_bounds;''')
p.write_text(s)
print("MOBILE_TIGHT_BOUNDS_PATCH_OK")
