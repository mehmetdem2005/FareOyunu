"""Split editor-embedded Assets into immutable external runtime resources."""
from pathlib import Path
import re,sys
root=Path(sys.argv[1] if len(sys.argv)>1 else '.')
s=(root/'Kuzeydogu_Adasi.tscn').read_text()
start=s.index('[sub_resource type="StandardMaterial3D"');end=s.index('[node name="KuzeydoguAdasi"')
asset=s[start:end];mark=asset.index('[sub_resource type="Terrain3DAssets"');asset=asset[:mark]+'[resource]\n'+asset[mark:].split('\n',1)[1]
tex='\n'.join(x for x in s.splitlines() if x.startswith('[ext_resource type="Texture2D"'))
assert len(tex.splitlines())==56
for key,suffix in [('runtime','Runtime'),('runtime_astc','ASTC')]:
 path=f'northeast/paint/assets_{key}.tres'
 data='[gd_resource type="Terrain3DAssets" format=3]\n\n'+tex.replace('/runtime/',f'/{key}/')+'\n\n'+asset
 (root/path).write_text(data)
 scene=s[:start]+s[end:];scene='\n'.join(x for x in scene.splitlines() if not x.startswith('[ext_resource type="Texture2D"'))+'\n'
 scene=scene.replace('[gd_scene format=3]','[gd_scene format=3]\n\n[ext_resource type="Terrain3DAssets" path="res://'+path+'" id="runtime_assets"]')
 scene=scene.replace('assets = SubResource("Terrain3DAssets_i62hu")','assets = ExtResource("runtime_assets")').replace('free_editor_textures = false','free_editor_textures = true')
 (root/f'Kuzeydogu_Adasi_{suffix}.tscn').write_text(scene)
