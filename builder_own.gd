extends "res://builder.gd"
# Our own builder (brief 262, into the match by 281): a machine of nodes, a mesh for every part that moves. All its poses are one function of nine
# numbers, moves() below, with the sizes of blender/own/stroitel_m0/motion.py. The old modes, the match and the checks see the same rig as builder.gd.
# Nose to -Z, right +X, metres, the middle of the machine on the ground at the origin.
const ID := "own_stroitel_m0"
static var folder := "res://assets/models/machines/"          # the checks point it at nothing, as on a copy without the model
const SIDE_NAMES := ["cyan","green","yellow","purple"]
const SCALE := .006                  # units of the model in metres
# What the machine covers on the screen, metres: half of the width (legs stowed), half of the length. The sizes of the rules stay those of the old one (vfx/worker.gd).
const HALF_WIDE := 1.17
const HALF_LONG := 1.90
const BELT_ARM := .864              # middle of a track from the axis of the machine, its width, half of its length
const BELT_WIDE := .43
const BELT_LONG := 1.50
const LAMPS := [Vector3(-.95,.65,-1.90),Vector3(.45,.65,-1.85)]          # the two lights of the nose, left and right
const PIN := Vector3(1.07,.95,1.45)   # the upright pin of the right leg
const HEAD := Vector3(0,.25,0)        # ends of the cylinder in the axes of the leg
const EAR := Vector3(0,.095,-.65)
const ARM := 1.30
const MASTS := 8                      # sections of a mast, of a rail, of a cross bar, of the carriage
const RAILS := 6
const BARS := 4
const CARRS := 3
const REST := {"yaw":0.,"twist":0.,"tilt":0.,"squat":0.,"lift":0.,"wide":0.,"aside":0.,"out":0.,"run":0.}

static var coats := {}                # side -> paint
static var belt_paint: ShaderMaterial
static var about_: Dictionary
static var radii := {}                # name of a wheel -> metres
var about: Dictionary
var road := {}                        # node -> transform as imported
var boxes := {}                       # node -> its box of culling as imported
var moving := []                      # names of the nodes the pose moves
var slides := []                      # those of them that only slide
var pose := REST.duplicate()
var rolled := Vector2(INF,INF)
var side := 0

static func usable()->bool:
	if not Tank.own_models: return false
	for f in [folder+ID+".glb","res://assets/textures/own/"+ID+".png","res://assets/textures/own/"+ID+"_n.png"]:
		if not ResourceLoader.exists(f): return false
	return FileAccess.file_exists(folder+ID+".json")

static func info()->Dictionary:
	if about_.is_empty(): about_=JSON.parse_string(FileAccess.get_file_as_string(folder+ID+".json"))
	return about_

func _ready():
	about=info()
	var model=load(folder+ID+".glb").instantiate()
	model.name="Model"
	add_child(model)
	for m in model.find_children("*","MeshInstance3D",true,false):
		var n:=str(m.name)
		parts[n]=m
		road[n]=m.transform
		boxes[n]=m.custom_aabb
		if n.begins_with("Track"):
			m.set_surface_override_material(0,belt())
		elif n.begins_with("Wheel"):
			if not radii.has(n):
				var a:AABB=m.mesh.get_aabb()
				radii[n]=maxf(a.size.y,a.size.z)*.5*m.transform.basis.get_scale().y
		else:
			moving.append(n)
			var way:=way_of(n)
			if way: slides.append([m,m.position,way,Vector3.ZERO])
		# the small parts under and inside others throw no shadow of their own: nothing of it is seen, and each costs a draw
		if n.begins_with("Wheel") or n.begins_with("Rod") or n.begins_with("Barrel") or n.begins_with("Knuckle") or n.begins_with("Yoke") or n.begins_with("Carr") or n.begins_with("Shoe"):
			m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	equip(PORTAL)
	set_color(1)
	for n in parts: parts[n].set_instance_shader_parameter("rise",road[n].origin.y)

# A tool of this machine is <name>_own.gd where there is one.
func equip(with:String):
	var file="res://rts/raise/tools/"+with+"_own.gd"
	tool=load(file if ResourceLoader.exists(file) else "res://rts/raise/tools/"+with+".gd").new()
	tool.equip(self)
	tool.tint(lamps.albedo_color)

