extends "res://rts/tests/gun_stand.gd"
# Brief 454, hunting for "the rules say one thing, the game does another": the real shooting of the game, one gun at a
# time, under rules S, against a tank, a worker and a house, with the target and the shooter moving in every way.
#   godot --headless --path . --script rts/tests/hunt_guns.gd -- <gun>.<M>      the whole set of scenes of one gun
#   godot --headless --path . --script rts/tests/hunt_guns.gd -- <gun>.<M>:<scene>   one scene only (a 20 s repeat)
#   godot --headless --path . --script rts/tests/hunt_guns.gd -- slope          up and down the floors of «Плато»
# Lines with two spaces are the table. "base": the same gun, distance and kind of target, both standing. SUSPECT: less
# than 85 % of the base (for a moving mark the fall with the distance is counted in).
const STEP:=1./25.
const RUN:=16.
const MOVE:=5.          # metres a second of a moving target or shooter

var part_:=""
var only:=""

func go():
	var args=OS.get_cmdline_user_args()
	var words:PackedStringArray=(args[0] if args.size()>0 and args[0]!="" else "vulcan.0").split(":")
	part_=words[0]
	only=words[1] if words.size()>1 else ""
	if part_=="slope": map_name="bases"
	RulesMode.use("s")
	await stage()
	if part_=="slope": await slopes()
	elif part_=="ai": await finds()
	elif part_=="close": await close_house()
	elif part_=="walk": await walking()
	elif part_=="shot": await shotgun_saves()
	elif part_=="sw": await switch_why()
	else:
		var q:=part_.split(".")
		await gun_scenes(q[0],q[1].to_int())
	print("END PASS ",passed," BAD ",failed)
	quit()

func want(name:String)->bool: return only=="" or name==only

# The range of a gun as the game reckons it (tank.gd equip).
func range_of(gun:String)->float:
	var spec=Tank.rules.types[gun]
	var ref=spec.levels[3]
	return Tank.rules.scale*ref.get("range_min_damage",ref.get("range",0.))+spec.adjust

func gun_scenes(gun:String,level:int):
	var reach:=range_of(gun)
	var far:=[maxf(4.,roundf(reach*.3)),maxf(5.,roundf(reach*.6)),maxf(6.,roundf(reach*.88))]
	print("  ",gun," M",level,": range ",reach," m, distances ",far)
	print("  scene | d m | target | order | damage/s | base | share of base | pours % | shots | first s | silent aim % | self dmg/s")
	var bases:={}
	for kind in ["tank","worker","house"]:
		for d in far:
			var base=await scene(gun,level,d,{"kind":kind})
			bases["%s%d"%[kind,int(d)]]=base
			line("stand",d,kind,"hold",base,base)
			ok("%s M%d hits a standing %s at %d m"%[gun,level,kind,int(d)],base.dps>0.,"%.1f"%base.dps)
	for d in far:
		var base:Dictionary=bases["tank%d"%int(d)]
		var wide:float=minf(8.,d*.6)
		if want("across"): compare("across",d,"tank",base,await scene(gun,level,d,{"kind":"tank","target":"across","wide":wide}))
		if want("along"):
			var q:Dictionary=await scene(gun,level,d,{"kind":"tank","target":"along","wide":minf(3.,reach-d-.3)})
			compare("along",d,"tank",base,q)
		if want("drive"): compare("shooter-drives",d,"tank",base,await scene(gun,level,d,{"kind":"tank","shooter":"across","wide":wide}))
		if want("turn"): compare("shooter-turns",d,"tank",base,await scene(gun,level,d,{"kind":"tank","shooter":"turn"}))
		var wb:Dictionary=bases["worker%d"%int(d)]
		if want("worker"): compare("across",d,"worker",wb,await scene(gun,level,d,{"kind":"worker","target":"across","wide":wide}))
		if want("worker-along"): compare("along",d,"worker",wb,await scene(gun,level,d,{"kind":"worker","target":"along","wide":minf(3.,reach-d-.3)}))
		var hb:Dictionary=bases["house%d"%int(d)]
		if want("house-drive"): compare("shooter-drives",d,"house",hb,await scene(gun,level,d,{"kind":"house","shooter":"across","wide":minf(5.,d*.5)}))
	var mid:float=far[1]
	var tb:Dictionary=bases["tank%d"%int(mid)]
	var wb2:Dictionary=bases["worker%d"%int(mid)]
	# the order the player gives: by itself (idle), a direct attack
	if want("idle"):
		compare("idle-order",mid,"tank",tb,await scene(gun,level,mid,{"kind":"tank","order":"idle"}))
		compare("idle-order",mid,"worker",wb2,await scene(gun,level,mid,{"kind":"worker","order":"idle"}))
	if want("attack"):
		compare("attack-order",mid,"tank",tb,await scene(gun,level,mid,{"kind":"tank","order":"attack"}))
		compare("attack-order",mid,"worker",wb2,await scene(gun,level,mid,{"kind":"worker","order":"attack"}))
		compare("attack-order",mid,"house",bases["house%d"%int(mid)],await scene(gun,level,mid,{"kind":"house","order":"attack"}))
	if want("friend"):
		compare("friend-on-the-line",mid,"tank",tb,await scene(gun,level,mid,{"kind":"tank","friend":true}))
	if want("switch"): await switching(gun,level,mid)

