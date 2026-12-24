extends RefCounted
# Grass, flowers and bushes hide where the floor of a faction lies. Trees keep their own material.
const CODE="""
#include "res://rts/plating_root.gdshaderinc"
"""
func dress(main,plating:Plating):
	if main.scenery==null: return
	var trees={}
	for q in main.map.trees: trees[q[3]]=true
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=main.leaf.shader.code.replace("uniform float time;",CODE+"#define time floor_clock\n").replace("void vertex(){","void vertex(){\n\tVERTEX*=grown(MODEL_MATRIX[3].xyz);")
	main.Biomes.Flora.paint(mat)
	mat.set_shader_parameter("floor_plan",Plating.pictures().floor_plan)
	mat.set_shader_parameter("floor_table",plating.image)
	mat.set_shader_parameter("floor_origin",plating.origin)
	mat.set_shader_parameter("floor_grid",plating.grid)
	plating.skin.append(mat)
	for n in main.scenery.get_children():
		if n is MultiMeshInstance3D and n.get_meta("skin","")=="leaf" and not trees.has(String(n.name)): n.material_override=mat
