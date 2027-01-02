extends Node3D
const COLORS=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")]
var parts={}
var belts=[]
var speed=Vector2.ZERO
var travel=Vector2.ZERO
static var paint:ShaderMaterial
var lamps=StandardMaterial3D.new()

func _ready():
	if not paint:
		paint=ShaderMaterial.new()
		paint.shader=preload("res://enamel.gdshader")
		paint.set_shader_parameter("atlas",preload("res://assets/builder.png"))
	for n in $Model.find_children("*","Node3D",true,false):
		parts[str(n.name)]=n
		if n is MeshInstance3D:
			for i in n.mesh.get_surface_count():
				match n.mesh.surface_get_material(i).resource_name:
					"enamel":
						n.set_surface_override_material(i,paint)
					"glass":
						var mat=ShaderMaterial.new()
						mat.shader=preload("res://builder_glass.gdshader")
						n.set_surface_override_material(i,mat)
					"lights": n.set_surface_override_material(i,lamps)
	for s in ["L","R"]:
		var m=ShaderMaterial.new()
		m.shader=preload("res://builder_belt.gdshader")
		m.set_shader_parameter("atlas",preload("res://assets/builder.png"))
		parts["Track"+s].material_override=m
		belts.append(m)
	equip(PORTAL)
	set_color(0)

func set_color(i):
	for n in parts.values():
		if n is MeshInstance3D:
			n.set_instance_shader_parameter("faction",COLORS[i])
	lamps.albedo_color=COLORS[i]
	lamps.emission_enabled=true
	lamps.emission=COLORS[i]
	lamps.emission_energy_multiplier=1.6
	tool.tint(COLORS[i])

func set_speeds(left,right):
	speed=Vector2(left,right)

func roll(dt):
	travel+=speed*dt
	for i in 2:
		belts[i].set_shader_parameter("travel",travel[i])
		for j in 4:
			parts["Wheel"+["L","R"][i]+str(j)].rotation.x=-travel[i]/.247



const PORTAL="portal"
var elapsed=0.
var action=""               # "", raise: the tool works, build: the show of the old modes
var squat=0.                # the hull sits down on its legs, metres; vfx/worker.gd keeps the tracks on the ground
var tool                    # what it prints with, rts/raise/tools/, economy.build_tool
var work                    # what the tool is doing: raise/print.gd, mend.gd
var tick=0.

func equip(with:String):
	tool=load("res://rts/raise/tools/"+with+".gd").new()
	tool.equip(self)
	tool.tint(lamps.albedo_color)

func raise(building,seconds:float):
	begin(preload("res://rts/raise/print.gd").new())
	work.begin(self,building,seconds)

func mend(building,half:float):
	begin(preload("res://rts/raise/mend.gd").new())
	work.repair(self,building,half)

func begin(what):
	if work: work.leave()
	set_speeds(0,0)
	action="raise"
	work=what

# Old modes (fly, autobattle) have no building to print here: the portal only opens and closes.
func build():
	set_speeds(0,0)
	action="build"
	elapsed=0.
func repair(): build()

func stop():
	action=""
	if work:
		work.leave()
		work=null
	set_speeds(0,0)
	elapsed=0.

# The machine is lost with its tool out.
func lost():
	stop()
	tool.snap()

func _process(dt):
	elapsed+=dt
	tick=dt
	parts.Cab.position.y=.002*sin(elapsed*TAU*4.) if action=="" and speed==Vector2.ZERO else 0.
	if action=="":
		roll(dt)
		tool.rest(dt)
	elif action=="raise": work.step(dt)
	else: tool.demo(elapsed,dt)
