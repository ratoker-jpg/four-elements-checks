extends "res://rts/tests/step4_test.gd"
# Review 98: a bot that comes to T3 the honest way: how long the household waits for the elements of a late building (check_r98p poor.<seed>)
func go():
	await stage()
	Match.forced=["green","yellow"]
	var seed_=int(OS.get_cmdline_user_args()[0].get_slice(".",1))
	open("duel")
	late=works.late
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	hq(1).full=1e9
	hq(1).hp_left=1e9
	var bot=Bot.join(sim,0,"medium",seed_,"tech")
	bot.cfg=bot.cfg.duplicate()
	bot.cfg.all_in=1e9
	var held={}               # what it waits for -> seconds without the elements or minerals for it
	var longest={}
	var run_=["",0.]
	var t3=0
	var tick=0
	while sim.clock<1500. and sim.winner<0:
		sim.step(.04)
		tick+=1
		if tick%25: continue
		if purse(0).tier<3: continue
		t3+=1
		var type:String=bot.base.next_type()
		var p=purse(0)
		if type in late.KINDS and p.shortage(p.price(type),p.elements_of(type))!="":
			held[type]=held.get(type,0)+1
			run_=[type,run_[1]+1.] if run_[0]==type else [type,1.]
			longest[type]=maxf(longest.get(type,0.),run_[1])
		else: run_=["",0.]
	print("  seed ",seed_,", T3 for ",t3," s: seconds spent waiting for the price ",held,", longest in a row ",longest,", elements now ",int(purse(0).elements),", minerals ",int(purse(0).minerals),", buildings ",sim.units_of(0).filter(func(u): return u.building()).map(func(u): return u.kind))
	ok("seed %d: a late building holds the others up for no longer than a minute"%seed_,longest.values().all(func(q): return q<=60.),str(longest))
	print("END PASS ",passed," BAD ",failed)
	quit()
