extends "res://rts/tiered.gd"
# Turret. Level 1 has one gun, level 2 the same head on a tall neck with two; upgrade() turns one into the other on the spot.
# aim(yaw, pitch) in radians of the building (0 looks to +z), shoot() -> where the shell leaves, for the rules to come.
# Joints, muzzles and the limits of the pitch are in assets/turret.json, "levels".
const TURN=2.2             # rad/s
const TILT=1.4
const KICK=.34             # metres the barrel goes back
const GROW=7.              # seconds from level 1 to level 2
const REACH=[2.3,2.24]
var rank=1                 # its own level, 1 or 2 (tier: of its side, rts/tiered.gd)
var grow=-1.               # 0..1 while it grows
var yaw=0.
var pitch=.0
var goal=Vector2.ZERO      # yaw, pitch
var guard=true             # nobody aims it: it looks round by itself
var kick=[0.,0.]
var next=0
var all=[]
var blast:MultiMesh
var glare:OmniLight3D
var smoke=9.
var mouth=Transform3D()

func setup_effects():
	working=true
	all=parts
	moving.GunR.mesh=moving.GunL.mesh
	cast()

# The parts that make the turret as it is now; the rest is only for the change.
func cast():
	var names=["HeadA","GunA"] if rank==1 else ["HeadB","Neck","GunL","GunR"]
	parts=all.filter(func(a): return not a[2].dynamic or a[2].name in names)
	for a in all: if a[2].dynamic: a[0].visible=a[2].name in names

func level_data()->Dictionary: return plan.levels[rank-1]
func joint(n:int)->Vector3: return Vector3(plan.levels[n-1].joint[0],plan.levels[n-1].joint[1],plan.levels[n-1].joint[2])

func upgrade():
	if rank==2 or grow>=0. or progress<1.: return
	grow=0.
func set_level(n:int):
	rank=n
	grow=-1.
	cast()
	animate()

func aim(to:Vector2):
	guard=false
	goal=to
func aim_at(point:Vector3):
	var p=global_transform.affine_inverse()*point-joint(rank)
	aim(Vector2(atan2(p.x,p.z),atan2(p.y,Vector2(p.x,p.z).length())))
func on_target()->bool: return absf(angle_difference(yaw,goal.x))<.03 and absf(pitch-goal.y)<.05

# Where the shell leaves: the muzzle and the way of the barrel (basis.z), in the world.
func muzzle(i:=0)->Transform3D:
	var d=level_data().muzzles
	var m=d[i%d.size()]
	return global_transform*Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch),joint(rank))*Transform3D(Basis(),Vector3(m[0],m[1],m[2]))

func shoot()->Transform3D:
	if grow>=0. or progress<1.: return muzzle()      # not while it changes
	var i=next%level_data().muzzles.size()
	next+=1
	kick[i]=1.
	mouth=muzzle(i)
	smoke=0.
	if blast==null: fire()
	return mouth

func fire():
	blast=MultiMesh.new()
	blast.transform_format=MultiMesh.TRANSFORM_3D
	blast.use_custom_data=true
	blast.mesh=preload("res://rts/burn.gd").quad()
	blast.instance_count=10
	var n=MultiMeshInstance3D.new()
	n.multimesh=blast
	n.top_level=true
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin=8.
	add_child(n)
	glare=OmniLight3D.new()
	glare.top_level=true
	glare.light_color=Color("ffb45a")
	glare.omni_range=5.
	glare.light_specular=0.
	add_child(glare)

# A short tongue of fire, then a puff of smoke that drifts on.
func puff():
	var out=mouth.basis.z.normalized()
	var n=0
	for i in 10:
		var hot=i<5
		var life=.13 if hot else .85
		var age=smoke/life
		if age>=1.: continue
		var side=mouth.basis.x*sin(i*2.4)+mouth.basis.y*cos(i*2.4)
		var p=mouth.origin+(out*(.15+i*.26+age*.5)+side*.05 if hot else out*(.3+(i-5)*.22+1.1*sqrt(age))+side*(.12+.22*age)+Vector3.UP*.5*age*age)
		var size=(.62-.09*i)*(1.-.5*age) if hot else .34+.75*sqrt(age)
		var c=Color(4.2,2.1,.42) if hot else Color(.42,.39,.35)
		blast.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size,1)),p))
		blast.set_instance_custom_data(n,Color(c.r,c.g,c.b,1.-age if hot else .5*(1.-age)*(1.-age)))
		n+=1
	blast.visible_instance_count=n
	glare.visible=smoke<.16
	glare.position=mouth.origin+out*.4
	glare.light_energy=5.*(1.-smoke/.16)

