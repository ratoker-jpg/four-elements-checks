extends SceneTree
# The game's half of rts/tests/bots_parity.py (brief 449): what F3 → «Боты» makes of two bots of the tournament.
#   godot --headless --path . --script rts/tests/bots_parity.gd -- <out folder> <id 0> <id 1> <seed> <seconds>
# 1. writes the job of "count quickly" to <out>/job.json (rts/replay/quick_run.gd counts it);
# 2. starts the same two with a picture (the button «Смотреть бой» without a screen), a few turns, every state tapped.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Live=preload("res://rts/tournament/live.gd")
var passed:=0
var failed:=0

func _initialize():
	create_timer(240.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")

func go():
	var args=OS.get_cmdline_user_args()
	var out:String=args[0].simplify_path()
	var ids:=[args[1],args[2]]
	var world=World.new()
	root.add_child(world)
	var shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	for i in 5: await process_frame
	var dev=shell.dev
	dev.read_entrants()
	dev.tab="bots"
	var entries:=ids.map(func(id): return Entrants.read(id))
	ok("оба бота есть в игре",entries.all(func(q): return not q.is_empty()),str(ids))
	if failed:
		print("END PASS ",passed," BAD ",failed)
		quit(1)
		return
	# as a player would find it: another map and other hours picked before
	dev.map_id="duel"
	shell.lobby.hours="night"
	dev.levels[0]=ids[0]
	dev.levels[1]=ids[1]
	var job:Dictionary=dev.quick_job()
	job.seed=int(args[3])
	job.limit=float(args[4])
	job.journal=false
	job.replay=out.path_join("game.r4e")
	ok("задание счёта: карта и правила турнира, а не выбранные до этого",job.map==Entrants.map_id() and job.rules==Entrants.profile() and job.day=="" and job.bots.size()==2,
		"%s %s '%s'"%[job.map,job.rules,job.day])
	var f:=FileAccess.open(out.path_join("job.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(job))
	f.close()
	var paths:=entries.map(func(q): return str(q.path).path_join("bot.py"))
	var p:=FileAccess.open(out.path_join("bots.json"),FileAccess.WRITE)
	p.store_string(JSON.stringify(paths))
	p.close()
	OS.set_environment("RTS_BROKER_TAP",out.path_join("screen"))
	dev.confirm_bots_until=0
	await dev.bot_match()
	var till:=Time.get_ticks_msec()+90000
	while (shell.building or shell.session==null) and Time.get_ticks_msec()<till: await process_frame
	var sim=shell.session.sim if shell.session else null
	ok("партия с картинкой собралась",sim!=null and Live.of(sim).size()==2)
	if sim:
		ok("на экране: карта и правила турнира",world.map_name==Entrants.map_id() and preload("res://rts/rules.gd").profile==Entrants.profile(),"%s %s"%[world.map_name,preload("res://rts/rules.gd").profile])
		till=Time.get_ticks_msec()+60000
		while sim.clock<8. and Time.get_ticks_msec()<till: await process_frame
		var bots=Live.of(sim)
		ok("на экране: оба ходят без ошибок",sim.clock>=8. and bots.all(func(b): return b.turns>=5 and b.dead=="" and b.errors==0),
			"t=%.1f ходы %s ошибки %s %s"%[sim.clock,bots.map(func(b): return b.turns),bots.map(func(b): return b.errors),bots.map(func(b): return b.error+b.dead)])
		shell.close_match()
		for i in 5: await process_frame
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
