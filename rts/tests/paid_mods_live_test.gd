extends "res://rts/tests/kit.gd"
# Actual game-level contract. No AI or full match is run. Configure explicit provisional values locally.
const M=preload("res://rts/paid_mods.gd")
const F=preload("res://rts/factory_levels.gd")
const Study=preload("res://rts/ui/study.gd")
const Rules=preload("res://rts/rules.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	open("bare")
	ok("default paid M off",not M.on(sim.econ))
	ok("OFF old global study retained",works.tech.book.has("factory_m1") and works.tech.book.has("factory_m2"))
	await close()
	# Effective K4 profile must exist before Session/Match/Works snapshots are constructed.
	# Leave the default OFF precheck above on unmodified rules; don't lift a real building's tier just for placement.
	var saved=Rules.all()
	var overlay={"economy":{"tier":{"building":{"laboratory":1}},"k4":{"factory_levels":{"on":true},"parts_cost":{"on":true},"paid_mods":{"on":true,"research_base":[[0,2,15],[0,4,25],[0,6,35]],"research_discount":"elements"}}}}
	var bad=Rules.merge(Rules.all_,overlay,"")
	ok("fixture effective K4 profile merges",bad=="",bad)
	if bad=="":
		for team in [0,1]:
			open("bare")
			check_team(team)
			await close()
	Rules.all_=saved
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))
func build_(team:int,kind:String):
	var c=cell(kind,team)
	ok("fixture legal "+kind,c.x!=-999)
	return put(team,kind,c) if c.x!=-999 else null
func learn_part(team:int,lab,part:String,id:String,n:int,expected_e:float):
	var k=M.code(part,id,n)
	var p=purse(team)
	var before=p.elements
	var r=issue([lab],{"type":"study","what":k},false,team)
	ok("paid study "+k,r.done==[lab] and is_equal_approx(p.elements,before-expected_e) and not works.tech.known(team,k),r.reason)
	if r.done.is_empty(): return false
	var q=lab.job.queue[0]
	ok("study ledger exact",is_equal_approx(q.elements,expected_e) and q.time==[15,25,35][n-1])
	works.tech.step(lab,100.)
	ok("actual research completion "+k,works.tech.known(team,k))
	return works.tech.known(team,k)
