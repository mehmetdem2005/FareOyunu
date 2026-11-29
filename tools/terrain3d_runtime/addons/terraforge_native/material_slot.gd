@tool
extends RefCounted
const MAX_ACTIVE:=6
const ROOT:="res://materials/library"
static func apply(node: Node3D, category: String, id: String, meters: float, depth: float, rough: float) -> String:
	if not is_instance_valid(node) or not is_finite(meters) or meters<0.02 or meters>200.0 or not is_finite(depth) or depth<0.0 or depth>2.0 or not is_finite(rough) or absf(rough)>1.0:
		return "Geçersiz arazi veya materyal ayarı."
	if not category.is_valid_identifier() or not id.is_valid_identifier():
		return "Geçersiz katalog kimliği."
	var assets: Object=node.get("assets")
	var material: Object=node.get("material")
	if assets==null or material==null or not ClassDB.can_instantiate("Terrain3DTextureAsset"):
		return "Native materyal sistemi hazır değil."
	var shader: Shader=material.get("shader_override") as Shader
	if shader==null or shader.resource_path!="res://shaders/world_surface.gdshader":
		return "Bu shader önizleme modunu desteklemiyor."
	var count:=int(assets.call("get_texture_count"))
	var slot: int=-1
	for i in range(count):
		var old: Object=assets.call("get_texture_asset",i)
		if old==null or not str(old.call("get_asset_name")).begins_with("TF:"):
			return "Mevcut özel materyaller korunuyor; bu aday yalnızca TerraForge slotlarını destekler."
		if str(old.call("get_asset_name"))=="TF:"+id:
			slot=i
	if slot<0:
		if count>=MAX_ACTIVE:
			return "6 aktif materyal sınırı doldu."
		var folder:=ROOT.path_join(category).path_join(id)
		var output:=str(node.get("data_directory")).path_join("surfaces")
		if not output.begins_with("res://") or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))!=OK:
			return "Materyal kayıt dizini hazır değil."
		var textures: Array[Texture2D]=[]
		for kind: String in ["albedo_height","normal_roughness"]:
			var image:=ResourceLoader.load(folder.path_join(kind+"_mips.res"),"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
			if image==null or image.get_size()!=Vector2i(1024,1024) or image.get_format()!=Image.FORMAT_RGBA8 or image.get_mipmap_count()!=10:
				return "PBR kaynağı eksik veya bozuk."
			var tex:=ImageTexture.create_from_image(image)
			if tex==null or tex.get_image().get_data()!=image.get_data():
				return "Doku yükleme doğrulanamadı."
			var path:=output.path_join("pbr_"+id+"_"+kind+"_"+Crypto.new().generate_random_bytes(6).hex_encode()+".res")
			if ResourceSaver.save(tex,path,ResourceSaver.FLAG_COMPRESS)!=OK:
				return "Doku kaydedilemedi."
			var saved:=ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
			if saved==null or saved.get_image().get_data()!=image.get_data():
				return "Doku yeniden yükleme doğrulanamadı."
			textures.append(saved)
		var asset:=ClassDB.instantiate("Terrain3DTextureAsset") as Resource
		if asset==null:
			return "Native slot oluşturulamadı."
		asset.call("set_id",count)
		asset.call("set_asset_name","TF:"+id)
		asset.call("set_albedo_texture",textures[0])
		asset.call("set_normal_texture",textures[1])
		asset.call("set_uv_scale",2.0/meters)
		asset.call("set_normal_depth",depth)
		asset.call("set_roughness",rough)
		assets.call("set_texture_asset",count,asset)
		slot=count
		if int(assets.call("get_texture_count"))!=count+1:
			return "Native slot eklenemedi."
	var selected: Object=assets.call("get_texture_asset",slot)
	if selected==null:
		return "Native slot bulunamadı."
	selected.call("set_uv_scale",2.0/meters)
	selected.call("set_normal_depth",depth)
	selected.call("set_roughness",rough)
	var ar: RID=assets.call("get_albedo_array_rid")
	var nr: RID=assets.call("get_normal_array_rid")
	if not ar.is_valid() or not nr.is_valid():
		return "Native doku dizisi hazır değil."
	material.call("set_shader_param","tf_active_material_count",int(assets.call("get_texture_count")))
	material.call("set_shader_param","tf_pbr_preview_slot",slot)
	return ""
