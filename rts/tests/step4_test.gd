extends "res://rts/tests/economy_test.gd"
# The buildings of T3 (brief 92), a part for each: auto/run.ps1 check_step4 [part,part]
const PARTS=["build","workshop","market","reactor","held","blast","out","shield","perks","common","bot","leave","repeat"]
const Match=preload("res://rts/match.gd")
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const RULES={"workshop":[30.,120.,40.,4],"market":[0.,120.,30.,4],"reactor":[20.,100.,30.,0],"shield":[40.,150.,40.,6]}      # elements, minerals, seconds, energy
var late
var heard=[]

func go():
	await stage()
	Match.forced=["green","yellow"]
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		if not has_method("test_"+name):
			print("BAD no such part: ",name)
			quit(1)
			return
		fresh()
		if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func fresh(kind:="bare"):
	open(kind)
	late=works.late
	late.free=false                 # bare ground, but with the rules of a real match
	works.tech.free=false
	if OS.get_environment("RTS_BREAK")=="numbers": spoil()
	heard=[]
	late.event.connect(func(team,what,_u): heard.append([team,what]))
	sim.drones.on=false
	for team in 2: purse(team).tier=3
	for team in 2: rich(team,3000.,300.)

# Every number wrong: whatever still says PASS then does not look at numbers. RTS_BREAK=numbers auto/run.ps1 check_step4
func spoil():
	for type in RULES:
		sim.econ.price[type]=70
		sim.econ.elements[type]=11
		sim.econ.time[type]=20
		sim.econ.energy[type]=2
		sim.econ.tier.building[type]=2
	late.cfg.workshop.on=false
	late.cfg.market.merge({"charges":5,"refill":25,"elements":{"minerals":50,"elements":4},"minerals":{"elements":2,"minerals":30}},true)
	late.cfg.reactor.merge({"radius":40,"speed":1.1,"time":50,"warn":5},true)
	late.cfg.reactor.chill={"speed":.6,"time":15}
	late.cfg.reactor.blast={"core":2,"radius":28,"rim":.05,"building":300,"machine":30}
	late.cfg.shield.merge({"tanks":3,"strength":90,"pause":20,"life":30},true)

func near(a:float,b:float,slack:=.01)->bool: return absf(a-b)<=slack
# A finished building with its wall `gap` metres from the wall of another one.
func beside(b,type:String,gap:float,dir:=Vector2.RIGHT,team:=0):
	var u=works.raise_building(team,type,b.at+dir*(b.half+gap+float(sim.econ.size[type][0])),0.,purse(team).price(type))
	u.progress=1.
	u.hp_left=u.full
	u.seen_hp=u.full
	u.body.set_build_progress(1.)
	works.finished_building(u)
	return u
func plants(n:int,team:=0): purse(team).plants+=n

# ---------- prices, time, energy, level, the switches ----------
func test_build():
	plants(8)
	for type in RULES:
		var q=RULES[type]
		var c=cell(type)
		purse().tier=2
		var why=works.build.can_build(0,type,c)
		purse().tier=3
		var b=builder(works.build.centre(c)+Vector2(14,0))
		var p=purse()
		var was=[p.elements,p.minerals,p.used()]
		var r=issue([b],{"type":"build","what":type,"cell":c})
		var from=[-1.]
		run(150.,func(): return of(type).any(func(u): return u.progress>=1.),func(_dt): if from[0]<0. and of(type).any(func(u): return u.progress>0.): from[0]=sim.clock)
		var u=of(type)[0] if of(type) else null
		ok("%s: only on T3"%type,why=="Нужен T3",why)
		ok("%s: %d elements, %d minerals, %d energy"%[type,q[0],q[1],q[3]],u!=null and near(was[0]-p.elements,q[0]) and near(was[1]-p.minerals,q[1]) and p.used()-was[2]==q[3],"%s %.1f %.1f %d"%[r.reason,was[0]-p.elements,was[1]-p.minerals,p.used()-was[2]])
		ok("%s: %d s of building"%[type,q[2]],u!=null and near(sim.clock-from[0],q[2],1.5),"%.1f"%(sim.clock-from[0]))
		if u==null: continue
		was=[p.elements,p.minerals,p.used()]
		issue([u],{"type":"demolish"})
		ok("%s: taken down, half of both prices comes back"%type,not u.alive and near(p.elements-was[0],q[0]*.5) and near(p.minerals-was[1],q[1]*.5) and p.used()==was[2]-q[3],"%.1f %.1f"%[p.elements-was[0],p.minerals-was[1]])
		# a site given up: three quarters
		was=[p.elements,p.minerals]
		p.elements=0.
		if q[0]>0.: ok("%s: without elements it is refused"%type,works.build.can_build(0,type,cell(type)).contains("элемент"))
		p.elements=was[0]
		late.cfg[type].on=false
		ok("%s: switched off there is no such building"%type,works.build.can_build(0,type,cell(type))!="" and cell(type).x==-999)
		late.cfg[type].on=true
		b.queue.clear()
		sim.forget(b)
		sim.fleet.remove(b.m)
	books("late buildings")

