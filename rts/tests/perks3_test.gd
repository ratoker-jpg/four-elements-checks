extends "res://rts/tests/economy_test.gd"
# The last perks (brief 196): Пламя, Крейсер, Фугас, Близнецы, Рикошет, each half with it and without it, by numbers:
# auto/run.ps1 check_perks3 [part,part]
const THREE=["list","soot","scorch","tower","shield","blast","near","held","ringed","close","own","stale","return","words","fire_percents","ball","spin","jump","straight","bot"]
const Match=preload("res://rts/match.gd")
const Senses=preload("res://rts/senses.gd")
const Perks=preload("res://rts/perks.gd")
const Study=preload("res://rts/ui/study.gd")
var tech
var senses

func go():
	await stage()
	Match.forced=["green","cyan"]
	var args=OS.get_cmdline_user_args()
	var parts=THREE
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		fresh()
		if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func fresh():
	open("bare")
	tech=works.tech
	tech.free=false
	tech.cfg=tech.cfg.duplicate(true)
	tech.perks.cfg=tech.cfg.perk
	Perks.tables.clear()
	sim.drones.on=false
	senses=null

# A tank that will not be shot down by accident.
func unit(team:int,at:Vector2,hull:String,gun:String,level:=1): return tank(team,at,gun,hull,level,false)
func study_(team:int,ids:Array):
	for id in ids: tech.learn(team,id)
# One tick of a stream, the flame or the cold or the mending, as the fight runs it.
func blow(by,at,heal:bool,dt:float): sim.fight.stream(by.c,at.body,heal,dt)

# ---------- the list ----------
func test_list():
	var ids=tech.book.keys()
	var three=["flamethrower_soot","flamethrower_scorch","dictator_tower","dictator_shield","thunder_wide","thunder_narrow"]
	ok("three pairs are on the list",three.all(func(id): return tech.book.has(id) and tech.book[id].kind=="perk"))
	ok("Пламя and Крейсер from the second level, Фугас from the third",tech.book.flamethrower_soot.tier==2 and tech.book.dictator_tower.tier==2 and tech.book.thunder_wide.tier==3)
	tech.cfg.perk.third_wave=false
	tech.write_book()
	ok("switched off: none of the three, and no percent of theirs",not tech.book.keys().any(func(id): return tech.book[id].of in ["flamethrower","dictator","thunder"] and tech.book[id].kind!="open"),str(tech.book.keys().size()))
	var off=tech.book.keys()
	tech.cfg.perk.third_wave=true
	tech.write_book()
	ok("switched on again: the same list",tech.book.keys()==ids and ids.size()>off.size())
	var four=["twins_spin","twins_ball","ricochet_next","ricochet_straight"]
	ok("the pairs of the two last guns are on the list",four.all(func(id): return tech.book.has(id) and tech.book[id].kind=="perk"))
	ok("Близнецы from the second level, Рикошет from the third",tech.book.twins_spin.tier==2 and tech.book.ricochet_next.tier==3)
	tech.cfg.perk.fourth_wave=false
	tech.write_book()
	ok("switched off: neither pair, and no percent of theirs",not tech.book.keys().any(func(id): return tech.book[id].of in ["twins","ricochet"] and tech.book[id].kind!="open"),str(tech.book.keys().size()))
	tech.cfg.perk.fourth_wave=true
	tech.write_book()

# ---------- Копоть ----------
# How much an Isida puts back into a burning tank in one second.
func mended(half:String,isida:="smoky_crit")->float:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var flamer=unit(0,arena,"viking","flamethrower")
	var victim=unit(1,arena+Vector2(6,0),"viking","smoky")
	var medic=unit(1,arena+Vector2(9,0),"viking","isida")
	for i in 30: blow(flamer,victim,false,DT)
	victim.body.hp=victim.body.max_hp*.3
	var was:float=victim.body.hp
	for i in 30:
		blow(flamer,victim,false,DT)      # still under the flame
		was+=0.
		var before:float=victim.body.hp
		blow(medic,victim,true,DT)
		was+=victim.body.hp-before
	return was-victim.body.max_hp*.3

func test_soot():
	var plain=await mended("")
	var soot=await mended("flamethrower_soot")
	var scorch=await mended("flamethrower_scorch")
	ok("Копоть: an Isida mends a burning tank a third less",absf(soot-plain*(1.+float(tech.book.flamethrower_soot.gives.heal)))<.3 and soot<plain*.7 and plain>15.,"%.1f against %.1f a second"%[soot,plain])
	ok("the other half leaves mending alone",absf(scorch-plain)<.3,"%.1f against %.1f"%[scorch,plain])
	# the burn goes out and the soot with it
	await close()
	fresh()
	study_(0,["flamethrower_soot"])
	var flamer=unit(0,arena,"viking","flamethrower")
	var victim=unit(1,arena+Vector2(6,0),"viking","smoky")
	var medic=unit(1,arena+Vector2(9,0),"viking","isida")
	for i in 30: blow(flamer,victim,false,DT)
	ok("a licked tank wears soot",victim.c.soot and victim.body.heat>0.)
	run(8.,Callable(),func(_d): flamer.body.position=Vector3(arena.x-40.,flamer.body.position.y,arena.y))
	victim.body.hp=victim.body.max_hp*.3
	var before:float=victim.body.hp
	blow(medic,victim,true,1.)
	ok("once it has burnt out it is mended as usual",absf(victim.body.hp-before-medic.body.stats.heal_per_sec)<.3,"%.1f of %.1f, heat %.2f"%[victim.body.hp-before,medic.body.stats.heal_per_sec,victim.body.heat])