static func coat(of:int)->ShaderMaterial:
	if not coats.has(of):
		var s:String=SIDE_NAMES[of]
		var m:=ShaderMaterial.new()
		m.shader=preload("res://vfx/own_tank.gdshader")
		m.set_shader_parameter("paint",load("res://assets/textures/own/%s.png"%ID))
		m.set_shader_parameter("relief",load("res://assets/textures/own/%s_n.png"%ID))
		m.set_shader_parameter("team",Tank.OWN_SIDES[s])
		m.set_shader_parameter("flag",Tank.SIDES[s])
		m.set_shader_parameter("night_green",Tank.OWN_NIGHT.get(s,1.))
		m.set_shader_parameter("bare_gain",Tank.OWN_EDGES[s][0])
		m.set_shader_parameter("edge",Tank.OWN_EDGES[s][1])
		if info().has("crisp"): m.set_shader_parameter("crisp",float(info().crisp))
		m.set_shader_parameter("narrow",1.)      # panes and lamps shine by the alpha of the sheet
		coats[of]=m
	return coats[of]

# The links round the middle line of the track, as on the tanks; the shoes of this wide belt are not lighter than its flanks (brief 262).
static func belt()->ShaderMaterial:
	if not belt_paint:
		var line:Dictionary=info().track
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
		m.set_shader_parameter("tone",2.25)
		m.set_shader_parameter("pad",.12)
		m.set_shader_parameter("gap",1.9)
		belt_paint=m
	return belt_paint

func set_color(i):
	side=i
	var paint_:=coat(i)
	for n in parts:
		if not n.begins_with("Track"): parts[n].set_surface_override_material(0,paint_)
	lamps.albedo_color=COLORS[i]
	lamps.emission_enabled=true
	lamps.emission=COLORS[i]
	if tool: tool.tint(COLORS[i])

# Metres of the links: one step of the belt from a link to the next.
static func pitch()->float: return float(info().track.pitch)*SCALE

# travel: metres each track has gone, left and right; the belt and the six wheels of a side go by it, without sliding.
func roll(dt):
	travel+=speed*dt
	if travel.is_equal_approx(rolled): return
	rolled=travel
	for i in 2:
		var s:String=["L","R"][i]
		var phase:=fposmod(travel[i]/pitch(),64.)
		parts["Track"+s].set_instance_shader_parameter("belt_phase",Vector2(phase,phase))
		for j in 6:
			var n:="Wheel"+s+str(j)
			parts[n].rotation.x=-fposmod(travel[i]/radii[n],TAU)

# How a part that only slides goes with the pose: [kind, side (+1 right, -1 left, 0 the middle), section]. Empty: a part of a leg.
enum {HULL,UP,MAST,NEAR_,FAR_,SHOE,RAIL,FRONT,FARBAR,CARR,FARMID,CARRMID}
static func way_of(n:String)->Array:
	if n in ["Hull","Cab"]: return [HULL,0.,0]
	if n=="FrontMid": return [UP,0.,0]
	if n=="FarMid": return [FARMID,0.,0]
	if n=="CarrMid": return [CARRMID,0.,0]
	if n.begins_with("Mast"): return [MAST,0.,n.substr(4).to_int()]
	for q in [["Near",NEAR_],["Far",FAR_],["Shoe",SHOE],["Rail",RAIL],["Front",FRONT],["Carr",CARR]]:
		if not n.begins_with(q[0]): continue
		var tail:String=n.substr(q[0].length())
		var k:int=tail.substr(1).to_int()
		return [FARBAR if q[1]==FAR_ and k>0 else q[1],1. if tail.begins_with("R") else -1.,k]
	return []

# Where such a part has gone from its place on the road, metres.
static func slid(q:Array,p:Dictionary)->Vector3:
	var s:float=q[1]
	var k:int=q[2]
	var sq:float=-p.squat
	var up:float=p.lift+sq
	var x:float=s*(p.wide+s*p.aside)          # the corners: both rails go out, the whole frame shifted by aside
	var c:float=p.aside
	match q[0]:
		HULL: return Vector3(0,sq,0)
		UP: return Vector3(0,up,0)
		MAST: return Vector3(0,sq+p.lift*k/MASTS,0)
		NEAR_: return Vector3(x,up,0)
		FAR_: return Vector3(x,up,p.out)
		SHOE: return Vector3(x,up,p.run)
		RAIL: return Vector3(x,up,p.out*k/RAILS)
		FRONT: return Vector3(x*k/BARS,up,0)
		FARBAR: return Vector3(c+(x-c)*k/BARS,up,p.out)
		CARR: return Vector3(c+(x-c)*k/CARRS,up,p.run)
		FARMID: return Vector3(c,up,p.out)
		_: return Vector3(c,up,p.run)

