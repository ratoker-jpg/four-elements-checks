extends "res://rts/tests/kit.gd"
# Actual Map/Match/Tech/Construct gate, no full match or bots.
const Rule=preload("res://rts/k4_turret.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	open("bare")
	var e=sim.econ
	var tech=works.tech
	ok("OFF: separate unlock absent",not Rule.on(e) and not tech.book.has("open_turret"))
	e.k4.turret_rule.on=true
	tech.free=false
	tech.write_book()
	ok("actual lab book: candidate open_turret",tech.book.has("open_turret") and tech.book.open_turret.price=={"minerals":70,"elements":0} and tech.book.open_turret.time==25. and tech.book.open_turret.tier==3)
	for team in [0,1]:
		var p=purse(team)
		p.tier=2
		rich(team)
		var site=cell("laboratory",team)
		ok("team%d: valid lab site"%team,site.x!=-999)
		if site.x==-999: continue
		var lab=put(team,"laboratory",site)
		var badcell=works.build.cell_of(hq(team).at)
		ok("team%d: T2 cannot study or build turret"%team,tech.can_study(lab,"open_turret")=="Нужен T3" and works.build.plainly_no(team,"turret",badcell,[])=="Нужен T3")
		p.tier=3
		var money=[p.minerals,p.elements]
		ok("team%d: T3 without paid lab unlock still locked"%team,works.build.plainly_no(team,"turret",badcell,[]).contains("изучи"))
		var ordered=sim.orders.issue(team,[lab],{"type":"study","what":"open_turret"})
		ok("team%d: actual study ordered and paid once"%team,ordered.done==[lab] and p.minerals==money[0]-70. and p.elements==money[1] and lab.job.queue.size()==1)
		tech.step(lab,24.9)
		ok("team%d: still locked before25s"%team,not tech.known(team,"open_turret") and works.build.plainly_no(team,"turret",badcell,[]).contains("изучи"))
		tech.step(lab,.2)
		ok("team%d: unlock only actual team after research"%team,tech.known(team,"open_turret") and (team==1 or not tech.known(1,"open_turret")) and not tech.sides[team].open.has("turret"))
		ok("team%d: research cannot be purchased twice"%team,tech.can_study(lab,"open_turret")=="Уже изучено")
		var at=hq(1-team).at
		ok("team%d: foreign territory stays forbidden"%team,not works.build.on_own(team,at,float(e.size.turret[0])) and works.build.can_build(team,"turret",works.build.cell_of(at),-1.,false)!="")
		var tower=cell("turret",team)
		ok("team%d: legal own territory after unlock"%team,tower.x!=-999)
		if tower.x==-999: continue
		money=[p.minerals,p.elements]
		var placed=works.build.place(team,"turret",tower)
		ok("team%d: actual plan pays legacy configured price"%team,placed.reason=="" and p.minerals==money[0]-p.price("turret") and p.elements==money[1]-p.elements_of("turret"))
		if placed.reason=="": works.build.drop_plan(placed.plan)
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
