extends SceneTree
# Expected seconds / seconds / HP from the M0 and M3 wiki rows.
# The continuous reference integrates heat at 1 ms. Smoky uses the
# distribution of consecutive non-critical shots. Random guns use 40 trials.
const REF={
 "smoky":[[0,2,315.85],[0,1.3,1667.68]],
 "railgun":[[1.188,6.23,262],[1.06,4.44,996]],
 "thunder":[[0,3.326,435],[0,2.5,1128]],
 "flamethrower":[[6.0241,12.99,453.33],[6.0241,10,1383.26]],
 "freeze":[[9.009,12.5,658.12],[9.009,10,1477.76]],
 "isida":[[7.0423,10.75,448.56],[7.0423,9,1115.6]],
 "twins":[[0,0,846],[0,0,2280]],
 "ricochet":[[7.08,9.36,507.5],[6.11,9.36,1155]],
 "shotgun":[[4.52,6.36,396.9],[3.6,3.8,1446.9]],
 "vulcan":[[0,0,764.1],[0,0,1740]]}
class TestGround extends "res://auto/field.gd":
	var wall=INF
	var across=INF      # a wall across -z, this far down
	func _init(): super()
	func blocked(p:Vector3,q:Vector3)->Vector3:
		if p.z>-across and q.z<=-across: return p.lerp(q,(-across-p.z)/(q.z-p.z))
		if p.x<wall and q.x>=wall: return p.lerp(q,(wall-p.x)/(q.x-p.x))
		return Vector3.INF
	func cast(p:Vector3,q:Vector3)->Vector3: return blocked(p,q)
	func normal(_p:Vector3,_d:Vector3)->Vector3: return Vector3.LEFT
var f
var bad=0
var checks=0
const DT=.01
func _initialize(): run.call_deferred()
func reset():
	if f:
		for c in f.crews: c.tank.free()
	f=preload("res://auto/fight.gd").new(TestGround.new(),null,{})
func unit(key="smoky",level=3,team=0,z=0.,hull="hunter"):
	var t=Tank.new()
	root.add_child(t)
	t.setup(hull,key,"green",3,level)
	t.equip()
	t.position.z=z
	t.hp=100000.
	t.max_hp=t.hp
	var m=preload("res://auto/mover.gd").new()
	m.team=team
	return f.add(t,m)
func check(ok,label):
	checks+=1
	if not ok: bad+=1
	print("PASS " if ok else "BAD ",label)
func near(a,b): return absf(a-b)<=maxf(.011,.05*b)
func times(key,l):
	reset()
	var c=unit(key,l)
	var t=c.tank
	if key in ["vulcan","twins"]: return [0.,0.,t.ammo()==1.]
	var empty=-1.
	for i in 4000:
		t.advance_gun(DT)
		if key in ["freeze","isida","flamethrower"]: t.stream_time(empty<0.,false,DT)
		elif empty<0. and (key!="ricochet" or t.can_fire()): t.trigger(null,true,DT)
		var now=i*DT
		if empty<0.:
			if key=="ricochet":
				if t.cooldown<=.000001 and t.energy<t.stats.energy_per_shot: empty=now
			elif t.ammo()<.00001: empty=now
		elif t.ammo()>=.999999: return [empty,now-empty,true]
	return [-1.,-1.,false]
func trial(key,l,seed_value):
	reset()
	f.rng.seed=seed_value
	var c=unit(key,l)
	var v=unit("smoky",3,1,-3.3)
	var t=c.tank
	c.hold=true # fixed firing stand, retreat disabled
	if key in ["freeze","flamethrower"]: v.tank.position.z=-1. # wiki point-blank reference
	t.turret.rotation.x=atan2(f.body(v.tank).y-t.turret.position.y*Tank.cfg.scale-t.muzzle_local.y*Tank.cfg.scale,3.3)
	for i in 3000:
		t.advance_gun(DT)
		f.thermal(c,DT)
		f.fire_at(c,v.tank,true,false,DT)
		f.advance(DT)
		f.thermal(v,DT)
	return 100000.-v.tank.hp
