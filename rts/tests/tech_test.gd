extends "res://rts/tests/economy_test.gd"
# The laboratory and all that comes of it (brief 59), one part per rule: auto/run.ps1 check_tech [part,part]
const PARTS=["lab","open","mod","pace","pairs","unlock","guns","hulls","revive","guns2","hulls2","looks","scout","repeat","bot"]
const Match=preload("res://rts/match.gd")
const Senses=preload("res://rts/senses.gd")
var tech
var heard=[]              # events of the side 0: [what, id]

func go():
	await stage()
	Match.forced=["green","cyan"]
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		open("bare")
		tech=works.tech
		waves()
		tech.free=false          # bare ground, but with the laboratory of a real match
		heard=[]
		tech.event.connect(func(team,what,id): if team==0: heard.append([what,id]))
		sim.drones.on=false
		if arena==Vector2.ZERO: find_arena()
		if not has_method("test_"+name):
			print("BAD no such part: ",name)
			quit(1)
			return
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# The checks look at every half, also at those the rules still keep back.
func waves():
	tech.cfg=tech.cfg.duplicate(true)
	tech.cfg.perk.second_wave=true
	tech.perks.cfg=tech.cfg.perk
	tech.write_book()
func item(id:String,team:=0)->Dictionary: return tech.view(team).items[id]
func laboratory(team:=0): return put(team,"laboratory",cell("laboratory",team))
func study(b,id:String): return issue([b],{"type":"study","what":id},false,b.team)
func learned(id:String,team:=0): if not tech.known(team,id): tech.learn(team,id)
func real(team:int,at:Vector2,hull:String,gun:String,level:=0): return tank(team,at,gun,hull,level,false)
func what_of(it:Dictionary)->Array: return it.need.map(func(n): return n.what)

# ---------- 1: the building, its queue and the money ----------
func test_lab():
	var p=purse()
	rich()
	ok("T1: the laboratory asks for T2",works.build.can_build(0,"laboratory",Vector2i(5,5))=="Нужен T2")
	p.tier=2
	var c=cell("laboratory")
	var b=builder(works.build.centre(c)+Vector2(14,0))
	var money=p.minerals
	var used=p.used()
	var r=issue([b],{"type":"build","what":"laboratory","cell":c})
	var from=[-1.]
	run(120.,func(): return of("laboratory").any(func(u): return u.progress>=1.),func(_dt): if from[0]<0. and of("laboratory"): from[0]=sim.clock)
	var labs=of("laboratory")
	ok("a builder puts it up: 80 minerals, 4 energy, 30 s",labs.size()==1 and labs[0].progress>=1. and money-p.minerals==80. and p.used()-used==4 and absf(sim.clock-from[0]-30.)<9.,"%s %.0f minerals, %d energy, %.1f s with the way to the wall"%[r.reason,money-p.minerals,p.used()-used,sim.clock-from[0]])
	var lab=labs[0]
	var plant=put(0,"powerplant",cell("powerplant"))
	var v=tech.view(0)
	ok("the view: one laboratory, a queue of three",v.labs==1 and v.queue_max==3)
	money=p.minerals
	var elements=p.elements
	ok("studied: paid at once",study(lab,"open_hunter").done==[lab] and p.elements==elements-8. and p.minerals==money)
	ok("under way at once, the lamp is red",item("open_hunter").state=="active" and tech.unit_view(lab).section=="hulls")
	study(lab,"factory_m1")
	study(lab,"open_twins")
	ok("two more wait",item("factory_m1").state=="queued" and item("open_twins").state=="queued" and item("open_twins").lab==lab.id)
	r=study(lab,"open_freeze")
	ok("the fourth does not fit",r.done.is_empty() and r.reason=="Очередь лаборатории полна",r.reason)
	ok("and the screen knows why",item("open_freeze").state=="short" and what_of(item("open_freeze"))==["queue"])
	ok("the same twice is refused",study(lab,"open_twins").reason!="")
	run(5.)
	var it=item("open_hunter")
	ok("a third of the way after five seconds",absf(it.done-1./3.)<.01 and absf(it.left-10.)<.1 and absf(works.produce.progress(lab)-it.done)<.001,"%.3f, %.1f s"%[it.done,it.left])
	elements=p.elements
	issue([lab],{"type":"cancel"})
	ok("the last one taken back in full",p.elements==elements+8. and item("open_twins").state=="ready")
	elements=p.elements
	money=p.minerals
	issue([lab],{"type":"cancel","at":0})
	ok("the one begun gives back three quarters",p.elements==elements+6. and item("open_hunter").state=="ready","%.1f"%(p.elements-elements))
	ok("the next one goes on, the lamp turns pink",item("factory_m1").state=="active" and tech.unit_view(lab).section=="buildings")
	study(lab,"open_hunter")
	run(3.)
	elements=p.elements
	money=p.minerals
	# no energy: it stands still
	var before=lab.job.queue[0].left
	p.reserve("test",200)
	run(3.)
	ok("without energy it stands still",lab.job.queue[0].left==before)
	p.release("test")
	# a second one
	var other=laboratory()
	ok("a second laboratory is allowed, and studies something else",tech.view(0).labs==2 and study(other,"factory_m1").reason=="Уже изучается" and study(other,"open_isida").done==[other])
	r=issue([lab,other],{"type":"study","what":"open_viking"})
	ok("of two the one with the shorter queue takes it",r.done==[other],str(r.reason))
	elements=p.elements
	money=p.minerals
	heard.clear()
	sim.hurt(lab,1e6)
	ok("razed while it studies: 75 % of what was begun, all of the rest",absf(p.elements-elements-(20.*.75+8.))<.001 and absf(p.minerals-money-60.)<.001 and ["stopped","factory_m1"] in heard,"%.1f elements, %.1f minerals, %s"%[p.elements-elements,p.minerals-money,heard])
	ok("and may be studied again",item("factory_m1").state=="ready")
	run(16.)
	ok("fifteen seconds and Isida is open",item("open_isida").state=="taken" and ["studied","open_isida"] in heard,str(heard))
	var got=purse().minerals
	issue([other],{"type":"demolish"})
	ok("taken down by its owner: half of the price and the study back",not other.alive and absf(purse().minerals-got-40.)<.01)
	ok("no laboratory: short of it",what_of(item("open_freeze"))==["lab"])
	ok("a power plant is not a laboratory",issue([plant],{"type":"study","what":"open_freeze"}).reason!="")
	books("the laboratory")

