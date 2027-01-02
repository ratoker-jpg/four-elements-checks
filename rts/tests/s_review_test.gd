extends "res://rts/tests/kit.gd"
# What the review of Profile S (brief 446) has found and mended, each on a live match. auto/run.ps1 check_s_review [part,part]
const RulesMode=preload("res://rts/rules_mode.gd")
const Senses=preload("res://rts/senses.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Study=preload("res://rts/ui/study.gd")
const Loading=preload("res://rts/ui/page_loading.gd")
const PARTS=["fog","turrets","late_turret","rescue","times","words","prices"]

func _initialize(): go.call_deferred()
func go():
	RulesMode.use("s")
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		RulesMode.use("s")
		open("duel")
		await call("test_"+name)
		await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit()

func endow(team:=0):
	rich(team,20000.,2000.)
	purse(team).gift=600
func up(type:String,near=null):
	var c:=cell(type,0,near)
	if c==Vector2i(-999,-999):
		ok("a place for "+type,false)
		return null
	return put(0,type,c)
func second()->Vector2: return sim.stage.map.pt([-21.5,-4.5])
# What the plates show of the one that is selected.
func plates(list:Array)->Dictionary:
	s.selection.set_units(list)
	s.ui.refresh()
	return Feed.live(s.ui.state,sim,s.selection,s.controls)
func button(id:String)->Dictionary:
	var found=s.ui.commands().filter(func(q): return q.id==id)
	return found[0] if found else {}

# ---------- an attack that waits in the line does not see through the fog ----------
func test_fog():
	var senses=Senses.headless(sim)
	var home:Vector2=hq().at
	var out:Vector2=hq().get_meta("front")
	for gone in [false,true]:
		var t=sim.spawn_tank(0,["wasp","smoky",0,0],home+out*22.,out)
		var at:Vector2=sim.field.settle(t.pos()+out.orthogonal()*12.,2.)
		var foe=sim.spawn_worker(1,"builder",at,out)
		foe.full=100000.
		foe.hp_left=100000.
		run(1.5)
		var seen_at:Vector2=foe.pos()
		issue([t],{"type":"move","point":sim.field.settle(t.pos()-out.orthogonal()*16.,2.)})
		var r=issue([t],{"type":"attack","target":foe},true)
		ok("fog: a seen target may be put in the line",r.done==[t] and t.queue.size()==1,str(r.reason))
		var away:Vector2=sim.field.settle(hq(1).at+hq(1).get_meta("front")*20.,2.)
		if gone:
			foe.m.p=away
			sim.fleet.place(foe.m)
			senses.seen_at.clear()      # it did not drive there: nobody has "just seen" it at the new place
		run(20.,func(): return t.queue.is_empty())
		if not gone: ok("fog: in sight, its turn is an attack",t.order.type=="attack" and t.order.target==foe,str(t.order.type))
		else:
			ok("fog: the target is hidden by then",not sim.visible_to(0,foe))
			ok("fog: the tank goes where it was seen last, not where it is",t.order.type=="attack_move" and t.order.point.distance_to(seen_at)<8. and t.order.point.distance_to(away)>40.,
				"%s to %s, seen %s, is %s"%[t.order.type,t.order.get("point"),seen_at,away])
		sim.fall(foe)
		sim.forget(t)

# ---------- two turrets for a base, and no way round it ----------
func test_turrets():
	endow()
	purse().tier=2
	var post=up("outpost",second())
	if post==null: return
	var a=up("turret",post.at)
	var b=up("turret",post.at)
	if a==null or b==null: return
	ok("turrets: both stand at the outpost",works.build.turrets_at(post)==2 and works.build.turrets_at(hq())==0)
	ok("turrets: the card of the outpost says so",["Турелей у базы","2 из 2"] in plates([post]).works.facts,str(plates([post]).works))
	var bank:float=purse().minerals
	var no:String=works.demolish(post)
	ok("turrets: an outpost with turrets is not taken down",no=="Сначала снеси турели у этого Форпоста" and post.alive and purse().minerals==bank,no)
	ok("turrets: and the button says why",button("demolish").get("reason","")==no,str(button("demolish")))
	ok("turrets: without them it is",works.demolish(a)=="" and works.demolish(b)=="" and works.demolish(post)=="")
	# a site put up only to hang turrets on it
	var c:=cell("outpost",0,second())
	var site=works.raise_building(0,"outpost",works.build.centre(c),0.,80.)
	var t=up("turret",site.at)
	if t==null: return
	ok("turrets: nor is the site of one given up",works.cancel_site(site)!="" and site.alive)
	works.demolish(t)
	ok("turrets: an empty site is",works.cancel_site(site)=="")
	# lost in battle: what was paid for stands on, nothing new is added
	post=up("outpost",second())
	a=up("turret",post.at)
	b=up("turret",post.at)
	sim.fall(post)
	ok("turrets: the outpost lost, its turrets stand",a.alive and b.alive)
	ok("turrets: a third one is not put to them",works.build.turret_refusal(0,a.at+Vector2(8,0)).begins_with("Турель ставится у своей базы"),works.build.turret_refusal(0,a.at+Vector2(8,0)))

# The outpost falls while the builder is on his way with the order.
func test_late_turret():
	endow()
	purse().tier=2
	var post=up("outpost",second())
	if post==null: return
	var b=sim.spawn_worker(0,"builder",post.at+Vector2(0,14),Vector2.DOWN)
	var bank:float=purse().minerals
	var r=issue([b],{"type":"build","what":"turret","cell":cell("turret",0,post.at)})
	ok("late turret: ordered and paid",r.done==[b] and is_equal_approx(bank-purse().minerals,90.),r.reason)
	sim.fall(post)
	run(40.,func(): return works.build.plans.is_empty())
	ok("late turret: no base any more, no turret, the money is back",of("turret").is_empty() and is_equal_approx(purse().minerals,bank),"%d turrets, %.0f of %.0f"%[of("turret").size(),purse().minerals,bank])

# ---------- the free worker is the one that earns ----------
func test_rescue():
	var h=hq()
	var p=purse()
	for u in of("harvester"): sim.fall(u)
	p.minerals=20.
	run(1.)
	ok("rescue: a builder is left, no gift",h.job.queue.is_empty() and of("builder").size()==1)
	for u in of("builder"): sim.fall(u)
	p.minerals=50.
	run(1.)
	ok("rescue: a harvester can be paid, no gift",h.job.queue.is_empty())
	p.minerals=40.          # enough for a builder, and he would earn nothing
	run(.2)
	ok("rescue: no worker and no price of a harvester: a free one",h.job.queue.size()==1 and h.job.queue[0].get("rescue",false) and h.job.queue[0].kind=="harvester" and h.job.queue[0].cost==0.,str(h.job.queue))
	run(31.)
	ok("rescue: it is out in 30 s",of("harvester").size()==1,str(of("harvester").size()))
	p.minerals=0.
	run(150.)
	ok("rescue: and the side earns again, without a single order",p.minerals>0. and p.mined>0.,"%.0f M, mined %.0f"%[p.minerals,p.mined])
	for u in of("harvester"): sim.fall(u)
	p.minerals=0.
	run(1.)
	ok("rescue: once a match",h.job.queue.is_empty())

# ---------- the seconds on the screen are the seconds it takes ----------
func test_times():
	endow()
	up("factory")
	var lab=up("laboratory")
	if lab==null: return
	var shown=func(): return int(Study.face(works.tech.view(0).items.tier2).time)
	ok("times: T2 in a new laboratory 35 s",shown.call()==35,str(shown.call()))
	lab.job.level=3
	ok("times: of level 3: 23 s",shown.call()==23,str(shown.call()))
	lab.job.level=2
	ok("times: of level 2: 28 s",shown.call()==28,str(shown.call()))
	ok("times: the book itself is not touched",works.tech.view(0).items.tier2.time==35.)
	issue([lab],{"type":"study","what":"tier2"})
	var took:=run(60.,func(): return purse().tier==2)
	ok("times: and so long it takes",absf(took-28.)<.3,"%.1f s"%took)
	ok("times: the head of the plate tells the level",int(plates([lab]).lab.k4_level.tier)==2)
	# the works on a house keep their own seconds
	works.tech.learn(0,"turret_light")
	var t=up("turret")
	if t: ok("times: rebuilding a turret keeps its own",int(plates([t]).fit.time)==int(works.tech.cfg.pair.refit.time),str(plates([t]).get("fit")))

# ---------- the words ----------
func test_words():
	endow()
	up("factory")
	var tips:Array=Loading.tips()
	ok("words: no tip of the old rules",not tips.any(func(t): return "за полцены" in t or "взрывается" in t or "опыт" in t or "в штабе" in t),str(tips.size()))
	ok("words: how the headquarters sorts raw",tips.any(func(t): return "медленно и только в минералы" in t))
	var crit:String=Study.what(works.tech.view(0).items.smoky_crit)
	ok("words: the perk of Smoky tells its chance at M0 and at M3","19–40 % на удар ×2" in crit,crit)
	var t=sim.spawn_tank(0,["wasp","smoky",0,3],hq().at+hq().get_meta("front")*20.,Vector2.DOWN)
	var f=Feed.facts("wasp","smoky",0,3)
	ok("words: without the perk neither the tank nor its card has a heavy blow",t.body.crit==0. and is_equal_approx(f.values.fire,50./1.3) and f.damage=="44–56","%s, %.1f"%[f.damage,f.values.fire])
	ok("words: what a step of M waits for",PaidMods.refusal(sim,0,"hull","wasp",2)=="Сначала изучи T2 в лаборатории",PaidMods.refusal(sim,0,"hull","wasp",2))
	var gun:String=Study.what(works.tech.view(0).items.paid_mod_gun_smoky_1)
	ok("words: a step of a gun tells what it gives",gun=="Урон 16–20 → 22–31. Потом платишь за каждый танк",gun)
	var hull:String=Study.what(works.tech.view(0).items.paid_mod_hull_wasp_1)
	ok("words: and of a hull",hull.begins_with("Прочность 65 → "),hull)
	var radar=up("radar")
	var sep=up("separator")
	var lab=up("laboratory")
	if radar==null or sep==null or lab==null: return
	ok("words: a new radar is of level 1",plates([radar]).works.facts[0]==["Уровень","1"],str(plates([radar]).works.facts))
	ok("words: and grows to level 2",button("refit").label=="Радар: уровень 2" and "25 %" in button("refit").hint,str(button("refit")))
	ok("words: a separator has a level, not a T",plates([sep]).works.facts[2][0]=="Уровень 1",str(plates([sep]).works.facts))
	plates([lab])
	ok("words: a laboratory that grows studies nothing meanwhile, and says so","изучение на это время стоит" in button("refit").hint,str(button("refit").hint))
	# no part is studied one by one by these rules; since 464 a letter of the open page picks its thing, the other page stays silent
	for page in [["hulls",["hull_hunter","hull_viking","",""]],["guns",["","refit","gun_flamethrower","gun_freeze"]]]:
		s.controls.lab_section=page[0]
		var got:Array=[KEY_E,KEY_R,KEY_D,KEY_F].map(func(k): return s.controls.action_of(k))
		ok("words: the keys on the page of %s"%page[0],got==page[1],str(got))
		for id in got.filter(func(x): return x.begins_with(page[0].trim_suffix("s")+"_")):
			s.controls.command(id)
			s.advance(DT)
			ok("words: %s does not answer that there is no such study"%id,not "Такого исследования" in str(s.ui.message),str(s.ui.message))
	s.selection.set_units(of("builder"))
	s.controls.set_mode("build")
	ok("words: below the ceiling a station is a station",button("build_powerplant").get("hint","")=="")
	purse().plants=9
	ok("words: at the ceiling the button says that one more is a spare one","Потолок 200" in button("build_powerplant").get("hint",""),str(button("build_powerplant").get("hint")))
	purse().plants=0
	s.controls.set_mode("")
	purse().gift=0
	purse().reserve("test",100)
	var warning:String=plates([radar]).warning
	ok("words: without energy the turrets stand too","здания и турели стоят. Построй электростанцию" in warning,warning)

# ---------- M on a tank that stands against M on a new one: numbers of Profile C, only reckoned ----------
func test_prices():
	endow()
	var Q=preload("res://rts/paid_mod_quotes.gd")
	for tier in [1,2,3]:
		var to:={"hull":tier,"gun":tier}
		var fresh=Q.quote_kit(sim.econ,"new",{"hull":0,"gun":0},to,tier)
		var later=Q.quote_kit(sim.econ,"retrofit",{"hull":0,"gun":0},to,tier)
		print("  M%d at T%d, both parts: new %.2f E, standing %.2f E"%[tier,tier,fresh.elements,later.elements])
		ok("prices: at T%d the standing tank pays half"%tier,is_equal_approx(fresh.elements,later.elements*2.))
