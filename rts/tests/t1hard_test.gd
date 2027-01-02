extends "res://rts/tests/kit.gd"
# Brief 265: with the wave at T1 the hard bot beats the medium one. One match a part, the hard one on the side the part
# names. Not in the full circle (no underscore in the name): python scripts/ci/remote.py <branch> checkt1hard
# auto/run.ps1 checkt1hard 0 | 1
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const LIMIT=1800.

func _initialize(): go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	var side=int(args[0]) if args.size()>0 and args[0]!="" else 0
	var seed_=3
	await stage()
	Economy.lifted=1
	open("duel")
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var levels=["medium","medium"]
	levels[side]="hard"
	var bots=[Bot.join(sim,0,levels[0],seed_),Bot.join(sim,1,levels[1],seed_)]
	while sim.clock<LIMIT and sim.winner<0: sim.step(.04)
	var who="hard" if sim.winner==side else ("medium" if sim.winner==1-side else "nobody")
	print("GAME side=%d seed=%d winner=%s at=%d:%02d styles=%s/%s tanks=%d/%d hq=%d/%d"%[side,seed_,who,int(sim.clock)/60,int(sim.clock)%60,bots[0].style,bots[1].style,
		works.stats[0].tanks,works.stats[1].tanks,int(sim.bases[0].hp_left) if sim.bases[0] else 0,int(sim.bases[1].hp_left) if sim.bases[1] else 0])
	ok("the hard one beats the medium one on T1, side %d"%side,who=="hard",who)
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit()