func advance(dt:float):
	if active and grow<0.:
		if guard: goal=Vector2(.9*sin(clock*.33)+.35*sin(clock*.81),.05+.05*sin(clock*.5))
		var step=clampf(angle_difference(yaw,goal.x),-TURN*dt,TURN*dt)
		yaw=wrapf(yaw+step,-PI,PI)
		var hold=level_data().pitch
		pitch=move_toward(pitch,clampf(goal.y,deg_to_rad(hold[0]),deg_to_rad(hold[1])),TILT*dt)
	for i in 2: kick[i]=maxf(0.,kick[i]-dt*(9. if kick[i]>.92 else 2.6))
	smoke+=dt
	if grow>=0.:
		yaw=move_toward(yaw,0.,TURN*dt)
		pitch=move_toward(pitch,0.,TILT*dt)
		if powered: grow+=dt/GROW
		if grow>=1.:
			rank=2
			grow=-1.
			cast()
	super.advance(dt)

func pose(name:String,at:Vector3,b:Basis,on:float):
	moving[name].transform=Transform3D(b,at)
	moving[name].set_instance_shader_parameter("glow",.72*on)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var head=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	if blast and (smoke<1. or blast.visible_instance_count>0): puff()
	if progress<1.: head=Basis()
	if grow>=0.:
		change(on)
		return
	var c=joint(rank)
	if rank==1:
		pose("HeadA",c,head,on)
		pose("GunA",c+head*Vector3(0,.06,-KICK*back(kick[0])),head,on)
	else:
		pose("HeadB",c,head,on)
		pose("Neck",Vector3(0,1.38,0),Basis(Vector3.UP,yaw if progress==1. else 0.),on)
		for i in 2: pose(["GunL","GunR"][i],c+head*Vector3([-.40,.40][i],.06,-KICK*back(kick[i])),head,on)

# Out of the shot the barrel jumps back and comes home slowly.
func back(k:float)->float: return smoothstep(1.,.92,k) if k>.92 else smoothstep(0.,.92,k)

# The old barrel goes in, the neck comes out of the ring with the head on it, two new barrels come out.
func change(on:float):
	var turn=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	var up=smoothstep(.20,.62,grow)
	var c=joint(1).lerp(joint(2),up)
	var old=1.-smoothstep(.04,.18,grow)
	var gone=smoothstep(.10,.22,grow)
	var fresh=smoothstep(.62,.76,grow)
	var out=smoothstep(.74,.92,grow)
	var glow=on*(.25+.75*maxf(old,out))
	pose("Shell",c,turn,glow)
	pose("FrontA",c-turn.z*.62*gone,turn,glow)
	pose("FrontB",c-turn.z*.62*(1.-fresh),turn,glow)
	pose("GunA",c+turn*Vector3(0,.06,-1.75*(1.-old)),turn,glow)
	pose("Neck",Vector3(0,1.38-(joint(2).y-joint(1).y)*(1.-up),0),Basis(Vector3.UP,yaw),glow)
	for i in 2: pose(["GunL","GunR"][i],c+turn*Vector3([-.40,.40][i],.06,-1.7*(1.-out)),turn,glow)
	for name in moving:
		moving[name].visible={"HeadA":false,"HeadB":false,"Shell":true,"FrontA":gone<1.,"FrontB":fresh>0.,"GunA":old>0.,"GunL":out>0.,"GunR":out>0.,"Neck":up>0.}[name]

func validate_motion():
	assert(not is_nan(yaw) and absf(pitch)<1.)
	var hold=level_data().pitch
	assert(pitch>=deg_to_rad(hold[0])-.01 and pitch<=deg_to_rad(hold[1])+.01)
	# the head clears the ring in every pose
	for name in (["HeadA"] if rank==1 else ["HeadB"]):
		if grow>=0.: continue
		var box:AABB=moving[name].get_aabb()
		for i in 8:
			var v:Vector3=moving[name].transform*box.get_endpoint(i)
			assert(Vector2(v.x,v.z).length()<2.05)
			assert(v.y>1.0)