# How a gun is laid (rules.json, "aim"), with the numbers of the game.
func laying():
	var aim:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).aim
	var step:=1./60.
	# a mark that moves across: the turret that has caught up goes on at its speed
	reset()
	var t:Tank=unit("railgun",0).tank
	var bearing:float=t.turret.rotation.y
	var worst:=0.
	var w:=.4
	for i in 240:
		bearing+=w*step
		var left:=t.steer(wrapf(bearing-t.turret.rotation.y,-PI,PI),step,true,w)
		if i>=120: worst=maxf(worst,left)
	check(worst<1e-4 and is_equal_approx(t.turret_rate,w),"aim: the turret keeps up with a moving mark, off by %.5f rad at most, rate %.3f of %.3f"%[worst,t.turret_rate,w])
	t.steer(0.,step,true,9.)
	check(absf(t.turret_rate)<=t.gun.turret_turn_speed+1e-9,"aim: never faster than the turret turns: %.3f of %.3f"%[t.turret_rate,t.gun.turret_turn_speed])
	# a mark reached at another speed: within the width no jerk, the turret goes through; past it, set on the mark as before
	var brake:float=t.gun.turretTurnAcceleration*t.mobility()
	var jerks:=[]
	for share in [.5,4.]:            # how far past the mark braking would carry it, in widths
		var room_:=.1
		var mark:=-.2
		t.turret_rate=mark+sqrt(2.*brake*room_*share)
		var before:float=t.turret_rate
		t.steer(t.turret_rate*step*.5,step,true,mark,room_)
		jerks.append(absf(t.turret_rate-before)/(brake*step))
	check(jerks[0]<=1.001 and jerks[1]>2.,"aim: a mark reached within its width is met without a jerk, %.1f steps of acceleration; past it the turret is set on it, %.1f"%jerks)
	# with nothing to lead the turret turns as it always did, number for number
	reset()
	t=unit("railgun",0).tank
	var old:=Vector3.ZERO
	var rate:=0.
	var limit:float=t.gun.turret_turn_speed*t.mobility()
	var accel:float=t.gun.turretTurnAcceleration*t.mobility()
	var same:=true
	bearing=0.
	for i in 600:
		bearing+=.3*step if i<200 else (-1.2*step if i<400 else 0.)
		if i in [50,250,450]: bearing+=2.5
		var error:=wrapf(bearing-old.y,-PI,PI)
		var desired:=signf(error)*minf(limit,sqrt(2*accel*absf(error)))
		rate=move_toward(rate,desired,step*accel)
		var by:=rate*step
		if absf(by)>=absf(error) and by*error>=0:
			by=error
			rate=0
		old.y+=by
		t.steer(error,step,true)
		same=same and t.turret.rotation.y==old.y and t.turret_rate==rate
	check(same,"aim off: the turret turns as before, number for number")
	# a mark that drives to meet the barrel from behind: the turret turns at its own speed and the two close on each
	# other; its speed is not taken off the turret's own (check of brief 226, finding 1). 6 m/s: the pace of most hulls;
	# then the full speed of the mark's own hull
	for pace in [6.,0.]:
		reset()
		f.aim=aim
		f.cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
		var rail=unit("railgun",0)
		var came=unit("smoky",3,1,0.)
		var abeam:=10.
		came.tank.position=Vector3(-abeam,0.,abeam/tan(deg_to_rad(60.)))      # 120 degrees from the barrel, behind
		rail.look=1e9
		rail.foe=came.tank
		var speed:float=pace if pace>0. else came.tank.h.maxSpeed
		var took:=-1.
		for i in 360:
			came.tank.position.z-=speed*step
			came.m.p=Vector2(came.tank.position.x,came.tank.position.z)
			f.clock+=step
			f.update(rail,step)
			var to:Vector3=came.tank.position-rail.tank.position
			if absf(wrapf(atan2(-to.x,-to.z)-rail.tank.turret.rotation.y,-PI,PI))<atan2(came.tank.width,Vector2(to.x,to.z).length()):
				took=(i+1)*step
				break
		check(took>0. and took<=2.,"aim: the rail meets a mark that comes to its barrel from 120 degrees at %.1f m/s in %.2f s, 2.0 at most"%[speed,took])
	# a mark out of range never wins over one in range, however far round that one is
	reset()
	f.aim=aim
	var c=unit("railgun",0)
	var reach:float=c.tank.weapon_range
	var ahead=unit("smoky",3,1,-reach*1.05)
	var behind=unit("smoky",3,1,reach*.8)
	for q in [c,ahead,behind]: q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
	f.choose(c)
	check(c.tank.turret_type in aim.only and c.foe==behind.tank,"aim: the one behind and in range is taken, not the one ahead and out of it")
	# a pause is not a move of one step: nothing is carried over it
	for gap in ["no mark","the turret laid elsewhere"]:
		reset()
		f.aim=aim
		f.cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
		c=unit("railgun",0)
		var mark=unit("smoky",3,1,-20.)
		c.look=1e9
		c.foe=mark.tank
		for i in 5:
			mark.tank.position.x+=.1
			f.clock+=DT
			f.update(c,DT)
		var led:float=c.mark_rate
		f.clock+=DT
		if gap=="no mark":
			c.foe=null
			f.update(c,DT)
			c.foe=mark.tank
		mark.tank.position.x+=4.
		f.clock+=DT
		f.update(c,DT)
		check(led!=0. and c.mark_rate==0.,"aim: after %s the lead starts from nothing: %.3f before, %.3f after"%[gap,led,c.mark_rate])
	# the numbers perks keep for a gun are counted anew with another gun book
	var perks=load("res://rts/perks.gd")
	Tank.tune({})
	perks.tables["probe"]={}
	Tank.tune({"railgun":{"penetration":4.5}})
	check(not perks.tables.has("probe"),"a new gun book empties the tables of the perks")
	perks.tables["probe"]={}
	Tank.tune({})
	check(not perks.tables.has("probe"),"and so does taking it back")
