extends "res://rts/tests/kit.gd"
# Game-level contract on the real order API. No match/AI results are implied by this test.
const F=preload("res://rts/factory_levels.gd")
const Rules=preload("res://rts/rules.gd")

func _initialize(): go.call_deferred()

func go():
	await stage()
	open("bare")
	var q=sim.econ.k4.factory_levels
	ok("default OFF, AI upgrade OFF",not F.on(sim.econ) and not q.bot_upgrade)
	ok("real overlay schema",Rules.merge(Rules.all(),JSON.parse_string('{"economy":{"k4":{"factory_levels":{"on":true,"bot_upgrade":true}}}}'),"")=="")
	var f=put(0,"factory",cell("factory"))
	ok("OFF retains global M ladder and command not available",works.tech.book.has("factory_m1") and works.tech.book.has("factory_m2") and not sim.orders.can("factory","factory_level"))
	works.tech.sides[0].mod=1
	ok("OFF retains old M and surcharge",works.tech.mod_of(f)==1 and absf(works.tech.dearer(f,1)-1.1)<.001)
	await close()
	for team in [0,1]:
		open("bare")
		check_team(team)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func test_factory(team:int):
	var at=cell("factory",team)
	ok("fixture: legal factory cell",at.x!=-999)
	return put(team,"factory",at) if at.x!=-999 else null

func upgrade(b)->Dictionary: return issue([b],{"type":"factory_level"},false,b.team)