func line(name:String,d:float,kind:String,order:String,q:Dictionary,base:Dictionary,extra:=""):
	var share:float=100.*q.dps/base.dps if base.dps>0. else -1.
	print("  %s | %d | %s | %s | %.1f | %.1f | %.0f%% | %.0f%% | %d | %.2f | %.0f%% | %.1f %s"%[name,int(d),kind,order,q.dps,base.dps,share,q.pours,q.shots,q.first,q.aim,q.self_,extra])

func compare(name:String,d:float,kind:String,base:Dictionary,q:Dictionary):
	var fall:float=q.fall/base.fall if base.fall>0. else 1.
	var fair:float=base.dps*fall
	var bad:bool=base.dps>0. and q.dps<fair*.85
	var extra:String=("SUSPECT" if bad else "ok")+" (fall x%.2f)"%fall
	if q.has("away"): extra+=" away %.1f toward %.1f"%[q.away,q.toward]
	if q.has("friend_hp"): extra+=" friend lost %.0f"%q.friend_hp
	if q.has("turned"): extra+=" hull turned %.0f deg"%q.turned
	line(name,d,kind,q.order,q,base,extra)

func life(u)->float: return u.body.hp if u.c!=null else u.hp_left

func place(u,p:Vector2,v:Vector2,face:Vector2):
	u.m.p=p
	u.m.v=v
	u.anchor=p
	u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	if face!=Vector2.ZERO:
		u.body.rotation.y=atan2(-face.x,-face.y)
		u.m.dir=face.normalized()

# The offset of something driving to and fro, `wide` metres to each side at MOVE: [offset, way].
func sway(t:float,wide:float)->Array:
	var period:float=4.*wide/MOVE
	var x:float=fposmod(t/period+.25,1.)*4.
	if x<2.: return [(x-1.)*wide,1.]
	return [(3.-x)*wide,-1.]