# 426, V: while it charges the Rail keeps its turret's heading, whatever turns the hull; the others turn as before.
func heading(t:Tank)->float: return t.rotation.y+t.turret.rotation.y
func held():
	var step:=1./60.
	for key in ["railgun","smoky"]:
		for how in ["steering","a blow"]:
			reset()
			var t:Tank=unit(key,0).tank
			if key=="railgun": t.trigger(null,true,step)
			var was:=heading(t)
			var hull:float=t.rotation.y
			for i in 30:
				if how=="steering": t.steer(1.,step)
				else:
					t.yaw_kick=1.
					t._rotation_step(step)
			var turned:float=t.rotation.y-hull
			var moved:=heading(t)-was
			var want:float=0. if key=="railgun" else turned
			check(turned>.1 and absf(moved-want)<1e-5,"426 V: %s, hull turned %.2f rad by %s, the barrel by %.2f, %.2f wanted"%[key,turned,how,moved,want])
	# not charging, the Rail turns with its hull as before
	reset()
	var t:Tank=unit("railgun",0).tank
	var was:=heading(t)
	var hull:float=t.rotation.y
	for i in 30: t.steer(1.,step)
	check(absf(heading(t)-was-(t.rotation.y-hull))<1e-5,"426 V: a rail that is not charging turns with its hull")
	# in a fight: the hull turns at all it can under a charging rail and the mark stays under the barrel until the shot
	reset()
	f.aim=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).aim
	f.cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
	var c=unit("railgun",0,0,0.,"hornet")
	var foe=unit("smoky",3,1,-20.,"hornet")
	for q in [c,foe]: q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
	c.look=1e9
	c.foe=foe.tank
	c.clear=true
	var worst:=0.
	for i in 200:
		f.clock+=step
		f.update(c,step)
		if c.tank.charge>=0.:
			c.tank.steer(1.,step)
			var to:Vector3=foe.tank.position-c.tank.position
			worst=maxf(worst,absf(wrapf(atan2(-to.x,-to.z)-heading(c.tank),-PI,PI)))
		c.tank.advance_gun(step)
		if c.shots>0: break
	check(c.shots>0 and foe.tank.hp<100000. and worst<atan2(foe.tank.width,20.),"426 V: the hull turns under a charging rail, off the mark by %.4f rad at most, the shot hits (%.0f)"%[worst,100000.-foe.tank.hp])

# 426, B: the beam strikes the enemy it crosses. A charge is run out by hand and the shot fired with the mark not ready.
func slipped(c,u):
	c.tank.trigger(null,true,DT)
	c.tank.charge=0.
	f.fire_at(c,u,false,false,DT)