# ---------- Выжженная земля ----------
func paint(team:int,at:Vector2,radius:=6.):
	var cells=[Vector2i((at/LandMap.CELL).floor())]
	sim.territory.add("t%d"%team,team,cells,radius,true)
func cells_between(a:Vector2,b:Vector2)->Array:
	var out=[]
	for i in 21:
		var c=Vector2i((a.lerp(b,i/20.)/LandMap.CELL).floor())
		if not c in out: out.append(c)
	return out

func test_scorch():
	senses=Senses.headless(sim)
	var spot=arena+Vector2(8,0)
	paint(1,spot)
	var land=sim.territory
	var line=cells_between(arena,arena+Vector2(8,0))
	var painted=line.filter(func(c): return land.owner_of(c)==1)
	ok("the ground under the fight belongs to the enemy",painted.size()>=2,"%d of %d cells"%[painted.size(),line.size()])
	var flamer=unit(0,arena,"viking","flamethrower")
	var victim=unit(1,arena+Vector2(8,0),"viking","smoky")
	blow(flamer,victim,false,DT)
	sim.territory.step(.5)
	ok("without the perk the ground stays",painted.all(func(c): return land.owner_of(c)==1))
	study_(0,["flamethrower_scorch"])
	flamer.c.scorch_next=0.
	blow(flamer,victim,false,DT)
	ok("Выжженная земля: the cells under the flame are marked",painted.all(func(c): return land.burnt(c)),"%d of %d"%[painted.filter(func(c): return land.burnt(c)).size(),painted.size()])
	run(1.5)
	ok("and belong to nobody a second later",painted.all(func(c): return land.owner_of(c)==-1),str(painted.map(func(c): return land.owner_of(c))))
	ok("nothing seen from that floor any more",not land.owned(1).any(func(c): return c in painted))
	# the flame moves on, the tank is gone: 35 s later the ground is painted again
	sim.fight.damage(flamer.body,1e6,null)
	victim.body.heat=0.
	run(33.)
	ok("34 s after the last lick: still bare",painted.all(func(c): return land.owner_of(c)==-1))
	run(5.)
	ok("then it grows back",painted.all(func(c): return land.owner_of(c)==1),str(painted.map(func(c): return land.owner_of(c))))
	# own ground and nobody's ground do not burn
	await close()
	fresh()
	senses=Senses.headless(sim)
	study_(0,["flamethrower_scorch"])
	land=sim.territory
	paint(0,spot)
	var mine=unit(0,arena,"viking","flamethrower")
	var foe=unit(1,arena+Vector2(8,0),"viking","smoky")
	mine.c.scorch_next=0.
	blow(mine,foe,false,DT)
	ok("own ground does not burn",cells_between(arena,spot).all(func(c): return not land.burnt(c)))
	# under a building nothing burns
	await close()
	fresh()
	senses=Senses.headless(sim)
	study_(0,["flamethrower_scorch"])
	land=sim.territory
	paint(1,spot)
	var home=put(1,"powerplant",cell("powerplant",1,spot))
	var roof=Senses.cells_under(home)
	var by=unit(0,home.at+Vector2(-9,0),"viking","flamethrower")
	var there=unit(1,home.at+Vector2(9,0),"viking","smoky")
	by.c.scorch_next=0.
	sim.fight.stream(by.c,there.body,false,DT)
	ok("under a building nothing burns",roof.all(func(c): return not land.burnt(c)),"%d roofed cells"%roof.size())
	# a burning tank that drives onto the ground of an enemy burns it too
	await close()
	fresh()
	senses=Senses.headless(sim)
	study_(0,["flamethrower_scorch"])
	land=sim.territory
	paint(1,arena+Vector2(24,0),3.)
	var f=unit(0,arena,"viking","flamethrower")
	var runner=unit(1,arena+Vector2(6,0),"viking","smoky")
	for i in 40: blow(f,runner,false,DT)
	runner.m.p=arena+Vector2(24,0)
	runner.body.position.x=runner.m.p.x
	runner.body.position.z=runner.m.p.y
	var under=Vector2i((runner.m.p/LandMap.CELL).floor())
	sim.works.tech.perks.step(.3)
	ok("a burning tank burns the floor it stands on",land.burnt(under),"heat %.2f"%runner.body.heat)

# ---------- Вышка ----------
# A place up on a height and one below it, near enough for the eyes of a tank.
func height_pair()->Array:
	var map=world.map
	var best=[]
	var far=INF
	for x in range(-70,71,2):
		for z in range(-70,71,2):
			var up=Vector2(x,z)
			var h=map.ground(up)
			if h<4. or sim.field.space(up)<2.: continue
			for a in 16:
				var down=up+Vector2.RIGHT.rotated(a*TAU/16.)*14.
				if map.ground(down)>h-3. or map.ground(down)<-.5 or sim.field.space(down)<2.: continue
				# the eyes of the one up there do not reach down: nobody there
				var score=absf(h-4.)+a*.001
				if score<far:
					far=score
					best=[up,down]
	return best

func lookout(half:String)->Dictionary:
	await close()
	fresh()
	sim.day.mode="day"
	sim.daylight=1.
	senses=Senses.headless(sim)
	if half!="": study_(0,[half])
	var pair=height_pair()
	var me=unit(0,pair[1],"dictator","smoky")
	var up=unit(1,pair[0],"hunter","smoky")
	run(1.)
	me.m.halt()
	up.m.halt()
	return {"sees":sim.visible_to(0,up),"seen":sim.visible_to(1,me),"lit":sim.vision.lit(0,pair[0]),"far":me.m.p.distance_to(up.m.p),"gap":world.map.ground(up.m.p)-world.map.ground(me.m.p),"pair":pair,"me":me,"up":up}

