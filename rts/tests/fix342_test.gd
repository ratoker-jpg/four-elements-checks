extends "res://rts/tests/kit.gd"
# Brief 342: the findings of report 332 about the computer's side, B7..B10. auto/run.ps1 check_fix342 [part,part]
const Bot=preload("res://rts/bot/bot.gd")

func _initialize():
	create_timer(170.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	await stage()
	var args=OS.get_cmdline_user_args()
	var names=Array(args[0].split(",",false)) if args.size()>0 and args[0]!="" else ["b7","b8_place","b8_lost","b9","b10"]
	for name in names:
		var t=Time.get_ticks_msec()
		open("bare")
		rich(0,5000.,500.)
		rich(1,5000.,500.)
		for team in 2: sim.purses[team].tier=3
		await call(name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

# A finished building as near to a point as the rules allow.
func by(type:String,p:Vector2,team:=0): return put(team,type,cell(type,team,p))

# B7: a builder sent to a site that has walls already, and no way there. The bot must not leave him at it for ever.
func b7():
	var bot=Bot.new(sim,0,"hard",1)
	var at:Vector2=cell_point("powerplant",hq(0).at+(-hq(0).at).normalized()*22.)
	var site=works.raise_building(0,"powerplant",at,0.,0.)
	site.progress=.2
	site.hp_left=site.full*.3
	var start:Vector2=sim.field.settle(at+(-at).normalized()*16.,3.)
	var w=sim.spawn_worker(0,"builder",start,Vector2.RIGHT)
	sim.step(DT)
	issue([w],{"type":"build","target":site})
	run(5.,func(): return w.job.state=="to site")
	run(.5)
	ok("b7: he is on his way to the site",w.order.type=="build" and w.job.state=="to site",w.job.state)
	# the way is shut when he has set out: a pen round him, nothing can be driven out of it
	var p:Vector2=w.pos()
	var i=-100
	for q in [Rect2(p.x-9,p.y-9,18,3),Rect2(p.x-9,p.y+6,18,3),Rect2(p.x-9,p.y-6,3,12),Rect2(p.x+6,p.y-6,3,12)]:
		works.blocks.add(i,q)
		i-=1
	for m in sim.fleet.units: if not m.arrived: m.due=true
	var given:=0
	var was:Dictionary=w.order
	for k in 150*30:
		sim.step(DT)
		if k%15==0:
			bot.view.refresh()
			bot.base.construct()
			if OS.has_environment("RTS_PROBE") and k%300==0: print("  probe ",k/30," s: ",w.order.type," ",w.job.state," ",snappedf(w.m.p.distance_to(p),.1)," m, arrived ",w.m.arrived," t ",snappedf(w.job.get("t",0.),.1)," walls ",snappedf(site.progress,.01)," sent ",bot.base.sent.get(site.id)," stage ",bot.base.stage," apm ",bot.given.size()," plans ",works.build.plans.size())
			if not is_same(was,w.order):
				was=w.order
				given+=1
		if not site.alive or site.progress>=1.: break
	ok("b7: the pen holds the builder",w.pos().distance_to(p)<10.,"%.0f m from where he began"%w.pos().distance_to(p))
	ok("b7: the bot gives up the site nobody can reach, or gets it built",not site.alive or site.progress>=1.,"after 150 s: progress %.2f, orders given anew %d, the builder is %s and %s, %.0f m from the site"%[site.progress,given,w.order.type,w.job.state,w.pos().distance_to(at)])
func cell_point(type:String,near:Vector2)->Vector2: return works.build.centre(cell(type,0,near))

# B8, placing: a reactor that only a separator can feel is never lit, for the bot lights it by the queue of a factory.
func b8_place():
	var bot=Bot.new(sim,0,"hard",1)
	var cfg:Dictionary=works.late.cfg.reactor
	var home:Vector2=hq(0).at
	var fac=by("factory",home)
	var sep=by("separator",home+(-home).normalized()*62.)
	bot.view.refresh()
	var only_sep:=0
	var by_factory:=0
	var mid:Vector2i=works.build.cell_of(sep.at)
	for x in range(-16,17):
		for y in range(-16,17):
			var c:Vector2=works.build.centre(mid+Vector2i(x,y))
			if not bot.late.apart(c): continue
			if c.distance_to(c.clamp(fac.at-Vector2.ONE*fac.half,fac.at+Vector2.ONE*fac.half))<=float(cfg.radius): by_factory+=1
			else: only_sep+=1
	ok("b8: the factory and the separator stand far apart",fac.at.distance_to(sep.at)>float(cfg.radius)+fac.half*2.,"%.0f m"%fac.at.distance_to(sep.at))
	ok("b8: no place is taken where only a separator would feel the reactor",only_sep==0,"%d places by the separator alone, %d with the factory"%[only_sep,by_factory])
	var mid2:Vector2i=works.build.cell_of(fac.at)
	var near:=0
	for x in range(-16,17):
		for y in range(-16,17): if bot.late.apart(works.build.centre(mid2+Vector2i(x,y))): near+=1
	ok("b8: places within reach of a factory are still found",near>0,str(near))

# B8, later: the only factory in reach of the reactor is gone and another stands far off. It must not block a new reactor.
func b8_lost():
	var bot=Bot.new(sim,0,"hard",1)
	var home:Vector2=hq(0).at
	var fac=by("factory",home)
	var spot:=Vector2i(-999,-999)
	bot.view.refresh()
	var mid:Vector2i=works.build.cell_of(fac.at)
	for x in range(-12,13):
		for y in range(-12,13):
			var c=mid+Vector2i(x,y)
			if spot.x==-999 and bot.late.apart(works.build.centre(c)) and works.build.can_build(0,"reactor",c,-1.,false)=="": spot=c
	ok("b8: a place for the first reactor",spot.x!=-999)
	if spot.x==-999: return
	var r=put(0,"reactor",spot)
	bot.war.scouted[1]=bot.view.now()
	bot.view.refresh()
	ok("b8: while its factory stands there is no second reactor",bot.late.against()=="stands",bot.late.against())
	sim.fall(fac)
	var far=by("factory",home+(-home).normalized()*70.)
	bot.war.scouted[1]=bot.view.now()
	bot.view.refresh()
	ok("b8: the new factory is out of its reach",far.at.distance_to(r.at)>float(works.late.cfg.reactor.radius)+far.half,"%.0f m"%far.at.distance_to(r.at))
	ok("b8: a reactor no factory can feel does not stand in the way of a new one",bot.late.against()!="stands",bot.late.against())

# B9: the rival headquarters changed in the middle of a siege, and there is no way out to guard at the new one.
func b9():
	var bot=Bot.new(sim,0,"hard",1)
	var home:Vector2=hq(0).at
	for d in works.deposits.list: d.endless=false          # as on the maps that have no endless ore: nothing else to hold
	var ids={}
	for i in 10:
		var u=sim.spawn_tank(0,["hunter","smoky",1,1],home+(-home).normalized()*(14.+i),Vector2.RIGHT)
		if u: ids[u.id]=true
	var foe=sim.spawn_tank(1,["hunter","smoky",1,1],home+(-home).normalized()*30.,Vector2.LEFT)
	sim.step(DT)
	bot.view.refresh()
	bot.view.seen=[foe]
	bot.war.wave=ids
	bot.war.state="siege"
	bot.war.since=bot.view.now()
	bot.war.hunted=bot.view.now()
	var p:Vector2=bot.war.target()
	bot.war.exits_[[p,bot.view.home().at]]=[]
	bot.war.siege()
	ok("b9: with no way out to hold the siege becomes an attack",bot.war.state=="attack",bot.war.state)

# B10: there was no room for a laboratory a moment ago. The rest of the building goes on.
func b10():
	works.tech.free=false
	var bot=Bot.new(sim,0,"hard",1)
	var home:Vector2=hq(0).at
	for type in ["powerplant","powerplant","powerplant","powerplant","powerplant","factory","separator"]: by(type,home)
	bot.view.refresh()
	ok("b10: it wants a laboratory",bot.study.wants_lab())
	bot.base.no_room["outpost"]=bot.view.now()+30.
	bot.base.no_room["laboratory"]=bot.view.now()+30.
	var type:String=bot.base.next_type()
	ok("b10: no room for the laboratory, so the radar is not held back by it",type=="radar",type+" ("+bot.base.why_+")")
	by("radar",home)
	bot.view.refresh()
	type=bot.base.next_type()
	ok("b10: and the list goes on past the laboratory",type!="laboratory" and type!="",type+" ("+bot.base.why_+")")
	bot.base.no_room.erase("laboratory")
	ok("b10: after the pause the laboratory is back",bot.base.next_type()=="laboratory",bot.base.next_type())
