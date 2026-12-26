extends RefCounted
# The logo and the four crests: meshes of tools/crest/make.py put together as nodes.
const Look=preload("res://rts/ui/skin.gd")
const HERE="res://rts/ui/crest/"
const LETTERS={"cyan":["wave",Vector3(-3.42,.5,.3)],"green":["leaf",Vector3(-2.3,.3,.3)],"purple":["fire",Vector3(.02,.9,.3)],"yellow":["sun",Vector3(3.5,.27,.3)]}
# what part of the painted numeral fills each sign of the word
const WINDOWS={"cyan":{"window":Vector2(.40,.33),"zoom":.24,"way":Vector2(.026,-.030)},"green":{"window":Vector2(.168,.595),"zoom":.075,"way":Vector2(.006,.004)},
	"yellow":{"window":Vector2(.658,.307),"zoom":.48,"way":Vector2(.004,-.004)},"purple":{"window":Vector2(.70,.665),"zoom":.24,"way":Vector2(.008,-.034)}}
static var meshes={}

static func mesh(name:String)->ArrayMesh:
	if meshes.has(name): return meshes[name]
	var f=FileAccess.open(HERE+name+".bin",FileAccess.READ)
	var n=f.get_32()
	var v=f.get_buffer(n*12).to_vector3_array()
	var m=f.get_buffer(n*12).to_vector3_array()
	var u=f.get_buffer(n*8).to_vector2_array()
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=m
	arrays[Mesh.ARRAY_TEX_UV]=u
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	meshes[name]=out
	return out

static func part(parent:Node3D,name:String,shader:Shader,values:={})->MeshInstance3D:
	var n=MeshInstance3D.new()
	n.mesh=mesh(name)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m=ShaderMaterial.new()
	m.shader=shader
	for k in values: m.set_shader_parameter(k,values[k])
	n.material_override=m
	parent.add_child(n)
	return n
const STEEL=preload("res://rts/ui/menu/steel.gdshader")
const STONE=preload("res://rts/ui/menu/stone.gdshader")

# {node, word, four:Node3D, stones:{faction: [MeshInstance3D...]}, steel:[...]}; the word is 8.3 wide, letters 1 high, centred
static func logo()->Dictionary:
	var top=Node3D.new()
	var word=Node3D.new()
	var four=Node3D.new()
	top.add_child(word)
	top.add_child(four)
	var out={"node":top,"word":word,"four":four,"stones":{},"steel":[]}
	out.steel.append(part(word,"word",STEEL))
	# the numeral is a living picture, a little larger than the letters
	var living=preload("res://rts/ui/menu/living.gd").new()
	var plane=MeshInstance3D.new()
	plane.mesh=QuadMesh.new()
	plane.mesh.size=Vector2(1.27,1.27)
	plane.position=Vector3(-.02,.455,.14)
	plane.material_override=living.material
	plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	four.add_child(plane)
	out.living=living
	out.plane=plane
	for f in LETTERS:
		var a=part(word,"word_"+LETTERS[f][0],preload("res://rts/ui/menu/painted.gdshader"),{"picture":living.pictures.four})
		var middle=a.mesh.get_aabb().get_center()
		a.material_override.set_shader_parameter("heart",Vector2(middle.x,middle.y))
		for k in WINDOWS[f]: a.material_override.set_shader_parameter(k,WINDOWS[f][k])
		out.stones[f]=[a]
	return out
static func crest(f:String)->Dictionary:
	var top=Node3D.new()
	var c=Look.COATS[f]
	var out={"node":top,"rim":part(top,"crest_%s_rim"%f,STEEL,{"aura":Color(c,.5)}),"studs":part(top,"crest_%s_studs"%f,STEEL),"plate":part(top,"crest_%s_plate"%f,STONE,{"coat":c,"depth":1.,"fire":.4}),"sign":part(top,"crest_%s_sign"%f,STONE,{"coat":c,"fire":.5})}
	return out

# A transparent room of their own to stand in front of the film.
static func room(size:Vector2i,fov:=20.)->Dictionary:
	var v=SubViewport.new()
	v.size=size
	v.own_world_3d=true
	v.transparent_bg=true
	v.msaa_3d=Viewport.MSAA_4X
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var cam=Camera3D.new()
	cam.fov=fov
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color(0,0,0,0)
	v.add_child(cam)
	return {"view":v,"cam":cam}
