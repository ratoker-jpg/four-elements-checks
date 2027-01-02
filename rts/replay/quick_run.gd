extends SceneTree
# The counting of a match of bots with no picture (brief 417), in a process of its own started by rts/replay/quick.gd:
#   --headless --script rts/replay/quick_run.gd -- <folder of the job>
# The folder holds job.json: {map, sides, levels, rules, day, seed, limit, replay, journal}. It writes status.json there,
# and leaves by itself when the file "beat" of the game that asked grows old. The match is put up the way the series of
# bots does it (rts/tests/botwar.gd): the same seed gives the same match.
const World=preload("res://rts/world.gd")
const Rules=preload("res://rts/rules.gd")
const STEP=.04
const ORPHAN=30              # seconds without a beat of the game: it is gone
var dir:=""
var job:={}
var status:={"state":"start","minute":0.,"wall":0.}
var started:=0

func _initialize(): go.call_deferred()

func tell(more:Dictionary):
	status.merge(more,true)
	status.wall=(Time.get_ticks_msec()-started)/1000.
	var f:=FileAccess.open(dir.path_join("status.tmp"),FileAccess.WRITE)
	if f==null: return
	f.store_string(JSON.stringify(status))
	f.close()
	DirAccess.rename_absolute(dir.path_join("status.tmp"),dir.path_join("status.json"))
func give_up(words:String):
	tell({"state":"failed","message":words})
	quit(1)
func orphaned()->bool:
	var beat:=dir.path_join("beat")
	return FileAccess.file_exists(beat) and Time.get_unix_time_from_system()-FileAccess.get_modified_time(beat)>ORPHAN

func go():
	started=Time.get_ticks_msec()
	var args=OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	dir=args[0]
	var q=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("job.json")))
	if not q is Dictionary: return give_up("Задание не читается")
	job=q
	for name_ in ["RTS_REPLAY","RTS_JOURNAL"]: OS.unset_environment(name_)
	preload("res://rts/rules_mode.gd").use(str(job.get("rules","")),str(job.get("overlay","")))
	if Rules.fault()!="": return give_up("Правила не читаются: "+Rules.fault())
	tell({"state":"building"})
	# loaded after the rules are chosen: some keep numbers of theirs in static variables
	var Session=load("res://rts/session.gd")
	var Economy=load("res://rts/economy.gd")
	var Bot=load("res://rts/bot/bot.gd")
	var Senses=load("res://rts/senses.gd")
	Economy.lifted=0
	var world=World.new()
	world.map_name=str(job.map)
	# bots of the tournament on some of the sides (brief 423): each behind its lock, the world waits for their replies
	var Entrants=load("res://rts/tournament/entrants.gd")
	var Live=load("res://rts/tournament/live.gd")
	var bots:={}
	var colours:={}
	for key in job.get("bots",{}):
		var entry:Dictionary=Entrants.read(str(job.bots[key]))
		if entry.is_empty(): return give_up("Нет бота "+str(job.bots[key]))
		bots[int(key)]=entry
		colours[int(key)]=Color(str(job.colours[key]))
	if bots and Entrants.python()=="": return give_up(Entrants.NO_PYTHON)
	root.add_child(world)
	await world.build()
	var sides:Array=job.get("sides",[]).duplicate(true)
	for side in sides:
		side.hq=int(side.hq)
		side.ally=int(side.ally)
	if bots: Entrants.dress(bots,sides.map(func(q): return str(q.faction)),colours)
	# a match with a bot of the tournament: its sides stand where the referee puts them
	if bots: Entrants.arena_sides(sides,world.map.data)
	var s=Session.new()
	if str(job.get("day",""))!="": s.day_mode=str(job.day)
	root.add_child(s)
	s.start(world,"duel",0,sides)
	s.set_process(false)
	s.cam.edge_scroll=false
	var sim=s.sim
	var seed_:=int(job.seed)
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var levels:Array=job.levels.duplicate()
	while levels.size()<sim.sides.size(): levels.append(levels[-1])
	for team in sim.sides.size():
		if sim.bases[team]==null or bots.has(team): continue
		var parts=str(levels[team]).split(".")
		Bot.join(sim,team,parts[0],seed_,parts[1] if parts.size()>1 else "")
	for team in bots:
		var d=Live.join(sim,team,bots[team],true)
		if d.dead!="": return give_up("%s: %s"%[bots[team].title,d.dead])
		levels[team]=bots[team].title
	var to:=str(job.replay)
	if not preload("res://rts/replay/recorder.gd").attach(sim,to,"боты",levels): return give_up("Не открылся файл повтора "+to)
	var journal=null
	if job.get("journal",true): journal=preload("res://rts/replay/log.gd").attach(sim,to,"боты",levels)
	if bots: Live.record(sim,to)
	var limit:=float(job.get("limit",1800.))
	var next:=0
	var steps:=0
	var t0:=Time.get_ticks_msec()
	var per_turn:=0
	if bots: per_turn=maxi(1,roundi(float(Entrants.limits().turn_seconds)/STEP))
	while sim.clock<limit and sim.winner<0:
		if per_turn and steps%per_turn==0: Live.turn(sim,steps/per_turn)
		sim.step(STEP)
		steps+=1
		if Time.get_ticks_msec()<next: continue
		next=Time.get_ticks_msec()+500
		var wrong:=""
		for d in Live.of(sim):
			if d.trouble()!="": wrong="%s: %s"%[d.bot.title,d.trouble()]
		tell({"state":"running","minute":sim.clock/60.,"trouble":wrong})
		if orphaned():
			quit(1)
			return
		await process_frame
	var spent:=(Time.get_ticks_msec()-t0)/1000.
	var tape=sim.get_meta("tape") if sim.has_meta("tape") else null
	var tape_us:int=tape.spent if tape else 0
	if tape: tape.finish()
	if journal: journal.finish()
	var name_:=""
	if sim.winner>=0 and bots.has(sim.winner): name_=bots[sim.winner].title
	for d in Live.of(sim): d.close_bot()
	tell({"state":"done","name":name_,"bots":Live.of(sim).map(func(d): return {"title":d.bot.title,"turns":d.turns,"errors":d.errors,"accepted":d.accepted,"dead":d.dead}),"minute":sim.clock/60.,"seconds":sim.clock,"winner":sim.winner,"faction":str(sim.sides[sim.winner].faction) if sim.winner>=0 else "",
		"steps":steps,"counting":spent,"tape_us":tape_us,"journal_us":journal.spent if journal else 0,"replay":to})
	s.finish()
	await process_frame
	await process_frame
	quit()
