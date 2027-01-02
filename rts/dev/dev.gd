extends Node
# The window of the developer (brief 277): time, the open map, money, tanks put by hand, bot against bot and the mark.
# It is only in the test build: the folder rts/dev is taken out of the build for a friend, and the game lives without it
# (rts/ui/shell.gd looks whether the file is there). Whatever changes the game sets shell.cheated: the match does not count.
# A new thing is a row in rows() and a branch in act().
const Board=preload("res://rts/dev/panel.gd")
const Placing=preload("res://rts/dev/placing.gd")
const Mark=preload("res://rts/dev/mark.gd")
const Quick=preload("res://rts/replay/quick.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const Live=preload("res://rts/tournament/live.gd")
const Mind=preload("res://rts/dev/mind.gd")
const Lines=preload("res://rts/dev/lines.gd")
const Fights=preload("res://rts/dev/fights.gd")
const Passport=preload("res://rts/dev/passport.gd")
const Seat=preload("res://rts/dev/seat.gd")
const Stand=preload("res://rts/dev/stand.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Journal=preload("res://rts/journal.gd")
const Look=preload("res://rts/ui/skin.gd")
const Names=preload("res://rts/names.gd")
const Economy=preload("res://rts/economy.gd")
const RandomMap=preload("res://rts/random_map.gd")
const SPEEDS=[.1,.25,.5,1.,2.,4.,8.]
const SPEED_NAMES=["×0,1","×0,25","×0,5","×1","×2","×4","×8"]
const LEVELS=["easy","medium","hard"]
const LEVEL_NAMES={"easy":"лёгкий","medium":"средний","hard":"сложный"}
const MODES={"ffa":"каждый за себя","2x2":"2 на 2","1x1":"один на один"}
const RULE_NAMES={"usual":"обычные","c":"проба C","s":"проба S"}
const LIGHTS=[["cycle","Смена суток"],["day","День"],["night","Ночь"]]
const NO_WEATHER="Погоды в игре пока нет, только время суток"
const TABS=[["time","Время"],["world","Мир"],["army","Войска"],["bots","Боты"],["mark","Метка"]]
const FULL=99999.
const STAND_KEY=["stand","Смотровая площадка","","Все модели Т1 в ряд: крутить, заставить ехать, стрелять, строиться",false,false]

var shell
var panel=Board.new()
var placing=Placing.new()
var mark=Mark.new()
var quick=Quick.new()
var confirm_watch_until:=0
var lines=Lines.new()
var thoughts=false           # "Мысли бота": what a bot does and why
var lines_on=false           # lines from the squads to where they are going
var settings=false           # the rows of a new match of bots are open
var thinker=0                # whose thoughts are read
var eyes=-1                  # the watcher looks through the eyes of this side; below zero: of all at once
var fights=Fights.new()
var flight={}                # the camera on its way to a fight
var passport=Passport.new()
var seat=Seat.new()
var stand=Stand.new()
var cache={"blocks":[],"groups":{}}
var cached_us=0
var open=false
var folded=false
var was_at=""                # the page of the frame before
var tab="time"
var frozen=false             # the world stands still with no menu over it
var speed=1.
var observer=false           # bot against bot, the owner watches
var tally=null               # the board of who leads over such a match, rts/ui/tally.gd; it goes with the session
var confirm_bots_until=0     # real microseconds, even with the match frozen
var side=0                   # for money and tanks
var hull="wasp"
var gun="smoky"
var mod=0
var map_id="duel"
var levels=["medium","medium","medium","medium"]     # one for every seat of a map for four
var bot_mode="ffa"           # who is with whom on a map for four: MODES
var bot_rules=""             # "usual" or "c" for the match of bots; "" as the page of a new match says
var picks=["random","random","random","random"]     # the colour of each side: a faction of skin.gd or "random"
var entrants:=[]             # the bots of the tournament the game has (rts/tournament/entrants.gd), read now and then
var entrants_at:=-1000000
var session=null             # the match the state above belongs to
var scaled=false             # Engine.time_scale has been touched
var said=""
var real_speed=1.
var last_us=0
var seen_us=0
var seen_clock=0.

func start(the_shell):
	shell=the_shell
	name="Developer"
	process_priority=-10          # before the session: the camera is moved first, what is drawn over it follows
	last_us=Time.get_ticks_usec()
	var under=CanvasLayer.new()    # under the plates of the game: a click on a plate is not a click on the ground
	under.layer=4
	add_child(under)
	stand.dev=self
	lines.dev=self
	under.add_child(lines)
	placing.dev=self
	under.add_child(placing)
	var over=CanvasLayer.new()     # over the menu and the screen of a replay
	over.layer=10
	add_child(over)
	passport.dev=self          # over the plates of the game, under the window
	over.add_child(passport)
	panel.dev=self
	over.add_child(panel)
	mark.dev=self
	over.add_child(mark.pencil)
	over.add_child(mark)
	add_child(quick)
	quick.changed.connect(quick_changed)

func sim(): return session.sim if session else null
func page()->String: return shell.screens.page if shell.screens.visible else ""
# The match is on the screen with no page over it.
func playing()->bool: return session!=null and not shell.building and page()==""

func _exit_tree():
	if scaled: Engine.time_scale=1.

func _process(_d):
	var now=Time.get_ticks_usec()
	var dt=minf((now-last_us)/1e6,.1)        # real seconds, whatever the speed of the match
	last_us=now
	# only on a change of the match: in the menu, with no match, following every frame shut the mark that was being written
	if (typeof(session)==TYPE_OBJECT and not is_instance_valid(session)) or (shell.session if is_instance_valid(shell.session) else null)!=session: follow()
	if confirm_watch_until and now>=confirm_watch_until:
		confirm_watch_until=0
		panel.queue_redraw()
	if confirm_bots_until and now>=confirm_bots_until:
		confirm_bots_until=0
		panel.queue_redraw()
	var want=1.
	if playing(): want=0. if frozen else speed
	if want!=1. or scaled:
		Engine.time_scale=want
		scaled=want!=1.
	if session and not shell.building:
		if frozen and not session.controls.paused: session.sim.paused=true
		session.camera_apart=scaled or mark.holds_camera()
		if scaled and not mark.holds_camera(): session.cam.update(dt)
		# the timers of the plates go by real seconds too
		if scaled and want<1. and shell.hud: shell.hud._process(dt*(1.-want))
		measure(now)
	var at=page()
	# back in the menu the window is as it was left there, whatever it was in the match (brief 428)
	if at=="menu" and not tabs().any(func(t): return t[0]==tab): tab="bots"     # the first opening showed an empty window
	if at=="menu" and was_at!="menu": open=shell.options.dev_window
	was_at=at
	panel.show_as(not shell.building and (open and (playing() or at=="menu")),not open and not shell.building and at=="menu" and not walled(),folded and at!="menu")
	placing.visible=placing.on and playing()
	think(now)
	fly(dt)
	stand.tick(dt)
	lines.visible=lines_on and playing()
	passport.follow_pointer()

# Twice a second: thoughts are words and need not run with the picture. They are only read (rts/dev/mind.gd).
func think(now:int,at_once:=false):
	if not is_instance_valid(session) or shell.session!=session or shell.building: return
	if not (thoughts or lines_on) or (not at_once and now-cached_us<500000): return
	cached_us=now
	var teams=bot_teams()
	var out={"blocks":[],"groups":{}}
	if not teams.is_empty():
		if not thinker in teams: thinker=teams[0]
		for t in teams:
			if t==thinker or (lines_on and every_line()): out.groups[t]=Mind.groups(Mind.of(session.sim,t))
		if thoughts: out.blocks=Mind.blocks(Mind.of(session.sim,thinker),out.groups[thinker])
	cache=out
	panel.queue_redraw()
func bot_teams()->Array: return Mind.all(session.sim).map(func(b): return b.team) if session else []
func every_line()->bool: return observer and eyes<0

# ---------- to the fight ----------
func to_fight():
	if session==null: return
	var s=session.sim
	var may=Callable()
	# in a match not yet spoiled only your own fights and those you see: then the button is no cheat
	if not shell.cheated and s.vision!=null:
		var me=session.selection.team
		may=func(team,p): return not s.hostile(me,team) or s.vision.sees(me,p)
	var got=fights.next(may)
	if got.is_empty():
		say("Боя сейчас нет")
		return
	say("Бой %d из %d"%[got[1],got[2]])
	var from=session.cam.goal
	flight={"from":Vector2(from.x,from.z),"to":got[0],"t":0.,"left":from}
# By real seconds, and given up the moment the camera is moved by hand.
func fly(dt:float):
	if flight.is_empty() or not playing(): return
	var cam=session.cam
	if cam.goal.distance_to(flight.left)>.01 or cam.dragging or cam.push()!=Vector2.ZERO:
		flight={}
		return
	flight.t=minf(1.,flight.t+dt/.9)
	cam.look_at_point(flight.from.lerp(flight.to,smoothstep(0.,1.,flight.t)))
	flight.left=cam.goal
	if flight.t>=1.: flight={}

# The wall of trophies has its own "Назад" in the same corner: the chip of the window makes way for it.
func walled()->bool: return is_instance_valid(shell.scene) and shell.scene.get("trophies")==true

func measure(now:int):
	if now-seen_us<700000: return
	real_speed=(session.sim.clock-seen_clock)/((now-seen_us)/1e6)
	seen_us=now
	seen_clock=session.sim.clock
	panel.queue_redraw()

func follow():
	session=shell.session if is_instance_valid(shell.session) else null
	frozen=false
	speed=1.
	observer=false
	confirm_bots_until=0
	placing.on=false
	said=""
	mark.drop()
	thoughts=false
	lines_on=false
	settings=false
	thinker=0
	eyes=-1
	flight={}
	cache={"blocks":[],"groups":{}}
	seat.drop()
	stand.drop()
	if session and session.sim: fights.hook(session.sim)
	if session: side=session.selection.team
	elif tab in ["time","world","army"]: tab="bots"
	panel.queue_redraw()

# ---------- keys ----------
func _input(e):
	if not e is InputEventKey: return
	if mark.typing:
		if mark.key(e): get_viewport().set_input_as_handled()
		return
	if not e.pressed or e.echo or shell.building: return
	var on_game=playing()
	var code=e.physical_keycode if e.physical_keycode else e.keycode
	# over a replay only the mark: the other keys are the replay's own
	if shell.replay!=null:
		if code==KEY_F9 and shell.replay.deck!=null and page()=="":
			act("mark")
			get_viewport().set_input_as_handled()
		return
	if not on_game and page()!="menu": return
	match code:
		KEY_F3: act("window")
		KEY_F9: act("mark")
		KEY_F12:
			if not on_game: return
			act("passport")
		KEY_F4,KEY_PAUSE:
			# F4 is the player's key to his laboratory, the window takes it only while it is open (464)
			if not on_game or (code==KEY_F4 and not open): return
			act("freeze")
		KEY_F11:
			if not on_game: return
			act("frame")
		KEY_MINUS,KEY_EQUAL:
			if not on_game: return
			var i=SPEEDS.find(speed)+(-1 if code==KEY_MINUS else 1)
			act("speed:%d"%clampi(i,0,SPEEDS.size()-1))
		KEY_ESCAPE:
			if stand.on and on_game: act("stand_leave")
			elif placing.on: act("place_off")
			else: return
		_: return
	get_viewport().set_input_as_handled()

func from_pause():
	open=true
	folded=false
	shell.resume()

func say(text:String):
	said=text
	panel.queue_redraw()
# Something changed the game: from here the match is counted nowhere.
func cheat():
	if session: shell.cheated=true

# ---------- the doing ----------
func act(id:String):
	Journal.note("разработчик",id)
	var q=id.split(":")
	var n=q[1].to_int() if q.size()>1 else 0
	said=""
	if q[0].begins_with("stand_"): stand.button(q)
	match q[0]:
		"window":
			open=not open
			if open: folded=false
			else: placing.on=false
			if page()=="menu":
				shell.options.dev_window=open
				shell.options.save()
		"fold": folded=not folded
		"tab": tab=q[1]
		"freeze": freeze(not frozen)
		"frame": one_frame()
		"speed": set_speed(SPEEDS[n])
		"light": light(q[1])
		"eyes":
			if observer: look(side if sim().eyes_open else -1)
			else: reveal(not sim().eyes_open)
		"side": side=posmod(side+n,session.sim.sides.size())
		"money": money(q[1])
		"hull": hull=next(session.sim.econ.tier.hull.keys(),hull,n)
		"gun": gun=next(session.sim.econ.tier.gun.keys(),gun,n)
		"mod": mod=n
		"place": placing.on=not placing.on
		"place_off": placing.on=false
		"delete": delete_picked()
		"map": map_id=next(maps().map(func(m): return m.id),map_id,n)
		"mode": bot_mode=next(MODES.keys(),bot_mode,n)
		"rules": bot_rules=next(RULE_NAMES.keys(),rules_of_bots(),n)
		"colour": choose_colour(q[1].to_int(),q[2].to_int())
		"level": turn_who(q[1].to_int(),q[2].to_int())
		"version": turn_version(q[1].to_int(),q[2].to_int())
		"versus":
			# the same as "bots" once the latest versions of the two are on the seats
			if seat_rivals(): act("bots")
		"versus_quick":
			if seat_rivals(): quick_count()
		"bots":
			var now=Time.get_ticks_usec()
			if session and not observer and sim().winner<0 and now>=confirm_bots_until:
				confirm_bots_until=now+4000000
			else:
				confirm_bots_until=0
				bot_match()
		"stand": stand.enter()
		"watch": look(-1 if q[1]=="all" else n)
		"seat":
			confirm_bots_until=0
			seat.take(self,-1 if q[1]=="none" else n)
		"fight": to_fight()
		"passport": passport.on=not passport.on
		"thoughts":
			thoughts=plans(not (shell.options.minds if session and Live.of(sim()) else thoughts))
			shell.options.minds=thoughts          # the cards of the bots of the tournament go with them, and the choice is kept (424)
			shell.options.save()
		"board":
			shell.options.board=not shell.options.board
			shell.options.save()
		"lines": lines_on=plans(not lines_on)
		"settings": settings=not settings
		"mind": thinker=next(bot_teams(),thinker,n)
		"mark": mark.begin()
		"quick": quick_count()
		"quick_cancel": quick.cancel()
		"quick_watch": quick_watch()
		"mark_runs": mark.set_runs(not Mark.runs())
	think(Time.get_ticks_usec(),true)
	panel.queue_redraw()
	if session and session.ui: session.ui.refresh()

static func next(list:Array,now,step:int): return list[posmod(list.find(now)+step,list.size())]

# ---------- time ----------
func freeze(on:bool):
	if session==null: return
	frozen=on
	session.controls.still=on
	session.sim.paused=on
	lock()
	calm()
func lock():
	session.controls.locked="Наблюдатель: приказы не отдаются" if observer else ("Пауза: приказы не отдаются" if frozen else "")
# Plates that come up by the seconds of the game would stay unseen in a world that stands.
func calm():
	if shell.hud: shell.hud.motion=shell.options.motion and not frozen and speed>=1.
func set_speed(v:float):
	if session==null: return
	speed=v
	if v!=1.: cheat()
	session.sim.steady=v>1.
	calm()
# One step of the match and no more.
func one_frame():
	if session==null: return
	if not frozen: freeze(true)
	var s=session.sim
	s.paused=false
	s.frame(s.TICK)
	s.paused=true
	if shell.sight:
		shell.sight.senses.note()
		shell.sight.show_units()
func light(mode:String):
	var s=sim()
	if s==null or s.day==null: return
	s.day.mode=mode
	s.daylight=s.day.daylight()
	cheat()

# ---------- the world ----------
# The fog is taken off the picture only: the rules and the bots see what they saw.
func reveal(on:bool):
	if session==null: return
	var s=session.sim
	s.eyes_open=on
	if on: cheat()
	if shell.sight:
		var cam=shell.world.cam
		if on:
			# pressed once more there is nothing on the camera: the effect already put by stays
			if cam.compositor!=null: shell.sight.set_meta("fog",cam.compositor)
			cam.compositor=null
		elif shell.sight.has_meta("fog"): cam.compositor=shell.sight.get_meta("fog")
		shell.sight.show_units()
		# a tank still in the gate of a factory is nobody's unit yet: it is shown first, show_gates hides the foreign one
		for u in s.units.values():
			if u.kind=="factory" and u.job.get("mover")!=null and is_instance_valid(u.job.tank): u.job.tank.visible=true
		shell.sight.show_gates()
	if shell.hud: shell.hud.minimap.land.material.set_shader_parameter("fog",not on and shell.sight!=null)

# what: minerals, elements, energy: a thousand more; full: everything at once.
func money(what:String):
	var p=session.sim.purses[side]
	cheat()
	var m=1000. if what=="minerals" else maxf(0.,FULL-p.minerals) if what=="full" else 0.
	p.minerals+=m
	p.start_minerals+=m          # the books still balance
	p.elements+=1000. if what=="elements" else maxf(0.,FULL-p.elements) if what=="full" else 0.
	if what=="energy": p.gift+=1000
	elif what=="full": p.gift=maxi(p.gift,1000)

# ---------- tanks by hand ----------
func allowed(part:String,id:String)->bool: return int(session.sim.econ.tier[part][id])<=Economy.top(session.sim.econ)
func why_not(p)->String:
	if p==null: return "Здесь нет земли"
	var s=session.sim
	if not allowed("hull",hull) or not allowed("gun",gun): return "Это Т2: пока не ставится"
	if s.fleet.water.at(p): return "В воду нельзя"
	for u in s.units.values():
		if u.m==null and u.alive and absf(p.x-u.at.x)<u.half+1.8 and absf(p.y-u.at.y)<u.half+1.8: return "Здесь дом"
	if s.field.space(p)<=1.5: return "Стена, уступ или край карты"
	if not s.fleet.vacant(p,3.7): return "Здесь уже стоит машина"
	return ""
func place(p)->bool:
	var why=why_not(p)
	if why!="":
		say(why)
		return false
	var s=session.sim
	var face=Vector2.RIGHT
	for n in s.bases.size():
		if s.hostile(side,n) and s.bases[n]: face=(s.bases[n].at-p).normalized()
	if s.spawn_tank(side,[hull,gun,mod,mod],p,face)==null:
		say("Здесь не встать")
		return false
	cheat()
	Journal.note("разработчик","танк %s %s M%d стороне %d в (%.0f,%.0f)"%[hull,gun,mod,side,p.x,p.y])
	say("Поставлен: "+Names.HULLS[hull]+" + "+Names.GUNS[gun])
	return true
func delete_picked():
	if session==null: return
	var list=session.selection.picked.duplicate()
	if list.is_empty():
		say("Сначала выдели, что удалить")
		return
	cheat()
	var gone=0
	for u in list:
		if not u.alive or u.kind=="hq": continue
		gone+=1
		if u.combat():
			# the way a machine dies: the fight takes it out on its next step
			u.body.hp=0.
			u.body.alive=false
			u.body.hide()
			session.selection.prune(u)
		else: session.sim.fall(u)
	say("Удалено: %d"%gone if gone else "Штаб не удаляется")

# ---------- bot against bot ----------
func maps()->Array: return shell.lobby.maps.filter(func(m): return m.id!=RandomMap.ID and m.ready)
# Places of the map the window is on: a map for four may be played by all four.
func seats_of_map()->int:
	var m=maps().filter(func(x): return x.id==map_id)
	return int(m[0].seats) if m else 2
func mode_of_map()->String: return bot_mode if seats_of_map()>=4 else "1x1"
func sides_of_mode()->int: return 2 if mode_of_map()=="1x1" else 4
func rules_of_bots()->String: return bot_rules if bot_rules!="" else str(shell.options.rules)
# A colour another side of the match holds is not offered; a side outside the match that held it is random again.
func choose_colour(i:int,step:int):
	var list=["random"]+Look.FACTIONS.filter(func(f): return not range(sides_of_mode()).any(func(n): return n!=i and picks[n]==f))
	picks[i]=next(list,picks[i],step)
	for n in picks.size(): if n!=i and picks[n]==picks[i] and picks[i]!="random": picks[n]="random"
# The colours of the next match: a chosen one as it is, the random sides draw from what is left.
func dealt(count:int)->Array:
	var rest=Look.FACTIONS.filter(func(f): return not f in picks.slice(0,count))
	rest.shuffle()
	return range(count).map(func(i): return rest.pop_back() if picks[i]=="random" else picks[i])
# ---------- the bots of the tournament (brief 423) ----------
func read_entrants():
	if Time.get_ticks_msec()-entrants_at<3000: return
	entrants_at=Time.get_ticks_msec()
	entrants=Entrants.list()
func entrant(id:String)->Dictionary:
	for q in entrants: if q.id==id: return q
	return {}
# They play one against one only: that is what they are written for.
func bots_may()->bool: return sides_of_mode()==2
# Who sits on a seat: a level of ours, or the bot of a participant.
func level_of_seat(i:int)->String:
	if not Entrants.is_bot(levels[i]): return levels[i]
	return levels[i] if bots_may() and not entrant(levels[i]).is_empty() else "medium"
# The arrows of "who": our levels and then the participants; a participant comes with his latest version.
func turn_who(i:int,step:int):
	read_entrants()
	var list=LEVELS.duplicate()
	var latest={}
	if bots_may():
		for q in entrants:
			if not latest.has(q.name): list.append(q.name)
			latest[q.name]=q.id
	var now:=level_of_seat(i)
	var who=next(list,Entrants.name_of(now) if Entrants.is_bot(now) else now,step)
	levels[i]=latest.get(who,who)
func turn_version(i:int,step:int):
	var list=entrants.filter(func(q): return q.name==Entrants.name_of(levels[i])).map(func(q): return q.id)
	if list: levels[i]=next(list,levels[i],step)
# The bots of the next match, their places and colours: {"places","levels","bots":{team:entrant},"colours":{team:Color}}
func planned(count:int)->Dictionary:
	read_entrants()
	var bots={}
	var ours=[]
	for i in count:
		var who=level_of_seat(i)
		if Entrants.is_bot(who):
			bots[i]=entrant(who)
			ours.append("hard")        # a placeholder for the lobby: no bot of ours joins this seat
		else: ours.append(who)
	if bots.is_empty(): return {"places":dealt(count),"levels":ours,"bots":{},"colours":{}}
	var q:=Entrants.seat(count,bots,picks)
	return {"places":q.places,"levels":ours,"bots":bots,"colours":q.colours}
# The two participants with their latest versions, by name; empty while there are fewer than two.
func rivals()->Array:
	read_entrants()
	var latest={}
	for q in entrants: latest[q.name]=q
	return latest.values().slice(0,2) if latest.size()>=2 else []
# The one button of "one against the other": the map of the tournament, the latest version of each on a seat.
func seat_rivals()->bool:
	var pair=rivals()
	if pair.is_empty(): return false
	map_id=Entrants.map_id()
	for i in 2: levels[i]=pair[i].id
	return true
func any_bot()->bool: return range(sides_of_mode()).any(func(i): return Entrants.is_bot(level_of_seat(i)))
# No Python: they are shown, greyed, and no match starts with them.
func no_python()->bool: return range(sides_of_mode()).any(func(i): return Entrants.is_bot(level_of_seat(i))) and Entrants.python()==""

func bot_match():
	if no_python():
		say(Entrants.NO_PYTHON)
		return
	var l=shell.lobby
	var kept=[l.seats.duplicate(true),l.map,l.level,shell.options.rules]
	var count=sides_of_mode()
	var plan:=planned(count)
	var want:Array=plan.levels
	set_seats(count,plan.places,want,Entrants.map_id() if plan.bots else map_id)
	placing.on=false
	shell.options.rules=rules_of_bots()     # for this match alone, the choice of the player is put back
	shell.outsiders={"bots":plan.bots,"colours":plan.colours} if plan.bots else {}
	await shell.begin()
	shell.options.rules=kept[3]
	l.seats=kept[0]
	l.map=kept[1]
	l.level=kept[2]
	follow()
	if session==null: return
	var s=session.sim
	if not plan.bots.has(s.player): Bot.join(s,s.player,want[0],randi())
	observer=true
	thoughts=shell.options.minds          # hidden until asked for (424)
	thinker=s.player
	tally=(load("res://rts/ui/tally.gd") as GDScript).new()      # the board of who leads (424)
	session.add_child(tally)
	tally.start(shell,s,preload("res://rts/ui/score.gd").who_plays(range(s.sides.size()).map(func(n): return {"faction":s.sides[n].faction,"who":want[n] if n<want.size() else ""})))
	tally.room=func(): return panel.get_global_rect().position.x-8. if open and panel.visible else INF
	for c in session.get_children(): if c is CanvasLayer and "toggle" in c: c.top=func(): return tally.foot(c.face.k())
	cheat()
	lock()
	if shell.hud: shell.hud.guide=false
	watch(s.player,true)
	look(-1)
	open=true
	tab="bots"
	say("Ты наблюдатель")
# ---------- counted with no picture (rts/replay/quick.gd) ----------
# Everything a match to count is made of, one dictionary: new choices of the window go into it as they come.
func quick_job()->Dictionary:
	var l=shell.lobby
	var kept=[l.seats.duplicate(true),l.map,l.level]
	var count=sides_of_mode()
	var plan:=planned(count)
	var on_map:String=Entrants.map_id() if plan.bots else map_id
	set_seats(count,plan.places,plan.levels,on_map)
	var job={"map":on_map,"sides":l.sides(),"levels":plan.levels,"rules":rules_of_bots() if rules_of_bots()!="usual" else "","day":l.hours,"seed":randi()%1000000}
	if plan.bots:
		# a match with a bot of the tournament goes by its rules, its hours and to its length
		job.merge({"rules":Entrants.profile(),"day":"","overlay":Entrants.OVERLAY,"bots":{},"colours":{},"limit":float(Entrants.limits().match_seconds)},true)
		for team in plan.bots:
			job.bots[str(team)]=plan.bots[team].id
			job.colours[str(team)]=(plan.colours[team] as Color).to_html(false)
	l.seats=kept[0]
	l.map=kept[1]
	l.level=kept[2]
	return job
# The seats of the lobby as the page "Bots" has them chosen: for a match with a picture and for one counted without.
func set_seats(count:int,colours:Array,who:Array,on_map:String):
	var l=shell.lobby
	l.choose(on_map)
	l.preset(mode_of_map())
	l.choose(on_map)          # one against one takes a map for four back to the first map: put it again
	for i in range(1,count): l.seats[i].who=who[i]
	for i in count: l.set_faction(i,colours[i])
func quick_count():
	confirm_watch_until=0
	if no_python():
		say(Entrants.NO_PYTHON)
		return
	if quick.start(quick_job()): say("Считаю партию без картинки")
	else: say(quick.message if quick.state=="failed" else "Уже считаю")
# By itself only when nothing would be lost: in the menu, with no match and no replay on the screen.
func quick_changed():
	if quick.state=="done" and shell.session==null and shell.replay==null and not shell.building and page()=="menu" and not mark.typing: quick_open()
	panel.queue_redraw()
func quick_watch():
	# a match on the screen is closed by a replay: asked once more
	if shell.session!=null and not confirm_watch_until:
		confirm_watch_until=Time.get_ticks_usec()+4000000
		return
	confirm_watch_until=0
	quick_open()
func quick_open():
	var error:String=quick.watch(shell)
	if error!="": say(error)
	else: quick.state=""
func quick_rows()->Array:
	match quick.state:
		"running": return [["head","Быстрый счёт"],["text","Минута партии %d · прошло %d с"%[int(quick.minute),int(quick.wall)]],["keys",1,[["quick_cancel","Отменить","","Остановить счёт и убрать записанное",false,false]]]]
		"done":
			var q:Dictionary=quick.result
			return [["head","Посчитано"],["text","%s · %d:%02d · за %d с"%["Победили: "+(str(q.name) if str(q.get("name",""))!="" else Look.TITLES[q.faction]) if str(q.faction)!="" else "Никто не победил",int(q.seconds)/60,int(q.seconds)%60,int(quick.wall)]],
				["keys",1,[["quick_watch","Закрыть партию и смотреть?" if confirm_watch_until else "Смотреть повтор","","Повтор этой партии: с перемоткой, замедлением и метками",true,false]]]]
		"failed": return [["head","Быстрый счёт"],["text",quick.message]]
	return []

# The watcher takes the eyes of one side (its fog, its alarms, its plates) or of all at once. The rules never ask who
# is at the screen: the player of the match only says whose pictures are drawn.
func look(team:int):
	if session==null: return
	eyes=team
	if team<0:
		reveal(true)
		return
	var again=team==side and not sim().eyes_open
	sim().player=team
	if shell.sight:
		shell.sight.me=team
		shell.sight.view.watch(team)
		if shell.hud: shell.hud.minimap.serial=-1
	session.ui.alerts.clear()
	watch(team,again)          # pressed once more: to its headquarters
	reveal(false)
# The plates of the game show the side that is watched.
func watch(team:int,to_hq:=false):
	if session==null: return
	var s=session.sim
	side=team
	thinker=team
	# the card of a deposit and the plates belong to the side that is left
	if shell.hud and session.selection.team!=team:
		shell.hud.ore=null
		shell.hud.news.clear()
		shell.hud.tell()
	session.selection.clear()
	session.selection.team=team
	session.controls.team=team
	Look.dress(s.sides.map(func(x): return x.faction),team)
	if shell.hud:
		shell.hud.refresh()
		shell.hud.layout()
	var hq=s.bases[team]
	if to_hq and hq and hq.alive: session.cam.look_at_point(hq.at)

# In a match of your own the plans of the foe are a secret: looking at them spoils the count.
func plans(on:bool)->bool:
	if on and not observer: cheat()
	return on

# ---------- what the window shows ----------
func side_name(n:int)->String: return Look.TITLES[session.sim.sides[n].faction]+(" (ты)" if n==session.sim.player and not observer else "")
func tabs()->Array: return TABS if session else TABS.filter(func(t): return t[0] in ["bots","mark"])
# A row: ["head",text], ["text",text], ["keys",per row,[[id,words,key,hint,lit,off]]], ["pick",words,id of the arrows],
# ["duo",[words,id],[words,id]]: two picks side by side.
func rows()->Array:
	if stand.on: return stand.rows()
	match tab:
		"time": return time_rows() if session else []
		"world": return world_rows() if session else []
		"army": return army_rows() if session else []
		"bots": return bot_rows()
		"mark": return [["keys",1,[["mark","Метка","F9","Записать, что не так: кадр, место, журнал",false,false],["mark_runs","Мир при метке: "+("идёт" if Mark.runs() else "замирает"),"","Замирает ли мир, пока пишешь метку. Кадр и место всё равно берутся в момент F9",Mark.runs(),false]]],["text","Последняя: "+mark.last if mark.last else "Ляжет в папку «метки» рядом с журналом"]]
	return []
func time_rows()->Array:
	var out=[["keys",2,[["freeze","Пауза без меню","F4","Мир замер, камера летает",frozen,false],["frame","Кадр вперёд","F11","Один шаг партии",false,false]]],["head","Скорость  (клавиши − и =)"]]
	var list=[]
	for i in SPEEDS.size(): list.append(["speed:%d"%i,SPEED_NAMES[i],"− =","Скорость партии "+SPEED_NAMES[i],speed==SPEEDS[i],false])
	out.append(["keys",4,list])
	out.append(["text","Стоит на месте" if frozen else "Идёт на самом деле: ×"+("%.1f"%real_speed).replace(".",",")])
	var s=sim()
	if s.day:
		out.append(["head","Свет"])
		out.append(["keys",3,LIGHTS.map(func(l): return ["light:"+l[0],l[1],"","Время суток: "+l[1],s.day.mode==l[0],false])])
		out.append(["text",NO_WEATHER])
	return out
func world_rows()->Array:
	var p=sim().purses[side]
	return [["keys",1,[STAND_KEY]],["keys",1,[["passport","Паспорт под курсором","F12","Наведи на вещь: кто это, чей и чем занят",passport.on,false],["eyes","Открыть всю карту","","Туман снят, видны все стороны. Боты зорче не становятся",sim().eyes_open,false]]],
		["head","Ресурсы стороне"],["pick",side_name(side),"side"],
		["text","Минералы %d · элементы %d"%[int(p.minerals),int(p.elements)]],["text","Энергия %d из %d"%[p.used(),p.supply()]],
		["keys",2,[["money:minerals","+1000 минералов","","Добавить 1000 минералов",false,false],["money:elements","+1000 элементов","","Добавить 1000 элементов",false,false],
			["money:energy","+1000 энергии","","Добавить 1000 энергии, выше потолка уровня",false,false],["money:full","Полный склад","","Всего по максимуму",false,false]]]]
func army_rows()->Array:
	var levels_=[]
	var top=Economy.top(sim().econ)
	for i in 4: levels_.append(["mod:%d"%i,"M%d"%i if i<=top else "M%d · Т%d"%[i,i],"","Уровень танка M%d"%i if i<=top else "Будет в следующей волне",mod==i,i>top])
	var tier=func(part,id): return "" if allowed(part,id) else "  · Т%d"%int(sim().econ.tier[part][id])
	return [["head","Чей танк"],["pick",side_name(side),"side"],
		["head","Корпус"],["pick",Names.HULLS[hull]+tier.call("hull",hull),"hull"],
		["head","Пушка"],["pick",Names.GUNS[gun]+tier.call("gun",gun),"gun"],
		["keys",4,levels_],
		["keys",1,[["place","Ставить щелчком" if not placing.on else "Ставлю: щёлкай по земле","правая кнопка, Esc: отмена","Щелчок по земле ставит танк, можно подряд",placing.on,not allowed("hull",hull) or not allowed("gun",gun)],
			["delete","Удалить выделенное","","Убрать выделенные танки, рабочих и дома",false,false]]]]
func bot_rows()->Array:
	var out=quick_rows()
	var teams=bot_teams()
	if observer and session:
		out.append(["head","Смотрю за"])
		out.append(["keys",3,watch_keys()])
	# with the rows of a new match open the seats give way too: four sides take the room
	if session and not settings:
		out.append(["head","Пересесть: играть за"])
		out.append(["keys",3,seat_keys()])
	if session:
		var none=teams.is_empty() and Live.of(sim()).is_empty()
		out.append(["keys",2,[["thoughts","Мысли бота","","Что бот делает сейчас и почему",thoughts if Live.of(sim()).is_empty() else shell.options.minds,none],["lines","Линии на поле","","Куда бот ведёт свои отряды",lines_on,none]]+more_keys()+[
			["settings","Новая партия ботов","","Карта и уровни для партии бот против бота",settings,false]]])
	if session==null or settings: out.append_array(match_rows())
	# with the rows of a new match open there is no room for the thoughts: they come back when it is closed
	if session and thoughts and not settings:
		var bot=Mind.of(sim(),thinker)
		if bot==null: out.append(["text","Мысли ботов турнира слева на экране" if Live.of(sim()) else "В этой партии ботов нет"])
		else:
			out.append(["pick","%s · %s%s"%[Mind.team_name(sim(),thinker),LEVEL_NAMES.get(bot.level,bot.level)," · выбыл" if sim().out(thinker) else ""],"mind"])
			for i in cache.blocks.size():
				var head:String=cache.blocks[i][0]
				if i==0: head+="  ·  характер «%s»"%Mind.STYLES.get(bot.style,bot.style)
				out.append(["mind",head,cache.blocks[i][1]])
	return out
func watch_keys()->Array:
	return [["watch:all","Всех сразу","","Вся карта без тумана, видно все стороны",eyes<0,false]]+range(sim().sides.size()).map(func(n): return ["watch:%d"%n,Look.TITLES[sim().sides[n].faction],"","Глазами этой стороны: её туман, ресурсы и панели. Ещё раз: к штабу",eyes==n,false])
func seat_keys()->Array:
	var now=Seat.seated(self)
	var list=range(sim().sides.size()).map(func(n): return ["seat:%d"%n,Look.TITLES[sim().sides[n].faction],"","Сесть за эту сторону: приказы, панели и туман станут твоими, за прежнюю сыграет бот",now==n,sim().out(n) or Live.of(sim()).any(func(b): return b.team==n)])
	list.append(["seat:none","Никем","","Только смотреть: за твою сторону сыграет бот",now<0,false])
	return list
func more_keys()->Array: return [["fight","Прыжок к бою","","Камера летит туда, где сейчас стреляют больше всего. Ещё раз: следующий бой",false,false]]+([["board","Табло","","Кто ведёт, на сколько и почему: строка на сторону",shell.options.board,false]] if observer and is_instance_valid(tally) else [])
func match_rows()->Array:
	var m=maps().filter(func(x): return x.id==map_id)
	var caption="Закрыть партию и начать?" if confirm_bots_until else "Начать бот против бота"
	read_entrants()
	var off:=no_python()
	var out=[]
	var pair:=rivals()
	if not pair.is_empty():
		var busy:bool=quick.state=="running"
		var nowp:=Entrants.python()==""
		out.append(["head","Турнир: %s %d против %s %d"%[pair[0].name,pair[0].version,pair[1].name,pair[1].version]])
		out.append(["keys",2,[["versus","Закрыть и начать?" if confirm_bots_until else "Смотреть бой","","Последние версии обоих: с картинкой, на карте турнира, по правилам турнира",false,nowp],
			["versus_quick","Посчитать быстро","","Те же двое, без картинки на полной скорости: открывается повтором",false,nowp or busy]]])
		for q in pair: if q.old: out.append(["text","%s %d писался под старые правила: на новых может стоять или ошибаться"%[q.name,q.version]])
	if any_bot():
		# a bot of the tournament plays only on its map and by its rules: nothing to choose
		var on=maps().filter(func(x): return x.id==Entrants.map_id())
		out.append_array([["head","Карта"],["text","%s, правила турнирные"%(on[0].name if on else Entrants.map_id())]])
	else:
		out.append_array([["head","Карта"],["pick",m[0].name if m else map_id,"map"]])
		if seats_of_map()>=4: out.append(["pick",MODES[bot_mode],"mode"])
		out.append(["pick","Правила: "+RULE_NAMES.get(rules_of_bots(),rules_of_bots()),"rules"])
	for i in sides_of_mode():
		if mode_of_map()!="2x2" and i==0: out.append(["head","Цвет и уровень каждого бота"])
		if mode_of_map()=="2x2" and i%2==0: out.append(["head","Союз %d: цвет и уровень"%(i/2+1)])
		var who:=level_of_seat(i)
		if Entrants.is_bot(who):
			# a bot of the tournament: who, then which version; its colour and emblem are its own
			var q:=entrant(who)
			out.append(["bot",q.name,"level:%d"%i,q.emblem,off])
			out.append(["bot","версия %d%s%s"%[q.version,", финальная" if q.final else "",", старые правила" if q.old else ""],"version:%d"%i,null,off])
		else: out.append(["duo",["случайно" if picks[i]=="random" else Look.TITLES[picks[i]],"colour:%d"%i],[LEVEL_NAMES[who],"level:%d"%i]])
	if off: out.append(["text",Entrants.NO_PYTHON])
	elif not entrants.is_empty() and not bots_may(): out.append(["text","Боты турнира играют только один на один: здесь их нет в списке"])
	out.append(["keys",1,[["bots",caption,"","Новая партия: ты смотришь, играют боты",false,off],["quick","Посчитать быстро","","Партия считается без картинки на полной скорости и открывается повтором",false,off or quick.state=="running"],STAND_KEY]])
	return out
