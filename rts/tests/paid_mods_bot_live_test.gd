extends "res://rts/tests/kit.gd"
# Actual HARD orders with a controlled legal own side, not a match. Separately gated from paid player mechanics.
const M=preload("res://rts/paid_mods.gd")
const B=preload("res://rts/bot/paid_mods.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Rules=preload("res://rts/rules.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var saved=Rules.all()
	var overlay={"economy":{"tier":{"building":{"laboratory":1}},"k4":{"factory_levels":{"on":true},"parts_cost":{"on":true},"paid_mods":{"on":true,"bot_upgrade":true,"research_base":[[0,2,15],[0,4,25],[0,6,35]],"research_discount":"elements"}}}}
	var bad=Rules.merge(Rules.all_,overlay,"")
	ok("HARD fixture effective profile merges",bad=="",bad)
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
	ok("HARD fixture legal "+kind,c.x!=-999)
	return put(team,kind,c) if c.x!=-999 else null
func tick_orders(bot):
	# APM gate is still active; let the normal time gap pass, with no autonomous world steps.
	sim.clock+=maxf(2.,float(bot.cfg.gap)+.1)
func check_team(team:int):
	var tag="side %d "%team
	var p=purse(team)
	works.tech.free=false
	works.tech.write_book()
	rich(team,10000.,500.)
	build_(team,"powerplant")
	build_(team,"powerplant")
	var lab=build_(team,"laboratory")
	var gate=build_(team,"factory")
	if lab==null or gate==null: return
	var starter=sim.spawn_tank(team,["wasp","railgun",0,0],hq(team).at+Vector2(12.,16.),Vector2.DOWN)
	ok(tag+"own usable M0 fixture",starter!=null)
	if starter==null: return
	var bot=Bot.join(sim,team,"hard",17,"tech")
	bot.view.refresh()
	ok(tag+"HARD bridge only explicit flag",B.on(bot))
	sim.econ.k4.paid_mods.bot_upgrade=false
	ok(tag+"paid player rules still ON while bot bridge OFF",M.on(sim.econ) and not B.on(bot) and B.wishes(bot).is_empty())
	sim.econ.k4.paid_mods.bot_upgrade=true
	# Existing Study.step, not a direct free unlock; all orders pay normally.
	tick_orders(bot)
	var before=p.elements
	var done=bot.study.step()
	ok(tag+"actual HARD Study.step queued own detail M",done and lab.job.queue.size()==1 and str(lab.job.queue[0].get("study","")).begins_with("paid_mod_"))
	if lab.job.queue.is_empty() or not str(lab.job.queue[0].get("study","")).begins_with("paid_mod_"): return
	var k:String=lab.job.queue[0].study
	var q=M.research_quote(works.tech,team,works.tech.book[k],lab)
	ok(tag+"actual HARD study charges exact quote",q.ok and is_equal_approx(p.elements,before-q.elements) and not works.tech.known(team,k))
	works.tech.step(lab,100.)
	ok(tag+"HARD researched actual separate detail only own team",works.tech.known(team,k) and not works.tech.known(1-team,k))
	# Existing Army.upgrades, normal APM respected. All current own tanks safely stationary in fixture.
	for u in bot.view.of("tank"):
		u.m.halt()
		u.m.v=Vector2.ZERO
		u.order={"type":"idle"}
		u.queue.clear()
		u.c.fighting=6.
	bot.army.upgraded=-999.
	tick_orders(bot)
	before=p.elements
	done=bot.army.upgrades()
	var installed=bot.view.of("tank").filter(func(u): return u.job.get("paid_install")!=null)
	ok(tag+"actual HARD Army.upgrades paid one selected existing tank",done and installed.size()==1)
	if installed.size()==1:
		var u=installed[0]
		var j=u.job.paid_install
		var ledger=j.quote
		ok(tag+"paid installation same actual quote, not free XP",is_equal_approx(p.elements,before-ledger.elements) and ledger.elements>0. and works.pending(u)==0)
		M.step(works,u,float(j.time)+.1)
		ok(tag+"actual paid retrofit finished",u.job.get("paid_install")==null and u.body.hull_mod==ledger.hull_to and u.body.turret_mod==ledger.gun_to)
	# Prepare eligible M1 for every legal starter kit using ACTUAL paid study/refund APIs; no doctrine changes.
	var parts={}
	for pair in bot.study.list_of(1):
		for pv in [["hull",pair[0]],["gun",pair[1]]]:
			if works.tech.opened(team,pv[1]): parts[M.code(pv[0],pv[1],1)]=true
	for id in parts:
		if works.tech.known(team,id): continue
		var r=issue([lab],{"type":"study","what":id},false,team)
		if r.done.is_empty(): continue
		works.tech.step(lab,100.)
	bot.view.refresh()
	gate.job.rally=bot.war.gather_point()
	bot.army.ordered=-999.
	bot.base.saving=0.
	bot.base.energy_hold=0
	tick_orders(bot)
	before=p.elements
	done=bot.army.produce()
	ok(tag+"actual HARD Army.produce queues an independent paid M kit",done and gate.job.queue.size()==1 and gate.job.queue[0].get("hull_mod",0)+gate.job.queue[0].get("gun_mod",0)>0)
	if not gate.job.queue.is_empty():
		var item=gate.job.queue[0]
		var offer=M.quote_new(sim,team,item.hull,item.gun,item.hull_mod,item.gun_mod)
		ok(tag+"actual HARD factory order pays exact base plus M",offer.ok and is_equal_approx(p.elements,before-offer.elements) and item.paid_quote.elements==offer.elements)