# ---------- 2: one by one ----------
func test_open():
	var p=purse()
	rich()
	var gate=put(0,"factory",cell("factory"))
	var plants=0
	while plants<5:
		put(0,"powerplant",cell("powerplant"))
		plants+=1
	for k in ["wasp","hornet","smoky","railgun"]: if item("open_"+k).state!="taken": ok("open from the start: "+k,false)
	ok("four are open from the start",tech.view(0).items.values().filter(func(it): return it.state=="taken").size()==4)
	ok("T1: Hunter asks for the level",what_of(item("open_hunter"))==["tier"] and works.produce.can_tank(0,"hunter","smoky",gate)=="Нужен T2")
	p.tier=2
	ok("T2 by itself opens nothing",works.produce.can_tank(0,"hunter","smoky",gate)=="Открой в лаборатории" and works.produce.can_tank(0,"wasp","twins",gate)=="Открой в лаборатории")
	var two=tech.view(0).items.values().filter(func(it): return it.kind=="open" and it.tier==2)
	ok("T2: seven to open, 8 elements and 15 s each",two.size()==7 and two.all(func(it): return it.price=={"elements":8,"minerals":0} and it.time==15.),str(two.map(func(it): return it.of)))
	var three=tech.view(0).items.values().filter(func(it): return it.kind=="open" and it.tier==3)
	ok("T3: six, 14 elements and 25 s each, Ricochet among them",three.size()==6 and three.all(func(it): return it.price=={"elements":14,"minerals":0} and it.time==25. and it.state=="closed") and three.any(func(it): return it.of=="ricochet"),str(three.map(func(it): return it.of)))
	var lab=laboratory()
	study(lab,"open_hunter")
	study(lab,"open_twins")
	run(15.2)
	ok("Hunter is open, Twins is not yet",works.produce.can_tank(0,"hunter","smoky",gate)=="" and works.produce.can_tank(0,"hunter","twins",gate)=="Открой в лаборатории")
	run(15.2)
	ok("then both",works.produce.can_tank(0,"hunter","twins",gate)=="")
	ok("the other side has opened nothing",not tech.known(1,"open_hunter"))
	var r=study(lab,"open_ricochet")
	ok("Ricochet asks for T3",r.reason=="Нужен T3",r.reason)
	p.tier=3
	study(lab,"open_ricochet")
	run(25.2)
	ok("and opens there",works.produce.can_tank(0,"hunter","ricochet",gate)=="",works.produce.can_tank(0,"hunter","ricochet",gate))
	p.elements=3.
	var it=item("open_titan")
	ok("short of elements, in figures",it.state=="short" and it.need==[{"what":"elements","have":3,"want":14}] and study(lab,"open_titan").reason=="Не хватает 11 элементов",str(it.need))
	ok("the rule can be switched off",(func():
		tech.cfg=tech.cfg.duplicate(true)
		tech.cfg.open.on=false
		return works.produce.can_tank(0,"titan","vulcan",gate)=="").call())

# ---------- 3: the factory of M1 and M2 ----------
func test_mod():
	var p=purse()
	rich()
	while p.plants<8: put(0,"powerplant",cell("powerplant"))
	var gate=put(0,"factory",cell("factory"))
	var lab=null
	var offer=func(): return works.produce.tank_offer(gate,"wasp","smoky")
	var plain=offer.call()
	ok("M0 as before: 11 minerals, 7 s",plain=={"minerals":11.,"time":7.,"mod":0},str(plain))
	ok("nothing to choose yet",tech.unit_view(gate).mod.choices==[0])
	p.tier=2
	lab=laboratory()
	ok("M2 comes after M1",what_of(item("factory_m2"))==["tier","before"])
	study(lab,"factory_m1")
	run(40.2)
	var m1=offer.call()
	ok("studied in 40 s: the factory turns to M1 by itself, a tenth dearer and longer",m1=={"minerals":12.,"time":7.7,"mod":1} and tech.unit_view(gate).mod=={"now":1,"choices":[0,1],"extra":.1},str(m1))
	var made=[]
	sim.unit_added.connect(func(u): if u.kind=="tank": made.append(u))
	var money=p.minerals
	issue([gate],{"type":"produce","hull":"wasp","gun":"smoky"})
	ok("the order carries its level",gate.job.queue[0].mod==1 and money-p.minerals==12.)
	run(20.,func(): return not made.is_empty())
	ok("out of the gate: M1 hull, M1 gun, no experience spent",made.size()==1 and made[0].body.hull_mod==1 and made[0].body.turret_mod==1 and made[0].ups==0 and works.pending(made[0])==0)
	ok("full strength of its level",made and absf(made[0].body.hp-sim.hulls.hulls.wasp.hp*sim.hulls.m_level_multipliers["1"].hp)<.01,"%.1f"%made[0].body.hp)
	var r=issue([gate],{"type":"modification","to":0})
	ok("switched back: M0 at the usual price",r.done==[gate] and offer.call()==plain)
	issue([gate],{"type":"produce","hull":"wasp","gun":"smoky"})
	issue([gate],{"type":"modification","to":1})
	ok("what is ordered stays as ordered",gate.job.queue[0].mod==0)
	run(20.,func(): return made.size()>1)
	ok("and comes out M0",made.size()==2 and made[1].body.hull_mod==0)
	ok("M2 cannot be asked for yet",issue([gate],{"type":"modification","to":2}).reason=="Сначала изучи завод M2")
	# the ladder by experience goes on from the level of the factory
	made[0].xp=600.
	ok("T2: M1 of the factory has two levels to earn, not four",works.pending(made[0])==2 and works.upgrade(made[0],"gun")=="" and made[0].body.turret_mod==2)
	p.tier=3
	study(lab,"factory_m2")
	run(60.2)
	ok("T3: M1 or M2",tech.unit_view(gate).mod=={"now":2,"choices":[1,2],"extra":.1})
	ok("M2 a tenth dearer, M1 at the usual price",offer.call()=={"minerals":12.,"time":7.7,"mod":2} and (func():
		issue([gate],{"type":"modification","to":1})
		return offer.call()=={"minerals":11.,"time":7.,"mod":1}).call())
	var second=put(0,"factory",cell("factory"))
	ok("a new factory starts with the freshest",tech.mod_of(second)==2)
	books("levels of the factory")

# ---------- 6: faster and slower ----------
func fill(b):
	b.job.store+=1e5
	purse(b.team).mined+=1e5      # out of nowhere, so the books are told
func test_pace():
	var p=purse()
	rich()
	p.tier=3
	while p.plants<8: put(0,"powerplant",cell("powerplant"))
	var sep=put(0,"separator",cell("separator"))
	var gate=put(0,"factory",cell("factory"))
	var lab=laboratory()
	fill(sep)
	var used=p.used()
	var v=tech.unit_view(sep).pace
	ok("three stops with their speed and energy",v=={"now":0,"speed":[.7,1.,1.2],"energy":[4,8,12],"need":[]},str(v))
	ok("the laboratory: 2, 4, 6",tech.unit_view(lab).pace.energy==[2,4,6])
	var r=issue([sep,gate,lab],{"type":"pace","to":1})
	ok("several at once, half as much energy again",r.done.size()==3 and p.used()-used==4+4+2,str(p.used()-used))
	var got=p.income
	run(60.)
	ok("the separator: a fifth more in a minute",absf(p.income-got-120.)<=10.,"%.0f minerals"%(p.income-got))
	var offer=works.produce.tank_offer(gate,"wasp","smoky")
	ok("the factory: a tank in 5.8 s instead of 7",absf(offer.time-5.8)<.01,str(offer))
	study(lab,"open_hunter")
	run(12.6)
	ok("the laboratory: 12.5 s instead of 15",tech.known(0,"open_hunter"))
	issue([sep,gate,lab],{"type":"pace","to":-1})
	ok("slowed: half of the energy is free",used-p.used()==4+4+2,str(used-p.used()))
	got=p.income
	run(60.)
	ok("and three tenths less",absf(p.income-got-70.)<=10.,"%.0f minerals"%(p.income-got))
	p.reserve("test",p.spare()-3)
	r=issue([sep],{"type":"pace","to":1})
	ok("no energy for it: refused, the screen knows how much is missing",r.reason.begins_with("Нет энергии: нужно 8, свободно 3") and tech.unit_view(sep).pace.need==[{"what":"energy","have":3,"want":8}],r.reason)
	p.release("test")
	issue([sep],{"type":"pace","to":0})
	ok("back to the usual",tech.unit_view(sep).pace.now==0 and tech.speed(sep)==1.)
	var plant=of("powerplant")[0]
	ok("a power plant and the headquarters have no pace",not tech.unit_view(plant).has("pace") and not tech.unit_view(hq()).has("pace") and issue([plant],{"type":"pace","to":1}).done.is_empty())
	used=p.used()
	var other=put(0,"separator",cell("separator"))
	issue([other],{"type":"pace","to":1})
	issue([other],{"type":"demolish"})
	ok("a building taken down leaves no energy behind",p.used()==used)
	books("pace")

