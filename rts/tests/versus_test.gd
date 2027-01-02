extends SceneTree
# Headless check of the player against a bot of the tournament (brief 463):
#   godot --headless --path . --script rts/tests/versus_test.gd -- [part: menu, opus, astra, leave, short] [real]
# Without "real" it makes bots of its own (no code of a participant is needed); with "real" the bots that ride with the game
# play, and the part "opus" or "astra" goes to the end with our "hard" bot as the script that plays for the player.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Live=preload("res://rts/tournament/live.gd")
const Paint=preload("res://rts/paint.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Rules=preload("res://rts/rules.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Viewer=preload("res://rts/replay/viewer.gd")
const THINKER="""
def turn(state):
    tanks = [u["id"] for u in state["own"] if u["kind"] == "tank"]
    if state["turn"] % 5 == 0 and tanks:
        order("attack_move", tanks, point=state["map"]["headquarters"][1 - state["team"]])
    thought("проверочная мысль", "её не должно быть видно игроку")
"""
const LAST=5400.          # seconds of the match the tournament allows
var world
var shell
var real:=false
var passed=0
var failed=0

func _initialize():
	create_timer(1500.,true,false,true).timeout.connect(func():
		print("BAD out of time")
		print("END PASS ",passed," BAD ",failed+1)
		quit(1))
	go.call_deferred()
func ok(title:String,yes:bool,detail:=""):
	if yes: passed+=1
	else: failed+=1
	print("PASS " if yes else "BAD ",title,"" if detail=="" else "  ("+detail+")")
func frames(n:int):
	for i in n: await process_frame
func until(done:Callable,s:float)->bool:
	var till=Time.get_ticks_msec()+int(s*1000)
	while not done.call():
		if Time.get_ticks_msec()>till: return false
		await process_frame
	return true
func gone(list:Array)->bool: return list.all(func(p): return p<=0 or not OS.is_process_running(p))
func ours_of(sim)->Array: return sim.parts.filter(func(x): return x.get_script()==Bot)
func cards()->Array:
	var layer=shell.session.get_children().filter(func(n): return n is CanvasLayer and "cards" in n)
	return layer[0].cards.call() if layer else []

func made():
	var root_:=OS.get_user_data_dir().path_join("versus_fx")
	for q in [["Astra",3,"#997cff"],["Opus",1,"#e8641e"],["Opus",3,"#e8641e"]]:
		var dir:=root_.path_join(q[0]).path_join(str(q[1]))
		DirAccess.make_dir_recursive_absolute(dir)
		var texts:={"bot.py":THINKER,"faction.json":JSON.stringify({"name":q[0],"color":q[2],"color2":"#20c3ae"}),
			"emblem.svg":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 64 64\"><circle cx=\"32\" cy=\"32\" r=\"28\" fill=\"%s\"/></svg>"%q[2],
			"round.json":JSON.stringify({"submission":q[1],"final":false})}
		for name_ in texts:
			var f:=FileAccess.open(dir.path_join(name_),FileAccess.WRITE)
			f.store_string(texts[name_])
	OS.set_environment("RTS_ENTRANTS",root_)

func go():
	var args:=Array(OS.get_cmdline_user_args())
	real="real" in args
	args.erase("real")
	var part:String=args[0] if args else "all"
	# the game looks for python.exe, a Linux runner of the checks has python3
	if OS.get_name()!="Windows" and OS.get_environment("RTS_PYTHON")=="": OS.set_environment("RTS_PYTHON","python3")
	if not real: made()
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	await frames(5)
	if part in ["all","menu"]: await menu_part()
	if part in ["all","opus"]: await match_part("Opus")
	if part in ["all","astra"]: await match_part("Astra")
	if part in ["all","leave"]: await leave_part()
	if part=="short":
		for name_ in ["Opus","Astra"]: await short_part(name_)
		await hard_part()
	shell.close_match()
	await frames(5)
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func menu_part():
	var l=shell.lobby
	shell.screens.open("setup","menu")
	await frames(3)
	ok("в лобби есть оба участника, последних версий",l.bots().map(func(q): return q.name)==["Astra","Opus"] and l.bots().all(func(q): return q.version>=3),str(l.bots().map(func(q): return q.title)))
	ok("Python найден",Entrants.python()!="",Entrants.python())
	shell.screens.act("preset:2x2")
	shell.screens.act("rival:Opus")
	ok("выбран бот: один на один на карте турнира",l.rival()=="Opus" and l.preset_now()=="1x1" and l.reason()=="" and l.config().map==Entrants.map_id() and l.playing().size()==2,
		"%s %s %s %s"%[l.rival(),l.preset_now(),l.reason(),l.config().map])
	var chosen:String=l.maps[l.map].id
	await frames(3)
	shell.screens.act("maps")
	ok("карту при боте не сменить",shell.screens.page=="setup")
	shell.screens.act("who:1:hard")
	ok("обычный соперник вернул выбранную карту",l.rival()=="" and l.config().map==chosen,"%s %s"%[l.config().map,chosen])
	shell.screens.act("rival:Astra")
	shell.screens.act("preset:ffa")
	ok("другая расстановка убирает бота участника",l.rival()=="")
	shell.screens.act("preset:1x1")
	shell.screens.act("rival:Astra")
	shell.screens.act("who:2:easy")
	ok("третий соперник убирает бота участника",l.rival()=="" and l.playing().size()==3)
	shell.screens.act("preset:1x1")
	var old:=OS.get_environment("RTS_PYTHON")
	OS.set_environment("RTS_PYTHON","D:/no/python.exe")
	Entrants.looked=false
	Entrants.found_python=""
	shell.screens.act("rival:Astra")
	await frames(3)
	ok("нет Python: бота не выбрать, страница рисуется",l.rival()=="" and l.challenge().is_empty() and Entrants.python()=="")
	OS.set_environment("RTS_PYTHON",old)
	Entrants.looked=false

# Starts a match from the setup page, as the player does.
func start(rival:String)->bool:
	shell.open_menu()
	shell.screens.open("setup","menu")
	shell.screens.act("preset:1x1")
	shell.screens.act("rival:"+rival if rival!="" else "who:1:hard")
	shell.play=true              # the match is written as the owner's own are
	shell.options.recording=true
	shell.screens.act("start")
	var came:bool=await until(func(): return not shell.building and shell.session!=null,300.)
	shell.play=false
	return came

func match_part(name_:String):
	var before:=Array(DirAccess.get_files_at(Tape.DIR)) if DirAccess.dir_exists_absolute(Tape.DIR) else []
	var came:bool=await start(name_)
	ok(name_+": партия началась",came)
	if not came: return
	var s=shell.session
	var sim=s.sim
	var bots:=Live.of(sim)
	var procs=bots.map(func(b): return b.pid)
	ok(name_+": бот на второй стороне, наших ботов нет, игрок свой",bots.size()==1 and bots[0].team==1 and bots[0].bot.name==name_ and ours_of(sim).is_empty() and sim.player==0 and not shell.cheated and shell.facing==name_)
	ok(name_+": правила и карта турнира",Rules.profile==Entrants.profile() and world.map_name==Entrants.map_id(),"%s %s"%[Rules.profile,world.map_name])
	ok(name_+": туман на месте, видит игрок свою сторону",shell.sight!=null and sim.vision!=null and shell.session.selection.team==0)
	ok(name_+": мысли бота игроку не видны",cards().is_empty(),str(cards()))
	ok(name_+": имя соперника на экране",shell.title(1)==name_,shell.title(1))
	# pause and speed are the player's, the bot keeps still with them
	await until(func(): return sim.clock>2.,30.)
	sim.paused=true
	await frames(5)
	var at:float=sim.clock
	await until(func(): return false,.5)
	ok(name_+": пауза держит партию",sim.clock==at,"%.2f %.2f"%[at,sim.clock])
	sim.paused=false
	# the script that plays for the player: our own "hard" bot in his seat
	Bot.join(sim,0,"hard",463)
	s.set_process(false)
	sim.steady=true
	var bot=bots[0]
	var frame_most:=0.
	var at15:=[]
	var late:=0
	var i:=0
	var t0:=Time.get_ticks_msec()
	while sim.winner<0 and sim.clock<LAST and Time.get_ticks_msec()-t0<1300000:
		var turns:int=bot.turns
		s.advance(.1)
		if sim.winner<0: bot.wait()   # no frames pass here: the world waits for the reply so that the bot gets all its turns
		if bot.turns!=turns:
			var cost:float=bot.ask_ms+bot.take_ms
			frame_most=maxf(frame_most,cost)
			if sim.clock>=870. and sim.clock<=930.: at15.append([cost,bot.latency*1000.])
		i+=1
		if i%20==0: await process_frame
	var mean:=func(k): return at15.reduce(func(sum,q): return sum+q[k],0.)/maxi(1,at15.size())
	print("  %s: партия %.0f с, ходов бота %d, приказов %d, ошибок %d; самый дорогой ход для кадра %.1f мс; на 15-й минуте: %s"%[name_,sim.clock,bot.turns,bot.accepted,bot.errors,frame_most,
		"ход %.1f мс в кадре (до %.1f), ответ %.0f мс"%[mean.call(0),at15.reduce(func(m,q): return maxf(m,q[0]),0.),mean.call(1)] if at15 else "партия кончилась раньше"])
	ok(name_+": партия дошла до конца",sim.winner>=0,"t=%.0f победил %d"%[sim.clock,sim.winner])
	ok(name_+": бот жив до конца и приказывал",bot.dead=="" and bot.turns>sim.clock*.8-5. and bot.accepted>0,"ходы %d приказы %d %s"%[bot.turns,bot.accepted,bot.dead])
	var length:float=sim.clock
	s.set_process(true)
	var shown:bool=await until(func(): return shell.screens.page=="result",60.)
	ok(name_+": итог партии, она в зачёт",shown and shell.screens.result.has("won") and not "не в зачёт" in str(shell.screens.result.get("text","")),str(shell.screens.result.get("text","")) if shown else "нет страницы итога")
	var fresh:=Array(DirAccess.get_files_at(Tape.DIR)).filter(func(f): return f.ends_with(".r4e") and not f in before)
	ok(name_+": повтор записан",fresh.size()==1,str(fresh))
	var pids_:Array=procs
	shell.open_menu()
	await frames(5)
	OS.delay_msec(300)
	ok(name_+": после партии процессов нет",gone(pids_),str(pids_))
	ok(name_+": после партии цвета прежние",Paint.own.is_empty())
	if fresh.size()!=1: return
	var path:String=Tape.DIR.path_join(fresh[0])
	var got:Array=Viewer.read(path)
	ok(name_+": повтор читается",got[0]=="" and got[1]!=null,str(got[0]))
	if got[1]==null: return
	var film=got[1]
	ok(name_+": в повторе те же стороны, правила и длина",film.head.map==Entrants.map_id() and str(film.head.rules)==Entrants.profile() and film.head.sides[0].who=="ты" and str(film.head.sides[1].who).begins_with(name_) and absf(film.length/1000.-length)<3.,
		"%s %s %s %.0f/%.0f"%[film.head.map,film.head.rules,film.head.sides.map(func(q): return q.who),film.length/1000.,length])
	shell.watch_replay(film)
	var open:bool=await until(func(): return shell.replay!=null and shell.replay.deck!=null and not shell.building,300.)
	if open:
		shell.replay.deck.playing=false
		shell.replay.deck.seek(film.length)
		await frames(3)
		shell.replay.close()
		await frames(5)
	ok(name_+": повтор открывается и листается",open and shell.replay==null)

# A few minutes of the match against one participant and out to the menu in the middle of it.
func short_part(name_:String):
	var came:bool=await start(name_)
	ok(name_+": партия началась",came)
	if not came: return
	var s=shell.session
	var sim=s.sim
	var bots:=Live.of(sim)
	var procs=bots.map(func(b): return b.pid)
	ok(name_+": бот на второй стороне, наших ботов нет",bots.size()==1 and bots[0].team==1 and bots[0].bot.name==name_ and ours_of(sim).is_empty() and sim.player==0 and not shell.cheated,
		str(bots.map(func(b): return b.bot.id)))
	ok(name_+": правила и карта турнира, мысли скрыты",Rules.profile==Entrants.profile() and world.map_name==Entrants.map_id() and cards().is_empty() and shell.title(1)==name_,"%s %s %s"%[Rules.profile,world.map_name,cards()])
	Bot.join(sim,0,"hard",463)
	s.set_process(false)
	sim.steady=true
	var bot=bots[0]
	var most:=0.
	var i:=0
	var t0:=Time.get_ticks_msec()
	while sim.winner<0 and sim.clock<210. and Time.get_ticks_msec()-t0<600000:
		s.advance(.1)
		if sim.winner<0: bot.wait()
		most=maxf(most,bot.ask_ms+bot.take_ms)
		i+=1
		if i%20==0: await process_frame
	ok(name_+": бот ходит, приказы приняты, жив",sim.clock>=180. and bot.turns>150 and bot.accepted>0 and bot.errors==0 and bot.dead=="",
		"t=%.0f ходов %d приказов %d ошибок %d %s %s, самый дорогой ход %.1f мс, ответ %.0f мс"%[sim.clock,bot.turns,bot.accepted,bot.errors,bot.dead,bot.error,most,bot.latency*1000.])
	# with a picture the game does not wait for the bot: a few seconds of it go by the clock
	s.set_process(true)
	sim.steady=false
	var from:float=sim.clock
	var turns:int=bot.turns
	await until(func(): return sim.clock>from+6.,60.)
	ok(name_+": своим ходом игра идёт, бот успевает",sim.clock>from+6. and bot.turns>turns+3,"ходов %d за %.1f с"%[bot.turns-turns,sim.clock-from])
	shell.screens.open("pause")
	shell.screens.act("menu")
	shell.screens.act("yes")
	await frames(5)
	OS.delay_msec(700)
	ok(name_+": выход в меню, процессов бота нет",shell.session==null and gone(procs) and Paint.own.is_empty(),str(procs))

func hard_part():
	var chosen:String=shell.lobby.maps[shell.lobby.map].id
	var came:bool=await start("")
	ok("партия против «сложного» началась",came)
	if not came: return
	var sim=shell.session.sim
	var ours=ours_of(sim)
	ok("против «сложного» всё как раньше",Live.of(sim).is_empty() and ours.size()==1 and ours[0].level=="hard" and Rules.profile=="" and world.map_name==chosen and shell.facing=="",
		"%s %s %s"%[Rules.profile,world.map_name,ours.map(func(b): return b.level)])
	await until(func(): return sim.clock>8.,60.)
	ok("партия против «сложного» идёт",sim.clock>8.,"%.1f"%sim.clock)
	shell.open_menu()
	await frames(3)

func leave_part():
	var came:bool=await start("Opus")
	ok("выход: партия с ботом началась",came)
	if not came: return
	var sim=shell.session.sim
	var procs=Live.of(sim).map(func(b): return b.pid)
	await until(func(): return sim.clock>5.,60.)
	ok("выход: процесс бота идёт",procs.size()==1 and procs[0]>0 and OS.is_process_running(procs[0]),str(procs))
	shell.screens.open("pause")
	shell.screens.act("menu")
	shell.screens.act("yes")
	await frames(5)
	OS.delay_msec(500)
	ok("выход в меню посреди партии: процессов нет",shell.session==null and gone(procs),str(procs))
	var chosen:String=shell.lobby.maps[shell.lobby.map].id
	came=await start("")
	ok("следующая партия против «сложного» началась",came)
	if not came: return
	sim=shell.session.sim
	var ours=ours_of(sim)
	ok("против «сложного» всё как раньше: наш бот, обычные правила, своя карта",Live.of(sim).is_empty() and ours.size()==1 and ours[0].level=="hard" and Rules.profile=="" and world.map_name==chosen and shell.facing=="" and Paint.own.is_empty(),
		"%s %s %s"%[Rules.profile,world.map_name,ours.map(func(b): return b.level)])
	await until(func(): return sim.clock>10.,60.)
	ok("партия против «сложного» идёт",sim.clock>10.,"%.1f"%sim.clock)
