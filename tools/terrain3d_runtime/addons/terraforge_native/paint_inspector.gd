@tool
extends EditorInspectorPlugin

var owner_plugin: EditorPlugin

func _can_handle(object: Object) -> bool:
	return is_instance_valid(owner_plugin) and object is Node3D and owner_plugin.call("_handles",object)

func _parse_begin(object: Object) -> void:
	var terrain:=object as Node3D
	var panel:=VBoxContainer.new()
	var heading:=Label.new()
	heading.text="TerraForge • Boyama"
	panel.add_child(heading)
	var data: Dictionary=owner_plugin.call("inspector_paint_settings",terrain)
	if data.is_empty():
		return
	var open:=Button.new()
	open.text="Materyal kütüphanesi / Küre"
	panel.add_child(open)
	open.pressed.connect(func():
		if is_instance_valid(terrain) and is_instance_valid(owner_plugin):
			owner_plugin.call("inspector_open_materials",terrain))
	var slots:=OptionButton.new()
	slots.fit_to_longest_item=false
	slots.add_item("Materyal seç",-1)
	var names: Array=data.get("names",[])
	for i in range(names.size()):
		slots.add_item(str(names[i]),i)
	slots.select(clampi(int(data.get("slot",-1))+1,0,names.size()))
	panel.add_child(slots)
	var radius:=_number(panel,"Yarıçap (m)",0.5,4.0,0.25,float(data.radius))
	var rule:=CheckBox.new()
	rule.text="Eğim / yükseklik kuralları"
	panel.add_child(rule)
	var rules:=VBoxContainer.new()
	panel.add_child(rules)
	rules.hide()
	rule.toggled.connect(func(on: bool): rules.visible=on)
	var lo:=_number(rules,"Min yükseklik",-10000,10000,0.5,float(data.min_h))
	var hi:=_number(rules,"Max yükseklik",-10000,10000,0.5,float(data.max_h))
	var slo:=_number(rules,"Min eğim (°)",0,90,1,float(data.min_slope))
	var shi:=_number(rules,"Max eğim (°)",0,90,1,float(data.max_slope))
	var preserve:=CheckBox.new()
	preserve.text="Mevcut boyayı koru (kurallı)"
	preserve.button_pressed=bool(data.preserve)
	rules.add_child(preserve)
	var status:=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.text="Sert kenarlı boya; opaklık henüz yok."
	var start:=Button.new()
	start.text="Boyamayı başlat"
	start.disabled=names.is_empty()
	panel.add_child(start)
	panel.add_child(status)
	start.pressed.connect(func():
		if not is_instance_valid(terrain) or not is_instance_valid(owner_plugin):
			status.text="Arazi artık geçerli değil."
			return
		var result: String=owner_plugin.call("inspector_begin_paint",terrain,{"slot":slots.get_selected_id(),"radius":radius.value,"rule":rule.button_pressed,"min_h":lo.value,"max_h":hi.value,"min_slope":slo.value,"max_slope":shi.value,"preserve":preserve.button_pressed})
		status.text=result if not result.is_empty() else "Fırça hazır; arazide sürükle.")
	add_custom_control(panel)

func _number(parent: Control,title: String,lo: float,hi: float,step: float,value: float) -> SpinBox:
	var label:=Label.new()
	label.text=title
	parent.add_child(label)
	var spin:=SpinBox.new()
	spin.min_value=lo
	spin.max_value=hi
	spin.step=step
	spin.value=value
	spin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin
