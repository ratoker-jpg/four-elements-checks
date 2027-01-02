extends SceneTree
# Headless check of the bots of the tournament in the game (brief 423):
#   python rts/tests/bots_fixtures.py D:\Temp\rts\423\fx
#   godot --headless --path . --script rts/tests/bots_test.gd -- D:/Temp/rts/423/fx [part: list, versus, live, hard, fail, quick]
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Live=preload("res://rts/tournament/live.gd")
const Paint=preload("res://rts/paint.gd")
const Look=preload("res://rts/ui/skin.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Minds=preload("res://rts/replay/minds.gd")
var world
var shell
var dev
var passed=0
var failed=0
var root_:=""

func _initialize():
	create_timer(280.,true,false,true).timeout.connect(func():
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
func ours_of(sim)->Array: return sim.parts.filter(func(x): return x.get_script()==Bot)
func panel_rows()->String:
	return str(dev.rows())
func cards()->Array:
	var layer=shell.session.get_children().filter(func(n): return n is CanvasLayer and "cards" in n)
	return layer[0].cards.call() if layer else []
func pids()->Array: return Live.of(shell.session.sim).map(func(b): return b.pid)
func gone(list:Array)->bool: return list.all(func(p): return p<=0 or not OS.is_process_running(p))
func want(a:String,b:String):
	dev.levels[0]=a
	dev.levels[1]=b
func begin():
	dev.confirm_bots_until=0
	await dev.bot_match()
	await until(func(): return not shell.building and shell.session!=null,90.)
	await frames(3)

func go():
	var args=OS.get_cmdline_user_args()
	root_=args[0]
	var part:String=args[1] if args.size()>1 else "all"
	OS.set_environment("RTS_ENTRANTS",root_.path_join("game/rts/tournament/entrants"))
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	await frames(5)
	dev=shell.dev
	dev.read_entrants()
	dev.tab="bots"
	if part in ["all","list"]: list_part()
	if part in ["all","versus"]: await versus_part()
	if part in ["all","live"]: await live_part()
	if part in ["all","hard"]: await hard_part()
	if part in ["all","fail"]: await fail_part()
	if part in ["all","quick"]: await quick_part()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)

func list_part():
	var titles=Entrants.list().map(func(q): return q.title)
	ok("список: имена и раунды",titles==["Astra, версия 1","Opus, версия 1","Opus, версия 3, финальная","Sonnet, версия 1","Sonnet, версия 2"],str(titles))
	ok("список: эмблемы читаются",Entrants.list().all(func(q): return q.emblem!=null))
	ok("старые правила помечены только у старой версии",Entrants.list().map(func(q): return q.old)==[false,true,false,false,false],str(Entrants.list().map(func(q): return q.old)))
	ok("кнопка «один против другого»: последние версии двоих",dev.rivals().map(func(q): return q.id)==["bot:Astra/1","bot:Opus/3"] and panel_rows().contains("\"versus\"") and panel_rows().contains("Турнир: Astra 1 против Opus 3"),str(dev.rivals().map(func(q): return q.id)))
	want("bot:Opus/1","hard")
	ok("в списке у старой версии: «старые правила», у кнопки выбора карты нет",panel_rows().contains("версия 1, старые правила") and not panel_rows().contains("\"map\"") and panel_rows().contains("правила турнирные"))
	want("medium","medium")
	ok("без ботов участников карта и правила выбираются, как прежде",panel_rows().contains("\"map\"") and panel_rows().contains("\"rules\""))
	ok("Python найден",Entrants.python()!="",Entrants.python())
	want("medium","medium")
	var seen=[]
	for i in 7:
		dev.turn_who(0,1)
		seen.append(dev.levels[0])
	ok("стрелки «кто»: свои уровни, потом участники",seen==["hard","bot:Astra/1","bot:Opus/3","bot:Sonnet/2","easy","medium","hard"],str(seen))
	want("bot:Opus/3","hard")
	dev.turn_version(0,1)
	var one:String=dev.levels[0]
	dev.turn_version(0,1)
	ok("стрелки «версия»",one=="bot:Opus/1" and dev.levels[0]=="bot:Opus/3",one)
	want("bot:Opus/1","bot:Opus/3")
	var plan:Dictionary=dev.planned(2)
	ok("Opus 1 против Opus 3: разные места и цвета",plan.places[0]!=plan.places[1] and not Entrants.alike(plan.colours[0],plan.colours[1]),"%s %s"%[plan.places,plan.colours])
	want("bot:Astra/1","hard")
	ok("в окне строки бота",panel_rows().contains("\"bot\", \"Astra\"") and panel_rows().contains("версия 1"))
	dev.map_id="four"
	dev.bot_mode="ffa"
	ok("на четверых пункта нет",dev.level_of_seat(0)=="medium" and panel_rows().contains("только один на один"),panel_rows().left(200))
	dev.map_id="duel"
	var old:=OS.get_environment("RTS_PYTHON")
	OS.set_environment("RTS_PYTHON","D:/no/python.exe")
	Entrants.looked=false
	Entrants.found_python=""
	ok("нет Python: пункт серый с объяснением",dev.no_python() and panel_rows().contains(Entrants.NO_PYTHON))
	OS.set_environment("RTS_PYTHON",old)
	Entrants.looked=false

# The one button: two clicks from F3 to a match of the latest versions.
func versus_part():
	dev.map_id="duel"
	want("medium","medium")
	dev.confirm_bots_until=0
	dev.act("versus")
	await until(func(): return not shell.building and shell.session!=null,90.)
	await frames(3)
	var sim=shell.session.sim if shell.session else null
	var bots=Live.of(sim) if sim else []
	ok("кнопка: партия двух последних версий на «Плато»",bots.map(func(b): return b.bot.id)==["bot:Astra/1","bot:Opus/3"] and world.map_name=="bases",str(bots.map(func(b): return b.bot.id)))
	var procs=pids() if sim else []
	shell.close_match()
	await frames(5)
	OS.delay_msec(300)
	ok("кнопка: после выхода процессов нет",procs.size()==2 and gone(procs),str(procs))

func live_part():
	want("bot:Opus/3","bot:Astra/1")
	dev.map_id="duel"
	await begin()
	var s=shell.session
	var sim=s.sim
	var bots=Live.of(sim)
	ok("живая: оба за замком, наших ботов нет",bots.size()==2 and ours_of(sim).is_empty(),"%d %d"%[bots.size(),ours_of(sim).size()])
	var procs=pids()
	ok("живая: процессы запущены",procs.size()==2 and procs.all(func(p): return p>0 and OS.is_process_running(p)),str(procs))
	var slow:=0.
	var last=Time.get_ticks_usec()
	var till=Time.get_ticks_msec()+60000
	while sim.clock<12. and Time.get_ticks_msec()<till:
		await process_frame
		var now=Time.get_ticks_usec()
		slow=maxf(slow,(now-last)/1e6)
		last=now
	ok("живая: партия идёт, ответы принимаются",sim.clock>=12. and bots.all(func(b): return b.turns>=8 and b.accepted>0 and b.errors==0 and b.dead==""),
		"t=%.1f ходы %s приказы %s ошибки %s %s"%[sim.clock,bots.map(func(b): return b.turns),bots.map(func(b): return b.accepted),bots.map(func(b): return b.errors),bots.map(func(b): return b.error)])
	ok("живая: кадр не ждёт бота",slow<.5,"самый долгий кадр %.3f с, ответ %.3f с"%[slow,bots[0].latency])
	ok("правила и карта турнира",preload("res://rts/rules.gd").profile=="s" and world.map_name=="bases" and not sim.traits.book().on,"%s %s"%[preload("res://rts/rules.gd").profile,world.map_name])
	ok("мысли скрыты, пока не попросишь",cards().is_empty() and not shell.options.minds)
	var layer=shell.session.get_children().filter(func(n): return n is CanvasLayer and "cards" in n)[0]
	layer.toggle.call()
	# the board of who leads (424): over the match, under its plates, the same numbers the match has
	var tally=dev.tally
	await frames(3)
	tally.count()
	var rows:Array=tally.score.data.rows
	ok("табло живой партии: имена, танки и деньги как в партии",tally.visible and rows.size()==2 and rows[0].name=="Opus, версия 3, финальная" and range(2).all(func(n): return rows[n].tanks==sim.units_of(n).filter(func(u): return u.combat()).size() and rows[n].minerals==int(sim.purses[n].minerals) and rows[n].army>=rows[n].tanks*60),str(rows.map(func(q): return [q.name,q.tanks,q.army,q.minerals])))
	ok("табло живой партии: карточки мыслей под ним",layer.top.call()>=tally.top()+tally.score.units.y)
	dev.act("board")
	await frames(2)
	ok("табло живой партии: убирается кнопкой",not tally.visible)
	dev.act("board")
	var c=cards()
	ok("карточки: имя фракции, мысль, планы",c.size()==2 and c[0].title=="Опус" and c[1].title=="Астра" and c[0].think.get("plans",[]).size()==4,str(c.map(func(q): return q.title)))
	ok("передумал отмечено",c[0].fresh and c[0].changed!="" ,c[0].changed)
	ok("имя и цвет фракции в подписях",Look.TITLES[sim.sides[0].faction]=="Опус" and Paint.own.size()==2 and sim.ink(0).h<.12,"%s %s"%[sim.sides[0].faction,sim.ink(0)])
	ok("эмблемы на миникарте и штабе",preload("res://rts/ui/minds.gd").signs(sim).size()==2)
	var tank=sim.units_of(0).filter(func(u): return u.combat())[0]
	var mesh=tank.body.turret.find_children("*","MeshInstance3D",true,false)
	var paint_=mesh[0].material_override if mesh else null
	ok("танк покрашен своим цветом",paint_ is ShaderMaterial and paint_.get_shader_parameter("team") is Color and absf(paint_.get_shader_parameter("team").h-Color("e8641e").h)<.03,str(paint_.get_shader_parameter("team") if paint_ is ShaderMaterial else paint_))
	dev.act("freeze")
	await frames(3)
	var at=sim.clock
	var turns=bots[0].turns
	await until(func(): return false,.7)
	ok("пауза: партия и ходы стоят",sim.clock==at and bots[0].turns<=turns+1,"%.2f %.2f"%[at,sim.clock])
	dev.act("freeze")
	dev.act("speed:6")
	var from=sim.clock
	await until(func(): return sim.clock>from+30.,40.)
	ok("×8: идёт, ходы не пропущены",sim.clock>from+30. and bots.all(func(b): return b.dead=="" and b.turns>sim.clock*.9-3.),"t=%.1f ходы %s, придержка ×%.1f"%[sim.clock,bots.map(func(b): return b.turns),bots[0].slow_to])
	# a slow reply: the match is held at the next turn and goes on after it
	dev.act("speed:3")
	var tape=sim.get_meta("tape") if sim.has_meta("tape") else null
	ok("живая партия без окна не пишется",tape==null)
	shell.close_match()
	await frames(5)
	OS.delay_msec(300)
	ok("выход из партии: процессов нет",gone(procs),str(procs))
	ok("после партии цвета и имена прежние",Paint.own.is_empty() and Look.TITLES.green=="Зелёные")

func hard_part():
	for pair in [["bot:Opus/1","hard",0],["hard","bot:Opus/1",1]]:
		want(pair[0],pair[1])
		await begin()
		var sim=shell.session.sim
		var bots=Live.of(sim)
		var procs=pids()
		dev.act("speed:5")
		await until(func(): return sim.clock>25.,60.)
		var ours=ours_of(sim)
		ok("против «сложного», бот на месте %d"%pair[2],bots.size()==1 and bots[0].team==pair[2] and ours.size()==1 and ours[0].team==1-pair[2] and ours[0].level=="hard" and bots[0].accepted>0 and bots[0].errors==0,
			"t=%.0f %d/%d приказов %d %s"%[sim.clock,bots.size(),ours.size(),bots[0].accepted if bots else 0,bots[0].error if bots else ""])
		ok("за сторону бота сесть нельзя (место %d)"%pair[2],dev.seat_keys()[pair[2]][5]==true and dev.seat_keys()[1-pair[2]][5]==false)
		shell.close_match()
		await frames(3)
		OS.delay_msec(300)
		ok("процессов нет (место %d)"%pair[2],gone(procs))

func fail_part():
	want("bot:Sonnet/1","bot:Sonnet/2")
	await begin()
	var sim=shell.session.sim
	var bots=Live.of(sim)
	var procs=pids()
	await until(func(): return sim.clock>6. and bots[1].error!="" and bots[0].error!="",60.)
	shell.options.minds=true
	var c=cards()
	ok("не разбирается: надпись",c[1].trouble.contains("ошибка в тексте бота"),c[1].trouble)
	ok("завис или тратит весь счёт: надпись",c[0].trouble!="",c[0].trouble)
	ok("игра жива, стороны стоят",sim.clock>6. and sim.winner<0 and bots.all(func(b): return b.accepted==0))
	procs.append_array(pids())
	OS.kill(bots[0].pid)
	await until(func(): return bots[0].dead!="",15.)
	var t=sim.clock
	await until(func(): return sim.clock>t+3.,20.)
	ok("убитый посредник: понятно сказано, партия идёт",bots[0].dead!="" and cards()[0].trouble.contains("Сторона стоит") and sim.clock>t+3.,cards()[0].trouble)
	shell.leave()
	await frames(3)
	OS.delay_msec(300)
	ok("выход из игры: процессов нет",gone(procs),str(procs))

func quick_part():
	shell.close_match()
	shell.open_menu()
	await frames(5)
	want("bot:Opus/3","bot:Astra/1")
	var job:Dictionary=dev.quick_job()
	ok("задание счёта: боты, правила и карта турнира",job.bots.size()==2 and job.rules=="s" and job.map=="bases" and job.day=="" and job.limit==5400.,"%s %s %s %s"%[job.bots,job.rules,job.map,job.limit])
	job.limit=150.
	ok("быстрый счёт запущен",dev.quick.start(job))
	await until(func(): return dev.quick.state!="running",200.)
	# in the menu with nothing on the screen the replay opens by itself and the state is cleared
	var counted:bool=dev.quick.result.get("state")=="done"
	ok("быстрый счёт кончился",counted,dev.quick.state+" "+dev.quick.message)
	if not counted: return
	var q:Dictionary=dev.quick.result
	ok("оба бота играли",q.bots.size()==2 and q.bots.all(func(b): return b.turns>100 and b.accepted>0 and b.errors==0 and b.dead==""),str(q.bots))
	var path:String=dev.quick.replay
	var m:=Minds.read(path)
	ok("мысли рядом с повтором",not m.is_empty() and m.lines.size()>5,str(m.get("lines",[]).size()))
	var journal:=FileAccess.get_file_as_string(preload("res://rts/replay/log.gd").beside(path))
	ok("мысли в журнале партии, с планами",journal.count("| мысль |")>5 and journal.contains("четвёртый план -> в журнал"),str(journal.count("| мысль |")))
	if shell.replay==null: dev.quick_open()
	await until(func(): return shell.replay!=null and shell.replay.deck!=null and not shell.building and shell.replay.thinking!=null,90.)
	var v=shell.replay
	if v==null or v.thinking==null:
		ok("повтор открылся с карточками",false)
		return
	v.deck.playing=false
	v.deck.seek(5000.)
	await frames(3)
	var early:Array=v.cards_now()
	v.deck.seek(100000.)
	await frames(3)
	var late:Array=v.cards_now()
	ok("повтор: мысли на своём времени",early.size()==2 and late.size()==2 and not early[0].think.is_empty() and early[0].changed=="" and late[0].changed!="","%s | %s"%[early[0].changed if early else "?",late[0].changed if late else "?"])
	ok("повтор: имена и цвета",late[0].title=="Опус" and Look.TITLES[v.film.head.sides[1].faction]=="Астра" and v.film.head.sides[0].who=="Opus, версия 3, финальная",str(v.film.head.sides.map(func(x): return x.who)))
	v.close()
	await frames(5)
	ok("после повтора всё прежнее",Paint.own.is_empty() and preload("res://rts/rules.gd").profile=="")
	for f in [path,preload("res://rts/replay/log.gd").beside(path),Minds.beside(path)]: DirAccess.remove_absolute(f)