func took(c)->float: return 100000.-c.tank.hp
func beams():
	var rail
	var mark
	var other
	# the mark has left the line, another enemy stands on it
	reset()
	rail=unit("railgun",0)
	mark=unit("smoky",3,1,-10.)
	mark.tank.position.x=6.
	other=unit("smoky",3,1,-15.)
	slipped(rail,mark.tank)
	check(took(mark)==0. and took(other)>=50. and rail.shots==1,"426 B: the mark has left the line, the one on it takes the shot: %.0f"%took(other))
	# the mark is crossed by the line but the barrel is not on it closely enough
	reset()
	rail=unit("railgun",0)
	mark=unit("smoky",3,1,-10.)
	mark.tank.position.x=mark.tank.width*.9
	slipped(rail,mark.tank)
	check(took(mark)>=50.,"426 B: a line through the edge of the hull hits: %.0f"%took(mark))
	# a wall before it
	reset()
	f.field.across=7.
	rail=unit("railgun",0)
	mark=unit("smoky",3,1,-10.)
	slipped(rail,mark.tank)
	check(took(mark)==0. and rail.shots==1,"426 B: a wall stops the beam")
	f.field.across=INF
	# its own side is passed through
	reset()
	rail=unit("railgun",0)
	var ally=unit("smoky",3,0,-6.)
	mark=unit("smoky",3,1,-12.)
	slipped(rail,mark.tank)
	check(took(ally)==0. and took(mark)>=50.,"426 B: the beam passes its own and strikes the enemy behind: %.0f"%took(mark))
	# ready on the mark, another enemy before it: that one takes the shot, the mark what is left of it
	reset()
	rail=unit("railgun",0)
	other=unit("smoky",3,1,-6.)
	mark=unit("smoky",3,1,-12.)
	rail.tank.trigger(null,true,DT)
	rail.tank.charge=0.
	f.fire_at(rail,mark.tank,true,false,DT)
	var part:float=took(mark)/maxf(1.,took(other))
	check(took(other)>=50. and absf(part-rail.tank.penetration(other.tank)/100.)<.005,"426 B: the one before the mark takes the shot (%.0f), the mark behind %.2f of it"%[took(other),part])
	# out of range nobody is struck
	reset()
	rail=unit("railgun",0)
	mark=unit("smoky",3,1,-(rail.tank.weapon_range+2.))
	slipped(rail,mark.tank)
	check(took(mark)==0.,"426 B: out of range the beam does nothing")

# 426, A: a charge under way is not carried to another mark.
func keeps():
	var rail
	var mark
	var near_
	for charging in [false,true]:
		reset()
		rail=unit("railgun",0)
		mark=unit("smoky",3,1,-20.)
		for q in [rail,mark]: q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
		f.choose(rail)
		if charging: rail.tank.trigger(null,true,DT)
		near_=unit("smoky",3,1,-6.)
		near_.m.p=Vector2(near_.tank.position.x,near_.tank.position.z)
		f.choose(rail)
		check(rail.foe==(mark.tank if charging else near_.tank),"426 A: %s, a nearer enemy appears: %s"%["charging" if charging else "not charging","the mark is kept" if charging else "it is taken"])
	# the mark that can no longer be shot is let go
	for how in ["dies","leaves the range","goes behind a wall"]:
		reset()
		rail=unit("railgun",0)
		mark=unit("smoky",3,1,-20.)
		for q in [rail,mark]: q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
		f.choose(rail)
		rail.tank.trigger(null,true,DT)
		near_=unit("smoky",3,1,-6.)
		near_.m.p=Vector2(near_.tank.position.x,near_.tank.position.z)
		if how=="dies": mark.tank.alive=false
		elif how=="leaves the range": mark.tank.position.z=-(rail.tank.weapon_range+3.)
		else: f.field.across=13.
		mark.m.p=Vector2(mark.tank.position.x,mark.tank.position.z)
		f.choose(rail)
		check(rail.foe==near_.tank,"426 A: charging, the mark %s: another is taken"%how)
		f.field.across=INF
	# ordered to attack another while charging: the shot goes first, the order right after it
	reset()
	rail=unit("railgun",0)
	mark=unit("smoky",3,1,-10.)
	var wanted=unit("smoky",3,1,-20.)
	wanted.tank.position.x=8.
	for q in [rail,mark,wanted]: q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
	f.choose(rail)
	rail.tank.trigger(null,true,DT)
	rail.manual=true
	rail.focus=wanted.tank
	rail.look=0.
	f.choose(rail)
	check(rail.foe==mark.tank,"426 A: ordered elsewhere while charging, it finishes the shot")
	rail.look=5.
	rail.tank.charge=0.
	f.fire_at(rail,mark.tank,true,false,DT)
	check(took(mark)>0. and rail.look==0.,"426 A: the shot gone, it looks round at once: %.0f"%took(mark))
	f.choose(rail)
	check(rail.foe==wanted.tank,"426 A: and takes the ordered one")

