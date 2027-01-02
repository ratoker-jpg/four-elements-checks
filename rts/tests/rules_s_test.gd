extends "res://rts/tests/kit.gd"
# Profile S, the rebuild after the Terrans of StarCraft II (brief 434, rts/s_rules.gd): every item of the brief on a live
# match, and that Profile C and the usual rules stay as they were. auto/run.ps1 check_rules_s [part,part]
const RulesMode=preload("res://rts/rules_mode.gd")
const Rules=preload("res://rts/rules.gd")
const Senses=preload("res://rts/senses.gd")
const Traits=preload("res://rts/traits.gd")
const PARTS=["tiers","buildings","turret","outpost","hq","mods","perks","bases","separator","quiet","others"]

func _initialize(): go.call_deferred()
func go():
	RulesMode.use("s")
	ok("rules S load",Rules.fault()=="",Rules.fault())
	await stage()
	var args=OS.get_cmdline_user_args()
	var parts=PARTS
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	for name in parts:
		var t=Time.get_ticks_msec()
		RulesMode.use("" if name=="others" else "s")
		open("duel")
		await call("test_"+name)
		await close()
		print("  part ",name," ",snappedf((Time.get_ticks_msec()-t)/1000.,.1)," s")
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit()

# A side that never lacks money or energy, so that only the rule under test speaks.
func endow(team:=0):
	rich(team,20000.,2000.)
	purse(team).gift=600
# A building of the own, put near the headquarters (or near `near`).
func up(type:String,team:=0,near=null,skip:=[]):
	var c:=cell(type,team,near,skip)
	if c==Vector2i(-999,-999):
		ok("a place for "+type,false)
		return null
	return put(team,type,c)
func reason(type:String,team:=0,near=null)->String:
	var c:=cell(type,team,near)
	if c!=Vector2i(-999,-999): return ""
	return works.build.can_build(team,type,works.build.cell_of((near if near!=null else hq(team).at)+Vector2(16,16)),-1.,false)
func research(lab,id:String)->String: return works.tech.order_study(lab,id)
func wait_(seconds:float): run(seconds)
func paid(hull:String,gun:String,team:=0,b=null)->String: return works.produce.can_tank(team,hull,gun,b)

# ---------- 1 and 2: T2 and T3 are studied in the laboratory, for all factories ----------
func test_tiers():
	endow()
	var t:Dictionary=works.tech.book
	ok("1: tier studies in the book with the prices of the brief",t.has("tier2") and t.has("tier3") and t.tier2.price.minerals==100 and t.tier2.price.elements==10 and t.tier2.time==35. and t.tier3.price.minerals==150 and t.tier3.price.elements==15 and t.tier3.time==50.)
	ok("1: no part is studied one by one",not t.keys().any(func(k): return str(k).begins_with("open_")))
	ok("1: factory 120 M 35 s, laboratory 40 M 25 s",sim.econ.price.factory==120 and sim.econ.time.factory==35 and sim.econ.price.laboratory==40 and sim.econ.time.laboratory==25)
	var first=up("factory")
	var lab=up("laboratory")
	var second=up("laboratory")
	if first==null or lab==null or second==null: return
	ok("2: T1 parts from the start",["wasp","hornet"].all(func(h): return paid(h,"smoky")=="") and ["smoky","railgun","isida"].all(func(g): return paid("wasp",g)==""),paid("wasp","isida"))
	ok("2: T2 parts wait for T2",paid("hunter","smoky")=="Сначала изучи T2 в лаборатории" and paid("wasp","twins")=="Сначала изучи T2 в лаборатории",paid("hunter","smoky"))
	var no:=research(lab,"tier3")
	ok("1: T3 only after T2",no=="Сначала изучи T2",no)
	var bank:float=purse().minerals
	ok("1: T2 ordered in the laboratory",research(lab,"tier2")=="")
	ok("1: and paid for",is_equal_approx(bank-purse().minerals,100.))
	ok("1: the same is not studied twice",research(second,"tier2")=="Уже изучается")
	ok("1: a second laboratory works side by side (M1)",research(second,"paid_mod_hull_wasp_1")=="",research(second,"paid_mod_hull_wasp_1"))
	ok("1: one thing at a time in one laboratory: the M1 is queued behind",research(lab,"paid_mod_gun_smoky_1")=="" and lab.job.queue.size()==2)
	issue([],{"type":"stop"})
	ok("1: the factory makes tanks while T2 is studied",works.produce.order_tank(first,"wasp","smoky")=="")
	var made:int=works.stats[0].tanks
	wait_(30.)
	ok("1: a tank leaves the factory during the study",works.stats[0].tanks>made and purse().tier==1,"tanks %d, tier %d"%[works.stats[0].tanks,purse().tier])
	wait_(12.)
	ok("1: T2 arrives after 35 s",purse().tier==2 and works.tech.known(0,"tier2"),"tier %d"%purse().tier)
	ok("2: Hunter, Viking, Dictator, Twins, Freeze, Flamethrower",["hunter","viking","dictator"].all(func(h): return paid(h,"smoky",0,first)=="") and ["twins","freeze","flamethrower"].all(func(g): return paid("wasp",g,0,first)==""),paid("hunter","twins",0,first))
	var later=up("factory")
	ok("1: a factory built later makes the Hunter too",later!=null and works.produce.order_tank(later,"hunter","smoky")=="")
	ok("2: T3 parts still wait",paid("titan","smoky")=="Сначала изучи T3 в лаборатории" and paid("wasp","thunder")=="Сначала изучи T3 в лаборатории")
	# a laboratory torn down: what is studied stays, what was not finished is lost with its money back
	for b in of("laboratory"): b.job.queue.clear()
	ok("1: T3 ordered",research(lab,"tier3")=="")
	wait_(10.)
	bank=purse().minerals
	sim.fall(lab)
	sim.fall(second)
	ok("1: the unfinished T3 is lost, three quarters come back",purse().minerals-bank>=112. and not works.tech.known(0,"tier3"),"%.0f"%(purse().minerals-bank))
	ok("1: the studied T2 stays without any laboratory",purse().tier==2 and paid("hunter","smoky",0,first)=="")
	var third=up("laboratory")
	if third==null: return
	ok("1: T3 again in a new laboratory",research(third,"tier3")=="")
	wait_(53.)
	ok("2: Titan, Mammoth, Ricochet, Thunder, Shotgun, Vulcan",purse().tier==3 and ["titan","mammoth"].all(func(h): return paid(h,"smoky",0,first)=="") and ["ricochet","thunder","shotgun","vulcan"].all(func(g): return paid("wasp",g,0,first)==""))
	ok("1: no factory ever has a level of its own",first.job.get("level")==null and works.produce.can_research(0)!="Всё изучено")

