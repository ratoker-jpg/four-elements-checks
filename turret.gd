extends "res://rts/tiered.gd"
# Turret. The painted one (assets/turret_t2_fine.*) has two guns on both levels; level 2 wears wide muzzles and the bands. The table with
# the drum of shells only turns, the head nods in its fork. RTS_NEW_TURRET=0 brings back the older one: one gun, then two on a tall neck.
# The one of T3 of the side (assets/turret_t3_fine.*, "Tray" in it) has one look for both levels of its own: a hoist of shells behind
# the guns, a wheel, a chain and a tray that swings with the pitch and carries the belt. Its numbers are in the .json ("hoist").
# upgrade() turns level 1 into level 2 on the spot.
# aim(yaw, pitch) in radians of the building (0 looks to +z), shoot() -> where the shell leaves, for the rules to come.
# Joints, muzzles and the limits of the pitch are in assets/turret.json, "levels".
const TURN=2.2             # rad/s
const TILT=1.4
const KICK=.34             # metres the barrel goes back
const GROW=7.              # seconds from level 1 to level 2
const REACH=[2.3,2.24]
var rank=1                 # its own level, 1 or 2 (tier: of its side, rts/tiered.gd)
var grow=-1.               # 0..1 while it grows
var led=false              # the rules of a match say how far the fitting has got (follow), the model does not count by itself
var after=0.               # where the table has to look when the fitting of a match ends, rad in the building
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
var shot=0                 # which barrel fired last
var crown=0.               # metres the bar of health has to stay above, 0: the height of the rules will do
var wired=""               # the look `all` and the hoist are made for
var full={}                # look -> all its parts, cast() leaves only some in `parts`
var way=0.                 # metres the belt of the hoist has gone, it only grows
var owed=0.                # metres it still has to go
var calm=0.                # seconds since its last step was ordered


func setup_effects():
	working=true
	if not young():
		all=parts
		moving.GunR.mesh=moving.GunL.mesh
		cast()
		return
	# the one of the scene is not needed any more; the newer ones of the other levels stay (T2 and T3)
	if spares.has(id):
		spares[id].node.queue_free()
		spares.erase(id)
	spare={}
	wire()

# Every look has its own parts: again whenever another model stands.
func wire():
	if wired==look: return
	wired=look
	if not full.has(look): full[look]=parts
	all=full[look]
	crown=plan.get("crown",3.73)      # the drum of T2 ends at 3.28
	cast()
	# the tray lies flat in the file: tilted is its place at rest, also while the house is put up
	if not moving.has("Tray"): return
	var rest:=Basis(Vector3.RIGHT,-tray_angle(0.))
	for a in all:
		if a[2].name in ["Tray","Belt"]:
			a[1]=Transform3D(rest,hoist_wheel())
			a[0].transform=a[1]
			seat(a[0])

func hoist_wheel()->Vector3: return Vector3(plan.hoist.wheel[0],plan.hoist.wheel[1],plan.hoist.wheel[2])

# The tray of T3 by the pitch of the gun, radians: hung on the wheel, its lower end rides in the well on the head.
func tray_angle(p:float)->float:
	var h:Dictionary=plan.hoist
	var q:float=deg_to_rad(h.slot[1])+p
	var d:=Vector3(0,joint(1).y+h.slot[0]*sin(q),h.slot[0]*cos(q))-hoist_wheel()
	return atan2(d.y,d.z)-asin(h.arm/d.length())

# The head and the plates of the levels are not in the far model.
func keeps_moving(_part:String)->bool: return young()
# The whole round of the barrels, up and down.
func swung(box:AABB)->AABB: return box.merge(AABB(Vector3(-2.7,1.4,-2.7),Vector3(5.4,3.2,5.4))) if young() else box

# The parts that make the turret as it is now; the rest is only for the change.
func cast():
	var names=level_data().parts if young() else (["HeadA","GunA"] if rank==1 else ["HeadB","Neck","GunL","GunR"])
	parts=all.filter(func(a): return not a[2].dynamic or a[2].name in names)
	for a in all: if a[2].dynamic: a[0].visible=a[2].name in names

func level_data()->Dictionary: return plan.levels[rank-1]
func joint(n:int)->Vector3: return Vector3(plan.levels[n-1].joint[0],plan.levels[n-1].joint[1],plan.levels[n-1].joint[2])

func upgrade():
	if rank==2 or grow>=0. or progress<1.: return
	grow=0.
# The fitting as the match tells it (works.gd): how far it has got, and where the gun of the rules is turned.
func follow(share:float,aim_:float):
	if rank!=1 or progress<1.: return
	led=true
	grow=clampf(share,0.,.999)          # the end is told by set_level()
	after=aim_