# cfg: kind "tank"|"worker"|"house"; target "stand"|"across"|"along"; shooter "stand"|"across"|"turn"; order
# "hold"|"idle"|"attack"; friend: a tank of the own side halfway.
func scene(gun:String,level:int,d:float,cfg:Dictionary)->Dictionary:
	var kind:String=cfg.kind
	var target_:String=cfg.get("target","stand")
	var shooter:String=cfg.get("shooter","stand")
	var order:String=cfg.get("order","hold")
	var wide:float=cfg.get("wide",0.)
	if wide<.5:
		target_="stand"
		shooter="turn" if shooter=="turn" else "stand"
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	# "old": without the lead and the window of brief 452/454, as workers were aimed at before
	if cfg.get("old",false):
		sim.fight.aim=sim.fight.aim.duplicate(true)
		sim.fight.aim.only=[]
	var from:Vector2=arena-Vector2(d*.5,0)
	var me=tank(0,from,gun,"hornet",level)
	var foe
	if kind=="tank": foe=tank(1,from+Vector2(d,0),"smoky","hornet",level)
	elif kind=="worker":
		foe=sim.spawn_worker(1,"harvester",from+Vector2(d,0),Vector2.LEFT)
		foe.full=100000.
		foe.hp_left=100000.
	else:
		foe=put(1,"powerplant",works.build.cell_of(from+Vector2(d+2.,0)),0.)
		foe.full=100000.
		foe.hp_left=100000.
	var friend_
	if cfg.get("friend",false): friend_=tank(0,from+Vector2(d*.5,0),"smoky","hornet",level)
	if order=="hold": issue([me],{"type":"hold"})
	elif order=="attack": issue([me],{"type":"attack","target":foe})
	if kind=="tank": issue([foe],{"type":"hold"},false,1)
	if friend_: issue([friend_],{"type":"hold"})
	var start:Vector2=foe.pos()
	var mine:Vector2=me.m.p
	var yaw0:float=me.body.rotation.y
	var turned:=0.
	var hp:=life(foe)
	var own:float=me.body.hp
	var friend_hp:float=friend_.body.hp if friend_ else 0.
	var began:int=me.c.shots
	var t:=0.
	var n:=0
	var pours:=0
	var aim_silent:=0
	var first:=-1.
	var fall:=0.
	var away:=0.
	var toward:=0.
	var n_away:=0
	var n_toward:=0
	while t<RUN:
		var way:=0.
		if kind!="house":
			if target_=="stand":
				if kind=="worker": place(foe,start,Vector2.ZERO,Vector2.ZERO)
			else:
				var q:=sway(t,wide)
				way=q[1]
				var axis:=Vector2(0,1) if target_=="across" else Vector2(1,0)
				place(foe,start+axis*float(q[0]),axis*MOVE*way,axis*way)
		if friend_: friend_.body.cooldown=1e9
		if kind=="tank": foe.body.cooldown=1e9
		if shooter=="across":
			var q:=sway(t,wide)
			place(me,mine+Vector2(0,float(q[0])),Vector2(0,MOVE*float(q[1])),Vector2(0,1))
		elif shooter=="turn":
			var step_turn:float=me.body.h.maxTurnSpeed*STEP
			me.body.rotation.y+=step_turn
			me.m.dir=Vector2(-sin(me.body.rotation.y),-cos(me.body.rotation.y))
			turned+=step_turn
		var shots:int=me.c.shots
		var was:=life(foe)
		sim.step(STEP)
		t+=STEP
		n+=1
		var lost:=was-life(foe)
		if way>0. and target_=="along":
			away+=lost
			n_away+=1
		elif way<0. and target_=="along":
			toward+=lost
			n_toward+=1
		var gap:float=me.body.position.distance_to(foe.body.position) if kind!="house" else me.m.p.distance_to(sim.fight.edge(foe,me.m.p))
		fall+=me.body.falloff(gap)
		var fired:bool=me.c.shots>shots or me.c.firing
		if fired:
			pours+=1
			if first<0.: first=t
		elif not me.c.pause:
			var v:Vector3=foe.body.position-me.body.position
			var off:=absf(wrapf(atan2(-v.x,-v.z)-me.body.rotation.y-me.body.turret.rotation.y,-PI,PI))
			if off>.05: aim_silent+=1
	var out:={"dps":(hp-life(foe))/RUN,"pours":100.*pours/n,"shots":me.c.shots-began,"first":first,"aim":100.*aim_silent/n,"self_":(own-me.body.hp)/RUN,"fall":fall/n,"order":order}
	if target_=="along":
		out["away"]=away/maxf(1.,n_away)/STEP
		out["toward"]=toward/maxf(1.,n_toward)/STEP
	if friend_: out["friend_hp"]=friend_hp-friend_.body.hp
	if shooter=="turn": out["turned"]=rad_to_deg(turned)
	await close()
	return out