# 427: the numbers a match plays by (rules.json, "t1_guns"): the Rail hits tanks as listed by M and turns faster, houses
# get what guns.json says, other guns are as they were.
func patched():
	var base:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://guns.json")).types
	var rules_:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).t1_guns
	Tank.tune(rules_.set)
	var more:Array=rules_.set.railgun.damage
	var houses:=true
	var others:=true
	var turret:=true
	for m in 4:
		reset()
		var t:Tank=unit("railgun",m,0,0.,"hornet").tank
		var was:Dictionary=base.railgun.levels[m]
		houses=houses and absf(t.stats.damage_max*t.house_share()-was.damage_max)<1e-6
		turret=turret and absf(t.stats.turret_turn_speed-was.turret_turn_speed*1.25)<1e-6 and absf(t.gun.turretTurnAcceleration-deg_to_rad(was.turret_turn_accel*1.25))<1e-6 and absf(t.stats.damage_min-was.damage_min*more[m])<1e-6 and t.stats.charge==was.charge and t.stats.shot_delay==was.shot_delay
		var s:Tank=unit("smoky",m).tank
		others=others and s.house_share()==1. and s.stats.damage_max==base.smoky.levels[m].damage_max and s.stats.turret_turn_speed==base.smoky.levels[m].turret_turn_speed
	check(turret,"427: the Rail M0..M3 has its damage against tanks times %s and its turret 1.25 times as fast; the charge and the delay are as they were"%str(more))
	check(houses,"427: a building gets what guns.json says")
	check(others,"427: other guns are as they were")
	Tank.tune({})

# The shot through a line ("t1_guns", "pierce"): the first enemy takes it whole, the second and the third their shares of
# the same shot, each after its own falloff, the fourth nothing; its own are passed.
func pierced():
	var shares:Array=[1.,.15,.05]
	Tank.pierce=shares
	reset()
	var rail=unit("railgun",0)
	var ally=unit("smoky",3,0,-7.)
	var line:=[]
	for z in [-3.,-6.,-9.,-12.]: line.append(unit("smoky",3,1,z))
	f.hit(rail.tank,line[0].tank,f.body(line[0].tank),Vector3.ZERO,1.)
	var first:float=took(line[0])
	var roll:float=first/maxf(.001,rail.tank.falloff(3.))
	var fine:=first>0.
	var said:=PackedStringArray()
	for i in 4:
		var want:float=roll*(shares[i] if i<shares.size() else 0.)*rail.tank.falloff(line[i].tank.position.length())
		fine=fine and absf(took(line[i])-want)<.01
		said.append("%.1f of %.1f"%[took(line[i]),want])
	check(fine,"pierce: 100, 15, 5 %% of one shot and nothing to the fourth: %s"%", ".join(said))
	check(took(ally)==0.,"pierce: its own in the line is passed")
	# an enemy before the one aimed at is the first one: the mark takes the second share
	reset()
	rail=unit("railgun",0)
	var near_one=unit("smoky",3,1,-4.)
	var mark=unit("smoky",3,1,-8.)
	rail.tank.trigger(null,true,DT)
	rail.tank.charge=0.
	f.fire_at(rail,mark.tank,true,false,DT)
	var part:float=took(mark)/maxf(.001,took(near_one))*rail.tank.falloff(4.)/rail.tank.falloff(8.)
	check(took(near_one)>0. and absf(part-.15)<.005,"pierce: the one before the mark is the first, the mark takes %.2f"%part)
	# a list of lists: each modification its own shares
	Tank.pierce=[[1.,.1,.05],[1.,.25,.1],[1.,.35,.15],[1.,.5,.25]]
	var own:=true
	var seen:=PackedStringArray()
	for m in 4:
		reset()
		rail=unit("railgun",m)
		line.clear()
		for z in [-3.,-6.,-9.]: line.append(unit("smoky",3,1,z))
		f.hit(rail.tank,line[0].tank,f.body(line[0].tank),Vector3.ZERO,1.)
		for i in [1,2]:
			var got:float=took(line[i])/maxf(.001,took(line[0]))*rail.tank.falloff(3.)/rail.tank.falloff(3.*(i+1))
			own=own and absf(got-Tank.pierce[m][i])<.005
			seen.append("%.2f"%got)
	check(own,"pierce by modification: second and third of M0..M3 take %s"%", ".join(seen))
	Tank.pierce=[]

