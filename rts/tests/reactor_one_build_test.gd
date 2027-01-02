extends "res://rts/tests/kit.gd"
# Real Map/Match/Construct and ignite command; direct drive steps only, no match or bots.
func _initialize(): go.call_deferred()
func go():
	await stage()
	open("bare")
	var drive=works.late.drive
	ok("default OFF: old construction count unrestricted",not drive.reusable_on() and drive.construction_refusal(2)=="")
	drive.cfg.reusable.on=true
	for team in [0,1]:
		var p=purse(team)
		p.tier=2
		rich(team)
		var badcell=works.build.cell_of(hq(team).at)
		ok("team%d: reactor stays T3"%team,works.build.plainly_no(team,"reactor",badcell,[])=="Нужен T3")
		p.tier=3
		var site=cell("reactor",team)
		ok("team%d: legal site"%team,site.x!=-999)
		if site.x==-999: continue
		var plan=works.build.place(team,"reactor",site)
		ok("team%d: first paid reactor plan accepted"%team,plan.reason=="" and works.build.count_of(team,"reactor")==1)
		if plan.reason!="": continue
		ok("team%d: pending plan already blocks second"%team,works.build.plainly_no(team,"reactor",badcell,[]).contains("Только один"))
		works.build.drop_plan(plan.plan)
		ok("team%d: canceled plan frees slot"%team,works.build.count_of(team,"reactor")==0)
		var r=put(team,"reactor",site)
		r.progress=.5
		ok("team%d: incomplete building counts and cannot ignite"%team,works.build.count_of(team,"reactor")==1 and works.build.plainly_no(team,"reactor",badcell,[]).contains("Только один") and drive.can_ignite(r)!="")
		r.progress=1.
		ok("team%d: completed reactor counts"%team,works.build.plainly_no(team,"reactor",badcell,[]).contains("Только один"))
		var money=[p.minerals,p.elements]
		var order=sim.orders.issue(team,[r],{"type":"ignite"})
		ok("team%d: real ignite accepts original no activation fee"%team,order.done==[r] and money==[p.minerals,p.elements] and drive.burning(r) and is_equal_approx(drive.rest(team),drive.span(r)+140.))
		sim.clock+=10.
		drive.step(10.)
		var hp:float=hq(team).hp_left
		var ready:float=drive.ready_at[team]
		var blasts:int=drive.blasts.size()
		sim.fall(r)
		ok("team%d: normal destruction no explosion/damage, original deadline"%team,works.build.count_of(team,"reactor")==0 and drive.blasts.size()==blasts and hq(team).hp_left==hp and drive.ready_at[team]>=ready)
		var replacement=cell("reactor",team)
		ok("team%d: a legal replacement can be placed after loss"%team,replacement.x!=-999)
		if replacement.x==-999: continue
		var r2=put(team,"reactor",replacement)
		var refused=sim.orders.issue(team,[r2],{"type":"ignite"})
		ok("team%d: rebuilding cannot skip team-level cooldown"%team,refused.done.is_empty() and refused.reason.contains("перезаряжается") and drive.rest(team)>0. and not drive.burning(r2))
		sim.clock=drive.ready_at[team]
		var again=sim.orders.issue(team,[r2],{"type":"ignite"})
		ok("team%d: repeat after original deadline"%team,again.done==[r2] and drive.burning(r2))
		drive.put_out(r2)
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