func test_tower():
	var plain=await lookout("")
	ok("a place up and one below are on the map",not plain.pair.is_empty() and plain.gap>2.,"%.1f m apart, %.1f up"%[plain.far,plain.gap])
	ok("without the perk the one below does not see the height",not plain.sees)
	var shield=await lookout("dictator_shield")
	ok("the other half does not either",not shield.sees)
	var tower=await lookout("dictator_tower")
	ok("Вышка: the one below sees the one up there",tower.sees,"%.1f m, lit %d"%[tower.far,tower.lit])
	ok("and is seen by it",tower.seen)
	ok("the fog over the height stays",tower.lit<6,"%d squares of nine"%tower.lit)
	ok("the gun may take it up there",sim.fight.spotted(tower.me.c,tower.up.c))
	# out of its own radius it does not reach
	tower.me.m.p=tower.up.m.p+tower.up.m.p.direction_to(tower.me.m.p)*40.
	sim.works.tech.perks.looked.clear()
	ok("no farther than it sees anyway",not sim.works.tech.perks.tower_sees(0,tower.up),"%.0f m"%tower.me.m.p.distance_to(tower.up.m.p))

# ---------- Щит ----------
func test_shield():
	study_(0,["dictator_shield"])
	var q=tech.book.dictator_shield.gives
	var u=unit(0,arena,"dictator","smoky")
	var plain=unit(0,arena+Vector2(0,10),"viking","smoky")
	var enemy=unit(1,arena+Vector2(12,0),"hunter","smoky")
	var hp:float=u.body.hp
	var part:float=q.strength*.6      # two of these are more than it holds
	sim.fight.damage(u.body,part,enemy.c)
	ok("Щит: takes the blow instead of the hull",u.body.hp==hp and absf(sim.works.tech.perks.shields[u.c].left-(q.strength-part))<.01,"%.0f left"%sim.works.tech.perks.shields[u.c].left)
	sim.fight.damage(u.body,part,enemy.c)
	ok("what is over goes through to the hull",u.body.hp<hp and sim.works.tech.perks.shields[u.c].left<.01,"%.1f hull lost"%(hp-u.body.hp))
	var was:float=plain.body.hp
	sim.fight.damage(plain.body,40.,enemy.c)
	ok("another hull has none",was-plain.body.hp>30.)
	enemy.m.p=arena+Vector2(80,0)
	sim.works.tech.perks.step(q.quiet-.5)
	ok("under fire or just after: not filled",sim.works.tech.perks.shields[u.c].left<.01)
	# the clock of the fight goes on, without any shooting
	sim.fight.clock+=q.quiet
	sim.works.tech.perks.step(1.)
	ok("out of fire it fills, %d a second"%q.regen,absf(sim.works.tech.perks.shields[u.c].left-q.regen)<.5,"%.1f after 1 s"%sim.works.tech.perks.shields[u.c].left)
	for i in 10: sim.works.tech.perks.step(1.)
	ok("and to the full, no further",absf(sim.works.tech.perks.shields[u.c].left-q.strength)<.01)
	ok("a whole hull and shield still counts as untouched",sim.works.tech.perks.whole(u.c))
	sim.fight.damage(u.body,5.,enemy.c)
	ok("a scratched shield does not",not sim.works.tech.perks.whole(u.c))
	await close()
	fresh()
	var a=unit(0,arena,"dictator","smoky")
	var e=unit(1,arena+Vector2(12,0),"hunter","smoky")
	var h:float=a.body.hp
	sim.fight.damage(a.body,40.,e.c)
	ok("without the perk the hull takes it",h-a.body.hp>30. and sim.works.tech.perks.shields.is_empty())

# ---------- Фугас ----------
# What a shell at the ground does to a tank that stands `far` metres from where it burst; [the gun, the hit numbers].
func burst(half:String,far:float)->Dictionary:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=unit(0,arena,"titan","thunder")
	var near=unit(1,arena+Vector2(14,0),"viking","smoky")
	var next=unit(1,arena+Vector2(14,far),"viking","smoky")
	near.body.hp=1000.
	near.body.max_hp=1000.
	next.body.hp=1000.
	next.body.max_hp=1000.
	var at=near.body.position+Vector3.UP*near.body.height*.8
	sim.fight.splash(gun.c,at,near.body,gun.body.damage)
	return {"gun":gun,"direct":1000.-near.body.hp,"next":1000.-next.body.hp,"blast":gun.body.stats.get("blast",Tank.rules.blast),"damage":gun.body.damage}

func test_blast():
	var far:=6.      # farther than the plain blast of 5 m, within the wide one
	var plain=await burst("",far)
	var wide=await burst("thunder_wide",far)
	var tight=await burst("thunder_narrow",far)
	var card:=Study.what(tech.book.thunder_wide)
	var said=[str(roundi((wide.blast/plain.blast-1.)*100.))+" %",str(roundi((1.-wide.damage/plain.damage)*100.))+" %"]
	ok("the card of «Широкий взрыв» says what is counted",said.all(func(q): return card.contains(q)),"%s; counted %s"%[card,str(said)])
	ok("the plain blast is 5 m, the wide one 6.5, the narrow one 2.75",absf(plain.blast-5.)<.01 and absf(wide.blast-6.5)<.01 and absf(tight.blast-2.75)<.01,"%.2f, %.2f, %.2f"%[plain.blast,wide.blast,tight.blast])
	ok("the blow on one: less when wide, more when narrow",absf(wide.damage-plain.damage*.92)<.01 and absf(tight.damage-plain.damage*1.15)<.01,"%.1f against %.1f and %.1f"%[wide.damage,plain.damage,tight.damage])
	ok("six metres off: only the wide one reaches",plain.next==0. and wide.next>5. and tight.next==0.,"%.1f, %.1f, %.1f"%[plain.next,wide.next,tight.next])
	var by_plain=await burst("",4.)
	var by_wide=await burst("thunder_wide",4.)
	var by_tight=await burst("thunder_narrow",4.)
	ok("four metres off: the wide one hurts most, the narrow one not at all",by_wide.next>by_plain.next and by_plain.next>5. and by_tight.next==0.,"%.1f, %.1f, %.1f"%[by_plain.next,by_wide.next,by_tight.next])

