@tool
extends EditorInspectorPlugin
const CATALOG="res://addons/terraforge_native/material_catalog.json"
const ROOT="res://materials/library"
var owner_plugin: EditorPlugin

func _can_handle(object: Object) -> bool:
	return is_instance_valid(owner_plugin) and object is Node3D and owner_plugin.call("_handles",object)

func _parse_begin(object: Object) -> void:
	var panel:=build_panel(object as Node3D)
	if panel!=null:
		add_custom_control(panel)

func build_panel(terrain: Node3D) -> VBoxContainer:
	var data: Dictionary=owner_plugin.call("inspector_paint_settings",terrain)
	if data.is_empty():
		return null
	var panel:=VBoxContainer.new()
	panel.name="TerraForgePaintInspector"
	panel.add_theme_constant_override("separation",8)
	_note(panel,"TerraForge · Boyama")
	var status:=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.text="Materyal seç ve boyamayı başlat."
	var slots:=OptionButton.new()
	slots.name="ActiveMaterial"
	slots.fit_to_longest_item=false
	panel.add_child(slots)
	var category:=OptionButton.new()
	category.name="CatalogCategory"
	category.fit_to_longest_item=false
	panel.add_child(category)
	var choice:=OptionButton.new()
	choice.name="CatalogMaterial"
	choice.fit_to_longest_item=false
	panel.add_child(choice)
	var thumb:=TextureRect.new()
	thumb.custom_minimum_size=Vector2(0,112)
	thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(thumb)
	var source_note:=_note(panel,"Kaynak ölçüsü")
	var meters:=_number(panel,"Doku boyutu (m)",0.02,200.0,.01,2.0)
	meters.name="Meters"
	var normal:=_number(panel,"Normal gücü",0.0,2.0,.05,1.0)
	normal.name="NormalStrength"
	var rough:=_number(panel,"Pürüzlülük farkı",-1.0,1.0,.05,0.0)
	var relief:=_number(panel,"Derinlik (arazi geneli)",0.0,.20,.005,.035)
	var tri:=CheckBox.new()
	tri.text="Dik yamaç kaplaması (genel)"
	panel.add_child(tri)
	var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var catalog: Array=decoded if decoded is Array else []
	var selected: Dictionary={"category":"","id":"","meters":2.0}
	for c: Dictionary in catalog:
		category.add_item(str(c["name_tr"]))
	var read_choice:=func(reset: bool):
		if category.selected<0 or category.selected>=catalog.size():
			return
		var c: Dictionary=catalog[category.selected]
		var entries: Array=c["materials"]
		if choice.selected<0 or choice.selected>=entries.size():
			return
		var item: Dictionary=entries[choice.selected]
		selected.category=str(c["id"])
		selected.id=str(item["id"])
		var folder: String=ROOT.path_join(selected.category).path_join(selected.id)
		var source: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("original_sources.json"))) if FileAccess.file_exists(folder.path_join("original_sources.json")) else null
		var dims: Variant=source.get("source_dimensions_m") if source is Dictionary else null
		selected.meters=float(dims[0]) if dims is Array and dims.size()>=2 and float(dims[0])>0.0 else 2.0
		source_note.text="Kaynak: %.2f × %.2f m" % [float(dims[0]),float(dims[1])] if dims is Array and dims.size()>=2 else "Kaynak boyutu yok; 2 m başlangıç"
		var im:=Image.new()
		thumb.texture=null
		if im.load_png_from_buffer(FileAccess.get_file_as_bytes(folder.path_join("preview.png")))==OK:
			thumb.texture=ImageTexture.create_from_image(im)
		if reset:
			meters.set_value_no_signal(float(selected.meters))
			normal.set_value_no_signal(1.0)
			rough.set_value_no_signal(0.0)
			relief.set_value_no_signal(.035)
		var live: Dictionary=owner_plugin.call("inspector_material_values",terrain,selected.id)
		if not live.is_empty():
			meters.set_value_no_signal(float(live.meters))
			normal.set_value_no_signal(float(live.normal))
			rough.set_value_no_signal(float(live.rough))
			relief.set_value_no_signal(float(live.relief))
			tri.set_pressed_no_signal(bool(live.triplanar))
	var fill_choices:=func(index: int):
		choice.clear()
		if index<0 or index>=catalog.size():
			return
		for item: Dictionary in catalog[index]["materials"]:
			choice.add_item(str(item["name_tr"]))
		if choice.item_count>0:
			choice.select(0)
			read_choice.call(true)
	category.item_selected.connect(fill_choices)
	choice.item_selected.connect(func(_index: int): read_choice.call(true))
	var refresh_slots:=func(preferred: int):
		var fresh: Dictionary=owner_plugin.call("inspector_paint_settings",terrain)
		slots.clear()
		slots.add_item("Katalogdan yeni / seçili",-1)
		var names: Array=fresh.get("names",[])
		for i in range(names.size()):
			slots.add_item(str(names[i]).trim_prefix("TF:"),i)
		slots.select(clampi(preferred+1,0,names.size()))
	var select_slot:=func(index: int):
		if index<=0:
			return
		var fresh: Dictionary=owner_plugin.call("inspector_paint_settings",terrain)
		var names: Array=fresh.get("names",[])
		var slot:=slots.get_item_id(index)
		if slot<0 or slot>=names.size():
			return
		var id: String=str(names[slot]).trim_prefix("TF:")
		for c in range(catalog.size()):
			var entries: Array=catalog[c]["materials"]
			for m in range(entries.size()):
				if str(entries[m]["id"])==id:
					category.select(c)
					fill_choices.call(c)
					choice.select(m)
					read_choice.call(true)
					return
	slots.item_selected.connect(select_slot)
	if not catalog.is_empty():
		category.select(0)
		fill_choices.call(0)
	refresh_slots.call(int(data.get("slot",-1)))
	if slots.selected>0:
		select_slot.call(slots.selected)
	_button(panel,"Kaynak varsayılanları",func():
		meters.value=float(selected.meters)
		normal.value=1.0
		rough.value=0.0
		relief.value=.035
		tri.button_pressed=false)
	var radius:=_number(panel,"Fırça yarıçapı (m)",0.5,4.0,.25,float(data.radius))
	radius.name="PaintRadius"
	var rule:=CheckBox.new()
	rule.name="RuleMode"
	rule.text="Eğim / yükseklik kuralları"
	panel.add_child(rule)
	var rules:=VBoxContainer.new()
	panel.add_child(rules)
	rules.hide()
	rule.toggled.connect(func(on: bool): rules.visible=on)
	var lo:=_number(rules,"Min yükseklik",-10000,10000,.5,float(data.min_h))
	var hi:=_number(rules,"Max yükseklik",-10000,10000,.5,float(data.max_h))
	var slo:=_number(rules,"Min eğim (°)",0,90,1,float(data.min_slope))
	var shi:=_number(rules,"Max eğim (°)",0,90,1,float(data.max_slope))
	var preserve:=CheckBox.new()
	preserve.text="Mevcut boyayı koru"
	preserve.button_pressed=bool(data.preserve)
	rules.add_child(preserve)
	var settings:=func(): return {"category":selected.category,"id":selected.id,"meters":meters.value,"normal":normal.value,"rough":rough.value,"relief":relief.value,"triplanar":tri.button_pressed,"radius":radius.value,"rule":rule.button_pressed,"min_h":lo.value,"max_h":hi.value,"min_slope":slo.value,"max_slope":shi.value,"preserve":preserve.button_pressed}
	var apply:=_button(panel,"Arazi önizlemesi",func():
		var result: Dictionary=owner_plugin.call("inspector_apply_catalog",terrain,settings.call(),false)
		status.text=str(result.get("message",""))
		if result.get("ok",false):
			refresh_slots.call(int(result.slot)))
	apply.name="PreviewMaterial"
	var start:=_button(panel,"Boyamayı başlat",func():
		var result: Dictionary=owner_plugin.call("inspector_apply_catalog",terrain,settings.call(),true)
		status.text=str(result.get("message",""))
		if result.get("ok",false):
			refresh_slots.call(int(result.slot)))
	start.name="StartPaint"
	var stop:=_button(panel,"Boyamayı durdur / önizlemeyi kapat",func(): status.text=str(owner_plugin.call("inspector_paint_action",terrain,"stop")))
	stop.name="StopPaint"
	var actions:=HBoxContainer.new()
	panel.add_child(actions)
	_button(actions,"Geri al",func(): status.text=str(owner_plugin.call("inspector_paint_action",terrain,"undo")))
	_button(actions,"Yinele",func(): status.text=str(owner_plugin.call("inspector_paint_action",terrain,"redo")))
	_button(panel,"Araziyi kaydet",func(): status.text=str(owner_plugin.call("inspector_paint_action",terrain,"save")))
	_button(panel,"Küre / gelişmiş önizleme",func(): owner_plugin.call("inspector_open_source_for_terrain",terrain,str(selected.id)))
	_note(panel,"Sert kenarlı boya. Opaklık yok. AO ve 16-bit height araziye henüz bağlı değil.")
	status.name="PaintStatus"
	panel.add_child(status)
	return panel

func _note(parent: Control,message: String) -> Label:
	var label:=Label.new()
	label.text=message
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control,title: String,callback: Callable) -> Button:
	var button:=Button.new()
	button.text=title
	button.custom_minimum_size.y=42
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _number(parent: Control,title: String,lo: float,hi: float,step: float,value: float) -> SpinBox:
	_note(parent,title)
	var spin:=SpinBox.new()
	spin.min_value=lo
	spin.max_value=hi
	spin.step=step
	spin.value=value
	spin.custom_minimum_size.y=36
	spin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin
