extends RefCounted
# Grass, flowers and bushes hide where the floor of a faction lies. Trees keep their own material.
const Fold=preload("res://rts/flora/fold.gd")
const CODE="""
#include "res://rts/plating_root.gdshaderinc"
"""
# A plant goes as a whole, into its root. A wide thing (UV2.x -1, rts/dressing/models.gd) goes corner by corner as the floor
# comes over it, and lies under the floor before the plate is there.
const SINK="""	if(UV2.x<-.5){
		float left=grown((MODEL_MATRIX*vec4(VERTEX,1.)).xyz);
		VERTEX.y=mix(-.30,VERTEX.y,smoothstep(.35,1.,left));
	}else VERTEX*=grown(MODEL_MATRIX[3].xyz);"""
func dress(main,plating:Plating):
	if main.scenery==null: return
	var trees={}
	for q in main.map.trees: trees[q[3]]=true
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=main.leaf.shader.code.replace("uniform float time;",CODE+"#define time floor_clock\n").replace(Fold.LINE,Fold.LINE+"\n"+SINK)
	Fold.wear(main,mat)
	main.Biomes.Flora.paint(mat)
	mat.set_shader_parameter("floor_plan",Plating.pictures().floor_plan)
	mat.set_shader_parameter("floor_table",plating.image)
	mat.set_shader_parameter("floor_origin",plating.origin)
	mat.set_shader_parameter("floor_grid",plating.grid)
	plating.skin.append(mat)
	var Nature=preload("res://rts/nature/nature.gd")
	Nature.wood(mat,Nature.wanted(main),main.biome)
	var pebble=Nature.skin("FLOOR")
	pebble.set_shader_parameter("floor_plan",Plating.pictures().floor_plan)
	for m in [pebble,Nature.foot()]:
		m.set_shader_parameter("floor_plan",Plating.pictures().floor_plan)
		for q in ["floor_table","floor_origin","floor_grid"]: m.set_shader_parameter(q,mat.get_shader_parameter(q))
		plating.skin.append(m)
	for n in main.scenery.get_children()+(main.scenery.get_node("nature_grass").get_children() if main.scenery.has_node("nature_grass") else []):
		if n is MultiMeshInstance3D and n.get_meta("skin","")=="leaf" and not trees.has(String(n.name)): n.material_override=Nature.under_floor(n,mat)
