@tool
extends EditorInspectorPlugin
const ROOT="res://materials/library"
var owner_plugin: EditorPlugin

func _can_handle(object: Object) -> bool:
	return object!=null and object.is_class("Terrain3DTextureAsset") and str(object.call("get_asset_name")).begins_with("TF:")

func _folder(id: String) -> String:
	if not id.is_valid_identifier():
		return ""
	for category: String in ["forest","soil","coast","gravel","rock","vegetation"]:
		var path: String=ROOT.path_join(category).path_join(id)
		if FileAccess.file_exists(path.path_join("original_sources.json")):
			return path
	return ""

# Inspector is a source viewer, not a fake editable PBR slot.
# Suppress misleading RGBA previews only when we can actually show source maps.
func _parse_property(object: Object,_type: Variant.Type,name: String,_hint_type: PropertyHint,_hint_string: String,_usage_flags: int,_wide: bool) -> bool:
	if not _can_handle(object):
		return false
	return name in ["albedo_texture","normal_texture"] and not _folder(str(object.call("get_asset_name")).trim_prefix("TF:")).is_empty()

func source_image(folder: String,kind: String,limit: int=128) -> Image:
	var meta: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("original_sources.json")))
	if not meta is Dictionary:
		return null
	var record: Dictionary=meta.get("maps",{}).get(kind,{})
	if record.get("status")!="verified":
		return null
	var rel: String=str(record.get("canonical",record.get("original","")))
	if rel.is_empty() or not rel.begins_with("originals/") or ".." in rel:
		return null
	var image:=Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(folder.path_join(rel)))!=OK or image.is_empty():
		return null
	# Display only: strip packed transparency and never overwrite source data.
	image.convert(Image.FORMAT_RGB8)
	if image.get_width()>limit or image.get_height()>limit:
		image.resize(limit,limit,Image.INTERPOLATE_LANCZOS)
	return image

func _parse_begin(object: Object) -> void:
	var id: String=str(object.call("get_asset_name")).trim_prefix("TF:")
	var folder:=_folder(id)
	var panel:=VBoxContainer.new()
	panel.add_theme_constant_override("separation",8)
	var title:=Label.new()
	title.text="TerraForge • "+id
	panel.add_child(title)
	var open:=Button.new()
	open.text="Materyal stüdyosunu aç"
	open.custom_minimum_size.y=44
	panel.add_child(open)
	open.pressed.connect(func():
		if is_instance_valid(owner_plugin):
			owner_plugin.call("inspector_open_source_material",id))
	var note:=Label.new()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.text="Kaynak kanalları (opak önizleme). Native RGBA paketleri ayrıca düzenlenmez. Height: GPU 8-bit; AO henüz araziye bağlı değil."
	panel.add_child(note)
	if folder.is_empty():
		note.text="Orijinal kaynak arşivi yok. Ham native alanlar aşağıda korunuyor."
		add_custom_control(panel)
		return
	for spec: Array in [["albedo","Renk"],["normal","Normal"],["roughness","Pürüzlülük"],["height","Derinlik (16-bit kaynak)"],["ao","Ortam gölgesi"],["metallic","Metaliklik"]]:
		var key: String=spec[0]
		var row:=HBoxContainer.new()
		panel.add_child(row)
		var image:=source_image(folder,key)
		var thumb:=TextureRect.new()
		thumb.custom_minimum_size=Vector2(64,64)
		thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(thumb)
		if image!=null:
			thumb.texture=ImageTexture.create_from_image(image)
		var name:=Label.new()
		name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		name.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		name.text=str(spec[1]) + ("\nOrijinal harita" if image!=null else "\nAyrı kaynak yok")
		row.add_child(name)
		if image!=null:
			var view:=Button.new()
			view.text="Aç"
			row.add_child(view)
			view.pressed.connect(func(): _show_map(panel,folder,key,str(spec[1])))
	add_custom_control(panel)

func _show_map(parent: Control,folder: String,key: String,title: String) -> void:
	var image:=source_image(folder,key,512)
	if image==null:
		return
	var dialog:=AcceptDialog.new()
	dialog.title=title
	var texture:=TextureRect.new()
	texture.texture=ImageTexture.create_from_image(image)
	texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture.custom_minimum_size=Vector2(220,220)
	dialog.add_child(texture)
	parent.add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(.85)