# ---------- 5: the pairs of the buildings ----------
func test_pairs():
	var p=purse()
	rich()
	p.tier=2
	while p.plants<4: put(0,"powerplant",cell("powerplant"))
	var a=put(0,"separator",cell("separator"))
	var gate=put(0,"factory",cell("factory"))
	var lab=laboratory()
	ok("nothing to refit before the study",not tech.unit_view(a).has("fit") and issue([a],{"type":"refit"}).reason!="")
	var it=item("separator_elements")
	ok("20 elements, 40 s, the other half is its rival",it.price=={"elements":20,"minerals":0} and it.time==40. and it.rival=="separator_minerals" and it.kind=="pair")
	study(lab,"separator_elements")
	ok("ordered: the other half is shut for now",item("separator_minerals").state=="closed" and item("separator_minerals").need==[{"what":"rival"}] and study(lab,"separator_minerals").reason=="Заказана другая половина")
	issue([lab],{"type":"cancel"})
	ok("taken back: both are free again",item("separator_minerals").state=="ready" and item("separator_elements").state=="ready")
	study(lab,"separator_elements")
	run(40.2)
	ok("studied: the other one is lost for good",item("separator_minerals").state=="lost" and item("separator_elements").state=="taken" and study(lab,"separator_minerals").reason=="Взята другая половина")
	# the building
	fill(a)
	var el=p.elements
	var got=p.income
	run(60.)
	ok("until rebuilt it works as before",absf(p.income-got-100.)<=10. and absf(p.elements-el-10.)<=1.)
	var f=tech.unit_view(a).fit
	ok("ready to be rebuilt for 50 minerals in 20 s",f.id=="separator_elements" and f.state=="ready" and f.price=={"elements":0,"minerals":50} and f.time==20.)
	var money=p.minerals
	issue([a],{"type":"refit"})
	ok("paid at once",money-p.minerals==50. and tech.unit_view(a).fit.state=="active")
	got=p.income
	run(5.)
	ok("meanwhile it stands",p.income==got)
	money=p.minerals
	issue([a],{"type":"cancel"})
	ok("given up: three quarters back",absf(p.minerals-money-37.5)<.01 and tech.unit_view(a).fit.state=="ready")
	issue([a],{"type":"refit"})
	run(20.2)
	ok("rebuilt",tech.unit_view(a).fit.state=="taken" and tech.fit(a)=="separator_elements" and ["fitted","separator_elements"] in heard)
	el=p.elements
	got=p.income
	run(120.)
	var gives=tech.book.separator_elements.gives
	ok("three elements and fifteen minerals of thirty raw",absf(p.elements-el-10.*gives.elements)<=3. and absf(p.income-got-10.*gives.minerals)<=14.,"%.0f elements, %.0f minerals in two minutes"%[p.elements-el,p.income-got])
	var sum=func(id): return float(tech.book[id].gives.elements)*5.+float(tech.book[id].gives.minerals)
	ok("both halves are worth the same, an element for five minerals",sum.call("separator_elements")==sum.call("separator_minerals") and sum.call("separator_minerals")==2.*(10.+5.))
	# the factory
	var made=[]
	sim.unit_added.connect(func(u): if u.kind=="tank" and u.team==0: made.append(u))
	var first=func()->float:
		made.clear()
		issue([gate],{"type":"produce","hull":"wasp","gun":"smoky"})
		var from=sim.clock
		run(30.,func(): return made.size()==1)
		made[0].body.alive=false      # out of the way of the next one
		made[0].body.hp=0.
		return sim.clock-from
	var slow=first.call()
	tech.learn(0,"factory_belt")
	issue([gate],{"type":"refit"})
	run(20.2)
	ok("the belt: 6 s instead of 7",absf(works.produce.tank_offer(gate,"wasp","smoky").time-6.)<.06,str(works.produce.tank_offer(gate,"wasp","smoky")))
	run(6.)
	var quick=first.call()
	ok("and it does come out sooner",slow-quick>.8,"%.1f s against %.1f s, the way out of the gate included"%[quick,slow])
	ok("the belt gives no experience",made[0].xp==0.)
	p.tier=2
	tech.sides[1].half.factory="factory_temper"
	rich(1)
	purse(1).tier=2
	for i in 2: put(1,"powerplant",cell("powerplant",1))
	var forge=put(1,"factory",cell("factory",1))
	issue([forge],{"type":"refit"},false,1)
	run(20.2)
	var other=[]
	sim.unit_added.connect(func(u): if u.kind=="tank" and u.team==1: other.append(u))
	issue([forge],{"type":"produce","hull":"wasp","gun":"smoky"},false,1)
	run(20.,func(): return not other.is_empty())
	ok("temper: a new tank has a hundred of experience",other.size()==1 and other[0].xp==100.)
	ok("a foreign building tells only its lamp",tech.unit_view(forge)=={})
	books("the pairs")

# ---------- 4: the perks ----------
func blow(by,to,value:=100.)->float:
	to.body.hp=to.body.max_hp
	var was=to.body.hp
	sim.fight.damage(to.body,value,by.c)
	return was-to.body.hp

func test_unlock():
	var p=purse()
	rich()
	var lab=put(0,"laboratory",cell("laboratory"))
	var at=arena
	var a=real(0,at,"hunter","railgun")
	var b=real(0,at+Vector2(0,5),"wasp","railgun")
	var foe=tank(1,at+Vector2(12,0),"smoky","viking")
	for u in [a,b,foe]: u.c.look=1e9        # nobody shoots by himself
	var it=item("railgun_quick")
	ok("T1: a perk asks for T2 and for the gun at M2",what_of(it)==["tier","level"] and it.count=={"what":"level","have":0,"want":2},str(it.need))
	blow(a,foe,2000.)
	ok("no damage opens it",item("railgun_quick").count.have==0)
	p.tier=2
	ok("the refusal is in plain words",tech.can_study(lab,"railgun_quick")=="Сначала доведи Рельсу до M2" and tech.can_study(lab,"wasp_eye")=="Сначала доведи Рейдера до M2",tech.can_study(lab,"railgun_quick"))
	a.xp=600.
	ok("the gun goes to M1",works.upgrade(a,"gun")=="" and item("railgun_quick").count.have==1 and what_of(item("railgun_quick"))==["level"])
	run(1.5)
	ok("no news at M1",not ["unlocked","railgun_quick"] in heard)
	works.upgrade(a,"gun")
	run(1.5)
	ok("M2 opens the pair: said once",heard.count(["unlocked","railgun_quick"])==1 and item("railgun_quick").state=="ready" and item("railgun_whole").state=="ready",str(heard))
	ok("the hull it stands on has not grown, its perk stays shut",what_of(item("hunter_aim"))==["before","level"] and tech.sides[0].best.hunter==0,str(item("hunter_aim").need))
	a.body.hp=0.
	sim.fight.damage(a.body,1.,foe.c)
	run(3.)
	ok("the tank is lost, the perk is not",not a.alive and item("railgun_quick").state=="ready",str(a.alive))
	ok("40 elements and 50 s",item("railgun_quick").price=={"elements":40,"minerals":0} and item("railgun_quick").time==50.)
	ok("each side by itself: what one has reached says nothing of the other",tech.view(1).items.railgun_quick.count.have==0)
	real(1,at+Vector2(24,9),"viking","smoky",2)
	ok("a tank that comes at M2 counts, hull and gun",what_of(tech.view(1).items.viking_ram)==["tier","before"] and what_of(tech.view(1).items.smoky_crit)==["tier"],str(tech.view(1).items.viking_ram.need))
	# the help to a side behind gives a level more on T1: that M2 is as good as any
	var helped=real(1,at+Vector2(24,14),"wasp","twins")
	sim.comeback.level[1]=sim.comeback.cfg.steps.size()
	helped.xp=600.
	var top:int=works.top_mod(1)
	for i in 2: works.upgrade(helped,"hull")
	ok("M2 by the help to a side behind counts",(helped.body.hull_mod==2 and tech.sides[1].best.wasp==2) or top<2,"top M%d, hull M%d"%[top,helped.body.hull_mod])
	sim.comeback.level[1]=0
	ok("a perk of a gun not open yet: open it first",item("isida_vampire").need[0]=={"what":"before","id":"open_isida"})
	ok("Titan's perk belongs to T3",item("titan_cover").tier==3)
	study(lab,"railgun_whole")
	ok("ordered: the other half is shut",item("railgun_quick").need==[{"what":"rival"}])
	run(50.2)
	ok("studied: on every Railgun of the field, the other half is lost",b.c.gun_half=="railgun_whole" and item("railgun_quick").state=="lost")
	var fresh_=real(0,at+Vector2(0,-5),"hornet","railgun",1)
	ok("and on those yet to come, M0 and M1 alike",fresh_.c.gun_half=="railgun_whole")
	ok("the enemy has none of it",real(1,at+Vector2(20,5),"wasp","railgun").c.gun_half=="")
	var t=Time.get_ticks_usec()
	for i in 200: tech.view(0)
	print("  view: ",(Time.get_ticks_usec()-t)/200.," us")

