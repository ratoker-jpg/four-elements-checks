extends RefCounted
# What our own machines of nodes share (builder_own.gd, harvester_own.gd): the files of a model, its paint, its links, its wheels.
const SIDE_NAMES := ["cyan","green","yellow","purple"]
const SCALE := .006                  # units of the model in metres

static var on := Tank.Edition.own_machines()      # apart from the tanks: Tank.own_models
static var abouts := {}              # id -> its .json
static var coats := {}               # [id, side] -> paint
static var belts := {}               # id -> paint of the links

static func usable(folder:String,id:String)->bool:
	if not on: return false
	for f in [folder+id+".glb","res://assets/textures/own/"+id+".png","res://assets/textures/own/"+id+"_n.png"]:
		if not ResourceLoader.exists(f): return false
	return FileAccess.file_exists(folder+id+".json")

static func info(folder:String,id:String)->Dictionary:
	if not abouts.has(id): abouts[id]=JSON.parse_string(FileAccess.get_file_as_string(folder+id+".json"))
	return abouts[id]

static func coat(about:Dictionary,id:String,of:int)->ShaderMaterial:
	var key:=[id,of,preload("res://rts/paint.gd").mark(SIDE_NAMES[of])]
	if not coats.has(key):
		var s:String=SIDE_NAMES[of]
		var m:=ShaderMaterial.new()
		m.shader=preload("res://vfx/own_tank.gdshader")
		m.set_shader_parameter("paint",load("res://assets/textures/own/%s.png"%id))
		m.set_shader_parameter("relief",load("res://assets/textures/own/%s_n.png"%id))
		m.set_shader_parameter("team",preload("res://rts/paint.gd").team(s,Tank.OWN_SIDES[s]))
		m.set_shader_parameter("flag",preload("res://rts/paint.gd").flag(s,Tank.SIDES[s]))
		m.set_shader_parameter("night_green",Tank.OWN_NIGHT.get(s,1.))
		m.set_shader_parameter("bare_gain",Tank.OWN_EDGES[s][0])
		m.set_shader_parameter("edge",Tank.OWN_EDGES[s][1])
		if about.has("crisp"): m.set_shader_parameter("crisp",float(about.crisp))
		m.set_shader_parameter("narrow",1.)      # panes and lamps shine by the alpha of the sheet
		coats[key]=m
	return coats[key]

# The links round the middle line of the track, as on the tanks. tone, pad, gap: how light the links and their shoes, the dark line between two.
static func belt(about:Dictionary,id:String,tone:float,pad:float,gap:float)->ShaderMaterial:
	if not belts.has(id):
		var line:Dictionary=about.track
		var path:=PackedVector3Array()
		for q in line.path: path.append(Vector3(q[0],q[1],q[2]))
		var count:=path.size()
		path.resize(40)
		var m:=ShaderMaterial.new()
		m.shader=preload("res://vfx/own_track.gdshader")
		m.set_shader_parameter("tread",load("res://assets/textures/own/own_tread2.png"))
		m.set_shader_parameter("relief",load("res://assets/textures/own/own_tread2_n.png"))
		m.set_shader_parameter("path",path)
		m.set_shader_parameter("count",count)
		m.set_shader_parameter("pitch",float(line.pitch))
		m.set_shader_parameter("tone",tone)
		m.set_shader_parameter("pad",pad)
		m.set_shader_parameter("gap",gap)
		belts[id]=m
	return belts[id]

# Metres of the links: one step of the belt from a link to the next.
static func pitch(about:Dictionary)->float: return float(about.track.pitch)*SCALE

# The radius of a wheel, metres.
static func radius(m:MeshInstance3D)->float:
	var a:AABB=m.mesh.get_aabb()
	return maxf(a.size.y,a.size.z)*.5*m.transform.basis.get_scale().y

# rig.travel: metres each track has gone, left and right; the belt and the six wheels of a side go by it, without sliding.
# The rig has parts, radii (name of a wheel -> metres), travel, speed and rolled (the travel it shows).
static func roll(rig,dt:float,link:float):
	rig.travel+=rig.speed*dt
	if rig.travel.is_equal_approx(rig.rolled): return
	rig.rolled=rig.travel
	for i in 2:
		var s:String=["L","R"][i]
		var phase:=fposmod(rig.travel[i]/link,64.)
		rig.parts["Track"+s].set_instance_shader_parameter("belt_phase",Vector2(phase,phase))
		for j in 6:
			var n:="Wheel"+s+str(j)
			rig.parts[n].rotation.x=-fposmod(rig.travel[i]/rig.radii[n],TAU)
