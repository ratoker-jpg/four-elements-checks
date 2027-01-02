extends "res://rts/tests/kit.gd"
# Brief 474: the seconds over the houses against the real end of the work, by the rules of the profile S.
#   auto/run.ps1 check_bars
const RulesMode=preload("res://rts/rules_mode.gd")
const Work=preload("res://rts/house_work.gd")
const NEAR=.5

func _initialize(): go.call_deferred()
func told(u,team:=0)->Dictionary: return Work.of(sim,u,team)

# Looks at the promised end every half a second until `over`; the worst miss of all the looks is what counts.
func race(title:String,u,over:Callable,most:=120.):
	var ends:=[]
	var shares:=[]
	var t:=0.
	while t<most and not over.call():
		var q:=told(u)
		if q and q.left>=0. and q.what!="idle" and q.stop=="":
			ends.append(sim.clock+q.left)
			shares.append(q.done)
		t+=run(.5,over)
	var miss:=0.
	for e in ends: miss=maxf(miss,absf(e-sim.clock))
	var back:=false
	for i in range(1,shares.size()): back=back or shares[i]<shares[i-1]-.02
	ok(title,ends.size()>3 and miss<=NEAR and not back and shares[-1]>.8,"%d looks, worst miss %.2f s, last share %.2f"%[ends.size(),miss,shares[-1] if shares else -1.])

func pace(u,to:int):
	var why:String=works.tech.set_pace(u,to)
	ok("%s: pace %+d is set"%[u.kind,to],why=="",why)

func go():
	RulesMode.use("s")
	Economy.lifted=0
	await stage()
	open("duel")
	for team in 2: rich(team,30000.,3000.)
	for i in 4: put(0,"powerplant",cell("powerplant"))
	run(1.)
	var home=hq(0)
	var yard=put(0,"factory",cell("factory"))
	var lab=put(0,"laboratory",cell("laboratory"))
	# parts for run.ps1, side by side; all of them without a name
	var part:String=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	if part in ["","factory"]:
		idle(home,yard,lab)
		factories(yard)
		stopped(yard)
	if part in ["","lab"]:
		studies(home,lab)
		foes()
	if part in ["","site"]:
		dark(home,yard,lab)
		site(yard)
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func idle(home,yard,lab):
	ok("a house without orders says it is idle",[home,yard,lab].all(func(u): return told(u).get("what","")=="idle"),str([told(home),told(yard),told(lab)]))
	ok("a power plant says nothing",told(of("powerplant")[0]).is_empty())

func tank(yard,hull:="hornet",gun:="smoky"):
	var r:=issue([yard],{"type":"produce","hull":hull,"gun":gun})
	if yard.job.queue.is_empty(): ok("a tank is ordered",false,str(r))

func factories(yard):
	for to in [0,1,-1]:
		if to!=0 or int(yard.job.get("pace",0))!=0: pace(yard,to)
		for i in 2: tank(yard,["hornet","wasp"][i])
		var q:=told(yard)
		ok("the factory shows the hull, the gun and one more",q.what=="tank" and q.face==["hull_hornet","gun_smoky"] and q.more==1,str(q))
		var n:int=of("tank").size()
		race("factory, pace %+d: the tank drives out on time"%to,yard,func(): return of("tank").size()>n)
		race("factory, pace %+d: the second one too"%to,yard,func(): return of("tank").size()>n+1)
	pace(yard,0)

