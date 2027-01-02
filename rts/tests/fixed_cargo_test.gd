extends "res://rts/tests/kit.gd"
# Real Map/Match/harvester/deposit/tech, controlled mechanical scoops only.
# No sim.step(), no bots playing, no match outcomes.
const R2=preload("res://rts/r2.gd")
const Rules=preload("res://rts/rules.gd")
const BotStudy=preload("res://rts/bot/study.gd")
const StudyUI=preload("res://rts/ui/study.gd")

func _initialize(): go.call_deferred()
func near(a:float,b:float)->bool: return absf(a-b)<.001
func new_worker(team:int):
	var f:Vector2=hq(team).get_meta("front")
	var w=sim.spawn_worker(team,"harvester",hq(team).at+f*20.,f)
	w.job.auto=false
	return w

func finite(team:int,far:bool,want:float):
	var base:Vector2=hq(team).at
	var ds=works.deposits.list.filter(func(d): return not d.endless and not d.dead and d.left>want and (d.at.distance_to(base)>=80. if far else d.at.distance_to(base)<60.))
	ds.sort_custom(func(a,b): return a.left>b.left)
	return ds[0] if not ds.is_empty() else null

func start_dig(w,d):
	w.order={"type":"gather","dep":d}
	w.job.dep=d
	w.job.state="dig"
	w.job.t=0.
	w.body.rig.action=""
func scoops(w,n:int):
	for i in n: works.harvest.step(w,float(sim.econ.scoop_time)+.0001)
func bank(team:int)->Array: return [purse(team).minerals,purse(team).elements]
func deliver(w,label:String):
	var p=purse(w.team)
	var load:float=w.job.load
	var stock:float=p.stock
	var brought:float=p.brought
	var money=bank(w.team)
	w.job.dock=hq(w.team)
	works.harvest.deliver(w)
	ok(label+": whole carried load, reset, no extra minerals/elements",near(p.stock-stock,load) and near(p.brought-brought,load) and near(w.job.load,0.) and not w.job.rich and bank(w.team)==money)
	ok(label+": conservation",near(works.raw_balance(w.team),0.),str(works.raw_balance(w.team)))
	works.harvest.leave(w)

func test_trip(w,d,expected:float,label:String):
	var p=purse(w.team)
	var left:float=d.left
	var mined:float=p.mined
	var money=bank(w.team)
	start_dig(w,d)
	ok(label+": actual deposit and animation capacity",near(works.harvest.deposit_capacity(w,d),expected))
	scoops(w,3)
	ok(label+": actual three scoops",near(w.job.load,expected) and near(p.mined-mined,expected) and (d.endless or near(left-d.left,expected)) and bank(w.team)==money,str(w.job.load))
	works.harvest.step(w,0.)
	ok(label+": returns at cap with original raw and correct type",w.job.state=="home" and w.job.dep==null and near(w.job.load,expected) and w.job.rich==d.endless,w.job.state)
	deliver(w,label)

