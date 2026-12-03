extends SceneTree
const MODE=preload("res://gameplay/pbr_mode.gd")
const TOUCH=preload("res://gameplay/touch.gd")
func _initialize():call_deferred("run")
func run():
	var p=MODE.new()
	var mat:=StandardMaterial3D.new()
	var img:=Image.create_empty(4,4,false,Image.FORMAT_RGBA8);img.fill(Color.WHITE)
	var tex:=ImageTexture.create_from_image(img)
	mat.albedo_texture=tex;mat.normal_texture=tex;mat.normal_enabled=true;mat.ao_texture=tex;mat.ao_enabled=true;mat.roughness_texture=tex;mat.roughness=.73;mat.metallic_specular=.28
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	p.register_material(mat);p.register_material(mat);assert(p.materials.size()==1)
	p.set_enabled(false)
	assert(not mat.normal_enabled and not mat.ao_enabled and mat.roughness_texture==null and mat.roughness==1.0 and mat.metallic_specular==0.0)
	assert(mat.albedo_texture==tex and mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	var later:=StandardMaterial3D.new();later.normal_enabled=true;p.register_material(later);assert(not later.normal_enabled)
	p.set_enabled(true)
	assert(mat.normal_enabled and mat.ao_enabled and mat.roughness_texture==tex and is_equal_approx(mat.roughness,.73) and later.normal_enabled)
	var ui=TOUCH.new();root.add_child(ui);ui.size=Vector2(1000,600);await process_frame
	ui.size=Vector2(1000,600)
	var left:=InputEventScreenTouch.new();left.index=1;left.position=Vector2(120,450);left.pressed=true;ui._input(left)
	var right:=InputEventScreenTouch.new();right.index=2;right.position=Vector2(700,280);right.pressed=true;ui._input(right)
	var e:=InputEventScreenTouch.new();e.index=3;e.position=ui.button_center(4);e.pressed=true
	ui.pbr_changed.connect(p.set_enabled);ui._input(e)
	assert(not p.enabled and not ui.pbr_enabled and ui.move_id==1 and ui.look_id==2)
	ui._input(e)
	assert(p.enabled and ui.pbr_enabled)
	print("PBR_MODE_PASS material_restore alpha_preserved late_registration touch_ownership")
	ui.queue_free();await process_frame;quit()