# ---------- Фугас up close (brief 203) ----------
# 12 s of a Thunder against a tank that stands `far` metres off and does not budge; the tank is mute, so what the
# gunner loses is its own doing. With a friend beside the target.
func close_up(half:String,level:int,far:float,order:String)->Dictionary:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=stout(unit(0,arena,"titan","thunder",level))
	var foe=stout(unit(1,arena+Vector2(far+6.,0),"viking","smoky"))
	var spot:Vector2=gun.m.p+Vector2(far,0)
	var pal=stout(unit(0,arena+Vector2(far,9),"viking","smoky"))
	var mate:Vector2=spot+Vector2(0,3.)
	var hold=func(_d):
		for q in [[foe,spot],[pal,mate]]:
			var u=q[0]
			u.m.p=q[1]
			u.m.v=Vector2.ZERO
			u.body.position=Vector3(q[1].x,u.body.position.y,q[1].y)
		foe.body.cooldown=100.
		pal.body.cooldown=100.
	hold.call(0.)
	sim.drill.start(foe,{"type":"hold"})
	sim.drill.start(pal,{"type":"hold"})
	if order=="attack": issue([gun],{"type":"attack","target":foe})
	var was=[gun.body.hp,0]
	run(12.,Callable(),func(d):
		hold.call(d)
		if gun.body.hp<was[0]-.01: was[1]+=1
		was[0]=gun.body.hp)
	return {"shots":gun.c.shots,"self":100000.-gun.body.hp,"hurts":was[1],"friend":100000.-pal.body.hp,"apart":gun.m.p.distance_to(foe.m.p)}

func test_near():
	for order in ["idle","attack"]:
		var bad=[]
		var lines=[]
		var backed=[]
		for level in 4:
			for far in [7.5,8.,8.5]:
				var plain=await close_up("",level,far,order)
				var wide=await close_up("thunder_wide",level,far,order)
				lines.append("M%d %.1f: %d/%d"%[level,far,wide.shots,plain.shots])
				if wide.shots<plain.shots-1: bad.append(lines[-1])
				if far==7.5: backed.append(wide.apart)
		ok("Широкий взрыв, %s: at 7.5 to 8.5 m at most one shot fewer in 12 s than without it"%("по приказу «атаковать»" if order=="attack" else "без приказа"),bad.is_empty(),"wide/plain shots "+", ".join(lines))
		if order=="attack": ok("and on an order it backs out of its own blast",backed.all(func(d): return d>7.5),str(backed.map(func(d): return snappedf(d,.1))))

# ---------- Фугас that has somewhere to go and does not move (brief 212) ----------
func pin(u,at:Vector2):
	u.m.p=at
	u.m.v=Vector2.ZERO
	u.body.position=Vector3(at.x,u.body.position.y,at.y)
# Own tanks in a half ring behind `at`, five of them 5.2 m off: the way back is there on paper and hardly to be taken.
func behind(at:Vector2)->Array:
	var out=[]
	for a in [PI,PI-.75,PI+.75,PI-1.5,PI+1.5]: out.append(stout(unit(0,at+Vector2.from_angle(a)*5.2,"hunter","smoky")))
	for f in out: sim.drill.start(f,{"type":"hold"})
	return out

# 15 s of a Thunder against a mute tank `far` metres off. `ring`: own mute tanks stand behind it, else the
# gunner is put back where it stood every step. `seed_` moves the dice of the fight.
func standing(half:String,level:int,far:float,order:String,ring:=false,seed_:=0)->Dictionary:
	await close()
	fresh()
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	if half!="": study_(0,[half])
	var gun=stout(unit(0,arena,"titan","thunder",level))
	var mates=behind(gun.m.p) if ring else []
	var foe=stout(unit(1,arena+Vector2(far+4.,0),"viking","smoky"))
	var home:Vector2=gun.m.p
	var spot:Vector2=home+Vector2(far,0)
	var hold=func(_d):
		pin(foe,spot)
		if not ring: pin(gun,home)
		foe.body.cooldown=100.
		for f in mates: f.body.cooldown=100.
	hold.call(0.)
	sim.drill.start(foe,{"type":"hold"})
	if order=="attack": issue([gun],{"type":"attack","target":foe})
	elif order=="attack_move": issue([gun],{"type":"attack_move","point":home+Vector2(20,0)})
	var was=[gun.body.hp,0,0.]
	run(15.,Callable(),func(d):
		hold.call(d)
		if gun.body.hp<was[0]-.01: was[1]+=1
		was[0]=gun.body.hp
		was[2]=0.
		for f in mates: was[2]+=100000.-f.body.hp)
	return {"shots":gun.c.shots,"self":100000.-gun.body.hp,"hurts":was[1],"friend":was[2],"moved":home.distance_to(gun.m.p)}

