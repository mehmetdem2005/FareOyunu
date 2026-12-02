#!/usr/bin/env python3
"""Install exact upstream release and apply a small editor-only setup/measurement adapter."""
import hashlib, pathlib, shutil, sys, zipfile
archive=pathlib.Path(sys.argv[1])
root=pathlib.Path(sys.argv[2])
expected="51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243"
assert hashlib.sha256(archive.read_bytes()).hexdigest()==expected
with zipfile.ZipFile(archive) as z:
    roots=[x[:-len("terrain.gdextension")] for x in z.namelist() if x.endswith("addons/terrain_3d/terrain.gdextension")]
    assert len(roots)==1, roots
    prefix=roots[0]
    for entry in z.infolist():
        if not entry.filename.startswith(prefix) or entry.is_dir(): continue
        rel=pathlib.PurePosixPath(entry.filename[len(prefix):])
        assert not rel.is_absolute() and ".." not in rel.parts
        dest=root/"addons"/"terrain_3d"/rel
        dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_bytes(z.read(entry))
addon=root/"addons"/"terrain_3d"
for name in ["mobile_size_setup.gd","mobile_editor_tools.gd","mobile_shader_profile.gd","mobile_auto_profile.gd"]:
    shutil.copyfile(pathlib.Path(__file__).parent/name,addon/"src"/name)
(addon/"extras"/"shaders").mkdir(parents=True,exist_ok=True)
for shader_name in ["mobile_safe.gdshader","mobile_safe_v2.gdshader","mobile_safe_v2_single.gdshader"]:
    shutil.copyfile(pathlib.Path(__file__).parent/shader_name,addon/"extras"/"shaders"/shader_name)
p=addon/"src"/"editor_plugin.gd"
s=p.read_text()
def edit(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
edit("var export_plugin: EditorExportPlugin = ExportPlugin.new()", "var export_plugin: EditorExportPlugin = ExportPlugin.new()\nvar mobile_tools = preload(\"res://addons/terrain_3d/src/mobile_editor_tools.gd\").new()")
edit("\tadd_export_plugin(export_plugin)", "\tadd_export_plugin(export_plugin)\n\tmobile_tools.install(self)")
edit("\tremove_export_plugin(export_plugin)", "\tmobile_tools.uninstall()\n\tremove_export_plugin(export_plugin)")
edit("\t\tterrain = p_object\n", "\t\tterrain = p_object\n\t\tmobile_tools.prepare_empty(terrain)\n")
edit("var intersection_point: Vector3 = terrain.get_intersection(camera_pos, camera_dir, true)", """var intersection_point: Vector3
	# Region editing must remain possible beyond finite background.
	if editor.get_tool() == Terrain3DEditor.REGION and absf(camera_dir.y)>0.00001:
		var plane_t: float=-camera_pos.y/camera_dir.y
		intersection_point=camera_pos+plane_t*camera_dir if plane_t>=0.0 else Vector3(INF,INF,INF)
	else:
		intersection_point=mobile_tools.pick(terrain,camera_pos,camera_dir)""")
# Prevent a release over no hit from leaving a native stroke open.
edit("\t\treturn AFTER_GUI_INPUT_PASS\n\tmouse_global_position = intersection_point", "\t\tif p_event is InputEventMouseButton and p_event.is_released() and p_event.button_index==MOUSE_BUTTON_LEFT and editor.is_operating():\n\t\t\teditor.stop_operation()\n\t\t\treturn AFTER_GUI_INPUT_STOP\n\t\treturn AFTER_GUI_INPUT_PASS\n\tmouse_global_position = intersection_point")
p.write_text(s)
# 4.8 editor can lack the legacy display-scale key. Use safe automatic fallback.
ds=addon/"src"/"double_slider.gd"
src=ds.read_text()
old='var ds: int = es.get_setting("interface/editor/display_scale")'
assert src.count(old)==1
ds.write_text(src.replace(old,'var ds: int = int(es.get_setting("interface/editor/display_scale")) if es.has_setting("interface/editor/display_scale") else 0'))
assert any(".so" in x.name and "android" in str(x).lower() for x in addon.rglob("*"))
print("STOCK_RELEASE_OK",expected)
