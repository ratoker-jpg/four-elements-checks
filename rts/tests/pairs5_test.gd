extends "res://rts/tests/step4_test.gd"
# The five newer pairs (brief 102): auto/run.ps1 check_pairs5 [part,part]
const MORE=["book","harvester","builder","laboratory","thrifty","reactor","shield","bot"]
const IDS=["harvester_cargo","harvester_speed","builder_floor","builder_fast","laboratory_fast","laboratory_cheap","reactor_long","reactor_strong","shield_wide","shield_hard"]

func go():
	await stage()
	Match.forced=["green","yellow"]
	var args=OS.get_cmdline_user_args()
	var parts=MORE
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		if not has_method("test_"+name):
			print("BAD no such part: ",name)
			quit(1)
			return
		fresh("duel" if name=="builder" else "bare")
		if arena==Vector2.ZERO: find_arena()
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	print("END PASS ",passed," BAD ",failed)
	quit()

func tech(): return works.tech
func learn(id:String,team:=0): tech().learn(team,id)
# The building is rebuilt into the half its side has studied.
func rebuild(b,team:=0)->bool:
	var r=issue([b],{"type":"refit"},false,team)
	run(21.)
	return r.done==[b] and tech().fit(b)!=""
func clear_of(p:Vector2)->bool: return sim.field.space(p)>3. and not sim.fleet.water.at(p) and not sim.fleet.water.paved(p)
func somewhere(fits:Callable)->Vector2:
	for r in range(0,90,2):
		for i in maxi(1,r*3):
			var p=hq().at+Vector2.from_angle(TAU*i/maxi(1,r*3))*r
			if clear_of(p) and fits.call(p): return p
	return Vector2.INF

# ---------- the list: ten halves, one of each pair, a switch for each ----------
func test_book():
	var t=tech()
	ok("ten halves in the list",IDS.all(func(id): return t.book.has(id)))
	ok("the workers' pairs on their own tab, the buildings' on theirs",t.book.harvester_cargo.section=="workers" and t.book.builder_fast.section=="workers" and t.book.reactor_long.section=="buildings")
	ok("price and time as the other pairs",IDS.all(func(id): return t.book[id].price.elements==20 and t.book[id].time==40.))
	var lab=put(0,"laboratory",cell("laboratory"))
	for id in IDS:
		var other:String=t.book[id].rival
		learn(id)
		ok("after %s the other one is shut"%id,t.can_study(lab,other)=="Взята другая половина" and t.view(0).items[other].state=="lost",t.can_study(lab,other))
		t.sides[0].done.erase(id)
		t.sides[0].half.erase(t.book[id].of)
	var all:Dictionary=t.cfg.pair.on_of
	for of in all.keys():
		t.cfg.pair.on_of=all.duplicate()
		t.cfg.pair.on_of[of]=false
		t.write_book()
		ok("switched off, %s has nothing to study"%of,IDS.all(func(id): return t.book.has(id)!=id.begins_with(of+"_")))
	t.cfg.pair.on_of=all
	late.cfg.reactor.on=false
	t.write_book()
	ok("a building the rules switch off has no pair either",not t.book.has("reactor_long") and t.book.has("shield_wide"))
	late.cfg.reactor.on=true
	t.write_book()

# ---------- the harvester: a bigger body or a faster drive ----------
func test_harvester():
	var h=harvester(arena)
	var h2=harvester(arena+Vector2(0,8),1)
	h.job.auto=false
	h2.job.auto=false
	var cap:float=works.harvest.capacity(h)
	run(1.)
	var base:float=h.m.wade            # the ground itself: a road under it counts too
	learn("harvester_cargo")
	run(8.)
	ok("a bigger body: 20 % more at once, also for one built before",near(works.harvest.capacity(h),cap*1.2),"%.0f -> %.0f"%[cap,works.harvest.capacity(h)])
	ok("and for a new one, not for the enemy",near(works.harvest.capacity(harvester(arena+Vector2(8,0))),cap*1.2) and near(works.harvest.capacity(h2),cap))
	ok("the drive is as it was",near(h.m.wade,base),"%.2f"%h.m.wade)
	tech().sides[0].done.erase("harvester_cargo")
	learn("harvester_speed")
	run(8.)
	ok("a faster drive: 50 % more",near(h.m.wade,base*1.5) and near(works.harvest.capacity(h),cap),"%.2f"%h.m.wade)
	ok("the enemy's is as it was",near(sim.traits.harvester_pace(1),1.),"%.2f"%h2.m.wade)
	var from:Vector2=h.pos()
	var far:Vector2=somewhere(func(p): return p.distance_to(from)>60.)
	var from2:Vector2=h2.pos()
	issue([h],{"type":"move","point":from+from.direction_to(far)*60.})
	issue([h2],{"type":"move","point":from2+from.direction_to(far)*60.},false,1)
	run(6.)
	var a:float=h.pos().distance_to(from)
	var b:float=h2.pos().distance_to(from2)
	ok("it is really farther after the same seconds",a>b*1.12,"%.1f m against %.1f"%[a,b])