# ---------- the workshop ----------
func test_workshop():
	var t=tank(0,arena,"smoky","hunter",2,false)
	t.xp=100000.
	run(.2)
	var r=issue([t],{"type":"upgrade","part":"hull"})
	ok("T3 without a workshop: M2 is the ceiling, and why",t.body.hull_mod==2 and works.top_mod(0)==2 and r.reason=="M3 откроет оружейный цех",r.reason)
	var w=beside(hq(),"workshop",30.)
	ok("the workshop of one side opens nothing to the other",works.top_mod(0)==3 and works.top_mod(1)==2)
	t.xp=100000.
	run(.2)
	r=issue([t],{"type":"upgrade","part":"hull"})
	ok("with it: M3",t.body.hull_mod==3,r.reason)
	ok("the workshop hears of every new M3",heard==[[0,"m3"]],str(heard))
	issue([w],{"type":"demolish"})
	t.xp=100000.
	run(.2)
	r=issue([t],{"type":"upgrade","part":"gun"})
	ok("gone: the M3 that was reached stays, no new one",t.body.hull_mod==3 and t.body.turret_mod==2 and works.top_mod(0)==2,"%d %d %s"%[t.body.hull_mod,t.body.turret_mod,r.reason])
	# asked for every tank twice a step: the answer must not be a search through the whole match
	for i in 60: tank(i%2,arena+Vector2(i%10*4-20,i/10*4-12),"smoky","wasp",2,false).c.look=1e9
	var since=Time.get_ticks_usec()
	for i in 1000: works.top_mod(i%2)
	var spent=Time.get_ticks_usec()-since
	ok("the ceiling is known at once, however many machines there are",spent<8000,"%.1f us an answer"%(spent/1000.))
	purse().tier=2
	beside(hq(),"workshop",30.)
	ok("a workshop does not lift the ceiling of T2",works.top_mod(0)==2)
	purse().tier=3
	# a side behind gets one level more than it would have (comeback.gd), never over M3
	for u in of("workshop"): sim.forget(u)
	var tops=[]
	for q in [[1,0],[2,0],[3,0],[1,1],[2,1],[3,1]]:
		purse().tier=q[0]
		sim.comeback.level[0]=q[1]
		tops.append(works.top_mod(0))
	sim.comeback.level[0]=0
	purse().tier=3
	ok("without a workshop: M1, M2, M2 by tiers; with help M2, M3, M3",tops==[1,2,2,2,3,3],str(tops))
	beside(hq(),"workshop",30.)
	late.cfg.workshop.on=false
	for u in of("workshop"): sim.forget(u)
	ok("switched off: M3 as it was before",works.top_mod(0)==3)
	late.cfg.workshop.on=true

# ---------- the trade centre ----------
func test_market():
	var p=purse()
	ok("no centre, no trade",late.trade.can(0,"elements")=="Нужен Торговый центр")
	plants(4)
	var m=beside(hq(),"market",30.)
	var was=[p.minerals,p.elements]
	var trade=func(to): return issue([m],{"type":"trade","to":to})
	trade.call("elements")
	ok("60 minerals give 3 elements",near(was[0]-p.minerals,60.) and near(p.elements-was[1],3.),"%.1f %.1f"%[was[0]-p.minerals,p.elements-was[1]])
	was=[p.minerals,p.elements]
	trade.call("minerals")
	ok("3 elements give 20 minerals",near(p.minerals-was[0],20.) and near(was[1]-p.elements,3.),"%.1f %.1f"%[p.minerals-was[0],was[1]-p.elements])
	trade.call("elements")
	var r=trade.call("elements")
	ok("three charges, the fourth deal waits and says how long",late.trade.charges(0)==0 and r.done.is_empty() and r.reason.begins_with("Заряды кончились: следующий через 40 с"),r.reason)
	var second=beside(m,"market",8.)
	ok("a second centre adds no charge",late.trade.charges(0)==0 and issue([second],{"type":"trade","to":"elements"}).done.is_empty())
	run(39.)
	ok("39 s: none is back",late.trade.charges(0)==0)
	run(1.5)
	ok("40 s: each has a clock of its own, all three are back",late.trade.charges(0)==3,str(late.trade.waiting[0]))
	p.minerals=59.
	p.start_minerals+=59.-p.balance()
	ok("short of minerals: refused",trade.call("elements").reason=="Не хватает 1 минералов" and late.trade.charges(0)==3)
	p.minerals=500.
	trade.call("elements")
	for u in [m,second]: issue([u],{"type":"demolish"})
	run(50.)
	ok("without a centre no charge comes back",late.trade.charges(0)==2)
	ok("the other side has its own three",late.trade.charges(1)==3)

