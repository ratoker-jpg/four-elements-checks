extends "res://rts/tests/kit.gd"
# Бриф 455: одна партия hard против hard на правилах S под сторожем (rts/watch/hunt.gd).
#   godot --headless --path . --script rts/tests/hunt_games.gd -- <карта>:<зерно>:<обмен>[:green] [уровни, "hard,hard"]   green: обе стороны зелёные
# Строки с двумя пробелами: HUNT тревоги, HUNTSTAT пушки, HUNTMIRROR стороны, HUNTSUM итог. RTS_LIMIT: предел секунд партии.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Hunt=preload("res://rts/watch/hunt.gd")
const STEP=.04

func _initialize(): go.call_deferred()

func go():
	var args:=OS.get_cmdline_user_args()
	var part:PackedStringArray=(args[0] if args.size()>0 else "bases:1:0").split(":")
	var levels:PackedStringArray=(args[1] if args.size()>1 else "hard,hard").split(",")
	map_name=part[0]
	var seed_:=part[1].to_int()
	var swap:=part.size()>2 and part[2]=="1"
	RulesMode.use("s")
	await stage()
	Economy.lifted=0
	s=Session.new()
	root.add_child(s)
	var homes:Array=world.map.data.buildings.filter(func(q): return q.type=="hq").map(func(q): return int(q.team))
	homes.sort()
	if swap: homes.reverse()
	s.start(world,"duel",0,[{"faction":"green","hq":homes[0],"ally":0},{"faction":part[3] if part.size()>3 else "purple","hq":homes[1],"ally":1}])
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	for team in 2: Bot.join(sim,team,levels[team],seed_)
	var hunt=Hunt.attach(sim,OS.get_environment("RTS_HUNT_FILE"))
	var limit:=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else (5400. if map_name=="bases" else 3600.)
	var began:=Time.get_ticks_msec()
	while sim.clock<limit and sim.winner<0:
		if Time.get_ticks_msec()-began>3400*1000:      # медленная машина: отчёт печатается до того, как задачу оборвут
			print("  CUT by the wall clock at ",int(sim.clock))
			break
		sim.step(STEP)
	print("  GAME %s seed %d swap %d %s: winner %d, %d s of match, %d s of wall"%[map_name,seed_,int(swap),"-".join(levels),sim.winner,int(sim.clock),(Time.get_ticks_msec()-began)/1000])
	hunt.report()
	ok("the match was played and watched",sim.clock>1.)
	print("END PASS ",passed," BAD ",failed)
	quit()
