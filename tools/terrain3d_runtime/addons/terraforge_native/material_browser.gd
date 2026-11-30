@tool
extends VBoxContainer
## Responsive material workspace; scroll only inside each tab.
const CATALOG_PATH := "res://addons/terraforge_native/material_catalog.json"
const ROOT := "res://materials/library"
var categories: Array=[]
var category_select: OptionButton
var material_select: OptionButton
var preview: TextureRect
var detail: Label
var loaded_label: Label
var slots: OptionButton
var tabs: TabContainer
var _selected: Dictionary={}
var channel_select: OptionButton
var relief_box: SpinBox
var meters_box: SpinBox
var depth_box: SpinBox
var rough_box: SpinBox
var triplanar_box: CheckBox
var auto_min_h: SpinBox
var auto_max_h: SpinBox
var auto_min_slope: SpinBox
var auto_max_slope: SpinBox
var auto_preserve: CheckBox
var paint_radius: SpinBox
signal apply_requested(category: String,id: String,meters: float,depth: float,rough: float)
signal clear_requested
signal channel_requested(channel: int,relief: float)
signal triplanar_requested(enabled: bool)
signal paint_requested(rule_mode: bool)
signal inspect_requested
signal close_requested
signal selected_changed
signal slot_requested(slot: int)

func _ready() -> void:
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	var file:=FileAccess.open(CATALOG_PATH,FileAccess.READ)
	if file!=null:
		var decoded: Variant=JSON.parse_string(file.get_as_text())
		if decoded is Array:
			categories=decoded
	var header:=HBoxContainer.new()
	add_child(header)
	var heading:=Label.new()
	heading.text="TerraForge | Materyaller"
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(heading)
	_button(header,"Kapat",func(): close_requested.emit())
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_child(tabs)
	var library:=_page("Katalog")
	var settings:=_page("Doku")
	var paint:=_page("Boya")
	_note(library,"1. Materyal seç. Doku sekmesinde ayarla. Boya sekmesinde doğrudan fırçaya geç.")
	slots=OptionButton.new()
	slots.fit_to_longest_item=false
	slots.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	library.add_child(slots)
	slots.item_selected.connect(func(index: int):
		var id:=slots.get_item_id(index)
		if index>0 and id>=0:
			slot_requested.emit(id))
	category_select=OptionButton.new()
	category_select.fit_to_longest_item=false
	library.add_child(category_select)
	material_select=OptionButton.new()
	material_select.fit_to_longest_item=false
	library.add_child(material_select)
	preview=TextureRect.new()
	preview.custom_minimum_size=Vector2(0,144)
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	library.add_child(preview)
	detail=_note(library,"Materyal seç.")
	_button(library,"Doku ayarlarına geç",func(): tabs.current_tab=1)
	_button(library,"Boyamaya geç",func(): tabs.current_tab=2)
	_note(settings,"2. Doku genişliği, kabartı ve pürüzlülüğü ayarla. Önizle / Uygula seçili materyalin bütün kullanım yerlerini günceller.")
	meters_box=_number(settings,"Doku genişliği (m)",0.02,200.0,0.02,2.0,"Bir doku tekrarının gerçek dünya genişliği. Küçük değer = daha sık tekrar.")
	depth_box=_number(settings,"Normal şiddeti",0.0,2.0,0.05,1.0,"Işıkla görünen yüzey girinti çıkıntıları; geometri değişmez.")
	rough_box=_number(settings,"Pürüzlülük farkı",-1.0,1.0,0.05,0.0,"Negatif daha parlak; pozitif daha mat.")
	relief_box=_number(settings,"Kabartı (parallax)",0.0,0.05,0.001,0.015,"Görsel derinlik; tüm PBR materyalleri için ortak shader ayarı.")
	channel_select=OptionButton.new()
	for title: String in ["PBR (ışıklı)","Albedo (renk)","Normal","Roughness (pürüzlülük)","Height (derinlik)"]:
		channel_select.add_item(title)
	settings.add_child(channel_select)
	channel_select.item_selected.connect(func(_index: int): channel_requested.emit(channel_select.selected,relief_box.value))
	relief_box.value_changed.connect(func(_value: float): channel_requested.emit(channel_select.selected,relief_box.value))
	triplanar_box=CheckBox.new()
	triplanar_box.text="Dik yamaç kaplaması"
	triplanar_box.tooltip_text="Triplanar: arazi genelinde ortak ayar; ilave GPU örnekleri kullanabilir."
	triplanar_box.toggled.connect(func(enabled: bool): triplanar_requested.emit(enabled))
	settings.add_child(triplanar_box)
	_button(settings,"Önizle / Uygula",_emit_apply)
	_button(settings,"Önizlemeyi kapat",func(): clear_requested.emit())
	_button(settings,"Inspector: yüklü materyal",func(): inspect_requested.emit())
	_note(settings,"Inspector yalnız yüklü Terrain3DTextureAsset kaynağını açar. Ölçek, normal ve roughness için bu paneli kullan. Slot ID ve doku dosyalarını değiştirme.")
	_note(paint,"3. Fırça yarıçapını seç. Boyamayı başlat, panel kapanır. Arazide parmağını sürükle; Geri al / Yinele ana paneldedir.")
	paint_radius=_number(paint,"Boyama yarıçapı (m)",0.5,4.0,0.25,2.0,"Şimdilik sert kenarlı boya; güç/opaklık uygulanmaz.")
	_button(paint,"Materyal boyamayı başlat",func(): paint_requested.emit(false))
	_note(paint,"Kurallı Boya: yalnız yükseklik ve eğim sınırına uyan hücreleri boyar.")
	auto_min_h=_number(paint,"En düşük yükseklik (m)",-10000,10000,0.5,-10000,"Dünya Y koordinatı")
	auto_max_h=_number(paint,"En yüksek yükseklik (m)",-10000,10000,0.5,10000,"Dünya Y koordinatı")
	auto_min_slope=_number(paint,"En düşük eğim (°)",0,90,1,0,"0° düz, 90° dik")
	auto_max_slope=_number(paint,"En yüksek eğim (°)",0,90,1,90,"0° düz, 90° dik")
	auto_preserve=CheckBox.new()
	auto_preserve.text="Mevcut boyayı koru"
	auto_preserve.button_pressed=true
	paint.add_child(auto_preserve)
	_button(paint,"Kurallı boyamayı başlat",func(): paint_requested.emit(true))
	_note(paint,"En fazla 6 aktif materyal. Boya işlemi en fazla 4096 hücre; uzun hareketlerde yeniden dokun. Kaydetmek için ana TerraForge panelini kullan.")
	loaded_label=_note(self,"Yüklü materyal yok.")
	loaded_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	loaded_label.autowrap_mode=TextServer.AUTOWRAP_OFF
	for cat: Dictionary in categories:
		category_select.add_item(str(cat["name_tr"]))
	category_select.item_selected.connect(select_category)
	material_select.item_selected.connect(select_material)
	if not categories.is_empty():
		category_select.select(0)
		select_category(0)