# ---------- the reactor ----------
func test_reactor():
	var r_=beside(hq(),"reactor",40.)
	var f=beside(r_,"factory",15.)
	var lab=beside(r_,"laboratory",15.,Vector2.LEFT)
	var out=beside(r_,"separator",19.,Vector2.DOWN)
	var foe=beside(r_,"factory",15.,Vector2.UP,1)
	plants(6)
	plants(6,1)
	run(.5)
	ok("it lights only when told",not late.drive.burning(r_) and works.tech.speed(f)==1.)
	ok("lit",issue([r_],{"type":"ignite"}).done==[r_] and late.drive.burning(r_))
	run(.5)
	ok("+40 % for the own buildings around",near(works.tech.speed(f),1.4) and near(works.tech.speed(lab),1.4),"%.2f %.2f"%[works.tech.speed(f),works.tech.speed(lab)])
	ok("not beyond the circle and not for the enemy",works.tech.speed(out)==1. and works.tech.speed(foe)==1.,"%.2f %.2f"%[works.tech.speed(out),works.tech.speed(foe)])
	issue([f],{"type":"pace","to":1})
	ok("with +20 % of its own: the greater one, not both",int(f.job.pace)==1 and near(works.tech.speed(f),1.4),"%.2f"%works.tech.speed(f))
	# a study of 15 s goes by in 15/1.4
	issue([lab],{"type":"study","what":"open_hunter"})
	var t=run(20.,func(): return lab.job.queue.is_empty())
	ok("a study is really quicker: 15 s in 10.7",near(t,15./1.4,.2),"%.2f"%t)
	ok("it cannot be put out or taken down",issue([r_],{"type":"demolish"}).reason=="Реактор уже не остановить" and issue([r_],{"type":"ignite"}).reason=="Реактор уже горит" and r_.alive)
	ok("danger grows",late.drive.view(r_).left<90. and late.drive.view(r_).left>60.)
	var r={}
	var notes=[]
	sim.note.connect(func(team,text): notes.append([team,text]))
	var burned=[0.]
	run(95.,func(): return not r_.alive,func(_dt): if r_.alive: burned[0]=r_.job.fire)
	ok("after 90 s it blows up",not r_.alive and near(burned[0],90.,.1),"%.2f"%burned[0])
	ok("fifteen seconds before its side is warned, only it",notes.size()>0 and notes[0][0]==0 and "15 секунд" in notes[0][1] and not notes.any(func(q): return q[0]==1),str(notes))
	ok("what it drove is overheated: a quarter of the speed",near(works.tech.speed(lab),.25) and near(works.tech.speed(f),.3),"%.3f %.3f"%[works.tech.speed(lab),works.tech.speed(f)])
	ok("what it did not reach is not",works.tech.speed(out)==1. and works.tech.speed(foe)==1.)
	run(44.)
	ok("44 s: still",works.tech.speed(lab)<.5)
	run(1.5)
	ok("45 s: over",near(works.tech.speed(lab),1.) and near(works.tech.speed(f),1.2),"%.2f %.2f"%[works.tech.speed(lab),works.tech.speed(f)])
	# the yellow side cools better
	sim.traits.of_team[1]=sim.traits.book().yellow        # bare ground knows no factions
	var y=beside(hq(1),"reactor",40.,Vector2.LEFT,1)
	var yf=beside(y,"factory",17.,Vector2.LEFT,1)
	r=issue([y],{"type":"ignite"},false,1)
	run(.5)
	sim.fall(y)
	ok("yellow: overheated by a tenth less",near(works.tech.speed(yf),1.-.75*.9),"%.3f"%works.tech.speed(yf))
	# the switch
	late.cfg.reactor.on=false
	ok("switched off: it does not light",issue([beside(hq(),"reactor",70.)],{"type":"ignite"}).done.is_empty())
	late.cfg.reactor.on=true

# Held back for half of the energy: the reactor leaves such a building alone.
func test_held():
	plants(6)
	var r_=beside(hq(),"reactor",40.)
	var f=beside(r_,"factory",15.)
	var lab=beside(r_,"laboratory",15.,Vector2.LEFT)
	var sep=beside(r_,"separator",14.,Vector2.DOWN)
	for b in [f,lab]: issue([b],{"type":"pace","to":-1})
	issue([r_],{"type":"ignite"})
	run(1.)
	ok("held back it keeps its own slow pace under the drive",near(works.tech.speed(f),.7) and near(works.tech.speed(sep),1.4),"%.2f %.2f"%[works.tech.speed(f),works.tech.speed(sep)])
	ok("and takes half of the energy only while it is slow",works.tech.energy_at(f,int(f.job.pace))==4 and works.tech.speed(f)<1.)
	ok("the card does not count it",late.drive.view(r_).near==1,str(late.drive.view(r_).near))
	issue([f],{"type":"pace","to":0})
	run(.5)
	ok("back at its usual pace it is driven, at the full price",near(works.tech.speed(f),1.4) and works.tech.energy_at(f,int(f.job.pace))==8,"%.2f"%works.tech.speed(f))
	issue([f],{"type":"pace","to":-1})
	ok("held back again: at once slow",near(works.tech.speed(f),.7),"%.2f"%works.tech.speed(f))
	r_.job.fire=89.9
	run(.5)
	ok("what was driven is overheated, held back at the last moment or not",f.job.get("chill",0.)>0. and works.tech.speed(f)<.3,"%.2f"%works.tech.speed(f))
	ok("what never was is not",lab.job.get("chill",0.)<=0. and near(works.tech.speed(lab),.7),"%.2f"%works.tech.speed(lab))

# A side out of the game: its reactor goes out with the rest.
func test_out():
	var r_=beside(hq(1),"reactor",40.,Vector2.LEFT,1)
	var witness=tank(0,r_.at+Vector2(9,0),"smoky","hunter",0,false)
	witness.c.look=1e9
	issue([r_],{"type":"ignite"},false,1)
	run(1.)
	ok("it burns while its side plays",late.drive.burning(r_))
	r_.job.fire=88.
	sim.lost[1]=true            # as if others still fought on: with two sides the match would stop here
	run(4.)
	ok("its side is out: the reactor is out, no blast on its own time",not late.drive.burning(r_) and witness.alive and witness.body.hp==witness.body.max_hp,"%.0f of %.0f"%[witness.body.hp,witness.body.max_hp])
	r_.job.fire=5.
	sim.fall(r_)
	ok("nor when it falls with everything else",not r_.alive and witness.body.hp==witness.body.max_hp,"%.0f of %.0f"%[witness.body.hp,witness.body.max_hp])
	sim.lost[1]=false

