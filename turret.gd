extends "res://structure.gd"
# Turret. Level 1 has one gun, level 2 the same head on a tall neck with two; upgrade() turns one into the other on the spot.
# aim(yaw, pitch) in radians of the building (0 looks to +z), shoot() -> where the shell leaves, for the rules to come.
# Joints, muzzles and the limits of the pitch are in assets/turret.json, "levels".
const TURN=2.9             # rad/s, a little more than in the rules: it has to swing up and still be in time
const PUSH=11.              # rad/s2: the head is heavy, it starts slowly and swings a little past the mark
const TILT=1.4
const KICK=.34             # metres the barrel goes back
const GROW=7.              # seconds from level 1 to level 2
const REACH=[2.3,2.24]
var tier=1
var grow=-1.               # 0..1 while it grows
var yaw=0.
var pitch=.0
var goal=Vector2.ZERO      # yaw, pitch
var guard=true             # nobody aims it: it looks round by itself, stops, listens, turns on
var spin=0.
var wait=0.
var calm=0.                # seconds since it was last aimed
var dice=RandomNumberGenerator.new()
var nod=Vector2.ZERO       # springs, [where, how fast]: the head on its joint, the neck, the whip
var lean=Vector2.ZERO
var whip=Vector2.ZERO
var whip_speed=Vector2.ZERO
var shown_whip=Vector2.ONE
var age=0.
var spark_next=0.
var spark_from=-9.
var spark_at=[0,0,0]
var belt=0.                # rounds of the belt still to be drawn in
var cases:MultiMesh        # what the breech throws out: [where, how fast, turn, speed of the turn, age]
var thrown=[]
static var case_mesh:ArrayMesh
static var flash_mesh:QuadMesh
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
	dice.seed=hash(get_instance_id())
	cast()

# The parts that make the turret as it is now; the rest is only for the change.
func cast():
	var names=["HeadA","GunA"] if tier==1 else ["HeadB","Neck","GunL","GunR"]
	parts=all.filter(func(a): return not a[2].dynamic or a[2].name in names)
	for a in all: if a[2].dynamic: a[0].visible=a[2].name in names

func level_data()->Dictionary: return plan.levels[tier-1]
func joint(n:int)->Vector3: return Vector3(plan.levels[n-1].joint[0],plan.levels[n-1].joint[1],plan.levels[n-1].joint[2])

func upgrade():
	if tier==2 or grow>=0. or progress<1.: return
	grow=0.
func set_level(n:int):
	tier=n
	grow=-1.
	cast()
	animate()

func aim(to:Vector2):
	guard=false
	calm=0.
	goal=to
func aim_at(point:Vector3):
	var p=global_transform.affine_inverse()*point-joint(tier)
	aim(Vector2(atan2(p.x,p.z),atan2(p.y,Vector2(p.x,p.z).length())))
func on_target()->bool: return absf(angle_difference(yaw,goal.x))<.03 and absf(pitch-goal.y)<.05

# Where the shell leaves: the muzzle and the way of the barrel (basis.z), in the world.
func muzzle(i:=0)->Transform3D:
	var d=level_data().muzzles
	var m=d[i%d.size()]
	return global_transform*Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch),joint(tier))*Transform3D(Basis(),Vector3(m[0],m[1],m[2]))

func shoot()->Transform3D:
	if grow>=0. or progress<1.: return muzzle()      # not while it changes
	var i=next%level_data().muzzles.size()
	next+=1
	kick[i]=1.
	nod.y+=.95
	lean.y+=.62
	whip_speed.y+=2.6
	throw_case(i)
	var worn=get_node_or_null("States")
	if worn and worn.want.has("turret_light"): belt+=TAU/28.
	mouth=muzzle(i)
	smoke=0.
	if blast==null: fire()
	return mouth

