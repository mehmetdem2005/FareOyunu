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
const SphereStudio=preload("res://addons/terraforge_native/material_sphere.gd")
var studio: VBoxContainer
var map_boxes: Dictionary={}
var map_labels: Dictionary={}
var advanced: Dictionary={}
var tint_button: ColorPickerButton
var draft_id: String=""
var sphere_open:=false
var source_meta: Dictionary={}
var source_info: Label
var workspace: BoxContainer
var expand_button: Button
var expanded_preview:=false
var advanced_panel: VBoxContainer
var advanced_button: Button
var preview_heading: Label
var footer: HBoxContainer
var preview_column: VBoxContainer
var layout_ready:=false
var layout_target:=Vector2.ZERO
const DEFAULT_RELIEF:=0.035
const MAX_RELIEF:=0.20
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
	heading.text="Materyaller"
	heading.custom_minimum_size.x=0
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(heading)
	expand_button=_button(header,"Küreyi büyüt",_toggle_preview_size)
	_button(header,"Kapat",func(): close_requested.emit())
	workspace=BoxContainer.new()
	workspace.add_theme_constant_override("separation",12)
	workspace.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(workspace)
	preview_column=VBoxContainer.new()
	preview_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview_column.size_flags_vertical=Control.SIZE_EXPAND_FILL
	workspace.add_child(preview_column)
	preview_heading=_note(preview_column,"3B · Sürükle ve döndür")
	studio=SphereStudio.new()
	preview_column.add_child(studio)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tabs.size_flags_stretch_ratio=1.0
	workspace.add_child(tabs)
	var library:=_page("Katalog")
	var settings:=_page("Doku")
	var paint:=_page("Boya")
	_note(library,"Materyal seç, kürede incele, sonra boya.")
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
	source_info=_note(library,"Kaynak bilgisi")
	_button(library,"Kaynak dosyaların yolunu kopyala",_show_original_sources)
	_button(library,"Doku ayarlarına geç",func(): tabs.current_tab=1)
	_button(library,"Boyamaya geç",func(): tabs.current_tab=2)
	_note(settings,"Temel yüzey ayarları")
	_button(settings,"Varsayılan değerlere dön",reset_material_defaults)
	meters_box=_number(settings,"Doku boyutu (m)",0.02,200.0,0.02,2.0,"Bir doku tekrarının dünya genişliği. Küçük değer = daha sık tekrar.")
	depth_box=_number(settings,"Yüzey girinti çıkıntısı (Normal)",0.0,2.0,0.05,1.0,"0: düz, 1: kaynak harita, 2: güçlü. Geometri değişmez.")
	rough_box=_number(settings,"Matlık / parlaklık farkı",-1.0,1.0,0.05,0.0,"0: özgün roughness haritası. Negatif: parlak, pozitif: mat.")
	relief_box=_number(settings,"Görsel derinlik (Height)",0.0,MAX_RELIEF,0.005,DEFAULT_RELIEF,"0: kapalı, 0.035: önerilen, 0.20: abartılı deneysel. Gerçek geometri değil; araziye ortak ayar.")
	channel_select=OptionButton.new()
	for title: String in ["PBR (ışıklı)","Albedo (renk)","Normal","Roughness (pürüzlülük)","Height (derinlik)","AO","Metallic"]:
		channel_select.add_item(title)
	settings.add_child(channel_select)
	channel_select.item_selected.connect(func(_index: int): refresh_sphere())
	for field: SpinBox in [meters_box,depth_box,rough_box,relief_box]:
		field.value_changed.connect(func(_v: float): refresh_sphere())
	triplanar_box=CheckBox.new()
	triplanar_box.text="Dik yamaç kaplaması"
	triplanar_box.tooltip_text="Triplanar: arazi genelinde ortak ayar; ilave GPU örnekleri kullanabilir."
	# Terrain-wide projection is committed only on apply.
	settings.add_child(triplanar_box)
	_button(settings,"Arazi önizlemesini kapat",func(): clear_requested.emit())
	_button(settings,"Inspector: kaynak haritaları",func(): inspect_requested.emit())
	advanced_button=_button(settings,"Gelişmiş ayarları aç",_toggle_advanced)
	advanced_panel=VBoxContainer.new()
	settings.add_child(advanced_panel)
	_build_maps(advanced_panel)
	advanced_panel.hide()
	_note(paint,"Fırça boyutunu seç, boyamayı başlat.")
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
	_note(paint,"En fazla 6 aktif materyal. Geri al / Yinele ve Kaydet: Arazi paneli.")
	footer=HBoxContainer.new()
	add_child(footer)
	var apply:=_button(footer,"Uygula",_emit_apply)
	apply.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var begin:=_button(footer,"Boya",func(): paint_requested.emit(false))
	begin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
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
	layout_ready=true
	resized.connect(_layout_workspace)
	tabs.tab_changed.connect(func(_tab: int): _layout_workspace())
	_layout_workspace()

