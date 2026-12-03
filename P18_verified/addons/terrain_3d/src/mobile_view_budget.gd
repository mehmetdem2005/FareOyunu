@tool
extends Node
const ViewObserver = preload("res://addons/terrain_3d/src/mobile_view_observer.gd")
## Görüntü bütçesi terrain verisinden ve fizik kapsamından bağımsızdır.
## Terrain3D altında eklenebilir; yoksa Terrain alanına düğümü ata.

@export var terrain: Terrain3D
@export var camera: Camera3D
@export var auto_apply := true
@export_group("Görüntü")
## Görünür clipmap parçası, örnek cinsinden. Kayıtlı bölgeleri yeniden boyutlandırmaz.
@export_range(16,128,8) var mesh_chunk_samples := 48
@export_range(2,9,1) var mesh_lod_levels := 4
@export var apply_camera_limits := true
@export_range(40.0,115.0,1.0) var camera_fov := 75.0
@export_range(24.0,4096.0,1.0) var camera_far_m := 160.0
@export_group("Örtülme")
## Kendi sahnendeki sabit duvar OccluderInstance3D düğümleri de kullanılır.
@export var use_occlusion := true
## Açık dünyada boşta CPU işi yapmamak için örtülmeyi bölgeyle sınırla.
@export var only_inside_occlusion_zones := false
## Dünya koordinatında kutular. Yalnızca seçili kutuya giren kamera örtülme kullanır.
@export var occlusion_zones: Array[AABB] = []
## Havadan görüntüde arazi örtülmesini devreden çıkararak ufku korur.
@export_range(2.0,30.0,0.5) var max_terrain_camera_height_m := 10.0
## Yalnızca bu görünümün viewport'unda çalışır; başka kamera/oyuncu fiziğini etkilemez.
@export var baked_terrain_occluder: ArrayOccluder3D
@export var baked_signature := ""
## Daha yüksek sayı daha seyrek ve daha muhafazakâr örtülme demektir.
@export_range(4,7,1) var occluder_lod := 6
@export_tool_button("Arazi örtücüsünü hazırla") var bake_button: Callable = bake_terrain_occluder
@export_group("Fizik")
## Kamera dışında NPC'ler için Full / Game. Geniş dünyada fizik belleğini ayrıca ölç.
@export var full_world_physics := true

var _terrain: Terrain3D
var _viewport: Viewport
var _terrain_occluder: OccluderInstance3D
var _observer: Node3D
var occlusion_requested := false
var _validated_resource: ArrayOccluder3D
var _validated_signature := ""
var _ground_xz := Vector2(INF,INF)
var _ground_height := NAN

func _ready() -> void:
	if not Engine.is_editor_hint() and auto_apply:
		apply_profile.call_deferred()

func _target() -> Terrain3D:
	return terrain if is_instance_valid(terrain) else get_parent() as Terrain3D

static func world_signature(t: Terrain3D) -> String:
	if not is_instance_valid(t) or t.data==null or t.tessellation_level!=0 or t.data.get_region_count()==0:
		return ""
	if t.material==null or t.material.world_background!=Terrain3DMaterial.NONE:
		return ""
	var locations: Array[Vector2i]=[]
	for loc in t.data.get_region_locations(): locations.append(loc)
	locations.sort_custom(func(a:Vector2i,b:Vector2i): return a.y<b.y or (a.y==b.y and a.x<b.x))
	if locations.size()!=t.data.get_region_count():
		return ""
	var h:=HashingContext.new()
	if h.start(HashingContext.HASH_SHA256)!=OK: return ""
	h.update(("%d:%.9f;"%[t.region_size,t.vertex_spacing]).to_utf8_buffer())
	for loc in locations:
		var r:=t.data.get_region(loc)
		if r==null or r.height_map==null or r.control_map==null: return ""
		h.update(("%d,%d;"%[loc.x,loc.y]).to_utf8_buffer())
		h.update(r.height_map.get_data())
		h.update(r.control_map.get_data())
	return h.finish().hex_encode()

static func make_conservative_occluder(t: Terrain3D, lod: int) -> ArrayOccluder3D:
	if world_signature(t).is_empty(): return null
	var mesh: Mesh=t.bake_mesh(clampi(lod,4,7),Terrain3DData.HEIGHT_FILTER_MINIMUM)
	if mesh==null or mesh.get_surface_count()!=1: return null
	var arrays: Array=mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_INDEX]==null: return null
	var occ:=ArrayOccluder3D.new()
	# Keep the occluder below even conservative clipmap surfaces. It
	# is better to miss extra culls than expose a visible hole.
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var margin := maxf(2.0,t.vertex_spacing*16.0)
	for i in range(vertices.size()):
		vertices[i].y-=margin
	occ.set_arrays(vertices,arrays[Mesh.ARRAY_INDEX])
	return occ if not occ.indices.is_empty() else null