# At the edge of the range (check of brief 226, finding 3): one enemy ahead goes out of it and back, another stands
# behind, well within it. [the longest the gun is silent in seconds, what it dealt to the two]; `on`: with the laying
# of the game; `held` false: that laying as it was before it held on to a mark beyond the edge.
func quiet(key:String,hull:String,round_:float,on:bool,held:=true,seed_value:=1)->Array:
	reset()
	f.rng.seed=seed_value
	f.cfg=JSON.parse_string(FileAccess.get_file_as_string("res://autobattle.json"))
	if on: f.aim=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).aim
	if on and not held:
		f.aim.keep=0.
		f.aim.hold=0.
	var step:=1./60.
	var c=unit(key,0)
	var reach:float=c.tank.weapon_range
	var behind=unit("smoky",3,1,0.)
	var at:=Vector2(0,12).rotated(deg_to_rad(180.-round_))
	behind.tank.position=Vector3(at.x,0.,at.y)
	var ahead=unit("smoky",3,1,-reach-2.,hull)
	for q in [c,behind,ahead]:
		q.m.p=Vector2(q.tank.position.x,q.tank.position.z)
		q.look=1e9
	var speed:float=ahead.tank.h.maxSpeed*.6
	var way:=1.
	var shots:=0
	var since:=0.
	var most:=0.
	var look:=0.
	for i in 5400:
		ahead.tank.position.z-=way*speed*step
		var far:float=-ahead.tank.position.z
		if far>reach+3.: way=-1.
		elif far<reach-3.: way=1.
		ahead.m.p=Vector2(ahead.tank.position.x,ahead.tank.position.z)
		f.clock+=step
		look-=step
		if look<=0.:
			look+=f.LOOK
			f.choose(c)
		c.tank.advance_gun(step)
		f.update(c,step)
		f.advance(step)
		if c.shots!=shots:
			shots=c.shots
			since=i*step
		most=maxf(most,i*step-since)
	return [most,200000.-behind.tank.hp-ahead.tank.hp]
# The damage of a shot and the moment a gun looks round are drawn by lot: one unseeded run against another differed by
# a fifth with no change in the game (273). Each variant plays the same seeds and the means are compared.
const SEEDS=[1,2,3,4,5,6,7,8]
func quiet_mean(key:String,hull:String,round_:float,on:bool,held:=true)->Array:
	var sum:=[0.,0.]
	for n in SEEDS:
		var one:=quiet(key,hull,round_,on,held,n)
		sum[0]+=one[0]/SEEDS.size()
		sum[1]+=one[1]/SEEDS.size()
	return sum
func edges():
	for key in ["smoky","railgun"]:
		for q in [["wasp",180.],["hunter",180.],["hunter",90.]]:
			var was:=quiet_mean(key,q[0],q[1],false)
			var now:=quiet_mean(key,q[0],q[1],true)
			check(now[0]<=was[0]+2.,"aim: %s at the edge of its range (%s ahead, another %d degrees round) is silent %.1f s at most, %.1f without the laying"%[key,q[0],q[1],now[0],was[0]])
			# the hold must not cost damage: a gun that clings to a far mark while another stands close by is worse than
			# one that swings (check of brief 240)
			var before:=quiet_mean(key,q[0],q[1],true,false)
			check(now[1]>=before[1]*.9,"aim: %s at the edge of its range (%s ahead, another %d degrees round) deals %.0f, %.0f before it held its mark, %.0f without the laying"%[key,q[0],q[1],now[1],before[1],was[1]])