func prepare_layout(target: Vector2) -> void:
	layout_target=target
	_layout_workspace()

func _layout_workspace() -> void:
	if not layout_ready or not is_instance_valid(footer) or not is_instance_valid(workspace) or not is_instance_valid(tabs) or not is_instance_valid(studio):
		return
	# Use the requested window interior, not the container's expanding minimum size.
	var available:=layout_target if layout_target.x>0.0 else size
	workspace.vertical=available.x<470 and available.y>available.x*1.1
	studio.visible=true
	tabs.visible=not expanded_preview
	footer.visible=not expanded_preview
	preview_heading.visible=expanded_preview or (not workspace.vertical and available.y>=280)
	if expanded_preview:
		preview_column.custom_minimum_size=Vector2.ZERO
	elif workspace.vertical:
		preview_column.custom_minimum_size=Vector2(0,clampf(available.y*.24,100,180))
	else:
		preview_column.custom_minimum_size=Vector2(clampf(available.x*.32,100,330),0)
	preview_column.size_flags_stretch_ratio=1.0
	tabs.size_flags_stretch_ratio=1.25
	if is_instance_valid(expand_button):
		expand_button.text="Ayarları göster" if expanded_preview else "Küreyi büyüt"

func _toggle_preview_size() -> void:
	expanded_preview=not expanded_preview
	_layout_workspace()

func _toggle_advanced() -> void:
	advanced_panel.visible=not advanced_panel.visible
	advanced_button.text="Gelişmiş ayarları kapat" if advanced_panel.visible else "Gelişmiş ayarları aç"

func reset_material_defaults() -> void:
	_reset_maps()
	var scale: Variant=_selected.get("scale_m")
	var dimensions: Variant=source_meta.get("source_dimensions_m")
	if dimensions is Array and dimensions.size()>=2 and is_equal_approx(float(dimensions[0]),float(dimensions[1])):
		scale=float(dimensions[0])
	# These are project presets, not manufacturer-provided physical dimensions.
	var recommended: Dictionary={"dirt":2.6,"grass_ground":3.1,"damp_beach_sand":1.8,"rock_face":5.0}
	meters_box.set_value_no_signal(float(scale) if scale!=null else float(recommended.get(selected_id(),2.0)))
	depth_box.set_value_no_signal(1.0)
	rough_box.set_value_no_signal(0.0)
	relief_box.set_value_no_signal(DEFAULT_RELIEF)
	triplanar_box.set_pressed_no_signal(false)
	channel_select.select(0)
	refresh_sphere()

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
	button.custom_minimum_size.y=44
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
	value.custom_minimum_size.y=44
	value.tooltip_text=hint
	var line:=HBoxContainer.new()
	row.add_child(line)
	var slider:=HSlider.new()
	var logarithmic: bool=low>0.0 and high/low>=100.0
	slider.min_value=0.0 if logarithmic else low
	slider.max_value=1.0 if logarithmic else high
	slider.step=0.001 if logarithmic else increment
	slider.value=log(initial/low)/log(high/low) if logarithmic else initial
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y=40
	line.add_child(slider)
	line.add_child(value)
	slider.value_changed.connect(func(v: float): value.value=low*pow(high/low,v) if logarithmic else v)
	value.value_changed.connect(func(v: float): slider.set_value_no_signal(log(maxf(v,low)/low)/log(high/low) if logarithmic else v))
	value.set_meta("tf_logarithmic",logarithmic)
	# Also keep display synchronized when loaded assets use set_value_no_signal.
	value.set_meta("tf_slider",slider)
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
	return Vector2i(maxi(1,screen.x-12),maxi(1,screen.y-12))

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
	source_meta={}
	var source_path:=ROOT.path_join(selected_category()).path_join(selected_id()).path_join("original_sources.json")
	if FileAccess.file_exists(source_path):
		var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(source_path))
		if decoded is Dictionary:
			source_meta=decoded
	_update_source_info()
	if draft_id!=selected_id():
		draft_id=selected_id()
		reset_material_defaults()
	reload_preview()
	selected_changed.emit()
	refresh_sphere()