func fire():
	blast=MultiMesh.new()
	blast.transform_format=MultiMesh.TRANSFORM_3D
	blast.use_custom_data=true
	if flash_mesh==null:
		flash_mesh=QuadMesh.new()
		flash_mesh.material=ShaderMaterial.new()
		flash_mesh.material.shader=preload("res://rts/muzzle.gdshader")
	blast.mesh=flash_mesh
	blast.instance_count=26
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

# A tongue of fire, two jets out of the slots of the brake, a white heart; then torn smoke drifts on and the bore smokes a little.
func puff():
	var out=mouth.basis.z.normalized()
	var side=mouth.basis.x.normalized()
	var big=1. if tier==1 else .82
	var n=0
	for i in 12:
		var kind=0. if i<3 else 2. if i==3 else 1.
		var life=[.115,.085,.085,.07,.75,.85,.95,.6,.6,1.1,1.3,1.5][i]
		var late=.35*(i-8) if i>8 else 0.
		var old=(smoke-late)/life
		if old<0. or old>=1.: continue
		var p=mouth.origin
		var b:Basis
		var force=1.
		if i<3:
			var way=out*2.0*big if i==0 else ((side if i==1 else -side)*.80+out*.28)*big
			if i>0: p-=out*.16
			b=Basis(Vector3.RIGHT*(.95 if i==0 else .48)*big,Vector3.UP,way*(.75+.25*minf(1.,old*4.)))
		elif i==3: b=Basis.from_scale(Vector3.ONE*1.5*big)
		else:
			var go=sqrt(old)
			if i<7: p+=out*(.35+(i-4)*.42+1.0*go)+side*(i-5)*.16+Vector3.UP*.45*old*old
			elif i<9: p+=(side if i==7 else -side)*(.25+.75*go)+out*(.05+.2*go)+Vector3.UP*.3*old*old
			else: p+=out*.05+Vector3.UP*(.1+.9*old)+Vector3(.35,0,.12)*old*old
			b=Basis.from_scale(Vector3.ONE*((.55+1.0*go) if i<7 else (.34+.62*go) if i<9 else (.16+.42*go))*big)
			force=(.62 if i<9 else .34)*(1.-old)*minf(1.,old*9.)
		blast.set_instance_transform(n,Transform3D(b,p))
		blast.set_instance_custom_data(n,Color(kind,old,fposmod(i*.618+next*.37,1.),force))
		n+=1
	var spent=(age-spark_from)/.6
	if spent<1.:
		var from=Vector3(spark_at[0],spark_at[1],spark_at[2])
		for i in 14:
			var a=i*2.4+spark_from*7.
			var old=spent*(.8+.5*fposmod(i*.618,1.))
			if old>=1.: continue
			var go=Vector3(from.x,0,from.z).normalized()*(.7+.5*fposmod(i*.37,1.))+Vector3(cos(a),0,sin(a))*.9+Vector3.UP*(1.6+1.5*fposmod(i*.81,1.))
			var t:float=old*.6
			var now=go+Vector3.DOWN*9.8*t*.55
			blast.set_instance_transform(n,Transform3D(Basis(Vector3.RIGHT*.035,Vector3.UP,global_basis*now*.055),global_transform*(from+go*t+Vector3.DOWN*2.7*t*t)))
			blast.set_instance_custom_data(n,Color(3.,old,0.,1.-old*old))
			n+=1
	blast.visible_instance_count=n
	if spent<.12:
		glare.visible=true
		glare.position=global_transform*(Vector3(spark_at[0],spark_at[1],spark_at[2])*1.15)
		glare.light_energy=1.2
		return
	glare.visible=smoke<.14
	glare.position=mouth.origin+out*.6
	glare.light_energy=2.6*(1.-smoke/.14)

