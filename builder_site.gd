extends Node3D
# Boxes in the paint of the machine, with panel lines from their size. Parent of what a work puts on the ground.
var finishes={}
var accent=finish_of("d8d8d8",1.)

func finish_of(tone,mask=0.):
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://builder_module.gdshader")
	mat.set_shader_parameter("tone",Color(tone))
	mat.set_shader_parameter("mask",mask)
	return mat

func tint(color):
	accent.set_shader_parameter("faction",color)

func piece(parent,at,dim,finish):
	var item=MeshInstance3D.new()
	item.mesh=BoxMesh.new()
	item.mesh.size=dim
	item.position=at
	if finish is Material:
		item.material_override=finish
	else:
		if not finishes.has(finish): finishes[finish]=finish_of(finish)
		item.material_override=finishes[finish]
	item.set_instance_shader_parameter("dims",dim)
	parent.add_child(item)
	return item
