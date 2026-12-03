extends RefCounted
## A/B rendering-cost test. Preserve materials and keep source maps resident.
var enabled:bool=true
var materials:Dictionary={}
var terrain_material:Object
const OFF={"normal_enabled":false,"ao_enabled":false,"roughness_texture":null,"metallic_texture":null,"orm_texture":null,"roughness":1.0,"metallic":0.0,"metallic_specular":0.0,"detail_enabled":false}
func register_material(mat:Material):
	if mat==null or materials.has(mat):return
	if mat is BaseMaterial3D:
		var state:Dictionary={}
		for p:Dictionary in mat.get_property_list():
			var name:String=p.name
			if OFF.has(name):state[name]=mat.get(name)
		materials[mat]=state
		if not enabled:apply_material(mat,state)
	elif mat is ShaderMaterial and mat.shader!=null and mat.shader.resource_path.ends_with("/rock.gdshader"):
		materials[mat]={}
		mat.set_shader_parameter("pbr_enabled",enabled)
func register_mesh(mesh:Mesh):
	if mesh==null:return
	for i in range(mesh.get_surface_count()):register_material(mesh.surface_get_material(i))
func register_tree(node:Node):
	if node is MeshInstance3D:
		register_mesh(node.mesh)
		if node.mesh!=null:
			for i in range(node.mesh.get_surface_count()):register_material(node.get_surface_override_material(i))
	elif node is MultiMeshInstance3D and node.multimesh!=null:register_mesh(node.multimesh.mesh)
	if node is GeometryInstance3D:register_material(node.material_override)
	for child in node.get_children():register_tree(child)
func apply_material(mat:Material,state:Dictionary):
	if mat is BaseMaterial3D:
		for name in state:mat.set(name,state[name] if enabled else OFF[name])
	elif mat is ShaderMaterial:mat.set_shader_parameter("pbr_enabled",enabled)
func set_enabled(value:bool):
	if enabled==value:return
	enabled=value
	if is_instance_valid(terrain_material):terrain_material.set_shader_param("pbr_enabled",value)
	for mat:Material in materials:apply_material(mat,materials[mat])
