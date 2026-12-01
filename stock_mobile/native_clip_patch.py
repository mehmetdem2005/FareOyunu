from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path, pairs):
    p=root/path
    s=p.read_text()
    for old,new in pairs:
        if s.count(old)!=1:
            raise RuntimeError(f"{path}: anchor count {s.count(old)} for {old[:100]}")
        s=s.replace(old,new,1)
    p.write_text(s)
edit("src/terrain_3d_mesher.h", [
    ("Array _clipmap_rids;", """Array _clipmap_rids;
	// Explicit opt-in experiment; never enabled in editor or ocean.
	Dictionary _mobile_transforms;
	Dictionary _mobile_visibility;
	Dictionary _mobile_local_bounds;
	PackedInt32Array _mobile_region_map;
	bool _mobile_tile_strips = false;
	int _mobile_mode = 0;
	uint64_t _mobile_writes = 0;
	uint64_t _mobile_skipped = 0;
	uint64_t _mobile_snap_count = 0;""")
])
edit("src/terrain_3d_mesher.cpp", [
    ('#include <godot_cpp/classes/rendering_server.hpp>', '#include <godot_cpp/classes/rendering_server.hpp>\n#include <godot_cpp/classes/engine.hpp>\n#include <cmath>'),
    ('_clear_mesh_types();\n\tLOG(INFO, "Generating all Mesh segments', '''_clear_mesh_types();
	_mobile_tile_strips = !Engine::get_singleton()->is_editor_hint() &&
			_terrain->get_mesher() == this && bool(_terrain->get_meta("mobile_tile_strips", false));
	LOG(INFO, "Generating all Mesh segments'''),
    ('''// Generate indices for quads with alternating diagonals
	for (int y = 0; y < p_size.y; ++y) {
		for (int x = 0; x < p_size.x; ++x) {''', '''// Retain the original two oriented triangles of each quad.
	auto emit_quad = [&](int x, int y) {'''),
    ('''		}
	}

	return _instantiate_mesh(vertices, indices, aabb);''', '''	};

	// Short strips keep both rows of shared vertices close in the index stream.
	// Leave edge and trim meshes in their original order.
	const int strip_width = _mobile_tile_strips && p_size.x == p_size.y ? 4 : p_size.x;
	for (int left = 0; left < p_size.x; left += strip_width) {
		const int right = MIN(left + strip_width, p_size.x);
		for (int y = 0; y < p_size.y; ++y) {
			for (int x = left; x < right; ++x) {
				emit_quad(x, y);
			}
		}
	}
	return _instantiate_mesh(vertices, indices, aabb);'''),
    ('_clipmap_rids.clear();', '''_clipmap_rids.clear();
	_mobile_transforms.clear();
	_mobile_visibility.clear();
	_mobile_local_bounds.clear();
	_mobile_region_map.clear();
	_mobile_mode = 0;
	_mobile_writes = _mobile_skipped = _mobile_snap_count = 0;'''),
    ('// If clipmap target hasn\'t moved enough, skip', '''// The marker is set only by the benchmark/runtime opt-in. Full upstream
	// behavior remains available with mode 0; no editor/ocean changes.
	const bool probe = !Engine::get_singleton()->is_editor_hint() &&
			_terrain->get_mesher() == this && _terrain->has_meta("stock_native_mode");
	int mode = probe ? int(_terrain->get_meta("stock_native_mode", 0)) : 0;
	mode = CLAMP(mode, 0, 7);
	// Local bounds apply only to explicitly opted-in immutable terrain.
	if (!(mode & 2) || !bool(_terrain->get_meta("stock_static_bounds_verified", false))) {
		mode &= 3;
	}
	// Culling is valid only for finite NONE background, no tessellation.
	// Do not hide clipmap segments with any procedural background.
	if (_tessellation_level != 0 || _terrain->get_material().is_null() ||
			_terrain->get_material()->get_world_background() != Terrain3DMaterial::NONE) {
		mode &= 1;
	}
	const bool mode_changed = mode != _mobile_mode;
	if (mode_changed) {
		_mobile_mode = mode;
		_mobile_transforms.clear();
		_mobile_visibility.clear();
		_mobile_local_bounds.clear();
		_mobile_region_map.clear();
		_mobile_writes = _mobile_skipped = _mobile_snap_count = 0;
	}
	PackedInt32Array region_map;
	bool region_changed = false;
	if ((mode & 2) && _terrain->get_data()) {
		region_map = _terrain->get_data()->get_region_map();
		region_changed = region_map.size() != _mobile_region_map.size();
		if (!region_changed) {
			for (int i = 0; i < region_map.size(); i++) {
				if (region_map[i] != _mobile_region_map[i]) {
					region_changed = true;
					break;
				}
			}
		}
		_mobile_region_map = region_map;
	}
	// If clipmap target hasn't moved enough, skip'''),
    ('if (MAX(std::abs(_last_target_position.x - target_pos_2d.x), std::abs(_last_target_position.y - target_pos_2d.y)) < vertex_spacing) {','if (!mode_changed && !region_changed && MAX(std::abs(_last_target_position.x - target_pos_2d.x), std::abs(_last_target_position.y - target_pos_2d.y)) < vertex_spacing) {'),
    ('Vector3 pos = V3_ZERO;\n\tfor (int lod', '''Vector3 pos = V3_ZERO;
	int culled = 0;
	int local_bounds = 0;
	int total = 0;
	const bool terrain_visible = _terrain->is_visible_in_tree();
	const real_t region_world = _terrain->get_region_size() * _vertex_spacing;
	for (int lod'''),
    ('''				RS->instance_set_transform(mesh_array[instance], t);
				RS->instance_teleport(mesh_array[instance]);''','''				const RID rid = mesh_array[instance];
				total++;
				// Cache exact transforms, including edge/trim parity changes.
				if ((mode & 1) && _mobile_transforms.has(rid) &&
						Transform3D(_mobile_transforms[rid]) == t) {
					_mobile_skipped++;
				} else {
					RS->instance_set_transform(rid, t);
					RS->instance_teleport(rid);
					_mobile_writes++;
					if (mode & 1) {
						_mobile_transforms[rid] = t;
					}
				}
				if ((mode & 2) || mode_changed) {
					bool keep = true;
					if ((mode & 2) && region_world > 0.f && region_map.size() == 1024) {
						// Exact upstream mesh dimensions. Expand in XZ by four
						// current-LOD grid steps + two base samples to cover
						// geomorph shifts, seams and rounding at boundaries.
						int type = mesh;
						if (lod == 0) {
							if (mesh == TILE) type = STANDARD_TILE;
							else if (mesh == EDGE_A) type = STANDARD_EDGE_A;
							else if (mesh == EDGE_B) type = STANDARD_EDGE_B;
							else if (mesh == FILL_A) type = STANDARD_TRIM_A;
							else if (mesh == FILL_B) type = STANDARD_TRIM_B;
						}
						const RID mesh_rid = _mesh_rids[type];
						const AABB bounds = RS->mesh_get_custom_aabb(mesh_rid);
						const real_t pad = 4.f * lod_scale.x + 2.f * _vertex_spacing;
						const int x0 = MAX(-16, int(std::floor((t.origin.x - pad) / region_world)));
						const int z0 = MAX(-16, int(std::floor((t.origin.z - pad) / region_world)));
						const int x1 = MIN(15, int(std::floor((t.origin.x + bounds.size.x * lod_scale.x + pad) / region_world)));
						const int z1 = MIN(15, int(std::floor((t.origin.z + bounds.size.z * lod_scale.z + pad) / region_world)));
						keep = false;
						for (int z = z0; z <= z1 && !keep; z++) {
							for (int x = x0; x <= x1; x++) {
								if (region_map[(z + 16) * 32 + x + 16] != 0) {
									keep = true;
									break;
								}
							}
						}
						// Every stock instance inherits the whole world's height
						// span. Use the union of regions in its padded footprint.
						if ((mode & 4) && keep) {
							real_t lo = 0.f, hi = 0.f;
							bool valid = true;
							for (int z = z0; z <= z1 && valid; z++) {
								for (int x = x0; x <= x1; x++) {
									if (region_map[(z+16)*32+x+16] <= 0) continue;
									const Ref<Terrain3DRegion> region = _terrain->get_data()->get_region(Vector2i(x,z));
									if (region.is_null()) { valid = false; break; }
									const Vector2 range = region->get_height_range();
									if (!std::isfinite(range.x) || !std::isfinite(range.y) || range.x > range.y) { valid = false; break; }
									lo = MIN(lo, range.x);
									hi = MAX(hi, range.y);
								}
							}
							if (valid) {
								const real_t margin = MAX(1.f, _terrain->get_cull_margin());
								const real_t local_pad = pad / lod_scale.x;
								const AABB local(Vector3(-local_pad, lo-margin, -local_pad),
										Vector3(bounds.size.x+2.f*local_pad, hi-lo+2.f*margin, bounds.size.z+2.f*local_pad));
								if (!_mobile_local_bounds.has(rid) || AABB(_mobile_local_bounds[rid]) != local) {
									RS->instance_set_custom_aabb(rid, local);
									_mobile_local_bounds[rid] = local;
								}
								local_bounds++;
							} else {
								RS->instance_set_custom_aabb(rid, AABB());
								_mobile_local_bounds.erase(rid);
							}
						} else if (mode_changed || _mobile_local_bounds.has(rid)) {
							RS->instance_set_custom_aabb(rid, AABB());
							_mobile_local_bounds.erase(rid);
						}
					}
					if (mode_changed && !(mode & 4)) {
						RS->instance_set_custom_aabb(rid, AABB());
					}
					const bool show = keep && terrain_visible;
					if (!_mobile_visibility.has(rid) || bool(_mobile_visibility[rid]) != show) {
						RS->instance_set_visible(rid, show);
						_mobile_visibility[rid] = show;
					}
					culled += int(!keep);
				}'''),
    ('''	}
	return;
}

// Iterates over every instance of every mesh and updates all properties.''','''	}
	if (probe) {
		_mobile_snap_count++;
		Dictionary stats;
		stats["mode"] = mode;
		stats["tile_strips"] = _mobile_tile_strips;
		stats["instances"] = total;
		stats["culled"] = culled;
		stats["local_bounds"] = local_bounds;
		stats["transform_writes"] = int64_t(_mobile_writes);
		stats["transform_skipped"] = int64_t(_mobile_skipped);
		stats["snaps"] = int64_t(_mobile_snap_count);
		_terrain->set_meta("stock_native_stats", stats);
	}
	return;
}

// Iterates over every instance of every mesh and updates all properties.'''),
    ('LOG(INFO, "Updating all mesh instances for ", _clipmap_rids.size(), " LODs");','''LOG(INFO, "Updating all mesh instances for ", _clipmap_rids.size(), " LODs");
	// update() can change visibility for all instances. Force a fresh
	// culling pass even at a stationary target; cache cannot override it.
	_mobile_visibility.clear();
	reset_target_position();''')
])
print("NATIVE_PATCH_OK")