func test_blast():
	var base=hq()
	# foolish: wall to wall with the headquarters and the houses, one free cell between
	var r_=beside(base,"reactor",4.)
	var close_=beside(r_,"separator",4.,Vector2.DOWN)
	var safe=beside(r_,"laboratory",13.,Vector2.UP)
	var mine=tank(0,r_.at+Vector2(9,0),"smoky","hunter",0,false)
	var his=tank(1,r_.at+Vector2(11,3),"smoky","hunter",0,false)
	var worker=harvester(r_.at+Vector2(8,-6))
	var distant=tank(0,r_.at+Vector2(24,0),"smoky","hunter",0,false)
	for u in [mine,his,distant]: u.c.look=1e9
	issue([r_],{"type":"ignite"})
	r_.job.fire=89.9
	run(.5)
	ok("beside the headquarters: it costs a third of it and more",base.alive and base.hp_left<base.full*.66,"%.0f of %.0f"%[base.hp_left,base.full])
	ok("the house beside it is gone",not close_.alive)
	ok("one that stands aside is whole",safe.alive and safe.hp_left==safe.full,"%.0f"%safe.hp_left)
	ok("friend and foe alike",not mine.alive and not his.alive and not worker.alive,"%s %s %s"%[mine.alive,his.alive,worker.alive])
	ok("beyond the circle nobody is hurt",distant.alive and distant.body.hp==distant.body.max_hp)
	# shot down while it burns
	var b=beside(base,"reactor",40.)
	var n=beside(b,"separator",5.)
	issue([b],{"type":"ignite"})
	run(3.)
	sim.hurt(b,1e6)
	var told=late.drive.blasts[-1]
	ok("the journal has the blast: what it took of its own",told.team==0 and near(told.own.buildings,n.full-maxf(0.,n.hp_left),.5) and told.foe.buildings==0. and told.foe.machines==0. and near(told.burned,3.,.2),str(told))
	ok("shot down while it burns: the blast comes at once",not b.alive and n.hp_left<n.full*.5,"%.0f of %.0f"%[n.hp_left,n.full])
	# one that never burned falls as any other house
	var cold=beside(base,"reactor",40.,Vector2.DOWN)
	var by=beside(cold,"separator",5.)
	sim.hurt(cold,1e6)
	ok("a cold one falls without a blast",not cold.alive and by.hp_left==by.full)

# ---------- the shield ----------
func test_shield():
	plants(6)
	var list=[]
	var kits=["mammoth","titan","dictator","viking","hunter","hornet","wasp"]
	for i in kits.size(): list.append(tank(0,arena+Vector2(-12+i*4,0),"smoky",kits[i],0,false))
	for u in list: u.c.look=1e9
	ok("no generator, no shield",issue(list,{"type":"ward"}).reason=="Нужен генератор щита")
	var g=beside(hq(),"shield",30.)
	var r=issue(list,{"type":"ward"})
	ok("six tanks of those named, the dearest first",r.done.size()==6 and not list[6] in r.done,str(r.done.map(func(u): return u.body.hull_type)))
	var a=list[0]
	var hp=a.body.hp
	var foe=tank(1,arena+Vector2(0,20),"smoky","wasp",0,false)
	foe.c.look=1e9
	sim.fight.damage(a.body,100.,foe.c)
	ok("the shield takes the blow, the hull is whole",a.body.hp==hp and near(late.ward.share(a),.5,.001),"%.0f, %.2f"%[hp-a.body.hp,late.ward.share(a)])
	run(5.)
	ok("it is not mended",near(late.ward.share(a),.5,.001))
	var due=140.
	sim.fight.damage(a.body,due,null)
	ok("it bursts, the rest goes to the hull",late.ward.share(a)==0. and near(hp-a.body.hp,40.,.01),"%.1f"%(hp-a.body.hp))
	ok("those left out have none",late.ward.share(list[6])==0.)
	r=issue([list[6]],{"type":"ward"})
	ok("the generator gathers strength and says how long",r.done.is_empty() and r.reason.begins_with("Генератор набирает силу: ещё"),r.reason)
	run(54.)
	ok("not before a minute is over",issue([list[6]],{"type":"ward"}).done.is_empty())
	run(1.5)
	r=issue([g],{"type":"ward","targets":[list[6],list[1]]})
	ok("a minute later: told through the generator; who has one is passed over",r.done==[list[6]],"%s %s"%[r.reason,r.done.size()])
	run(30.)
	ok("after 90 s a shield goes by itself",late.ward.share(list[1])==0. and late.ward.share(list[6])==1.)
	run(40.)
	sim.fight.damage(list[6].body,1e6,foe.c)
	run(.5)
	ok("a fallen tank leaves nothing in the book",late.ward.on.is_empty(),str(late.ward.on.size()))
	var h=harvester(arena+Vector2(0,-12))
	ok("only tanks",issue([g],{"type":"ward","targets":[h]}).reason in ["Щит дают танкам"])
	ok("not for a foreign tank",issue([g],{"type":"ward","targets":[foe]}).done.is_empty())
	purse().plants=0
	hq().alive=true
	purse().reserve("test",500)
	ok("without energy it stands",late.ward.can(0)=="Нет энергии: генератор стоит")

# The shield and the perks that look at a hull.
func test_perks():
	var on=func(u,left:float): late.ward.on[u.c]={"left":left,"full":left,"till":sim.clock+90.}
	works.tech.learn(0,"railgun_whole")
	works.tech.learn(1,"titan_return")
	var a=tank(0,arena,"railgun","hunter",1,false)
	var b=tank(1,arena+Vector2(10,0),"smoky","mammoth",1,false)
	for u in [a,b]: u.c.look=1e9
	# 62.5 + 50 + 50: the third takes the shield off and leaves the hull whole
	on.call(b,162.5)
	var took=[]
	for i in 5:
		var was=b.body.hp+late.ward.share(b)*162.5
		sim.fight.damage(b.body,50.,a.c)
		took.append(snappedf(was-b.body.hp-late.ward.share(b)*162.5,.1))
	ok("the first blow of the Railgun: once on an untouched shield, never again on a hull that was under it",took==[62.5,50.,50.,50.,50.],str(took))
	var c=tank(1,arena+Vector2(10,8),"smoky","mammoth",1,false)
	c.c.look=1e9
	var hp=c.body.hp
	sim.fight.damage(c.body,50.,a.c)
	sim.fight.damage(c.body,50.,a.c)
	ok("without a shield as before: the first one only",near(hp-c.body.hp,112.5),"%.1f"%(hp-c.body.hp))
	var said=preload("res://rts/names.gd").PERKS.railgun_whole[1].split("|")
	ok("its words tell of the shield as well as of the hull",["корпус","щит"].all(func(w): return w in said[0] and w in said[1]),str(said))
	# Titan gives a share back: to the shield first
	var t=tank(1,arena+Vector2(10,-8),"smoky","titan",1,false)
	t.c.look=1e9
	on.call(a,20.)
	hp=a.body.hp
	sim.fight.damage(t.body,80.,a.c)       # the first blow: 100, of it 15 % back
	ok("what a Titan gives back wears the shield, not the hull",a.body.hp==hp and near(late.ward.share(a),.25,.001),"hull -%.1f, shield %.2f"%[hp-a.body.hp,late.ward.share(a)])
	sim.fight.damage(t.body,100.,a.c)
	ok("and what the shield does not hold goes on to the hull",late.ward.share(a)==0. and near(hp-a.body.hp,10.),"hull -%.1f"%(hp-a.body.hp))

