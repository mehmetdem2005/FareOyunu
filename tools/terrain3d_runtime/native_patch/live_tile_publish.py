#!/usr/bin/env python3
"""R2b4a controlled live opt-in. Run after tile_transport.py.
No persisted flag and no user UI: lifecycle and device checks remain separate.
"""
from pathlib import Path
import sys
root=Path(sys.argv[1])
def edit(path,a,b):
    p=root/path
    s=p.read_text()
    if s.count(a)!=1:
        raise RuntimeError(f"Unexpected anchor {path}: {a!r}")
    p.write_text(s.replace(a,b))
edit("src/terrain_3d_data.h","GeneratedTexture _generated_height_maps;","GeneratedTexture _generated_height_maps;\n\tbool _tf_tile_requested=false;")
edit("src/terrain_3d_data.h","RID get_height_maps_rid() const { return _generated_height_maps.get_rid(); }",r"""RID get_height_maps_rid() const { return _generated_height_maps.get_rid(); }
	bool tf_height_is_tiled() const { return _generated_height_maps.tf_is_tiled(); }
	bool tf_set_height_tiled(bool enabled);""")
edit("src/terrain_3d_data.cpp","_generated_height_maps.create(_height_maps, tf_packed_rf);",r"""const Ref<Shader> tile_shader=tf_material.is_valid()?tf_material->get_shader_override():Ref<Shader>();
		const bool tile_supported=tf_packed_rf && tile_shader.is_valid() &&
			tile_shader->get_code().contains("TF_HEIGHT_TILE_ADDRESS_BEGIN") &&
			tile_shader->get_code().contains("_tf_height_tiled") &&
			_terrain->get_tessellation_level()==0 && _region_size==512;
		_generated_height_maps.create(_height_maps, tf_packed_rf, _tf_tile_requested && tile_supported);""")
edit("src/terrain_3d_data.cpp","void Terrain3DData::update_maps(const MapType p_map_type, const bool p_all_regions, const bool p_generate_mipmaps) {",r"""bool Terrain3DData::tf_set_height_tiled(bool enabled) {
	if (!_terrain || _region_locations.is_empty()) return false;
	_tf_tile_requested=enabled;
	update_maps(TYPE_HEIGHT,true,false);
	if (enabled && !tf_height_is_tiled()) _tf_tile_requested=false;
	return tf_height_is_tiled()==enabled;
}

void Terrain3DData::update_maps(const MapType p_map_type, const bool p_all_regions, const bool p_generate_mipmaps) {""")
edit("src/terrain_3d_data.cpp",'ClassDB::bind_method(D_METHOD("get_height_maps_rid"), &Terrain3DData::get_height_maps_rid);',r"""ClassDB::bind_method(D_METHOD("get_height_maps_rid"), &Terrain3DData::get_height_maps_rid);
	ClassDB::bind_method(D_METHOD("tf_height_is_tiled"), &Terrain3DData::tf_height_is_tiled);
	ClassDB::bind_method(D_METHOD("tf_set_height_tiled","enabled"), &Terrain3DData::tf_set_height_tiled);""")
edit("src/terrain_3d_material.cpp",'RS->material_set_param(p_material, "_height_maps", data->get_height_maps_rid());',r"""RS->material_set_param(p_material, "_height_maps", data->get_height_maps_rid());
			RS->material_set_param(p_material, "_tf_height_tiled", data->tf_height_is_tiled());""")
edit("src/terrain_3d_material.cpp",'RS->material_set_param(p_material, "_height_maps", _generated_dummy.get_rid());',r"""RS->material_set_param(p_material, "_height_maps", _generated_dummy.get_rid());
			RS->material_set_param(p_material, "_tf_height_tiled", false);""")
print("TF_LIVE_TILE_PUBLISH_PATCH_APPLIED")
