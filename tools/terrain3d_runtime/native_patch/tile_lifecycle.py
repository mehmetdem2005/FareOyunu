#!/usr/bin/env python3
"""R2b4c: conservative format lifecycle. Applied after live_tile_publish.py."""
from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,a,b):
    p=root/path
    s=p.read_text()
    if s.count(a)!=1:
        raise RuntimeError(f"Unexpected anchor {path}: {a!r}")
    p.write_text(s.replace(a,b))
edit("src/terrain_3d_data.h","bool tf_set_height_tiled(bool enabled);",r"""bool tf_set_height_tiled(bool enabled);
	void tf_disable_tiles_for_transition();""")
edit("src/terrain_3d_data.cpp","bool Terrain3DData::tf_set_height_tiled(bool enabled) {",r"""void Terrain3DData::tf_disable_tiles_for_transition() {
	const bool was_tiled=tf_height_is_tiled();
	_tf_tile_requested=false;
	// A shader change may also change the packed RF control-map contract.
	// Rebuild all arrays before the new shader is submitted.
	if (was_tiled && _terrain) update_maps(TYPE_MAX,true,false);
}

bool Terrain3DData::tf_set_height_tiled(bool enabled) {""")
edit("src/terrain_3d_data.cpp","void Terrain3DData::_clear() {","void Terrain3DData::_clear() {\n\t_tf_tile_requested=false;")
edit("src/terrain_3d_data.cpp","// Rebuild region map if dirty\n\tif (_region_map_dirty) {",r"""// Rebuild region map if dirty
	if (_region_map_dirty) {
		// Logical layer IDs can change even for bulk changes with
		// p_all_regions=false. Never reuse old tiled layer addressing.
		if (_tf_tile_requested || tf_height_is_tiled()) {
			_generated_height_maps.clear();
			_generated_control_maps.clear();
			_generated_color_maps.clear();
		}""")
edit("src/terrain_3d_data.cpp","// Get current region corners expressed in new region_size coordinates","tf_disable_tiles_for_transition();\n\n\t// Get current region corners expressed in new region_size coordinates")
# Distinguish actual override source changes from internal debug/checkered
# shader reinjection. The latter is triggered by normal map publication.
edit("src/terrain_3d_material.h","Terrain3D *_terrain = nullptr;","Terrain3D *_terrain = nullptr;\n\tString _tf_last_shader_source;")
edit("src/terrain_3d_material.cpp","\t_shader->set_code(_inject_editor_code(code));",r"""	// A checkered/debug reinjection leaves the raw shader source unchanged.
	// Only real source changes invalidate the tiled contract.
	if (_terrain && _terrain->get_material().ptr()==this && _terrain->get_data() &&
			_terrain->get_data()->tf_height_is_tiled() && code!=_tf_last_shader_source)
		_terrain->get_data()->tf_disable_tiles_for_transition();
	_tf_last_shader_source=code;
	_shader->set_code(_inject_editor_code(code));""")
edit("src/terrain_3d.cpp","void Terrain3D::set_material(const Ref<Terrain3DMaterial> &p_material) {\n\tSET_IF_DIFF",r"""void Terrain3D::set_material(const Ref<Terrain3DMaterial> &p_material) {
	if (_data && _material!=p_material) _data->tf_disable_tiles_for_transition();
	SET_IF_DIFF""")
edit("src/terrain_3d.cpp","void Terrain3D::set_tessellation_level(const int p_level) {\n\tSET_IF_DIFF",r"""void Terrain3D::set_tessellation_level(const int p_level) {
	if (_data && _tessellation_level!=CLAMP(p_level,0,6)) _data->tf_disable_tiles_for_transition();
	SET_IF_DIFF""")
print("TF_TILE_LIFECYCLE_PATCH_APPLIED")
