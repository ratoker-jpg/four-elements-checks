extends "res://rts/tournament/base.gd"
# A tournament match with no picture:
#   godot --headless --path . --script rts/tournament/arena.gd -- <side 0> <side 1> <seed> <out folder>
# A side is a bot file (bot.py of a participant) or one of our own bots: easy, medium, hard.
# RTS_PYTHON: the python to run the broker with; RTS_ARENA_LIMITS: another limits.json; RTS_MAP, RTS_FACTIONS as in botwar.
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Gateway=preload("res://rts/tournament/gateway.gd")
const Recorder=preload("res://rts/replay/recorder.gd")
const Log=preload("res://rts/replay/log.gd")
const Meta=preload("res://rts/tournament/meta.gd")
const STEP=.04
const OURS=["easy","medium","hard"]
var limits:Dictionary
var pipe:Dictionary={}
var notes=null          # the journal beside the replay: the organizer's, it holds the minds of both sides
var dead=""

func _initialize(): go.call_deferred()

func fail(why:String):
	print("END arena refused: ",why)
	quit(1)

func save(path:String,data:String):
	FileAccess.open(path,FileAccess.WRITE).store_string(data)

func read_line()->Variant:
	var text:String=pipe.stdio.get_line()
	return null if text=="" else JSON.parse_string(text)

# A reply is put into the world: its commands, and what is written about it.
func take(n:int,held:Dictionary,turn:int,gates:Dictionary,records:Dictionary,journal,errors:Array,sent:Array,done_:Array,every:int):
	var reply:Dictionary=held.reply
	var receipts:Array=gates[n].apply(reply.orders)
	if reply.error!="": errors[n]+=1
	sent[n]+=reply.orders.size()
	done_[n]+=receipts.filter(func(r): return r.status=="OK").size()
	var row={"turn":turn,"time":snappedf(sim.clock,.01)}
	if turn>held.asked: row.thought_since=held.asked
	if reply.orders: row.merge({"orders":reply.orders,"receipts":receipts})
	if reply.thought!=null: row.thought=reply.thought
	if reply.error!="": row.error=reply.error
	if reply.prints: row.prints=reply.prints
	if reply.skipped: row.skipped=reply.skipped
	if notes and reply.thought!=null:
		var q:Dictionary=reply.thought
		notes.line("мысль","сторона=%d | цель=%s | почему=%s | выбор=%s | передумал=%s"%[n,plain(q.get("goal","")),plain(q.get("why","")),plain(q.get("chosen","")),plain(q.get("changed",""))])
	if reply.thought!=null or reply.error!="": journal.store_line(JSON.stringify({"team":n,"turn":turn,"time":row.time,"thought":reply.thought,"error":reply.error}))
	if int(held.asked)%every==0:
		var seen:Dictionary=held.state.duplicate()
		for key in ["fog","research","receipts","map"]: seen.erase(key)
		row.state=seen
	if row.size()>2: records[n].store_line(JSON.stringify(row))

static func plain(x)->String: return str(x).replace("\n"," ").replace("|","/")

