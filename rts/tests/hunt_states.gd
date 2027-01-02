extends "res://rts/tests/economy_test.gd"
# Bug hunt "the rules promise one thing, the game does another", rules S, on the real simulation (sim.step).
#   godot --headless --path . --script rts/tests/hunt_states.gd -- hulls
#   godot --headless --path . --script rts/tests/hunt_states.gd -- states
# A single state or a list of them may be named: shield,heal,heat,reactor,turret,temper,upgrade,buffs
# Lines with two spaces: what | promised | got | OK or SUSPECT. Every scene is "bare": no drones, no bots, no faction
# traits; the laboratory and the workshop ask what they ask in a match (tech.free and late.free are switched off).
const RulesMode=preload("res://rts/rules_mode.gd")
const Rules=preload("res://rts/rules.gd")
const Traits=preload("res://rts/traits.gd")
const Feed=preload("res://rts/ui/feed.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const HULL_IDS=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
const STATES=["shield","heal","heat","reactor","turret","temper","upgrade","buffs"]
const LIMIT=570.          # seconds of real time, then the run is given up and says so
var runway:=Vector2.INF   # the start of a flat dry unpaved straight to the east, for the drives
var born:=0

# Real time is nearly up: nothing new is started (the simulation runs without frames, so a timer alone would not do).
func overdue()->bool: return Time.get_ticks_msec()-born>LIMIT*1000.

func go():
	born=Time.get_ticks_msec()
	RulesMode.use("s")
	print("  rules S load | no fault | ",Rules.fault()," | ","OK" if Rules.fault()=="" else "SUSPECT")
	await stage()
	var args=OS.get_cmdline_user_args()
	var what:String=args[0] if args.size()>0 and args[0]!="" else "hulls"
	var parts:Array=STATES if what=="states" else Array(what.split(","))
	for name in parts:
		if overdue():
			ok("out of time, not run: "+str(name),false)
			continue
		if not has_method("part_"+name):
			ok("there is a part "+name,false)
			continue
		var began=Time.get_ticks_msec()
		print("== ",name)
		await call("part_"+name)
		if is_instance_valid(s) and not s.is_queued_for_deletion(): await close()
		print("== ",name," done in ",snappedf((Time.get_ticks_msec()-began)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- the lines of the answer ----------
func line(what:String,promised:String,got:String,good:bool):
	print("  ",what," | ",promised," | ",got," | ","OK" if good else "SUSPECT")
	ok(what,good,"promised "+promised+", got "+got)
func val(what:String,want:float,got:float,tol:=.15):
	line(what,"%.2f"%want,"%.2f"%got,absf(got-want)<=maxf(absf(want)*tol,.02))

# ---------- the scene ----------
func setup():
	open("bare")
	if arena==Vector2.ZERO: find_arena()
	works.tech.free=false
	works.late.free=false
	for team in 2:
		rich(team,50000.,5000.)
		purse(team).gift=2000
		purse(team).tier=3
	if not runway.is_finite(): find_runway()

func find_runway():
	var map=world.map
	var water=sim.fleet.water
	for z in range(-60,61,2):
		for x in range(-60,31,2):
			var a=Vector2(x,z)
			if a.distance_to(arena)<30. or Vector2(x+15,z).distance_to(arena)<30.: continue
			# away from the headquarters: the parts put their buildings there
			if [a,a+Vector2(15,0),a+Vector2(30,0)].any(func(q): return q.distance_to(hq().at)<40. or q.distance_to(hq(1).at)<40.): continue
			var fine:=true
			var h:=0.
			for k in range(-4,31):
				var p=a+Vector2(k,0)
				if sim.field.space(p)<3. or (water!=null and (water.at(p) or water.paved(p))):
					fine=false
					break
				if k==-4: h=map.height_at(p)
				if k<=18 and absf(map.height_at(p)-h)>.05:
					fine=false
					break
			if fine:
				runway=a
				print("runway ",runway)
				return
	runway=arena+Vector2(-10,0)
	print("no clean runway found, the arena is used: ",runway)

func mk(team:int,p:Vector2,gun:String,hull:String,hm:=3,gm:=3,tough:=false):
	var u=sim.spawn_tank(team,[hull,gun,hm,gm],p,Vector2.RIGHT if team==0 else Vector2.LEFT)
	if tough:
		u.body.max_hp=100000.
		u.body.hp=100000.
		u.seen_hp=100000.
	return u
func mute(u): u.body.cooldown=1e9
func hold(u): issue([u],{"type":"hold"},false,u.team)
func stop(u): issue([u],{"type":"stop"},false,u.team)
func kill(u):
	u.body.alive=false
	u.body.hp=0.
func place_at(u,p:Vector2,dir:=Vector2.ZERO):
	u.m.halt()
	u.m.p=p
	u.m.v=Vector2.ZERO
	u.m.anchor=p
	u.m.stake=p
	u.m.ahead=Vector2.INF
	u.anchor=p
	if dir!=Vector2.ZERO: u.m.dir=dir
	u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
	u.body.rotation=Vector3(0,atan2(-u.m.dir.x,-u.m.dir.y),0)
	u.body.speed=0.
	u.body.drift=Vector3.ZERO
	u.body.ordered=false

# A finished building of side 0 by the rules of the ground, near `near` or the headquarters.
func up(type:String,near=null):
	var c:Vector2i=cell(type,0,near)
	if c==Vector2i(-999,-999):
		line("a place for the "+type,"there is one","none",false)
		return null
	return put(0,type,c)

# ---------- measuring ----------
# Drives east along the runway as long as it takes: before the ground ends the tank is set 10 m back at the same speed.
# held: a heat kept on it all the way (-1 frozen through).
func drive_top(u,promised:float,held:=0.)->Dictionary:
	stop(u)
	place_at(u,runway,Vector2.RIGHT)
	u.m.lane=0.
	issue([u],{"type":"move","point":runway+Vector2(30,0)},false,u.team)
	var t:=0.
	var began:=-1.
	var full:=-1.
	var top:=0.
	while t<16.:
		if held!=0.: u.body.heat=held
		sim.step(DT)
		t+=DT
		var v:float=u.m.v.length()
		if began<0. and v>.05: began=t-DT
		top=maxf(top,v)
		if full<0. and began>=0. and v>=promised*.995: full=t-began
		if full>=0. and t-began>full+1.: break
		if u.m.p.x>runway.x+12.:
			u.m.p.x-=10.
			u.m.anchor.x-=10.
			u.body.position.x-=10.
			u.m.ahead=Vector2.INF
	stop(u)
	if held!=0.: u.body.heat=0.
	return {"top":top,"run":full}

# The fastest the hull turns when sent to a point behind it, radians a second.
func drive_turn(u)->float:
	stop(u)
	run(1.5)
	place_at(u,runway+Vector2(14,0),Vector2.RIGHT)
	issue([u],{"type":"move","point":runway+Vector2(1,0)},false,u.team)
	var most:=0.
	var was:Vector2=u.m.dir
	var t:=0.
	while t<3.:
		sim.step(DT)
		t+=DT
		most=maxf(most,absf(was.angle_to(u.m.dir))/DT)
		was=u.m.dir
	stop(u)
	return most

# The fastest the turret turns to somebody who appears behind it.
func turret_speed(u,held:=0.)->float:
	var back:Vector2=u.pos()-u.m.dir*7.
	var d=mk(1-u.team,back,"smoky","wasp",0,0,true)
	mute(d)
	hold(d)
	var most:=0.
	var t:=0.
	while t<3.:
		if held!=0.: u.body.heat=held
		sim.step(DT)
		t+=DT
		most=maxf(most,absf(u.body.turret_rate))
	if held!=0.: u.body.heat=0.
	kill(d)
	run(6.)
	return most

# The numbers a temporary state may touch.
func snap(u)->Dictionary:
	var t=u.body
	return {"max_hp":t.max_hp,"damage":t.damage,"mobility":t.mobility(),"heat":t.heat,"top":u.m.top,"turn":u.m.turn,
		"h_top":float(t.h.maxSpeed),"h_turn":float(t.h.maxTurnSpeed),"accel":float(t.h.acceleration),"turn_accel":float(t.h.turnAcceleration),
		"gun_turn":float(t.gun.turret_turn_speed),"reload":float(t.gun.get("reload",0.)),"range":t.weapon_range,
		"quench":t.quench,"thaw":t.thaw,"brittle":u.c.brittle,"soot":u.c.soot,"steady":t.steady,"firm":t.firm}
func differs(a:Dictionary,b:Dictionary,skip:Array=[])->String:
	var out=PackedStringArray()
	for k in a:
		if k in skip: continue
		if absf(float(a[k])-float(b[k]))>.0005: out.append("%s %s -> %s"%[k,str(a[k]),str(b[k])])
	return ", ".join(out)
func clean(what:String,before:Dictionary,u,skip:Array=[]):
	var d:=differs(before,snap(u),skip)
	line(what+": nothing left on the tank","same numbers",d if d!="" else "same numbers",d=="")

# Keeps the store of a stream gun full, so that only the state under test is measured.
func refill(_dt:float,list:Array):
	for u in list:
		if not is_instance_valid(u.body): continue
		u.body.reserve=1.
		u.body.empty_lock=false

# ====================================================================== hulls
func part_hulls():
	for m in 4:
		var hp_of={}
		var top_of={}
		for hull in HULL_IDS:
			if overdue():
				ok("out of time, hulls not checked from M%d"%m,false)
				return
			setup()
			var u=mk(0,runway,"smoky",hull,m,m)
			var card:Dictionary=Feed.facts(hull,"smoky",m,m).values
			var wiki:float=float(Traits.rule("hull_hp").by_m[hull][m])
			var drive:Dictionary=Tank.cfg.hulls[hull][str(m)]
			var tag:="%s M%d"%[hull,m]
			val(tag+" health: card vs spawned tank",float(card.hp),u.body.max_hp,.001)
			val(tag+" health: table of rules.json hull_hp vs spawned tank",wiki,u.body.hp,.001)
			var got:=drive_top(u,float(card.speed))
			val(tag+" top speed m/s: card vs driven",float(card.speed),float(got.top))
			val(tag+" seconds to full speed: card vs driven",float(card.run),float(got.run))
			var turned:=drive_turn(u)
			val(tag+" turn rad/s (not shown, physics.json) vs driven",float(drive.maxTurnSpeed),turned)
			hp_of[hull]=u.body.max_hp
			top_of[hull]=float(got.top)
			await close()
		# what the hint of a hull says (ui/feed.gd ROLES)
		var fast=HULL_IDS.filter(func(h): return h!="wasp" and top_of[h]>=top_of.wasp)
		var frail=HULL_IDS.filter(func(h): return h!="wasp" and hp_of[h]<=hp_of.wasp)
		var tough=HULL_IDS.filter(func(h): return h!="mammoth" and hp_of[h]>=hp_of.mammoth)
		var slow=HULL_IDS.filter(func(h): return h!="mammoth" and top_of[h]<=top_of.mammoth)
		line("M%d wasp is the fastest and the most fragile"%m,"nobody faster or weaker","faster %s weaker %s"%[str(fast),str(frail)],fast.is_empty() and frail.is_empty())
		line("M%d mammoth is the toughest and the slowest"%m,"nobody tougher or slower","tougher %s slower %s"%[str(tough),str(slow)],tough.is_empty() and slow.is_empty())

# ====================================================================== shield generator
func ward(gen,list:Array)->Dictionary: return issue([gen],{"type":"ward","targets":list})
func part_shield():
	setup()
	var cfg:Dictionary=Traits.rule("late").shield
	var gen=up("shield")
	var gen2=up("shield")
	if gen==null or gen2==null: return
	var w=works.late.ward
	var tanks=[]
	for i in 4: tanks.append(mk(0,arena+Vector2(-9+i*6,0),"smoky","hunter"))
	var before:=snap(tanks[0])
	var many:int=3 if bool(cfg.get("three_targets",false)) else int(cfg.tanks)
	var card:Dictionary=w.view(gen)
	val("shield: card says so many tanks",many,float(card.tanks),0.)
	var r:=ward(gen,tanks)
	var given:float=sim.clock
	val("shield: tanks covered by one charge",float(card.tanks),r.done.size(),0.)
	if r.done.size()<2:
		line("shield: given at all","done",str(r.reason),false)
		return
	var a=r.done[0]
	var b=r.done[1]
	val("shield: strength on a tank, as the card says",float(card.strength),w.on[a.c].full,0.)
	var hp:float=a.body.hp
	sim.fight.damage(a.body,150.,null)
	val("shield: 150 of harm, hull loses",0.,hp-a.body.hp,0.)
	sim.fight.damage(a.body,100.,null)
	val("shield: 100 more, only what is over 200 reaches the hull",50.,hp-a.body.hp,.01)
	line("shield: used up is gone","no entry",str(w.on.has(a.c)),not w.on.has(a.c))
	# a second generator over the first
	var left:float=w.on[b.c].left
	var r2:=ward(gen2,[b])
	line("shield: second generator on a shielded tank","refused, its charge kept","done %d, rest %.0f, %s"%[r2.done.size(),gen2.job.get("rest",0.),r2.reason],r2.done.is_empty() and gen2.job.get("rest",0.)<=0.)
	val("shield: two generators do not stack",left,w.on[b.c].left,0.)
	place_at(b,b.pos()+Vector2(0,30))
	run(2.)
	line("shield: tank drives far from the generator","keeps it (given to named tanks, no radius)","kept %s"%str(w.on.has(b.c)),w.on.has(b.c))
	var r3:=ward(gen2,[a,b])
	line("shield: a used up one may be given a new one, the other is left","done 1","done %d"%r3.done.size(),r3.done.size()==1 and r3.done[0]==a)
	# the pause of the generator
	var no:String=w.can(0,[gen])
	line("shield: the generator gathers strength","refused",no,no!="")
	purse().reserve("hunt",1000000)
	var dark:String=w.can(0,[])
	purse().release("hunt")
	line("shield: without energy the generator stands","refused",dark,dark.begins_with("Нет энергии"))
	run(80.,func(): return w.can(0,[gen])=="")
	val("shield: seconds till the generator is ready again",float(cfg.pause),sim.clock-given)
	# the generator is destroyed
	sim.hurt(gen,1e6)
	run(1.)
	line("shield: generator destroyed, shields given stay","stay till their time","kept %s"%str(w.on.has(b.c)),w.on.has(b.c))
	var dead_crew=a.c
	kill(a)
	run(1.)
	line("shield: a dead tank leaves no entry","none",str(w.on.has(dead_crew)),not w.on.has(dead_crew))
	run(100.,func(): return not w.on.has(b.c))
	val("shield: seconds it holds",float(cfg.life),sim.clock-given)
	hp=b.body.hp
	sim.fight.damage(b.body,10.,null)
	val("shield: after its time harm reaches the hull in full",10.,hp-b.body.hp,.01)
	clean("shield over",before,b)
	# the pairs of the generator
	for pair in [["shield_wide","tanks"],["shield_hard","strength"]]:
		gen2.job.fit=pair[0]
		run(90.,func(): return w.can(0,[gen2])=="")
		run(100.,func(): return w.on.is_empty())
		var fresh=[]
		for i in 5: fresh.append(mk(0,arena+Vector2(-12+i*6,6),"smoky","hunter"))
		var q:Dictionary=w.view(gen2)
		var got:=ward(gen2,fresh)
		if pair[1]=="tanks": val("shield wide: one tank more",many+1,got.done.size(),0.)
		else: val("shield hard: 20 % stronger",float(cfg.strength)*1.2,w.on[got.done[0].c].full if got.done else 0.,.01)
		line("shield %s: card agrees with what is given"%pair[0],"%d x %d"%[q.tanks,q.strength],"%d x %d"%[got.done.size(),roundi(w.on[got.done[0].c].full) if got.done else 0],got.done.size()==q.tanks)
		for u in fresh: kill(u)
		run(6.)

# ====================================================================== Isida
func part_heal():
	setup()
	var p:Vector2=arena+Vector2(-4,0)
	var rate:float=float(Tank.rules.types.isida.levels[3].heal_per_sec)
	var med=mk(0,p,"isida","hornet")
	var pat=mk(0,p+Vector2(6,0),"smoky","mammoth")
	mute(pat)
	hold(med)
	hold(pat)
	var before:=snap(pat)
	pat.body.hp=pat.body.max_hp*.3
	var low:float=pat.body.hp
	run(6.,func(): return pat.body.hp>low+.01)
	var h0:float=pat.body.hp
	var d:=run(4.)
	val("isida: health a second on a mate (guns.json M3)",rate,(pat.body.hp-h0)/d)
	run(25.,func(): return pat.body.hp>=pat.body.max_hp-.001)
	line("isida: mends to full","full","%.0f of %.0f"%[pat.body.hp,pat.body.max_hp],pat.body.hp>=pat.body.max_hp-.001)
	run(12.)
	line("isida: after the mate is full the beam is off and the store is full","off, 1.00","firing %s, store %.2f"%[str(med.c.firing),med.body.reserve],not med.c.firing and med.body.reserve>.99)
	run(3.)
	line("isida: a full mate is left alone","off","firing %s, store %.2f"%[str(med.c.firing),med.body.reserve],not med.c.firing and med.body.reserve>.99)
	# burning
	pat.body.hp=pat.body.max_hp*.5
	pat.body.heat=1.
	pat.body.burn_rate=31.2
	pat.body.source_id=0
	d=run(8.,func(): return pat.body.heat<=0.)
	line("isida: puts a fire out faster than it dies by itself (4.0 s)","< 4.0 s","%.2f s"%d,d<4. and pat.body.heat<=0.)
	run(25.,func(): return pat.body.hp>=pat.body.max_hp-.001)
	run(3.)
	line("isida: the mended burnt tank stays full","full","%.0f, heat %.2f"%[pat.body.hp,pat.body.heat],pat.body.hp>=pat.body.max_hp-.001 and pat.body.heat==0.)
	clean("fire put out by isida",before,pat)
	run(12.)
	# frozen, health full
	pat.body.heat=-1.
	d=run(8.,func(): return pat.body.heat>=0.)
	line("isida: thaws a frozen full mate faster than by itself (4.0 s)","< 4.0 s","%.2f s"%d,d<4. and pat.body.heat>=0.)
	run(3.)
	clean("ice taken off by isida",before,pat)
	line("isida: after the thaw the beam is off","off",str(med.c.firing),not med.c.firing)
	run(12.)
	# interrupted: the mate goes away
	pat.body.hp=pat.body.max_hp*.3
	low=pat.body.hp
	run(6.,func(): return pat.body.hp>low+20.)
	var near:Vector2=pat.pos()
	place_at(pat,near+Vector2(0,30))
	run(.5)
	h0=pat.body.hp
	run(3.)
	val("isida: a mate gone out of reach is not mended",0.,pat.body.hp-h0,0.)
	run(10.)
	line("isida: interrupted, the beam is off and the store fills up","off, 1.00","firing %s, store %.2f, still remembers the mate %s"%[str(med.c.firing),med.body.reserve,str(med.c.friend!=null)],not med.c.firing and med.body.reserve>.99)
	# interrupted: the healer dies
	place_at(pat,near)
	low=pat.body.hp
	run(6.,func(): return pat.body.hp>low+20.)
	kill(med)
	run(.5)
	h0=pat.body.hp
	run(3.)
	val("isida dies while mending: the mending stops",0.,pat.body.hp-h0,0.)
	kill(pat)
	run(7.)
	# a worker
	var medic=mk(0,p,"isida","hornet")
	hold(medic)
	var h=harvester(p+Vector2(5,0))
	h.job.auto=false
	h.hp_left=h.full*.2
	var was:float=h.hp_left
	run(6.,func(): return h.hp_left>was+.01)
	var a0:float=h.hp_left
	d=run(1.)
	val("isida: health a second on a harvester",rate,(h.hp_left-a0)/d)
	run(20.,func(): return h.hp_left>=h.full-.001)
	run(3.)
	line("isida: a mended worker is let go","full, beam off","%.0f of %.0f, firing %s"%[h.hp_left,h.full,str(medic.c.firing)],h.hp_left>=h.full-.001 and not medic.c.firing)
	sim.hurt(h,1e6)
	kill(medic)
	run(7.)
	# mends itself from the harm it does
	for half in ["","isida_vampire"]:
		if half!="": works.tech.learn(0,half)
		var me=mk(0,p,"isida","hornet")
		var foe=mk(1,p+Vector2(6,0),"smoky","hunter",3,3,true)
		mute(foe)
		hold(me)
		hold(foe)
		me.body.hp=me.body.max_hp*.1
		run(6.,func(): return foe.body.hp<100000.-1.,refill.bind([me]))
		var m0:float=me.body.hp
		var f0:float=foe.body.hp
		run(2.,Callable(),refill.bind([me]))
		var harm:float=f0-foe.body.hp
		var share:float=.8 if half!="" else float(Tank.rules.types.isida.levels[3].self_heal_pct)/100.
		val("isida %s: mends itself by this share of the harm done"%(half if half!="" else "plain"),share,(me.body.hp-m0)/maxf(.001,harm))
		kill(me)
		kill(foe)
		run(7.)

# ====================================================================== freeze and fire
func source(team_target,at:Vector2,gun:String):
	var u=mk(0,at,gun,"wasp")
	hold(u)
	return u
func part_heat():
	setup()
	var spot:Vector2=arena+Vector2(2,0)
	var v=mk(1,spot,"smoky","hunter",3,3,true)
	mute(v)
	var card:Dictionary=Feed.facts("hunter","smoky",3,3).values
	var top0:float=drive_top(v,float(card.speed)).top
	place_at(v,spot,Vector2.LEFT)
	hold(v)
	var ts0:=turret_speed(v)
	var base:=snap(v)
	var decay:float=float(Tank.rules.decay)
	var slow:float=float(Tank.rules.min_speed)
	# frozen: what it slows
	var frozen_top:float=drive_top(v,float(card.speed),-1.).top
	val("freeze: top speed of a frozen tank (guns.json min_speed)",top0*slow,frozen_top)
	place_at(v,spot,Vector2.LEFT)
	hold(v)
	run(3.)
	val("freeze: turret of a frozen tank",ts0*slow,turret_speed(v,-1.))
	v.body.heat=0.
	run(1.)
	# a real Freeze
	var f=source(v,spot+Vector2(-6,0),"freeze")
	var t:=run(10.,func(): return v.body.heat<=-.99,refill.bind([f]))
	line("freeze: the gun freezes through","heat -1 within 10 s","heat %.2f in %.2f s"%[v.body.heat,t],v.body.heat<=-.99)
	var h0:float=v.body.heat
	kill(f)
	t=run(20.,func(): return v.body.heat>=0.)
	val("freeze: seconds to thaw after the gun is gone",-h0/decay,t)
	run(5.)
	clean("thawed",base,v)
	val("thawed: top speed as before",top0,float(drive_top(v,float(card.speed)).top),.05)
	place_at(v,spot,Vector2.LEFT)
	hold(v)
	val("thawed: turret speed as before",ts0,turret_speed(v),.05)
	# fire
	var b=source(v,spot+Vector2(-6,0),"flamethrower")
	t=run(10.,func(): return v.body.heat>=.99,refill.bind([b]))
	line("fire: the gun sets fully alight","heat 1 within 10 s","heat %.2f in %.2f s"%[v.body.heat,t],v.body.heat>=.99)
	h0=v.body.heat
	var rate:float=v.body.burn_rate
	val("fire: burn damage a second (guns.json M3)",float(Tank.rules.types.flamethrower.levels[3].burn_damage_per_sec),rate,.01)
	kill(b)
	var hp:float=v.body.hp
	t=run(20.,func(): return v.body.heat<=0.)
	val("fire: seconds it burns after the source died",h0/decay,t)
	val("fire: harm after the source died",rate*h0*h0/(2.*decay),hp-v.body.hp)
	hp=v.body.hp
	run(4.)
	val("fire out: no more harm",0.,hp-v.body.hp,0.)
	clean("fire out",base,v)
	# two fires
	var b1=source(v,spot+Vector2(-6,0),"flamethrower")
	var b2=source(v,spot+Vector2(-2,6),"flamethrower")
	run(5.,Callable(),refill.bind([b1,b2]))
	line("two fires: heat does not add over 1","<= 1.00","%.2f"%v.body.heat,v.body.heat<=1.0001)
	kill(b1)
	run(1.5,Callable(),refill.bind([b2]))
	line("two fires, one source dies: still burning by the other","heat > 0.8","%.2f"%v.body.heat,v.body.heat>.8)
	kill(b2)
	t=run(20.,func(): return v.body.heat<=0.)
	val("two fires: seconds to go out after both died",1./decay,t,.25)
	run(5.)
	clean("two fires out",base,v)
	# ice then fire
	var f2=source(v,spot+Vector2(-6,0),"freeze")
	run(4.,Callable(),refill.bind([f2]))
	var b3=source(v,spot+Vector2(-2,6),"flamethrower")
	run(3.,Callable(),refill.bind([f2,b3]))
	kill(f2)
	kill(b3)
	run(8.)
	clean("ice and fire together, both gone",base,v)
	# soot
	works.tech.learn(0,"flamethrower_soot")
	var b4=source(v,spot+Vector2(-6,0),"flamethrower")
	run(3.,Callable(),refill.bind([b4]))
	line("soot: on while it burns","soot",str(v.c.soot),v.c.soot)
	kill(b4)
	run(8.)
	clean("soot off after the fire",base,v)
	# deep cold: thaws half as fast
	works.tech.learn(0,"freeze_deep")
	var f3=source(v,spot+Vector2(-6,0),"freeze")
	run(10.,func(): return v.body.heat<=-.99,refill.bind([f3]))
	h0=v.body.heat
	kill(f3)
	t=run(30.,func(): return v.body.heat>=0.)
	val("freeze deep: seconds to thaw (rate 50 % slower)",-h0/(decay*.5),t)
	run(5.)
	# thaw is only read while a tank is frozen, and the next cold writes it anew
	clean("deep cold over (thaw factor apart)",base,v,["thaw"])
	line("freeze deep: thaw factor left on the thawed tank (read only while frozen, harmless)","1.00","%.2f"%v.body.thaw,v.body.thaw==1.)
	v.body.thaw=1.
	# brittle
	works.tech.sides[0].half["freeze"]="freeze_brittle"
	works.tech.perks.dress_all(0,"freeze")
	var f4=source(v,spot+Vector2(-6,0),"freeze")
	run(10.,func(): return v.body.heat<=-.99,refill.bind([f4]))
	place_at(f4,spot+Vector2(-35,0))
	var cold:float=-v.body.heat
	hp=v.body.hp
	sim.fight.damage(v.body,100.,f4.c)
	val("freeze brittle: harm to a frozen tank from 100",100.*(1.+.2*cold),hp-v.body.hp,.03)
	run(8.)
	hp=v.body.hp
	sim.fight.damage(v.body,100.,f4.c)
	val("freeze brittle: harm after the thaw from 100",100.,hp-v.body.hp,.01)
	kill(f4)
	run(7.)
	# the spinning gun heats itself
	var g=mk(0,spot+Vector2(-9,0),"vulcan","hunter")
	hold(g)
	var most:=[0.]
	run(14.,Callable(),func(_dt): most[0]=maxf(most[0],g.body.heat))
	line("vulcan: overheats on a long burst","heat > 0","most %.2f"%most[0],most[0]>0.)
	place_at(v,spot+Vector2(35,0))
	t=run(20.,func(): return g.body.heat<=0.)
	run(3.)
	hp=g.body.hp
	run(3.)
	line("vulcan: cools down and stops harming itself","heat 0, burst 0, spin 0, no harm","heat %.2f burst %.2f spin %.2f harm %.1f"%[g.body.heat,g.body.burst,g.body.spin,hp-g.body.hp],g.body.heat==0. and g.body.burst<.01 and g.body.spin<.01 and hp-g.body.hp<.01)

# ====================================================================== reactor
func empty(f):
	while not f.job.queue.is_empty():
		if works.produce.cancel(f)!="": break
# How fast the factory really works: seconds of assembly done in a second.
func line_rate(f)->float:
	empty(f)
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	run(5.,func(): return f.job.phase=="make")
	run(.5)
	var a:float=f.job.left
	var d:=run(3.)
	var out:float=(a-f.job.left)/d
	empty(f)
	return out
func hq_rate()->float:
	var b=hq()
	empty(b)
	issue([b],{"type":"train","what":"harvester"})
	if b.job.queue.is_empty(): return -1.
	var a:float=b.job.queue[0].left
	var d:=run(3.)
	var out:float=(a-b.job.queue[0].left)/d
	empty(b)
	return out
func leftovers()->String:
	var out=PackedStringArray()
	for u in sim.units.values():
		if not u.building(): continue
		if u.job.has("boost"): out.append(u.kind+" boost")
		if not u.job.get("driven",{}).is_empty(): out.append(u.kind+" driven")
		if u.job.get("chill",0.)>0.: out.append(u.kind+" chill")
		if absf(works.tech.speed(u)-1.)>.001: out.append("%s speed %.2f"%[u.kind,works.tech.speed(u)])
	return ", ".join(out)
func part_reactor():
	setup()
	var cfg:Dictionary=Traits.rule("late").reactor
	var again:Dictionary=cfg.reusable
	var f=up("factory")
	if f==null: return
	var r=up("reactor",f.at)
	if r==null: return
	var drive=works.late.drive
	line("reactor: reaches the factory beside it","yes",str(f in drive.reached(r)),f in drive.reached(r))
	var near_hq:bool=hq() in drive.reached(r)
	if not near_hq: print("the headquarters is outside the reactor's radius: its lines are not about the reactor")
	val("reactor: factory rate before",1.,line_rate(f),.05)
	val("reactor: headquarters rate before",1.,hq_rate(),.05)
	var hp:float=f.hp_left
	var out:=issue([r],{"type":"ignite"})
	var lit:float=sim.clock
	line("reactor: ignites","done",out.reason if out.reason!="" else "done",out.done.size()==1)
	run(.5)
	val("reactor: factory rate while it burns",float(cfg.speed),line_rate(f),.05)
	val("reactor: headquarters rate while it burns",float(cfg.speed) if near_hq else 1.,hq_rate(),.05)
	var no:String=drive.can_ignite(r)
	line("reactor: not lit twice","refused",no,no!="")
	var sell:String=works.demolish(r)
	line("reactor: cannot be sold while it burns","refused",sell,sell!="" and r.alive)
	run(120.,func(): return not drive.burning(r))
	val("reactor: seconds it burns",float(cfg.time),sim.clock-lit)
	var ended:float=sim.clock
	val("reactor: factory rate in the penalty",float(again.chill_speed),line_rate(f),.05)
	val("reactor: headquarters rate in the penalty",float(again.chill_speed) if near_hq else 1.,hq_rate(),.05)
	run(40.,func(): return f.job.get("chill",0.)<=0.)
	val("reactor: seconds of the penalty",float(again.chill_seconds),sim.clock-ended)
	var cold:float=sim.clock
	var rest_:=leftovers()
	line("reactor: nothing left on the buildings","nothing",rest_ if rest_!="" else "nothing",rest_=="")
	val("reactor: factory rate after",1.,line_rate(f),.05)
	val("reactor: no blast, factory keeps its health",hp,f.hp_left,0.)
	run(200.,func(): return drive.can_ignite(r)=="")
	val("reactor: seconds of reload after the penalty",float(again.cooldown_seconds),sim.clock-cold)
	# the stronger pair, destroyed in the middle
	r.job.fit="reactor_strong"
	out=issue([r],{"type":"ignite"})
	lit=sim.clock
	run(.5)
	val("reactor strong: factory rate",1.55,line_rate(f),.05)
	run(6.)
	sim.hurt(r,1e9)
	var cut:float=sim.clock
	run(.5)
	line("reactor destroyed while burning: gone","gone",str(r.alive),not r.alive)
	val("reactor destroyed: factory rate right after",float(again.chill_speed),line_rate(f),.05)
	run(40.,func(): return f.job.get("chill",0.)<=0.)
	val("reactor destroyed: seconds of the penalty",float(again.chill_seconds),sim.clock-cut)
	rest_=leftovers()
	line("reactor destroyed: nothing left on the buildings","nothing",rest_ if rest_!="" else "nothing",rest_=="")
	val("reactor destroyed: no blast",hp,f.hp_left,0.)
	var r2=up("reactor",f.at)
	if r2==null: return
	var wait_:float=lit+float(cfg.time)+float(again.chill_seconds)+float(again.cooldown_seconds)-sim.clock
	val("reactor rebuilt: the whole reload of the lost one is still owed, s",wait_,drive.rest(0))
	# the longer pair
	run(300.,func(): return drive.can_ignite(r2)=="")
	r2.job.fit="reactor_long"
	out=issue([r2],{"type":"ignite"})
	lit=sim.clock
	run(200.,func(): return not drive.burning(r2))
	val("reactor long: seconds it burns",125.,sim.clock-lit)
	run(40.,func(): return f.job.get("chill",0.)<=0.)
	rest_=leftovers()
	line("reactor long: nothing left on the buildings","nothing",rest_ if rest_!="" else "nothing",rest_=="")

# ====================================================================== turret
# A direction from the turret along which a tank at `far` and 5 m to either side of it can be shot.
func aim_way(gun,far:float)->Vector2:
	for i in 24:
		var d:=Vector2.from_angle(i*TAU/24.)
		var fine:=true
		for side in [-5.,0.,5.]:
			var q:Vector2=gun.at+d*far+d.orthogonal()*side
			if sim.field.space(q)<2. or not sim.posts.clear(gun,q):
				fine=false
				break
		if fine: return d
	return Vector2.ZERO
func calm(gun):
	for k in ["turret_heat_used","turret_heat_fired","turret_heat_rest","cool","target"]: gun.job.erase(k)
# Seconds and sizes of the blows the tank takes. sway: centre and side vector of a drive to and fro at 5 m/s.
func volleys(u,seconds:float,sway:Array=[])->Array:
	var out=[]
	var t:=0.
	var at:=0.
	var way:=1.
	var hp:float=u.body.hp
	while t<seconds:
		mute(u)
		if sway:
			at+=way*5.*DT
			if absf(at)>=5.: way=-way
			var p:Vector2=sway[0]+sway[1]*at
			u.m.p=p
			u.m.stake=p
			u.anchor=p
			u.m.v=sway[1]*way*5.
			u.body.position=Vector3(p.x,world.map.height_at(p),p.y)
		sim.step(DT)
		t+=DT
		if u.body.hp<hp-.01: out.append([t,hp-u.body.hp])
		hp=u.body.hp
	return out
func part_turret():
	setup()
	var cfg:Dictionary=Traits.rule("turret")
	var gun=up("turret")
	if gun==null: return
	var way:=aim_way(gun,14.)
	if way==Vector2.ZERO:
		line("turret: a clear field of fire","there is one","none",false)
		return
	var spot:Vector2=gun.at+way*14.
	var e=mk(1,spot,"smoky","hunter",3,3,true)
	place_at(e,spot)
	hold(e)
	var list:=volleys(e,40.)
	line("turret: shoots a standing tank","shots","%d in 40 s"%list.size(),list.size()>3)
	if list.size()<4: return
	var gaps=[]
	var low:=1e9
	var high:=0.
	for i in list.size():
		low=minf(low,list[i][1])
		high=maxf(high,list[i][1])
		if i>0: gaps.append(list[i][0]-list[i-1][0])
	var hf:float=sim.height_damage(gun.at,spot)
	line("turret: harm of a shot (rules.json, x height)","%.1f..%.1f"%[cfg.damage[0]*hf,cfg.damage[1]*hf],"%.1f..%.1f"%[low,high],low>=float(cfg.damage[0])*hf-.01 and high<=float(cfg.damage[1])*hf+.01)
	gaps.sort()
	val("turret: seconds between shots (rules.json reload)",float(cfg.reload),gaps[gaps.size()/2])
	var heat:Dictionary=sim.econ.k4.turret_rule
	if heat.get("heat_on",false):
		var cool:float=float(heat.heat.cool)
		line("turret: rests after long fire (rules.json heat)","a gap of %.0f..%.0f s"%[cool,cool+float(cfg.reload)],"longest gap %.1f s"%gaps[-1],gaps[-1]>=cool*.85 and gaps[-1]<=(cool+float(cfg.reload))*1.15)
	else: val("turret: no rest in long fire, longest gap",float(cfg.reload),gaps[-1])
	calm(gun)
	var still:int=volleys(e,9.).size()
	calm(gun)
	var going:int=volleys(e,9.,[spot,way.orthogonal()]).size()
	line("turret: shoots a driving tank","about %d shots as at a standing one"%still,"%d"%going,going>=still-1 and going>0)
	place_at(e,gun.at+way*(float(cfg.range)+1.5))
	hold(e)
	calm(gun)
	val("turret: shots beyond its range",0.,volleys(e,6.).size(),0.)
	place_at(e,spot)
	hold(e)
	var no:String=works.upgrade(gun,"gun")
	line("turret: no upgrade under S","refused",no,no!="")
	purse().reserve("hunt",1000000)
	calm(gun)
	val("turret: shots without energy",0.,volleys(e,6.).size(),0.)
	purse().release("hunt")
	var back:=volleys(e,6.).size()
	line("turret: energy back, fires again","shots","%d"%back,back>0)
	# a turret at an outpost, and the outpost is lost
	var post=up("outpost",hq().at.move_toward(hq(1).at,70.))
	if post==null: return
	var far=up("turret",post.at)
	if far==null: return
	if far.at.distance_to(hq().at)<=float(sim.econ.s.turret_bases.radius):
		print("could not put a turret that belongs to the outpost alone: ",far.at.distance_to(hq().at)," m from the headquarters")
		return
	var way2:=aim_way(far,14.)
	if way2==Vector2.ZERO:
		print("no clear field of fire at the outpost turret")
		return
	var spot2:Vector2=far.at+way2*14.
	place_at(e,spot2)
	hold(e)
	var n:=volleys(e,6.).size()
	line("turret at an outpost: fires","shots","%d"%n,n>0)
	sim.hurt(post,1e9)
	run(1.)
	calm(far)
	n=volleys(e,8.).size()
	line("turret whose base (outpost) is lost: stops","0 shots","%d shots"%n,n==0)

# ====================================================================== the tempering factory
func roll(f,had:int):
	run(80.,func(): return of("tank").size()>had and f.job.queue.is_empty())
	var list=of("tank")
	return list[-1] if list.size()>had else null
func order(f,gun_mod:int)->Dictionary: return issue([f],{"type":"produce","hull":"wasp","gun":"smoky","hull_mod":0,"gun_mod":gun_mod})
func part_temper():
	setup()
	var f=up("factory")
	var lab=up("laboratory")
	var shop=up("workshop")
	if f==null or lab==null or shop==null: return
	var paid:Dictionary=sim.econ.k4.paid_mods
	var r:=issue([lab],{"type":"study","what":"factory_temper"})
	line("temper: can be studied","done",r.reason if r.reason!="" else "done",r.done.size()==1)
	run(90.,func(): return works.tech.known(0,"factory_temper"))
	r=issue([f],{"type":"refit"})
	line("temper: the factory is rebuilt","done",r.reason if r.reason!="" else "done",r.done.size()==1)
	var early:=order(f,0)
	run(40.,func(): return works.tech.fit(f)=="factory_temper")
	var u=roll(f,0)
	line("temper: a tank ordered during the rebuilding gets the gun at the gate","gun M1","M%d %s"%[u.body.turret_mod if u else -1,early.reason],u!=null and u.body.turret_mod==1)
	var m0:float=purse().minerals
	var e0:float=purse().elements
	var offer:Dictionary=works.produce.tank_offer(f,"wasp","smoky",0,0)
	val("temper: the button shows gun M",1.,float(offer.gun_mod),0.)
	r=order(f,0)
	val("temper: minerals of a new tank, no addition",purse().tank_price("wasp","smoky"),m0-purse().minerals,.001)
	val("temper: elements of a new tank, no addition",purse().tank_elements("wasp","smoky"),e0-purse().elements,0.)
	u=roll(f,of("tank").size())
	if u==null:
		line("temper: a tank comes out","tank",r.reason,false)
		return
	line("temper: new tank at once with gun M1, hull M0, once","M0 / M1","M%d / M%d"%[u.body.hull_mod,u.body.turret_mod],u.body.hull_mod==0 and u.body.turret_mod==1)
	val("temper: its damage is that of M1",(float(Tank.rules.types.smoky.levels[1].damage_min)+float(Tank.rules.types.smoky.levels[1].damage_max))*.5,u.body.damage,.001)
	val("temper: its health is that of hull M0",float(Traits.rule("hull_hp").by_m.wasp[0]),u.body.max_hp,.001)
	for stage in [1,2]: works.tech.learn(0,PaidMods.code("gun","smoky",stage))
	var step2:float=float(paid.new_steps[1])*(1.-float(paid.discount_pct[2][1])/100.)
	e0=purse().elements
	r=order(f,2)
	val("temper: gun M2 costs only the step from M1 to M2, E",step2,e0-purse().elements,.01)
	u=roll(f,of("tank").size())
	line("temper: ordered M2 comes as M2, not M3","M2","M%d %s"%[u.body.turret_mod if u else -1,r.reason],u!=null and u.body.turret_mod==2)
	m0=purse().minerals
	e0=purse().elements
	order(f,2)
	empty(f)
	line("temper: a cancelled order gives back what was paid","0 M, 0 E lost","%.2f M, %.2f E"%[m0-purse().minerals,e0-purse().elements],absf(m0-purse().minerals)<.01 and absf(e0-purse().elements)<.01)
	# gun M1 paid, then the factory is rebuilt while the tank is on the line
	var f2=up("factory")
	if f2==null: return
	e0=purse().elements
	r=order(f2,1)
	var asked:float=e0-purse().elements
	run(1.)
	var again:=issue([f2],{"type":"refit"})
	var had:int=of("tank").size()
	u=roll(f2,had)
	line("temper over a paid order: the tank comes with M1","M1","M%d %s%s"%[u.body.turret_mod if u else -1,r.reason,again.reason],u!=null and u.body.turret_mod==1)
	val("temper over a paid order: the paid M1 comes back, elements lost",0.,e0-purse().elements,0.)
	print("  temper over a paid order: was charged | M1 price | ",asked," E | OK")

# ====================================================================== upgrade of a ready tank
func price_step(n:int)->float:
	var paid:Dictionary=sim.econ.k4.paid_mods
	return float(paid.retrofit_steps[n-1])*(1.-float(paid.discount_pct[2][n-1])/100.)
# Hunter with "Manoeuvre" and hull +10 % health, Smoky with "Quick fire" and +10 % damage, from the tables.
func expect_kit(u,h:int,g:int,tag:String):
	var p:Dictionary=Tank.cfg.hulls.hunter[str(h)]
	var q:Dictionary=Tank.rules.types.smoky.levels[g]
	val(tag+": max health (table x 1.1)",float(Traits.rule("hull_hp").by_m.hunter[h])*1.1,u.body.max_hp,.001)
	val(tag+": damage (M table x 1.1)",(float(q.damage_min)+float(q.damage_max))*.5*1.1,u.body.damage,.001)
	val(tag+": reload ms (x 0.7)",1000.*float(q.reload)*.7,float(u.body.gun.reload),.001)
	val(tag+": top speed",float(p.maxSpeed),u.m.top,.001)
	val(tag+": turn rate (x 1.2)",float(p.maxTurnSpeed)*1.2,u.m.turn,.001)
	val(tag+": acceleration (x 1.2)",float(p.acceleration)*1.2,float(u.body.h.acceleration),.001)
	val(tag+": turret rad/s",deg_to_rad(float(q.turret_turn_speed)),float(u.body.gun.turret_turn_speed),.001)
func installing(u)->bool: return u.job.get("paid_install")!=null
func upgrade(u,part:String)->Dictionary: return issue([u],{"type":"upgrade","part":part},false,u.team)
func part_upgrade():
	setup()
	var shop=up("workshop")
	var gen=up("shield")
	if shop==null or gen==null: return
	var paid:Dictionary=sim.econ.k4.paid_mods
	for stage in [1,2,3]:
		for q in [["hull","hunter"],["gun","smoky"],["hull","wasp"]]: works.tech.learn(0,PaidMods.code(q[0],q[1],stage))
	for id in ["hunter_agile","hunter_plus_hp","smoky_reload","smoky_plus_damage","wasp_plus_speed"]:
		if works.tech.book.has(id): works.tech.learn(0,id)
		else: line("upgrade: study "+id,"in the book","missing",false)
	var spot:Vector2=arena+Vector2(-6,0)
	var u=mk(0,spot,"smoky","hunter",0,0)
	expect_kit(u,0,0,"fresh M0 with perks and percents")
	ward(gen,[u])
	var shield_left:float=works.late.ward.share(u)
	for q in [["hull",1,0,price_step(1),paid.install_seconds_one],["gun",1,1,price_step(1),paid.install_seconds_one],["hull",2,1,price_step(2),paid.install_seconds_one],["gun",2,2,price_step(2),paid.install_seconds_one],["both",3,3,2.*price_step(3),paid.install_seconds_both]]:
		var part:String=q[0]
		var hm:int=q[1]
		var gm:int=q[2]
		var tag:="upgrade %s to M%d/M%d"%[part,hm,gm]
		run(6.)
		u.body.hp=u.body.max_hp*.5
		u.seen_hp=u.body.hp
		var e0:float=purse().elements
		var m0:float=purse().minerals
		var r:=upgrade(u,part)
		if r.done.is_empty():
			line(tag+": accepted","done",str(r.reason),false)
			return
		val(tag+": elements charged",float(q[3]),e0-purse().elements,.01)
		var t:=run(15.,func(): return not installing(u))
		val(tag+": seconds to install",float(q[4]),t)
		line(tag+": levels","M%d/M%d"%[hm,gm],"M%d/M%d"%[u.body.hull_mod,u.body.turret_mod],u.body.hull_mod==hm and u.body.turret_mod==gm)
		val(tag+": minerals charged",0.,m0-purse().minerals,0.)
		val(tag+": share of health kept",.5,u.body.hp/u.body.max_hp,.01)
		expect_kit(u,hm,gm,tag)
		var twin=mk(0,spot+Vector2(0,8),"smoky","hunter",hm,gm)
		var d:=differs(snap(twin),snap(u))
		line(tag+": same numbers as a new tank of these M","same",d if d!="" else "same",d=="")
		line(tag+": no part of the model doubled","%d meshes"%twin.body.meshes.size(),"%d meshes"%u.body.meshes.size(),twin.body.meshes.size()==u.body.meshes.size())
		kill(twin)
		run(1.)
	val("upgrade: the generator's shield survived five installations",shield_left,works.late.ward.share(u),.001)
	var before:=snap(u)
	works.tech.perks.dress(u)
	works.tech.perks.dress(u)
	var twice:=differs(before,snap(u))
	line("upgrade: dressing with the halves again doubles nothing","same",twice if twice!="" else "same",twice=="")
	var top:float=float(Tank.cfg.hulls.hunter["3"].maxSpeed)
	val("upgraded M3 hunter: driven top speed",top,float(drive_top(u,top).top),.05)
	print("  factory card of hunter M3 + smoky M3 health with +10 %% studied | %.0f on the tank | %.0f on the card | %s"%[u.body.max_hp,Feed.facts("hunter","smoky",3,3).values.hp,"OK" if absf(u.body.max_hp-float(Feed.facts("hunter","smoky",3,3).values.hp))<.5 else "SUSPECT"])
	kill(u)
	run(7.)
	# a percent on the speed, over an upgrade
	var w=mk(0,spot,"smoky","wasp",0,0)
	var w0:float=float(Tank.cfg.hulls.wasp["0"].maxSpeed)*1.1
	val("wasp M0 speed +10 %: driven",w0,float(drive_top(w,w0).top),.05)
	place_at(w,spot,Vector2.RIGHT)
	run(6.)
	var wr:=upgrade(w,"hull")
	run(15.,func(): return not installing(w))
	var w1:float=float(Tank.cfg.hulls.wasp["1"].maxSpeed)*1.1
	line("wasp upgraded to M1","hull M1","M%d %s"%[w.body.hull_mod,wr.reason],w.body.hull_mod==1)
	val("wasp M1 speed +10 % after the upgrade: driven",w1,float(drive_top(w,w1).top),.05)
	kill(w)
	run(7.)
	# called off, cancelled, struck, killed
	var c=mk(0,spot,"smoky","hunter",0,0)
	var price:float=price_step(1)
	var back:float=float(sim.econ.refund_started)
	run(6.)
	var e:float=purse().elements
	var r1:=upgrade(c,"hull")
	run(1.)
	issue([c],{"type":"move","point":spot+Vector2(6,0)})
	val("upgrade called off by a drive: elements lost (3/4 back)",price*(1.-back),e-purse().elements)
	line("upgrade called off: no level, no job","M0, none","M%d, %s %s"%[c.body.hull_mod,str(installing(c)),r1.reason],c.body.hull_mod==0 and not installing(c))
	run(6.)
	stop(c)
	run(7.)
	e=purse().elements
	upgrade(c,"hull")
	issue([c],{"type":"cancel"})
	val("upgrade cancelled before it began: elements lost",0.,e-purse().elements,0.)
	e=purse().elements
	upgrade(c,"hull")
	run(1.)
	issue([c],{"type":"cancel"})
	val("upgrade cancelled midway: elements lost",price*(1.-back),e-purse().elements)
	run(6.)
	e=purse().elements
	upgrade(c,"hull")
	run(1.)
	sim.fight.damage(c.body,5.,null)
	run(.2)
	val("upgrade broken by a hit: elements lost",price*(1.-back),e-purse().elements)
	line("upgrade broken by a hit: no job left","none",str(installing(c)),not installing(c))
	run(6.)
	upgrade(c,"hull")
	run(1.)
	stop(c)
	run(5.)
	line("upgrade goes on after Stop","M1","M%d"%c.body.hull_mod,c.body.hull_mod==1)
	run(6.)
	e=purse().elements
	var r2:=upgrade(c,"hull")
	run(1.)
	kill(c)
	run(1.)
	val("tank killed mid upgrade: the price is lost, E",price_step(2),e-purse().elements)
	line("tank killed mid upgrade: nothing left of it","gone, no job","alive %s job %s %s"%[str(c.alive),str(installing(c)),r2.reason],not c.alive and not installing(c))
	run(7.)
	sim.hurt(shop,1e9)
	var x=mk(0,spot,"smoky","hunter",2,2)
	run(6.)
	var no:=upgrade(x,"hull")
	line("upgrade to M3 without a workshop","refused",str(no.reason),no.done.is_empty())

# ====================================================================== buffs of the middle point
func blow(by,at)->float:
	var hp:float=at.body.hp
	sim.fight.damage(at.body,100.,by.c)
	return hp-at.body.hp
func part_buffs():
	setup()
	var o=sim.objects
	var f=up("factory")
	if f==null: return
	var a=mk(0,arena+Vector2(-8,0),"smoky","hunter",3,3,true)
	var b=mk(1,arena+Vector2(8,0),"smoky","hunter",3,3,true)
	mute(a)
	mute(b)
	hold(a)
	hold(b)
	val("no buff: a blow of 100",100.,blow(a,b),.01)
	for q in [["fury",0,"damage"],["mark",1,"exposed"]]:
		var id:String=q[0]
		var team:int=q[1]
		var key:String=q[2]
		var about:Dictionary=o.cfg.buffs[id]
		var began:float=sim.clock
		o.apply(team,id,0)
		o.apply(team,id,0)
		val(id+": a blow of 100, taken twice it does not add up",100.*float(about.mult),blow(a,b),.01)
		run(200.,func(): return o.mult(team,key)==1.)
		val(id+": seconds",float(about.time),sim.clock-began)
		val(id+" over: a blow of 100",100.,blow(a,b),.01)
	var about2:Dictionary=o.cfg.buffs.assembly
	var from:float=sim.clock
	o.apply(0,"assembly")
	val("assembly: factory rate",float(about2.mult),line_rate(f),.05)
	val("assembly: headquarters rate",float(about2.mult),hq_rate(),.05)
	run(200.,func(): return o.mult(0,"production")==1.)
	val("assembly: seconds",float(about2.time),sim.clock-from)
	val("assembly over: factory rate",1.,line_rate(f),.05)
