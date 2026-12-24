extends RefCounted
# Countries: colours of the ground, the water and the rock, the light, and which plants grow. Numbers in biomes.json.
# "green" sets nothing at all: shaders and shapes.gd keep their own values.
const Plants=preload("res://rts/biome_plants.gd")
const Flora=preload("res://rts/flora/flora.gd")
static var book={}
static var now="green"
static func table()->Dictionary:
	if book.is_empty():
		book=JSON.parse_string(FileAccess.get_file_as_string("res://rts/biomes.json"))
		for q in book.values(): q.sky=Color(str(q.sky))
	return book
static func dust(title:String)->Color:
	var q=table()[title].dust
	return Color(q[0],q[1],q[2])
static func sky(title:String)->Color: return table()[title].sky

# Before the map is built: from here on Shapes and the materials of the stage speak this country's language.
static func dress(stage,title:String):
	if not table().has(title):
		push_error("no such country: "+title)
		title="green"
	now=title
	stage.biome=title
	Shapes.paint={}
	for k in table()[title].get("rock",{}): Shapes.paint[k]=Color(str(table()[title].rock[k]))
	preload("res://deposit.gd").looks.clear()      # their rock wears moss, sand or snow
	light(stage,title)
	paint_skin(stage.ground,"ground",title)
	paint_skin(stage.water,"water",title)
	paint_skin(stage.leaf,"leaf",title)

static func light(stage,title:String):
	var q=table()[title]
	stage.sun.light_color=Color(q.sun.color[0],q.sun.color[1],q.sun.color[2])
	stage.sun.light_energy=q.sun.energy
	stage.cam.environment.ambient_light_color=Color(q.air.color[0],q.air.color[1],q.air.color[2])
	stage.cam.environment.ambient_light_energy=q.air.energy

# kind: "ground" or "water", other materials take their colours from the meshes.
static func paint_skin(material:ShaderMaterial,kind:String,title:String):
	if kind=="leaf": Flora.paint(material)
	var list=table()[title].get(kind,{}) if kind in ["ground","water"] else {}
	for k in list:
		var v=list[k]
		if v is Array: material.set_shader_parameter(k,Vector4(v[0],v[1],v[2],v[3]) if v.size()==4 else Vector3(v[0],v[1],v[2]))
		else: material.set_shader_parameter(k,int(v))

# How many of each a country has. The numbers of woods: 0..5 broadleaf, 6 dry, 7 stump, 8..13 bushes.
const PINES=4
const LEAFY=6
const DRY=6
const STUMP=7
const BUSH=8
const BUSHES=6
static func pine(k:int)->ArrayMesh:
	Flora.land=now
	match now:
		"sand": return Flora.model("palm",k)
		"ash": if k in [1,3]: return Plants.snag(k)
	return Flora.model("spruce",k)
static func wood(k:int)->ArrayMesh:
	Flora.land=now
	if k==DRY: return Flora.model("dead",0) if now!="ash" else Plants.snag(9)
	if k==STUMP: return Flora.model("stump",0)
	if k>=BUSH:
		k-=BUSH
		return Plants.agave(6+k) if now=="sand" and k in [2,4] else Flora.model("bush",k)
	match now:
		"sand": return Flora.model("acacia",k) if k<3 else Plants.cactus([1,4,7][k-3])
		"ash": if k in [2,4]: return Plants.snag(6+k/2)
	return Flora.model("tree",k)
static func stone(k:int)->ArrayMesh:
	Flora.land=now
	return Plants.snowed(Flora.model("stone",k),.88) if now=="snow" else Flora.model("stone",k)
static func tuft(flower:bool)->ArrayMesh:
	var mesh=Shapes.tuft(flower)
	match now:
		"sand": return Plants.toned(mesh,Color("7f9a37"),Color("b09a4e")) if not flower else Plants.toned(mesh,Color("7f9a37"),Color("a3a04a"))
		"snow": return Plants.toned(Shapes.tuft(false),Color("7f9a37"),Color("8a8a6a"))
		"ash": return Plants.toned(Shapes.tuft(false),Color("7f9a37"),Color("6d5f55"))
	return mesh
static func reed(dry:bool)->ArrayMesh:
	match now:
		"sand": return Shapes.reed(true)
		"snow": return Plants.toned(Shapes.reed(true),Color("ae9c52"),Color("a39c86"))
		"ash": return Plants.toned(Shapes.reed(true),Color("ae9c52"),Color("75655a") if dry else Color("5c5358"))
	return Shapes.reed(dry)
