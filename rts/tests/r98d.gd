extends "res://rts/tests/r98.gd"
# Review 98: the print of a match step by step, to compare branches (check_r98d print.<map>.<seed>.<seconds>), and comeback.
func print_(a):
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=int(a[2])*1009+pair[1]
	Senses.headless(sim)
	for team in sim.sides.size(): Bot.join(sim,team,"medium",int(a[2]))
	var line=[0]
	var from=Time.get_ticks_msec()
	var each=func():
		var all=[line[0]]
		for u in sim.units.values(): all.append([u.id,u.pos(),u.hp(),u.xp,u.told,u.order.type])
		line[0]=hash(all)
		if int(sim.clock*25.)%1500==0: print("  T ",int(sim.clock)," print ",line[0]," units ",sim.units.size())
	adv(float(a[3]),each)
	ok("print of %s"%[a],true,"%d after %d s, wall %.1f"%[line[0],int(sim.clock),(Time.get_ticks_msec()-from)/1000.])
	await close()