# ---------- the builder: at home on foreign ground, or quicker at work ----------
func test_builder():
	Senses.headless(sim)      # the floor of the sides
	run(1.)
	var far=somewhere(func(p): return sim.traits.from_floor(0,p,40.)>=40.)
	var a=sim.spawn_worker(0,"builder",far,Vector2.RIGHT)
	var h=sim.spawn_worker(0,"harvester",somewhere(func(p): return p.distance_to(far)>6. and p.distance_to(far)<20.),Vector2.RIGHT)
	h.job.auto=false
	run(3.)
	ok("far from the own floor: half speed",absf(a.m.wade-.5)<.01,"%.2f"%a.m.wade)
	learn("builder_floor")
	run(8.)
	ok("at home on foreign ground: the penalty is half as large",absf(a.m.wade-.75)<.01,"%.2f, one built before"%a.m.wade)
	ok("other machines do not care",near(h.m.wade,1.) and tech().build_rate(0)==1.,"%.2f"%h.m.wade)
	tech().sides[0].done.erase("builder_floor")
	tech().sides[0].half.erase("builder")
	# the same house, the same builder: the progress of five seconds before and after the study
	var b=of("builder")[0]
	var c=cell("factory")
	var r=issue([b],{"type":"build","what":"factory","cell":c})
	var house=func(): return of("factory")
	run(60.,func(): return not house.call().is_empty() and house.call()[0].progress>.02)
	ok("the builder is at work",not house.call().is_empty(),r.reason)
	if house.call().is_empty(): return
	var f=house.call()[0]
	var p:float=f.progress
	run(5.)
	var slow:float=f.progress-p
	learn("builder_fast")
	p=f.progress
	run(5.)
	var quick:float=f.progress-p
	ok("quicker at work: 20 % more in the same five seconds",absf(quick/maxf(.0001,slow)-1.2)<.03 and tech().build_rate(1)==1.,"%.3f against %.3f"%[quick,slow])

# ---------- the laboratory: quicker ----------
func test_laboratory():
	plants(6)
	var lab=put(0,"laboratory",cell("laboratory"))
	learn("laboratory_fast")
	run(1.)
	ok("studied, not yet rebuilt: as before",near(tech().study_speed(lab),1.))
	ok("rebuilt, one that stood before",rebuild(lab))
	ok("25 % quicker",near(tech().study_speed(lab),1.25),"%.2f"%tech().study_speed(lab))
	issue([lab],{"type":"study","what":"open_hunter"})
	var t=run(30.,func(): return lab.job.queue.is_empty())
	ok("a study of 15 s goes by in 12",near(t,12.,.2),"%.2f"%t)
	ok("its price is the usual",tech().price(lab,tech().book.open_viking).elements==8)

