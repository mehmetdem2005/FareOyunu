@tool
extends RefCounted
const AutoMobile=preload("res://addons/terrain_3d/src/mobile_auto_profile.gd")
const Setup=preload("res://addons/terrain_3d/src/mobile_size_setup.gd")
const MobileProfile=preload("res://addons/terrain_3d/src/mobile_shader_profile.gd")
var plugin: EditorPlugin
var dialog: ConfirmationDialog
var target: Terrain3D
var region: OptionButton
var spacing: SpinBox
var nx: SpinBox
var nz: SpinBox
var info: Label
var result: Label
var pick_mode: OptionButton
var gpu:=true
var count:=0
var total_us:=0
var max_us:=0
var samples: Array[int]=[]
var trace_started:=0
var trace_active:=false

func install(owner: EditorPlugin) -> void:
	plugin=owner
	dialog=ConfirmationDialog.new()
	dialog.title="Terrain3D · Arazi boyutu"
	dialog.ok_button_text="Oluştur"
	var v:=VBoxContainer.new()
	dialog.add_child(v)
	region=OptionButton.new()
	for n in [64,128,256,512,1024,2048]:
		region.add_item(str(n)+" örnek",n)
	region.select(1)
	v.add_child(region)
	spacing=_spin(v,"Nokta aralığı (m)",.25,10,.25,.25)
	nx=_spin(v,"X bölge sayısı",1,16,1,1)
	nz=_spin(v,"Z bölge sayısı",1,16,1,1)
	info=Label.new()
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	result=Label.new()
	result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	v.add_child(result)
	region.item_selected.connect(func(_i: int): _refresh())
	for f in [spacing,nx,nz]:
		f.value_changed.connect(func(_value: float): _refresh())
	dialog.confirmed.connect(_create)
	plugin.add_child(dialog)
	plugin.add_tool_menu_item("Terrain3D: Arazi boyutu",open)
	plugin.add_tool_menu_item("Terrain3D: GPU / CPU temas testi",toggle_pick)
	plugin.add_tool_menu_item("Terrain3D: Temas ölçümü başlat / bitir",toggle_trace)

func uninstall() -> void:
	if is_instance_valid(plugin):
		for item in ["Terrain3D: Arazi boyutu","Terrain3D: GPU / CPU temas testi","Terrain3D: Temas ölçümü başlat / bitir"]:
			plugin.remove_tool_menu_item(item)
	if is_instance_valid(dialog):
		dialog.queue_free()

func _spin(v: VBoxContainer,label: String,lo: float,hi: float,step: float,value: float) -> SpinBox:
	var l:=Label.new()
	l.text=label
	v.add_child(l)
	var s:=SpinBox.new()
	s.min_value=lo
	s.max_value=hi
	s.step=step
	s.value=value
	v.add_child(s)
	return s

func open() -> void:
	target=plugin.get("terrain") as Terrain3D
	if not is_instance_valid(target) or target.data==null:
		push_warning("Önce Terrain3D node'unu seç.")
		return
	result.text="Yalnız boş arazi oluşturulur. Mevcut bölgeler korunur."
	_refresh()
	dialog.popup_centered_ratio(.72)

func _refresh() -> void:
	var r:=region.get_selected_id()
	var n:=int(nx.value*nz.value)
	var pixels:=n*r*r
	info.text="Alan: %.2f × %.2f m\n%d bölge · %d örnek\nHam üç harita: yaklaşık %.1f MiB (GPU ve mip hariç)"%[nx.value*r*spacing.value,nz.value*r*spacing.value,n,pixels,float(pixels)*12.0/1048576.0]
	dialog.get_ok_button().disabled=not is_instance_valid(target) or target.data==null or target.data.get_region_count()!=0 or not target.data_directory.is_empty() or n>64 or pixels>4194304

func _create() -> void:
	if not is_instance_valid(target):
		return
	var directory: String="res://terrain_data/terrain_"+str(Time.get_unix_time_from_system()).replace(".","_")+"_"+str(target.get_instance_id())
	var r: Dictionary=Setup.create_grid(target,region.get_selected_id(),spacing.value,int(nx.value),int(nz.value),directory)
	print("STOCK_TERRAIN_CREATE ",r)
	if not r.get("ok",false):
		push_warning(str(r.get("message","")))
	else:
		var profile: Dictionary=r.get("auto_mobile",{})
		result.text=("%s · Mobil native profil %d"%[r.message,int(profile.mode)]) if profile.get("apply",false) else str(r.message)
		EditorInterface.mark_scene_as_unsaved()

func prepare_empty(t: Terrain3D) -> void:
	if is_instance_valid(t) and t.data!=null and t.data.get_region_count()==0 and t.data_directory.is_empty():
		t.material.world_background=Terrain3DMaterial.NONE
		AutoMobile.configure_new(t,false)
		if not t.material.shader_override_enabled:
			var configured: Dictionary=MobileProfile.apply(t)
			if not configured.get("ok",false):
				push_warning("Mobil shader: "+str(configured))

func toggle_pick() -> void:
	if trace_active:
		toggle_trace()
	gpu=not gpu
	print("STOCK_PICK_MODE ", "GPU official" if gpu else "CPU diagnostic (not equivalent precision)")

func pick(t: Terrain3D,origin: Vector3,direction: Vector3) -> Vector3:
	var begin:=Time.get_ticks_usec() if trace_active else 0
	var hit:=t.get_intersection(origin,direction,gpu)
	if trace_active:
		var elapsed:=Time.get_ticks_usec()-begin
		count+=1
		total_us+=elapsed
		max_us=maxi(max_us,elapsed)
		if samples.size()<30000:
			samples.append(elapsed)
	return hit

func toggle_trace() -> void:
	if not trace_active:
		count=0
		total_us=0
		max_us=0
		samples.clear()
		trace_started=Time.get_ticks_msec()
		trace_active=true
		print("STOCK_PICK_TRACE START")
		return
	trace_active=false
	var sorted:=samples.duplicate()
	sorted.sort()
	var p95: int=int(sorted[clampi(ceili(sorted.size()*.95)-1,0,sorted.size()-1)]) if not sorted.is_empty() else 0
	var payload: Dictionary={"mode":"gpu" if gpu else "cpu","count":count,"mean_us":float(total_us)/maxi(count,1),"p95_us":p95,"max_us":max_us,"duration_ms":Time.get_ticks_msec()-trace_started,"samples_us":samples,"godot":Engine.get_version_info(),"device":OS.get_model_name(),"renderer":RenderingServer.get_current_rendering_method()}
	var path: String="user://Terrain3D_pick_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(payload))
	print("STOCK_PICK_TRACE ",ProjectSettings.globalize_path(path)," count=",count," p95_us=",p95," max_us=",max_us)