func reload_preview() -> void:
	if _selected.is_empty() or category_select.selected<0:
		return
	var category:=category_select.selected
	preview.texture=null
	var id:=str(_selected["id"])
	var folder:=ROOT.path_join(str(categories[category]["id"])).path_join(id)
	var path:=folder.path_join("preview.png")
	if sphere_open:
		var loaded: bool=studio.load_catalog(folder)
		studio.visible=true
		if not loaded:
			loaded_label.text="Küre dokusu yüklenemedi."
	# Only decode one small preview. No full GPU array or downloads.
	if FileAccess.file_exists(path):
		var image:=Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
			image=null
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
	expanded_preview=false
	_layout_workspace()
	sphere_open=false
	studio.set_open(false)
	if is_instance_valid(preview):
		preview.texture=null

func _build_maps(parent: Control) -> void:
	_note(parent,"Haritalar | Kürede aç/kapat ve dosya seç. Gelişmiş taslak henüz araziye aktarılamaz.")
	for key: String in SphereStudio.CHANNELS:
		var row:=VBoxContainer.new()
		parent.add_child(row)
		var toggle:=CheckBox.new()
		toggle.text=str({"albedo":"Renk (Albedo)","normal":"Girinti çıkıntı (Normal)","roughness":"Matlık (Roughness)","height":"Derinlik (Height)","ao":"Ortam gölgesi (AO)","metallic":"Metaliklik","detail":"Ek ince doku"}[key])
		toggle.button_pressed=key in ["albedo","normal","roughness","height"]
		row.add_child(toggle)
		map_boxes[key]=toggle
		var source:=_note(row,"Katalog" if toggle.button_pressed else "Harita yok / sabit")
		map_labels[key]=source
		toggle.toggled.connect(func(on: bool): studio.set_value("use_"+key,on))
		var buttons:=HBoxContainer.new()
		row.add_child(buttons)
		_button(buttons,"Dosya seç",func(): _choose_map(key))
		_button(buttons,"Sıfırla",func():
			studio.reset_map(key)
			source.text="Katalog" if key in ["albedo","normal","roughness","height"] else "Harita yok / sabit")
	for spec: Array in [["angle","UV döndürme (°)",-180,180,1,0],["offset_x","UV kaydırma X",-2,2,.01,0],["offset_y","UV kaydırma Y",-2,2,.01,0],["rough_multiplier","Roughness çarpanı",0,2,.05,1],["ao_strength","AO gücü",0,1,.05,1],["metallic_strength","Metallic gücü",0,1,.05,0],["detail_strength","Detailing gücü",0,1,.05,0],["detail_tiling","Detailing tekrar",1,32,.25,4]]:
		var field:=_number(parent,str(spec[1]),float(spec[2]),float(spec[3]),float(spec[4]),float(spec[5]),"Küre taslağı")
		advanced[spec[0]]=field
		field.value_changed.connect(func(_v: float): refresh_sphere())
	for key: String in ["flip_green","invert_height"]:
		var toggle:=CheckBox.new()
		toggle.text="Normal Y ters çevir" if key=="flip_green" else "Height ters çevir"
		parent.add_child(toggle)
		advanced[key]=toggle
		toggle.toggled.connect(func(_v: bool): refresh_sphere())
	tint_button=ColorPickerButton.new()
	tint_button.color=Color.WHITE
	tint_button.edit_alpha=false
	parent.add_child(tint_button)
	tint_button.color_changed.connect(func(_v: Color): refresh_sphere())
	_button(parent,"Gelişmiş taslağı sıfırla",_reset_maps)

func _choose_map(key: String) -> void:
	var dialog:=FileDialog.new()
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.tga,*.exr ; Görsel"])
	add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		var error: String=studio.set_map(key,path)
		if error.is_empty():
			map_labels[key].text=path.get_file()
			map_boxes[key].button_pressed=true
		else:
			loaded_label.text=error
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(.8)