# ---------- 3: what may be built when ----------
func test_buildings():
	endow()
	var start=["separator","powerplant","factory","outpost"]
	ok("3: separator, power plant, factory and outpost from the start",start.all(func(k): return cell(k)!=Vector2i(-999,-999)),", ".join(start.map(func(k): return reason(k))))
	ok("3: laboratory and radar wait for a factory",reason("laboratory")=="Сначала нужен завод" and reason("radar")=="Сначала нужен завод",reason("laboratory"))
	ok("3: workshop and turret wait for T2",reason("workshop")=="Сначала изучи T2 в лаборатории" and reason("turret")=="Сначала изучи T2 в лаборатории",reason("turret"))
	up("factory")
	ok("3: with a factory the laboratory and the radar",cell("laboratory")!=Vector2i(-999,-999) and cell("radar")!=Vector2i(-999,-999),reason("radar"))
	purse().tier=2
	ok("3: T2 opens the workshop and the turret",cell("workshop")!=Vector2i(-999,-999) and cell("turret")!=Vector2i(-999,-999),reason("workshop")+" "+reason("turret"))
	ok("3: reactor, shield and market wait for T3",["reactor","shield","market"].all(func(k): return reason(k)=="Сначала изучи T3 в лаборатории"),reason("market"))
	purse().tier=3
	ok("3: T3 opens reactor, shield and market",["reactor","shield","market"].all(func(k): return cell(k)!=Vector2i(-999,-999)),reason("reactor")+" "+reason("shield")+" "+reason("market"))

# ---------- 4: turrets ----------
func test_turret():
	endow()
	purse().tier=2
	ok("4: a turret costs 90 M and needs no study",sim.econ.price.turret==90 and not works.tech.book.has("open_turret"))
	var a=up("turret")
	var b=up("turret")
	if a==null or b==null: return
	ok("4: a second turret at the base",of("turret").size()==2)
	var no:String=works.build.can_build(0,"turret",works.build.cell_of(a.at+Vector2(0,8)),-1.,false)
	ok("4: no third turret at the same base",cell("turret")==Vector2i(-999,-999),no)
	ok("4: the refusal says so",works.build.turret_refusal(0,hq().at+Vector2(12,0))=="У этой базы уже 2 турели",works.build.turret_refusal(0,hq().at+Vector2(12,0)))
	ok("4: not away from the bases",works.build.turret_refusal(0,Vector2.ZERO).begins_with("Турель ставится у своей базы"),works.build.turret_refusal(0,Vector2.ZERO))
	var post=up("outpost",0,sim.stage.map.pt([-21.5,-4.5]))
	if post==null: return
	ok("4: the outpost is a base of its own",works.build.turret_refusal(0,post.at+Vector2(8,0))=="",works.build.turret_refusal(0,post.at+Vector2(8,0)))
	ok("4: a turret has no second gun",works.grow_turret(a)!="" and a.job.get("growing",0.)==0.)

