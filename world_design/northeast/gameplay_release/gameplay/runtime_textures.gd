extends RefCounted
## Choose before loading the PackedScene, avoiding transient raw + ASTC GPU allocations.
const RAW_ROOT="res://northeast/paint/runtime/"
const ASTC_ROOT="res://northeast/paint/runtime_astc/"
const RAW_SCENE="res://Kuzeydogu_Adasi_Runtime.tscn"
const ASTC_SCENE="res://Kuzeydogu_Adasi_ASTC.tscn"
static func scene_path(root:String)->String:
	return ASTC_SCENE if root==ASTC_ROOT else RAW_SCENE
static func select_root()->String:
	if "--raw-terrain" in OS.get_cmdline_user_args():return RAW_ROOT
	var rd:=RenderingServer.get_rendering_device()
	if rd==null:return RAW_ROOT
	var usage:int=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	if not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK,usage):return RAW_ROOT
	if not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_SRGB_BLOCK,usage):return RAW_ROOT
	if not ResourceLoader.exists(ASTC_SCENE):return RAW_ROOT
	var files:=DirAccess.get_files_at(ASTC_ROOT);var count:int=0
	for file:String in files:
		if file.ends_with(".res"):count+=1
	if count!=56:return RAW_ROOT
	return ASTC_ROOT
