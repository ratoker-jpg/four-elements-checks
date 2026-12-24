extends "res://rts/tests/kit.gd"
# The same match twice, step by step, and what the search for a firing place (vantage.gd) costs: auto/run.ps1 check_repeat [map] [seconds]
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
func _initialize(): go.call_deferred()
func picture()->Array:
	var out=[]
	for u in sim.units.values(): out.append([u.id,u.pos(),u.hp(),u.order.type])
	return out
func go():
	var args=OS.get_cmdline_user_args()
	map_name=args[0] if args.size()>0 and args[0]!="" else "duel"
	var long=float(args[1]) if args.size()>1 and args[1].is_valid_float() else 240.
	await stage()
	var runs=[]
	for n in 2:
		open("duel")
		Senses.headless(sim)
		for k in sim.sides.size(): Bot.join(sim,k,"medium",3+k,["rush","tech"][k%2])
		var line=[]
		var last=[]
		var attacks=0
		while sim.clock<long and sim.winner<0:
			sim.step(STEP)
			last=picture()
			line.append(hash(last))
			attacks+=last.filter(func(q): return q[3]=="attack").size()
		runs.append(line)
		var v=sim.drill.vantage
		print("  run ",n,": ",int(sim.clock)," s, machines and houses ",last.size(),", places asked ",v.asked,", none found ",v.lost,", ",snappedf(v.spent/maxf(1.,v.asked),1.)," us each, worst ",v.worst)
		await close()
	var part=-1
	for i in mini(runs[0].size(),runs[1].size()): if runs[0][i]!=runs[1][i]:
		part=i
		break
	ok("the match repeats step by step",part<0 and runs[0].size()==runs[1].size(),"%d steps"%runs[0].size() if part<0 else "parts at %.2f s"%(part*STEP))
	print("END PASS ",passed," BAD ",failed)
	quit()