# ---------- 5: the outpost ----------
func test_outpost():
	Senses.headless(sim)
	endow()
	purse().gift=0
	ok("5: 80 M, 25 s, T1",sim.econ.price.outpost==80 and sim.econ.time.outpost==25 and Economy.building_tier(sim.econ,"outpost")==1 and sim.econ.hp.outpost==900)
	var at:Vector2=sim.stage.map.pt([-21.5,-4.5])
	var before:int=purse().supply()
	var c:=cell("outpost",0,at)
	ok("5: the outpost may go to the second base from the start",c!=Vector2i(-999,-999),works.build.can_build(0,"outpost",works.build.cell_of(at),-1.,false))
	if c==Vector2i(-999,-999): return
	var post=put(0,"outpost",c)
	ok("5: +10 energy",purse().supply()==before+10,"%d -> %d"%[before,purse().supply()])
	wait_(45.)
	var near:=cell("separator",0,post.at)
	ok("5: one may build beside it",near!=Vector2i(-999,-999) and works.build.centre(near).distance_to(post.at)<28.,"%s"%[works.build.centre(near).distance_to(post.at) if near!=Vector2i(-999,-999) else -1.])
	works.demolish(post)
	ok("5: taken down, its energy goes",purse().supply()==before)

# ---------- 6: the headquarters ----------
func test_hq():
	endow()
	purse().gift=0
	var h=hq()
	var full:float=h.full
	var supply:int=purse().supply()
	var factory=up("factory")
	var can:String=works.produce.can_research(0)
	ok("6: the headquarters offers its level",can=="",can)
	var bank:float=purse().minerals
	ok("6: ordered for 100 M and 10 E",works.produce.order_research(h)=="" and is_equal_approx(bank-purse().minerals,100.) and works.research[0].time==75.)
	if factory!=null: ok("6: the factory goes on meanwhile",works.produce.order_tank(factory,"wasp","smoky")=="")
	var made:int=works.stats[0].tanks
	wait_(78.)
	ok("6: a level after 75 s, no T2 with it",purse().hq_level==2 and purse().tier==1,"level %d tier %d"%[purse().hq_level,purse().tier])
	ok("6: half its strength more",is_equal_approx(h.full,full*1.5),"%.0f of %.0f"%[h.full,full])
	ok("6: +20 energy",purse().supply()==supply+20,"%d -> %d"%[supply,purse().supply()])
	ok("6: and tanks came out",works.stats[0].tanks>made)
	bank=purse().minerals
	ok("6: the second level, 150 M and 15 E",works.produce.order_research(h)=="" and is_equal_approx(bank-purse().minerals,150.))
	wait_(78.)
	ok("6: twice as strong, +40 energy",purse().hq_level==3 and is_equal_approx(h.full,full*2.) and purse().supply()==supply+40,"%.0f %d"%[h.full,purse().supply()])
	ok("6: no third",works.produce.can_research(0)=="Штаб улучшен до конца",works.produce.can_research(0))
	purse().plants=30
	ok("6: one ceiling of 200 for all, whatever the levels",purse().cap()==200 and purse().supply()==200,"%d %d"%[purse().cap(),purse().supply()])
	purse().tier=3
	ok("6: the ceiling does not grow with T",purse().cap()==200)

# ---------- 7: M1 with T1, M2 with T2, M3 with T3 ----------
func test_mods():
	endow()
	up("factory")
	var lab=up("laboratory")
	if lab==null: return
	var t=works.tech
	ok("7: M1 at T1",research(lab,"paid_mod_hull_wasp_1")=="")
	wait_(sim.works.tech.book["paid_mod_hull_wasp_1"].time+2.)
	ok("7: M1 studied",t.known(0,"paid_mod_hull_wasp_1"))
	var no=t.can_study(lab,"paid_mod_hull_wasp_2")
	ok("7: M2 waits for T2",no=="Сначала изучи T2 в лаборатории",no)
	purse().tier=2
	ok("7: M2 with T2",research(lab,"paid_mod_hull_wasp_2")=="")
	wait_(t.book["paid_mod_hull_wasp_2"].time+2.)
	no=t.can_study(lab,"paid_mod_hull_wasp_3")
	ok("7: M3 waits for T3",no=="Сначала изучи T3 в лаборатории",no)
	purse().tier=3
	ok("7: M3 with T3, no workshop asked",t.can_study(lab,"paid_mod_hull_wasp_3")=="",t.can_study(lab,"paid_mod_hull_wasp_3"))