const ORDERS={"attack":"по приказу «атаковать»","attack_move":"«в атаку»","idle":"без приказа"}
func test_held():
	var harm_={"":[0,0.,0.],"thunder_wide":[0,0.,0.]}
	for order in ORDERS:
		var bad=[]
		var lines=[]
		for level in 4:
			for far in [7.5,8.,8.5]:
				var q={}
				for half in harm_:
					q[half]=await standing(half,level,far,order)
					harm_[half][0]+=q[half].hurts
					harm_[half][1]+=q[half].self
					harm_[half][2]+=q[half].friend
				lines.append("M%d %.1f: %d/%d"%[level,far,q.thunder_wide.shots,q[""].shots])
				if q.thunder_wide.shots<q[""].shots-1: bad.append(lines[-1])
		ok("Широкий взрыв held where it stands, %s: at most one shot fewer in 15 s than without it"%ORDERS[order],bad.is_empty(),"wide/plain shots "+", ".join(lines))
	var a:Array=harm_.thunder_wide
	var b:Array=harm_[""]
	ok("held: it hurts itself and its own no more often than without it",a[0]<=b[0] and a[1]<=b[1]+.01 and a[2]<=b[2]+.01,"wide %d times, %.0f, own %.0f; plain %d times, %.0f, own %.0f"%[a[0],a[1],a[2],b[0],b[1],b[2]])

func test_ringed():
	const SEEDS=5
	var harm_={"":[0,0.,0.],"thunder_wide":[0,0.,0.]}
	for order in ORDERS:
		var bad=[]
		var lines=[]
		for far in [7.5,8.,8.5]:
			var mean={"":0.,"thunder_wide":0.}
			var all={"":[],"thunder_wide":[]}
			for seed_ in SEEDS:
				for half in harm_:
					var q=await standing(half,2,far,order,true,seed_)
					mean[half]+=float(q.shots)/SEEDS
					all[half].append(q.shots)
					harm_[half][0]+=q.hurts
					harm_[half][1]+=q.self
					harm_[half][2]+=q.friend
			lines.append("%.1f: %.1f/%.1f %s/%s"%[far,mean.thunder_wide,mean[""],str(all.thunder_wide),str(all[""])])
			var sum=func(half): return all[half].reduce(func(a,b): return a+b,0)
			if sum.call("thunder_wide")<sum.call("")-SEEDS: bad.append(lines[-1])      # whole shots: no rounding at the edge
		ok("Широкий взрыв in a ring of its own, %s: at most one shot fewer in 15 s, mean of 5 seeds"%ORDERS[order],bad.is_empty(),"wide/plain "+"; ".join(lines))
	var a:Array=harm_.thunder_wide
	var b:Array=harm_[""]
	ok("in the ring: it hurts itself and its own no more often than without it",a[0]<=b[0] and a[1]<=b[1]+.01 and a[2]<=b[2]+.01,"wide %d times, %.0f, own %.0f; plain %d times, %.0f, own %.0f"%[a[0],a[1],a[2],b[0],b[1],b[2]])

# ---------- Фугас without an order, the enemy right up to it (brief 212) ----------
# A flamethrower drives up on an order to attack; 20 s. `order` of the gunner: "idle", "attack", "hold" or "help"
# (sent to help, rts/defend.gd). `ring`: own mute tanks behind it, so there is nowhere to back out to.
func rush(half:String,order:String,ring:=false)->Dictionary:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=stout(unit(0,arena,"titan","thunder",2))
	var mates=behind(gun.m.p) if ring else []
	var foe=stout(unit(1,arena+Vector2(14,0),"viking","flamethrower",2))
	issue([foe],{"type":"attack","target":gun},false,1)
	if order=="attack": issue([gun],{"type":"attack","target":foe})
	elif order=="hold": issue([gun],{"type":"hold"})
	elif order=="help": gun.order.help={"foe":foe.id,"lost":0.,"at":gun.pos()}
	var home:Vector2=gun.anchor
	var seen=[0.,INF]
	var mute=func(d):
		for f in mates: f.body.cooldown=100.
		seen[0]=maxf(seen[0],home.distance_to(gun.m.p))
		seen[1]=minf(seen[1],gun.m.p.distance_to(foe.m.p))
	run(20.,Callable(),mute)
	var shots:int=gun.c.shots
	var out={"shots":shots,"far":seen[0],"near":seen[1]}
	# the enemy is gone: back to its place
	sim.fight.damage(foe.body,1e7,null)
	run(14.,Callable(),mute)
	out.back=home.distance_to(gun.m.p)
	return out

