from pathlib import Path
import json, re, shutil, sys
root=Path(sys.argv[1])/"src"
here=Path(__file__).resolve().parent
shutil.copyfile(here/"fare_native_profiler.h",root/"fare_native_profiler.h")
stages=json.loads("{\"terrain_3d.cpp\":{\"Terrain3D::__physics_process\":\"terrain_physics_tick\",\"Terrain3D::_initialize\":\"terrain_initialize\",\"Terrain3D::_setup_terrain_mesher\":\"terrain_mesher_setup\",\"Terrain3D::_setup_ocean_mesher\":\"ocean_mesher_setup\",\"Terrain3D::_setup_displacement_buffer\":\"displacement_setup\",\"Terrain3D::_update_displacement_buffer\":\"displacement_update\",\"Terrain3D::snap\":\"terrain_snap\",\"Terrain3D::get_raycast_result\":\"terrain_raycast\",\"Terrain3D::get_intersection\":\"terrain_intersection\"},\"terrain_3d_mesher.cpp\":{\"Terrain3DMesher::snap\":\"clipmap_snap\",\"Terrain3DMesher::_generate_mesh_types\":\"mesh_types\",\"Terrain3DMesher::_generate_mesh\":\"mesh_generate\",\"Terrain3DMesher::_instantiate_mesh\":\"mesh_upload_commands\",\"Terrain3DMesher::_generate_clipmap\":\"clipmap_generate\",\"Terrain3DMesher::_generate_offset_data\":\"clipmap_offsets\",\"Terrain3DMesher::update\":\"mesh_instance_update\",\"Terrain3DMesher::update_aabbs\":\"mesh_aabb_update\",\"Terrain3DMesher::_clear_clipmap\":\"clipmap_clear\"},\"terrain_3d_collision.cpp\":{\"Terrain3DCollision::update\":\"collision_update\",\"Terrain3DCollision::build\":\"collision_build\",\"Terrain3DCollision::_get_shape_data\":\"collision_heightfield\",\"Terrain3DCollision::_shape_set_data\":\"collision_shape_upload\",\"Terrain3DCollision::_shape_set_transform\":\"collision_transform\",\"Terrain3DCollision::_shape_set_disabled\":\"collision_visibility\",\"Terrain3DCollision::_shape_get_position\":\"collision_position_read\"},\"terrain_3d_data.cpp\":{\"Terrain3DData::load_directory\":\"region_directory_load\",\"Terrain3DData::load_region\":\"region_load\",\"Terrain3DData::update_maps\":\"map_update\",\"Terrain3DData::get_normal\":\"normal_query\",\"Terrain3DData::get_surface_height\":\"surface_height_query\",\"Terrain3DData::get_modified_height\":\"modified_height_query\",\"Terrain3DData::get_texture_id\":\"texture_id_query\",\"Terrain3DData::get_mesh_vertex_height\":\"mesh_height_query\",\"Terrain3DData::calc_height_range\":\"height_range\",\"Terrain3DData::add_region\":\"region_add\"},\"terrain_3d_data.h\":{\"Terrain3DData::get_height\":\"height_query\"},\"terrain_3d_material.cpp\":{\"Terrain3DMaterial::_generate_shader_code\":\"shader_source_generate\",\"Terrain3DMaterial::_update_shader\":\"shader_update_cpu\",\"Terrain3DMaterial::_update_uniforms\":\"uniform_update\",\"Terrain3DMaterial::update\":\"material_update\",\"Terrain3DMaterial::set_shader_param\":\"shader_param\"},\"terrain_3d_instancer.cpp\":{\"Terrain3DInstancer::_process_updates\":\"instancer_update\",\"Terrain3DInstancer::_update_mmi_by_region\":\"instancer_region\",\"Terrain3DInstancer::_create_multimesh\":\"instancer_multimesh\",\"Terrain3DInstancer::update_mmis\":\"instancer_update_mmis\"}}")
coverage=[]
def unique(s,old,new,description):
    if s.count(old)!=1: raise RuntimeError(f"{description}: expected one anchor, got {s.count(old)}")
    return s.replace(old,new,1)