func advance(dt:float):
	if active and grow<0.:
		calm+=dt
		if calm>5.: guard=true
		if guard:
			if on_target() and absf(spin)<.05: wait-=dt
			if wait<=0.:
				wait=dice.randf_range(1.4,4.2)
				goal=Vector2(wrapf(yaw+dice.randf_range(.35,1.3)*(1. if dice.randf()<.5 else -1.),-PI,PI),dice.randf_range(-.02,.14))
		swing(clampf(angle_difference(yaw,goal.x)*9.,-TURN,TURN)*(.42 if guard else 1.),dt)
		var hold=level_data().pitch
		pitch=move_toward(pitch,clampf(goal.y,deg_to_rad(hold[0]),deg_to_rad(hold[1])),TILT*dt)
	elif grow<0. and progress==1.:       # no energy: it runs down and hangs its barrel
		swing(0.,dt*.35)
		pitch=move_toward(pitch,deg_to_rad(level_data().pitch[0]),.32*dt)
	springs(dt)
	for i in 2: kick[i]=maxf(0.,kick[i]-dt*(9. if kick[i]>.92 else 2.6))
	smoke+=dt
	if grow>=0.:
		spin=0.
		yaw=move_toward(yaw,0.,TURN*dt)
		pitch=move_toward(pitch,0.,TILT*dt)
		if powered: grow+=dt/GROW
		if grow>=1.:
			tier=2
			grow=-1.
			cast()
	super.advance(dt)

func swing(to:float,dt:float):
	var was=spin
	spin=move_toward(spin,to,PUSH*dt)
	whip_speed.x-=(spin-was)*.55
	yaw=wrapf(yaw+spin*dt,-PI,PI)

# Heavy things nod once and stand, the whip goes on for a while.
func springs(dt:float):
	age+=dt
	var h=minf(dt,.05)
	nod.y+=(-240.*nod.x-15.*nod.y)*h
	nod.x+=nod.y*h
	lean.y+=(-95.*lean.x-7.*lean.y)*h
	lean.x+=lean.y*h
	whip_speed+=(-170.*whip-3.2*whip_speed+Vector2(sin(age*1.7)+sin(age*4.1)*.5,cos(age*1.3))*.9)*h
	whip=(whip+whip_speed*h).limit_length(.30)
	if belt>0.:       # the belt goes one round on
		var worn=get_node_or_null("States")
		var step=minf(belt,1.9*dt)
		belt-=step
		if worn==null or worn.more==null or not worn.want.has("turret_light"): belt=0.
		elif belt<=0.: worn.more.rotation.y=0.       # a whole round: the same picture again
		else: worn.more.rotation.y=wrapf(worn.more.rotation.y+step,0.,TAU/28.)
	fly_cases(h)

# An empty case jumps out of the right cheek, falls on the slope of the base, rolls down and lies in the grass for some seconds.
func throw_case(i:int):
	if not plan.get("fine",false): return
	if cases==null:
		cases=MultiMesh.new()
		cases.transform_format=MultiMesh.TRANSFORM_3D
		cases.mesh=case_model()
		cases.instance_count=8
		var n=MultiMeshInstance3D.new()
		n.name="Cases"
		n.multimesh=cases
		n.custom_aabb=AABB(Vector3(-5,-1,-5),Vector3(10,8,10))
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	var head=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	var side=-1. if tier==2 and i==0 else 1.
	thrown.append([joint(tier)+head*Vector3(side*.98,.30,-.35),head*Vector3(side*dice.randf_range(1.7,2.5),dice.randf_range(2.2,3.1),dice.randf_range(-1.,-.3)),head,Vector3(dice.randf_range(-9.,9.),dice.randf_range(-4.,4.),dice.randf_range(-9.,9.)),0.])
	if thrown.size()>8: thrown.pop_front()