func check_team(team:int):
	var p=purse(team)
	ok("fixture actual laboratory accessible T1",sim.econ.tier.building.laboratory==1 and p.tier==1)
	works.tech.free=false
	works.tech.write_book()
	rich(team,10000.,500.)
	build_(team,"powerplant")
	build_(team,"powerplant")
	var lab=build_(team,"laboratory")
	var gate=build_(team,"factory")
	if lab==null or gate==null: return
	ok("legacy ladder disabled, independent real book",not works.tech.book.has("factory_m1") and works.tech.book.has(M.code("hull","wasp",1)) and works.tech.book.has(M.code("gun","railgun",1)))
	p.tier=1
	var before=p.elements
	var denied=issue([gate],{"type":"produce","hull":"wasp","gun":"railgun","hull_mod":1,"gun_mod":0},false,team)
	ok("unresearched paid production rejected no charge",denied.done.is_empty() and p.elements==before)
	denied=issue([lab],{"type":"study","what":M.code("hull","wasp",2)},false,team)
	ok("HQ1 cannot research M2",denied.done.is_empty() and p.elements==before)
	if team==s.selection.team:
		s.selection.set_units([lab])
		var board=Study.board(works.tech.view(team,[lab]),s.ui.unit(lab),"hulls",{})
		var nodes=board.nodes.filter(func(n): return n.of=="wasp")
		ok("real lab UI has 3 separate M options",nodes.size()==1 and nodes[0].mods.size()==3)
		s.controls.command("study:"+M.code("hull","wasp",1))
		ok("real UI order charges research 2E",lab.job.queue.size()==1 and is_equal_approx(p.elements,before-2.))
		works.tech.step(lab,100.)
	else: learn_part(team,lab,"hull","wasp",1,2.)
	ok("M1 known only own detail/team",works.tech.known(team,M.code("hull","wasp",1)) and not works.tech.known(1-team,M.code("hull","wasp",1)) and not works.tech.known(team,M.code("gun","railgun",1)))
	p.tier=2
	learn_part(team,lab,"gun","railgun",1,1.) # T2 catchup candidate
	p.tier=3
	learn_part(team,lab,"hull","wasp",2,2.)
	learn_part(team,lab,"gun","railgun",2,2.)
	learn_part(team,lab,"hull","wasp",3,6.)
	ok("T1 factory can make lower-tier part M3 after HQ/lab",F.level(gate)==1 and works.produce.can_tank(team,"wasp","railgun",gate,3,2)=="")
	before=p.elements
	if team==s.selection.team:
		s.selection.set_units([gate])
		s.controls.command("hull_wasp")
		s.controls.command("gun_railgun")
		s.controls.command("paid_stage:hull:1")
		s.controls.command("paid_stage:gun:2")
		var cmd=s.ui.commands().filter(func(x): return x.id=="assemble")
		ok("actual player quote exact base2 + .5 + 2.5",cmd.size()==1 and cmd[0].enabled and is_equal_approx(cmd[0].elements,5.))
		s.controls.command("assemble")
	else: issue([gate],{"type":"produce","hull":"wasp","gun":"railgun","hull_mod":1,"gun_mod":2},false,team)
	ok("real paid queue uses 1/2 exact snapshot",gate.job.queue.size()==1 and gate.job.queue[0].hull_mod==1 and gate.job.queue[0].gun_mod==2 and is_equal_approx(p.elements,before-5.))
	if gate.job.queue.is_empty(): return
	issue([gate],{"type":"cancel"},false,team)
	ok("unstarted paid production refund exact",is_equal_approx(p.elements,before))
	var r=issue([gate],{"type":"produce","hull":"wasp","gun":"railgun","hull_mod":1,"gun_mod":2},false,team)
	if r.done.is_empty(): return
	works.produce.factory(gate,0.)
	works.produce.factory(gate,100.)
	ok("actual gate model unequal M1/M2",gate.job.tank!=null and gate.job.tank.hull_mod==1 and gate.job.tank.turret_mod==2)
	if gate.job.tank!=null:
		preload("res://rts/crawl.gd").release(gate.job.mover)
		works.produce.roll_out(gate)
		ok("actual tank enlisted unequal M1/M2",of("tank",team).any(func(v): return v.body.hull_mod==1 and v.body.turret_mod==2))
	# Actual existing tank body/crew, no battle run; fixture sets clock-since-combat and runtime resources.
	var u=sim.spawn_tank(team,["wasp","railgun",0,0],hq(team).at+Vector2(12.,16.),Vector2.DOWN)
	ok("fixture live M0 tank",u!=null)
	if u==null: return
	u.m.halt()
	u.m.v=Vector2.ZERO
	u.order={"type":"idle"}
	u.c.fighting=4.9
	before=p.elements
	ok("5s gate refuses unsafe retrofit",issue([u],{"type":"upgrade","part":"both"},false,team).done.is_empty() and p.elements==before)
	u.c.fighting=6.
	u.body.hp=u.body.max_hp*.37
	u.body.reserve=.42
	u.body.energy=1.2
	u.body.shells=1
	u.body.charge=.21
	u.body.cooldown=.73
	u.body.crit=2.1
	u.body.heat=-.27
	u.body.burn_rate=.12
	u.body.spin=.24
	u.body.empty_lock=true
	var body=u.body
	var crew=u.c
	if team==s.selection.team:
		s.selection.set_units([u])
		var cmd=s.ui.commands().filter(func(x): return x.id=="upgrade_both")
		ok("actual player retrofit quote .5E and 5s",cmd.size()==1 and cmd[0].enabled and is_equal_approx(cmd[0].elements,.5) and cmd[0].cost.time==5.)
		s.controls.command("upgrade_both")
	else: issue([u],{"type":"upgrade","part":"both"},false,team)
	ok("retrofit actual starts and exact one charge",u.job.get("paid_install")!=null and is_equal_approx(p.elements,before-.5))
	if u.job.get("paid_install")==null: return
	M.step(works,u,4.9)
	ok("no instant upgrade",u.body.hull_mod==0 and u.body.turret_mod==0)
	M.step(works,u,.2)
	ok("actual rebuild same Unit/Tank/Crew both M1",u.body==body and u.c==crew and u.body.hull_mod==1 and u.body.turret_mod==1 and is_equal_approx(p.elements,before-.5))
	ok("HP fraction preserved, no free heal/reload",is_equal_approx(body.hp/body.max_hp,.37) and is_equal_approx(body.reserve,.42) and is_equal_approx(body.charge,.21) and is_equal_approx(body.cooldown,.73) and is_equal_approx(body.heat,-.27) and is_equal_approx(body.crit,2.1) and body.empty_lock)
	ok("XP never grants free upgrade",works.pending(u)==0)
	before=p.elements
	issue([u],{"type":"upgrade","part":"hull"},false,team)
	M.step(works,u,1.)
	issue([u],{"type":"cancel"},false,team)
	ok("actual cancel begun paid retrofit returns 75% of 1E",is_equal_approx(p.elements,before-(1.-float(sim.econ.refund_started))) and u.body.hull_mod==1)
