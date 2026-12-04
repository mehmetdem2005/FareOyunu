"""P5.3c diagnostic API only. Apply after P6. Fail on source drift."""
from pathlib import Path
import shutil,sys
root=Path(sys.argv[1])/"src"
here=Path(__file__).resolve().parent
shutil.copyfile(here/"triangle_kernel.h",root/"fare_p5_triangle_kernel.h")
def edit(name,old,new):
    p=root/name
    s=p.read_text()
    if s.count(old)!=1:raise RuntimeError(f"P5 anchor drift: {name}: {old}")
    p.write_text(s.replace(old,new,1))
edit("terrain_3d_collision.h","Dictionary bake_full_collision_cache(const String &p_dir);", """Dictionary bake_full_collision_cache(const String &p_dir);
	// Diagnostic caller-provided snapshot only; never changes active physics.
	PackedFloat32Array p5_test_batch(const PackedFloat32Array &heights, const PackedByteArray &blocked, int n, float spacing, const Vector2 &origin, const PackedVector3Array &queries);
	Vector4 p5_test_single(const PackedFloat32Array &heights, const PackedByteArray &blocked, int n, float spacing, const Vector2 &origin, const Vector3 &query);""")
edit("terrain_3d_collision.cpp",'#include "fare_p6_collision.h"', '#include "fare_p6_collision.h"\n#include "fare_p5_triangle_kernel.h"')
edit("terrain_3d_collision.cpp","void Terrain3DCollision::_bind_methods() {", """void Terrain3DCollision::_bind_methods() {
	ClassDB::bind_method(D_METHOD("p5_test_batch", "heights", "blocked", "n", "spacing", "origin", "queries"), &Terrain3DCollision::p5_test_batch);
	ClassDB::bind_method(D_METHOD("p5_test_single", "heights", "blocked", "n", "spacing", "origin", "query"), &Terrain3DCollision::p5_test_single);""")
with (root/"terrain_3d_collision.cpp").open("a") as f:
    f.write(r'''
// No live enable switch. Input supplied by diagnostic owner; not a certification API.
static fare_p5::Region fare_p5_test_region(const PackedFloat32Array &h, const PackedByteArray &b, int n, float spacing, const Vector2 &o) {
	return {h.ptr(), size_t(h.size()), n, spacing, float(o.x), float(o.y), b.ptr(), size_t(b.size()), true};
}
PackedFloat32Array Terrain3DCollision::p5_test_batch(const PackedFloat32Array &heights, const PackedByteArray &blocked, int n, float spacing, const Vector2 &origin, const PackedVector3Array &queries) {
	PackedFloat32Array result;
	const auto r = fare_p5_test_region(heights, blocked, n, spacing, origin);
	if (!fare_p5::valid(r) || queries.size() > 262144) return result;
	result.resize(queries.size() * 4);
	float *dst = result.ptrw();
	const Vector3 *src = queries.ptr();
	for (int64_t i=0; i<queries.size(); ++i) {
		fare_p5::Hit h{};
		if (fare_p5::predict(r, {float(src[i].x), float(src[i].z), float(src[i].y)}, h)) {
			dst[4*i]=h.height; dst[4*i+1]=h.nx; dst[4*i+2]=h.ny; dst[4*i+3]=h.nz;
		} else { dst[4*i]=NAN; dst[4*i+1]=0; dst[4*i+2]=0; dst[4*i+3]=0; }
	}
	return result;
}
Vector4 Terrain3DCollision::p5_test_single(const PackedFloat32Array &heights, const PackedByteArray &blocked, int n, float spacing, const Vector2 &origin, const Vector3 &query) {
	const auto r = fare_p5_test_region(heights, blocked, n, spacing, origin);
	fare_p5::Hit h{};
	if (!fare_p5::predict(r, {float(query.x),float(query.z),float(query.y)}, h)) return Vector4(NAN,0,0,0);
	return Vector4(h.height,h.nx,h.ny,h.nz);
}
''')
print("FARE_P5_DIAGNOSTIC_API_PATCH_OK")
