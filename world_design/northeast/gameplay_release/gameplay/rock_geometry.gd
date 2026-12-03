extends RefCounted
## Render and collision share these exact seeded triangles.
static func make(seed:int)->ArrayMesh:
	var rng=RandomNumberGenerator.new();rng.seed=940723+seed*713
	var n=FastNoiseLite.new();n.seed=940723+seed*23;n.frequency=1.8
	var m=SphereMesh.new();m.radial_segments=13;m.rings=7;m.radius=.8;m.height=1.3
	var arrays=m.get_mesh_arrays();var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV];var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var stretch=Vector3(rng.randf_range(.8,1.4),rng.randf_range(.58,.98),rng.randf_range(.8,1.3))
	for i in range(verts.size()):
		var v=verts[i];var w=1.0+n.get_noise_3dv(v*2.1)*.42;v=v*w*stretch;v.y+=.14*sin(v.x*3+seed);verts[i]=v
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=null;arrays[Mesh.ARRAY_TANGENT]=null
	var base=ArrayMesh.new();base.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var st=SurfaceTool.new();st.create_from(base,0);st.generate_normals();st.generate_tangents();var rock=st.commit()
	return rock
static func collision_for(mesh:Mesh)->ConcavePolygonShape3D:
	var shape:ConcavePolygonShape3D=mesh.create_trimesh_shape()
	shape.backface_collision=false
	return shape
static func add_instance(parent:Node3D,shape:ConcavePolygonShape3D,tx:Transform3D)->StaticBody3D:
	# Uniform scale is required. Separate bodies preserve narrow broadphase bounds.
	var body:=StaticBody3D.new()
	body.collision_layer=1;body.collision_mask=0
	body.set_meta("surface_kind","rock")
	var collider:=CollisionShape3D.new();collider.shape=shape
	body.add_child(collider);parent.add_child(body)
	body.position=tx.origin;body.rotation=tx.basis.orthonormalized().get_euler()
	collider.scale=Vector3.ONE*tx.basis.x.length()
	return body