func test_guns():
	var at=arena
	var plain=real(1,at+Vector2(14,0),"viking","smoky")
	var s=real(0,at,"hunter","smoky",1)
	var usual=Tank.rules.types.smoky.levels[1]
	ok("Smoky without a perk has no crit",s.body.crit==0. and s.body.stats.crit_chance_growth==0. and s.body.gun.reload==usual.reload*1000.)
	ok("the table of guns.json is untouched",usual.crit_chance_pct==10.)
	learned("smoky_crit")
	ok("the half with it gives it back",s.body.crit==usual.crit_chance_pct and s.body.stats.crit_chance_growth==usual.crit_chance_growth and plain.body.crit==0.)
	print("  crit: ",tech.book.smoky_crit.gives)
	tech.sides[0].half.smoky="smoky_reload"
	tech.perks.dress_all(0,"smoky")
	var part=1.+float(tech.book.smoky_reload.gives.reload)
	ok("the other one: a shorter reload, no crit",absf(s.body.gun.reload-usual.reload*1000.*part)<.1 and s.body.crit==0.,"%.0f ms"%s.body.gun.reload)
	works.sim.purses[0].tier=3
	s.xp=600.
	works.upgrade(s,"gun")
	ok("a new level keeps the half",absf(s.body.gun.reload-Tank.rules.types.smoky.levels[2].reload*1000.*part)<.1 and s.c.gun_half=="smoky_reload" and s.body.crit==0.)
	var r=real(0,at+Vector2(0,5),"hunter","railgun")
	var delay=r.body.gun.chargingTimeMsec
	learned("railgun_quick")
	ok("Railgun: the shot comes sooner after the trigger",absf(r.body.gun.chargingTimeMsec-delay*(1.+float(tech.book.railgun_quick.gives.charge)))<.1,"%.0f ms instead of %.0f"%[r.body.gun.chargingTimeMsec,delay])
	tech.sides[1].half.railgun="railgun_whole"
	var e=real(1,at+Vector2(14,5),"hunter","railgun")
	var whole=blow(e,r)
	r.body.hp=r.body.max_hp-1.
	var was=r.body.hp
	sim.fight.damage(r.body,100.,e.c)
	ok("the other half: more at a whole target only",absf(whole-100.*(1.+float(tech.book.railgun_whole.gives.damage)))<.01 and absf(was-r.body.hp-100.)<.01,"%.0f and %.0f"%[whole,was-r.body.hp])
	var i=real(0,at+Vector2(0,-5),"viking","isida")
	var foe=tank(1,i.pos()+Vector2(4,0),"smoky","hunter")
	learned("isida_vampire")
	i.body.hp=50.
	var gave=foe.body.hp
	sim.fight.stream(i.c,foe.body,false,1.)
	ok("Isida the vampire: that share of the harm comes back",absf((i.body.hp-50.)/(gave-foe.body.hp)-float(tech.book.isida_vampire.gives.heal))<.01,"%.2f"%((i.body.hp-50.)/(gave-foe.body.hp)))