# The mark dies; a second one stands 110 degrees to the side. Seconds from its death to the first damage on the second.
func switching(gun:String,level:int,d:float):
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(d*.5,0)
	var me=tank(0,from,gun,"hornet",level)
	var one=tank(1,from+Vector2(d,0),"smoky","hornet",level)
	var two=tank(1,from+Vector2(d,0).rotated(deg_to_rad(110.)),"smoky","hornet",level)
	issue([me],{"type":"hold"})
	issue([one],{"type":"hold"},false,1)
	issue([two],{"type":"hold"},false,1)
	var t:=0.
	var dead:=-1.
	var hit:=-1.
	var hp:float=two.body.hp
	while t<14.:
		one.body.cooldown=1e9
		two.body.cooldown=1e9
		if dead<0. and t>=5.:
			sim.fight.damage(one.body,1e9,null)
			dead=t
			hp=two.body.hp
		sim.step(STEP)
		t+=STEP
		if dead>=0. and hit<0. and two.body.hp<hp: hit=t-dead
	var turn:float=deg_to_rad(110.)/me.body.gun.turret_turn_speed
	print("  switch %s M%d at %d m: second mark first hit %.2f s after the first died (turret turn alone %.2f s)"%[gun,level,int(d),hit,turn])
	ok("%s M%d switches to the second mark"%[gun,level],hit>=0.,"%.2f s"%hit)
	await close()

# ---------- «Плато»: up and down the floors ----------
func slopes():
	open("bare")
	var pairs:=find_pairs()
	await close()
	if pairs.is_empty():
		ok("pairs of places on two floors found",false)
		return
	print("  slope: gun | d | flat dps | down dps (share, rule 115%) | up dps (share, rule 85%) | angle deg | limit 26")
	for gun in ["smoky","railgun","thunder","twins","ricochet","shotgun","vulcan","flamethrower","freeze","isida"]:
		if not want(gun): continue
		var reach:=range_of(gun)
		for key in pairs:
			var pr:Array=pairs[key]
			var d:float=pr[0].distance_to(pr[1])
			if d>reach-.5: continue
			var flat=await at_places(gun,arena,arena+Vector2(d,0))
			var down=await at_places(gun,pr[0],pr[1])
			var up=await at_places(gun,pr[1],pr[0])
			print("  %s | %.1f | %.1f | %.1f (%.0f%%) | %.1f (%.0f%%) | %.0f | floors %s"%[gun,d,flat.dps,down.dps,100.*down.dps/maxf(flat.dps,.01),up.dps,100.*up.dps/maxf(flat.dps,.01),down.angle,key])

# pr[0] higher than pr[1]. Keys say the gap and the height difference.
func find_pairs()->Dictionary:
	var map=world.map
	var out:={}
	var best_flat:=-INF
	for x in range(-72,73,2):
		for z in range(-72,73,2):
			var p:=Vector2(x,z)
			var room:=INF
			for dx in range(-12,13,4):
				room=minf(room,sim.field.space(p+Vector2(dx,0)) if absf(map.height_at(p+Vector2(dx,0))-map.height_at(p))<.3 else 0.)
			if room>best_flat:
				best_flat=room
				arena=p
	for want_d in [7.,12.,18.]:
		for x in range(-72,73,2):
			if out.has(str(int(want_d))): break
			for z in range(-72,73,2):
				var p:=Vector2(x,z)
				if sim.field.space(p)<2.: continue
				var hit:=false
				for a in 16:
					var q:Vector2=p+Vector2(want_d,0).rotated(TAU*a/16.)
					if sim.field.space(q)<2.: continue
					var rise:float=map.ground(p)-map.ground(q)
					if rise<3. or rise>9.: continue
					var from_:=Vector3(p.x,map.height_at(p)+3.,p.y)
					var to_:=Vector3(q.x,map.height_at(q)+1.5,q.y)
					if sim.field.blocked(from_,to_).is_finite() or sim.field.blocked(Vector3(q.x,map.height_at(q)+3.,q.y),Vector3(p.x,map.height_at(p)+1.5,p.y)).is_finite(): continue
					out[str(int(want_d))]=[p,q]
					hit=true
					break
				if hit: break
	print("  arena ",arena," pairs ",out)
	return out