func studies(home,lab):
	for to in [0,1,-1]:
		if to!=0: pace(lab,to)
		var id:String=["tier2","paid_mod_gun_smoky_1","paid_mod_hull_hornet_1"][[0,1,-1].find(to)]
		var why:String=works.tech.order_study(lab,id)
		var q:=told(lab)
		ok("the laboratory shows its study",why=="" and q.what==("tier" if to==0 else "study"),"%s %s"%[why,q])
		race("laboratory, pace %+d: the study ends on time"%to,lab,func(): return works.tech.known(0,id))
	pace(lab,0)
	var n:int=of("harvester").size()
	for kind in ["harvester","builder"]: works.produce.order_worker(home,kind)
	ok("the headquarters shows the worker and one more",told(home).face==["harvester"] and told(home).more==1,str(told(home)))
	race("headquarters: the harvester comes out on time",home,func(): return of("harvester").size()>n)
	var why:String=works.tech.order_refit(lab)
	ok("the laboratory grows",why=="" and told(lab).what=="refit",why)
	race("laboratory: its level is ready on time",lab,func(): return not works.tech.refitting(lab))

# No energy: the plate says so and the seconds stand; with energy again they go on and are true.
func dark(home,yard,lab):
	tank(yard)
	works.tech.order_study(lab,"tier2")
	works.produce.order_worker(home,"harvester")
	run(2.)
	purse().reserve("test",900)
	run(.2)
	var was:=[yard,lab,home].map(func(u): return told(u))
	run(6.)
	var now_:=[yard,lab,home].map(func(u): return told(u))
	ok("without energy all three say so",now_.all(func(q): return q.stop=="energy"),str(now_.map(func(q): return q.stop)))
	ok("and their seconds stand",range(3).all(func(i): return absf(now_[i].left-was[i].left)<.001 and was[i].left>1.),str(now_.map(func(q): return q.left)))
	purse().release("test")
	var n:int=of("tank").size()
	race("factory after the dark: on time",yard,func(): return of("tank").size()>n)
	race("laboratory after the dark: on time",lab,func(): return works.tech.known(0,"tier2"))

func site(yard):
	var b=of("builder")[0]
	var c:=cell("powerplant")
	issue([b],{"type":"build","what":"powerplant","cell":c})
	var had:=of("powerplant")
	run(90.,func(): return of("powerplant").size()>had.size())
	var s_=of("powerplant").filter(func(u): return not u in had)
	if s_.is_empty():
		ok("a site is begun",false)
		return
	var u=s_[0]
	ok("while the builder turns to it the site waits for him",told(u).stop=="coming",str(told(u)))
	run(30.,func(): return b.job.state=="build")
	run(3.)
	issue([b],{"type":"stop"})
	run(1.)
	var q:=told(u)
	ok("left by the builder the site says it stands",q.stop=="builder" and q.done>.05,str(q))
	run(3.)
	ok("and its seconds stand",absf(told(u).left-q.left)<.001,"%f %f"%[told(u).left,q.left])
	ok("a rival sees the walls but no seconds",told(u,1).what=="site" and told(u,1).left<0. and told(u,1).stop=="",str(told(u,1)))
	issue([b],{"type":"build","what":"powerplant","target":u})
	run(40.,func(): return b.job.state=="build")
	race("site: the walls are up on time",u,func(): return u.progress>=1.)

func foes():
	for i in 3: put(1,"powerplant",cell("powerplant",1))
	var yard=put(1,"factory",cell("factory",1))
	var lab=put(1,"laboratory",cell("laboratory",1))
	for i in 3: issue([yard],{"type":"produce","hull":"wasp","gun":"smoky"},false,1)
	works.tech.order_study(lab,"tier2")
	works.produce.order_worker(hq(1),"harvester")
	run(1.)
	ok("the rival is busy",[yard,lab,hq(1)].all(func(u): return not u.job.queue.is_empty()),str([yard,lab,hq(1)].map(func(u): return u.job.queue.size())))
	ok("and nothing of it is told",[yard,lab,hq(1)].all(func(u): return told(u).is_empty()),str([yard,lab,hq(1)].map(func(u): return told(u))))

func stopped(yard):
	tank(yard)
	for i in 10: s.advance(DT)
	sim.paused=true
	var was:=told(yard)
	for i in 60: s.advance(DT)
	ok("on a pause the seconds stand",absf(told(yard).left-was.left)<.001 and was.left>1.,"%f"%was.left)
	sim.paused=false