func fly_cases(dt:float):
	if cases==null or (thrown.is_empty() and cases.visible_instance_count==0): return
	for c in thrown:
		c[4]+=dt
		if c[3]==Vector3.ZERO: continue
		c[1].y-=9.8*dt
		c[0]+=c[1]*dt
		c[2]=(Basis(c[3].normalized(),c[3].length()*dt)*c[2]).orthonormalized()
		var out=Vector2(c[0].x,c[0].z)
		var floor_=.045+maxf(0.,minf(1.10-(out.length()-1.10)*.337,1.41)) if out.length()<1.62 else .045
		if c[0].y<floor_:
			c[0].y=floor_
			c[1]=Vector3(c[1].x*.55,absf(c[1].y)*.34,c[1].z*.55)
			c[3]*=.6
			if out.length()<1.75: c[1]+=Vector3(out.x,0,out.y).normalized()*.9      # down the slope
			elif c[1].length()<.35:
				c[3]=Vector3.ZERO
				c[2]=Basis(Vector3.UP,c[2].get_euler().y)*Basis(Vector3.RIGHT,PI*.5)
	while thrown and thrown[0][4]>5.5: thrown.pop_front()
	for i in thrown.size(): cases.set_instance_transform(i,Transform3D(thrown[i][2].scaled(Vector3.ONE*(1. if tier==1 else .8)*smoothstep(5.5,4.9,thrown[i][4])),thrown[i][0]))
	cases.visible_instance_count=thrown.size()
static func case_model()->ArrayMesh:
	if case_mesh: return case_mesh
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line=[Vector2(0,-.095),Vector2(.046,-.095),Vector2(.046,-.078),Vector2(.037,-.070),Vector2(.037,.075),Vector2(.028,.095),Vector2(.022,.01)]
	for k in line.size()-1:
		for i in 9:
			var q=[]
			for w in [[k,i],[k+1,i],[k+1,i+1],[k,i+1]]: q.append(Vector3(line[w[0]].x*cos(w[1]*TAU/9.),line[w[0]].y,line[w[0]].x*sin(w[1]*TAU/9.)))
			for w in [0,1,2,0,2,3]: st.add_vertex(q[w])
	st.generate_normals()
	case_mesh=st.commit()
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(.80,.62,.27)
	m.metallic=.35
	m.metallic_specular=.9
	m.roughness=.24
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	case_mesh.surface_set_material(0,m)
	return case_mesh

func pose(name:String,at:Vector3,b:Basis,on:float):
	moving[name].transform=Transform3D(b,at)
	moving[name].set_instance_shader_parameter("glow",.72*on)

func animate():
	var on=smoothstep(0.,1.,maxf(level,blaze()))
	var head=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	if wound>.5 and progress==1. and plan.has("fires") and age>spark_next:       # torn wires: a sheaf of sparks out of one of the grilles
		if blast==null: fire()
		spark_next=age+dice.randf_range(.5,1.7)/maxf(.4,wound)
		spark_from=age
		spark_at=plan.fires[dice.randi()%4]
	if blast and (smoke<2.7 or age-spark_from<.7 or blast.visible_instance_count>0): puff()
	if progress<1.: head=Basis()
	if grow>=0.:
		change(on)
		return
	var c=joint(tier)
	head=head*Basis(Vector3.RIGHT,-nod.x)
	if shown_whip.distance_squared_to(whip)>1e-6 or tier==1:
		shown_whip=whip
		var top=moving["HeadA" if tier==1 else "HeadB"]
		top.set_instance_shader_parameter("sway",whip)
	if tier==1:
		pose("HeadA",c,head,on)
		pose("GunA",c+head*Vector3(0,.06,-KICK*back(kick[0])),head,on)
	else:
		# the arm gives way in its lower joint and carries the head on the upper one; its foot stands (fine.gdshaderinc, sway)
		var arm=Basis(Vector3.UP,yaw if progress==1. else 0.)
		var off=Vector2(0,-lean.x*2.1) if progress==1. else Vector2.ZERO
		c+=arm*Vector3(off.x,-off.length_squared()*.5,off.y)
		pose("HeadB",c,head,on)
		pose("Neck",Vector3(0,1.38,0),arm,on)
		moving.Neck.set_instance_shader_parameter("sway",off)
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
	for name in (["HeadA"] if tier==1 else ["HeadB"]):
		if grow>=0.: continue
		var box:AABB=moving[name].get_aabb()
		for i in 8:
			var v:Vector3=moving[name].transform*box.get_endpoint(i)
			assert(Vector2(v.x,v.z).length()<2.25)
			assert(v.y>1.0)
