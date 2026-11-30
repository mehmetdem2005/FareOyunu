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
signal apply_requested(category: String, id: String, meters: float, depth: float, rough: float)
signal clear_requested
signal channel_requested(channel: int, relief: float)
signal triplanar_requested(enabled: bool)
var triplanar_box: CheckBox
var auto_min_h: SpinBox
var auto_max_h: SpinBox
var auto_min_slope: SpinBox
var auto_max_slope: SpinBox
var auto_preserve: CheckBox
var channel_select: OptionButton
var relief_box: SpinBox
var meters_box: SpinBox
var depth_box: SpinBox
var rough_box: SpinBox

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
	meters_box=_number("Doku genişliği (m)",0.02,200.0,0.02,2.0)
	depth_box=_number("Normal şiddeti",0.0,2.0,0.05,1.0)
	rough_box=_number("Pürüzlülük farkı",-1.0,1.0,0.05,0.0)
	channel_select=OptionButton.new()
	for name_text: String in ["PBR (ışıklı)","Albedo","Normal","Roughness","Height"]:
		channel_select.add_item(name_text)
	add_child(channel_select)
	relief_box=_number("Kabartı (parallax)",0.0,0.05,0.001,0.015)
	channel_select.item_selected.connect(func(_index: int): channel_requested.emit(channel_select.selected,relief_box.value))
	relief_box.value_changed.connect(func(_value: float): channel_requested.emit(channel_select.selected,relief_box.value))
	triplanar_box=CheckBox.new()
	triplanar_box.text="Dik yamaç kaplaması (Triplanar)"
	triplanar_box.tooltip_text="Dik yüzeylerde doku uzamasını azaltır; ek GPU örnekleri kullanır."
	triplanar_box.toggled.connect(func(enabled: bool): triplanar_requested.emit(enabled))
	add_child(triplanar_box)
	var rules:=VBoxContainer.new()
	add_child(rules)
	var toggle:=CheckButton.new()
	toggle.text="Otomatik boya kuralları"
	rules.add_child(toggle)
	var body:=VBoxContainer.new()
	body.visible=false
	rules.add_child(body)
	# Reparent numeric rows so the panel remains compact when collapsed.
	auto_min_h=_number("En düşük yükseklik (m)",-10000,10000,0.5,-10000)
	auto_max_h=_number("En yüksek yükseklik (m)",-10000,10000,0.5,10000)
	auto_min_slope=_number("En düşük eğim (°)",0,90,1,0)
	auto_max_slope=_number("En yüksek eğim (°)",0,90,1,90)
	for field: SpinBox in [auto_min_h,auto_max_h,auto_min_slope,auto_max_slope]:
		field.get_parent().reparent(body)
	auto_preserve=CheckBox.new()
	auto_preserve.text="Mevcut boyayı koru"
	auto_preserve.button_pressed=true
	body.add_child(auto_preserve)
	toggle.toggled.connect(func(open: bool): body.visible=open)
	var apply_button:=Button.new()
	apply_button.text="Arazi üzerinde önizle"
	apply_button.pressed.connect(func():
		if not _selected.is_empty() and category_select.selected>=0:
			apply_requested.emit(str(categories[category_select.selected]["id"]),selected_id(),meters_box.value,depth_box.value,rough_box.value))
	add_child(apply_button)
	var clear_button:=Button.new()
	clear_button.text="Önizlemeyi kapat"
	clear_button.pressed.connect(func(): clear_requested.emit())
	add_child(clear_button)
	var note:=Label.new()
	note.text="En fazla 6 aktif slot. Önizleme bütün araziyi gösterir; boyamak için Materyal Boya aracını seç."
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	for cat: Dictionary in categories:
		category_select.add_item(str(cat["name_tr"]))
	category_select.item_selected.connect(select_category)
	material_select.item_selected.connect(select_material)
	if not categories.is_empty():
		category_select.select(0)
		detail.text="Materyal seçmek için paneli aç."
	else:
		detail.text="Materyal kataloğu bulunamadı."

func _number(label_text: String, low: float, high: float, increment: float, initial: float) -> SpinBox:
	var row:=HBoxContainer.new()
	add_child(row)
	var title:=Label.new()
	title.text=label_text
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var value:=SpinBox.new()
	value.min_value=low
	value.max_value=high
	value.step=increment
	value.value=initial
	row.add_child(value)
	return value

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
		var source:=ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		var image: Image=source.get_image() if source!=null else null
		if image!=null and not image.is_empty():
			if image.get_size()!=Vector2i(128,128):
				image.resize(128,128,Image.INTERPOLATE_LANCZOS)
			preview.texture=ImageTexture.create_from_image(image)
	var scale: Variant=_selected.get("scale_m")
	meters_box.value=float(scale) if scale!=null else 2.0
	var scale_text: String="Fiziksel ölçek doğrulanacak" if scale==null else str(scale)+" m"
	detail.text="%s\n1K PBR · 11 mip seviyesi\n%s\n%s"%[str(_selected["name_tr"]),scale_text,"Yerel önizleme hazır" if preview.texture!=null else "Yerel arşiv kurulmamış"]
	
func selected_id() -> String:
	return str(_selected.get("id",""))

func clear_preview() -> void:
	if is_instance_valid(preview):
		preview.texture=null