# What a generator is worth: two equal companies, one has the shield. Printed for the report, checked roughly.
func duel(warded:Array,seed_:int)->Array:
	fresh()
	for q in [[sim.fight.rng,7],[sim.fleet.rng,8]]: q[0].seed+=seed_*97+q[1]
	var kits=[["viking","smoky"],["dictator","twins"],["hunter","railgun"],["viking","twins"],["dictator","smoky"],["hunter","smoky"],["viking","railgun"],["hunter","twins"],["titan","thunder"],["mammoth","vulcan"],["titan","shotgun"],["dictator","ricochet"],["mammoth","smoky"],["viking","thunder"]]
	var sides=[[],[]]
	for team in 2:
		for i in kits.size():
			sides[team].append(sim.spawn_tank(team,[kits[i][0],kits[i][1],2,2],arena+Vector2((-15. if team==0 else 15.)-(i/4)*4.*(1 if team==0 else -1),(i%4-1.5)*4.5),Vector2.RIGHT if team==0 else Vector2.LEFT))
	if warded:
		late.cfg.shield.tanks=warded[0]
		late.cfg.shield.strength=warded[1]
		plants(6)
		beside(hq(),"shield",30.)
		issue(sides[0],{"type":"ward"})
	for team in 2: issue(sides[team],{"type":"attack_move","point":arena},false,team)
	run(60.,func(): return sides.any(func(l): return not l.any(func(u): return u.alive)))
	var left=sides.map(func(l): return l.filter(func(u): return u.alive).map(func(u): return purse().tank_price(u.body.hull_type,u.body.turret_type)*u.body.hp/u.body.max_hp).reduce(func(a,b): return a+b,0.))
	await close()
	return left

# ---------- as all buildings ----------
func test_common():
	plants(6)
	var list=[]
	var dirs=[Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]
	for i in 4: list.append(beside(hq(),RULES.keys()[i],14.,dirs[i]))
	# the drones of the headquarters mend them
	sim.drones.on=true
	for b in list: b.hp_left=b.full*.95
	run(60.)
	ok("the drones mend them",list.all(func(b): return b.hp_left>b.full*.95+1.),str(list.map(func(b): return snappedf(b.hp_left/b.full,.01))))
	sim.drones.on=false
	# far from the headquarters, whose own floor would answer for them
	var lone=[]
	for i in 4: lone.append(beside(hq(),RULES.keys()[i],[52.,66.][i%2],[Vector2.RIGHT,Vector2.DOWN][i/2]))
	Senses.headless(sim)
	run(40.)             # the floor creeps out in a wave
	ok("each paints the ground of its side",lone.all(func(b): return sim.traits.own_ground(0,b.at)),str(lone.map(func(b): return sim.traits.own_ground(0,b.at))))
	for b in lone: sim.forget(b)
	ok("the enemy does not see them in the fog",list.all(func(b): return not sim.visible_to(1,b)))
	var w=list[0]
	sim.spawn_tank(1,["wasp","smoky",0,0],w.at+Vector2(12,0),Vector2.LEFT)
	run(1.)
	ok("and sees one it has come to",sim.visible_to(1,w))
	# the side gives up: everything falls, a burning reactor too, without a blast
	var r_=of("reactor")[0]
	issue([r_],{"type":"ignite"})
	var ally=tank(1,r_.at+Vector2(8,0),"smoky","wasp",0,false)
	ally.c.look=1e9
	run(.2)
	var hp=ally.body.hp
	sim.surrender(0)
	ok("surrender: all four fall, no blast",list.all(func(b): return not b.alive) and ally.body.hp==hp,"%.0f of %.0f"%[ally.body.hp,hp])

