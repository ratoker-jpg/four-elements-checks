extends "res://rts/tests/economy_test.gd"
# Help for the side that has fallen behind (brief 94): auto/run.ps1 check_comeback [part,part]
const PARTS=["worth","steps","gives","factory","recruit","match","surrender","teams"]      # "teams" last: it changes the map
const Comeback=preload("res://rts/comeback.gd")
const Traits=preload("res://rts/traits.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Senses=preload("res://rts/senses.gd")

func go():
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		if name!="teams":
			open("bare")
			sim.drones.on=false
			if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

# A real machine: no thick skin of the other checks.
func real(team:int,at:Vector2,hull:String,gun:String,level:=0): return tank(team,at,gun,hull,level,false)
func worth(team:=0)->float: return sim.comeback.worth(team)
func row(name:String,team:=0)->float: return sim.comeback.parts_of(team)[name]
# A fresh count of the help, switched on.
func fresh():
	sim.comeback=Comeback.new(sim)
	sim.comeback.on=true
# Side 1 is worth this share of side 0: by what each has mined, which nothing else here looks at.
func share_of(x:float):
	var cb=sim.comeback
	var c=sim.econ.cycle
	var one:float=float(cb.cfg.weights.mined)*cb.money(float(c.minerals),float(c.elements))/float(c.raw)
	purse(0).mined=100000.
	purse(1).mined=0.
	var goal=x*worth(0)
	purse(1).mined=(goal-worth(1))/one
# The count as the match would make it, every 5 s of its clock from one second to another, both among them.
func pass_(from:int,to:int):
	for t in range(from,to+1,5):
		sim.clock=t
		sim.comeback.weigh()
func step_of(team:=1)->int: return sim.comeback.level[team]

# ---------- every row of the table ----------
func test_worth():
	ok("on bare ground the help is off, as in the other checks",not sim.comeback.on)
	var start=sim.comeback.parts_of(0)
	ok("at the start: the headquarters and the money in hand",start.building==200. and start.hand==150. and start.tank==0. and start.worker==0. and start.research==0. and start.mined==0.,str(start))
	ok("and they weigh 0.6 and 0.5",absf(worth()-195.)<.01,"%.1f"%worth())
	var u=real(0,arena,"wasp","smoky")
	ok("a whole M0 tank: the price of hull and gun",absf(row("tank")-11.)<.01,"%.2f"%row("tank"))
	u.body.hp=u.body.max_hp*.5
	ok("half its strength gone: 0.4 + 0.6 of the half",absf(row("tank")-11.*.7)<.01,"%.2f"%row("tank"))
	u.body.hp=u.body.max_hp
	var grades=[1,2,3].map(func(n):
		var t=real(0,arena+Vector2(n*6,0),"wasp","smoky",n)
		var v=row("tank")-11.
		t.body.hp=0.
		t.body.alive=false
		run(.2)
		return v/11.)
	ok("M1, M2, M3 count as 1.15, 1.3, 1.5",absf(grades[0]-1.15)<.01 and absf(grades[1]-1.3)<.01 and absf(grades[2]-1.5)<.01,str(grades))
	builder(arena+Vector2(0,10))
	harvester(arena+Vector2(6,10))
	ok("workers count at their price",row("worker")==60.,"%.0f"%row("worker"))
	var f=put(0,"factory",cell("factory"))
	var p=put(0,"powerplant",cell("powerplant"))
	ok("a building at its price",absf(row("building")-285.)<.01,"%.1f"%row("building"))
	f.hp_left=f.full*.5
	ok("a harmed one by the share of its strength",absf(row("building")-260.)<.01,"%.1f"%row("building"))
	p.progress=.2
	ok("an unfinished one by the share that is ready",absf(row("building")-232.)<.01,"%.1f"%row("building"))
	p.progress=1.
	f.hp_left=f.full
	f.job.fit="factory_belt"
	ok("a rebuilt one with what the rebuilding cost",absf(row("building")-335.)<.01,"%.1f"%row("building"))
	f.job.fit=""
	f.job.cost+=45.
	ok("what was added to a building counts with it",absf(row("building")-330.)<.01,"%.1f"%row("building"))
	f.job.cost-=45.
	f.job.elements=40.        # a building paid in elements as well (step4: the workshop, the reactor, the shield)
	ok("elements put into a building count with it",absf(row("building")-405.)<.01,"%.1f"%row("building"))
	f.job.erase("elements")
	purse().tier=2
	var t2=row("research")
	purse().tier=3
	var t3=row("research")
	purse().tier=1
	var cost2:float=100.+3.*float(sim.econ.tier.research["2"].elements)
	ok("tiers reached: T2 is its minerals and elements, T3 adds 250 + 40",t2==cost2 and t3==cost2+370.,"%.0f and %.0f"%[t2,t3])
	works.research[0]={"tier":2,"left":45.,"time":45.,"minerals":100.,"elements":15.}
	ok("a tier being studied is counted as paid",row("research")==145.,"%.0f"%row("research"))
	works.research[0]=null
	works.tech.book["x_study"]={"price":{"elements":20,"minerals":50}}
	works.tech.sides[0].done["x_study"]=true
	ok("a study done counts for good",row("research")==110.,"%.0f"%row("research"))
	works.tech.sides[0].done.erase("x_study")
	f.job.queue.append({"id":900,"study":"x_study","cost":40.,"elements":10.,"time":10.,"left":10.})
	ok("a study in a queue is research too",row("research")==70.,"%.0f"%row("research"))
	f.job.queue.clear()
	purse().minerals=100.
	purse().elements=20.
	ok("money in hand, an element as three minerals",row("hand")==160.,"%.0f"%row("hand"))
	f.job.queue.append({"id":901,"hull":"wasp","gun":"smoky","mod":0,"cost":11.,"time":8.6})
	ok("what is paid into a queue is still money in hand",row("hand")==171.,"%.0f"%row("hand"))
	f.job.queue.clear()
	purse().mined=1500.
	ok("raw mined: a cycle of 15 is worth 10 minerals and an element",absf(row("mined")-1300.)<.01,"%.1f"%row("mined"))
	var rows=sim.comeback.parts_of(0)
	var sum=rows.tank+rows.worker+rows.building*.6+rows.research*.6+rows.hand*.5+rows.mined*.05
	ok("the worth is the rows by their weights",absf(worth()-sum)<.01,"%.1f and %.1f"%[worth(),sum])

	# the army is lost: the worth falls at once, however much was mined before
	purse().mined=20000.
	var army=[]
	for i in 12: army.append(real(0,arena+Vector2(i%4*5-8,i/4*5-20),"mammoth","thunder",1))
	var had=worth()
	var tanks=row("tank")
	for t in army:
		t.body.hp=0.
		t.body.alive=false
	run(.3)
	ok("a lost army takes its whole price off the worth",absf(had-worth()-(tanks-11.))<.5 and had-worth()>250.,"%.0f -> %.0f, tanks %.0f"%[had,worth(),tanks])
	purse().minerals=400.
	purse().elements=0.
	var full=worth()
	purse().minerals=20000.
	purse().elements=900.
	ok("hoarding changes nothing past 400 minerals",worth()==full and row("hand")==400.,"%.0f"%row("hand"))

# ---------- lines and delays ----------
func test_steps():
	fresh()
	share_of(.3)
	pass_(0,235)
	ok("no help in the first four minutes",step_of()==0,"step %d, share %.2f"%[step_of(),sim.comeback.share[1]])
	pass_(240,240)
	ok("and at the fourth minute a side long behind gets the last step",step_of()==4,"step %d"%step_of())
	ok("the strong side gets none",step_of(0)==0 and sim.comeback.share[0]>1.)
	for q in [[.75,1],[.6,2],[.45,3],[.3,4]]:
		fresh()
		share_of(q[0])
		pass_(300,355)
		var early=step_of()
		pass_(360,360)
		ok("share %.2f: step %d, after a minute and not before"%[q[0],q[1]],early==0 and step_of()==q[1],"%d then %d"%[early,step_of()])
	fresh()
	share_of(.9)
	pass_(300,600)
	ok("above 80 % there is no help",step_of()==0)
	fresh()
	share_of(.75)
	pass_(300,335)
	share_of(.9)
	pass_(340,340)
	share_of(.75)
	pass_(345,400)
	var broken=step_of()
	pass_(405,405)
	ok("a minute without a break: one look above the line starts it anew",broken==0 and step_of()==1,"%d then %d"%[broken,step_of()])
	# deeper, a step at a time
	share_of(.45)
	pass_(410,465)
	var before=step_of()
	pass_(470,470)
	ok("falling further gives the deeper step a minute later",before==1 and step_of()==3,"%d then %d"%[before,step_of()])
	# the way back
	share_of(.53)
	pass_(475,600)
	ok("a little over the line is not enough to lose a step",step_of()==3,"step %d"%step_of())
	share_of(.6)
	pass_(605,620)
	var held=step_of()
	pass_(625,625)
	ok("5 % clear of the line for 20 s: one step down",held==3 and step_of()==2,"%d then %d"%[held,step_of()])
	share_of(.86)
	pass_(630,645)
	held=step_of()
	pass_(650,650)
	ok("recovered for good: no help, after 20 s",held==2 and step_of()==0,"%d then %d"%[held,step_of()])
	var told=sim.comeback.log.map(func(q): return [q[1],q[2]])
	ok("every change is in the journal of the match",told==[[1,1],[1,3],[1,2],[1,0]],str(sim.comeback.log))
	fresh()
	share_of(.3)
	pass_(300,400)
	sim.lost[1]=true
	pass_(405,405)
	ok("a side out of the match gets nothing and is nobody's measure",step_of()==0 and sim.comeback.share[0]==1.,"step %d, share %.2f"%[step_of(),sim.comeback.share[0]])
	sim.lost[1]=false
	sim.comeback=Comeback.new(sim)
	share_of(.1)
	for t in range(0,601,5):
		sim.clock=t
		sim.comeback.step(5.)
	ok("switched off: no step",step_of()==0)
	var rule=Traits.rule("comeback")
	rule.on=false
	var was=sim.mode
	sim.mode="duel"
	var off=Comeback.new(sim)
	rule.on=true
	var again=Comeback.new(sim)
	sim.mode=was
	ok("the switch of rules.json turns it off in a match",not off.on and again.on)

# ---------- what it gives ----------
func test_gives():
	var cb=sim.comeback
	var away:Vector2=sim.field.settle(hq(1).at+hq(1).get_meta("front")*25.,3.)
	var foe=real(0,arena,"mammoth","smoky")
	var me=real(1,away,"wasp","smoky")
	var gains=[]
	for n in 5:
		cb.level[1]=n
		run(.1)
		me.xp=0.
		var had:float=me.seen_earned
		foe.body.hp=foe.body.max_hp
		sim.fight.damage(foe.body,60.,me.c)
		run(.1)
		gains.append(me.xp/(me.seen_earned-had))
	ok("experience for new harm: +15 / 25 / 30 / 40 %",range(5).all(func(n): return absf(gains[n]-[1.,1.15,1.25,1.3,1.4][n])<.001),str(gains))
	cb.level[1]=3
	var plant=put(0,"powerplant",cell("powerplant"))
	run(.1)
	me.xp=0.
	var taken=sim.hurt(plant,80.,me.c)
	ok("and for harm to buildings",taken>0. and absf(me.xp-taken*.5*1.3)<.01,"%.2f for %.0f"%[me.xp,taken])
	var medic=real(1,away+Vector2(0,6),"mammoth","isida")
	var friend=real(1,away+Vector2(6,6),"mammoth","smoky")
	sim.fight.damage(friend.body,100.,foe.c)
	cb.level[1]=4
	run(.1)
	medic.xp=0.
	var had:float=medic.seen_earned
	sim.fight.stream(medic.c,friend.body,true,10.)
	run(.1)
	ok("and for mending",medic.seen_earned>had and absf(medic.xp-(medic.seen_earned-had)*1.4)<.01,"%.1f for %.1f"%[medic.xp,medic.seen_earned-had])
	# one machine gives no more than its full strength: for the side behind the same ceiling, raised by its share
	var prey=real(0,arena+Vector2(0,8),"wasp","smoky")
	var full:float=prey.body.max_hp
	run(.1)
	me.xp=0.
	had=me.seen_earned
	for i in 4:
		prey.body.hp=full
		sim.fight.damage(prey.body,full*.6,me.c)
	run(.1)
	ok("the ceiling of experience from one machine rises by the same share",absf(me.seen_earned-had-full)<.01 and absf(me.xp-full*1.4)<.01,"%.0f xp for a machine of %.0f"%[me.xp,full])

	# one level over what the tier allows
	var steps=sim.econ.xp.steps
	var u=real(1,away+Vector2(-8,0),"wasp","smoky")
	cb.level[1]=0
	u.xp=100000.
	run(.1)
	ok("T1 without help: M1 is the ceiling",u.xp==float(steps[1]) and works.top_mod(1)==1,"%.0f xp"%u.xp)
	cb.level[1]=1
	u.xp=100000.
	run(.1)
	ok("behind: the first step already opens M2 at T1",works.top_mod(1)==2 and works.pending(u)==4 and u.xp==float(steps[3]),"%d waiting, %.0f xp"%[works.pending(u),u.xp])
	ok("and only for that side",works.top_mod(0)==1)
	for i in 2:
		issue([u],{"type":"upgrade","part":"hull"},false,1)
		issue([u],{"type":"upgrade","part":"gun"},false,1)
	var r=issue([u],{"type":"upgrade","part":"hull"},false,1)
	ok("M2 is taken, M3 is not",u.body.hull_mod==2 and u.body.turret_mod==2 and r.reason=="M3 только на T3","%d %d %s"%[u.body.hull_mod,u.body.turret_mod,r.reason])
	cb.level[1]=0
	run(.1)
	ok("help gone: what was taken stays, nothing more waits",u.body.hull_mod==2 and u.body.turret_mod==2 and works.pending(u)==0)

	# collected under help and not taken yet: still there to be taken after the help is gone
	var late=real(1,away+Vector2(8,0),"wasp","smoky")
	cb.level[1]=1
	late.xp=float(steps[2])
	run(.1)
	cb.level[1]=0
	run(.1)
	ok("help gone: three levels collected under it still wait",works.pending(late)==3 and late.xp==float(steps[2]),"%d waiting, %.0f xp"%[works.pending(late),late.xp])
	late.xp=100000.
	run(.1)
	ok("and nothing new is collected over the usual ceiling",works.pending(late)==3 and late.xp==float(steps[2]),"%d waiting, %.0f xp"%[works.pending(late),late.xp])
	ok("the button stays: M2 is open for this tank",works.closed(1,1,late)=="" and works.closed(1,1)=="M2 только на T2")
	issue([late],{"type":"upgrade","part":"hull"},false,1)
	issue([late],{"type":"upgrade","part":"hull"},false,1)
	issue([late],{"type":"upgrade","part":"gun"},false,1)
	ok("all three are taken, one of them to M2",late.body.hull_mod==2 and late.body.turret_mod==1 and works.pending(late)==0,"%d %d"%[late.body.hull_mod,late.body.turret_mod])
	run(.1)
	ok("and then the usual ceiling is back",works.closed(1,1,late)=="M2 только на T2" and works.pending(late)==0 and works.room(late)==0,works.closed(1,1,late))
	cb.level[1]=1
	purse(1).tier=3
	ok("never above M3",works.top_mod(1)==3)
	purse(1).tier=1
	cb.level[1]=0

# ---------- the factory ----------
# Seconds the factory spends putting one tank together, and one worker.
func made_in(f,what:String)->float:
	var done:Callable=func(): return f.job.queue.is_empty() and f.job.phase=="idle"
	var phase="make" if what=="tank" else "assemble"
	if what=="tank": ok("a tank is ordered",works.produce.order_tank(f,"wasp","smoky")=="")
	else: ok("a worker is ordered",works.produce.order_worker(f,what)=="")
	run(5.,func(): return f.job.phase==phase)
	var t=run(30.,func(): return f.job.phase!=phase)
	run(60.,done)
	return t
func test_factory():
	rich(0)
	put(0,"powerplant",cell("powerplant"))
	var f=put(0,"factory",cell("factory"))
	var took=[]
	for n in [0,3,4]:
		sim.comeback.level[0]=n
		took.append(made_in(f,"tank"))
	ok("up to the third step a tank takes its usual time",absf(took[0]-7.)<.08 and absf(took[1]-7.)<.08,"%.2f and %.2f s"%[took[0],took[1]])
	ok("at the last step it is put together 15 % sooner",absf(took[2]-5.95)<.08,"%.2f s against %.2f"%[took[2],took[0]])
	var worker=made_in(f,"harvester")
	ok("workers are not hurried",absf(worker-8.)<.08,"%.2f s"%worker)

# ---------- the newcomer of a side far behind ----------
func test_recruit():
	rich(0)
	rich(0)
	put(0,"powerplant",cell("powerplant"))
	put(0,"powerplant",cell("powerplant"))
	var f=put(0,"factory",cell("factory"))
	var cb=sim.comeback
	ok("in the rules the recruit is switched off",not cb.cfg.recruit.on and cb.recruit(0)==0.)
	cb.cfg=cb.cfg.duplicate(true)
	cb.cfg.recruit.on=true
	cb.on=true
	cb.next_=1e9        # the step and the share are set here by hand
	purse(0).tier=2
	var born=func(step:int,share:float):
		cb.level[0]=step
		cb.share[0]=share
		var had=sim.units_of(0).filter(func(u): return u.combat())
		works.produce.order_tank(f,"wasp","smoky")
		run(60.,func(): return f.job.queue.is_empty() and f.job.phase=="idle")
		run(.2)
		return sim.units_of(0).filter(func(u): return u.combat() and not u in had)[0]
	var u=born.call(1,.7)
	ok("on the first step a tank comes as usual",u.xp==0. and works.pending(u)==0 and cb.recruits[0]==0,"%.0f xp"%u.xp)
	u=born.call(2,.6)
	ok("under 65 %: it comes with one level ready",u.xp==250. and works.pending(u)==1 and cb.recruits[0]==1,"%.0f xp, %d waiting"%[u.xp,works.pending(u)])
	var taken:int=works.stats[0].ups
	issue([u],{"type":"upgrade","part":"gun"})
	ok("the level is taken and counted",u.body.turret_mod==1 and works.stats[0].ups==taken+1 and works.pending(u)==0)
	u=born.call(2,.68)
	ok("back over 65 % while the step still stands: as usual at once",u.xp==0. and cb.recruits[0]==1,"%.0f xp"%u.xp)
	f.job.fit="factory_temper"
	u=born.call(2,.6)
	ok("with the hardening factory: up to 250, not added",u.xp==250. and works.pending(u)==1,"%.0f xp"%u.xp)
	f.job.fit=""
	works.tech.sides[0].mod=1
	u=born.call(2,.6)
	ok("a tank of the factory at M1: one level over it, within the ceiling",u.body.hull_mod==1 and works.pending(u)==1 and u.xp==250.,"M%d/%d, %d waiting"%[u.body.hull_mod,u.body.turret_mod,works.pending(u)])
	purse(0).tier=1
	works.tech.sides[0].mod=2
	var n:int=cb.recruits[0]
	u=born.call(2,.6)
	ok("no room under the ceiling of the side: nothing is given",u.body.hull_mod==2 and u.xp==0. and cb.recruits[0]==n,"M%d/%d, %.0f xp"%[u.body.hull_mod,u.body.turret_mod,u.xp])

# ---------- in the running match ----------
func test_match():
	fresh()
	sim.parts[sim.parts.find_custom(func(q): return q.get_script()==Comeback)]=sim.comeback
	var home:Vector2=hq(0).at+hq(0).get_meta("front")*22.
	var army=[]
	for i in 10: army.append(real(0,sim.field.settle(home+Vector2(i%5*5-10,i/5*6),2.5),"wasp","smoky"))
	run(239.)
	var early=step_of()
	run(8.)
	ok("in a running match: the side behind is helped from the fourth minute",early==0 and step_of()==2 and works.top_mod(1)==2,"step %d then %d, share %.2f"%[early,step_of(),sim.comeback.share[1]])
	for u in army:
		u.body.hp=0.
		u.body.alive=false
	run(28.)
	ok("and no more once the other has lost its army",step_of()==0,"step %d, share %.2f, %s"%[step_of(),sim.comeback.share[1],str(sim.comeback.log)])

# ---------- one against two ----------
func test_teams():
	await world.change("four")
	var l=Lobby.new()
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	l.preset("1x2")
	for i in l.maps.size(): if l.maps[i].id=="four": l.map=i
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel",0,l.sides().duplicate(true))
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	Senses.headless(sim)
	var alone=range(sim.sides.size()).filter(func(n): return sim.allies(n).size()==1)
	var pair=range(sim.sides.size()).filter(func(n): return sim.allies(n).size()==2)
	ok("one against two, and in a match the help is on",alone.size()==1 and pair.size()==2 and sim.comeback.on,"alone %s, pair %s"%[alone,pair])
	var me:int=alone[0]
	pass_(0,600)
	var both=worth(pair[0])+worth(pair[1])
	ok("an equal start: the one alone is not helped",sim.comeback.level.all(func(n): return n==0) and sim.comeback.share[me]>.9,"steps %s, share %.2f"%[sim.comeback.level,sim.comeback.share[me]])
	ok("though against the two added up it would be for the whole match",worth(me)/both<.65,"%.2f"%(worth(me)/both))
	purse(pair[0]).mined=3000.
	pass_(605,700)
	var against=worth(me)/maxf(worth(pair[0]),worth(pair[1]))
	ok("it is measured by the richer of the two alone",absf(sim.comeback.share[me]-against)<.001,"%.3f and %.3f"%[sim.comeback.share[me],against])

# ---------- giving up keeps its own measure ----------
# rts/match.gd outmatched() looks at armies only. By the whole worth the same side would fight on: not the same
# behaviour, so the surrender of the bot is left as it was (brief 94).
func test_surrender():
	for i in 4: real(0,arena+Vector2(i*5-8,0),"wasp","smoky")
	rich(1,400.,0.)
	ok("no army at all: by armies the side has no way back",sim.outmatched(1,.2),"armies %.0f and %.0f"%[sim.army_of(1),sim.army_of(0)])
	ok("by the whole worth it is far over a fifth of the strongest",worth(1)>worth(0)*.2,"%.0f against %.0f"%[worth(1),worth(0)])