func at_places(gun:String,a:Vector2,b:Vector2)->Dictionary:
	open("bare")
	sim.drones.on=false
	var me=tank(0,a,gun,"hornet",3)
	var foe=tank(1,b,"smoky","hornet",3)
	# a friend beside the one below, so that the high ground is seen (auto/fight.gd spotted)
	var spy=null
	if world.map.height_at(b)>world.map.height_at(a)+1.: spy=tank(0,b+Vector2(0,4),"smoky","hornet",0)
	issue([me],{"type":"hold"})
	issue([foe],{"type":"hold"},false,1)
	if spy: issue([spy],{"type":"hold"})
	var t:=0.
	var hp:float=foe.body.hp
	while t<RUN:
		foe.body.cooldown=1e9
		if spy: spy.body.cooldown=1e9
		sim.step(STEP)
		t+=STEP
	var v:Vector3=foe.body.position-me.body.position
	var out:={"dps":(hp-foe.body.hp)/RUN,"angle":rad_to_deg(atan2(absf(v.y),Vector2(v.x,v.z).length()))}
	if out.dps<=0.:
		var f=sim.fight
		print("    why no damage %s from %.1f m up to %.1f m up: seen %s, target is the foe %s, clear %s, line blocked %s, friend above %s"%[gun,me.body.position.y,foe.body.position.y,f.spotted(me.c,foe.c),me.c.foe==foe.body,me.c.clear,f.field.blocked(f.eye(me.body),f.body(foe.body)).is_finite(),"none" if spy==null else "%.1f m up, %.1f m from the mark"%[spy.body.position.y,spy.m.p.distance_to(foe.m.p)]])
	await close()
	return out

# ---------- what reading the code has found (Dot, P20): who is picked, and where one stands ----------
func finds():
	for gun in ["smoky","railgun","twins","vulcan"]:
		var open_:float=await fourth(gun,false)
		var shut:float=await fourth(gun,true)
		print("  fourth-target %s: open one of four alone in sight: damage/s %.1f without the three, %.1f with three nearer ones behind a wall"%[gun,open_,shut])
		ok("%s shoots the fourth enemy when the three nearer are behind a wall"%gun,open_<=0. or shut>=open_*.5,"%.1f -> %.1f"%[open_,shut])
	var reach:=range_of("twins")
	for mark in ["railgun","smoky"]:
		for kind in ["idle","attack_move","attack","hold"]:
			var q:Dictionary=await approach("twins",mark,reach+1.,kind)
			print("  twins against %s, %.0f m (range %.0f), order %s: first hit %.2f s, distance at the end %.1f, damage/s %.1f"%[mark,reach+1.,reach,kind,q.first,q.gap,q.dps])
			if kind!="hold": ok("twins close in on a %s just out of range, order %s"%[mark,kind],q.first>=0.,"gap %.1f"%q.gap)

func fourth(gun:String,walled:bool)->float:
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(6,0)
	var me=tank(0,from,gun,"hornet",3)
	var field=sim.fight.field
	var kept:PackedFloat32Array=field.cover.duplicate()
	var others:=[]
	if walled:
		wall(field,Rect2(from+Vector2(3.5,-3.5),Vector2(1.5,7)))
		for at in [Vector2(7,-1.5),Vector2(7.5,0),Vector2(7,1.5)]:
			others.append(tank(1,from+at,"smoky","hornet",3))
	var far=tank(1,from+Vector2(0,10),"smoky","hornet",3)
	issue([me],{"type":"hold"})
	issue(others+[far],{"type":"hold"},false,1)
	var hp:float=far.body.hp
	var t:=0.
	while t<RUN:
		far.body.cooldown=1e9
		for o in others: o.body.cooldown=1e9
		sim.step(STEP)
		t+=STEP
	var out:float=(hp-far.body.hp)/RUN
	field.cover=kept
	await close()
	return out

func approach(gun:String,mark:String,d:float,order:String)->Dictionary:
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(d*.5,0)
	var me=tank(0,from,gun,"hornet",3)
	var foe=tank(1,from+Vector2(d,0),mark,"hornet",3)
	if order=="hold": issue([me],{"type":"hold"})
	elif order=="attack": issue([me],{"type":"attack","target":foe})
	elif order=="attack_move": issue([me],{"type":"attack_move","point":from+Vector2(d+14.,0)})
	issue([foe],{"type":"hold"},false,1)
	var hp:float=foe.body.hp
	var t:=0.
	var first:=-1.
	while t<RUN:
		foe.body.cooldown=1e9
		sim.step(STEP)
		t+=STEP
		if first<0. and foe.body.hp<hp: first=t
	var out:={"first":first,"gap":me.m.p.distance_to(foe.m.p),"dps":(hp-foe.body.hp)/RUN}
	await close()
	return out

