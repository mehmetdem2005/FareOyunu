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
    ("uint64_t _mobile_shape_hits = 0;", """uint64_t _mobile_fast_shapes = 0;
	uint64_t _mobile_fast_samples = 0;
	uint64_t _mobile_reference_samples = 0;
	uint64_t _mobile_reference_mismatches = 0;
	uint64_t _mobile_shape_hits = 0;""")
])
edit("src/terrain_3d_collision.cpp",[
    ("for (int z = 0; z < hshape_size; z++) {\n\t\tfor (int x = 0; x < hshape_size; x++) {", """// Immutable, hole-free runtime only. Reuse the already resolved region
	// and its RF image for all interior samples. Boundary shapes retain
	// original modified-height logic, including missing regions and NaNs.
	const int rs = _terrain->get_region_size();
	const Vector2i local = data->vgrid_to_pixelv(p_position);
	const bool eligible = !IS_EDITOR && !is_editor_mode() && is_dynamic_mode() &&
			bool(_terrain->get_meta("mobile_static_collision_cache",false)) &&
			bool(_terrain->get_meta("mobile_fast_rf_collision_verified",false)) &&
			_terrain->get_material().is_valid() &&
			_terrain->get_material()->get_world_background() == Terrain3DMaterial::NONE &&
			p_size > 0 && local.x >= 0 && local.y >= 0 &&
			local.x+p_size < rs && local.y+p_size < rs;
	Image *height_image = eligible ? region->get_map_ptr(Terrain3DData::TYPE_HEIGHT) : nullptr;
	const bool fast = height_image && height_image->get_format()==Image::FORMAT_RF &&
			height_image->get_width()==rs && height_image->get_height()==rs;
	const bool check = fast && bool(_terrain->get_meta("mobile_fast_rf_verify",false));
	if (fast) {
		_mobile_fast_shapes++;
		_mobile_fast_samples += uint64_t(hshape_size)*hshape_size;
	}
	// Write the rotated heightmap in consecutive memory order.
	for (int x = 0; x < hshape_size; x++) {
		for (int z = hshape_size-1; z >= 0; z--) {"""),
    ("real_t height = data->get_modified_height(p_position + Vector2i(x, z));", """real_t height;
			if (fast) {
				height = height_image->get_pixel(local.x+x,local.y+z).r;
				if (check) {
					const real_t reference = data->get_modified_height(p_position+Vector2i(x,z));
					_mobile_reference_samples++;
					if (!(height==reference || (std::isnan(height)&&std::isnan(reference)))) {
						_mobile_reference_mismatches++;
						height=reference;
					}
				}
			} else {
				height = data->get_modified_height(p_position + Vector2i(x,z));
			}"""),
    ('stats["hits"] = int64_t(_mobile_shape_hits);', '''stats["hits"] = int64_t(_mobile_shape_hits);
			stats["fast_rf_shapes"] = int64_t(_mobile_fast_shapes);
			stats["fast_rf_samples"] = int64_t(_mobile_fast_samples);
			stats["reference_samples"] = int64_t(_mobile_reference_samples);
			stats["reference_mismatches"] = int64_t(_mobile_reference_mismatches);'''),
    ("_mobile_shape_hits = _mobile_shape_misses = 0;", """_mobile_fast_shapes = _mobile_fast_samples = 0;
	_mobile_reference_samples = _mobile_reference_mismatches = 0;
	_mobile_shape_hits = _mobile_shape_misses = 0;""")
])
print("MOBILE_FAST_RF_COLLISION_OK")