# ---------- the laboratory: cheaper ----------
func test_thrifty():
	plants(6)
	var lab=put(0,"laboratory",cell("laboratory"))
	learn("laboratory_cheap")
	ok("studied, not yet rebuilt: the full price",tech().price(lab,tech().book.open_hunter).elements==8)
	ok("rebuilt",rebuild(lab))
	run(1.)
	ok("elements 20 % cheaper, rounded up",tech().price(lab,tech().book.open_hunter).elements==7 and tech().price(lab,tech().book.smoky_crit).elements==32,"%d, %d"%[tech().price(lab,tech().book.open_hunter).elements,tech().price(lab,tech().book.smoky_crit).elements])
	ok("the screen shows that price",tech().view(0).items.open_hunter.price.elements==7)
	ok("not for its own pair, and minerals are the same",tech().price(lab,tech().book.laboratory_fast).elements==20 and tech().price(lab,tech().book.factory_m1).minerals==80)
	var had:float=purse().elements
	issue([lab],{"type":"study","what":"open_hunter"})
	ok("that much is paid",had-purse().elements==7.,"%.0f"%(had-purse().elements))
	issue([lab],{"type":"cancel"})
	ok("and that much comes back",purse().elements==had,"%.0f of %.0f"%[purse().elements,had])
	ok("quicker it is not",near(tech().study_speed(lab),1.))
	# two laboratories, one of them plain: what is shown is what is paid
	var plain=put(0,"laboratory",cell("laboratory"))
	run(1.)
	var shown:int=tech().view(0).items.open_hunter.price.elements
	had=purse().elements
	var r=issue([plain,lab],{"type":"study","what":"open_hunter"})
	ok("two laboratories: the order goes to the cheap one, at the price shown",r.done==[lab] and shown==7 and had-purse().elements==7.,"shown %d, paid %.0f"%[shown,had-purse().elements])
	issue([lab],{"type":"cancel"})
	shown=tech().view(0,[plain]).items.open_hunter.price.elements
	had=purse().elements
	issue([plain],{"type":"study","what":"open_hunter"})
	ok("the plain one selected: its own price is shown and paid",shown==8 and had-purse().elements==8.,"shown %d, paid %.0f"%[shown,had-purse().elements])

# ---------- the reactor: longer or harder ----------
func test_reactor():
	plants(6)
	plants(6,1)
	var long_=beside(hq(),"reactor",40.)
	var f=beside(long_,"factory",15.)
	run(.5)
	ok("as built: 90 s and +40 %",near(late.drive.span(long_),90.) and near(late.drive.strong(long_),1.4))
	learn("reactor_long")
	ok("studied, not yet rebuilt: as before",near(late.drive.span(long_),90.))
	ok("rebuilt, one that stood before",rebuild(long_))
	issue([long_],{"type":"ignite"})
	run(1.)
	ok("longer: 125 s, the drive as before",near(late.drive.span(long_),125.) and near(works.tech.speed(f),1.4) and near(late.drive.view(long_).time,125.),"%.2f"%works.tech.speed(f))
	run(95.)
	ok("at 96 s it still burns",long_.alive and late.drive.burning(long_))
	run(31.)
	ok("at 125 s it blows up and what it drove is overheated as usual",not long_.alive and near(works.tech.speed(f),.25,.06),"%.2f"%works.tech.speed(f))
	tech().sides[0].done.erase("reactor_long")
	learn("reactor_strong")
	var hard=beside(hq(),"reactor",40.,Vector2.DOWN)
	var g=beside(hard,"factory",15.)
	ok("rebuilt the other way",rebuild(hard))
	issue([hard],{"type":"ignite"})
	run(1.)
	ok("harder: +55 %, for the usual 90 s",near(works.tech.speed(g),1.55) and near(late.drive.span(hard),90.),"%.2f"%works.tech.speed(g))
	# a side that is out of the game
	learn("reactor_strong",1)
	var his=beside(hq(1),"reactor",40.,Vector2.LEFT,1)
	ok("the enemy rebuilds his",rebuild(his,1))
	var witness=tank(0,his.at+Vector2(9,0),"smoky","hunter",0,false)
	witness.c.look=1e9
	issue([his],{"type":"ignite"},false,1)
	run(1.)
	sim.lost[1]=true
	run(3.)
	ok("its side is out: the reactor is silent",not late.drive.burning(his) and witness.alive and witness.body.hp==witness.body.max_hp)
	sim.lost[1]=false

