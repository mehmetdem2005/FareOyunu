from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,pairs):
    p=root/path
    s=p.read_text()
    for old,new in pairs:
        if s.count(old)!=1: raise RuntimeError(f"{path}: anchor {old[:120]}")
        s=s.replace(old,new,1)
    p.write_text(s)
edit("src/terrain_3d_mesher.h",[
    ("bool _mobile_tile_strips = false;", """bool _mobile_tile_strips = false;
	bool _mobile_pair_tiles = false;
	PackedInt32Array _mobile_pair_lod0;
	PackedInt32Array _mobile_pair_lodn;""")
])
edit("src/terrain_3d_mesher.cpp",[
    ('LOG(INFO, "Generating all Mesh segments for clipmap of size ", _mesh_size);', '''_mobile_pair_tiles = !Engine::get_singleton()->is_editor_hint() &&
			_terrain->get_mesher() == this && _tessellation_level == 0 &&
			_mesh_size > 0 && (_mesh_size % 2 == 0) &&
			_terrain->get_material().is_valid() &&
			_terrain->get_material()->get_world_background() == Terrain3DMaterial::NONE &&
			bool(_terrain->get_meta("mobile_pair_tiles", false));
	LOG(INFO, "Generating all Mesh segments for clipmap of size ", _mesh_size);'''),
    ("_mesh_rids.push_back(_generate_mesh(Vector2i(_mesh_size * 4 + 4, 2), true));", """_mesh_rids.push_back(_generate_mesh(Vector2i(_mesh_size * 4 + 4, 2), true));
	// New mesh types 10 (alternating) and 11 (standard). Exact union
	// of two horizontal adjacent tiles, shared seam vertices.
	if (_mobile_pair_tiles) {
		_mesh_rids.push_back(_generate_mesh(Vector2i(_mesh_size*2, _mesh_size)));
		_mesh_rids.push_back(_generate_mesh(Vector2i(_mesh_size*2, _mesh_size), true));
	}"""),
    ("_mobile_tile_strips && p_size.x == p_size.y ? 4 : p_size.x", "_mobile_tile_strips && (p_size.x == p_size.y || (_mobile_pair_tiles && p_size.x == _mesh_size*2 && p_size.y == _mesh_size)) ? 4 : p_size.x"),
    ("_generate_offset_data();\n\tLOG(DEBUG, ", """_generate_offset_data();
	_mobile_pair_lod0.clear();
	_mobile_pair_lodn.clear();
	if (_mobile_pair_tiles) {
		// Merge only touching same-row tiles, never bridge fill/edge gaps.
		// Even mesh_size preserves both local vertex parity and diagonal.
		auto compact = [&](PackedVector3Array &positions, PackedInt32Array &paired) {
			PackedVector3Array result;
			PackedByteArray used;
			used.resize(positions.size());
			used.fill(0);
			for (int i=0; i<positions.size(); i++) {
				if (used[i]) continue;
				const Vector3 a=positions[i];
				int match=-1;
				Vector3 left=a;
				for (int j=i+1; j<positions.size(); j++) {
					if (used[j]) continue;
					const Vector3 b=positions[j];
					if (a.z==b.z && std::abs(a.x-b.x)==real_t(_mesh_size)) {
						match=j;
						if (b.x<a.x) left=b;
						break;
					}
				}
				used[i]=1;
				if (match>=0) used[match]=1;
				result.push_back(left);
				paired.push_back(int(match>=0));
			}
			positions=result;
		};
		compact(_tile_pos_lod_0,_mobile_pair_lod0);
		compact(_tile_pos,_mobile_pair_lodn);
	}
	LOG(DEBUG, """),
    ("int tile_amount = (level == 0) ? 16 : 12;", """int tile_amount = (level == 0) ? _tile_pos_lod_0.size() : _tile_pos.size();"""),
    ("RID tile_rid = RS->instance_create2(_mesh_rids[level == 0 ? STANDARD_TILE : TILE], _scenario);", """int type = level == 0 ? STANDARD_TILE : TILE;
			if (_mobile_pair_tiles && (level == 0 ? _mobile_pair_lod0[i] : _mobile_pair_lodn[i])) {
				type = level == 0 ? 11 : 10;
			}
			RID tile_rid = RS->instance_create2(_mesh_rids[type], _scenario);"""),
    ("const RID mesh_rid = _mesh_rids[type];", """if (_mobile_pair_tiles && mesh == TILE &&
								(lod == 0 ? _mobile_pair_lod0[instance] : _mobile_pair_lodn[instance])) {
							type = lod == 0 ? 11 : 10;
						}
						const RID mesh_rid = _mesh_rids[type];"""),
    ('stats["tile_strips"] = _mobile_tile_strips;', '''stats["tile_strips"] = _mobile_tile_strips;
		stats["pair_tiles"] = _mobile_pair_tiles;
		stats["tile_groups_lod0"] = _tile_pos_lod_0.size();
		stats["tile_groups_lodn"] = _tile_pos.size();''')
])
print("MOBILE_PAIR_TILES_OK")