# ---------- a house close by, and the second mark of the shotgun ----------
func close_house():
	for gun in ["flamethrower","isida","twins","freeze","smoky","shotgun"]:
		for gap in [1.,2.,3.,4.,6.]:
			open("bare")
			if arena==Vector2.ZERO: find_arena()
			sim.drones.on=false
			var foe=put(1,"powerplant",works.build.cell_of(arena),0.)
			foe.full=100000.
			foe.hp_left=100000.
			var from:Vector2=foe.at-Vector2(foe.half+gap,0)
			var me=tank(0,from,gun,"hornet",3)
			issue([me],{"type":"hold"})
			var hp:float=foe.hp_left
			var t:=0.
			while t<6.:
				sim.step(STEP)
				t+=STEP
			var t_=me.body
			var end:Vector3=sim.fight.aim_point(me.c,foe)
			var local:Vector3=t_.visual.global_basis.orthonormalized().inverse()*(end-t_.rule_pivot())
			var angle:=rad_to_deg(atan2(local.y-t_.muzzle_local.y*Tank.cfg.scale,Vector2(local.x,local.z).length()))
			ok("%s shoots a house it is pressed against, %.0f m gap asked"%[gun,gap],hp>foe.hp_left,"%.1f from the wall"%me.m.p.distance_to(sim.fight.edge(foe,me.m.p)))
			print("  close %s: wall %.1f m from the middle of the tank: damage/s %.1f, pitch asked %.0f deg (limit %.0f), aim point %.1f m ahead, seen %s, moved to %.1f"%[gun,me.m.p.distance_to(sim.fight.edge(foe,me.m.p)),(hp-foe.hp_left)/6.,angle,sim.fight.cfg.elevation,Vector2(local.x,local.z).length(),sim.fight.in_sight(me.c,foe),me.m.p.distance_to(from)])
			await close()

func switch_why():
	for gun in ["shotgun","smoky"]:
		open("bare")
		if arena==Vector2.ZERO: find_arena()
		sim.drones.on=false
		var d:=10.
		var from:Vector2=arena-Vector2(d*.5,0)
		var me=tank(0,from,gun,"hornet",0)
		var one=tank(1,from+Vector2(d,0),"smoky","hornet",0)
		var two=tank(1,from+Vector2(d,0).rotated(deg_to_rad(110.)),"smoky","hornet",0)
		issue([me],{"type":"hold"})
		issue([one],{"type":"hold"},false,1)
		issue([two],{"type":"hold"},false,1)
		var t:=0.
		var dead:=false
		var said:=0.
		while t<16.:
			one.body.cooldown=1e9
			two.body.cooldown=1e9
			if not dead and t>=5.:
				sim.fight.damage(one.body,1e9,null)
				dead=true
				said=t
			sim.step(STEP)
			t+=STEP
			if dead and t>=said:
				said+=1.
				var v:Vector3=two.body.position-me.body.position
				print("  switch %s t %.1f: target %s, clear %s, shots %d, turret off second %.2f rad, second hp %.0f, reload %.2f, state %s"%[gun,t,"second" if me.c.foe==two.body else ("none" if me.c.foe==null else "first/other"),me.c.clear,me.c.shots,wrapf(atan2(-v.x,-v.z)-me.body.rotation.y-me.body.turret.rotation.y,-PI,PI),two.body.hp,me.body.cooldown,me.c.state])
		await close()

# A worker under way (5 m/s, its top is 5.2) is shot by every gun that shoots a standing one (brief 454).
func walking():
	for gun in ["smoky","railgun","thunder","shotgun","twins","ricochet","vulcan"]:
		var reach:=range_of(gun)
		for d in [roundf(reach*.6),roundf(reach*.88)]:
			var still:Dictionary=await scene(gun,3,d,{"kind":"worker"})
			var going:Dictionary=await scene(gun,3,d,{"kind":"worker","target":"across","wide":minf(8.,d*.6)})
			var was:Dictionary=await scene(gun,3,d,{"kind":"worker","target":"across","wide":minf(8.,d*.6),"old":true})
			print("  walk %s M3 at %d m: damage/s standing %.1f, driving before 454 %.1f (%d shots), now %.1f (%d shots)"%[gun,int(d),still.dps,was.dps,was.shots,going.dps,going.shots])
			ok("%s hits a driving worker at %d m"%[gun,int(d)],still.dps<=0. or going.dps>=still.dps*.25,"%.1f of %.1f"%[going.dps,still.dps])

