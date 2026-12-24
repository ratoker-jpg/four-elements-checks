extends RefCounted
# What a tank wears for its perks. The one door for the rules:
#   Perks.on(tank, "railgun_quick")    puts the part on, the other half of the pair comes off. false: not for this gun or hull
#   Perks.off(tank, "railgun_quick")   takes it off;  Perks.clear(tank)  all of them
#   Perks.of(tank)                     names of what it wears
# Any tank at any time, also one on the field. A tank that is set up anew (another M, another side) keeps its parts: Tank.setup
# calls dress(). Every part is one mesh and one draw, the same mesh and paint for all tanks, so they are drawn together.
const PAIRS={"railgun":["railgun_quick","railgun_whole"],"smoky":["smoky_crit","smoky_reload"],"isida":["isida_revive","isida_vampire"],
	"viking":["viking_ram","viking_close"],"titan":["titan_cover","titan_return"],"wasp":["wasp_steady","wasp_eye"]}
static var book={}
static var shapes={}
static var paint:ShaderMaterial
static var worn_ever=0

static func all()->Array:
	var out=[]
	for k in PAIRS: out.append_array(PAIRS[k])
	return out
static func owner(id:String)->String: return id.get_slice("_",0)
static func rival(id:String)->String:
	var pair=PAIRS[owner(id)]
	return pair[1] if pair[0]==id else pair[0]
static func fits(tank:Tank,id:String)->bool: return id in all() and owner(id) in [tank.hull_type,tank.turret_type]
static func of(tank:Tank)->Array: return tank.get_meta("perks",[])

static func on(tank:Tank,id:String)->bool:
	if not fits(tank,id): return false
	var list=of(tank).duplicate()
	if id in list: return true
	if rival(id) in list:
		list.erase(rival(id))
		strip(tank,rival(id))
	list.append(id)
	tank.set_meta("perks",list)
	put(tank,id)
	return true

static func off(tank:Tank,id:String):
	var list=of(tank).duplicate()
	if not id in list: return
	list.erase(id)
	if list.is_empty(): tank.remove_meta("perks")
	else: tank.set_meta("perks",list)
	strip(tank,id)
static func clear(tank:Tank): for id in of(tank).duplicate(): off(tank,id)

# After the model of the tank has been made anew.
static func dress(tank:Tank):
	for id in of(tank): if fits(tank,id): put(tank,id)

static func node(tank:Tank,id:String):
	var seat=seat_of(tank,id)
	return seat.get_node_or_null("Perk_"+id) if seat else null
static func seat_of(tank:Tank,id:String)->Node3D: return tank.turret if owner(id)==tank.turret_type else tank.visual

static func load_shapes():
	if shapes: return
	book=JSON.parse_string(FileAccess.get_file_as_string("res://assets/perks.json"))
	var scene=load("res://assets/perks.glb").instantiate()
	for id in book.perks: shapes[id]=scene.find_child(id).mesh
	scene.free()
	paint=ShaderMaterial.new()
	paint.shader=preload("res://perk.gdshader")
	paint.set_shader_parameter("paint",load("res://assets/perks_paint.png"))
	paint.set_shader_parameter("occlusion",load("res://assets/perks_ao.png"))

static func put(tank:Tank,id:String):
	load_shapes()
	var n=MeshInstance3D.new()
	n.name="Perk_"+id
	n.mesh=shapes[id]
	n.material_override=paint
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the part is in metres and looks to +z, the models of tanks have units of their own and look to -z
	n.scale=Vector3.ONE/float(Tank.cfg.scale)
	n.rotation.y=PI
	seat_of(tank,id).add_child(n)
	n.set_instance_shader_parameter("team",Tank.COLORS[tank.faction_color])
	var m=book.perks[id].move
	n.set_instance_shader_parameter("move",Vector4(m[0],m[1],m[2],-m[3]) if m else Vector4.ZERO)
	worn_ever+=1
	n.set_instance_shader_parameter("phase",fposmod(worn_ever*.618,1.))
	tank.meshes.append(n)       # frost and fire lie on it as on the rest

static func strip(tank:Tank,id:String):
	var n=node(tank,id)
	if n==null: return
	tank.meshes.erase(n)
	n.name="PerkGone"
	n.queue_free()
