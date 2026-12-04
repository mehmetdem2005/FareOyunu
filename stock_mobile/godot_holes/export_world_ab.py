#!/usr/bin/env python3
"""Export two identical V5.12+P6 game packages; only motor libraries differ.
Input is user's complete P6 ZIP (recombine split ZIP first); no world generation.
Uses the exact Godot editor and Android export-tool CI bundle.
Outputs only after both APKs pass signing, manifest and resource equality checks.
"""
import argparse, hashlib, json, os, pathlib, shutil, subprocess, zipfile
P=pathlib.Path
def sha(p):return hashlib.sha256(P(p).read_bytes()).hexdigest()
def run(*argv,**kwargs):
    print("+",*map(str,argv),flush=True)
    subprocess.run([str(x) for x in argv],check=True,**kwargs)
def manifest(z,prefix):
    return {i.filename:hashlib.sha256(z.read(i)).hexdigest() for i in z.infolist() if i.filename.startswith(prefix) and not i.is_dir()}
def main():
    a=argparse.ArgumentParser()
    for arg in ("source","godot","tools","work","out"):a.add_argument("--"+arg,type=P,required=True)
    a=a.parse_args()
    for k,v in vars(a).items():setattr(a,k,v.resolve())
    assert not a.work.exists(),"Use a new empty working directory"
    a.work.mkdir(parents=True)
    a.out.mkdir(parents=True,exist_ok=True)
    assert not list(a.out.glob("*.apk")),"Use empty output directory"
    project=a.work/"project";project.mkdir()
    with zipfile.ZipFile(a.source) as z:
        assert z.testzip() is None
        assert all(not P(n).is_absolute() and ".." not in P(n).parts for n in z.namelist())
        z.extractall(project)
    assert (project/"gameplay/Survival.tscn").is_file()
    assert len(list((project/"northeast/collision_cache").glob("*.bin")))==9
    assert len(list((project/"northeast/paint/runtime").glob("*.res")))==56
    assert not (project/"northeast/paint/runtime_astc").exists() or not list((project/"northeast/paint/runtime_astc").glob("*.res"))
    native=project/"addons/terrain_3d/bin/libterrain.android.debug.arm64.so"
    assert sha(native)=="e76421115f6d926446ecdd7d0b7fc203dcf72892cb63b4be8f1ec02e49b0ef7e"
    game_sources={str(p.relative_to(project)):sha(p) for p in sorted((project/"gameplay").rglob("*")) if p.is_file() and p.suffix not in (".import",".uid")}
    raw_sources={str(p.relative_to(project)):sha(p) for p in sorted((project/"northeast").rglob("*")) if p.is_file() and p.suffix not in (".import",".uid")}
    # Required only for Android exporter; existing raw .res arrays unchanged.
    cfg=project/"project.godot"
    s=cfg.read_text()
    assert 'renderer/rendering_method="mobile"' in s
    assert 'scaling_3d/scale=0.75' in s
    assert 'run/main_scene="res://gameplay/Survival.tscn"' in s
    if "textures/vram_compression/import_etc2_astc" not in s:
        s=s.replace("[rendering]","[rendering]\ntextures/vram_compression/import_etc2_astc=true",1)
    # Do not initialize editor-only plugin in isolated export/import environment.
    s=s.replace('enabled=PackedStringArray("res://addons/terrain_3d/plugin.cfg")','enabled=PackedStringArray()')
    cfg.write_text(s)
    sdk=a.tools/"sdk";bt=sdk/"build-tools/36.1.0"
    for required in ("platform-tools","build-tools/36.1.0","platforms/android-36","cmdline-tools/latest"):
        assert (sdk/required).is_dir(),f"Missing real Android SDK package {required}"
    for p in [bt/"aapt",bt/"apksigner",bt/"zipalign",sdk/"platform-tools/adb"]:p.chmod(0o755)
    config=a.work/"config/godot";config.mkdir(parents=True)
    java=P(shutil.which("java")).resolve().parent.parent
    (config/"editor_settings-4.8.tres").write_text('[gd_resource type="EditorSettings" format=3]\n[resource]\nexport/android/android_sdk_path = "'+str(sdk)+'"\nexport/android/java_sdk_path = "'+str(java)+'"\n')
    env=dict(os.environ,XDG_CONFIG_HOME=str(config.parent),XDG_DATA_HOME=str(a.work/"data"),XDG_CACHE_HOME=str(a.work/"cache"),ANDROID_HOME=str(sdk),ANDROID_SDK_ROOT=str(sdk),JAVA_HOME=str(java),GODOT_SILENCE_ROOT_WARNING="1")
    version=subprocess.check_output([str(a.godot),"--version"],text=True).strip()
    assert "4.8.rc1.official.7c97c2977" in version,version
    run(a.godot,"--headless","--path",project,"--editor","--import","--quit",env=env)
    key=a.work/"test.keystore"
    run("keytool","-genkeypair","-keystore",key,"-storepass","android","-keypass","android","-alias","androiddebugkey","-dname","CN=Fare World AB Test","-keyalg","RSA","-keysize","2048","-validity","3650")
    completed={}
    for mode in ("official","patched"):
        template=a.tools/"templates"/(mode+".apk")
        preset=f"""[preset.0]
name="Android"
platform="Android"
runnable=true
advanced_options=true
export_filter="all_resources"
include_filter="*.bin,*.json,*.ok"
exclude_filter=""
export_path=""
script_export_mode=0
[preset.0.options]
custom_template/debug="{template}"
gradle_build/use_gradle_build=false
package/unique_name="com.fare.worldab.p6.{mode}"
package/name="Fare P6 {mode}"
package/signed=false
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
"""
        (project/"export_presets.cfg").write_text(preset)
        unsigned=a.work/(mode+"-unsigned.apk")
        fixed=a.work/(mode+"-fixed.apk")
        aligned=a.work/(mode+"-aligned.apk")
        signed=a.work/("Fare_P6_"+mode+".apk")
        run(a.godot,"--headless","--path",project,"--export-debug","Android",unsigned,env=env)
        run("python3",a.tools/"fix_manifest.py",unsigned,fixed)
        run(bt/"zipalign","-f","-P","16","4",fixed,aligned)
        run(bt/"apksigner","sign","--v1-signing-enabled","true","--v2-signing-enabled","true","--v3-signing-enabled","true","--v4-signing-enabled","false","--ks",key,"--ks-pass","pass:android","--key-pass","pass:android","--out",signed,aligned,env=env)
        run(bt/"apksigner","verify","--verbose","--min-sdk-version","29","--max-sdk-version","29",signed,env=env)
        run(bt/"zipalign","-c","-P","16","4",signed)
        badging=subprocess.check_output([str(bt/"aapt"),"dump","badging",str(signed)],text=True)
        assert "sdkVersion:'24'" in badging and "native-code: 'arm64-v8a'" in badging and f"com.fare.worldab.p6.{mode}" in badging
        with zipfile.ZipFile(signed) as z, zipfile.ZipFile(template) as t:
            assert z.testzip() is None
            assets=manifest(z,"assets/")
            libs=manifest(z,"lib/")
            for lib in ("libgodot_android.so","libc++_shared.so"):
                name="lib/arm64-v8a/"+lib
                assert z.read(name)==t.read(name)
            ext=[k for k in libs if "libterrain" in k]
            assert len(ext)==1 and libs[ext[0]]==sha(native)
            # Android's sparse PCK keeps each exported source as assets/...
            for rel,digest in raw_sources.items():
                if rel.startswith(("northeast/collision_cache/","northeast/paint/runtime/")) and P(rel).suffix in (".bin",".json",".res"):
                    assert assets.get("assets/"+rel)==digest,rel
            for rel,digest in game_sources.items():
                if P(rel).suffix in (".bin",".json",".ok"):
                    assert assets.get("assets/"+rel)==digest,rel
            completed[mode]={"file":str(signed),"sha256":sha(signed),"assets":assets,"libs":libs,"size":signed.stat().st_size}
    assert completed["official"]["assets"]==completed["patched"]["assets"],"Game payload differs; do not release"
    ol=completed["official"]["libs"];pl=completed["patched"]["libs"]
    assert ol.keys()==pl.keys()
    assert ol["lib/arm64-v8a/libgodot_android.so"]!=pl["lib/arm64-v8a/libgodot_android.so"]
    assert all(ol[k]==pl[k] for k in ol if k not in ("lib/arm64-v8a/libgodot_android.so","lib/arm64-v8a/libc++_shared.so"))
    for mode,row in completed.items():
        p=P(row["file"]);shutil.copy2(p,a.out/p.name)
        row["file"]=p.name
    (a.out/"WORLD_AB_EVIDENCE.json").write_text(json.dumps({"source_zip_sha256":sha(a.source),"source_native_sha256":sha(native),"godot_editor":version,"game_assets_identical":True,"device_tested":False,"variants":completed},indent=2))
    print("FARE_FULL_WORLD_AB_PACKAGE_PASS")
if __name__=="__main__":main()
