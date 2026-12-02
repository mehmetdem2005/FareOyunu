extends "res://tight_bounds_walk.gd"

func _apply_material() -> void:
	super._apply_material()
	shader_guard["matte_albedo"]=albedo_only
	if albedo_only:
		status.text="Mat albedo · güneş aydınlatması açık · speküler yansıma kapalı"
		if is_instance_valid(material_button):
			material_button.text="Tam PBR'ye geç"

func _smoke() -> void:
	if not _build_atlas():
		push_error("STOCK_GRASS_FAIL matte atlas guard")
		get_tree().quit(1)
		return
	var sun: DirectionalLight3D=$Sun
	var saved_specular:=sun.light_specular
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	_pose(280,55,PI)
	albedo_only=false
	static_enabled=true
	atlas_enabled=false
	_apply_material()
	await _settle()
	var original_pbr:=await _image()
	var original_hash:=grass_shader.code.sha256_text()
	for mode in range(3):
		albedo_only=true
		static_enabled=mode!=0
		atlas_enabled=mode==2
		_apply_material()
		if not grass_shader.code.contains("specular_disabled") or not grass_shader.code.contains("SPECULAR = 0.0;"):
			push_error("STOCK_GRASS_FAIL matte shader not selected")
			get_tree().quit(1)
			return
		sun.light_specular=0.0
		await _settle()
		var no_highlight:=await _image()
		sun.light_specular=1.0
		await _settle()
		var highlight:=await _image()
		var diff:=_diff(no_highlight,highlight)
		diff["mode"]=mode
		print("STOCK_MATTE_VISUAL ",JSON.stringify(diff))
		if int(diff.get("max_delta",999))>1:
			push_error("STOCK_GRASS_FAIL matte sun specular response")
			get_tree().quit(1)
			return
	sun.light_specular=saved_specular
	albedo_only=false
	static_enabled=true
	atlas_enabled=false
	_apply_material()
	await _settle()
	var restored:=await _image()
	var diff:=_diff(original_pbr,restored)
	if grass_shader.code.sha256_text()!=original_hash or int(diff.get("max_delta",999))>1:
		push_error("STOCK_GRASS_FAIL PBR restoration")
		get_tree().quit(1)
		return
	print("STOCK_MATTE_PBR_RESTORED ",JSON.stringify(diff))
	panel.show()
	stick.show()
	await super._smoke()