# The two legs: round the upright pin, then down round the pin across; the cylinder follows, the pad turns on its end.
# name -> transform from the road pose, in the axes of the machine.
static func legs(p:Dictionary)->Dictionary:
	var out:={}
	var yaw:=Basis(Vector3.UP,-deg_to_rad(p.yaw))
	var arm:=yaw*Basis(Vector3.RIGHT,-deg_to_rad(p.tilt))
	var e:=Basis(Vector3.RIGHT,-deg_to_rad(p.tilt))*EAR-HEAD
	var cyl:=yaw*Basis(Vector3.RIGHT,-atan2(-e.y,-e.z))
	var e0:=EAR-HEAD
	var cyl0:=Basis(Vector3.RIGHT,-atan2(-e0.y,-e0.z))
	var stretch:=e.length()-e0.length()
	var twist:=deg_to_rad(p.twist)
	var foot:=yaw*Basis(Vector3.BACK,twist)
	var tip:=Vector3(0,0,-ARM)
	var end:=arm*tip
	# name: [turn, where the point goes, from which point, the same on the road: turn, to]
	var list:={"Yoke":[yaw,Vector3.ZERO,Vector3.ZERO,Basis.IDENTITY,Vector3.ZERO],
		"Arm":[arm,Vector3.ZERO,Vector3.ZERO,Basis.IDENTITY,Vector3.ZERO],
		"Barrel":[cyl,yaw*HEAD,Vector3.ZERO,cyl0,HEAD],
		"Rod":[cyl,yaw*HEAD+(cyl*Vector3(0,0,-1))*stretch,Vector3.ZERO,cyl0,HEAD],
		"Foot":[foot,end,tip,Basis.IDENTITY,tip],
		"Knuckle":[arm*Basis(Vector3.BACK,twist),end,tip,Basis.IDENTITY,tip]}
	var mirror:=Basis.from_scale(Vector3(-1,1,1))
	for g in list:
		var q:Array=list[g]
		var now:=Transform3D(q[0],PIN+q[1]-q[0]*(PIN+q[2]))
		var was:=Transform3D(q[3],PIN+q[4]-q[3]*(PIN+q[2]))
		var t:=now*was.affine_inverse()
		t.origin.y-=p.squat
		out[g+"R"]=t
		out[g+"L"]=Transform3D(mirror*t.basis*mirror,mirror*t.origin)
	return out

# The pose of the whole machine; the wheels and the tracks stay on the ground (vfx/worker.gd places them). Only what has moved
# is told to the engine: while a house is printed it is the carriage alone.
func set_pose(p:Dictionary):
	var new_:=REST.duplicate()
	new_.merge(p,true)
	if new_==pose: return
	var legged:bool=new_.yaw!=pose.yaw or new_.twist!=pose.twist or new_.tilt!=pose.tilt or new_.squat!=pose.squat
	var open:bool=new_!=REST
	if open!=(pose!=REST):
		# the box of the import holds the poses of the model; the frame of a far house goes further
		for n in moving:
			if boxes[n].size!=Vector3.ZERO: parts[n].custom_aabb=boxes[n].grow(3.4/SCALE) if open else boxes[n]
	pose=new_
	for q in slides:          # [mesh, its place on the road, way, the slide it has now]
		var by:=slid(q[2],pose)
		if by==q[3]: continue
		if by.y!=q[3].y: q[0].set_instance_shader_parameter("rise",q[1].y+by.y)
		q[3]=by
		q[0].position=q[1]+by
	if not legged: return
	var all:=legs(pose)
	for n in all:
		var t:Transform3D=all[n]*road[n]
		parts[n].transform=t
		parts[n].set_instance_shader_parameter("rise",t.origin.y)

func _process(dt):
	elapsed+=dt
	tick=dt
	if action=="":
		roll(dt)
		tool.rest(dt)
	elif action=="raise": work.step(dt)
	else: tool.demo(elapsed,dt)
	shake()

# The cab trembles on the running engine while the machine stands.
func shake():
	if pose==REST: parts["Cab"].position.y=road["Cab"].origin.y+(.002*sin(elapsed*TAU*4.) if action=="" and speed==Vector2.ZERO else 0.)
