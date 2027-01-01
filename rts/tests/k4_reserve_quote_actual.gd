extends "res://rts/tests/kit.gd"
# Isolated test of the price read by R2: actual works/tech paid-M study quotes, no match.
const RB=preload("res://rts/bot/r2.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	for team in [0,1]:
		open("bare")
		var p=purse(team)
		var t=works.tech
		sim.econ.k4.paid_mods={"on":true,"new_steps":[2,4,6],"retrofit_steps":[1,2,3],"discount_pct":[[0,0,0],[50,0,0],[75,50,0]],"research_base":[[0,2,15],[0,4,25],[0,6,35]],"research_discount":"elements"}
		t.free=false; t.write_book()
		var bot={"team":team,"sim":sim,"level":"hard"}
		var it:Dictionary=t.book.paid_mod_hull_wasp_1
		var nm="team%d "%team
		var before:Vector2=Vector2(p.minerals,p.elements)
		p.tier=1
		ok(nm+"HARD T1 base quote, no lab",RB.study_elements(bot,t,it)==2.)
		p.tier=2
		ok(nm+"HARD no lab returns true T2 catch-up price",RB.study_elements(bot,t,it)==1.)
		p.tier=3
		ok(nm+"HARD no lab returns true T3 catch-up price",RB.study_elements(bot,t,it)==.5)
		bot.level="medium"
		ok(nm+"medium reserve branch unchanged static quote",RB.study_elements(bot,t,it)==2.)
		bot.level="hard"
		sim.econ.k4.bot_capacity.on=false
		ok(nm+"OFF reserve branch unchanged static quote",RB.study_elements(bot,t,it)==2.)
		sim.econ.k4.bot_capacity.on=true
		var c=cell("laboratory",team)
		if c==Vector2i(-999,-999):
			ok(nm+"legal laboratory footprint",false)
		else:
			var lab=put(team,"laboratory",c)
			lab.job.fit="laboratory_cheap"
			var real:Dictionary=t.price(lab,it)
			ok(nm+"HARD live laboratory .2 discount on T3 catch-up .5",is_equal_approx(RB.study_elements(bot,t,it),.4))
			ok(nm+"reserve equals actual authority study quote",RB.study_elements(bot,t,it)==float(real.elements))
		ok(nm+"quoting no free resources and no charge",Vector2(p.minerals,p.elements)==before)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))