func test_close():
	var leash:float=sim.drill.stance.idle_leash
	var back_:float=sim.drill.stance.idle_return
	var names={"":"обычный","thunder_wide":"«Широкий взрыв»","thunder_narrow":"«Тугой заряд»"}
	var runs=[]
	for half in names:
		var on_order=await rush(half,"attack")
		var idle=await rush(half,"idle")
		runs.append(idle)
		ok("%s, без приказа with a flamethrower up close: at least half the shots it makes on the order to attack, 20 s"%names[half],idle.shots*2>=on_order.shots,"%d without an order, %d on it; nearest %.1f m, farthest from its place %.1f m"%[idle.shots,on_order.shots,idle.near,idle.far])
	var helper=await rush("","help")
	var order_=await rush("","attack")
	runs.append(helper)
	ok("sent to help, a flamethrower up close: at least half the shots it makes on the order to attack",helper.shots*2>=order_.shots,"%d against %d, farthest from its place %.1f m"%[helper.shots,order_.shots,helper.far])
	var boxed=await rush("","idle",true)
	var boxed_order=await rush("","attack",true)
	ok("nowhere to back out to: it stands and fires",boxed.near<6.5 and boxed.shots>1 and boxed.shots*2>=boxed_order.shots,"%d against %d on the order, nearest %.1f m, moved %.1f m"%[boxed.shots,boxed_order.shots,boxed.near,boxed.far])
	var held_=await rush("","hold")
	ok("on «держать позицию» it drives nowhere",held_.far<.6,"moved %.1f m, %d shots"%[held_.far,held_.shots])
	ok("without an order it backs off no farther than it goes for a target",runs.slice(0,3).all(func(q): return q.far<=leash+1.),str(runs.slice(0,3).map(func(q): return snappedf(q.far,.1))))
	ok("sent to help, it keeps to the leash of the help",helper.far<=float(sim.defend.cfg.leash)+1.,"%.1f m from its place, on the order to attack %.1f m"%[helper.far,order_.far])
	ok("and comes back when the enemy is dead",runs.all(func(q): return q.back<=back_+.5),str(runs.map(func(q): return snappedf(q.back,.1))))

# What a shell bursting `far` metres from the gunner takes from it.
func own_burst(half:String,far:float)->float:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=stout(unit(0,arena,"titan","thunder",2))
	sim.fight.splash(gun.c,sim.fight.body(gun.body)+Vector3(far,0,0),null,gun.body.damage)
	return 100000.-gun.body.hp

func test_own():
	var lines=[]
	var more=[]
	for far in [1.,2.5,4.,4.9,6.,7.]:
		var plain=await own_burst("",far)
		var wide=await own_burst("thunder_wide",far)
		lines.append("%.1f m: %.1f/%.1f"%[far,wide,plain])
		if wide>plain+.01: more.append(lines[-1])
	ok("Широкий взрыв: its own shell takes from the gunner no more than without it",more.is_empty(),"wide/plain "+", ".join(lines))
	var times={"":[0,0.],"thunder_wide":[0,0.]}
	var friends_=0.
	for order in ["idle","attack"]:
		for far in [3.,5.,6.,7.,8.]:
			for half in times:
				var q=await close_up(half,2,far,order)
				times[half][0]+=q.hurts
				times[half][1]+=q.self
				friends_+=q.friend
	var a:Array=times.thunder_wide
	var b:Array=times[""]
	ok("and in ten fights up close it hurts itself no more often",a[0]<=b[0] and a[1]<=b[1]+.01,"wide %d times, %.0f; plain %d times, %.0f"%[a[0],a[1],b[0],b[1]])
	ok("its own are never hurt",friends_<.01,"%.2f"%friends_)

# ---------- the flame leaves nothing for good (brief 203) ----------
# A Vulcan is licked, a minute of the fight goes by, then it overheats by itself: [s to cool, mended a second].
func after_fire(perks_:Array)->Array:
	await close()
	fresh()
	study_(0,perks_)
	var by=unit(0,arena,"viking","flamethrower")
	var v=stout(unit(1,arena+Vector2(6,0),"mammoth","vulcan",2))
	var medic=unit(1,arena+Vector2(9,0),"viking","isida")
	if not perks_.is_empty(): for i in 10: blow(by,v,false,DT)
	for i in int(60./DT):
		sim.fight.clock+=DT
		sim.fight.thermal(v.c,DT)
	# its own fire, as vulcan_heats makes it
	v.body.heat=.5
	v.body.source_id=v.c.get_instance_id()
	var left=0.
	while v.body.heat>0. and left<30.:
		sim.fight.clock+=DT
		sim.fight.thermal(v.c,DT)
		left+=DT
	v.body.heat=.5
	v.body.hp=1000.
	blow(medic,v,true,DT)
	return [left,(v.body.hp-1000.)/DT]

func test_stale():
	var plain=await after_fire([])
	for set_ in [["flamethrower_soot"],["flamethrower_soot","flamethrower_plus_longburn"],["flamethrower_soot","flamethrower_plus_quickburn"],["flamethrower_scorch","flamethrower_plus_longburn"]]:
		var q=await after_fire(set_)
		ok("a minute after the fire (%s) as one never licked"%" + ".join(set_),absf(q[0]-plain[0])<.01 and absf(q[1]-plain[1])<.01,"cools %.2f s against %.2f, mended %.2f against %.2f a second"%[q[0],plain[0],q[1],plain[1]])

# ---------- Обратка against the shield (brief 203) ----------
func test_return():
	study_(0,["titan_return"])
	study_(1,["dictator_shield"])
	var back_=unit(0,arena,"titan","smoky")
	var gun=unit(1,arena+Vector2(12,0),"dictator","smoky")
	var perks=sim.works.tech.perks
	var full:float=perks.shields[gun.c].full
	var hp:float=gun.body.hp
	var was:float=back_.body.hp
	sim.fight.clock+=100.
	sim.fight.damage(back_.body,30.,gun.c)
	var part:float=(was-back_.body.hp)*float(tech.book.titan_return.gives.share)
	ok("Обратка: what comes back goes into the shield first",part>1. and absf(gun.body.hp-hp)<.01 and absf(full-perks.shields[gun.c].left-part)<.01,"%.1f back, hull lost %.1f, shield %.1f of %.0f"%[part,hp-gun.body.hp,perks.shields[gun.c].left,full])
	ok("and puts off its filling",absf(perks.shields[gun.c].till-sim.fight.clock-float(tech.book.dictator_shield.gives.quiet))<.01)