for filename,methods in stages.items():
    p=root/filename
    s=p.read_text()
    # Match only definitions at the beginning of a line. Fail closed on any drift.
    for method,stage in methods.items():
        pattern=r"(?m)^[^\n;{}]*\b"+re.escape(method)+r"\([^;{}]*?\)\s*(?:const\s*)?\{"
        matches=list(re.finditer(pattern,s))
        if len(matches)!=1: raise RuntimeError(f"{filename}: {method}: {len(matches)} matches")
        at=matches[0].end()
        s=s[:at]+"\n\tFARE_PROFILE("+stage+");"+s[at:]
        coverage.append({"file":filename,"method":method,"stage":stage})
    s='#include "fare_native_profiler.h"\n'+s
    p.write_text(s)
# Instrument server submission calls without changing expressions or branch conditions.
for filename, mappings in {
    "terrain_3d_mesher.cpp":{"RS->instance_set_transform":"render_transform_submit","RS->instance_set_visible":"render_visibility_submit","RS->instance_set_custom_aabb":"render_aabb_submit"},
    "terrain_3d_collision.cpp":{"PS->shape_set_data":"collision_shape_data_submit"}
}.items():
    p=root/filename; s=p.read_text()
    for api,stage in mappings.items():
        pattern=r"(?m)^(\s*)("+re.escape(api)+r"\([^;\n]*\);)[ \t]*$"
        def wrap(m):
            indent=m.group(1)
            return indent+"{ FARE_PROFILE("+stage+"); "+m.group(2)+" }"
        s,n=re.subn(pattern,wrap,s)
        if not n: raise RuntimeError(f"missing submission anchor: {api}")
        coverage.append({"file":filename,"method":api,"stage":stage,"sites":n})
    p.write_text(s)
# Sub-phases: scope the existing bounded loops without changing control flow.
p=root/"terrain_3d_mesher.cpp"; s=p.read_text()
s=unique(s,"if ((mode & 2) && _terrain->get_data()) {","if ((mode & 2) && _terrain->get_data()) {\n\t\tFARE_PROFILE(clipmap_region_scan);","region scan")
s=unique(s,"Vector3 pos = V3_ZERO;\n\t// Cache identical mesh AABBs","FARE_PROFILE(clipmap_instance_loop);\n\tVector3 pos = V3_ZERO;\n\t// Cache identical mesh AABBs","clipmap loop")
p.write_text(s)
coverage += [{"file":p.name,"stage":"clipmap_region_scan"},{"file":p.name,"stage":"clipmap_instance_loop"}]
p=root/"terrain_3d_collision.cpp"; s=p.read_text()
s=unique(s,"if (cache_enabled && _mobile_shape_cache.has(shape_pos)) {","if (cache_enabled && _mobile_shape_cache.has(shape_pos)) {\n\t\t\t\tFARE_PROFILE(collision_cache_lookup);","cache hit")
p.write_text(s); coverage.append({"file":p.name,"stage":"collision_cache_lookup","note":"hit retrieval only"})
p=root/"terrain_3d.h"; s=p.read_text()
s=unique(s,"protected:\n","public:\n\tvoid set_native_profiler_enabled(bool p_enabled);\n\tDictionary get_native_profiler_snapshot();\n\nprotected:\n","profiler API")
p.write_text(s)
p=root/"terrain_3d.cpp"; s=p.read_text()
s=unique(s,"void Terrain3D::_bind_methods() {","void Terrain3D::_bind_methods() {\n\tClassDB::bind_method(D_METHOD(\"set_native_profiler_enabled\", \"enabled\"), &Terrain3D::set_native_profiler_enabled);\n\tClassDB::bind_method(D_METHOD(\"get_native_profiler_snapshot\"), &Terrain3D::get_native_profiler_snapshot);","profiler bindings")
s+='\n'+(here/"fare_native_profiler_api.inc").read_text()
p.write_text(s)
(root.parent/"fare_profiler_coverage.json").write_text(json.dumps(coverage,indent=2))
print("FARE_NATIVE_PATCH_OK",len(coverage))
