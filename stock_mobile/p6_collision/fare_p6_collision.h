// P6: exact FULL_GAME heightfield payloads, no serialized engine RIDs.
// Only little-endian, single precision, finite-world RF maps are supported.
// Other configurations fall back to original Terrain3D sampling.
#include <godot_cpp/classes/dir_access.hpp>
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/hashing_context.hpp>
#include <godot_cpp/classes/image.hpp>
#include <cstring>
#include <cmath>

namespace fare_p6 {
static bool supported(Terrain3D *terrain) {
	const uint16_t endian = 1;
	return sizeof(real_t) == 4 && *reinterpret_cast<const uint8_t *>(&endian) == 1 &&
			terrain && terrain->get_data() && terrain->get_material().is_valid() &&
			terrain->get_material()->get_world_background() == Terrain3DMaterial::NONE;
}
static PackedByteArray sha(const PackedByteArray &bytes) {
	Ref<HashingContext> ctx;
	ctx.instantiate();
	if (ctx->start(HashingContext::HASH_SHA256) != OK || ctx->update(bytes) != OK) return {};
	return ctx->finish();
}
// Content address only the exact vertices used by this shape. NONE background
// means no dependence on ground level or blending. Control RF bit 2 is the hole bit.
static PackedByteArray key(Terrain3D *terrain, const Vector2i &loc, int n) {
	if (!supported(terrain) || n < 1 || n > 2048) return {};
	const Terrain3DData *data = terrain->get_data();
	Ref<HashingContext> ctx;
	ctx.instantiate();
	if (ctx->start(HashingContext::HASH_SHA256) != OK) return {};
	PackedByteArray meta = String("FARE_P6_RF_V1_629bbd65526bbdc3d1aa371840c7028055c30b02").to_utf8_buffer();
	PackedByteArray coords;
	coords.resize(16);
	coords.encode_s32(0, loc.x);
	coords.encode_s32(4, loc.y);
	coords.encode_s32(8, n);
	coords.encode_float(12, float(terrain->get_vertex_spacing()));
	meta.append_array(coords);
	if (ctx->update(meta) != OK) return {};
	for (int dz = 0; dz <= 1; ++dz) {
		for (int dx = 0; dx <= 1; ++dx) {
			const Terrain3DRegion *r = data->get_region_ptr(loc + Vector2i(dx, dz));
			PackedByteArray tag;
			tag.resize(1);
			tag.set(0, r && !r->is_deleted() ? 1 : 0);
			if (ctx->update(tag) != OK) return {};
			if (!r || r->is_deleted()) {
				if (dx == 0 && dz == 0) return {};
				continue;
			}
			const int w = dx ? 1 : n;
			const int h = dz ? 1 : n;
			for (int map = 0; map < 2; ++map) {
				Ref<Image> image = map == 0 ? r->get_height_map() : r->get_control_map();
				if (image.is_null() || image->get_format() != Image::FORMAT_RF ||
						image->get_width() != n || image->get_height() != n || image->has_mipmaps()) return {};
				PackedByteArray raw = image->get_data();
				if (raw.size() != int64_t(n) * n * 4) return {};
				PackedByteArray selected;
				if (map == 0 && w == n && h == n) {
					if (ctx->update(raw) != OK) return {};
					continue;
				}
				selected.resize(int64_t(w) * h * (map == 0 ? 4 : 1));
				const uint8_t *src = raw.ptr();
				uint8_t *dst = selected.ptrw();
				for (int z = 0; z < h; ++z) {
					for (int x = 0; x < w; ++x) {
						const int i = z * n + x;
						const int j = z * w + x;
						if (map == 0) std::memcpy(dst + 4 * j, src + 4 * i, 4);
						else dst[j] = (src[4 * i] & 4) ? 1 : 0;
					}
				}
				if (ctx->update(selected) != OK) return {};
			}
		}
	}
	return ctx->finish();
}
static bool safe_dir(const String &dir) {
	return !dir.is_empty() && (dir.begins_with("res://") || dir.begins_with("user://")) && !dir.contains("..");
}
static String path(const String &dir, const PackedByteArray &k) {
	return dir.path_join(k.hex_encode() + String(".bin"));
}
static Dictionary read(const String &dir, const PackedByteArray &k, const Vector2i &pos, int n) {
	if (!safe_dir(dir) || k.size() != 32 || n < 1 || n > 2048) return {};
	const int64_t count = int64_t(n + 1) * (n + 1);
	const int64_t bytes = count * 4;
	const String filename = path(dir, k);
	if (!FileAccess::file_exists(filename)) return {};
	Ref<FileAccess> f = FileAccess::open(filename, FileAccess::READ);
	if (f.is_null() || int64_t(f->get_length()) != 64 + bytes) return {};
	PackedByteArray stored_key = f->get_buffer(32);
	PackedByteArray digest = f->get_buffer(32);
	PackedByteArray payload = f->get_buffer(bytes);
	if (stored_key != k || payload.size() != bytes || digest.size() != 32 || sha(payload) != digest) return {};
	PackedRealArray heights;
	heights.resize(count);
	std::memcpy(heights.ptrw(), payload.ptr(), bytes);
	real_t lo = FLT_MAX, hi = -FLT_MAX;
	const real_t *v = heights.ptr();
	for (int64_t i = 0; i < count; ++i) {
		if (std::isinf(v[i])) return {};
		if (!std::isnan(v[i])) { lo = MIN(lo, v[i]); hi = MAX(hi, v[i]); }
	}
	Dictionary d;
	d["width"] = n + 1;
	d["depth"] = n + 1;
	d["heights"] = heights;
	d["min_height"] = lo;
	d["max_height"] = hi;
	// Identical rotation, integer center and scaling path as upstream.
	d["xform"] = Transform3D(Basis(V3_UP, Math_PI * .5), v2iv3(pos + V2I(n / 2)));
	return d;
}
static bool write(const String &dir, const PackedByteArray &k, const Dictionary &d, const Vector2i &pos, int n) {
	if (!safe_dir(dir) || !dir.begins_with("user://") || k.size() != 32 || d.is_empty()) return false;
	if (!read(dir, k, pos, n).is_empty()) return true;
	PackedRealArray heights = d["heights"];
	const int64_t count = int64_t(n + 1) * (n + 1);
	if (heights.size() != count) return false;
	PackedByteArray bytes;
	bytes.resize(count * 4);
	std::memcpy(bytes.ptrw(), heights.ptr(), bytes.size());
	const PackedByteArray digest = sha(bytes);
	if (digest.size() != 32) return false;
	const String target = path(dir, k);
	const String tmp = target + String(".tmp.") + String::num_uint64(Time::get_singleton()->get_ticks_usec());
	Ref<FileAccess> f = FileAccess::open(tmp, FileAccess::WRITE);
	if (f.is_null()) return false;
	f->store_buffer(k);
	f->store_buffer(digest);
	f->store_buffer(bytes);
	f->flush();
	const bool ok = f->get_error() == OK;
	f->close();
	if (!ok || DirAccess::rename_absolute(tmp, target) != OK) {
		DirAccess::remove_absolute(tmp);
		return false;
	}
	return !read(dir, k, pos, n).is_empty();
}
} // namespace fare_p6