# ---------- the bot ----------
func test_bot():
	Senses.headless(sim)
	plants(8)
	var b=Bot.new(sim,0,"medium",3,"economy")
	var p=purse()
	var look=func():
		run(1.)
		b.view.refresh()
	var fleet=[]
	for i in 9: fleet.append(sim.spawn_tank(0,["viking","smoky",1,1],hq().at+hq().get_meta("front")*(20.+i/3*5.)+hq().get_meta("front").orthogonal()*(i%3*5.-5.),Vector2.RIGHT))
	put(0,"separator",cell("separator"))
	var f=put(0,"factory",cell("factory"))
	p.elements=50.
	p.minerals=200.
	look.call()
	ok("M1 only: no workshop yet",b.late.wants()=="",b.late.wants())
	for i in 3:
		sim.fleet.remove(fleet[i].m)
		sim.fight.remove(fleet[i].c)
		sim.forget(fleet[i])
		fleet[i].body.hide()
		fleet.append(sim.spawn_tank(0,["viking","smoky",2,2],hq().at+hq().get_meta("front")*(34.+i*5.),Vector2.RIGHT))
	fleet=fleet.slice(3)
	look.call()
	ok("three M2 on T3: the workshop",b.late.wants()=="workshop",b.late.wants())
	ok("and its elements are kept from the laboratory",b.late.kept()==30.)
	# elements short: they are kept for it, and the base goes on with what needs none
	p.elements=10.
	p.minerals=900.
	b.war.scouted.clear()
	ok("saving up for the workshop: kept from the laboratory, nothing else waits",b.late.wishes()[0]=="workshop" and b.late.kept()==30. and b.late.wants()!="workshop" and b.base.next_type()!="workshop" and b.base.next_type()!="","%s, builds %s"%[b.late.wishes(),b.base.next_type()])
	p.elements=50.
	p.minerals=200.
	p.tier=2
	ok("not on T2",b.late.wants()=="")
	p.tier=3
	b.base.no_room["workshop"]=sim.clock+30.
	ok("no place for the workshop: it does not wait for it",b.late.wants()!="workshop" and b.late.kept()!=30.,b.late.wants())
	b.base.no_room.clear()
	beside(hq(),"workshop",30.)
	p.minerals=400.
	look.call()
	ok("then the generator, with an army and money",b.late.wants()=="shield",b.late.wants())
	b.base.no_room["shield"]=sim.clock+30.
	ok("nor for the generator",b.late.wants()!="shield",b.late.wants())
	b.base.no_room.clear()
	beside(hq(),"shield",46.)
	p.elements=5.
	look.call()
	ok("too many minerals, no elements: the trade centre",b.late.wants()=="market",b.late.wants())
	b.base.no_room["market"]=sim.clock+30.
	ok("nor for the trade centre",b.late.wants()!="market",b.late.wants())
	b.base.no_room.clear()
	beside(hq(),"market",62.)
	look.call()
	b.last=-99.
	var was=p.elements
	ok("it buys elements",b.late.trade() and p.elements==was+3.)
	p.elements=90.
	p.minerals=30.
	b.last=-99.
	was=p.minerals
	ok("and sells them when it is the other way",b.late.trade() and near(p.minerals-was,20.))
	p.elements=40.
	p.minerals=150.
	b.last=-99.
	ok("neither when both are enough",not b.late.trade())
	# the shield goes to a wave, not to those at home
	b.last=-99.
	ok("no shield at home",not b.late.shield())
	b.war.state="attack"
	b.war.since=sim.clock
	for u in fleet: b.war.wave[u.id]=true
	b.last=-99.
	ok("before a wave: six of it",b.late.shield() and late.ward.on.size()==6,str(late.ward.on.size()))
	# the reactor: ahead of a known enemy, aside
	p.minerals=900.
	b.war.scouted.clear()
	ok("nobody seen: it is sure of nothing",b.late.wants()!="reactor" and not b.late.ahead())
	var spy=sim.spawn_tank(1,["wasp","smoky",0,0],fleet[0].pos()+Vector2(10,4),Vector2.LEFT)
	spy.c.look=1e9
	spy.body.max_hp=1e6            # it has to live through the look
	spy.body.hp=1e6
	look.call()
	ok("ahead of what it has seen: the reactor",b.late.wants()=="reactor","%s, known %.0f"%[b.late.wants(),b.view.known_power()])
	# the grid is nearly full and may still grow: a plant would come first, but the reactor asks for no energy
	var plant=put(0,"powerplant",cell("powerplant"))
	var grid=[p.plants,b.cfg]
	p.plants=5
	b.cfg=b.cfg.duplicate()
	b.cfg.opening=[]              # the base of this check never had its first buildings
	p.reserve("test",maxi(0,p.supply()-p.used()-2))
	b.view.refresh()
	ok("and it does not wait for the power plants",b.base.supply_coming()<mini(p.cap(),p.used()+6) and b.base.next_type()=="reactor","%s, %d of %d, ceiling %d"%[b.base.next_type(),p.used(),b.base.supply_coming(),p.cap()])
	b.base.no_room["reactor"]=sim.clock+30.
	ok("with no place for the reactor the plant is next",b.base.next_type()=="powerplant",b.base.next_type())
	b.base.no_room.clear()
	p.release("test")
	sim.forget(plant)
	p.plants=grid[0]
	b.cfg=grid[1]
	b.view.refresh()
	var hidden=[]
	for i in 12: hidden.append(sim.spawn_tank(1,["mammoth","thunder",3,3],hq(1).at+hq(1).get_meta("front")*(18.+i/4*6.)+hq(1).get_meta("front").orthogonal()*(i%4*6.-9.),Vector2.LEFT))
	look.call()
	ok("an army it has not seen changes nothing: no peeping",b.late.ahead())
	b.base.no_room["reactor"]=sim.clock+30.
	ok("nor for the reactor: the rest goes on being built",b.late.wants()=="" and b.base.next_type()!="reactor",b.late.wants())
	b.base.no_room.clear()
	var place=null
	b.base.spots.type=""
	for i in 4000:
		place=b.base.spots.find("reactor")
		if place!=null: break
		b.base.spots.work()
	var good=place!=null and place.x!=-999
	var at=works.build.centre(place) if good else Vector2.ZERO
	var walls=b.view.buildings().map(func(v): return at.distance_to(sim.fight.edge(v,at)))
	var drive=float(late.cfg.reactor.radius)
	var aside=good and walls.min()>float(late.cfg.reactor.blast.radius) and at.distance_to(sim.fight.edge(f,at))<=drive
	# since 342 a separator alone is no reason for a reactor. No place then: look over every cell round the factory, whether that is so
	var missed=[]
	if not good:
		for x in range(-20,21): for y in range(-20,21):
			var cell:Vector2i=works.build.cell_of(f.at)+Vector2i(x,y)
			var c=works.build.centre(cell)
			if b.view.explored(c) and b.late.apart(c) and works.build.can_build(b.team,"reactor",cell,-1.,false)=="": missed.append(cell)
	ok("it is put aside: nothing of its own within the blast, a factory within the drive; or there is no such place at all",aside or not good and missed.is_empty(),"%s, nearest wall %.1f, missed %s"%[place,walls.min(),missed.slice(0,5)])
	# to light it a gate has to be within the drive: such a place beside the factory
	for x in range(-7,8): for y in range(-7,8):
		var q=works.build.centre(works.build.cell_of(f.at)+Vector2i(x,y))
		if b.late.apart(q) and q.distance_to(sim.fight.edge(f,q))<=float(late.cfg.reactor.radius): at=q
	ok("a place beside the factory to light it from",at!=Vector2.ZERO)
	if at==Vector2.ZERO: return
	var r_=works.raise_building(0,"reactor",at,0.,100.)
	r_.progress=1.
	r_.hp_left=r_.full
	r_.body.set_build_progress(1.)
	look.call()
	b.last=-99.
	ok("idle gates: it does not light it",not b.late.light())
	for g in b.view.done("factory"): issue([g],{"type":"produce","hull":"wasp","gun":"smoky"})
	b.last=-99.
	var gates=late.drive.reached(r_).any(func(v): return v.kind=="factory")
	ok("gates at work: lit",gates and b.late.light() and late.drive.burning(r_),"factory within the drive: %s"%gates)
	# a beginner knows none of it
	var easy=Bot.new(sim,1,"easy",3,"economy")
	ok("the easy one leaves it all alone",easy.late.wants()=="" and not easy.late.step())

