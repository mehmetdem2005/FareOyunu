"""Pinned Godot 4.8 RC1: skip invalid heightfield faces before Plane normal calculation.
Keep triangle winding, valid faces and callback order. Do not alter stored NaN holes.
"""
from pathlib import Path
import sys, subprocess
root=Path(sys.argv[1])
expected="7c97c297793ce4711679491d34693a5719a79ebe"
assert subprocess.check_output(["git","-C",str(root),"rev-parse","HEAD"],text=True).strip()==expected
p=root/"modules/godot_physics_3d/godot_shape_3d.cpp"
s=p.read_text()
def replace(old,new,count):
    global s
    assert s.count(old)==count,(old[:100],s.count(old))
    s=s.replace(old,new)
# Ray path: check each face independently; preserve second face even if first is a hole.
old="""	p_params.face->normal = Plane(p_params.face->vertex[0], p_params.face->vertex[1], p_params.face->vertex[2]).normal;
	if (_heightmap_face_cull_segment(p_params)) {
		return true;
	}"""
new="""	if (p_params.face->vertex[0].is_finite() && p_params.face->vertex[1].is_finite() && p_params.face->vertex[2].is_finite()) {
		p_params.face->normal = Plane(p_params.face->vertex[0], p_params.face->vertex[1], p_params.face->vertex[2]).normal;
		if (_heightmap_face_cull_segment(p_params)) {
			return true;
		}
	}"""
replace(old,new,2)
# Shape culling path: retain valid-face callback and early return.
old="""			face.normal = Plane(face.vertex[0], face.vertex[1], face.vertex[2]).normal;
			if (p_callback(p_userdata, &face)) {
				return;
			}"""
new="""			if (face.vertex[0].is_finite() && face.vertex[1].is_finite() && face.vertex[2].is_finite()) {
				face.normal = Plane(face.vertex[0], face.vertex[1], face.vertex[2]).normal;
				if (p_callback(p_userdata, &face)) {
					return;
				}
			}"""
replace(old,new,2)
p.write_text(s)
print("FARE_HEIGHTMAP_HOLE_PATCH_OK four_faces")