func go():
	var args=OS.get_cmdline_user_args()
	if args.size()<4: return fail("нужно: <сторона 0> <сторона 1> <зерно> <папка итога>")
	var specs=[args[0],args[1]]
	var seed_=int(args[2])
	var out:String=args[3].simplify_path()
	var limits_file:=OS.get_environment("RTS_ARENA_LIMITS")
	if limits_file=="": limits_file="res://rts/tournament/limits.json"
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(limits_file))
	if not parsed is Dictionary: return fail("нет файла пределов "+limits_file)
	limits=parsed
	var scene:={}
	var scene_file:=OS.get_environment("RTS_SCENARIO")
	if scene_file!="":
		var read=JSON.parse_string(FileAccess.get_file_as_string(scene_file))
		if not read is Dictionary or not read.get("sides") is Array or read.sides.size()!=2: return fail("нет учебного положения "+scene_file)
		scene=read
	rules_of_the_tournament(limits,str(scene.get("map","")))
	if Rules.fault()!="": return fail(Rules.fault())
	var external:=[]
	for n in 2:
		if not specs[n] in OURS:
			if not FileAccess.file_exists(specs[n]): return fail("нет файла бота "+specs[n])
			external.append(n)
	await stage()
	Economy.lifted=0
	if OS.has_environment("RTS_FACTIONS"): preload("res://rts/match.gd").forced=Array(OS.get_environment("RTS_FACTIONS").split(","))
	open("duel")
	if sim.sides.size()!=2: return fail("турнир пока только на двоих, а на карте сторон %d"%sim.sides.size())
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var gates={}
	for n in 2:
		if n in external:
			# as Bot.join does for a side that has a player: its machines do not dig in at the gate
			var side=sim.sides[n].duplicate()
			side.erase("stance")
			sim.sides=sim.sides.duplicate()
			sim.sides[n]=side
			sim.release(n)
			works.deposits.bold[n]=true
			gates[n]=Gateway.new(sim,n,limits)
		else: Bot.join(sim,n,specs[n],seed_)
	if scene:
		var wrong:String=set_scene(scene)
		if wrong!="": return fail("учебное положение: "+wrong)
	var records={}
	DirAccess.make_dir_recursive_absolute(out)
	var journal=FileAccess.open(out.path_join("organizer.jsonl"),FileAccess.WRITE)
	if journal==null: return fail("не открыть папку итога "+out)
	journal.store_line(JSON.stringify({"rules":JSON.parse_string(OS.get_environment("RTS_RULES_VERSION")) if OS.has_environment("RTS_RULES_VERSION") else null}))
	for n in external:
		DirAccess.make_dir_recursive_absolute(out.path_join("side%d"%n))
		records[n]=FileAccess.open(out.path_join("side%d/record.jsonl"%n),FileAccess.WRITE)
	if external:
		var python:=OS.get_environment("RTS_PYTHON")
		if python=="": python="python"
		var book_file:=out.path_join("book.json")
		save(book_file,JSON.stringify({"rules":Rules.all(),"book":Book.numbers(sim),"map":Book.land(sim) if limits.get("give_terrain",true) else null}))
		var line:=["-I","-S","-u",ProjectSettings.globalize_path("res://rts/tournament/broker.py"),ProjectSettings.globalize_path(limits_file),book_file]
		for n in external: line.append("%d=%s"%[n,specs[n]])
		pipe=OS.execute_with_pipe(python,line)
		if pipe.is_empty() or read_line()==null: return fail("не запустился посредник ("+python+")")
	# the replay for "Повторы" of the owner's game (it only reads the match) and the journal beside it
	var labels:=Array(OS.get_environment("RTS_LABELS").split(",")) if OS.has_environment("RTS_LABELS") else specs.map(func(x): return x if x in OURS else "бот")
	var replay:=out.path_join("match.r4e")
	var tape=Recorder.attach(sim,replay,"турнир",labels)
	notes=Log.attach(sim,replay,"турнир",labels)
	if tape==null: return fail("не открыть повтор "+replay)
	var spent={"state":0,"bots":0,"world":0}
	var starts=sim.bases.map(func(b): return Gateway.point(b.at))
	var map_facts={"origin":Gateway.point(sim.vision.org),"width":sim.vision.w,"height":sim.vision.h,"cell":4.,"cell_origin":Gateway.point(sim.stage.map.org),"headquarters":starts}
	var per_turn:=maxi(1,roundi(float(limits.turn_seconds)/STEP))
	var every:=maxi(1,int(limits.record_every_turns))
	var limit:=float(scene.get("seconds",90.)) if scene else float(limits.match_seconds)
	var turn:=0
	var meta=Meta.new(sim)      # the organizer's facts of the match for the meta of strategies; reads only
	var errors=[0,0]
	var sent=[0,0]
	var done_=[0,0]
	var wall:=Time.get_ticks_msec()
	var waiting={}      # seat -> the reply it is still thinking over: applied when the world has gone on long enough
	var late=[0,0]
	var kits:={}       # unit id -> [hull, gun, tier] of every tank: the journal writes a newborn one as a bare "tank"
	while sim.clock<limit and sim.winner<0:
		if external and dead=="":
			for n in waiting.keys():
				if turn<waiting[n].due: continue
				take(n,waiting[n],turn,gates,records,journal,errors,sent,done_,every)
				waiting.erase(n)
			var states={}
			var mark:=Time.get_ticks_usec()
			for n in external:
				if sim.out(n) or waiting.has(n): continue
				var state:Dictionary=gates[n].snapshot(turn)
				state.map=map_facts
				states[str(n)]=state
			spent.state+=Time.get_ticks_usec()-mark
			mark=Time.get_ticks_usec()
			if states:
				pipe.stdio.store_line(JSON.stringify({"states":states}))
				pipe.stdio.flush()
				var got=read_line()
				spent.bots+=Time.get_ticks_usec()-mark
				if not got is Dictionary:
					dead="посредник умер на ходу %d"%turn
					print("BAD ",dead)
				else:
					# who is first to act changes every turn: no seat is always ahead
					var order=external.duplicate()
					if turn%2: order.reverse()
					for n in order:
						if not got.replies.has(str(n)): continue
						var reply:Dictionary=got.replies[str(n)]
						# thinking longer than a turn's quota of steps is paid in turns of the world going on
						var lag:=clampi(ceili(float(reply.steps)/float(limits.steps_per_turn))-1,0,int(limits.think_turns)-1)
						var held={"reply":reply,"state":states[str(n)],"due":turn+lag,"asked":turn}
						late[n]+=lag
						if lag==0: take(n,held,turn,gates,records,journal,errors,sent,done_,every)
						else: waiting[n]=held
		var before:=Time.get_ticks_usec()
		for i in per_turn:
			if sim.winner>=0 or sim.clock>=limit: break
			sim.step(STEP)
		spent.world+=Time.get_ticks_usec()-before
		for u in sim.units.values():      # reading only: the fight is the same with it and without
			if kits.has(u.id) or not u.combat(): continue
			var hull:String=u.body.hull_type
			var gun:String=u.body.turret_type
			kits[u.id]=[hull,gun,maxi(int(sim.econ.tier.hull.get(hull,1)),int(sim.econ.tier.gun.get(gun,1)))]
		meta.look()
		turn+=1
		if turn%60==0: print("T ",int(sim.clock)," с, ошибок ботов ",errors,", принято приказов ",done_)
	var seconds:=snappedf(sim.clock,.1)
	var winner:int=sim.winner
	tape.finish()
	if notes: notes.finish()
	var rules_version=JSON.parse_string(OS.get_environment("RTS_RULES_VERSION")) if OS.has_environment("RTS_RULES_VERSION") else null
	var result={"rules":rules_version,"seconds":seconds,"turns":turn,"winner":winner,"end":"headquarters" if winner>=0 else "time","seed":seed_,"map":map_name,
		"factions":sim.sides.map(func(q): return q.faction),"sides":specs.map(func(s): return s if s in OURS else s.get_file()),
		"sha256":specs.map(func(s): return "" if s in OURS else FileAccess.get_sha256(s)),"limits":limits,"errors":errors,"turns_thinking":late,"orders":sent,"accepted":done_,
		"wall":(Time.get_ticks_msec()-wall)/1000.,"broker":dead,"meta":meta.finish(),
		"time_split":{"state":spent.state/1e6,"bots":spent.bots/1e6,"world":spent.world/1e6},"machines":sim.units.size(),"tanks":kits}
	# the meta row is whole in itself: a match played elsewhere (GitHub) is taken in by meta.py from result.json alone
	result.meta.merge({"rules":rules_version,"map":map_name,"seed":seed_,"who":labels,"winner":winner,"seconds":seconds,"end":result.end})
	if scene:
		var score:=scene_score()
		result.scenario={"file":scene_file.get_file(),"value_left":score.left,"value_lost":score.lost}
		if winner<0:
			winner=0 if score.lost[1]>score.lost[0]+.5 else 1 if score.lost[0]>score.lost[1]+.5 else -1
			result.winner=winner
			result.end="scenario"
	save(out.path_join("result.json"),JSON.stringify(result,"\t"))
	# what a participant gets: his side only, nothing about the other bot
	for n in external:
		var mine={"rules":rules_version,"outcome":("ничья" if scene else "ничья по времени") if winner<0 else "победа" if winner==n else "поражение","seconds":seconds,"seat":n,
			"map":map_name,"turns":turn,"turns_with_error":errors[n],"commands_sent":sent[n],"commands_accepted":done_[n],"turns_spent_thinking":late[n]}
		if scene: mine.scenario={"value_lost":result.scenario.value_lost[n],"value_left":result.scenario.value_left[n]}
		save(out.path_join("side%d/result.json"%n),JSON.stringify(mine,"\t"))
		records[n].close()
	journal.close()
	if external and dead=="":
		pipe.stdio.store_line(JSON.stringify({"quit":true}))
		pipe.stdio.flush()
	print("END arena winner ",winner," at ",seconds," с, ошибок ботов ",errors,", принято приказов ",done_,", шло ",result.wall," с -> ",out)
	await close()
	quit(1 if dead!="" else 0)
