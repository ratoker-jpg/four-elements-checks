extends RefCounted
# A bot of the tournament playing one side of a match of the game (brief 423): behind the same lock as in the tournament.
# Its own broker.py process (and in it the sandbox), the same Gateway (only what the side sees), the same limits.
# A "part" of the match: once a turn of match time (limits.turn_seconds) the state goes out, the orders come back.
# With a picture the game never waits on a frame: a thread talks to the pipe, allow() only slows the match when the reply
# is not there by the next turn. Counted with no picture (blocking) it waits, as rts/tournament/arena.gd does.
const Gateway=preload("res://rts/tournament/gateway.gd")
const Paint=preload("res://rts/paint.gd")
const Book=preload("res://rts/tournament/book.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Rules=preload("res://rts/rules.gd")
const Minds=preload("res://rts/replay/minds.gd")
const HOLD=2.5            # real seconds the match waits for a late reply at most; then it goes on and the side stands

var sim
var team:int
var bot:Dictionary        # Entrants.read()
var gate
var limits:Dictionary
var blocking:=false
var pid:=-1
var pipe:={}
var thread:Thread
var signal_:=Semaphore.new()
var lock:=Mutex.new()
var outgoing:=""
var incoming=null         # the line read and not yet looked at
var quitting:=false
var ready_:=false
var pending:={}           # asked, and once it is here: reply, due
var next_at:=0.
var latency:=0.           # real seconds of a reply, smoothed
var error:=""             # of the last turn, in words
var dead:=""              # the bot is gone for good
var think={}              # the last thought
var think_at:=0.
var changed:=""
var changed_at:=-1e9
var held_since:=0         # msec since the match is held for this bot, 0: it is not
var slow_to:=0.           # the speed the match is kept down to, 0: as chosen
var errors:=0
var turns:=0
var accepted:=0
var tape:FileAccess       # the thoughts beside the replay (rts/replay/minds.gd)
var map_facts:={}
var shade:=""            # the colour it plays in, "#rrggbb"

static func join(sim_,team_:int,entrant:Dictionary,blocking_:=false):
	var d=new()
	d.start(sim_,team_,entrant,blocking_)
	sim_.parts.append(d)
	var list:Array=sim_.get_meta("bots",[])
	list.append(d)
	sim_.set_meta("bots",list)
	return d
static func of(sim_)->Array: return sim_.get_meta("bots",[])

# The thoughts of all of them go beside this replay.
static func record(sim_,replay:String):
	var list:=of(sim_)
	if list.is_empty(): return
	var f=Minds.open(replay,list.map(func(d): return {"team":d.team,"place":sim_.sides[d.team].faction,"colour":Color.from_string(d.shade,Color.WHITE),"entrant":d.bot}))
	for d in list: d.tape=f

func start(sim_,team_:int,entrant:Dictionary,blocking_:bool):
	sim=sim_
	team=team_
	bot=entrant
	var place:String=sim.sides[team].faction
	shade=(Paint.own[place].flag as Color).to_html(false) if Paint.own.has(place) else str(entrant.color)
	blocking=blocking_
	limits=JSON.parse_string(FileAccess.get_file_as_string(Entrants.LIMITS))
	# as Bot.join does for a side that has a player: its machines do not dig in at the gate
	var side=sim.sides[team].duplicate()
	side.erase("stance")
	sim.sides=sim.sides.duplicate()
	sim.sides[team]=side
	sim.release(team)
	sim.works.deposits.bold[team]=true
	gate=Gateway.new(sim,team,limits)
	next_at=sim.clock
	map_facts={"origin":Gateway.point(sim.vision.org),"width":sim.vision.w,"height":sim.vision.h,"cell":4.,"cell_origin":Gateway.point(sim.stage.map.org),
		"headquarters":sim.bases.map(func(b): return Gateway.point(b.at))}
	sim.over.connect(func(_w): close_bot())
	var python:String=Entrants.python()
	if python=="": return die("Бот не запустился: нет Python")
	var dir:=OS.get_user_data_dir().path_join("bots")
	DirAccess.make_dir_recursive_absolute(dir)
	var book_file:=dir.path_join("book_%d_%d.json"%[OS.get_process_id(),team])
	var f:=FileAccess.open(book_file,FileAccess.WRITE)
	if f==null: return die("Бот не запустился: не записались числа игры")
	f.store_string(JSON.stringify({"rules":Rules.all(),"book":Book.numbers(sim),"map":Book.land(sim) if limits.get("give_terrain",true) else null}))
	f.close()
	var args:=["-I","-S","-u",ProjectSettings.globalize_path("res://rts/tournament/broker.py"),ProjectSettings.globalize_path(Entrants.LIMITS),book_file,
		"%d=%s"%[team,str(bot.path).path_join("bot.py")]]
	pipe=OS.execute_with_pipe(python,args)
	if pipe.is_empty(): return die("Бот не запустился: не стартовал посредник")
	pid=pipe.pid
	thread=Thread.new()
	thread.start(pump)

func pump():
	var out:FileAccess=pipe.stdio
	var text:=out.get_line()            # "ready"
	post(text)
	while text!="":
		signal_.wait()
		lock.lock()
		var line:=outgoing
		var stop:=quitting
		lock.unlock()
		if stop: return
		out.store_line(line)
		out.flush()
		text=out.get_line()
		post(text)
func post(text:String):
	lock.lock()
	incoming=text
	lock.unlock()

# What the thread has read since the last look.
func poll():
	if dead!="" or thread==null: return
	lock.lock()
	var text=incoming
	incoming=null
	lock.unlock()
	if text==null:
		if pid>0 and not OS.is_process_running(pid) and not thread.is_alive(): die("Процесс бота закрылся")
		return
	var got=JSON.parse_string(text) if text!="" else null
	if not got is Dictionary: return die("Связь с ботом оборвалась" if ready_ else "Бот не запустился: посредник не ответил")
	if not ready_:
		ready_=true
		return
	if pending.is_empty() or not got.get("replies") is Dictionary or not got.replies.has(str(team)): return
	var reply:Dictionary=got.replies[str(team)]
	var took:=(Time.get_ticks_usec()-int(pending.sent))/1e6
	latency=took if latency==0. else lerpf(latency,took,.3 if took>latency else .1)
	# thinking longer than a turn's quota of steps is paid in turns of the world going on
	var lag:=clampi(ceili(float(reply.steps)/float(limits.steps_per_turn))-1,0,int(limits.think_turns)-1)
	pending.reply=reply
	pending.due=float(pending.asked)+lag*float(limits.turn_seconds)

func step(_dt:float):
	if dead!="" or sim.winner>=0: return
	if sim.out(team): return close_bot()
	poll()
	if not pending.is_empty() and pending.has("reply") and sim.clock>=float(pending.due)-1e-4: take()
	if pending.is_empty() and sim.clock>=next_at-1e-4:
		ask()
		if blocking: wait()

func ask():
	var ts:=float(limits.turn_seconds)
	var turn:=floori(sim.clock/ts+1e-3)
	var state:Dictionary=gate.snapshot(turn)
	state.map=map_facts
	next_at=(turn+1)*ts
	pending={"asked":sim.clock,"turn":turn,"sent":Time.get_ticks_usec()}
	lock.lock()
	outgoing=JSON.stringify({"states":{str(team):state}})
	lock.unlock()
	signal_.post()

# Counting with no picture: the world stands until the reply is here.
func wait():
	var t0:=Time.get_ticks_msec()
	while dead=="" and not pending.is_empty() and not pending.has("reply"):
		OS.delay_msec(1)
		poll()
		if Time.get_ticks_msec()-t0>60000: die("Бот молчит минуту")
	if dead=="" and not pending.is_empty() and float(pending.due)<=sim.clock+1e-4: take()

func take():
	var reply:Dictionary=pending.reply
	var turn:int=pending.turn
	pending={}
	var receipts:Array=gate.apply(reply.orders)
	turns+=1
	accepted+=receipts.filter(func(r): return r.status=="OK").size()
	var was:=error
	error=str(reply.get("error",""))
	if error!="": errors+=1
	var q=reply.get("thought")
	var news:=false
	if q is Dictionary:
		news=JSON.stringify(q)!=JSON.stringify(think)
		think=q
		think_at=sim.clock
		var why:=str(q.get("changed",""))
		if why!="" and why!=changed: changed_at=sim.clock
		changed=why
	if not news and error==was: return
	if tape: Minds.line(tape,team,sim.clock,q if news else null,error)
	var journal=sim.get_meta("journal") if sim.has_meta("journal") else null
	if journal==null: return
	if news:
		var plans:=""
		for p in q.get("plans",[]): plans+="[%s -> %s] "%[plain(p.get("plan","")),plain(p.get("expect",""))]
		journal.line("мысль","сторона=%d | ход=%d | цель=%s | почему=%s | нужно=%s | планы=%s| выбор=%s | шаги=%s | передумал=%s"%[team,turn,plain(q.get("goal","")),plain(q.get("why","")),
			plain(q.get("need","")),plans,plain(q.get("chosen","")),plain("; ".join(PackedStringArray(q.get("steps",[])))),plain(q.get("changed",""))])
	if error!="" and error!=was: journal.line("бот-ошибка","сторона=%d | %s"%[team,plain(error)])
static func plain(x)->String: return str(x).replace("\n"," ").replace("|","/")

# With a picture: how much of this frame's time the match may go. Slows down a fast speed the bot cannot follow and holds
# the match at the next turn while the reply is not here. `scale`: the speed chosen (Engine.time_scale).
func allow(dt:float,rate:float,scale_:float)->float:
	if dead!="" or sim.winner>=0 or sim.out(team): 
		held_since=0
		slow_to=0.
		return dt
	poll()
	slow_to=0.
	var fits:=float(limits.turn_seconds)/maxf(.001,latency*1.15+.012)
	if scale_>1. and fits<scale_:
		slow_to=maxf(1.,fits)
		dt*=slow_to/scale_
	if pending.is_empty() or pending.has("reply"):
		held_since=0
		return dt
	var room:float=maxf(0.,float(pending.asked)+float(limits.turn_seconds)-sim.clock)/maxf(.01,rate)
	if room>=dt:
		held_since=0
		return dt
	var now:=Time.get_ticks_msec()
	if held_since==0: held_since=now
	return room if now-held_since<HOLD*1000. else dt

# What is wrong with the bot, for the spectator; "" when all is well.
func trouble()->String:
	if dead!="": return "%s. Сторона стоит."%dead
	if error!="": return "Ошибка бота: %s. Сторона в этот ход стоит."%error
	if not pending.is_empty() and not pending.has("reply") and Time.get_ticks_usec()-int(pending.sent)>int(HOLD*1e6): return "Бот не отвечает, сторона стоит"
	return ""

func die(why:String):
	dead=why
	push_warning("%s: %s"%[bot.get("title",""),why])
	if tape: Minds.line(tape,team,sim.clock,null,why+". Сторона стоит.")
	if sim.has_meta("journal"): sim.get_meta("journal").line("бот-ошибка","сторона=%d | %s"%[team,why])
	close_bot()

# The processes go: the broker is put down, its sandbox dies with it (a job object), the thread is taken back.
func close_bot():
	if pid>0 and OS.is_process_running(pid): OS.kill(pid)
	if thread:
		lock.lock()
		quitting=true
		lock.unlock()
		signal_.post()
		thread.wait_to_finish()
		thread=null
	pid=-1
	pipe={}
	if tape: tape.flush()
