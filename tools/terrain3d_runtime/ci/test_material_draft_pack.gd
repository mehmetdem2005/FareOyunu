extends SceneTree
const Pack=preload("res://addons/terraforge_native/material_draft_pack.gd")
func fail(reason: String) -> void:
	push_error("TF_DRAFT_PACK_FAIL "+reason)
	quit(1)
func fixture(r: int,g: int,b: int,a: int) -> Image:
	var bytes:=PackedByteArray()
	for i in range(21): # 4x4, 2x2, 1x1; each distinct authored mip/sample
		bytes.append_array(PackedByteArray([r+i,g+i,b+i,a+i]))
	return Image.create_from_data(4,4,true,Image.FORMAT_RGBA8,bytes)
func _initialize() -> void:
	var a:=fixture(10,20,30,40)
	var n:=fixture(100,110,120,130)
	var original_a:=a.get_data()
	var original_n:=n.get_data()
	var identity: Dictionary=Pack.pack(a,n)
	if not identity["ok"] or identity["albedo_height"].get_data()!=original_a or identity["normal_roughness"].get_data()!=original_n:
		fail("identity")
		return
	var r:=fixture(60,70,80,90)
	var h:=fixture(50,60,70,80)
	var out: Dictionary=Pack.pack(a,n,{"roughness":r,"height":h},{"flip_green":true,"invert_height":true,"rough_multiplier":2.0})
	if not out["ok"]:
		fail("replacement")
		return
	var aa: PackedByteArray=out["albedo_height"].get_data()
	var nn: PackedByteArray=out["normal_roughness"].get_data()
	for i in range(21):
		var j:=i*4
		if aa[j]!=10+i or aa[j+1]!=20+i or aa[j+2]!=30+i or aa[j+3]!=205-i or nn[j]!=100+i or nn[j+1]!=145-i or nn[j+2]!=120+i or nn[j+3]!=120+2*i:
			fail("cross-channel or mip corruption")
			return
	var neutral: Dictionary=Pack.pack(a,n,{},{"albedo":false,"normal":false,"height":false,"roughness":false})
	if not neutral["ok"] or neutral["albedo_height"].get_data().slice(0,4)!=PackedByteArray([188,188,188,128]) or neutral["normal_roughness"].get_data().slice(0,4)!=PackedByteArray([128,128,255,128]):
		fail("neutral")
		return
	if Pack.pack(a,n,{"ao":r})["ok"] or Pack.pack(a,n,{},{"detail":true})["ok"] or Pack.pack(a,n,{},{"rough_multiplier":NAN})["ok"] or Pack.pack(a,n,{"height":Image.create(2,2,false,Image.FORMAT_RGBA8)})["ok"]:
		fail("reject unsupported or invalid")
		return
	if a.get_data()!=original_a or n.get_data()!=original_n:
		fail("source mutation")
		return
	print("TF_DRAFT_PACK_OK identity=true channels=true mips=3 texels=21 neutral=true reject=true sources_unchanged=true")
	quit(0)