# ---------- 8: the workshop and the perks ----------
func test_perks():
	endow()
	up("factory")
	var lab=up("laboratory")
	if lab==null: return
	var t=works.tech
	ok("8: workshop 80 M + 5 E, 30 s",sim.econ.price.workshop==80 and purse().elements_of("workshop")==5. and sim.econ.time.workshop==30)
	var parts=t.book.values().filter(func(it): return it.kind=="perk")
	var houses=t.book.values().filter(func(it): return it.kind=="pair")
	ok("8: a perk of a part 50 M + 10 E, 30 s",parts.size()>0 and parts.all(func(it): return it.price.minerals==50 and it.price.elements==10 and it.time==30.))
	ok("8: a perk of a building 50 M + 5 E",houses.size()>0 and houses.all(func(it): return it.price.minerals==50 and it.price.elements==5),str(houses.size()))
	ok("8: no perk that only gives experience",not t.book.has("factory_temper") and t.book.has("factory_belt") and t.book.factory_belt.rival=="")
	purse().tier=2
	var perk:String=t.book.values().filter(func(it): return it.kind=="perk" and it.of=="smoky")[0].id
	var no=t.can_study(lab,perk)
	ok("8: a perk waits for a workshop",no=="Нужен готовый оружейный цех",no)
	var house:String=t.book.values().filter(func(it): return it.kind=="pair" and it.of=="turret")[0].id
	ok("8: a perk of a building too",t.can_study(lab,house)=="Нужен готовый оружейный цех",t.can_study(lab,house))
	var shop=up("workshop")
	if shop==null: return
	ok("8: with the workshop the perk of an open part",t.can_study(lab,perk)=="",t.can_study(lab,perk))
	ok("8: and of a building",t.can_study(lab,house)=="",t.can_study(lab,house))
	var heavy:String=t.book.values().filter(func(it): return it.kind=="perk" and it.of=="thunder")[0].id
	ok("8: a T3 part's perk waits for T3",t.can_study(lab,heavy)=="Сначала изучи T3 в лаборатории",t.can_study(lab,heavy))
	var hunter:String=t.book.values().filter(func(it): return it.kind=="perk" and it.of=="hunter")[0].id
	ok("8: a T2 part's perk at T2",t.can_study(lab,hunter)=="",t.can_study(lab,hunter))

# ---------- 9: the map as bases ----------
func test_bases():
	var d=works.deposits
	var map=sim.stage.map
	var sums={}
	var per_side={}
	for q in d.list:
		if q.dead: continue
		sums[q.stock_group]=sums.get(q.stock_group,0.)+q.full
		var side:="a" if q.at.x+q.at.y<0. else "b"
		per_side[side+q.stock_group]=per_side.get(side+q.stock_group,0.)+q.full
	var want={"home":3000.,"second":3000.,"third":4000.,"disputed":2500.}
	for k in want:
		ok("9: %s holds %d on each side"%[k,int(want[k])],absf(per_side.get("a"+k,0.)-want[k])<1. and absf(per_side.get("b"+k,0.)-want[k])<1.,"%.0f / %.0f"%[per_side.get("a"+k,0.),per_side.get("b"+k,0.)])
	ok("9: no endless druse in the middle",not d.list.any(func(q): return q.endless and not q.dead) and not works.build.ground_reason(Rect2(-2,-2,4,4)).begins_with("Здесь залежь"),works.build.ground_reason(Rect2(-2,-2,4,4)))
	var added=d.list.filter(func(q): return q.has("added"))
	ok("9: two medium deposits on the small plateau of each side",added.size()==4 and added.all(func(q): return q.klass=="medium"),str(added.size()))
	ok("9: the ground under them is shut",added.all(func(q): return works.build.ground_reason(Rect2(q.at-Vector2.ONE,Vector2.ONE*2.))!=""))
	ok("9: harvesters can stand at every added one",added.all(func(q): return sim.bases.any(func(h): return d.spot(q,sim.units_of(0).filter(func(u): return u.kind=="harvester")[0]).is_finite())))
	# the small plateau still has room for the base: an outpost, two separators
	endow()
	var post=up("outpost",0,map.pt([-21.5,-4.5]))
	if post!=null:
		var one=up("separator",0,post.at)
		var two=up("separator",0,post.at) if one!=null else null
		var on_top=func(u): return u!=null and map.height_at(u.at)>1.
		ok("9: an outpost and two separators fit on the small plateau",on_top.call(post) and on_top.call(one) and on_top.call(two),"%s %s %s"%[on_top.call(post),on_top.call(one),on_top.call(two)])
	# worked out: its ground opens again
	var q=added[0]
	d.take(q,q.full+10.)
	works.blocks.flush()
	ok("9: a worked out added deposit opens its ground",q.dead and works.build.ground_reason(Rect2(q.at-Vector2.ONE*.5,Vector2.ONE))=="",works.build.ground_reason(Rect2(q.at-Vector2.ONE*.5,Vector2.ONE)))
	var count:int=map.ores.size()

