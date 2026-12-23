extends Node3D
const CLIPS={"idle":1.0,"drive":1.0,"mine":3.5,"unload":3.0}
const COLORS=[Color("00e1ef"),Color("56e557"),Color("ffbf16"),Color("bc63ff")]
const Deposit=preload("res://deposit.gd")
var rests=[]
var parts={}
var belts=[]
var speed=Vector2.ZERO
var travel=Vector2.ZERO
var cargo=[]
var load_level=0
var action=""
var elapsed=0.0
var initial=0
var stones=[]
static var paint:ShaderMaterial
var lamps=StandardMaterial3D.new()

func _ready():
	if not paint:
		paint=ShaderMaterial.new()
		paint.shader=preload("res://enamel.gdshader")
		paint.set_shader_parameter("atlas",preload("res://assets/harvester.png"))
	for n in $Model.find_children("*","Node3D",true,false):
		parts[str(n.name)]=n
		if n is MeshInstance3D:
			for i in n.mesh.get_surface_count():
				match n.mesh.surface_get_material(i).resource_name:
					"enamel":
						n.set_surface_override_material(i,paint)
					"chrome","glass":
						var mat=ShaderMaterial.new()
						mat.shader=preload("res://rod.gdshader") if "Rod" in str(n.name) else preload("res://glass.gdshader")
						n.set_surface_override_material(i,mat)
					"lights": n.set_surface_override_material(i,lamps)
	for s in ["L","R"]:
		var m=ShaderMaterial.new()
		m.shader=preload("res://belt.gdshader")
		m.set_shader_parameter("atlas",preload("res://assets/harvester.png"))
		parts["Track"+s].material_override=m
		belts.append(m)
	set_color(0)
	for i in 36:
		var gem=Deposit.crystal(parts.CargoAnchor,i)
		var j=i%12
		var level=floor(i/12.0)
		var pos=Vector3((j%4-1.5)*.213+.019*sin(i),.195+level*.178+.025*cos(i*4),(floor(j/4.0)-1)*.233+.022*sin(i*7))
		gem.rotation=Vector3(.96*sin(7*i),2.4*i,.91*cos(i*4))
		gem.scale=Vector3(.122,.124+.018*sin(i),.117)
		pos-=gem.basis.y
		gem.position=pos
		rests.append(pos)
		cargo.append(gem)
	for i in 14:
		var stone=Deposit.crystal(self,i)
		stone.scale=Vector3.ONE*(.079 if i<8 else .025)
		stones.append(stone)
	set_load(0)
	sample("drive",0.0)

func set_color(i):
	for n in parts.values():
		if n is MeshInstance3D:
			n.set_instance_shader_parameter("faction",COLORS[i])
	lamps.albedo_color=COLORS[i]
	lamps.emission_enabled=true
	lamps.emission=COLORS[i]
	lamps.emission_energy_multiplier=1.6

func set_load(percent):
	load_level=clampi(roundi(percent),0,100)
	for i in cargo.size():
		cargo[i].position=rests[i]
		cargo[i].visible=i<roundi(load_level*.36)

func set_speeds(left,right):
	speed=Vector2(left,right)

func roll(dt):
	travel+=speed*dt
	for i in 2:
		belts[i].set_shader_parameter("travel",travel[i])
		for j in 5:
			parts["Wheel"+["L","R"][i]+str(j)].rotation.x=-travel[i]/.274

func mine():
	start("mine")

func unload():
	start("unload")

func start(clip):
	if action!="": return
	action=clip
	initial=load_level
	elapsed=0.0

func _process(dt):
	roll(dt)
	elapsed+=dt
	if action=="":
		sample("idle" if speed==Vector2.ZERO else "drive",elapsed)
	else:
		sample(action,elapsed)
		if elapsed>=CLIPS[action]:
			action=""

func sample(clip,t):
	var arm=-7.0
	var bucket=-7.0
	var tip=0.0
	parts.Cab.position.y=.002*sin(t*TAU*4) if clip=="idle" else 0.0
	for n in stones: n.hide()
	if clip=="mine":
		var lower=smoothstep(0,.38,t)
		var scoop=smoothstep(.72,1.14,t)
		var lift=smoothstep(.91,1.96,t)
		var pour=smoothstep(1.86,2.24,t)
		var back=smoothstep(2.58,3.5,t)
		arm=lerpf(-7+7*lower-153*lift,-7,back)
		bucket=lerpf(-7+7*lower-36*scoop-49*lift-132*pour+132*smoothstep(2.4,2.79,t),-7,back)
	if clip=="unload":
		tip=-56*(smoothstep(0,1.23,t)-smoothstep(1.91,3,t))
	parts.Boom.rotation_degrees.x=-arm
	parts.Bucket.rotation_degrees.x=arm-bucket
	parts.Hopper.rotation_degrees.x=-tip
	for side in ["L","R"]:
		for id in ["Lift","Tip"]:
			var a=parts[id+"Sleeve"+side]
			var b=parts[id+"Rod"+side]
			var axis=(b.global_position-a.global_position).normalized()
			var x=global_basis.x
			a.global_basis=Basis(x,axis,x.cross(axis))
			b.global_basis=Basis(x,-axis,-x.cross(axis))
			var sleeve=.508 if id=="Lift" else .486
			b.set_instance_shader_parameter("extension",maxf(1,(a.global_position.distance_to(b.global_position)-sleeve+.086)/(sleeve*.96)))
	var kick=0.0
	if clip=="mine":
		kick=.012*exp(-pow((t-.404)/.08,2))+.016*exp(-pow((t-2.46)/.089,2))
		set_load(initial+(33.5 if t>=2.50 else 0))
		for i in 14:
			var u=clampf((t-2.09-i*.014)/.30,0,1)
			var n=stones[i]
			n.visible=t>.64+i*.017 and u<1
			var p=to_local(parts.BucketAnchor.to_global(Vector3((i%4-1.5)*.27,.065,.092*sin(i))))
			var target=to_local(parts.CargoAnchor.global_position)+Vector3((i%4-1.5)*.19,.19+initial*.0054,.14*sin(i))
			n.position=p.lerp(target,u)+Vector3(0,.15,.13)*4*u*(1-u)
			if i>=8:
				var q=(t-.48-(i-8)*.026)/.42
				n.visible=q>=0 and q<=1
				n.position=Vector3(sin(i*4)*(.57+.3*q),.1+.92*q*(1-q),-3.04+.2*q)
	parts.Hull.position.y=-kick
	if clip=="unload":
		set_load(initial)
		var left=0
		for i in cargo.size():
			var n=cargo[i]
			if not n.visible: continue
			var u=clampf((t-.59-.014*(35-i))/.57,0,2.4)
			var p=rests[i]
			var edge=Vector3(p.x,.856+p.y*.24,.91)
			var k=smoothstep(0,1,u)
			n.position=p.lerp(edge,k)+Vector3.UP*.52*k*(1-k)
			if u>1:
				var q=(u-1)*.57
				var world=parts.CargoAnchor.to_global(edge)+global_basis*Vector3(0,-4.9*q*q,q*1.35)
				n.global_position=world
				n.visible=world.y-global_position.y>.12
			if n.visible:left+=1
		load_level=roundi(left*100.0/cargo.size())
