@tool
extends VBoxContainer
## Read-only catalog and lazy local preview; no native texture slot mutation.
const CATALOG_PATH := "res://addons/terraforge_native/material_catalog.json"
const ROOT := "res://materials/library"
var categories: Array = []
var category_select: OptionButton
var material_select: OptionButton
var preview: TextureRect
var detail: Label
var _selected: Dictionary = {}

func _ready() -> void:
	custom_minimum_size=Vector2(260,0)
	var file:=FileAccess.open(CATALOG_PATH,FileAccess.READ)
	if file!=null:
		var decoded: Variant=JSON.parse_string(file.get_as_text())
		if decoded is Array:
			categories=decoded
	category_select=OptionButton.new()
	add_child(category_select)
	material_select=OptionButton.new()
	add_child(material_select)
	preview=TextureRect.new()
	preview.custom_minimum_size=Vector2(160,112)
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(preview)
	detail=Label.new()
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(detail)
	var note:=Label.new()
	note.text="Yerel materyal kütüphanesi. Boyama ve GPU slotu henüz bağlanmadı."
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	for cat: Dictionary in categories:
		category_select.add_item(str(cat["name_tr"]))
	category_select.item_selected.connect(select_category)
	material_select.item_selected.connect(select_material)
	if not categories.is_empty():
		select_category(0)
	else:
		detail.text="Materyal kataloğu bulunamadı."

func select_category(index: int) -> void:
	if index<0 or index>=categories.size():
		return
	category_select.select(index)
	material_select.clear()
	var entries: Array=categories[index]["materials"]
	for entry: Dictionary in entries:
		material_select.add_item(str(entry["name_tr"]))
	if not entries.is_empty():
		select_material(0)

func select_material(index: int) -> void:
	var category:=category_select.selected
	if category<0 or category>=categories.size():
		return
	var entries: Array=categories[category]["materials"]
	if index<0 or index>=entries.size():
		return
	material_select.select(index)
	_selected=entries[index].duplicate(true)
	preview.texture=null
	var id:=str(_selected["id"])
	var path:=ROOT.path_join(str(categories[category]["id"])).path_join(id).path_join("preview.png")
	# Only decode one small preview. No full GPU array or downloads.
	if FileAccess.file_exists(path):
		var image:=Image.load_from_file(path)
		if image!=null and not image.is_empty():
			if image.get_size()!=Vector2i(128,128):
				image.resize(128,128,Image.INTERPOLATE_LANCZOS)
			preview.texture=ImageTexture.create_from_image(image)
	var scale: Variant=_selected.get("scale_m")
	var scale_text: String="Fiziksel ölçek doğrulanacak" if scale==null else str(scale)+" m"
	detail.text="%s\n1K PBR · 11 mip seviyesi\n%s\n%s"%[str(_selected["name_tr"]),scale_text,"Yerel önizleme hazır" if preview.texture!=null else "Yerel arşiv kurulmamış"]
	
func selected_id() -> String:
	return str(_selected.get("id",""))

func clear_preview() -> void:
	if is_instance_valid(preview):
		preview.texture=null
