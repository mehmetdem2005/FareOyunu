extends RefCounted

const MAP = "res://valley_data/p8_no_holes.json"
const BOUNDS = "res://valley_data/p8_height_bounds.json"
const MAP_SHA = "8d41bee426dfd3c4b6280b19d961f55bc69fc01856b2b4067ee5e0f654285857"
const BOUNDS_SHA = "df09e890f5c2e29de2996bc6e5b201b6820dd90b1bf78e08972401a7dcb55ae4"

static func digest(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

# Return null on unknown data; caller retains the original exact scan.
static func verified_fixture(data: Terrain3DData) -> Variant:
	var payload := FileAccess.get_file_as_string(MAP)
	if payload.sha256_text() != MAP_SHA:
		return null
	var record: Variant = JSON.parse_string(payload)
	if not record is Dictionary or record.size() != 16:
		return null
	for z in range(4):
		for x in range(4):
			var r := data.get_region(Vector2i(x,z))
			if r == null or r.control_map == null or r.control_map.get_format() != Image.FORMAT_RF or r.control_map.get_size() != Vector2i(512,512):
				return null
			var bytes := r.control_map.get_data()
			if bytes.size() != 1048576 or digest(bytes) != record.get("%d,%d" % [x,z], ""):
				return null
	return {"ok":true,"samples":4194304}

static func no_holes(img: Image) -> bool:
	if img == null or img.get_format() != Image.FORMAT_RF or img.get_size() != Vector2i(512,512):
		return false
	for bits in img.get_data().to_int32_array():
		if (bits & 4) != 0:
			return false
	return true

static func baked_bounds(t: Terrain3D) -> PackedFloat32Array:
	var payload := FileAccess.get_file_as_string(BOUNDS)
	if payload.sha256_text() != BOUNDS_SHA:
		return PackedFloat32Array()
	var record: Variant = JSON.parse_string(payload)
	if not record is Dictionary or not record.get("regions") is Dictionary or not record.get("ranges") is Array:
		return PackedFloat32Array()
	if record.regions.size() != 16 or record.ranges.size() != 2048:
		return PackedFloat32Array()
	var mapping := t.data.get_region_map()
	if mapping.size() != 1024:
		return PackedFloat32Array()
	var seen := {}
	for z in range(32):
		for x in range(32):
			var layer := mapping[z * 32 + x]
			if x >= 16 and x < 20 and z >= 16 and z < 20:
				if layer < 1 or layer > 16 or seen.has(layer):
					return PackedFloat32Array()
				seen[layer] = true
			elif layer != 0:
				return PackedFloat32Array()
	for z in range(4):
		for x in range(4):
			var region := t.data.get_region(Vector2i(x,z))
			if region == null or region.height_map == null or region.height_map.get_format() != Image.FORMAT_RF or region.height_map.get_size() != Vector2i(512,512):
				return PackedFloat32Array()
			var bytes := region.height_map.get_data()
			if bytes.size() != 1048576 or digest(bytes) != record.regions.get("%d,%d" % [x,z],""):
				return PackedFloat32Array()
	var out := PackedFloat32Array(record.ranges)
	for i in range(0,out.size(),2):
		if not is_finite(out[i]) or not is_finite(out[i+1]) or out[i] > out[i+1]:
			return PackedFloat32Array()
	return out