# The most open ground of the map: of the points within 26 m the most have room for a tank.
var meadow=Vector2.INF
func open_ground()->Vector2:
	if meadow.is_finite(): return meadow
	var best=-INF
	for x in range(-72,73,6): for y in range(-72,73,6):
		var p=Vector2(x,y)
		if p.distance_to(hq().at)<55. or p.distance_to(hq(1).at)<55.: continue
		var room=0
		for r in [0.,4.,8.,12.,16.,20.,26.]: for a in 16: if sim.field.space(p+Vector2(r,0).rotated(a*TAU/16.))>2.2: room+=1
		if room>best:
			best=room
			meadow=p
	print("  meadow ",meadow,", open %d of 112"%best)
	return meadow

# The bot leads its machines out of the blast of its own reactor (rts/bot/clear.gd). One scene, with it and without it.
func leaving(on:bool,level:="medium",whose:=0)->Dictionary:
	await close()
	fresh()
	Senses.headless(sim)
	sim.vision.shade=null          # no trees between those who are to see each other
	plants(8)
	if whose!=0: sim.camps[1]=sim.camps[0]
	var b=Bot.new(sim,0,level,3,"economy")
	b.clear.cfg=b.clear.cfg.duplicate()
	b.clear.cfg.on=on
	var r_=works.raise_building(whose,"reactor",open_ground(),0.,100.)
	r_.progress=1.
	r_.hp_left=r_.full
	r_.body.set_build_progress(1.)
	works.finished_building(r_)
	var c:Vector2=r_.at
	var out={"bot":b,"reactor":r_,"at":c,"units":{},"first":{},"kept":{}}
	var q=out.units
	q.idle=tank(0,c+Vector2(7,3),"smoky","hunter",0,false)
	q.slow=tank(0,c+Vector2(6,-6),"smoky","mammoth",0,false)
	for i in 6: q["crowd%d"%i]=tank(0,c+Vector2(-2+i%3*4,-12+i/3*4),"smoky","viking",0,false)
	q.harvester=harvester(c+Vector2(-1,9))
	q.builder=builder(c+Vector2(5,8))
	q.outside=tank(0,c+Vector2(30,10),"smoky","hunter",0,false)
	q.through=tank(0,c+Vector2(-10,19),"smoky","wasp",0,false)
	q.fighter=tank(0,c+Vector2(-13,0),"smoky","hunter",0,true)
	var foe=null
	if whose==0:
		foe=tank(1,c+Vector2(-27,0),"smoky","hunter",0,true)
		foe.c.look=1e9
	for u in q.values(): if u.combat(): u.c.look=1e9
	late.drive.ignite(r_)
	r_.job.fire=90.-19.          # time enough for the eyes of the side to find the enemy
	b.view.refresh()
	out.early=0
	var asked=0.
	while r_.alive:
		var was=q.keys().filter(func(k): return q[k].order.type=="idle" or q[k].worker() and q[k].order.type!="move")
		b.view.refresh()
		b.clear.step(DT)
		if late.drive.left(r_)>15.05: out.early=b.count
		for k in was: if q[k].order.type=="move" and not out.first.has(k): out.first[k]=late.drive.left(r_)
		# the others go on giving orders: the war calls everybody together beside the reactor, twice a second
		asked+=DT
		if asked>.5 and late.drive.left(r_)<13.:
			asked=0.
			for k in ["idle","outside"]: b.order([q[k]],{"type":"attack_move","point":c+Vector2(9,0)})
		# driving through on the shortest way, and one that comes out of a gate without the bot saying so
		if not out.kept.has("through") and late.drive.left(r_)<12.:
			out.kept.through=c+Vector2(26,-8)
			issue([q.through],{"type":"move","point":out.kept.through})
			q.gate=tank(0,c+Vector2(2,24),"smoky","hunter",0,false)
			q.gate.c.look=1e9
			issue([q.gate],{"type":"move","point":c+Vector2(2,8)})
		sim.step(DT)
	return out