func run():
	for key in REF:
		for l in [0,3]:
			var r=REF[key][int(l==3)]
			var m=times(key,l)
			var n=40 if key in ["smoky","thunder","railgun","ricochet","twins"] else 1
			var total=0.
			for i in n: total+=trial(key,l,13+i)
			var mean=total/n
			check(m[2] and near(m[0],r[0]) and near(m[1],r[1]) and near(mean,r[2]),"%s M%d %.2f %.2f %.2f expected %s"%[key,l,m[0],m[1],mean,r])
	reset()
	var h=unit("shotgun").tank
	for i in [2,1]:
		h.trigger(null,true,DT)
		h.advance_gun(60.)
		check(h.shells==i and near(h.ammo(),i/3.),"Hammer holds %d"%i)
	var r=unit("ricochet").tank
	r.trigger(null,true,DT)
	r.advance_gun(.2)
	check(near(r.energy-881.,20.),"Ricochet recharge")
	var ice=unit("freeze")
	var fire=unit("flamethrower")
	var u=unit()
	u.tank.heat=.3
	f.stream(ice,u.tank,true,1.)
	check(u.tank.hp==100000. and u.tank.heat==0.,"friendly Freeze")
	f.stream(fire,u.tank,false,1.)
	f.stream(ice,u.tank,false,1.)
	check(is_zero_approx(u.tank.heat),"neutral")
	var hp=u.tank.hp
	u.tank.heat=.3
	f.thermal(u,.1)
	var loss=hp-u.tank.hp
	u.tank.heat=.6
	f.thermal(u,.1)
	check(loss>0 and near(hp-u.tank.hp,3*loss),"linear burn")
	reset()
	var thunder=unit("thunder")
	var ally=unit()
	var a=unit("smoky",3,1,-2.)
	var b=unit("smoky",3,1,-4.)
	f.splash(thunder,f.body(a.tank),a.tank,100.)
	check(thunder.tank.hp<100000 and a.tank.hp==99900 and b.tank.hp<100000 and ally.tank.hp==100000,"splash")
	var medic=unit("isida")
	medic.tank.hp=100.
	f.stream(medic,a.tank,false,1.)
	check(near(medic.tank.hp-100.,33.),"vampire")
	for level in [0,3]:
		var losses=[]
		for cooled in [false,true]:
			reset()
			var v=unit("vulcan",level)
			ice=unit("freeze")
			a=unit("smoky",3,1,-4.)
			var first=0.
			for i in 1100:
				f.thermal(v,DT)
				f.fire_at(v,a.tank,true,false,DT)
				if v.tank.heat>0. and not first: first=(i+1)*DT
				if cooled: f.stream(ice,v.tank,true,DT)
			losses.append(100000.-v.tank.hp)
			f.thermal(v,6.)
			if not cooled: check(near(first,6.09 if level==0 else 8.) and v.tank.heat==0.,"overheat M%d %.2f"%[level,first])
		check(losses[0]>losses[1],"Freeze reduces self damage M%d"%level)
	reset()
	var rc=unit("ricochet")
	a=unit("smoky",3,1,-8.)
	f.field.wall=3.
	f.bank_budget=1
	var point=f.bank(rc,a.tank)
	check(point.is_finite() and f.bank_budget==0 and rc.bank_at>=.5,"AI bank probe")
	f.bank_budget=1
	check(f.bank(rc,a.tank)==point and f.bank_budget==1,"bank cache")
	f.launch(rc,Vector3(1,0,-1).normalized(),Vector3.RIGHT)
	f.shots[0].p=Vector3(0,1,-2)
	for i in 16: f.advance(.0025)
	check(f.shots.size()==1 and f.shots[0].left==19 and f.shots[0].d.is_equal_approx(Vector3(-1,0,-1).normalized()),"reflection")
	f.advance(.08)
	check(a.tank.hp<100000. and f.shots.is_empty(),"bank hit")
	reset()
	var tw=unit("twins")
	a=unit("smoky",3,1,-20.)
	f.launch(tw,Vector3.FORWARD,Vector3.FORWARD)
	f.advance(1.)
	check(a.tank.hp==100000 and f.shots.is_empty(),"Twins range")
	reset()
	var rail=unit("railgun")
	a=unit("smoky",3,1,-5.)
	b=unit("smoky",3,1,-10.)
	f.hit(rail.tank,a.tank,f.body(a.tank),Vector3.ZERO,1.)
	check(rail.tank.falloff(30.)==.5 and rail.tank.falloff(31.)==0. and b.tank.hp==a.tank.hp and b.tank.hp<100000,"rail penetration")
	# the boost of t1_guns (match.gd lays it): kept only through the hull of a Raider or a Corsair
	var soft=["wasp","hornet"]
	for on in [true,false]:
		Tank.tune({"railgun":{"penetration":4.5}} if on else {})
		Tank.through=soft if on else []
		for pair in [["wasp","wasp"],["hunter","hunter"],["wasp","hunter"],["hunter","wasp"],["hornet","hunter"]]:
			reset()
			rail=unit("railgun",0)
			a=unit("smoky",3,1,-5.,pair[0])
			b=unit("smoky",3,1,-10.,pair[1])
			f.hit(rail.tank,a.tank,f.body(a.tank),Vector3.ZERO,1.)
			var want=.81 if on and pair[0] in soft else .18
			var got=(100000.-b.tank.hp)/maxf(1.,100000.-a.tank.hp)*rail.tank.falloff(5.)/rail.tank.falloff(10.)
			check(absf(got-want)<.005,"rail through %s into %s, boost %s: %.3f of %.2f"%[pair[0],pair[1],on,got,want])
	# the hull passed last decides the next step: Raider, Guard, Raider loses .81 and then .18
	Tank.tune({"railgun":{"penetration":4.5}})
	Tank.through=soft
	reset()
	rail=unit("railgun",0)
	a=unit("smoky",3,1,-5.,"wasp")
	b=unit("smoky",3,1,-10.,"hunter")
	var third=unit("smoky",3,1,-15.,"wasp")
	f.hit(rail.tank,a.tank,f.body(a.tank),Vector3.ZERO,1.)
	var last=(100000.-third.tank.hp)/maxf(1.,100000.-a.tank.hp)*rail.tank.falloff(5.)/rail.tank.falloff(15.)
	check(absf(last-.81*.18)<.005,"rail two steps %.3f"%last)
	Tank.tune({})
	Tank.through=[]
	reset()
	var stream=unit("freeze").tank
	stream.stream_time(true,false,20.)
	stream.stream_time(false,false,3.)
	check(not stream.can_fire() and near(stream.time_to_ready(),.5) and stream.stream_time(true,false,.1)==0.,"restart lock")
	stream.stream_time(false,false,.5)
	check(stream.can_fire() and stream.stream_time(true,false,.1)>0.,"restart above 35%")
	reset()
	medic=unit("isida")
	ally=unit()
	ally.tank.hp-=100.
	ally.tank.heat=-.5
	f.stream(medic,ally.tank,true,medic.tank.stream_time(true,true,1.))
	check(near(ally.tank.hp-99900.,33.) and ally.tank.heat==0. and near(1.-medic.tank.ammo(),.0833),"Isida healing drain and cleanse")
	medic.tank.hp-=1.
	f.stream(medic,ally.tank,false,1.)
	check(medic.tank.hp==medic.tank.max_hp,"no overheal")
	reset()
	tw=unit("twins")
	a=unit("smoky",3,1,-9.)
	f.launch(tw,Vector3.FORWARD,Vector3.FORWARD)
	f.advance(.01)
	check(a.tank.hp==a.tank.max_hp and f.shots.size()==1,"Twins not instant")
	a.tank.position.x=5.
	f.advance(.2)
	check(a.tank.hp==a.tank.max_hp and f.shots.is_empty(),"Twins moving target evades")
	reset()
	thunder=unit("thunder")
	a=unit("smoky",3,1,-3.)
	b=unit("smoky",3,1,-3.)
	b.tank.position.x=3.
	f.field.wall=1.
	f.splash(thunder,f.body(a.tank),a.tank,100.)
	check(b.tank.hp==b.tank.max_hp,"wall shields splash")
	reset()
	var hammer=unit("shotgun")
	a=unit("smoky",3,1,-3.)
	var close=0
	var far=0
	for i in 20:
		a.tank.position.z=-3.
		close+=f.pellets(hammer.tank,a.tank)
		a.tank.position.z=-15.
		far+=f.pellets(hammer.tank,a.tank)
	check(close>390 and far<close and far>0,"Hammer near %d far %d"%[close,far])
	reset()
	var smoky=unit()
	a=unit("smoky",3,1,-22.)
	smoky.tank.crit=100.
	f.hit(smoky.tank,a.tank,f.body(a.tank),Vector3.ZERO,1.)
	check(a.tank.hp==99900. and smoky.tank.crit==20.,"Smoky critical at range")
	reset()
	var vgun=unit("vulcan")
	vgun.tank.hp=30000.
	vgun.tank.heat=.9
	vgun.tank.spin=1.
	f.fire_at(vgun,unit("smoky",3,1,-4.).tank,true,false,.2)
	check(vgun.tank.spin<1.,"Vulcan low HP cutoff")
	reset()
	laying()
	held()
	beams()
	keeps()
	patched()
	pierced()
	edges()
	print("END PASS ",checks-bad," BAD ",bad)
	quit(int(bad>0))