func test_hulls():
	var at=arena
	var foe=tank(1,at+Vector2(15,0),"smoky","hunter")
	foe.c.look=1e9
	var w=real(0,at,"wasp","smoky")
	var push=func(u)->float:
		u.body.drift=Vector3.ZERO
		u.body.impulse(u.body.position+Vector3(0,1,0),Vector3(3000,0,0))
		return u.body.drift.length()
	var soft_=push.call(w)
	learned("wasp_steady")
	ok("Wasp the steady: a part of every push is not felt",absf(push.call(w)/soft_-1.-float(tech.book.wasp_steady.gives.shake))<.01)
	tech.sides[0].half.wasp="wasp_eye"
	tech.perks.dress_all(0,"wasp")
	ok("or the big eye: sees farther, pushed as before",absf(tech.perks.sight(w)-1.-float(tech.book.wasp_eye.gives.sight))<.001 and w.body.steady==1. and tech.perks.sight(foe)==1.)
	# Viking
	learned("viking_close")
	var v=real(0,at+Vector2(0,5),"viking","smoky")
	var far=blow(foe,v)
	foe.m.p=v.pos()+Vector2(4,0)
	var near=blow(foe,v)
	ok("Viking close by: the nearer the shooter the tougher",absf(near-100.*(1.-float(tech.book.viking_close.gives.armour)))<.01 and far>near+15.,"%.0f from afar, %.0f close by"%[far,near])
	tech.sides[0].half.viking="viking_ram"
	tech.perks.dress_all(0,"viking")
	ok("the other half: blows are as they were",blow(foe,v)>=99.99)
	for u in [foe,w,v]: u.body.alive=false
	run(5.)
	var fell={}
	var hit=func(hull:String,face:=Vector2.LEFT)->float:
		var a=real(0,at+Vector2(-12,0),"viking","smoky")
		var b=sim.spawn_tank(1,[hull,"smoky",0,0],at,face)
		for u in [a,b]: u.c.look=1e9
		issue([b],{"type":"hold"},false,1)
		b.c.look=1e9
		a.body.cooldown=1e9
		b.body.cooldown=1e9
		var full=b.body.hp
		var own=a.body.hp
		a.m.prey=b.m
		a.m.go(b.m.p,.4)
		run(4.,func(): return a.c.rammed_at>0.)
		var most=[0.]
		run(1.2,Callable(),func(_dt): most[0]=maxf(most[0],PI if b.body.down else absf(b.body.roll)))
		fell[hull]=most[0]
		ok("the ram does not hurt the one who rams: "+hull,a.body.hp==own)
		var lost=full-b.body.hp
		for u in [a,b]: u.body.alive=false
		run(5.)
		print("  ram ",hull,": ",snappedf(lost,.1),", leaned ",snappedf(most[0],.01)," at ",snappedf(a.m.v.length(),.1))
		return lost
	var light=hit.call("wasp")
	var middle=hit.call("hunter")
	var heavy=hit.call("titan")
	ok("the ram: the lighter the worse, a heavier one feels nothing",light>middle and middle>10. and heavy==0.,"%.0f, %.0f, %.0f"%[light,middle,heavy])
	hit.call("wasp",Vector2.DOWN)
	ok("hit in the side a Wasp goes over",fell.wasp>1.,"%.1f"%fell.wasp)
	# a builder is lighter than a Viking M0, a harvester heavier: it feels the ram of the higher levels only. One run over dies between two steps, not in the middle of the round of the machines
	var ram=real(0,at+Vector2(-12,0),"viking","smoky")
	var worker=sim.spawn_worker(1,"builder",at,Vector2.LEFT)
	if worker:
		worker.hp_left=1.
		var truck=sim.spawn_worker(1,"harvester",at+Vector2(0,8),Vector2.LEFT)
		tech.perks.rammed(ram.m,truck.m,12.)
		ok("a Viking M0 does nothing to a harvester",tech.perks.blows.is_empty() and ram.c.rammed_at<0.)
		truck.m.mass=9999.
		ok("the real weight is asked, not the one for pushing",tech.perks.weight(truck.m)==2800.)
		sim.hurt(truck,1e6)
		var machines=sim.fleet.units.size()
		tech.perks.rammed(ram.m,worker.m,12.)
		ok("a rammed worker still stands while the machines are being driven",worker.alive and sim.fleet.units.size()==machines)
		run(.2)
		ok("and is gone a step later",not worker.alive and not sim.fleet.units.has(worker.m),"alive %s, machines %d of %d"%[worker.alive,sim.fleet.units.size(),machines])
	else: ok("a worker to run over",false)
	# Titan
	learned("titan_cover")
	var t=real(0,at,"titan","smoky")
	var mate=real(0,at+Vector2(4,0),"hunter","smoky")
	var lone=real(0,at+Vector2(-16,0),"hunter","smoky")
	foe=tank(1,at+Vector2(14,0),"smoky","hunter")
	t.body.hp=t.body.max_hp
	var share=float(tech.book.titan_cover.gives.share)
	var got=blow(foe,mate)
	ok("Titan takes a part of its neighbour's blow",absf(got-100.*(1.-share))<.01 and absf(t.body.max_hp-t.body.hp-100.*share*float(tech.perks.cfg.cover.felt))<.01,"%.0f and %.0f"%[got,t.body.max_hp-t.body.hp])
	ok("not of one that is far away",absf(blow(foe,lone)-100.)<.01)
	tech.sides[0].half.titan="titan_return"
	tech.perks.dress_all(0,"titan")
	ok("the other half covers nobody",absf(blow(foe,mate)-100.)<.01)
	var was=foe.body.hp
	var xp=t.c.earned
	blow(foe,t)
	ok("but pays back, without experience",absf(was-foe.body.hp-100.*float(tech.book.titan_return.gives.share))<.01 and t.c.earned==xp)

func test_revive():
	var p=purse()
	p.tier=2
	var at=arena
	learned("isida_revive")
	var i=real(0,at,"viking","isida")
	var mate=real(0,at+Vector2(8,0),"hunter","smoky",1)
	var foe=tank(1,at+Vector2(15,0),"smoky","hunter")
	for u in [i,mate,foe]: u.c.look=1e9
	mate.xp=300.
	mate.ups=1
	var used=p.used()
	var count=of("tank").size()
	mate.body.hp=1.
	sim.fight.damage(mate.body,50.,foe.c)
	run(.2)
	ok("the fallen one lies: its energy is kept for it",not mate.alive and of("tank").size()==count-1 and p.used()==used)
	run(5.)
	var back=of("tank").filter(func(u): return u!=i)
	ok("and drives again: the same machine with a part of its strength",back.size()==1 and back[0].type()=="hunter/smoky" and back[0].body.hull_mod==1 and back[0].xp>=300. and back[0].ups==1 and absf(back[0].body.hp/back[0].body.max_hp-float(tech.book.isida_revive.gives.hp))<.01 and p.used()==used,str(back.map(func(u): return [u.type(),u.body.hull_mod,u.xp,u.ups,u.body.hp/u.body.max_hp])))
	ok("where it fell",back and back[0].pos().distance_to(at+Vector2(8,0))<4.)
	sim.fight.damage(back[0].body,1000.,foe.c)
	run(6.)
	ok("not at once again: the Isida needs a rest",of("tank").size()==1 and p.used()<used)
	i.c.revive_at=0.
	var far=real(0,at+Vector2(-30,0),"hunter","smoky")
	far.m.p=i.pos()+Vector2(30,0)
	sim.fight.damage(far.body,1000.,foe.c)
	run(6.)
	ok("one that fell too far away is lost",of("tank").size()==1)
	var last=real(0,at+Vector2(8,0),"hunter","smoky")
	sim.fight.damage(last.body,1000.,foe.c)
	run(1.)
	sim.fight.damage(i.body,1000.,foe.c)
	run(6.)
	ok("the Isida fell meanwhile: nobody gets up, no energy is lost",of("tank").is_empty() and not p.reserved.keys().any(func(k): return k.begins_with("r")))

# ---------- 7: what a scout sees ----------
func test_scout():
	rich(1)
	purse(1).tier=2
	Senses.headless(sim)
	var lab=laboratory(1)
	study(lab,"open_hunter")
	run(1.)
	ok("nobody near: nothing is known of the laboratory",not sim.visible_to(0,lab) and tech.unit_view(lab).get("section","")=="" and not sim.vision.remembered(0).has(lab.id))
	var spy=real(0,lab.at+lab.at.direction_to(Vector2.ZERO)*16.,"wasp","smoky")
	spy.c.look=1e9
	spy.body.max_hp=1e6
	spy.body.hp=1e6
	run(1.)
	ok("a scout sees the red lamp and nothing else",sim.visible_to(0,lab) and tech.unit_view(lab)=={"section":"hulls"},str(tech.unit_view(lab)))
	issue([lab],{"type":"cancel"},false,1)
	study(lab,"open_twins")
	run(1.)
	ok("another section, another lamp",tech.unit_view(lab)=={"section":"guns"})
	issue([hq(1)],{"type":"research"},false,1)
	run(8.)
	ok("the headquarters of the enemy grows with the study of T3",absf(tech.grown(1)-1.-8./75.)<.01,"%.2f"%tech.grown(1))
	var eye=real(0,hq(1).at+hq(1).get_meta("front")*18.,"wasp","smoky")
	eye.c.look=1e9
	run(1.)
	var kept=sim.vision.remembered(0)[hq(1).id].info.grown
	for u in [spy,eye]: u.body.alive=false
	run(10.)
	ok("in the fog it stays as tall as it was seen",tech.grown(1)>kept+.1 and absf(sim.vision.remembered(0)[hq(1).id].info.grown-kept)<.02,"%.2f, really %.2f"%[sim.vision.remembered(0)[hq(1).id].info.grown,tech.grown(1)])
	issue([lab],{"type":"cancel"},false,1)
	study(lab,"open_viking")
	run(1.)
	ok("back in the fog: the lamp as it was seen the last time",not sim.visible_to(0,lab) and tech.unit_view(lab)=={"section":"guns"} and tech.section(lab)=="hulls",str(tech.unit_view(lab)))
	var gate=put(1,"factory",cell("factory",1))
	ok("what a foreign factory makes is not told",tech.unit_view(gate)=={})

