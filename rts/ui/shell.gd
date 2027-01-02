extends Node
# The game around the matches: the menu over the living map, a match with its interface and fog, pause, the result.
const Paint=preload("res://rts/paint.gd")
const Live=preload("res://rts/tournament/live.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Minds=preload("res://rts/ui/minds.gd")
const Economy=preload("res://rts/economy.gd")
const Session=preload("res://rts/session.gd")
const Hud=preload("res://rts/ui/hud.gd")
const Sight=preload("res://rts/ui/sight.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Screens=preload("res://rts/ui/screens.gd")
const Options=preload("res://rts/ui/options.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Hangar=preload("res://rts/ui/menu/hangar.gd")
const Profile=preload("res://rts/ui/profile.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Recorder=preload("res://rts/replay/recorder.gd")
const Tape=preload("res://rts/replay/tape.gd")
const Replay=preload("res://rts/replay/viewer.gd")
var replay=null                   # the screen of a replay while one is watched (brief 413)
const Look=preload("res://rts/ui/skin.gd")
const Glass=preload("res://rts/ui/glass.gd")
const HouseBars=preload("res://rts/ui/house_bars.gd")
const SAMPLE=5.                   # seconds between two points of the charts
signal leaving
signal graphics(options)          # quality, shadows, render, fps, vsync were touched
var world
var play=false                    # the owner's screen: window mode and the mouse may be touched
var options=Options.new()
var choice={"mode":"duel","faction":"green","level":"medium"}
var seats=[]                      # the sides of the running match, as sim.sides got them
var order=[]                      # their numbers as the result page lists them: the player, its allies, the rest
var lobby=Lobby.new()
var scene=null                    # the hangar behind the menu, rts/ui/menu/hangar.gd
var profile=Profile.new()         # what the player has earned
var lost_buildings=0
var dev=null                      # the developer's window of the test build, rts/dev; none without that folder
var outsiders={}                  # {"bots":{team: entrant},"colours":{team: Color}}: bots of the tournament for the next match (brief 423)
var facing:=""                    # the participant the player himself plays against in this match, "" with any other rival (463)
var cheated=false                 # that window changed the game: the match does not count
var building=false
var history={}
var best=null
var next_sample=0.
var kind="duel"                   # what Session.start gets
var session
var hud
var sight
var screens=Screens.new()
const Tutor=preload("res://rts/tutorial/tutor.gd")
var tutor=null                    # the training that runs over the match, rts/tutorial
var lesson=-1                     # which lesson the next match is for; below zero: a usual match
var usual=null                    # the lobby of the player, put aside while the training has its own
var over_in=-1.
var time=0.
var blind=ColorRect.new()          # the dark ground of the loading page
var living=preload("res://rts/ui/menu/living.gd").new(true)     # the numeral on the loading page
var four=ColorRect.new()
var painter=preload("res://rts/ui/graphics.gd").new(self)

func start(stage,on_owner_screen:=false):
	world=stage
	play=on_owner_screen
	if play:
		options.load_file()
		profile.load_file()
		if Options.Build.friend() or DisplayServer.get_name()!="headless": sync_recording()
		if options.novice() and profile.matches==0: go_easy()
	options.saving=play
	profile.saving=play
	lobby.set_faction(0,options.faction)
	var layer=CanvasLayer.new()
	layer.layer=8
	add_child(layer)
	screens.shell=self
	blind.set_anchors_preset(Control.PRESET_FULL_RECT)
	blind.mouse_filter=Control.MOUSE_FILTER_IGNORE
	blind.material=ShaderMaterial.new()
	blind.material.shader=preload("res://rts/ui/blind.gdshader")
	blind.hide()
	layer.add_child(blind)
	four.material=living.material
	four.mouse_filter=Control.MOUSE_FILTER_IGNORE
	four.hide()
	layer.add_child(four)
	layer.add_child(screens)
	var music=preload("res://rts/sound/music.gd").new()
	music.shell=self
	add_child(music)
	apply()
	open_menu()
	# the window of the developer: its folder is not in the build for a friend
	if not Options.Build.friend() and ResourceLoader.exists("res://rts/dev/dev.gd"):
		dev=load("res://rts/dev/dev.gd").new()
		add_child(dev)
		dev.start(self)

func sync_recording():
	if not play: return
	var journal=preload("res://rts/journal.gd")
	if options.recording:
		if journal.live==null: journal.begin(get_tree(),self)
	elif journal.live!=null:
		var active=journal.live
		active.close()
		active.queue_free()

# The very first match opens against the easy bot.
func go_easy():
	lobby.level="easy"
	lobby.preset("1x1")

# ---------- menu ----------
func open_menu():
	close_match()
	to_usual()
	chosen()
	if scene==null:
		scene=Hangar.new()
		add_child(scene)
		scene.start(self)
		graphics.emit(options)
	screens.open("menu")
	# the very first start: whether to show how it is played
	if play and not profile.asked and profile.matches==0 and profile.lessons.is_empty():
		screens.open("first")
		free_mouse(true)
		return
	# after an update the news open by themselves, once: the profile remembers what has been seen
	if play and screens.PageNews.waiting(self): screens.act("news")
	free_mouse(true)
# The lobby changed: the interface wears the colours of the player.
func chosen():
	choice.faction=lobby.mine()
	choice.level=lobby.playing()[1].who if lobby.playing().size()>1 else "medium"
	Look.dress(lobby.seats.map(func(s): return s.faction),0)

# ---------- the training ----------
# A usual match on the small map by day; its rival is silent till the lessons call him. The player's own lobby waits aside.
func teach(n:=0):
	lesson=n
	profile.asked=true
	profile.save()
	if usual==null: usual=lobby
	lobby=Lobby.new()
	lobby.level="easy"
	lobby.set_faction(0,usual.mine())
	lobby.preset("1x1")
	lobby.choose("duel")
	lobby.hours="day"
	chosen()
	await begin()
func to_usual():
	lesson=-1
	if usual==null: return
	lobby=usual
	usual=null
	chosen()
func play_easy():
	to_usual()
	go_easy()
	chosen()
	begin()

func close_match():
	if session==null: return
	finish_tape()
	# it may be its own button that closes the match
	if tutor: tutor.leave()
	tutor=null
	if sight: sight.finish()
	hud.queue_free()
	session.finish()
	session=null
	hud=null
	sight=null
	over_in=-1.
	Paint.clear()

# ---------- replays ----------
# The owner's own matches are written by themselves, the last twenty stay. Off with "Записывать мои партии".
func start_tape():
	if not play or lesson>=0 or not options.recording or session.sim.has_meta("tape"): return
	var bots:Array=Live.of(session.sim)
	var levels:=range(seats.size()).map(func(n): return "ты" if n==session.sim.player else str(seats[n].level))
	for bot in bots: levels[bot.team]=bot.bot.title
	var to:String=Tape.DIR+"/"+Tape.AUTO+Recorder.stamp()+".r4e"
	if not Recorder.attach(session.sim,to,"ты",levels): return
	preload("res://rts/replay/log.gd").attach(session.sim,to,"ты",levels)
	if bots: Live.record(session.sim,to)
	Tape.prune()
func finish_tape():
	if session and session.sim.has_meta("tape"): session.sim.get_meta("tape").finish()
	if session and session.sim.has_meta("journal"): session.sim.get_meta("journal").finish()
func watch_replay(film):
	if replay!=null or building: return
	replay=Replay.new()
	replay.closed.connect(func():
		replay=null
		open_menu()
		screens.act("replays"))
	replay.run(self,film)

# ---------- a match ----------
func begin():
	close_match()
	cheated=false
	if scene:
		scene.finish()
		scene=null
	if building: return
	if lobby.is_random() and not await draw_lots(): return
	# the chosen rules, before anything of the match reads them; the training always plays by the usual ones
	# a match with a bot of the tournament is played by the rules of the tournament: the bot was written for them
	var outside:Dictionary=outsiders if lesson<0 else {}
	outsiders={}
	# the bot of the tournament chosen in the lobby as the rival of the player: asked anew every time, "one more match" too
	if outside.is_empty() and lesson<0 and lobby.rival()!="":
		outside=lobby.challenge()
		if outside.is_empty(): return
	facing=str(outside.bots.values()[0].name) if outside.get("play",false) else ""
	RulesMode.use(Entrants.profile() if outside else (str(options.rules) if lesson<0 else ""),Entrants.OVERLAY if outside else "")
	if outside: Economy.lifted=0
	var config=lobby.config()
	seats=lobby.sides()
	if outside.has("places"): for i in seats.size(): seats[i].faction=outside.places[i]
	world.crew=seats.map(func(q): return q.faction)
	if outside: Entrants.dress(outside.bots,world.crew,outside.colours)      # before a single machine is painted
	# the light is chosen before the land is shown: its programs are built behind the curtain
	if world.cam.get_parent()==null:
		world.setup()
		graphics.emit(options)
	# the first match of a run: the land is put up only now, behind its curtain; the menu did not wait for it
	if world.map==null or world.map_name!=config.map:
		building=true
		if screens.page!="loading": await curtain(config.map)
		if world.map==null:
			world.map_name=config.map
			await world.build()
		else: await world.change(config.map)
		world.report=Callable()
	# behind the loading page the match is put together a piece a frame and stands still until it is whole
	var slow:bool=screens.page=="loading"
	building=slow
	# where the referee of the tournament puts the sides, and the hours of the rules, whatever the lobby says
	if outside: Entrants.arena_sides(seats,world.map.data)
	session=Session.new()
	if slow: session.process_mode=Node.PROCESS_MODE_DISABLED
	session.day_mode="" if outside else lobby.hours
	add_child(session)
	session.start(world,kind,0,seats.duplicate(true))
	session.sim.observer_notice=func(team): return Look.TITLES[seats[team].faction]+" потеряли штаб" if onlooker() else ""
	session.text.get_parent().visible=false        # the stand-in line of text
	session.controls.quit_on_menu=false
	session.sim.set_meta("level",choice.level)
	if slow: await piece(world.PACE.fog,"Поднимаю туман")
	sight=Sight.new()
	add_child(sight)
	if slow:
		sight.process_mode=Node.PROCESS_MODE_DISABLED
		var parts=sight.pieces(world,session.sim)
		for i in parts.size():
			parts[i].call()
			await piece(lerpf(world.PACE.fog,world.PACE.bots,(i+1.)/parts.size()),"Поднимаю туман")
		sight.process_mode=Node.PROCESS_MODE_INHERIT
	else: sight.start(world,session.sim)
	if slow: await piece(world.PACE.bots,"Бужу соперников")
	# every other side is the computer's
	randomize()
	for team in session.sim.bases.size():
		if lesson<0 and team!=session.sim.player and session.sim.bases[team]!=null and not (outside and outside.bots.has(team)): Bot.join(session.sim,team,str(seats[team].level),randi())
	if outside:
		for team in outside.bots:
			var driver=Live.join(session.sim,team,outside.bots[team])
			driver.patient=facing==""      # a player is never made to wait for a bot
		Live.begin(session.sim)
		Minds.over_match(session,self,facing!="")
	start_tape()
	if slow: await piece(world.PACE.hud,"Включаю приборы")
	hud=Hud.new()
	hud.guide=lesson<0 and options.goals and options.novice() and kind=="duel"
	hud.goals.closed.connect(func():
		options.goals=false
		options.save()
		hud.guide=false
		hud.refresh())
	add_child(hud)
	hud.start(session,sight.view)
	hud.podium.ready_picture.connect(screens.queue_redraw)
	session.marks.houses.portrait=hud.portrait
	var me=session.selection.team
	order=range(session.sim.sides.size())
	order.sort_custom(func(a,b): return rank(a,me)<rank(b,me))
	history={"time":[],"income":[],"army":[],"mined":[]}
	for i in order.size():
		for k in ["income","army","mined"]: history[k].append([])
	next_sample=0.
	best=null
	lost_buildings=0
	session.sim.unit_gone.connect(func(u):
		if u.kind=="tank": remember(u,false)
		elif u.building() and session and u.team==session.selection.team: lost_buildings+=1)
	session.sim.over.connect(func(_w): over_in=2.)
	building=false
	if lesson>=0:
		tutor=Tutor.new()
		add_child(tutor)
		tutor.start(self,lesson)
	session.process_mode=Node.PROCESS_MODE_INHERIT
	if not slow:
		screens.open("")
		apply()
		free_mouse(false)
		return
	apply()
	free_mouse(false)
	await uncover()

# A random map: the loading page is up while the generator works, then the lobby holds the new map as any other.
func draw_lots()->bool:
	building=true
	await curtain(Lobby.RandomMap.ID)
	var job=Lobby.RandomMap.new(lobby.playing().size(),lobby.preset_now())
	var t=Time.get_ticks_msec()
	while not job.ready():
		if screens.page=="loading": world.report.call(.13*(1.-exp((t-Time.get_ticks_msec())/9000.)),"Собираю карту из кусочков")
		await get_tree().process_frame
	building=false
	if job.id=="":
		four.hide()
		blind.hide()
		world.report=Callable()
		open_menu()
		return false
	lobby.choose(job.id)
	if screens.page=="loading": screens.loading.seats=lobby.seating()
	return true

# The loading page over everything while the world puts the map up and tells how far it is.
func curtain(title:String):
	if DisplayServer.get_name()=="headless":
		screens.open("")
		return
	screens.loading={"part":0.,"text":"Читаю карту","tip":screens.PageLoading.tips().pick_random(),"first":title==Lobby.RandomMap.ID or not world.stored(title),"seats":lobby.seating()}
	blind.material.set_shader_parameter("coat",Look.own())
	blind.material.set_shader_parameter("tint",1.)
	blind.modulate.a=1.
	blind.show()
	four.modulate.a=1.
	awake=0.
	kindle(0.)
	four.show()
	screens.open("loading")
	screens.settle()
	world.report=func(part:float,text:String):
		screens.loading.part=maxf(screens.loading.part,part)
		screens.loading.text=text
		screens.queue_redraw()
	for i in 2: await RenderingServer.frame_post_draw
# The bar wakes the elements one after another: water, leaf, sun, flame.
var awake=0.
func kindle(dt:float):
	awake=maxf(awake,lerpf(awake,screens.loading.part,1.-exp(-dt*6.)) if dt>0. else awake)
	if screens.loading.part>=1.: awake=lerpf(awake,1.,.35)
	var lit=Vector4.ZERO
	for i in 4: lit[i]=smoothstep(i*.25+.02,i*.25+.24,awake)
	living.material.set_shader_parameter("lit",lit)
	living.step(minf(dt,.1),options.motion)
	var r=screens.PageLoading.numeral(screens)
	four.position=r.position*screens.k()
	four.size=r.size*screens.k()
func piece(part:float,text:String):
	screens.loading.part=part
	screens.loading.text=text
	screens.queue_redraw()
	await RenderingServer.frame_post_draw
# The match stands and is drawn: the bar gets to its end and the page melts.
func uncover():
	screens.loading.part=1.
	screens.loading.text="Готово"
	screens.queue_redraw()
	for i in 3: await RenderingServer.frame_post_draw
	if options.motion:
		var w=create_tween().set_parallel()
		w.tween_property(blind,"modulate:a",0.,.35).set_delay(.2)
		w.tween_property(screens,"modulate:a",0.,.35).set_delay(.2)
		w.tween_property(four,"modulate:a",0.,.35).set_delay(.2)
		await w.finished
	blind.hide()
	four.hide()
	if screens.page=="loading": screens.open("")

func rank(team:int,me:int)->int:
	return team if team==me else (100+team if not session.sim.hostile(me,team) else 200+team)
# "Ты", "Союзник", "Зелёные": how a side is called on the screen.
func title(team:int)->String:
	var sim=session.sim
	if onlooker(): return Look.TITLES[sim.sides[team].faction]
	if team==session.selection.team: return "Ты"
	if not sim.hostile(team,session.selection.team): return "Союзник"
	if facing!="" and Live.of(sim).any(func(b): return b.team==team): return facing
	return Look.TITLES[sim.sides[team].faction] if sim.sides.size()>2 else "Бот"

func clock()->float: return session.sim.clock if session else 0.
func resume():
	if session.controls.paused: session.controls.command("menu")
	screens.open("")
	hud.visible=true
	free_mouse(false)
func surrender(): finish(false,"Ты сдался")

func finish(won:bool,text:String):
	over_in=-1.
	# a lesson is no match: nothing is counted, the commander has the last word
	if tutor:
		tutor.ended(won)
		return
	session.sim.paused=true
	finish_tape()
	sample()
	for u in session.sim.units_of(session.selection.team): if u.kind=="tank": remember(u,true)
	var rows=preload("res://rts/ui/economy_feed.gd").rows(session.sim,order)
	var columns=order.map(func(n): return {"team":n,"name":title(n),"winner":session.sim.won(n)})
	screens.result={"won":won,"text":text,"time":clock(),"rows":rows,"history":history,"best":best,"sides":columns}
	screens.result.trophies=[]
	screens.result.watched=onlooker()
	# a match touched from the window of the developer goes into no count
	if cheated: screens.result.text+=" · партия не в зачёт"
	else:
		options.goals=false
		options.last="%s, %d:%02d"%["победа" if won else "поражение",int(clock())/60,int(clock())%60]
		options.save()
		screens.result.trophies=profile.record(deed(won)).map(func(t): return Profile.title(t))
	hud.visible=false
	screens.open("result")
	free_mouse(true)

# What the match was, for the trophies.
func deed(won:bool)->Dictionary:
	var sim=session.sim
	var me=session.selection.team
	var foes=range(sim.sides.size()).filter(func(n): return sim.hostile(me,n))
	var light=sim.get("daylight")
	return {"won":won,"faction":sim.sides[me].faction,"levels":foes.map(func(n): return str(seats[n].get("level","")) if n<seats.size() else ""),
		"rivals":foes.size(),"mates":sim.sides.size()-foes.size()-1,"night":light!=null and light<.25,"lost_buildings":lost_buildings,"killed":int(sim.works.stats[me].killed)}

# ---------- what the page after the match shows ----------
func remember(u,alive_:bool):
	if u.team!=session.selection.team or u.xp<=0. or (best!=null and best.xp>=u.xp): return
	best={"hull":u.body.hull_type,"gun":u.body.turret_type,"hull_mod":u.body.hull_mod,"gun_mod":u.body.turret_mod,"xp":u.xp,"alive":alive_}
func portrait(q:Dictionary): return hud.portrait(q.hull,q.gun,q.hull_mod,q.gun_mod,Look.me) if hud else null
# Raw material a minute over the last half a minute, and the tanks that stand.
func sample():
	var sim=session.sim
	history.time.append(sim.clock)
	for i in order.size():
		var team=order[i]
		var mined=float(sim.purses[team].mined) if team<sim.purses.size() else 0.
		history.mined[i].append(mined)
		var from=maxi(0,history.time.size()-1-int(30./SAMPLE))
		var span=sim.clock-history.time[from]
		history.income[i].append((mined-history.mined[i][from])/span*60. if span>1. else 0.)
		history.army[i].append(sim.units_of(team).filter(func(u): return u.kind=="tank").size())

func leave():
	finish_tape()
	if session: session.close_bots()      # no process of a bot is left behind
	if scene: scene.finish()
	scene=null
	leaving.emit()

# ---------- settings ----------
func apply():
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.0001,options.volume)))
	preload("res://rts/sound/bank.gd").volumes(options.effects,options.interface,options.music)
	screens.motion=options.motion
	if Glass.simple==options.glass:
		Glass.simple=not options.glass
		screens.queue_redraw()
		if hud: for p in hud.panes: p.queue_redraw()
	if scene: scene.play(options.film)
	graphics.emit(options)
	HouseBars.mode=options.house_bars
	HouseBars.zoom=options.zoom
	if session:
		hud.motion=options.motion
		session.cam.book.speed=options.scroll
		if hud.zoom!=options.zoom:
			hud.zoom=options.zoom
			hud.layout()
	if play and DisplayServer.get_name()!="headless":
		var want=DisplayServer.WINDOW_MODE_FULLSCREEN if options.full else DisplayServer.WINDOW_MODE_MAXIMIZED
		if DisplayServer.window_get_mode()!=want:
			get_window().borderless=options.full
			DisplayServer.window_set_mode(want)
	options.save()

func free_mouse(on:bool): if play and DisplayServer.get_name()!="headless": Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CONFINED

func _process(dt):
	time+=dt
	if four.visible: kindle(dt)
	if session==null or building:
		return
	if session.controls.paused and screens.page=="":
		hud.visible=false
		screens.open("pause")
		free_mouse(true)
	if session.sim.clock>=next_sample and not session.sim.paused:
		next_sample+=SAMPLE
		sample()
	# the whole alliance of the player is out: the others may fight on, the player's match is over
	# who only watches has no side to lose: he sees it out to the common end (sim.over)
	if over_in<0. and not session.sim.paused and not onlooker() and not (tutor and tutor.over) and session.sim.defeated(session.selection.team): over_in=2.
	if over_in>0.:
		over_in-=dt
		if over_in<=0.:
			var won=session.sim.won(session.selection.team)
			finish(won,ending(won))

# Watching from no side, by the window of the developer.
func onlooker()->bool: return dev!=null and dev.observer
# What decided it, in a line.
func ending(won:bool)->String:
	var sim=session.sim
	var me=session.selection.team
	if onlooker() and sim.winner>=0: return "Победили: "+" и ".join(sim.allies(sim.winner).map(func(n): return Look.TITLES[sim.sides[n].faction]))
	if sim.sides.size()==2: return "Штаб противника разрушен" if won else "Твой штаб разрушен"
	if won: return "Победили: "+" и ".join(sim.allies(me).map(func(n): return Look.TITLES[sim.sides[n].faction]))
	if sim.winner>=0: return "Победили: "+" и ".join(sim.allies(sim.winner).map(func(n): return Look.TITLES[sim.sides[n].faction]))
	return "Штабы твоей команды разрушены" if sim.allies(me).size()>1 else "Твой штаб разрушен"