func test_leave():
	var q=await leaving(false)
	var gone=q.units.keys().filter(func(k): return not q.units[k].alive or q.units[k].hp()<q.units[k].max_hp())
	ok("without it they stand and burn",gone.size()>=9,str(gone))
	q=await leaving(true)
	var u=q.units
	gone=u.keys().filter(func(k): return k!="fighter" and (not u[k].alive or u[k].hp()<u[k].max_hp()))
	ok("everybody is out of the blast, the slow one and the crowd too",gone.is_empty(),"hurt: %s, orders %d"%[gone,q.bot.count])
	ok("not a second before the warning",q.early==0,str(q.early))
	ok("tanks leave at the warning, workers work on to the last moment they can",q.first.get("idle",0.)>12. and q.first.get("slow",0.)>12. and q.first.get("harvester",99.)<12. and q.first.get("harvester",0.)>6. and q.first.get("builder",99.)<12.,str(q.first))
	ok("the one that fights is left where it is",u.fighter.alive and u.fighter.pos().distance_to(q.at)<16. and not q.bot.clear.held.has(u.fighter.id) and u.fighter.hp()<u.fighter.max_hp(),"%.1f m"%u.fighter.pos().distance_to(q.at))
	ok("called to the reactor by the war nobody went",u.outside.pos().distance_to(q.at)>25.,"%.1f m"%u.outside.pos().distance_to(q.at))
	ok("the one that drives through in time drives on",u.through.order.get("click",q.kept.through)==q.kept.through and u.through.pos().distance_to(q.at)>16.,"%s, %.1f m"%[u.through.order.type,u.through.pos().distance_to(q.at)])
	ok("the one out of the gate stops at the edge",u.gate.pos().distance_to(q.at)>16. and u.gate.pos().distance_to(q.at)<30.,"%.1f m"%u.gate.pos().distance_to(q.at))
	ok("few orders for so many",q.bot.count<=16,str(q.bot.count))
	run(4.,Callable(),func(_dt):
		q.bot.view.refresh()
		q.bot.clear.step(DT))
	ok("afterwards the harvester digs again and nobody is held",u.harvester.job.auto and u.harvester.order.type in ["gather","return_cargo"] and q.bot.clear.held.is_empty(),"%s, held %d"%[u.harvester.order.type,q.bot.clear.held.size()])
	ok("and it is counted",q.bot.clear.led>=10 and q.bot.clear.stayed==1,"%d led, %d stayed"%[q.bot.clear.led,q.bot.clear.stayed])
	ok("and the place is free for orders",q.bot.clear.allowed([u.idle],{"type":"move","point":q.at})==[u.idle])
	q=await leaving(true,"medium",1)
	u=q.units
	gone=u.keys().filter(func(k): return not u[k].alive or u[k].hp()<u[k].max_hp())
	ok("from the reactor of an ally as well",gone.is_empty(),"hurt: %s"%[gone])
	q=await leaving(true,"easy")
	ok("the easy one does not know that",q.bot.clear.led==0)

func test_repeat():
	await close()
	var runs=[]
	for n in 2:
		Match.forced=["yellow","cyan"]
		open("duel")
		Senses.headless(sim)
		for k in 2:
			Bot.join(sim,k,"medium",11+k,["tech","economy"][k])
			purse(k).tier=3
			rich(k,900.,120.)
			# a side that has come to T3: its first houses stand
			for type in ["powerplant","powerplant","powerplant","factory","separator","laboratory"]: put(k,type,cell(type,k))
			for i in 6: sim.spawn_tank(k,["viking","smoky",2,2],hq(k).at+hq(k).get_meta("front")*(20.+i/3*5.)+hq(k).get_meta("front").orthogonal()*(i%3*5.-5.),hq(k).get_meta("front"))
		var line=[]
		while sim.clock<420. and sim.winner<0:
			sim.step(.04)
			line.append(hash(sim.units.values().map(func(u): return [u.id,u.pos(),u.hp(),u.order.type])+[purse(0).minerals,purse(1).elements]))
		var kinds=[0,1].map(func(k): return RULES.keys().filter(func(q): return works.log[k].has(q)))
		print("  run ",n,": ",int(sim.clock)," s, late buildings put up ",kinds,", all houses ",[0,1].map(func(k): return sim.units_of(k).filter(func(u): return u.building()).map(func(u): return u.kind)),", minerals ",[0,1].map(func(k): return int(purse(k).minerals)),", elements ",[0,1].map(func(k): return int(purse(k).elements)))
		runs.append(line)
		if n==0:
			ok("two bots in a real match put up late buildings by themselves",kinds.any(func(q): return q.size()>=2),str(kinds))
			await close()
	var part=-1
	for i in mini(runs[0].size(),runs[1].size()): if runs[0][i]!=runs[1][i]:
		part=i
		break
	ok("the same seed gives the same match",part<0 and runs[0].size()==runs[1].size(),"%d steps"%runs[0].size() if part<0 else "parts at %.2f s"%(part*.04))

# auto/run.ps1 check_step4 worth: what two fights with the shield bring, in prices of tanks. Not a part of the usual run.
func test_worth():
	await close()
	var n=6
	var bare=[]
	for i in n: bare.append(await duel([],i))
	var gains=[]
	for v in [[5,160],[6,200],[7,240],[8,280]]:
		var sum=0.
		var won=0
		for i in n:
			var with=await duel(v,i)
			sum+=(with[0]-with[1])-(bare[i][0]-bare[i][1])
			won+=int(with[0]>with[1])
		gains.append(sum/n)
		print("  %d tanks of %d: %.0f minerals of tanks a fight of 14 against 14, %d of %d won, without it %d"%[v[0],v[1],sum/n,won,n,bare.filter(func(q): return q[0]>q[1]).size()])
	ok("the shield helps",gains.all(func(g): return g>0.),str(gains))
	fresh()