# ---------- 9a: separators, laboratories and radars grow without the headquarters ----------
func test_separator():
	endow()
	up("factory")
	var sep=up("separator")
	if sep==null: return
	purse().stock=2000.
	var q:Dictionary=sim.econ.r2.upgrade["2"]
	ok("9a: level 2 for 40 M + 2 E in 20 s, level 3 for 60 M + 3 E in 30 s",q.minerals==40 and q.elements==2 and q.time==20 and sim.econ.r2.upgrade["3"].minerals==60 and sim.econ.r2.upgrade["3"].elements==3 and sim.econ.r2.upgrade["3"].time==30)
	var no:String=works.tech.order_refit(sep)
	ok("9a: ordered at T1 without the headquarters",no=="" and purse().tier==1,no)
	wait_(1.)
	var worked:float=purse().mode_s[0]+purse().mode_s[1]      # seconds the separators of the side have been at work
	wait_(14.)
	var more:float=purse().mode_s[0]+purse().mode_s[1]-worked
	ok("9a: it works on while it grows",more>13. and works.tech.refitting(sep),"%.1f s at work of 14"%more)
	wait_(8.)
	ok("9a: level 2",int(sep.job.get("level",1))==2 and not works.tech.refitting(sep))
	ok("9a: level 3 at T1 too",works.tech.order_refit(sep)=="")
	wait_(33.)
	ok("9a: level 3",int(sep.job.get("level",1))==3)
	var lab=up("laboratory")
	var radar=up("radar")
	if lab==null or radar==null: return
	ok("9a: the laboratory grows without the headquarters",works.tech.order_refit(lab)=="")
	ok("9a: and the radar",works.tech.order_refit(radar)=="")

# ---------- 10 and 11: the middle points, no experience, no help ----------
func test_quiet():
	ok("10: the middle points keep their own bonuses for now",int(sim.objects.cfg.buffs.klad.amount)==80 and not bool(sim.econ.s.center_bonus.on))
	ok("11: no experience buff on a point",not sim.objects.offered().has("opyt"))
	ok("11: no help to the side behind",not sim.comeback.on)
	var mine=sim.units_of(0).filter(func(u): return u.kind=="tank")[0]
	var foe=sim.units_of(1).filter(func(u): return u.kind=="builder")[0]
	sim.hurt(foe,30.,mine.c)
	works.veterans()
	ok("11: harm gives no experience",mine.xp==0. and works.stats[0].damage>0.,"%.1f"%mine.xp)
	# the side whose headquarters falls has lost, whatever other bases it has
	endow(1)
	up("outpost",1)
	sim.fall(hq(1))
	ok("11: the headquarters down, the match is lost",sim.winner==0,str(sim.winner))

# ---------- the other rules stay as they were ----------
func test_others():
	for name in ["","c"]:
		RulesMode.use(name)
		var e:Dictionary=Rules.all().economy
		var title:="usual rules" if name=="" else "Profile C"
		ok(title+": every switch of S is off",e.s.values().all(func(v): return not (v is Dictionary and v.get("on",false))))
	await close()
	RulesMode.use("c")
	open("duel")
	endow()
	ok("Profile C: no tier studies, the headquarters gives T2",not works.tech.book.has("tier2") and works.produce.can_research(0)=="")
	ok("Profile C: the endless druse stays, no deposit added",works.deposits.list.any(func(q): return q.endless and not q.dead) and not works.deposits.list.any(func(q): return q.has("added")))
	ok("Profile C: energy ceiling by level",purse().cap()==int(sim.econ.energy.cap[0]) and purse().cap()<200,str(purse().cap()))
	ok("Profile C: experience counts",not bool(sim.econ.s.no_xp.on))
	ok("Profile C: outpost 50 M at T2",sim.econ.price.outpost==50 and Economy.building_tier(sim.econ,"outpost")==2)
