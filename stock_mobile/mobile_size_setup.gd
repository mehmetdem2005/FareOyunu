@tool
extends RefCounted
const AutoMobile=preload("res://addons/terrain_3d/src/mobile_auto_profile.gd")
# Only configure an empty native terrain. Existing regions are never resized.
static func create_grid(t: Terrain3D, region_size: int, spacing: float, nx: int, nz: int, directory: String) -> Dictionary:
	if not is_instance_valid(t) or t.data==null or t.data.get_region_count()!=0 or not t.data_directory.is_empty():
		return {"ok":false,"message":"Yalnızca boş, kayıt dizini olmayan yeni arazi."}
	if region_size not in [64,128,256,512,1024,2048] or not is_finite(spacing) or spacing<.25 or spacing>10.0 or nx<1 or nz<1 or nx>16 or nz>16 or nx*nz>64:
		return {"ok":false,"message":"Geçersiz boyut; en fazla 64 bölge."}
	if not directory.begins_with("res://terrain_data/") or ".." in directory or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		return {"ok":false,"message":"Yeni, boş kayıt dizini gerekli."}
	# Bound initial allocation on mobile: 4 bytes each height/control/color,
	# color mips and GPU copies are additional. Never silently lower precision.
	if nx*nz*region_size*region_size>4194304:
		return {"ok":false,"message":"İlk oluşturma sınırı 4.19 milyon örnek; daha küçük başlangıç alanı seç."}
	var begin:=Time.get_ticks_usec()
	t.material.world_background=Terrain3DMaterial.NONE
	t.material.max_regions=64
	t.change_region_size(region_size)
	t.vertex_spacing=spacing
	if t.region_size!=region_size or not is_equal_approx(t.vertex_spacing,spacing):
		return {"ok":false,"message":"Native boyut ayarı doğrulanamadı."}
	var added: Array[Vector2i]=[]
	for z in range(nz):
		for x in range(nx):
			var loc:=Vector2i(x,z)
			if t.data.add_region_blank(loc,false)==null:
				for old in added:
					t.data.remove_regionl(old,false)
				t.data.update_maps(Terrain3DRegion.TYPE_MAX,true,false)
				return {"ok":false,"message":"Bölge eklenemedi; eklenenler geri alındı."}
			added.append(loc)
	var allocated:=Time.get_ticks_usec()
	t.data.update_maps(Terrain3DRegion.TYPE_MAX,true,false)
	var uploaded:=Time.get_ticks_usec()
	if t.data.get_region_count()!=nx*nz:
		return {"ok":false,"message":"Bölge sayısı doğrulanamadı."}
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))!=OK:
		return {"ok":false,"message":"Dizin oluşturulamadı; veriler bellekte, kaydetmeden kapatma."}
	t.data_directory=directory
	t.save_16_bit=false
	t.data.save_directory(directory)
	var profile:=AutoMobile.configure_new(t,true)
	return {"ok":true,"auto_mobile":profile,"message":"%d bölge · %.2f × %.2f m"%[nx*nz,nx*region_size*spacing,nz*region_size*spacing],"allocate_us":allocated-begin,"upload_us":uploaded-allocated,"save_us":Time.get_ticks_usec()-uploaded}
