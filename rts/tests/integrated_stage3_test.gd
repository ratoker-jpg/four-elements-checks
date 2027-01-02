extends "res://rts/tests/kit.gd"
# Actual Duel world and sessions. This targeted test controls tech/funds legally;
# it is NOT a normal opening, match, or performance measure.
const Rules=preload("res://rts/rules.gd")
const R2=preload("res://rts/r2.gd")
const Levels=preload("res://rts/k4_building_levels.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var original=Rules.all()
	var rules=original.duplicate(true)
	var overlay=JSON.parse_string(FileAccess.get_file_as_string("res://rts/balance/k4_integrated_stage3.json"))
	ok("stage3 actual file merged",Rules.merge(rules,overlay,"")=="")
	Rules.all_=rules
	open("duel")
	var tech=works.tech
	tech.free=false
	tech.write_book()
	ok("both K4 independent levels and late gates active",Levels.on(sim.econ,"radar") and Levels.on(sim.econ,"laboratory") and Economy.workshop_perks_on(sim.econ) and R2.fixed_docks(sim.econ) and works.late.drive.reusable_on())
	for team in [0,1]:
		var p=purse(team)
		var worker=of("harvester",team)[0]
		var base=hq(team)
		var front=works.harvest.front(base)
		var spots=R2.places(base,front,sim.econ)
		ok("team%d: exactly 5 HQ points and 3 outpost capacity"%team,spots.size()==5 and R2.slots(sim.econ,"outpost")==3 and R2.slots(sim.econ,"separator")==0)
		var free_docks=R2.fixed_available(sim,worker,base,front).size()
		ok("team%d: actual map has reachable HQ dock"%team,free_docks>0,"reachable %d/5"%free_docks)
		worker.job.dock=base
		ok("team%d: actual worker can claim one point"%team,R2.claim(sim,worker,base,front) and R2.holders(base).has(worker.id))
		works.harvest.leave_dock(worker)
		ok("team%d: dock released"%team,R2.holders(base).is_empty())
		p.tier=1
		rich(team)
		var pos=cell("laboratory",team)
		ok("team%d: T1 lab site"%team,pos.x!=-999)
		if pos.x==-999: continue
		var lab=put(team,"laboratory",pos)
		var speed=tech.study_speed(lab)
		ok("team%d: lab starts T1, HQ T1 gates next level"%team,Levels.level(sim.econ,lab)==1 and Levels.refusal(sim,lab)=="Нужен T2")
		p.tier=2
		var money=[p.minerals,p.elements]
		var q=Levels.quote(sim.econ,lab)
		var ret=sim.orders.issue(team,[lab],{"type":"refit"})
		ok("team%d: actual lab T2 order charged"%team,ret.done==[lab] and is_equal_approx(p.minerals,money[0]-float(q.minerals)) and is_equal_approx(p.elements,money[1]-float(q.elements)))
		if ret.done.is_empty(): continue
		tech.rebuild(lab,float(q.time)-.1)
		ok("team%d: lab no early speed bonus"%team,Levels.level(sim.econ,lab)==1 and is_equal_approx(tech.study_speed(lab),speed))
		tech.rebuild(lab,.2)
		ok("team%d: lab T2 actual speed only +25%%"%team,Levels.level(sim.econ,lab)==2 and is_equal_approx(tech.study_speed(lab),speed*1.25))
		pos=cell("radar",team)
		ok("team%d: T2 radar site"%team,pos.x!=-999)
		if pos.x==-999: continue
		var rad=put(team,"radar",pos)
		var ring=sim.posts.ring(rad)
		var sight=sim.day.day_range(rad)
		ok("team%d: radar starts T2; HQ2 forbids T3"%team,Levels.level(sim.econ,rad)==2 and Levels.refusal(sim,rad)=="Нужен T3")
		p.tier=3
		q=Levels.quote(sim.econ,rad)
		money=[p.minerals,p.elements]
		ret=sim.orders.issue(team,[rad],{"type":"refit"})
		ok("team%d: actual radar T3 order charged"%team,ret.done==[rad] and is_equal_approx(p.minerals,money[0]-float(q.minerals)) and is_equal_approx(p.elements,money[1]-float(q.elements)))
		if ret.done.is_empty(): continue
		tech.rebuild(rad,float(q.time)+.1)
		ok("team%d: radar T3 actual hearing/sight radius +25%%"%team,Levels.level(sim.econ,rad)==3 and is_equal_approx(sim.posts.ring(rad),ring*1.25) and is_equal_approx(sim.day.day_range(rad),sight*1.25))
		var perk="smoky_crit"
		ok("team%d: lab perk requires ready workshop"%team,tech.book.has(perk) and tech.can_study(lab,perk)=="Нужен готовый оружейный цех")
		pos=cell("workshop",team)
		ok("team%d: T3 workshop candidate cost10 E and site"%team,p.elements_of("workshop")==10. and pos.x!=-999)
		if pos.x==-999: continue
		var shop=put(team,"workshop",pos)
		ok("team%d: workshop access only; no free perk, no M3 prerequisite"%team,works.late.perk_workshop_ready(team) and works.late.mastery(team) and not tech.known(team,perk) and tech.can_study(lab,perk)=="")
		ret=sim.orders.issue(team,[lab],{"type":"study","what":perk})
		ok("team%d: actual paid lab perk accepted"%team,ret.done==[lab] and not tech.known(team,perk) and lab.job.queue.size()==1)
		if ret.done.is_empty(): continue
		tech.step(lab,float(lab.job.queue[0].left)/tech.study_speed(lab)+.1)
		ok("team%d: actual perk granted only at completion"%team,tech.known(team,perk))
		sim.fall(shop)
		ok("team%d: workshop destroyed blocks new access, preserves completed"%team,not works.late.perk_workshop_ready(team) and tech.known(team,perk))
	await close()
	Rules.all_=original
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