func test_words():
	var long_:=Study.what(tech.book.dictator_shield)
	var short_:=Study.what(tech.book.dictator_shield,true)
	ok("the card of the shield says when it fills",long_.contains("через 5 с без попаданий") and not "{" in short_,"%s | %s"%[long_,short_])

# ---------- the percents of the flame and the cold, in the running of it ----------
# [seconds a tank burns after the flame has left it, its heat after one second under it]
func burning(percent:String)->Array:
	await close()
	fresh()
	study_(0,["flamethrower_soot"])
	if percent!="": study_(0,["flamethrower_plus_"+percent])
	var by=unit(0,arena,"viking","flamethrower")
	var at=unit(1,arena+Vector2(6,0),"viking","smoky")
	for i in 30: blow(by,at,false,DT)
	var hot:float=at.body.heat
	at.body.heat=1.
	var left=0.
	while at.body.heat>0. and left<20.:
		sim.fight.thermal(at.c,DT)
		left+=DT
	return [left,hot]
func freezing(percent:String)->Array:
	await close()
	fresh()
	study_(0,["freeze_deep"])
	if percent!="": study_(0,["freeze_plus_"+percent])
	var by=unit(0,arena,"hunter","freeze")
	var at=unit(1,arena+Vector2(6,0),"viking","smoky")
	var beside=unit(1,arena+Vector2(6,1.),"viking","smoky")
	var behind=unit(1,arena+Vector2(-6,0),"viking","smoky")
	# the spawn moves a tank out of the way of another: put the neighbour just off the line of the stream, inside the wide cone only
	var off=Vector2(at.body.position.x-by.body.position.x,at.body.position.z-by.body.position.z)
	var aside=off.rotated(deg_to_rad(10.6))
	beside.body.position=Vector3(by.body.position.x+aside.x,at.body.position.y,by.body.position.z+aside.y)
	for i in 30: blow(by,at,false,DT)
	return [-at.body.heat,-beside.body.heat,-behind.body.heat,by.body.stats.cone_angle]

func test_fire_percents():
	var p=await burning("")
	var l=await burning("longburn")
	var q=await burning("quickburn")
	ok("Угли: burns a fifth longer, catches a tenth slower",absf(l[0]-p[0]*1.2)<.2 and absf(l[1]-p[1]*.9)<.02,"%.2f s against %.2f, heat %.2f against %.2f"%[l[0],p[0],l[1],p[1]])
	ok("Искра: catches a fifth faster, goes out a tenth sooner",absf(q[1]-p[1]*1.2)<.02 and absf(q[0]-p[0]*.9)<.2,"%.2f s against %.2f, heat %.2f against %.2f"%[q[0],p[0],q[1],p[1]])
	var a=await freezing("")
	var d=await freezing("deep")
	var w=await freezing("wide")
	ok("Мороз: freezes a fifth faster, cone a tenth narrower",absf(d[0]-a[0]*1.2)<.02 and absf(d[3]-a[3]*.9)<.01 and d[1]==0.,"%.2f against %.2f, cone %.0f against %.0f"%[d[0],a[0],d[3],a[3]])
	ok("Конус: cone a fifth wider, cold a tenth weaker",absf(w[0]-a[0]*.9)<.02 and absf(w[3]-a[3]*1.2)<.01,"%.2f against %.2f, cone %.0f against %.0f"%[w[0],a[0],w[3],a[3]])
	ok("and chills the one beside the target, without it none",w[1]>.3 and a[1]==0.,"%.2f and %.2f"%[w[1],a[1]])
	ok("never behind the gun",w[2]==0. and a[2]==0.)

# ---------- the balls ----------
# A ball of `by` at the tank `at`, flown to its end.
func throw(by,at):
	var d:Vector3=(sim.fight.body(at.body)-by.body.muzzle_position()).normalized()
	sim.fight.launch(by.c,d,d)
	for i in 120:
		if sim.fight.shots.is_empty(): break
		sim.fight.advance(.02)
func stout(u):
	u.body.hp=100000.
	u.body.max_hp=100000.
	return u
# What `n` balls take from the tank aimed at, from the one 4 m beside it and from the one 14 m farther on.
func volleys(half:String,n_:int)->Array:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=unit(0,arena,"hunter","ricochet")
	var at=stout(unit(1,arena+Vector2(12,0),"viking","smoky"))
	var beside=stout(unit(1,arena+Vector2(12,4),"viking","smoky"))
	var far=stout(unit(1,arena+Vector2(12,18),"viking","smoky"))
	for i in n_: throw(gun,at)
	return [100000.-at.body.hp,100000.-beside.body.hp,100000.-far.body.hp]

func test_jump():
	var plain=await volleys("",40)
	var next=await volleys("ricochet_next",40)
	ok("without the perk the ball stops in the tank it hits",plain[0]>500. and plain[1]==0. and plain[2]==0.,"%.0f, %.0f, %.0f"%plain)
	var part:float=1.-float(tech.book.ricochet_next.gives.share)
	ok("В соседа: the tank beside gets its part of a ball",absf(next[0]-plain[0])<plain[0]*.08 and absf(next[1]/next[0]-part)<.08,"%.0f and %.0f, share %.2f"%[next[0],next[1],next[1]/next[0]])
	ok("one jump only, and only to the near one",next[2]==0.,"%.0f"%next[2])