func check_team(team:int):
	var tag="side %d "%team
	var p=purse(team)
	var cfg=sim.econ.k4.factory_levels
	cfg.on=true
	# Fixture changes rules before selected buildings exist; live play uses a fresh match.
	works.tech.write_book()
	works.tech.free=false
	works.tech.sides[team].mod=1
	rich(team,10000.,500.)
	put(team,"powerplant",cell("powerplant",team))
	var a=test_factory(team)
	var b=test_factory(team)
	if a==null or b==null: return
	ok(tag+"on removes global paid M and +10%, no inherited new M",not works.tech.book.has("factory_m1") and not works.tech.book.has("factory_m2") and works.tech.mod_of(a)==0 and works.tech.dearer(a,1)==1.)
	ok(tag+"initial factories are independently T1",F.level(a)==1 and F.level(b)==1 and a.body.tier==1 and b.body.tier==1)
	var money:float=p.minerals
	var elements:float=p.elements
	ok(tag+"HQ T1 rejects level order, nothing paid",upgrade(a).done.is_empty() and p.minerals==money and p.elements==elements)
	p.tier=2
	ok(tag+"HQ upgrades do not raise either factory",F.level(a)==1 and F.level(b)==1)
	# Test actual UI state/model only through those two visible owned buildings, not as the source of production truth.
	works.looks.show(a)
	works.looks.show(b)
	ok(tag+"their model tier remains T1",a.body.tier==1 and b.body.tier==1)
	var r={}
	if team==s.selection.team:
		s.selection.set_units([a])
		var cmd=s.ui.commands().filter(func(x): return x.id=="factory_level")
		ok(tag+"player card same upgrade quote",cmd.size()==1 and cmd[0].enabled and cmd[0].price==80. and cmd[0].elements==20. and cmd[0].time==40.)
		s.controls.command("factory_level")
		r.done=[a] if F.upgrading(a) else []
	else: r=issue([a,b],{"type":"factory_level"},false,team)
	ok(tag+"only selected first factory charged and upgrading",r.done==[a] and F.upgrading(a) and not F.upgrading(b) and p.minerals==money-80. and p.elements==elements-20. and a.job.refit.time==40.)
	ok(tag+"duplicate and production/training refused while refitting",upgrade(a).done.is_empty() and works.produce.can_tank(team,"wasp","smoky",a)!="" and works.produce.can_worker(team,"builder",a)!="" and p.minerals==money-80. and p.elements==elements-20.)
	ok(tag+"cancel before progress returns exact cost",issue([a],{"type":"cancel"},false,team).done==[a] and p.minerals==money and p.elements==elements and not F.upgrading(a))
	upgrade(a)
	works.tech.rebuild(a,1.)
	issue([a],{"type":"cancel"},false,team)
	var factor:float=float(sim.econ.refund_started)
	ok(tag+"cancel after progress same refund policy",absf(p.minerals-(money-80.*(1.-factor)))<.001 and absf(p.elements-(elements-20.*(1.-factor)))<.001 and F.level(a)==1)
	money=p.minerals
	elements=p.elements
	upgrade(a)
	works.produce.step(39.)
	ok(tag+"not finished before 40s",F.level(a)==1 and F.upgrading(a))
	works.produce.step(1.)
	ok(tag+"only upgraded factory T2, cumulative paid capital",F.level(a)==2 and F.level(b)==1 and a.job.cost==p.price("factory")+80. and a.job.elements==20. and p.minerals==money-80. and p.elements==elements-20.)
	works.looks.show(a)
	works.looks.show(b)
	ok(tag+"visible model follows individual tier",a.body.tier==2 and b.body.tier==1)
	# The second existing gate remains T1; replacement after T3 is checked below.
	ok(tag+"detail unlock remains independent",works.produce.can_tank(team,"viking","smoky",a)==works.tech.CLOSED)
	works.tech.learn(team,"open_viking")     # unlocked detail fixture; lab payment separately tested by check_tech
	ok(tag+"T1 rejects open T2 hull, T2 gate accepts it and lower kits",works.produce.can_tank(team,"viking","smoky",b).begins_with("Нужен завод") and works.produce.can_tank(team,"viking","smoky",a)=="" and works.produce.can_tank(team,"wasp","smoky",a)=="")
	# Parts costs are independent of factory tier, and nominal base time stays as configured.
	sim.econ.k4.parts_cost.on=true
	money=p.minerals
	elements=p.elements
	r=issue([b,a],{"type":"produce","hull":"viking","gun":"smoky"},false,team)
	var bought=r.done==[a] and a.job.queue.size()==1
	ok(tag+"multi-select uses eligible T2 and pays base detail prices",bought and p.minerals==money-85. and p.elements==elements-3.)
	if bought:
		ok(tag+"queue M0 and unchanged nominal timing",a.job.queue[0].mod==0 and absf(a.job.queue[0].time-float(sim.econ.time.tank)-works.produce.GATE)<.001)
	p.tier=3
	ok(tag+"nonempty queue cannot start physical upgrade",upgrade(a).done.is_empty() and F.level(a)==2)
	if bought: issue([a],{"type":"cancel"},false,team)
	ok(tag+"unstarted tank cancellation restores both currencies",p.minerals==money and p.elements==elements)
	works.tech.learn(team,"open_titan")
	ok(tag+"T2 cannot make opened T3 hull",works.produce.can_tank(team,"titan","smoky",a).begins_with("Нужен завод"))
	r=upgrade(a)
	ok(tag+"T3 upgrade pays 150/40 and candidate 60s",r.done==[a] and a.job.refit.time==60. and p.minerals==money-150. and p.elements==elements-40.)
	works.produce.step(60.)
	ok(tag+"T3 keeps T1 and T2, full individual investment",F.level(a)==3 and F.level(b)==1 and a.job.cost==p.price("factory")+230. and a.job.elements==60. and works.produce.can_tank(team,"titan","smoky",a)=="" and works.produce.can_tank(team,"viking","smoky",a)=="" and works.produce.can_tank(team,"wasp","smoky",a)=="")
	money=p.minerals
	elements=p.elements
	sim.fall(a)
	ok(tag+"destroyed upgraded factory gives no free refund",p.minerals==money and p.elements==elements and not a.alive)
	var new_gate=test_factory(team)
	if new_gate==null: return
	ok(tag+"replacement starts T1 at HQ T3",F.level(new_gate)==1 and new_gate.body.tier==1)
	money=p.minerals
	elements=p.elements
	r=upgrade(b)
	ok(tag+"refit cost is actually paid",r.done==[b] and p.minerals==money-80. and p.elements==elements-20.)
	sim.fall(b)
	ok(tag+"destruction during upgrade does not refund",p.minerals==money-80. and p.elements==elements-20.)