func set_level(n:int):
	rank=n
	grow=-1.
	led=false
	cast()
	animate()

func aim(to:Vector2):
	guard=false
	goal=to
func aim_at(point:Vector3):
	var p=global_transform.affine_inverse()*point-joint(rank)
	aim(Vector2(atan2(p.x,p.z),atan2(p.y,Vector2(p.x,p.z).length())))
# For the drones (rts/drone.gd): how far the barrels of either level reach from the axis.
func gun_reach()->float: return maxf(plan.levels[0].muzzles[0][2],plan.levels[1].muzzles[0][2])+.15
func on_target()->bool: return absf(angle_difference(yaw,goal.x))<.03 and absf(pitch-goal.y)<.05

# Where the shell leaves: the muzzle and the way of the barrel (basis.z), in the world. `live`: with the recoil of this moment.
func muzzle(i:=0,live:=false)->Transform3D:
	var d=level_data().muzzles
	var m=d[i%d.size()]
	return global_transform*Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch),joint(rank))*Transform3D(Basis(),Vector3(m[0],m[1],m[2]-(KICK*back(kick[i%d.size()]) if live else 0.)))

func shoot()->Transform3D:
	if grow>=0. or progress<1.: return muzzle()      # not while it changes
	var i=next%level_data().muzzles.size()
	next+=1
	shot=i
	kick[i]=1.
	if moving.has("Tray"):
		owed+=float(plan.hoist.shot)
		calm=0.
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

# Its flash and smoke end with it: a ruin is not advanced any more, and they would hang where they were.
func douse():
	smoke=9.
	if blast==null: return
	blast.visible_instance_count=0
	glare.visible=false

# A short tongue of fire that stays at the end of the barrel as it jumps back, then a puff of smoke that drifts on.
func puff():
	var out=mouth.basis.z.normalized()
	var end:=muzzle(shot,true)
	var ahead:=end.basis.z.normalized()
	var n=0
	for i in 10:
		var hot=i<5
		var life=.13 if hot else .85
		var age=smoke/life
		if age>=1.: continue
		var side=mouth.basis.x*sin(i*2.4)+mouth.basis.y*cos(i*2.4)
		var p=end.origin+ahead*(.10+i*.26+age*.5)+side*.05 if hot else mouth.origin-out*KICK+out*(.12+(i-5)*.22+1.3*sqrt(age))+side*(.12+.22*age)+Vector3.UP*.5*age*age
		var size=(.62-.09*i)*(1.-.5*age) if hot else .34+.75*sqrt(age)
		var c=Color(4.2,2.1,.42) if hot else Color(.42,.39,.35)
		blast.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(size,size,1)),p))
		blast.set_instance_custom_data(n,Color(c.r,c.g,c.b,1.-age if hot else .5*(1.-age)*(1.-age)))
		n+=1
	blast.visible_instance_count=n
	glare.visible=smoke<.16
	glare.position=end.origin+ahead*.4
	glare.light_energy=5.*(1.-smoke/.16)

func advance(dt:float):
	if active and grow<0.:
		if guard: goal=Vector2(.9*sin(clock*.33)+.35*sin(clock*.81),.05+.05*sin(clock*.5))
		var step=clampf(angle_difference(yaw,goal.x),-TURN*dt,TURN*dt)
		yaw=wrapf(yaw+step,-PI,PI)
		var hold=level_data().pitch
		pitch=move_toward(pitch,clampf(goal.y,deg_to_rad(hold[0]),deg_to_rad(hold[1])),TILT*dt)
	for i in 2: kick[i]=maxf(0.,kick[i]-dt*(9. if kick[i]>.92 else 2.6))
	if young() and plan.has("hoist") and progress==1. and working and powered and grow<0.:
		# a step for a shell; nothing fired for a while: one step by itself
		calm+=dt
		if calm>=float(plan.hoist.idle):
			calm=0.
			owed+=float(plan.hoist.belt)
		var step_:=minf(owed,float(plan.hoist.belt)/float(plan.hoist.time)*dt)
		way+=step_
		owed-=step_
	smoke+=dt
	if grow>=0.:
		# straight ahead while the plates go into their slots; then, with the new ones up, back to where the gun of the match
		# looks: its first shell has to leave along the barrel that is seen
		var to:float=after if led and grow>.7 else 0.
		yaw=wrapf(yaw+clampf(angle_difference(yaw,to),-TURN*dt,TURN*dt),-PI,PI)
		pitch=move_toward(pitch,0.,TILT*dt)
		if powered and not led: grow+=dt/GROW
		if grow>=1.:
			rank=2
			grow=-1.
			cast()
	super.advance(dt)

func pose(name:String,at:Vector3,b:Basis,on:float):
	moving[name].transform=Transform3D(b,at)
	moving[name].set_instance_shader_parameter("glow",.72*on)