# ---------- 8: the bot ----------
func test_bot():
	var Bot=preload("res://rts/bot/bot.gd")
	Senses.headless(sim)
	var bot=Bot.join(sim,0,"medium",3,"tech")
	# the third factory and the second builder have their own lines below: with them on, both stand long before those
	bot.cfg.hoard=bot.cfg.hoard.merged({"on":false},true)
	bot.cfg.hand=bot.cfg.hand.merged({"on":false},true)
	bot.judged=1e9             # an empty base over there is no reason to change the plan, nor to win at once
	bot.book.t2.on=false       # the laboratory is asked about here: T2 by the clock, at once, not when an army is there
	hq(1).full=1e9
	hq(1).hp_left=1e9
	for q in ["builder","harvester","harvester"]: sim.spawn_worker(0,q,hq().at+hq().get_meta("front")*12.,hq().get_meta("front"))
	# nothing to mine on the bare ground: the elements are a gift, what the study of T2 costs and 45 for the laboratory
	var t2:Dictionary=sim.econ.tier.research["2"]
	rich(0,900.,45.+float(t2.elements))
	var seen={}
	# 480 s: T2 takes its own time, and meanwhile the builder puts up what the money piling up asks for
	run(480.,func(): return tech.sides[0].done.size()>=3,func(_dt): for u in of("laboratory"): seen[u.id]=u)
	ok("with T2 it puts up one laboratory",purse().tier>=2 and seen.size()==1,"T%d, %d of them at %.0f s"%[purse().tier,seen.size(),sim.clock])
	ok("and opens what its list of machines needs",tech.sides[0].done.keys().all(func(id): return id in bot.study.wishes() or tech.known(0,id)) and tech.sides[0].done.size()>=3,str([bot.study.title,tech.sides[0].done.keys()]))
	rich(0,1500.,300.)
	# one of the three has its gun at M2: that is all the perk asks for, no damage is waited for
	for i in 3: real(0,hq().at+hq().get_meta("front")*22.+Vector2(i*4,0),"wasp","smoky",2 if i==0 else 0)
	# 420 s: the level of T3 falls inside this wait now, and its machines are opened ahead of the halves
	run(420.,func(): return tech.sides[0].half.has("smoky") and tech.sides[0].half.has("separator"))
	ok("takes a perk of what it has",tech.sides[0].half.has("smoky"),str(tech.sides[0].half))
	ok("and never both halves",not (tech.known(0,"smoky_crit") and tech.known(0,"smoky_reload")))
	# The pair of the separator stands after the perks of every machine the bot happens to have, and which those are turns on
	# timing: with the houses of build 13 it has more kinds and the gift of elements ends before the separator. There is nothing
	# to mine here, so the elements are given once more.
	if not tech.sides[0].half.has("separator"):
		rich(0,1500.,300.)
		run(600.,func(): return tech.sides[0].half.has("separator"))
	run(90.,func(): return of("separator").any(func(b): return tech.fit(b)!=""))
	ok("rebuilds its buildings",of("separator").any(func(b): return tech.fit(b)!=""))
	var made=of("tank").filter(func(u): return u.body.hull_mod>=1)
	ok("makes machines of the new level and of the new list",made.size()>0 and of("tank").any(func(u): return not u.body.hull_type in ["wasp","hornet"]),str(of("tank").map(func(u): return u.type()+" M%d"%u.body.hull_mod)))
	# rich and with all its gates at work it builds more of them; poor it does not
	bot.cfg.hoard=bot.cfg.hoard.merged({"on":true},true)
	rich(0,4000.,0.)
	# nobody falls here, so the army would stop at the ceiling of the grid: room for it, that the gates are what holds it back
	purse().tier=3
	while purse().plants<9: put(0,"powerplant",cell("powerplant"))
	bot.base.rich_since=INF
	var from=[INF,INF]       # when the pile was noticed, when a factory was wished for
	run(100.,func(): return from[1]<INF,func(_dt):
		if bot.base.rich_since<INF and from[0]==INF: from[0]=sim.clock
		if from[1]==INF and bot.base.needs_gate(): from[1]=sim.clock)
	ok("minerals lie there for forty seconds and all gates are at work: a third factory is wanted",of("factory").size()==2 and absf(from[1]-from[0]-40.)<8.,"after %.0f s, %d factories stand"%[from[1]-from[0],of("factory").size()])
	bot.base.no_room.factory=sim.clock+10.
	ok("no place for it: the rest of the building goes on",not bot.base.needs_gate())
	bot.base.no_room.clear()
	bot.cfg.hoard.on=false
	ok("switched off: never",not bot.base.needs_gate())
	# "duel": as many sides as began the match, whoever is still standing
	bot.cfg.hoard.on="duel"
	bot.base.rich_since=0.
	var two=sim.sides
	ok("of two sides the third factory is wanted",two.size()==2 and bot.base.needs_gate())
	sim.sides=two+two
	ok("of four sides, two against two too, it is not",not bot.base.needs_gate())
	sim.sides=two+two.slice(0,1)
	ok("and of three it is not",not bot.base.needs_gate())
	sim.sides=two
	var set_=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")).levels
	ok("the game itself is set to it, a beginner has none",["hoard","hand"].all(func(k): return str(set_.medium[k].on)=="duel" and not set_.easy[k].on))
	# the only builder at work and the grid full below its ceiling: a second one, and never without a reason.
	# How many machines the bot has made by now is chance: the army is cut until there is room under the ceiling.
	for u in of("tank"):
		if purse().used()<=purse().cap()-40: break
		sim.fall(u)
	bot.cfg.hand.on=true
	var p_=purse()
	var kept=[p_.plants,p_.minerals]
	p_.minerals=1000.
	while p_.spare()>=int(bot.cfg.hand.spare) and p_.plants>1: p_.plants-=1
	var crew=of("builder")
	var orders=crew.map(func(u): return u.order)
	for u in crew: u.order={"type":"build"}
	ok("grid full, builder busy, money there: one more builder is wanted",crew.size()>0 and p_.supply()<p_.cap() and bot.base.needs_hand(),"%d builders, %d of %d"%[crew.size(),p_.used(),p_.supply()])
	p_.minerals=100.
	ok("not without money",not bot.base.needs_hand())
	p_.minerals=1000.
	bot.cfg.hand.on="duel"
	sim.sides=two+two
	ok("not between four",not bot.base.needs_hand())
	sim.sides=two
	for u in crew: u.order={"type":"idle"}
	ok("not while a builder is free",not bot.base.needs_hand())
	for u in crew: u.order={"type":"build"}
	ok("busy again: wanted again",bot.base.needs_hand())
	while p_.spare()<int(bot.cfg.hand.spare): p_.plants+=1
	ok("not while there is energy to spare",p_.supply()<p_.cap() and not bot.base.needs_hand(),"%d of %d, ceiling %d"%[p_.used(),p_.supply(),p_.cap()])
	p_.plants=kept[0]
	for i in crew.size(): crew[i].order=orders[i]
	p_.minerals=kept[1]
	bot.cfg.hoard.on=true
	purse().spent+=purse().minerals-200.
	purse().minerals=200.
	ok("without the pile no more of them",not bot.base.needs_gate() and bot.base.rich_since==INF)
	# both halves are tried: over many matches neither is a rarity
	var took={}
	for seed_ in 40:
		bot.rng.seed=seed_
		bot.styles=[[0.,["rush","economy","tech"][seed_%3]]]
		var s_=preload("res://rts/bot/study.gd").new(bot)
		for of_ in s_.cfg.halves: took[s_.half_of(of_)]=took.get(s_.half_of(of_),0)+1
	ok("either half of every pair is taken in a quarter of matches at least",took.size()==bot.study.cfg.halves.size()*2 and took.values().min()>=10,str(took))
	books("the bot")