# The Shotgun is never silent for ever against a whole tank it can hit (454): more than one clip in 30 s whatever
# the order; with a nearer enemy behind a wall the last shell waits, but no longer than a reload; and a charge is
# left for a mark that drives up close.
func shotgun_saves():
	var reach:=range_of("shotgun")
	for level in [0,3]:
		for share in [.55,.75,.95]:
			var d:=snappedf(reach*share,.5)
			for order in ["hold","idle","attack","attack_move","threat behind a wall"]:
				var q:Dictionary=await far_shots(level,d,order)
				print("  shotgun M%d at %.1f m (range %.1f), %s, 30 s: %d shots, %.1f damage/s, longest silence %.1f s, shells left %d"%[level,d,reach,order,q.shots,q.dps,q.gap,q.shells])
				ok("shotgun M%d goes on shooting at %d%% of its range, %s"%[level,int(share*100),order],q.shots>=5,"%d shots"%q.shots)
		await coming(level,reach)

func far_shots(level:int,d:float,order:String)->Dictionary:
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var from:Vector2=arena-Vector2(d*.5,0)
	var me=tank(0,from,"shotgun","hornet",level)
	var foe=tank(1,from+Vector2(d,0),"smoky","hornet",level)
	foe.body.max_hp=100000.
	foe.body.hp=100000.
	var field=sim.fight.field
	var kept:PackedFloat32Array=field.cover.duplicate()
	var near_
	if order=="threat behind a wall":
		wall(field,Rect2(from+Vector2(-3,2),Vector2(6,1.5)))
		near_=tank(1,from+Vector2(0,6),"smoky","hornet",level)
		issue([near_],{"type":"hold"},false,1)
	if order=="attack": issue([me],{"type":"attack","target":foe})
	elif order=="attack_move": issue([me],{"type":"attack_move","point":from+Vector2(d+14.,0)})
	elif order!="idle": issue([me],{"type":"hold"})
	issue([foe],{"type":"hold"},false,1)
	var hp:float=foe.body.hp
	var t:=0.
	var last:=0.
	var gap:=0.
	var shots:int=0
	while t<30.:
		foe.body.cooldown=1e9
		if near_: near_.body.cooldown=1e9
		sim.step(STEP)
		t+=STEP
		if me.c.shots>shots:
			shots=me.c.shots
			gap=maxf(gap,t-last)
			last=t
	var out:={"shots":shots,"dps":(hp-foe.body.hp)/30.,"gap":maxf(gap,30.-last),"shells":me.body.shells}
	field.cover=kept
	await close()
	return out

# The mark drives up from far off to point blank: shells in the drum when it gets within half the range.
func coming(level:int,reach:float):
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	sim.drones.on=false
	var d:=snappedf(reach*.95,.5)
	var from:Vector2=arena-Vector2(d*.5,0)
	var me=tank(0,from,"shotgun","hornet",level)
	var foe=tank(1,from+Vector2(d,0),"smoky","hornet",level)
	foe.body.max_hp=100000.
	foe.body.hp=100000.
	issue([me],{"type":"hold"})
	issue([foe],{"type":"move","point":from+Vector2(4,0)},false,1)
	var t:=0.
	var shells:=-1
	var close_:=-1.
	var hit:=-1.
	var hp:=0.
	while t<12.:
		foe.body.cooldown=1e9
		sim.step(STEP)
		t+=STEP
		if close_<0. and me.m.p.distance_to(foe.m.p)<=reach*.5:
			close_=t
			shells=me.body.shells
			hp=foe.body.hp
		if close_>=0. and hit<0. and foe.body.hp<hp: hit=t-close_
	print("  shotgun M%d: a mark driving up from %.1f m is within half the range after %.1f s, shells in the drum then %d, first hit %.2f s later"%[level,d,close_,shells,hit])
	ok("shotgun M%d keeps a charge for a mark that drives up close"%level,shells>=1,"%d shells"%shells)
	await close()