func test_straight():
	var gun=unit(0,arena,"hunter","ricochet")
	var at=stout(unit(1,arena+Vector2(12,0),"viking","smoky"))
	var d:=Vector3(0,0,-1)
	sim.fight.launch(gun.c,d,d)
	var bounces:int=sim.fight.shots[-1].left
	sim.fight.shots.clear()
	var hit:float=gun.body.damage
	sim.fight.bank_budget=1
	gun.c.bank_at=0.
	sim.fight.bank(gun.c,at.body)
	ok("without the perk: it bounces and the gun looks for a wall",bounces>5 and sim.fight.bank_budget==0,"%d bounces"%bounces)
	study_(0,["ricochet_straight"])
	sim.fight.launch(gun.c,d,d)
	ok("Прямой удар: no bounce",sim.fight.shots[-1].left==0)
	sim.fight.shots.clear()
	sim.fight.bank_budget=1
	gun.c.bank_at=0.
	ok("and no aiming off a wall",not sim.fight.bank(gun.c,at.body).is_finite() and sim.fight.bank_budget==1)
	ok("Прямой удар: 15 % more harm",absf(gun.body.damage-hit*1.15)<.01,"%.1f against %.1f"%[gun.body.damage,hit])
	for i in 40: throw(gun,at)
	var taken:float=100000.-at.body.hp
	ok("and it gets to the tank",taken>40.*hit*1.15*.8,"%.0f in 40 balls"%taken)

func test_ball():
	var gun=unit(0,arena,"hunter","twins")
	var d:=Vector3(0,0,-1)
	var state:int=sim.fight.rng.state
	sim.fight.launch(gun.c,d,d)
	ok("without the perk no dice are thrown",sim.fight.rng.state==state and not sim.fight.shots[-1].has("share"))
	sim.fight.shots.clear()
	study_(0,["twins_ball"])
	var heavy=0
	for i in 500:
		sim.fight.launch(gun.c,d,d)
		var s=sim.fight.shots[-1]
		if s.get("share",1.)==2.:
			heavy+=1
			if s.size<1.2: heavy=-10000
		sim.fight.shots.clear()
	ok("Мощный шар: about one in eight is heavy, and larger",heavy>40 and heavy<85,"%d of 500"%heavy)
	var at=stout(unit(1,arena+Vector2(12,0),"viking","smoky"))
	tech.book.twins_ball.gives=tech.book.twins_ball.gives.duplicate()
	var taken=[]
	for chance in [0.,1.]:
		tech.book.twins_ball.gives.chance=chance
		at.body.hp=100000.
		for i in 40: throw(gun,at)
		taken.append(100000.-at.body.hp)
	ok("a heavy one does twice the harm",absf(taken[1]/taken[0]-2.)<.15,"%.0f against %.0f"%[taken[1],taken[0]])

# Shots in ten seconds at one tank that cannot be shot down, and the interval between them by then.
func firing(half:String)->Array:
	await close()
	fresh()
	if half!="": study_(0,[half])
	var gun=stout(unit(0,arena,"hunter","twins"))
	var at=stout(unit(1,arena+Vector2(12,0),"viking","smoky"))
	issue([gun],{"type":"attack","target":at})
	sim.drill.start(at,{"type":"hold"})
	run(3.)
	var was:int=gun.c.shots
	var least=[gun.body.gun.reload]
	run(10.,Callable(),func(_d): least[0]=minf(least[0],gun.body.gun.reload))
	return [gun.c.shots-was,least[0]]

func test_spin():
	var plain=await firing("")
	var fast=await firing("twins_spin")
	ok("Раскрутка: more balls into one and the same tank, a quarter shorter interval at the top",plain[0]>30 and fast[0]>plain[0]*1.08 and absf(fast[1]-plain[1]*.75)<1.,"%d against %d in 10 s, %.0f ms against %.0f"%[fast[0],plain[0],fast[1],plain[1]])
	var c=sim.fight.crews[0]
	var perks=sim.works.tech.perks
	sim.fight.clock=1000.
	perks.spun(c,1)
	ok("a new target: from the start",perks.spin(c)==0.)
	for i in 12:
		sim.fight.clock+=.25
		perks.spun(c,1)
	ok("three seconds on it: spun up",absf(perks.spin(c)-1.)<.01,"%.2f"%perks.spin(c))
	sim.fight.clock+=.25
	perks.spun(c,2)
	ok("a stray ball into the neighbour changes nothing",absf(perks.spin(c)-1.)<.01)
	for i in 4:
		sim.fight.clock+=.25
		perks.spun(c,2)
	ok("but stay on the neighbour and it starts anew",perks.spin(c)<.3,"%.2f"%perks.spin(c))
	sim.fight.clock+=1.5
	ok("and runs down when nothing is hit",perks.spin(c)==0.)

# ---------- the bot ----------
func test_bot():
	var bot=load("res://rts/bot/study.gd")
	var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json"))
	for of in ["flamethrower","dictator","thunder","twins","ricochet"]:
		var pair:Array=cfg.study.halves[of].pair
		ok("the bot knows the pair of %s and both halves are on the list"%of,pair.all(func(id): return tech.book.has(id)),str(pair))
	ok("both halves of a new pair come up over the seeds",[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20].map(func(n): return float(hash([n,"dictator"])%1000)/1000.<cfg.study.lean).reduce(func(a,b): return a+int(b),0) in range(6,19))
	for of in ["flamethrower","dictator","thunder"]:
		tech.learn(0,cfg.study.halves[of].pair[0])
	var want=tech.percents.wishes(0,7)
	ok("a percent of each of the new perks",want.size()==3 and want.any(func(id): return id.begins_with("flamethrower_plus_")) and want.any(func(id): return id.begins_with("dictator_plus_")) and want.any(func(id): return id.begins_with("thunder_plus_")),str(want))