# ---------- the same twice, and what it costs ----------
func brawl(perks:bool)->Array:
	for pair in [[sim.rng,1],[sim.fleet.rng,2],[sim.fight.rng,3]]: pair[0].seed=pair[1]
	for of_ in tech.book.values(): if perks and of_.kind=="perk": tech.sides[hash(of_.id)%2].half[of_.of]=of_.id
	for team in 2:
		purse(team).tier=3
		purse(team).plants=9
		var kits=[["wasp","smoky"],["viking","isida"],["titan","thunder"],["viking","smoky"],["hunter","railgun"],["viking","twins"],["titan","smoky"],["wasp","railgun"],["hunter","smoky"],["viking","isida"]]
		var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
		for i in kits.size(): sim.spawn_tank(team,[kits[i][0],kits[i][1],2,2],arena-dir*(16.+i/5*4.)+Vector2(0,(i%5-2)*3.6),dir)
		issue(of("tank",team),{"type":"attack_move","point":arena+dir*12.},false,team)
	var t=Time.get_ticks_usec()
	var print_=[]
	var steps=0
	for i in 8:
		run(5.)
		steps+=150
		print_.append(hash(sim.units.values().map(func(u): return [u.id,u.pos(),u.hp()])))
	return [print_,(Time.get_ticks_usec()-t)/float(steps),sim.units.values().filter(func(u): return u.c!=null).size()]
func again():
	await close()
	open("bare")
	tech=works.tech
	waves()
	tech.free=false
	sim.drones.on=false
func test_repeat():
	var a=brawl(true)
	await again()
	var b=brawl(true)
	ok("ten against ten with every perk goes the same way twice",a[0]==b[0],str(a[0].slice(0,3)))
	await again()
	var c=brawl(false)
	print("  a step of the match: ",snappedf(minf(a[1],b[1]),1.)," us with the perks, ",snappedf(c[1],1.)," us without; left ",a[2]," and ",c[2])

# ---------- the second wave of perks ----------
func swap(of_:String,id:String):
	tech.sides[0].half[of_]=id
	tech.perks.dress_all(0,of_)
func gives(id:String,key:String)->float: return float(tech.book[id].gives[key])

func test_guns2():
	var at=arena
	var foe=tank(1,at+Vector2(10,0),"smoky","hunter")
	foe.c.look=1e9
	purse().tier=3
	for q in [["freeze",2],["shotgun",3],["vulcan",3],["hornet",2],["hunter",2],["mammoth",3]]:
		var pair=tech.book.values().filter(func(it): return it.kind=="perk" and it.of==q[0])
		ok("on the list: "+q[0],pair.size()==2 and pair[0].rival==pair[1].id and pair.all(func(it): return it.tier==q[1] and it.price=={"elements":40,"minerals":0} and it.time==50.) and item(pair[0].id).count.want==2)
	# Freeze
	var f=real(0,at,"hunter","freeze")
	f.c.look=1e9
	learned("freeze_brittle")
	var freeze_through=func():
		foe.body.heat=0.
		sim.fight.stream(f.c,foe.body,false,3.)
	var other=real(0,at+Vector2(0,5),"hunter","smoky")
	other.c.look=1e9
	ok("a warm one takes a blow as it is",absf(blow(other,foe)-100.)<.01)
	freeze_through.call()
	ok("Freeze, brittle: frozen through it takes more from anybody",foe.body.heat==-1. and absf(blow(other,foe)-100.*(1.+gives("freeze_brittle","damage")))<.01,"%.1f"%blow(other,foe))
	foe.body.heat=-.5
	ok("half frozen, half as much more",absf(blow(other,foe)-100.*(1.+gives("freeze_brittle","damage")*.5))<.01)
	var thaw=func()->float:
		freeze_through.call()
		for i in 30: sim.fight.thermal(foe.c,DT)
		return 1.+foe.body.heat
	var usual=thaw.call()
	swap("freeze","freeze_deep")
	var slow=thaw.call()
	ok("or slow to thaw: that much later, and brittle no more",absf(slow/usual-1.+gives("freeze_deep","thaw"))<.02 and absf(blow(other,foe)-100.)<.01,"%.3f against %.3f"%[slow,usual])
	foe.body.heat=0.
	# Hammer
	var h=real(0,at+Vector2(0,-5),"hunter","shotgun")
	h.c.look=1e9
	learned("shotgun_last")
	h.body.shells=2
	var first=blow(h,foe)
	h.body.shells=0
	var last=blow(h,foe)
	ok("Hammer: only the last shell of the clip is stronger",absf(first-100.)<.01 and absf(last-100.*(1.+gives("shotgun_last","damage")))<.01,"%.0f and %.0f"%[first,last])
	var clip=float(Tank.rules.types.shotgun.levels[0].charge)
	ok("its clip takes as long as ever",h.body.stats.charge==clip)
	swap("shotgun","shotgun_clip")
	ok("or a clip filled sooner",absf(h.body.stats.charge-clip*(1.+gives("shotgun_clip","charge")))<.001 and absf(blow(h,foe)-100.)<.01,"%.2f s instead of %.2f"%[h.body.stats.charge,clip])
	# Vulcan
	var v=real(0,at+Vector2(-5,0),"hunter","vulcan")
	v.c.look=1e9
	learned("vulcan_fury")
	var cold=blow(v,foe)
	v.body.heat=.3
	var hot=blow(v,foe)
	v.body.heat=0.
	ok("Vulcan: overheated it hits harder",absf(cold-100.)<.01 and absf(hot-100.*(1.+gives("vulcan_fury","damage")))<.01,"%.0f and %.0f"%[cold,hot])
	var limit=float(Tank.rules.types.vulcan.levels[0].time_to_overheat)
	ok("and heats up as ever",v.body.stats.time_to_overheat==limit)
	swap("vulcan","vulcan_cool")
	ok("or fires longer before it",absf(v.body.stats.time_to_overheat-limit*(1.+gives("vulcan_cool","time")))<.001)
	ok("guns.json is untouched",Tank.rules.types.vulcan.levels[0].time_to_overheat==limit and Tank.rules.types.shotgun.levels[0].charge==clip)
	# walls feel it as well: the same door for both
	swap("shotgun","shotgun_last")
	h.body.shells=0
	ok("the last shell counts at walls too",absf(tech.perks.edge(h.c,false)-1.-gives("shotgun_last","damage"))<.001)
	# a drone is no building and no tank, and a half of a gun has to do with it as well (24.12: the shot of a Hammer with one was lost)
	sim.drones.on=true
	run(.2)
	for of_ in ["shotgun","freeze"]:
		tech.sides[0].half[of_]={"freeze":"freeze_brittle","shotgun":"shotgun_last"}[of_]
		var d=sim.drones.of(1)[0]
		d.hp_left=float(sim.drones.cfg.hp)
		var gun=real(0,d.pos()+Vector2(6,0),"viking",of_)
		run(12.,func(): return d.hp_left<d.full or not d.alive)
		ok("%s with a half hurts a drone"%of_,gun.c.gun_half!="" and (d.hp_left<d.full or not d.alive),"%.1f of %.0f"%[d.hp_left,d.full])
		sim.fight.damage(gun.body,1e6,null)
		sim.drones.wait.clear()
		run(1.)
	sim.drones.on=false