func test_gate(w1):
	var team:int=w1.team
	var p=purse(team)
	var tech=works.tech
	tech.free=false
	p.tier=2
	rich(team)
	var lab={"kind":"laboratory","team":team,"progress":1.,"job":{"queue":[]}}
	var it=tech.book.harvester_cargo
	ok("fixed only: study remains an explicit separate choice",not R2.cargo_study_disabled(sim.econ) and tech.conditions(team,it,{}).is_empty() and tech.can_study(lab,"harvester_cargo")=="")
	sim.econ.r2.disable_cargo_study=true
	ok("gate: both flags require R2 and fixed cargo",R2.cargo_study_disabled(sim.econ))
	var money=bank(team)
	var refusal=tech.order_study(lab,"harvester_cargo")
	ok("gate: refuses purchase instead of spending elements",refusal.contains("80 / 160") and bank(team)==money and lab.job.queue.is_empty() and not tech.known(team,"harvester_cargo"),refusal)
	ok("gate: speed and unrelated builder research still legal",tech.can_study(lab,"harvester_speed")=="" and tech.can_study(lab,"builder_fast")=="")
	var a=tech.item(team,"harvester_cargo",{},[lab])
	var b=tech.item(team,"harvester_speed",{},[lab])
	ok("gate: UI closes only cargo and shows speed ready",a.state=="closed" and b.state=="ready" and StudyUI.reason(a).contains("80 / 160") and StudyUI.verdict([a,b]).state=="ready")
	var rng=RandomNumberGenerator.new()
	rng.seed=1234
	var stub={"team":team,"sim":sim,"view":null,"book":JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")),"rng":rng}
	var bot_study=BotStudy.new(stub)
	ok("gate: ordinary bot does not choose unavailable cargo",bot_study.half_now("harvester")=="harvester_speed")
	sim.econ.r2.fixed_cargo=false
	ok("gate alone inert: old cargo choice remains legal",not R2.cargo_study_disabled(sim.econ) and tech.can_study(lab,"harvester_cargo")=="")
	sim.econ.r2.fixed_cargo=true
	sim.econ.r2.disable_cargo_study=false
	tech.learn(team,"harvester_cargo") # explicit fixture, not a paid order
	ok("fixed: researched second side also remains 80/160",near(works.harvest.capacity(w1),80.) and near(tech.gain(team,"harvester","cargo"),.2))
	tech.free=true

func go():
	await stage()
	open("bare")
	var cfg=sim.econ
	var harvest=works.harvest
	var tech=works.tech
	var w0=new_worker(0)
	var w1=new_worker(1)
	ok("fixture: two actual workers and no bots",w0!=null and w1!=null)
	ok("default rules: both candidate flags OFF",not bool(cfg.r2.fixed_cargo) and not bool(cfg.r2.disable_cargo_study))
	for name in ["r2","k4"]:
		var profile=JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/"+name+"_fixed_cargo_candidate.json"))
		var merged=Rules.all()
		ok(name+": candidate JSON merges and activates fixed only",Rules.merge(merged,profile,"")=="" and R2.fixed_cargo(merged.economy) and not R2.cargo_study_disabled(merged.economy))
	cfg.r2.fixed_cargo=true
	cfg.r2.disable_cargo_study=true
	cfg.r2.on=false
	tech.learn(0,"harvester_cargo")
	ok("R2 OFF: flags inert and old studied cap96",not R2.fixed_cargo(cfg) and not R2.cargo_study_disabled(cfg) and near(harvest.capacity(w0),96.) and near(harvest.capacity(w1),80.))
	w0.job.rich=true
	ok("R2 OFF: old studied infinite cap192",near(harvest.capacity(w0),192.))
	w0.job.rich=false
	cfg.r2.on=true
	cfg.r2.fixed_cargo=false
	ok("R2 ON, fixed OFF: old bonus and no study gate",near(harvest.capacity(w0),96.) and not R2.cargo_study_disabled(cfg))
	cfg.r2.fixed_cargo=true
	cfg.r2.disable_cargo_study=false
	var old_cargo:float=cfg.cargo
	var old_factor:float=cfg.endless_factor
	cfg.cargo=137.
	cfg.endless_factor=3.
	ok("fixed numbers independent of legacy overrides/perk, both seats",near(harvest.capacity(w0),80.) and near(harvest.capacity(w1),80.))
	w0.job.rich=true
	w1.job.rich=true
	ok("infinite fixed 160 on both seats",near(harvest.capacity(w0),160.) and near(harvest.capacity(w1),160.))
	w0.job.rich=false
	w1.job.rich=false
	cfg.cargo=old_cargo
	cfg.endless_factor=old_factor
	test_gate(w1)
	var a=finite(0,false,180.)
	var b=finite(1,true,200.)
	var endless=works.deposits.list.filter(func(d): return d.endless and not d.dead)
	ok("Duel fixtures: home finite, far finite and endless",a!=null and b!=null and not endless.is_empty())
	if a==null or b==null or endless.is_empty():
		await close()
		print("END PASS ",passed," BAD ",failed)
		quit(1)
		return
	var c=endless[0]
	test_trip(w0,a,80.,"seat0 home finite")
	test_trip(w1,b,80.,"seat1 far finite")
	test_trip(w0,c,160.,"seat0 infinite")
	test_trip(w1,c,160.,"seat1 infinite")
	# A legacy 96 load retained across opt-in; artificial state is only position/phase, not raw.
	cfg.r2.fixed_cargo=false
	var d=finite(0,true,120.)
	start_dig(w0,d)
	scoops(w0,3)
	ok("actual legacy cargo before enabling fixed",near(w0.job.load,96.))
	cfg.r2.fixed_cargo=true
	start_dig(w0,d) # emulate an already in-progress stale finite route
	var left:float=d.left
	var mined:float=purse(0).mined
	ok("preview cannot take a negative scoop over reduced cap",near(harvest.scoop_amount(w0,80.),0.))
	scoops(w0,1)
	ok("overcap dig routes home intact, no negative take",w0.job.state=="home" and near(w0.job.load,96.) and near(d.left,left) and near(purse(0).mined,mined))
	deliver(w0,"legacy 96")
	# Partly filled infinite hopper switched to finite: no drop, no wait for a finite slot and no new raw.
	start_dig(w1,c)
	scoops(w1,2)
	var load_:float=w1.job.load
	ok("actual partial infinite load >80 but <160",load_>80. and load_<160.)
	harvest.leave(w1)
	w1.order={"type":"gather","dep":b}
	left=b.left
	mined=purse(1).mined
	harvest.seek(w1)
	ok("switch infinite to finite returns original partial load",w1.job.state=="home" and near(w1.job.load,load_) and near(b.left,left) and near(purse(1).mined,mined))
	deliver(w1,"switch 160→80")
	# A partial finite load may top up only after actually choosing an infinite deposit.
	start_dig(w1,b)
	scoops(w1,1)
	var previous:float=w1.job.load
	harvest.leave(w1)
	w1.order={"type":"gather","dep":c}
	harvest.seek(w1)
	ok("switch finite to infinite updates cap on route, no new raw",w1.job.state=="to ore" and w1.job.dep==c and near(w1.job.load,previous) and near(harvest.capacity(w1),160.))
	start_dig(w1,c)
	scoops(w1,3)
	ok("top-up at infinite still capped at 160 total",near(w1.job.load,160.))
	deliver(w1,"switch 80→160")
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