func _reset_maps() -> void:
	if advanced.is_empty():
		return
	studio.reset_maps()
	for key: String in SphereStudio.CHANNELS:
		map_boxes[key].set_pressed_no_signal(key in ["albedo","normal","roughness","height"])
		map_labels[key].text="Katalog" if key in ["albedo","normal","roughness","height"] else "Harita yok / sabit"
	for key in advanced:
		var field: Control=advanced[key]
		if field is CheckBox:
			field.set_pressed_no_signal(false)
		else:
			field.set_value_no_signal(1.0 if key in ["rough_multiplier","ao_strength"] else (4.0 if key=="detail_tiling" else 0.0))
	tint_button.color=Color.WHITE
	refresh_sphere()

func refresh_sphere() -> void:
	if not is_instance_valid(studio) or meters_box==null or channel_select==null or advanced.is_empty() or tint_button==null:
		return
	for field: SpinBox in [meters_box,depth_box,rough_box,relief_box]:
		var slider:=field.get_meta("tf_slider",null) as HSlider
		if slider!=null:
			slider.set_value_no_signal(log(maxf(field.value,field.min_value)/field.min_value)/log(field.max_value/field.min_value) if bool(field.get_meta("tf_logarithmic",false)) else field.value)
	studio.set_value("tiling",2.0/maxf(meters_box.value,.02))
	studio.set_value("normal_strength",depth_box.value)
	studio.set_value("rough_offset",rough_box.value)
	studio.set_value("height_strength",relief_box.value)
	studio.set_value("channel",channel_select.selected)
	for key: String in ["rough_multiplier","ao_strength","metallic_strength","detail_strength","detail_tiling"]:
		studio.set_value(key,advanced[key].value)
	studio.set_value("angle",deg_to_rad(advanced["angle"].value))
	studio.set_value("offset",Vector2(advanced["offset_x"].value,advanced["offset_y"].value))
	studio.set_value("flip_green",advanced["flip_green"].button_pressed)
	studio.set_value("invert_height",advanced["invert_height"].button_pressed)
	studio.set_value("tint",tint_button.color)

func open_sphere() -> void:
	sphere_open=true
	studio.set_open(true)
	if not _selected.is_empty():
		var loaded: bool=studio.load_catalog(ROOT.path_join(selected_category()).path_join(selected_id()))
		if not loaded:
			loaded_label.text="Küre için 1K PBR mip kaynakları eksik veya bozuk."
	refresh_sphere()

func draft_can_apply() -> bool:
	if not studio.custom.is_empty() or tint_button.color!=Color.WHITE:
		return false
	for key: String in SphereStudio.CHANNELS:
		if map_boxes[key].button_pressed!=(key in ["albedo","normal","roughness","height"]):
			return false
	for key in advanced:
		var field: Control=advanced[key]
		if field is CheckBox:
			if field.button_pressed:
				return false
		elif not is_equal_approx(field.value,1.0 if key in ["rough_multiplier","ao_strength"] else (4.0 if key=="detail_tiling" else 0.0)):
			return false
	return true

func _update_source_info() -> void:
	if not is_instance_valid(source_info):
		return
	if source_meta.is_empty():
		source_info.text="Orijinal kaynak arşivi bu pakette yok."
		return
	var dims: Variant=source_meta.get("source_dimensions_m")
	var sizes: String="Fiziksel boyut kaynakta belirtilmemiş"
	if dims is Array and dims.size()>=2:
		sizes="Gerçek boyut: %.3f × %.3f m" % [float(dims[0]),float(dims[1])]
	var maps: Dictionary=source_meta.get("maps",{})
	var available: Array[String]=[]
	for key: String in ["albedo","normal","roughness","height","ao","metallic"]:
		var info: Dictionary=maps.get(key,{})
		if info.get("status")=="verified":
			available.append(key)
	source_info.text=sizes+"\nOrijinal: "+", ".join(available)+"\nHeight kaynağı 16-bit; GPU paketinde 8-bit. AO/Metallic henüz araziye bağlı değil."

func _show_original_sources() -> void:
	if source_meta.is_empty():
		loaded_label.text="Orijinal kaynak arşivi bulunamadı."
		return
	var folder:=ROOT.path_join(selected_category()).path_join(selected_id()).path_join("originals")
	DisplayServer.clipboard_set(ProjectSettings.globalize_path(folder))
	loaded_label.text="Orijinal PBR klasör yolu kopyalandı."