func test_hulls2():
	var at=arena
	var foe=tank(1,at+Vector2(10,0),"smoky","hunter")
	foe.c.look=1e9
	# Hornet
	var h=real(0,at,"hornet","smoky")
	h.c.look=1e9
	learned("hornet_dodge")
	h.m.v=Vector2.ZERO
	var still=blow(foe,h)
	h.m.v=Vector2(h.m.top,0)
	var quick=blow(foe,h)
	h.m.v=Vector2.ZERO
	ok("Hornet: at full speed it takes less, standing as much as any",absf(still-100.)<.01 and absf(quick-100.*(1.-gives("hornet_dodge","armour")))<.01,"%.0f and %.0f"%[still,quick])
	var water=sim.fleet.water
	var grass=spot(func(p): return sim.stage.map.footing(p)=="grass" and not water.paved(p) and not water.at(p))
	var ford=spot(func(p): return water.at(p))
	var road=spot(func(p): return water.paved(p) and not water.at(p) and sim.stage.map.footing(p)=="road")
	var pace=func(p:Vector2)->float:
		h.m.p=p
		for i in 120: water.step(h.m,DT)
		return h.m.wade
	var was=[grass,ford,road].map(pace)
	swap("hornet","hornet_rover")
	var now=[grass,ford,road].map(pace)
	ok("or goes anywhere: grass like a road, water like dry land",absf(was[0]-1.)<.01 and absf(was[1]-.8)<.01 and absf(now[0]-1.-gives("hornet_rover","speed"))<.01 and absf(now[1]-1.)<.01 and absf(now[2]-was[2])<.01,str([was,now]))
	h.m.p=at
	sim.fleet.place(h.m)
	# Hunter
	var u=real(0,at+Vector2(0,5),"hunter","smoky")
	u.c.look=1e9
	var knock=func()->Array:
		u.body.yaw_kick=0.
		u.body.pitch_rate=0.
		u.body.drift=Vector3.ZERO
		u.body.impulse(u.body.position+Vector3(.5,1.5,.8),Vector3(3000,0,3000))
		var out=[absf(u.body.yaw_kick),absf(u.body.pitch_rate),u.body.drift.length()]
		u.body.yaw_kick=0.
		u.body.pitch_rate=0.
		u.body.omega=0.
		u.body.drift=Vector3.ZERO
		return out
	var a=knock.call()
	learned("hunter_aim")
	var b=knock.call()
	var left_=1.+gives("hunter_aim","shake")
	ok("Hunter: a hit throws the aim off less, but still does",absf(b[0]/a[0]-left_)<.01 and absf(b[1]/a[1]-left_)<.01 and left_>0.,"%.2f and %.2f"%[b[0]/a[0],b[1]/a[1]])
	ok("the push itself is the same",absf(b[2]-a[2])<.001)
	swap("hunter","hunter_agile")
	var base=Tank.cfg.hulls.hunter["0"]
	var k=1.+gives("hunter_agile","turn")
	ok("or turns, starts and stops quicker, no faster at full speed",absf(u.body.h.turnAcceleration/base.turnAcceleration-k)<.001 and absf(u.body.h.acceleration/base.acceleration-k)<.001 and absf(u.m.turn/base.maxTurnSpeed-k)<.001 and u.m.top==base.maxSpeed and u.body.firm==1.)
	tech.perks.dress_all(0,"hunter")
	ok("dressing twice changes nothing",absf(u.body.h.acceleration/base.acceleration-k)<.001)
	# Mammoth
	var m=real(0,at+Vector2(0,-6),"mammoth","smoky")
	m.c.look=1e9
	var top=m.m.top
	learned("mammoth_march")
	ok("Mammoth on the march: faster, no tougher",absf(m.m.top/top-1.-gives("mammoth_march","speed"))<.001 and m.body.h.maxSpeed==m.m.top and absf(blow(foe,m)-100.)<.01)
	var i=real(0,at+Vector2(5,-6),"viking","isida")
	i.c.look=1e9
	var mend=func()->float:
		m.body.hp=100.
		sim.fight.stream(i.c,m.body,true,1.)
		return m.body.hp-100.
	var full=mend.call()
	swap("mammoth","mammoth_coffin")
	ok("or a coffin on tracks: it crawls and swallows more",absf(m.m.top/top-1.-gives("mammoth_coffin","speed"))<.001 and absf(blow(foe,m)-100.*(1.-gives("mammoth_coffin","armour")))<.01,"%.1f m/s"%m.m.top)
	ok("and Isida mends it half as well",absf(mend.call()/full-1.-gives("mammoth_coffin","heal"))<.01,"%.1f of %.1f"%[mend.call(),full])
	ok("physics.json is untouched",Tank.cfg.hulls.mammoth["0"].maxSpeed==top)

func spot(fits:Callable)->Vector2:
	for r in range(0,90,3):
		for k in 24:
			var p=Vector2.from_angle(TAU*k/24.)*r
			if sim.field.space(p)>2. and fits.call(p): return p
	return Vector2.INF

# ---------- what of it is to be seen on the buildings ----------
func test_looks():
	var State=preload("res://rts/house_state.gd")
	rich()
	purse().tier=2
	while purse().plants<4: put(0,"powerplant",cell("powerplant"))
	var gate=put(0,"factory",cell("factory"))
	var sep=put(0,"separator",cell("separator"))
	var looks=works.looks
	var seen=func(u)->Dictionary:
		looks.show(u)
		return State.of(u.body)
	ok("a plain factory wears nothing",seen.call(gate)=={})
	# Build 13: with the models of our own the headquarters of T2 is another house and wears no storeys (house_looks.gd);
	# the public copy of the project goes without it, and there the older house grows them.
	var young:bool=seen.call(hq())!=null and hq().body.has_method("young") and hq().body.young()
	var at2:Dictionary={} if young else {"tier_2":1.}
	ok("the headquarters of T2 shows it",seen.call(hq())==at2 and (not young or hq().body.tier==2),"tier %d, %s"%[hq().body.tier,State.of(hq().body)])
	issue([hq()],{"type":"research"})
	run(30.)
	var half=seen.call(hq())
	if young:
		ok("T3 under study: the house of T2 stands as it is",half=={} and hq().body.tier==2,"tier %d, %s"%[hq().body.tier,half])
	else:
		ok("T3 under study: the antenna is on its way",half.tier_2==1. and absf(half.tier_3-30./75.)<.03,str(half))
	issue([hq()],{"type":"cancel"})
	if not young: ok("given up: it sinks back",seen.call(hq()).get("tier_3",1.)==0.)
	sim.clock+=2.
	looks.step()
	ok("and is gone",State.of(hq().body)==at2,str(State.of(hq().body)))
	learned("factory_m1")
	learned("factory_belt")
	issue([gate],{"type":"pace","to":1})
	ok("M1 and the pace are on the factory, the pair not before it is built in",seen.call(gate)=={"factory_m1":1.,"fast":1.},str(State.of(gate.body)))
	issue([gate],{"type":"refit"})
	run(10.)
	var mid=seen.call(gate)
	ok("under the refit the half grows",absf(mid.refit-.5)<.04 and absf(mid.factory_belt-.5)<.04,str(mid))
	run(11.)
	issue([gate],{"type":"pace","to":-1})
	ok("then it stands, the refit is over, the factory is slowed",seen.call(gate)=={"factory_m1":1.,"factory_belt":1.,"slow":1.},str(State.of(gate.body)))
	learned("separator_minerals")
	issue([sep],{"type":"refit"})
	run(20.2)
	ok("the separator has its own",seen.call(sep)=={"separator_minerals":1.},str(State.of(sep.body)))