# The painted turret: the table turns, the head nods on it, a barrel goes back alone.
func painted():
	wire()
	var shine:=maxf(.64*smoothstep(0.,1.,level),1.2*blaze())
	for k in moving: moving[k].set_instance_shader_parameter("glow",shine)
	if blast and (smoke<1. or blast.visible_instance_count>0): puff()
	if progress<1.: return
	var turn:=Basis(Vector3.UP,yaw)
	var head:=turn*Basis(Vector3.RIGHT,-pitch)
	var c:=joint(rank)
	var table:=Transform3D(turn,Vector3.ZERO)
	moving.Table.transform=table
	moving.Head.transform=Transform3D(head,c)
	if grow<0. or moving.has("Tray"):
		var k:="A" if shown_rank()==1 else "B"
		moving["Skin"+k].transform=Transform3D()
		moving["Table"+k].transform=table
		moving["Head"+k].transform=Transform3D(head,c)
		for i in 2: moving[["GunL","GunR"][i]+str(shown_rank())].transform=Transform3D(head,c-head.z*KICK*back(kick[i]))
		if moving.has("Tray"): run_hoist(table)
	else: dress(table,head,c)
	for k in moving: seat(moving[k])

# Whose plates and barrels are seen: the one of T3 has those of level 2 only.
func shown_rank()->int: return 2 if moving.has("Tray") else rank

func run_hoist(table:Transform3D):
	var h:Dictionary=plan.hoist
	var tray:=table*Transform3D(Basis(Vector3.RIGHT,-tray_angle(pitch)),hoist_wheel())
	moving.Tray.transform=tray
	moving.Belt.transform=tray*Transform3D(Basis(),Vector3(0,0,fposmod(way,h.belt)))
	moving.Wheel.transform=table*Transform3D(Basis(Vector3.RIGHT,way/float(h.arm)),hoist_wheel())
	moving.Chain.transform=table*Transform3D(Basis(),Vector3(0,fposmod(way,h.chain),0))

# Level 1 into level 2: the short barrels go in, the plates sink into the slots of the plinth and into the table, the new ones rise
# out of them, the wide barrels come out.
func dress(table:Transform3D,head:Basis,c:Vector3):
	var step:=func(a:float,b:float)->float: return smoothstep(a,b,grow)
	var gone:float=step.call(.02,.16)
	var down:float=step.call(.14,.40)
	var up:float=step.call(.42,.70)
	var out:float=step.call(.70,.92)
	moving.SkinA.position=Vector3(0,-1.2*down,0)
	moving.SkinB.position=Vector3(0,-1.45*(1.-up),0)
	moving.TableA.transform=table.translated(Vector3(0,-1.15*down,0))
	moving.TableB.transform=table.translated(Vector3(0,-1.35*(1.-up),0))
	moving.HeadA.transform=Transform3D(head*Basis.from_scale(Vector3.ONE*(1.-.15*down)),c)
	moving.HeadB.transform=Transform3D(head*Basis.from_scale(Vector3.ONE*(.85+.15*up)),c)
	for i in 2:
		moving[["GunL1","GunR1"][i]].transform=Transform3D(head*Basis.from_scale(Vector3(1,1,1.-.5*gone)),c)
		moving[["GunL2","GunR2"][i]].transform=Transform3D(head*Basis.from_scale(Vector3(1,1,.45+.55*out)),c)
	for k in moving:
		var n:String=k
		moving[k].visible=n in ["Table","Head"] or {"SkinA":down<1.,"TableA":down<1.,"HeadA":down<1.,"SkinB":up>0.,"TableB":up>0.,"HeadB":up>0.,"GunL1":gone<1.,"GunR1":gone<1.,"GunL2":out>0.,"GunR2":out>0.}[n]

func animate():
	if young():
		painted()
		return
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
	if young():
		for name in ["Head","GunL%d"%shown_rank(),"GunR%d"%shown_rank()]:
			var box:AABB=moving[name].get_aabb()
			for i in 8:
				var v:Vector3=moving[name].transform*box.get_endpoint(i)
				# the box of the head of T3 reaches lower at full pitch; the head itself does not touch the table
				assert(Vector2(v.x,v.z).length()<2.7 and v.y>(1.15 if moving.has("Tray") else 1.3))
		return
	# the head clears the ring in every pose
	for name in (["HeadA"] if rank==1 else ["HeadB"]):
		if grow>=0.: continue
		var box:AABB=moving[name].get_aabb()
		for i in 8:
			var v:Vector3=moving[name].transform*box.get_endpoint(i)
			assert(Vector2(v.x,v.z).length()<2.05)
			assert(v.y>1.0)
