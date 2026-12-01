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
    ("uint64_t _mobile_shape_hits = 0;", """// Mirror owned shape state; only queried by immutable opt-in runtime.
	bool _mobile_server_mirror = false;
	std::vector<Vector3> _mobile_shape_positions;
	std::vector<uint8_t> _mobile_shape_disabled;
	std::vector<RID> _mobile_shape_rids;
	mutable uint64_t _mobile_position_reads_avoided = 0;
	uint64_t _mobile_disable_writes_avoided = 0;
	uint64_t _mobile_rid_reads_avoided = 0;
	uint64_t _mobile_shape_hits = 0;""")
])
edit("src/terrain_3d_collision.cpp",[
    ("PS->body_set_shape_disabled(_static_body_rid, p_shape_id, p_disabled);", """const bool valid = p_shape_id >= 0 && size_t(p_shape_id) < _mobile_shape_disabled.size();
		if (_mobile_server_mirror && valid && bool(_mobile_shape_disabled[p_shape_id]) == p_disabled) {
			_mobile_disable_writes_avoided++;
			return;
		}
		PS->body_set_shape_disabled(_static_body_rid, p_shape_id, p_disabled);
		if (valid) _mobile_shape_disabled[p_shape_id] = uint8_t(p_disabled);"""),
    ("PS->body_set_shape_transform(_static_body_rid, p_shape_id, p_xform);", """PS->body_set_shape_transform(_static_body_rid, p_shape_id, p_xform);
		if (p_shape_id >= 0 && size_t(p_shape_id) < _mobile_shape_positions.size()) {
			_mobile_shape_positions[p_shape_id] = p_xform.origin;
		}"""),
    ("return PS->body_get_shape_transform(_static_body_rid, p_shape_id).origin;", """if (_mobile_server_mirror && p_shape_id >= 0 && size_t(p_shape_id) < _mobile_shape_positions.size()) {
			_mobile_position_reads_avoided++;
			return _mobile_shape_positions[p_shape_id];
		}
		return PS->body_get_shape_transform(_static_body_rid, p_shape_id).origin;"""),
    ("RID shape_rid = PS->body_get_shape(_static_body_rid, p_shape_id);", """RID shape_rid;
		if (_mobile_server_mirror && p_shape_id >= 0 && size_t(p_shape_id) < _mobile_shape_rids.size()) {
			shape_rid = _mobile_shape_rids[p_shape_id];
			_mobile_rid_reads_avoided++;
		} else {
			shape_rid = PS->body_get_shape(_static_body_rid, p_shape_id);
		}"""),
    ("PS->body_add_shape(_static_body_rid, shape_rid, xform, true);", """PS->body_add_shape(_static_body_rid, shape_rid, xform, true);
			_mobile_shape_positions.push_back(xform.origin);
			_mobile_shape_disabled.push_back(1);
			_mobile_shape_rids.push_back(shape_rid);"""),
    ("if (p_rebuild || !cache_enabled) {", """_mobile_server_mirror = cache_enabled &&
				_mobile_shape_positions.size() == _mobile_shape_disabled.size() &&
				_mobile_shape_positions.size() == _mobile_shape_rids.size();
		if (p_rebuild || !cache_enabled) {"""),
    ('stats["hits"] = int64_t(_mobile_shape_hits);', '''stats["hits"] = int64_t(_mobile_shape_hits);
			stats["position_reads_avoided"] = int64_t(_mobile_position_reads_avoided);
			stats["disable_writes_avoided"] = int64_t(_mobile_disable_writes_avoided);
			stats["rid_reads_avoided"] = int64_t(_mobile_rid_reads_avoided);'''),
    ("_mobile_shape_cache.clear();\n\t_mobile_shape_hits = _mobile_shape_misses = 0;", """_mobile_shape_cache.clear();
	_mobile_server_mirror = false;
	_mobile_shape_positions.clear();
	_mobile_shape_disabled.clear();
	_mobile_shape_rids.clear();
	_mobile_position_reads_avoided = _mobile_disable_writes_avoided = _mobile_rid_reads_avoided = 0;
	_mobile_shape_hits = _mobile_shape_misses = 0;""")
])
edit("src/terrain_3d_mesher.cpp",[
    ("int culled = 0;\n\tint local_bounds", """// Cache identical mesh AABBs within this snap only. No stale bounds
	// across edits, rebuilds or changes to the rendering server.
	Dictionary snap_mesh_bounds;
	int bounds_reads = 0;
	int bounds_reuses = 0;
	int culled = 0;
	int local_bounds"""),
    ("const AABB bounds = RS->mesh_get_custom_aabb(mesh_rid);", """AABB bounds;
						if (snap_mesh_bounds.has(mesh_rid)) {
							bounds = AABB(snap_mesh_bounds[mesh_rid]);
							bounds_reuses++;
						} else {
							bounds = RS->mesh_get_custom_aabb(mesh_rid);
							snap_mesh_bounds[mesh_rid] = bounds;
							bounds_reads++;
						}"""),
    ('stats["prefix_queries"] = int64_t(_mobile_prefix_queries);', '''stats["prefix_queries"] = int64_t(_mobile_prefix_queries);
		stats["snap_bounds_reads"] = bounds_reads;
		stats["snap_bounds_reuses"] = bounds_reuses;''')
])
print("MOBILE_SERVER_REUSE_OK")