func bake_terrain_occluder() -> void:
	var t:=_target()
	var occ:=make_conservative_occluder(t,occluder_lod)
	if occ==null:
		push_warning("Terrain3D: örtücü için veri, sabit arka plan ve tessellation=0 gerekli.")
		return
	# Compact binary resource for large meshes: in Inspector save this as .res.
	baked_terrain_occluder=occ
	baked_signature=world_signature(t)
	notify_property_list_changed()
	if Engine.is_editor_hint(): EditorInterface.mark_scene_as_unsaved()

func apply_profile() -> bool:
	if Engine.is_editor_hint(): return false
	var t:=_target()
	if not is_instance_valid(t) or t.data==null or t.data.get_region_count()==0: return false
	if is_instance_valid(_terrain) and _terrain!=t: return false
	_terrain=t
	_viewport=camera.get_viewport() if is_instance_valid(camera) else t.get_viewport()
	if is_instance_valid(camera) and apply_camera_limits:
		camera.fov=camera_fov
		camera.far=maxf(camera_far_m,camera.near+1.0)
	if t.mesh_size!=mesh_chunk_samples: t.mesh_size=mesh_chunk_samples
	if t.mesh_lods!=mesh_lod_levels: t.mesh_lods=mesh_lod_levels
	if full_world_physics and t.collision_mode!=3: t.collision_mode=3
	set_occlusion_enabled(use_occlusion)
	return true

func _prepare_terrain_occluder() -> void:
	if not is_instance_valid(_terrain) or baked_terrain_occluder==null or baked_signature.is_empty(): return
	if baked_terrain_occluder==_validated_resource and baked_signature==_validated_signature: return
	_validated_resource=baked_terrain_occluder
	_validated_signature=baked_signature
	if is_instance_valid(_terrain_occluder): _terrain_occluder.hide()
	if world_signature(_terrain)!=baked_signature: return
	if not is_instance_valid(_terrain_occluder):
		_terrain_occluder=OccluderInstance3D.new()
		_terrain_occluder.name="MobileTerrainOccluder"
		_terrain.add_child(_terrain_occluder)
		for signal_name in [&"height_maps_changed",&"control_maps_changed",&"region_map_changed"]:
			if not _terrain.data.is_connected(signal_name,_invalidate_terrain_occluder):
				_terrain.data.connect(signal_name,_invalidate_terrain_occluder)
	_terrain_occluder.occluder=baked_terrain_occluder
	_terrain_occluder.show()

func _prepare_observer() -> void:
	if not is_instance_valid(camera): return
	if is_instance_valid(_observer) and _observer.get_parent()==camera: return
	if is_instance_valid(_observer):
		_observer.set_notify_transform(false)
		_observer.queue_free()
	_observer=ViewObserver.new()
	camera.add_child(_observer)
	_observer.changed.connect(_refresh_occlusion)

func set_occlusion_enabled(enable: bool) -> void:
	occlusion_requested=enable
	if enable:
		_prepare_terrain_occluder()
		_prepare_observer()
	if is_instance_valid(_observer): _observer.set_notify_transform(enable)
	_refresh_occlusion()

func _refresh_occlusion() -> void:
	if not is_instance_valid(_viewport): return
	var allow:=occlusion_requested
	var pos:=Vector3.ZERO
	if allow and is_instance_valid(camera):
		pos=camera.global_position
	if allow and only_inside_occlusion_zones:
		allow=false
		if is_instance_valid(camera):
			for zone in occlusion_zones:
				if zone.has_point(pos):
					allow=true
					break
	if allow and has_valid_terrain_occluder() and is_instance_valid(camera) and is_instance_valid(_terrain):
		var xz:=Vector2(pos.x,pos.z)
		if xz!=_ground_xz:
			_ground_xz=xz
			_ground_height=_terrain.data.get_height(pos)
		allow=is_finite(_ground_height) and pos.y-_ground_height<=max_terrain_camera_height_m
	if _viewport.use_occlusion_culling!=allow: _viewport.use_occlusion_culling=allow

func has_valid_terrain_occluder() -> bool:
	return is_instance_valid(_terrain_occluder) and _terrain_occluder.visible

func _invalidate_terrain_occluder() -> void:
	_ground_xz=Vector2(INF,INF)
	if is_instance_valid(_terrain_occluder): _terrain_occluder.hide()
	_refresh_occlusion()

func _exit_tree() -> void:
	if is_instance_valid(_observer): _observer.queue_free()
	if is_instance_valid(_terrain_occluder):
		_terrain_occluder.hide()
		_terrain_occluder.queue_free()
