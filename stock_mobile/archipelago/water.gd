extends Node3D
const Land=preload("res://archipelago/landscape.gd")
const ShaderCode=preload("res://archipelago/water.gdshader")
func build(land: Land,shore: Texture2D) -> void:
	var sea:=ShaderMaterial.new()
	sea.shader=ShaderCode
	sea.set_shader_parameter("shore_height",shore)
	# Share identical GPU geometry across every sea tile. Camera far plane still determines visibility.
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(128,128)
	mesh.subdivide_width=31
	mesh.subdivide_depth=31
	for z in range(-1,5):
		for x in range(-1,5):
			var node:=MeshInstance3D.new()
			node.mesh=mesh
			node.material_override=sea
			node.position=Vector3(x*128+64,-.035,z*128+64)
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.extra_cull_margin=.25
			add_child(node)
	var material:=sea.duplicate() as ShaderMaterial
	material.set_shader_parameter("river",true)
	material.set_shader_parameter("shallow",Color(.09,.39,.27))
	for r: Vector4 in Land.RIVERS:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count:=ceili(r.y-r.x)
		for j in range(count):
			var x0:=lerpf(r.x,r.y,float(j)/count)
			var x1:=lerpf(r.x,r.y,float(j+1)/count)
			for k: Vector2 in [Vector2(0,0),Vector2(0,1),Vector2(1,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]:
				var x: float=lerpf(x0,x1,k.y)
				var z: float=land.river_z(r,x)+(k.x*2.0-1.0)*land.river_width(r,x)
				st.set_uv(Vector2(k.x,x-r.x))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(x,land.river_y(r,x)-.025,z))
		st.generate_tangents()
		var node:=MeshInstance3D.new()
		node.mesh=st.commit()
		node.material_override=material
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
