extends "res://rts/tests/kit.gd"
# What bothered the player of reports/97_playtest.md: auto/run.ps1 check_screen [site|sure|alarm|ghost|energy|goals|pause, by commas]
const Feed=preload("res://rts/ui/economy_feed.gd")
const PARTS=["site","sure","alarm","ghost","energy","queue","pause","goals","gate","berth","aside","wreck"]
const Shell=preload("res://rts/ui/shell.gd")
var shell
var hud

func _initialize(): go.call_deferred()
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1920,1080)
	await stage()
	var args=OS.get_cmdline_user_args()
	for p in Array(args[0].split(",")) if args.size() and args[0]!="" else PARTS:
		var t=Time.get_ticks_msec()
		if not has_method("test_"+p):
			print("BAD no part ",p)
			quit(1)
			return
		await call("test_"+p)
		print("  part ",p," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()
# The whole game round the match, as the player has it.
func begin(kind:="duel"):
	if shell==null:
		shell=Shell.new()
		root.add_child(shell)
		shell.start(world)
		shell.options.motion=false
		shell.apply()
	shell.kind=kind
	shell.begin()
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	await wait(4)
func press(id:String):
	var p=shell.screens
	var z=p.zone_of(id)
	if z==null:
		ok("there is a button "+id,false,p.page)
		return
	click(p.position+z.rect.get_center()*p.k())
	await wait(3)
func builder(at:Vector2,team:=0): return sim.spawn_worker(team,"builder",at,Vector2.RIGHT)
func wait(n:=2): for i in n: await process_frame
func care(id:String): return Feed.care(sim,0).filter(func(q): return q.id==id)

# A site left for another one: it is told, and the builder comes back to it by himself.
func test_site():
	open("bare")
	rich()
	var b=builder(hq().at+hq().get_meta("front")*12.)
	var half=func(share:float):
		return of("powerplant").filter(func(u): return u.progress>=share and u.progress<1.)
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")})
	ok("nothing is called abandoned while he works",care("site").is_empty())
	run(80.,func(): return half.call(.5).size()>0)
	var left=half.call(.5)
	ok("the site is half done",left.size()==1)
	if left.is_empty(): return
	left=left[0]
	ok("and still nobody complains",care("site").is_empty())
	issue([b],{"type":"build","what":"separator","cell":cell("separator")})
	ok("called away: the plate says so",care("site").size()==1 and care("site")[0].units==[left.id] and care("site")[0].urgent,str(care("site")))
	s.marks.fence(1.)
	ok("a cage stands round it",s.marks.nets.has(left) and s.marks.nets.size()==1,str(s.marks.nets.size()))
	run(120.,func(): return of("separator").any(func(u): return u.progress>=1.))
	run(12.)
	ok("the other one stands, he is on his way back",b.order.type=="build" and b.order.get("target")==left,b.order.type)
	run(60.,func(): return left.progress>=1.)
	ok("the left one is finished without an order",left.progress>=1.,"%.2f"%left.progress)
	run(8.)
	ok("then he rests",b.idle() and care("site").is_empty(),b.order.type)
	s.marks.fence(1.)
	ok("and the cage is gone",s.marks.nets.is_empty())
	# an order of the player comes first
	issue([b],{"type":"build","what":"powerplant","cell":cell("powerplant")})
	run(80.,func(): return half.call(.3).size()>0)
	issue([b],{"type":"stop"})
	run(6.)
	ok("told to stop he stands",b.idle(),b.order.type)
	issue([b],{"type":"move","point":hq().at+hq().get_meta("front")*20.})
	run(15.)
	ok("told to drive away he stays there",b.idle() and care("site").size()==1,b.order.type)
	# under fire it waits
	left=half.call(0.)[0]
	sim.hurt(left,1.)
	ok("a site under fire does not call him",works.build.unfinished(b)==null)
	run(9.)
	ok("in peace it does",works.build.unfinished(b)==left)
	# the computer's side is not touched
	works.deposits.bold[0]=true
	ok("the computer sees to its sites itself",works.build.unfinished(b)==null)
	works.deposits.bold.erase(0)
	await close()

# Nothing ends a match at one press.
func test_sure():
	await begin()
	var p=shell.screens
	for id in ["surrender","restart"]:
		key("F10")
		await wait(3)
		await press(id)
		ok("%s: asked, the match stands"%id,p.page=="sure" and shell.session==s and sim.paused,p.page)
		ok("  how long it has been going",p.texts.any(func(q): return q[1]=="Партия идёт "+p.Look.clock(sim.clock)))
		ok("  under Enter lies the harmless answer",p.items()[p.pointer][0]=="back")
		key("Enter")
		await wait()
		ok("  no: back on the pause",p.page=="pause" and shell.session==s)
		await press(id)
		key("Escape")
		await wait()
		ok("  Esc: back on the pause",p.page=="pause")
		await press("resume")
		ok("  and on with the match",p.page=="" and not sim.paused)
	key("F10")
	await wait(3)
	var gap=func(a,b): return p.zone_of(b).rect.position.y-p.zone_of(a).rect.end.y
	ok("they stand apart from the settings",gap.call("settings","restart")>gap.call("keys","settings")+15.)
	# one press from the pause, as it was before the keys became a leaf of the settings (428)
	await press("keys")
	var straight:bool=p.page=="keys"
	await press("settings")
	key("Escape")
	await wait()
	ok("the keys are one press from the pause, Esc leads back to it",straight and p.page=="pause",p.page)
	await press("restart")
	await press("yes")
	await wait(4)
	ok("yes: a new match",shell.session!=s and shell.session.sim.clock<2. and p.page=="")
	s=shell.session
	key("F10")
	await wait(3)
	await press("surrender")
	await press("yes")
	ok("yes: given up",p.page=="result" and not p.result.won)
	await press("restart")
	ok("after the match nothing is asked",p.page=="" and shell.session!=s)
	shell.close_match()
	await wait()

# What is hit is said by its name, and the headquarters outweighs everything.
func test_alarm():
	await begin("bare")
	var home=hq().at
	var front=hq().get_meta("front")
	var plate=func()->String:
		s.ui.refresh()
		hud.refresh()
		return str(hud.alarm.data.text) if hud.alarm.visible else ""
	var hit=func(u):
		if u.c: u.body.hp-=5.
		else: sim.hurt(u,5.)
		sim.step(DT)
	var tank=sim.spawn_tank(0,["viking","smoky",0,0],home+front*14.,front)
	var plant=put(0,"powerplant",cell("powerplant"))
	var lab=put(0,"laboratory",cell("laboratory"))
	run(1.)
	ok("quiet at first",plate.call()=="",plate.call())
	hit.call(tank)
	ok("a tank: as before",plate.call()=="Нас атакуют",plate.call())
	hit.call(lab)
	ok("the laboratory next to it is told at once",plate.call()=="Ломают лабораторию",plate.call())
	hit.call(hq())
	ok("the headquarters outweighs it",plate.call()=="Штаб под огнём",plate.call())
	hit.call(plant)
	hit.call(tank)
	ok("nothing smaller covers it",plate.call()=="Штаб под огнём",plate.call())
	key("Space")
	await wait()
	ok("Space leads to the headquarters",Vector2(s.cam.goal.x,s.cam.goal.z).distance_to(home)<4.,str(s.cam.goal))
	run(9.)
	ok("in peace the plate goes",plate.call()=="",plate.call())
	hit.call(plant)
	ok("later the station is told by its name",plate.call()=="Ломают электростанцию",plate.call())
	var n=s.ui.alerts.size()
	for i in 20: hit.call(plant)
	ok("the same place does not repeat itself",s.ui.alerts.size()==n)
	shell.close_match()
	await wait()

# A building hangs under the pointer from the first frame, whatever the ground is.
func test_ghost():
	open("duel")
	rich()
	var build=works.build
	s.selection.set_units([of("builder")[0]])
	# the worst ground: rocks and slopes all round, the search goes through everything
	var worst=Vector2i(-999,-999)
	var far=0
	var home=build.cell_of(hq().at)
	for x in range(-14,15,2):
		for y in range(-14,15,2):
			var c=home+Vector2i(x,y)
			if s.cam.ground(screen_at(build.centre(c)))==null: continue
			if build.can_build(0,"factory",build.nearby(0,"factory",c),-1.,false)!="":
				worst=c
				far+=1
	ok("there is ground where nothing fits",worst.x!=-999,"%d places"%far)
	s.cam.look_at_point(build.centre(worst),true)
	sim.blind=false
	s.controls.command("build_factory")
	s.controls.siting.stop()
	var at=screen_at(build.centre(worst))
	var g=s.controls.ghost(at)
	ok("the first frame: a grey one under the pointer",g.has("waiting") and g.cell==worst,str(g))
	var frames=0
	while s.controls.siting.busy and frames<5000:
		s.controls.look_round()
		frames+=1
		g=s.controls.ghost(at)
		if g.is_empty(): break
	ok("it never vanishes and ends with a reason",not g.is_empty() and not g.has("waiting") and g.reason!="","%d frames, %s"%[frames,g])
	# asked anew every half a second, the answer stays in its colour
	s.controls.siting.done_at=-10000
	g=s.controls.ghost(at)
	ok("the same place asked again does not go grey",not g.has("waiting") and g.reason!="",str(g))
	for i in 5000:
		if not s.controls.siting.busy: break
		s.controls.look_round()
	# to another place that needs a long search
	var good=cell("factory")
	s.cam.look_at_point(build.centre(good),true)
	var to=screen_at(build.centre(good))
	g=s.controls.ghost(to)
	ok("a new place: for a few frames the old one stays",not g.has("waiting"),str(g))
	for i in 5000:
		if not s.controls.siting.busy: break
		s.controls.look_round()
	g=s.controls.ghost(to)
	ok("then it is green there",g.get("cell")==good and g.reason=="",str(g))
	sim.blind=true
	s.controls.set_mode("")
	await close()

# A station paid for and standing earlier in the line of the builder counts for what is ordered behind it.
func test_energy():
	open("bare")
	rich()
	var p=purse()
	var b=builder(hq().at+hq().get_meta("front")*12.)
	p.reserve("test",p.spare()-3)
	var place=func(type:String,queued:=false): return issue([b],{"type":"build","what":type,"cell":cell(type)},queued)
	var used:int=p.used()
	var button=func(id:String):
		s.selection.set_units([b])
		s.controls.set_mode("build")
		s.ui.refresh()
		var q=s.ui.state.commands.filter(func(c): return c.id==id)[0]
		s.controls.set_mode("")
		return q
	var r=place.call("factory",true)
	ok("no station in sight: refused as before",r.done.is_empty() and r.reason=="Нет энергии: нужно 8, свободно 3, нужна электростанция",r.reason)
	ok("  and the button is grey",not button.call("build_factory").enabled)
	place.call("powerplant")
	ok("a station ordered: the button lives",button.call("build_factory").enabled,button.call("build_factory").reason)
	var money=p.minerals
	r=place.call("factory")
	ok("a factory goes behind it, even without Shift",r.done==[b] and b.queue.size()==1 and b.order.what=="powerplant",r.reason)
	ok("  paid, its energy is not taken yet",p.minerals==money-50. and p.used()==used and not p.deficit(),"%d of %d"%[p.used(),p.supply()])
	r=place.call("separator",true)
	ok("a second one still fits",r.done==[b],r.reason)
	r=place.call("separator",true)
	ok("a third one does not: 3+20 are 8, 8 and 7",r.done.is_empty() and r.reason.begins_with("Нет энергии: нужно 8, свободно 7"),r.reason)
	var worst=[false]
	run(160.,func():
		worst[0]=worst[0] or p.deficit()
		return of("separator").any(func(u): return u.progress>=1.))
	ok("all three stand, never short on the way",of("factory").size()==1 and of("separator").size()==1 and not worst[0],"%s of %d"%[p.used(),p.supply()])
	ok("the books are right",p.used()==used+16 and p.supply()==40,"%d"%p.used())
	# the station is given up before it is done
	run(10.)
	p.reserve("more",p.spare()-3)
	used=p.used()
	place.call("powerplant")
	place.call("factory",true)
	money=p.minerals
	run(60.,func(): return of("powerplant").any(func(u): return u.progress>.2 and u.progress<1.))
	var site=of("powerplant").filter(func(u): return u.progress<1.)[0]
	var told=[]
	sim.note.connect(func(_t,text): told.append(text))
	issue([site],{"type":"cancel"})
	run(4.)
	ok("the station is cancelled: the factory goes with its money back",works.build.plans.is_empty() and absf(p.minerals-money-50.-35.*.75)<.01 and b.idle(),"%.1f, %s"%[p.minerals-money,b.order.type])
	ok("  no energy hangs in the books",p.used()==used and not p.deficit(),"%d, was %d"%[p.used(),used])
	ok("  and it is said",told.any(func(q): return q.begins_with("Завод: стройка снята") and "Нет энергии: нужно 8" in q),str(told))
	# called away altogether
	place.call("powerplant")
	place.call("factory",true)
	issue([b],{"type":"stop"})
	run(2.)
	ok("told to stop: both paid back",works.build.plans.is_empty() and p.used()==used,str(p.used()))
	ok("the purse balances",absf(p.minerals-p.balance())<.01)
	await close()

# On the pause the field is in sight and there is a way to the menu.
func test_pause():
	await begin()
	var p=shell.screens
	key("F10")
	await wait(3)
	ok("the plate leaves the middle of the screen free",p.zones.all(func(z): return z.rect.end.x<p.units.x*.33),str(p.zones.map(func(z): return z.rect.end.x)))
	ok("the field is not covered with frosted glass",p.backs[0].material.get_shader_parameter("kind")==2)
	await press("menu")
	ok("to the menu: asked first",p.page=="sure" and shell.session==s)
	await press("back")
	await press("menu")
	await press("yes")
	ok("yes: the menu, the match is gone",p.page=="menu" and shell.session==null)
	await press("settings")
	await press("keys")
	ok("the laboratory has its key on the page",p.texts.any(func(q): return q[1].begins_with("лаборат")))
	await press("back")

# Three lines of the first match: they go out as they are done, and for good.
func test_goals():
	await begin()
	var o=shell.options
	o.last=""
	o.goals=true
	shell.begin()
	hud=shell.hud
	s=shell.session
	sim=s.sim
	works=sim.works
	s.cam.edge_scroll=false
	sim.parts=sim.parts.filter(func(p): return not "bot" in str(p.get_script().resource_path))
	rich()
	var g=hud.goals
	var ids=func()->Array:
		hud.refresh()
		return g.data.lines.map(func(q): return q.id+("+" if q.done else "")) if g.visible else []
	await wait(12)
	ok("three lines in the first match",ids.call()==["base","tanks","win"],str(ids.call()))
	ok("under the plate of who waits, over nothing",not Rect2(g.home,g.size).intersects(Rect2(hud.care.home,hud.care.size)) and not Rect2(g.home,g.size).intersects(Rect2(hud.minimap.home,hud.minimap.size)))
	put(0,"separator",cell("separator"))
	ok("half of a line is not the line",ids.call()==["base","tanks","win"])
	put(0,"powerplant",cell("powerplant"))
	ok("done: it is ticked",ids.call()==["base+","tanks","win"],str(ids.call()))
	run(5.)
	ok("  and goes out",ids.call()==["tanks","win"],str(ids.call()))
	works.stats[0].tanks=3
	hud.refresh()
	ok("the tanks are counted",g.data.lines[0].text.ends_with("3 из 5"),g.data.lines[0].text)
	works.stats[0].tanks=5
	hud.refresh()
	run(5.)
	ok("one line is left",ids.call()==["win"],str(ids.call()))
	await wait(3)
	var z=g.zone_of("goals:close")
	click(g.position+z.rect.get_center()*g.k())
	await wait(3)
	ok("the cross puts it away for good",ids.call()==[] and not o.goals)
	o.goals=true
	shell.finish(true,"")
	ok("a finished match as well",not o.goals and o.last!="")
	shell.begin()
	hud=shell.hud
	await wait(4)
	ok("the second match has none",not hud.goals.visible and not hud.guide)
	# the lobby
	var l=shell.lobby
	ok("the usual level is the middle one",l.playing()[1].who=="medium",l.playing()[1].who)
	shell.go_easy()
	ok("the first match of all is against the easy one",l.playing().size()==2 and l.playing()[1].who=="easy")
	shell.open_menu()
	await press("play")
	var p=shell.screens
	ok("the setup page says what the level is like",p.texts.any(func(q): return q[1].begins_with("Лёгкий первые")))
	await press("who:1:medium")
	ok("  the middle one attacks early",p.texts.any(func(q): return q[1].begins_with("Средний нападает рано")),str(p.page))


# Own tanks told to hold right before the gate: what is built then must still get out.
func test_gate():
	open("bare")
	rich()
	put(0,"powerplant",cell("powerplant"))
	var f=put(0,"factory",cell("factory"))
	var out=works.build.front(f.job.yaw)
	var side=Vector2(-out.y,out.x)
	var plug=[]
	for i in 3: plug.append(sim.spawn_tank(0,["viking","smoky",0,0],f.at+out*7.+side*(i-1)*3.6,out))
	issue(plug,{"type":"hold"})
	for i in 2: issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	run(90.,func(): return f.job.queue.is_empty() and f.job.mover==null)
	var made=of("tank").filter(func(u): return not u in plug)
	ok("the gate is plugged and both tanks are made",made.size()==2,str(made.size()))
	var walls=works.build.rect_at(f.at,f.half)
	ok("neither stands in the walls",made.all(func(u): return not walls.has_point(u.pos()) and sim.field.space(u.pos())>0.),str(made.map(func(u): return u.pos()-f.at)))
	var far=hq().at+hq().get_meta("front")*34.
	issue(made,{"type":"move","point":far})
	run(25.)
	ok("and they drive where they are told",made.all(func(u): return u.pos().distance_to(far)<12.),str(made.map(func(u): return u.pos().distance_to(far))))
	# a dozen in a row and nobody calls them away: they gather at the gate
	await close()
	open("bare")
	rich(0,3000.,900.)
	sim.purses[0].tier=3
	for i in 3: put(0,"powerplant",cell("powerplant"))
	f=put(0,"factory",cell("factory"))
	var from=sim.clock
	for i in 14:
		run(40.,func(): return f.job.queue.size()<2)
		issue([f],{"type":"produce","hull":"hornet","gun":"railgun"})
	run(120.,func(): return f.job.queue.is_empty() and f.job.mover==null)
	walls=works.build.rect_at(f.at,f.half)
	made=of("tank")
	var shut=made.filter(func(u): return walls.has_point(u.pos()) or sim.field.space(u.pos())<=0.)
	ok("fourteen in a row, none is left in the walls",made.size()==14 and shut.is_empty(),"%d made, %d inside"%[made.size(),shut.size()])
	ok("and the crowd at the gate does not hold them up",(sim.clock-from)/14.<14.,"%.1f s each"%((sim.clock-from)/14.))
	await close()

# The energy promised to a waiting building has been taken by somebody else: the builder never stands there in silence.
func test_queue():
	var said=[]
	var p
	var start=func(seats:int)->Array:
		open("bare")
		rich()
		said.clear()
		sim.note.connect(func(_t,text): said.append(text))
		purse().reserve("test",purse().spare()-3)
		var out=[]
		for i in seats: out.append(builder(hq().at+hq().get_meta("front")*(12.+i*5.)))
		return out
	var place=func(b,type:String,queued:=true): return issue([b],{"type":"build","what":type,"cell":cell(type)},queued)
	# the tanks eat the first station, the second one lies behind the factory
	var b=start.call(1)[0]
	p=purse()
	for type in ["powerplant","factory","powerplant"]: place.call(b,type,type!="powerplant" or b.order.type=="build")
	ok("a station, a factory, a station in one line",b.queue.size()==2 and works.build.plans.size()==3)
	run(80.,func(): return p.plants==1)
	p.reserve("tanks",p.spare()-2)
	run(12.)
	ok("the station further on goes first",b.order.type=="build" and b.order.what=="powerplant" and b.queue.size()==1 and b.queue[0].what=="factory",str(b.order.get("what")))
	ok("  and he says so",said.has("Завод подождёт: сначала станция"),str(said))
	run(120.,func(): return of("factory").any(func(u): return u.progress>=1.))
	ok("  then the factory stands",p.plants==2 and of("factory").size()==1 and not p.deficit() and works.build.plans.is_empty(),"%d plants"%p.plants)
	await close()
	# the second one is eaten too
	b=start.call(1)[0]
	p=purse()
	place.call(b,"powerplant",false)
	place.call(b,"factory")
	var money=p.minerals
	run(80.,func(): return p.plants==1)
	p.reserve("tanks",p.spare()-2)
	run(12.)
	ok("no station anywhere: given up, paid back, and said what is missing",works.build.plans.is_empty() and p.minerals==money+50. and said.any(func(q): return q.ends_with("Нет энергии: нужно 8, свободно 2, нужна электростанция")),str(said))
	ok("  the builder is free",b.idle(),b.order.type)
	await close()
	# another builder brings one
	var two=start.call(2)
	p=purse()
	place.call(two[0],"powerplant",false)
	place.call(two[0],"factory")
	run(80.,func(): return p.plants==1)
	p.reserve("tanks",p.spare()-2)
	place.call(two[1],"powerplant",false)
	run(12.)
	ok("he waits for the station of another and says it once",works.build.plans.size()+of("powerplant").size()>=2 and said.count("Завод ждёт станцию другого строителя")==1,str(said))
	run(120.,func(): return of("factory").any(func(u): return u.progress>=1.))
	ok("  and then builds",of("factory").size()==1 and not p.deficit())
	await close()
	# the other one walks a beat for ever, his station never comes
	two=start.call(2)
	p=purse()
	place.call(two[0],"powerplant",false)
	place.call(two[0],"factory")
	issue([two[1]],{"type":"patrol","point":two[1].pos()+hq().get_meta("front")*12.})
	place.call(two[1],"powerplant")
	run(80.,func(): return p.plants==1)
	p.reserve("tanks",p.spare()-2)
	run(12.)
	ok("a station behind a patrol is not waited for",two[0].idle() and said.any(func(q): return q.begins_with("Завод: стройка снята")),str(said))
	await close()
	# a station that was left half done
	b=start.call(1)[0]
	p=purse()
	place.call(b,"powerplant",false)
	run(80.,func(): return of("powerplant").any(func(u): return u.progress>.4))
	place.call(b,"factory")
	var first=of("powerplant")[0]
	run(60.,func(): return p.plants==1)
	p.reserve("tanks",p.spare()-2)
	var site=works.raise_building(0,"powerplant",works.build.centre(cell("powerplant")),0.,35.)
	site.progress=.5
	run(12.)
	ok("one that was left half done is finished first",b.order.get("target")==site and first.progress>=1.,str(b.order.get("what")))
	run(120.,func(): return of("factory").any(func(u): return u.progress>=1.))
	ok("  then the factory",p.plants==2 and of("factory").size()==1)
	await close()
	# at the ceiling of the level no station helps
	b=start.call(1)[0]
	p=purse()
	for i in 3: put(0,"powerplant",cell("powerplant"))
	p.reserve("test",p.spare()+p.used())
	p.plants=2
	place.call(b,"powerplant",false)
	p.reserve("test",56)
	place.call(b,"factory")
	ok("a factory ordered behind the last station of the level",b.queue.size()==1 and works.build.plans[-1].has("waits"),"%d of %d"%[p.used(),p.supply()])
	p.reserve("tanks",p.cap()-p.used())
	run(90.)
	ok("at the ceiling it is given up and said why",works.build.plans.is_empty() and b.idle() and said.any(func(q): return q.ends_with("достигнут потолок уровня")),"%s, %d of %d"%[said,p.used(),p.supply()])
	await close()

# A machine falls with its shield on: the dome bursts and is gone long before the fire is out. The wreck must burn down and
# clear itself all the same. (It stumbled over the missing dome and tried again every frame till the end of the match.)
func test_wreck():
	open("bare")
	var Shield=preload("res://rts/shield.gd")
	var list=[]
	for i in 3: list.append(sim.spawn_tank(0,["hornet","smoky",0,0],sim.field.settle(hq().at+hq().get_meta("front")*(24.+i*6.),3.),Vector2.RIGHT))
	var worker=sim.spawn_worker(0,"harvester",sim.field.settle(hq().at+hq().get_meta("front")*48.,3.),Vector2.RIGHT)
	var bodies=list.map(func(u): return u.body)+[worker.body]
	for b in [bodies[0],bodies[3]]: Shield.on(b,0)
	var flash=MeshInstance3D.new()          # as the pictures of a shot do: taken from one tank and hung on another
	flash.mesh=QuadMesh.new()
	bodies[1].add_child(flash)
	for b in bodies: b.destroy()
	var fires=get_nodes_in_group("blast27").filter(func(d): return d.unit in bodies)
	ok("four wrecks burn",fires.size()==4)
	ok("neither the dome nor the flash is repainted",fires.all(func(d): return d.paints.all(func(m): return m[0]!=flash and m[0].name!="Shield")) and fires.all(func(d): return not d.paints.is_empty()))
	for b in [bodies[0],bodies[3]]: Shield.of(b).pop()
	flash.reparent(bodies[2])
	for u in [list[0],list[1],list[2]]:
		sim.forget(u)
		sim.fight.remove(u.c)
		sim.fleet.remove(u.m)
	sim.forget(worker)
	bodies[2].queue_free()                   # the match may put a machine away before its fire is out
	for i in 180:
		for d in get_nodes_in_group("blast27"):
			d.set_process(false)
			d._process(DT)
		for b in bodies: if is_instance_valid(b) and Shield.of(b): Shield.of(b).step(DT)
		if i%10==0: await process_frame
	await wait(2)
	ok("six seconds later all four are cleared away",get_nodes_in_group("blast27").is_empty(),"%d left"%get_nodes_in_group("blast27").size())
	await close()

# The first building of a match, wherever the player puts it: the builder does not circle before the line of his berth.
func test_berth():
	open("duel")
	var cells=[]
	var home=works.build.cell_of(hq().at)
	for type in ["separator","powerplant","factory"]:
		for x in range(-8,9,2):
			for y in range(-8,9,2):
				var c=home+Vector2i(x,y)
				if works.build.can_build(0,type,c,-1.,false)=="": cells.append([type,c])
	await close()
	var near=[]              # seconds from 8-10 m off
	var lost=[]              # and from anywhere: beyond a straight drive at full speed
	var where=""
	for q in cells:
		open("duel")
		var b=of("builder")[0]
		var from=b.pos()
		issue(of("harvester"),{"type":"stop"})       # who crosses his way is another matter
		issue([b],{"type":"build","what":q[0],"cell":q[1]})
		run(.1)
		var far=from.distance_to(b.job.spot+b.job.face*4.)
		var t=.1+run(20.,func(): return b.job.state in ["turn","back","build"])
		if far>=8. and far<=10.: near.append(t)
		if lost.is_empty() or t-far/b.m.top>lost.max(): where="%s %s, %.0f m in %.1f s"%[q[0],q[1],far,t]
		lost.append(t-far/b.m.top)
		await close()
	lost.sort()
	ok("from 8-10 m off the walls go up within 4 s",near.size()>4 and near.max()<=4.,"%d places, the worst %.1f s"%[near.size(),near.max()])
	ok("from anywhere he loses less than 6.5 s",lost[-1]<6.5,"%d places, half %.1f s, 9 of 10 %.1f, the worst %.1f: %s"%[lost.size(),lost[lost.size()/2],lost[lost.size()*9/10],lost[-1],where])

# Sent off somebody else's site a machine drives aside and then goes on with what it was told.
func test_aside():
	open("bare")
	rich()
	var p=purse()
	var front:Vector2=hq().get_meta("front")
	var site=cell("factory")
	var at=works.build.centre(site)
	var one=builder(at+front*12.)
	# another builder with two buildings before him, on the very spot
	var two=builder(at)
	issue([one],{"type":"build","what":"factory","cell":site})
	var next=[cell("powerplant")]
	issue([two],{"type":"build","what":"powerplant","cell":next[0]})
	next.append(cell("separator",0,null,next))
	issue([two],{"type":"build","what":"separator","cell":next[1]},true)
	two.m.pinned=true                        # he does not leave by himself before the first one is there
	# a tank with a road of three points and one that holds
	var tank=sim.spawn_tank(0,["viking","smoky",0,0],at+Vector2(2.5,2.5),front)
	var post=sim.spawn_tank(0,["viking","smoky",0,0],at-Vector2(2.5,2.5),front)
	issue([post],{"type":"hold"})
	tank.order={"type":"idle"}
	tank.queue=[{"type":"move","point":at+front*30.,"click":at+front*30.,"arrive":1.,"pace":6.,"group":[tank]},{"type":"move","point":at+front*40.,"click":at+front*40.,"arrive":1.,"pace":6.,"group":[tank]}]
	var spent=p.spent
	var r=works.build.rect_at(at,works.build.cfg.size.factory[0])
	for u in [two,tank,post]: works.build.shoo(u,r)
	ok("the builder keeps both of his buildings",two.order.type=="move" and two.queue.size()==2 and two.queue.all(func(o): return o.type=="build") and works.build.plans.size()==3,"%s, %d in his line, %d plans"%[two.order.type,two.queue.size(),works.build.plans.size()])
	ok("the tank keeps its road",tank.order.has("aside") and tank.queue.size()==2)
	ok("the post is a post again afterwards",post.queue.size()==1 and post.queue[0].type=="hold")
	for i in 5: for u in [two,tank,post]: works.build.shoo(u,r)
	ok("asked again and again the line does not grow",two.queue.size()==2 and tank.queue.size()==2 and post.queue.size()==1,"%d %d %d"%[two.queue.size(),tank.queue.size(),post.queue.size()])
	two.m.pinned=false
	run(170.,func(): return ["factory","powerplant","separator"].all(func(k): return of(k).any(func(u): return u.progress>=1.)))
	ok("all three buildings stand",["factory","powerplant","separator"].all(func(k): return of(k).size()==1 and of(k)[0].progress>=1.),str(["factory","powerplant","separator"].map(func(k): return of(k).size())))
	ok("nothing was paid back on the way",p.refunded==0. and p.spent==spent,"%.0f"%p.refunded)
	ok("the tank came to the end of its road",tank.pos().distance_to(at+front*40.)<4.,str(tank.pos().distance_to(at+front*40.)))
	ok("the post stands off the walls and holds",post.order.type=="hold" and not works.build.rect_at(at,4.).has_point(post.pos()),post.order.type)
	await close()