func _page(title: String) -> VBoxContainer:
	var scroll:=ScrollContainer.new()
	scroll.name=title
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page:=VBoxContainer.new()
	page.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation",10)
	scroll.add_child(page)
	return page

func _note(parent: Control, message: String) -> Label:
	var label:=Label.new()
	label.text=message
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button:=Button.new()
	button.text=title
	button.custom_minimum_size.y=40
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _number(parent: Control,label_text: String,low: float,high: float,increment: float,initial: float,hint: String) -> SpinBox:
	var row:=VBoxContainer.new()
	parent.add_child(row)
	var title:=_note(row,label_text)
	title.tooltip_text=hint
	var value:=SpinBox.new()
	value.min_value=low
	value.max_value=high
	value.step=increment
	value.value=initial
	value.custom_minimum_size.y=36
	value.tooltip_text=hint
	row.add_child(value)
	return value

func _emit_apply() -> void:
	if not _selected.is_empty() and category_select.selected>=0:
		apply_requested.emit(selected_category(),selected_id(),meters_box.value,depth_box.value,rough_box.value)

func selected_category() -> String:
	return str(categories[category_select.selected]["id"]) if category_select.selected>=0 and category_select.selected<categories.size() else ""

func select_catalog_id(id: String) -> bool:
	for c in range(categories.size()):
		var entries: Array=categories[c]["materials"]
		for i in range(entries.size()):
			if str(entries[i]["id"])==id:
				select_category(c)
				select_material(i)
				return true
	return false

func set_loaded_slots(names: Array[String],selected: int) -> void:
	slots.clear()
	slots.add_item("Yüklü materyaller: %d / 6"%names.size(),999)
	slots.set_item_disabled(0,true)
	for i in range(names.size()):
		slots.add_item("%d | %s"%[i+1,names[i]],i)
	slots.select(selected+1 if selected>=0 and selected<names.size() else 0)

static func popup_dimensions(screen: Vector2i) -> Vector2i:
	return Vector2i(maxi(1,mini(760,screen.x-24)),maxi(1,mini(680,screen.y-24)))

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
	meters_box.value=float(_selected.get("scale_m",2.0)) if _selected.get("scale_m")!=null else 2.0
	depth_box.value=1.0
	rough_box.value=0.0
	reload_preview()
	selected_changed.emit()

func reload_preview() -> void:
	if _selected.is_empty() or category_select.selected<0:
		return
	var category:=category_select.selected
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
	var scale_text: String="Fiziksel ölçek doğrulanacak" if scale==null else str(scale)+" m"
	detail.text="%s\n1K PBR · 11 mip seviyesi\n%s\n%s"%[str(_selected["name_tr"]),scale_text,"Yerel önizleme hazır" if preview.texture!=null else "Yerel arşiv kurulmamış"]
	
func selected_id() -> String:
	return str(_selected.get("id",""))

func clear_preview() -> void:
	if is_instance_valid(preview):
		preview.texture=null