# ---------- the shield: one tank more or a stronger shield ----------
func test_shield():
	plants(6)
	var kits=["mammoth","titan","dictator","viking","hunter","hornet","wasp","wasp"]
	var list=[]
	for i in kits.size(): list.append(tank(0,arena+Vector2(-14+i*4,0),"smoky",kits[i],0,false))
	for u in list: u.c.look=1e9
	var g=beside(hq(),"shield",30.)
	learn("shield_wide")
	ok("studied, not yet rebuilt: six tanks",late.ward.tanks_of(g)==6)
	ok("rebuilt, one that stood before",rebuild(g))
	var r=issue(list,{"type":"ward"})
	ok("one tank more: seven, as strong as before",r.done.size()==7 and late.ward.view(g).tanks==7 and late.ward.on[list[0].c].full==200.,"%d, %s"%[r.done.size(),r.reason])
	run(95.)
	tech().sides[0].done.erase("shield_wide")
	learn("shield_hard")
	var g2=beside(hq(),"shield",30.,Vector2.DOWN)
	ok("another one rebuilt the other way",rebuild(g2))
	g.job.rest=100.
	r=issue([g2],{"type":"ward","targets":list})
	ok("a stronger shield: 240 for six tanks",r.done.size()==6 and late.ward.on[list[0].c].full==240. and late.ward.view(g2).strength==240,"%d, %s"%[r.done.size(),r.reason])

	# both ready, the plain one built first: the one with the stronger half gives
	run(95.)
	var plain=beside(hq(),"shield",30.,Vector2.LEFT)
	run(1.)
	g2.job.rest=0.      # both selected and ready, so only the choice between them is left
	plain.job.rest=0.
	r=issue([plain,g2],{"type":"ward","targets":list})
	ok("a plain generator and a stronger one: the stronger gives",r.done.size()==6 and late.ward.on[list[0].c].full==240. and g2.job.rest>0. and plain.job.rest<=0.,"%d, %s"%[r.done.size(),r.reason])

# ---------- the bot: either half, by what it has ----------
func test_bot():
	var bot=Bot.join(sim,0,"medium",3,"tech")
	var st=bot.study
	purse().elements=200.
	var rich_=st.half_now("laboratory")
	purse().elements=5.
	ok("the laboratory: cheaper when elements are short, else quicker",rich_=="laboratory_fast" and st.half_now("laboratory")=="laboratory_cheap")
	purse().elements=5.
	tech().sides[0].half["separator"]="separator_elements"
	ok("and quicker for a side that cooks elements",st.half_now("laboratory")=="laboratory_fast")
	tech().sides[0].half.erase("separator")
	var one=st.half_now("reactor")
	for i in 2: put(0,"factory",cell("factory"))
	run(1.)
	ok("the reactor: longer with two factories, else harder",one=="reactor_strong" and st.half_now("reactor")=="reactor_long")
	var few=st.half_now("shield")
	for i in 9: tank(0,arena+Vector2(i%3*5-5,i/3*5),"smoky","wasp",0,false)
	harvester(arena+Vector2(12,0))
	run(1.)
	ok("the shield: wider for an army, else stronger",few=="shield_hard" and st.half_now("shield")=="shield_wide")
	# cheap and at work at once: taken early, not behind M1 and the perks as the rest of the pairs
	var w:Array=st.wishes()
	var mine:String=st.half_now("harvester")
	ok("the harvester's pair is wished before M1",w.find(mine)>=0 and w.find(mine)<w.find("factory_m1"),str(w.slice(0,12)))
	var calm=st.half_now("harvester")
	works.deposits.fear(0,works.deposits.list[0])      # a harvester has just been driven from its ore
	ok("the harvester: faster once its machines are driven from the ore, else bigger",calm=="harvester_cargo" and st.half_now("harvester")=="harvester_speed",calm)
	works.deposits.feared.clear()
	# before there is an outpost; the ore by the base is emptied and put back, the builder looks at it too
	var had=[]      # [deposit, what was in it]: a deposit is a Dictionary, no key once it changes
	for d in works.deposits.list:
		if not d.endless and d.at.distance_to(hq().at)<bot.base.posts.HOME:
			had.append([d,d.left])
			d.left=0.
	sim.explored=Callable()
	ok("and faster once the ore by the base is gone and the road is long",bot.base.posts.far_ore()!=null and st.half_now("harvester")=="harvester_speed",st.half_now("harvester"))
	for q in had: q[0].left=q[1]
	var near_=st.half_now("builder")
	put(0,"outpost",cell("outpost"))
	run(1.)
	ok("the builder: at home abroad with an outpost, else quicker",near_=="builder_fast" and st.half_now("builder")=="builder_floor",near_)
	ok("all ten halves it may name are in the list",IDS.all(func(id): return tech().book.has(id)))
