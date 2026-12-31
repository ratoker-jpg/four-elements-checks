extends RefCounted
# The computer player of one side. A "part" of the match: step(dt). It acts only through sim.orders.issue, pays from
# the same purse and knows what view.gd tells it. One module thinks per step, so no frame carries all of them.
const Economy=preload("res://rts/economy.gd")
const View=preload("res://rts/bot/view.gd")
const Base=preload("res://rts/bot/base.gd")
const Army=preload("res://rts/bot/army.gd")
const Study=preload("res://rts/bot/study.gd")
const War=preload("res://rts/bot/war.gd")
const Late=preload("res://rts/bot/late.gd")
const Clear=preload("res://rts/bot/clear.gd")
const Cover=preload("res://rts/bot/cover.gd")
const Eager=preload("res://rts/bot/eager.gd")
const Focus=preload("res://rts/bot/focus.gd")
const R2=preload("res://rts/r2.gd")
const R2Bot=preload("res://rts/bot/r2.gd")
const STYLES=["rush","economy","tech"]
const PHASES=["look","base","study","war","produce","upgrades"]
var sim
var team:int
var level:String
var cfg:Dictionary
var book:Dictionary
var rng=RandomNumberGenerator.new()
var style=""
var styles=[]            # [time, style]
var view
var base
var army
var cover                # hiding places in the woods
var war
var study
var eager                # the hard one's own parts (bot.json), null where the level has none
var focus
var late                 # the buildings of T3
var heap=[]              # economy.r2: [time, raw brought] of the last minute (bot/r2.gd)
var clear                # its machines out of the blast of a reactor
var grow=0               # how much the waves have grown
var wait=0.
var phase=PHASES.size()
var given=[]             # time of every order of the last minute
var last=-99.
var count=0
var log=[]               # [time, order type, machines, point] when keep_log
var keep_log=false
var lapse_at=INF
var lapse_end=0.
var judged=0.
var earned_=0.           # income at the last look, and when it last grew
var fed=0.
var hopeless=INF         # since when there is no way back
var cost_total=0         # microseconds spent thinking
var cost_peak=0
var cost_steps=0
var peaks={}             # module -> worst microseconds
var issuing=0            # microseconds of this step spent inside the game carrying an order out
var issue_total=0
var issue_peak=0
var own_peak=0           # thinking alone
var over=[0,0]           # steps where thinking / carrying orders out took more than 4 ms
var by_order={}          # order type -> [worst microseconds, machines then]
# What was decided last and by what numbers, for the window of the developer (its mind.gd): topic -> [time, data].
# Nothing in rts/bot reads it, so the bot plays the same with it and without it (mute, for the check of that).
var mind={}
static var mute=false
func tell(topic:String,data:Array):
	if not mute: mind[topic]=[sim.clock,data]

# level "easy", "medium" or "hard"; a part of the hard one is switched off by name: "hard-focus", "hard-eager-focus".
# Style "" picks one by the seed.
func _init(match_,team_:int,level_:="medium",seed_:=0,style_:=""):
	sim=match_
	team=team_
	wait=team*.13            # several bots do not think in the same step
	book=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json"))
	var named:Array=Array(level_.split("-"))
	level=named[0] if book.levels.has(named[0]) else "medium"
	cfg=book.levels[level]
	for part in named.slice(1): cfg.erase(part)
	if cfg.has("eager"): cfg.merge(cfg.eager,true)
	rng.seed=hash([seed_,team,level])
	choose_style(style_ if style_ in STYLES else STYLES[rng.randi()%STYLES.size()])
	fed=sim.clock
	view=View.new(sim,team)
	base=Base.new(self)
	army=Army.new(self)
	war=War.new(self)
	cover=Cover.new(self)
	study=Study.new(self)
	if cfg.has("eager"): eager=Eager.new(self)
	if cfg.has("focus"): focus=Focus.new(self)
	late=Late.new(self)
	clear=Clear.new(self)
	if cfg.lapse_every[1]>0: lapse_at=rng.randf_range(cfg.lapse_every[0],cfg.lapse_every[1])
	# this side has a player now: its new machines no longer dig in at the gate
	var side=sim.sides[team].duplicate()
	side.erase("stance")
	sim.sides=sim.sides.duplicate()
	sim.sides[team]=side
	# nor do the ones it starts with: left on "hold" the first tank of that seat stood at the gate for a minute and
	# the two seats scouted, and then built, differently
	sim.release(team)

# The parts of a bot name it and it names them: at the end of the match the names are taken back (match.gd).
func part_over():
	for q in [base,base.spots,base.posts,army,cover,war,study,eager,focus,late,clear]:
		if q!=null: q.bot=null
	war.grab.war=null

static func join(match_,team_:int,level_:String,seed_:=0,style_:=""):
	var bot=load("res://rts/bot/bot.gd").new(match_,team_,level_,seed_,style_)
	match_.parts.append(bot)
	match_.works.deposits.bold[team_]=true
	return bot

func choose_style(name:String):
	if name==style: return
	style=name
	styles.append([snappedf(sim.clock,.1),name])

# ---------- the numbers of the plan ----------
func plan(key:String):
	var s=book.styles[style]
	var tier:int=view.purse.tier
	match key:
		"harvesters": return int(mini(int(cfg.harvesters),int(s.harvesters)))
		"separators":
			if R2.on(sim.econ): return R2Bot.separators(self)
			var n=mini(int(cfg.separators),int(s.separators))
			# raw piles up in the separators: one more
			if cfg.smart and tier>=2 and view.done("separator").any(func(u): return u.job.store>400.): n=mini(int(cfg.separators),n+1)
			return n
		"factories": return int(mini(int(cfg.factories),int(s.late_factories if tier>=2 else s.factories)))
		"wave": return int(mini(int(cfg.wave_max),(int(cfg.wave) if cfg.wave>0 else int(s.wave))+grow))
		"first": return float(cfg.first) if cfg.first>0 else float(s.first)
	return 0

# T2 by how things stand, not by the clock (bot.json, "t2"): nobody near the base for a while, the army it wants for its
# style is there, and the enemy known of is not much stronger (tanks first then). Money is asked by the research itself.
# From "latest" on the deadline wins over all of this: an enemy that hangs about the base kept the headquarters on T1
# until the time of T3 (check of brief 226). Only a base under attack with no money for both still waits, see t2_held().
var alarmed=-999.        # when an enemy was last near the own things
func t2_ready()->bool:
	var q=book.t2
	if not war.threats().is_empty(): alarmed=sim.clock
	if sim.clock>=float(q.latest): return true
	if sim.clock-alarmed<float(q.quiet):
		tell("t2",["quiet",float(q.quiet)-(sim.clock-alarmed)])
		return false
	var s=book.styles[styles[0][1]]      # the character it began with: rush, economy and tech stay apart
	var mine=view.of("tank")
	if view.known_power()>war.power(mine)*float(q.outgunned):
		tell("t2",["outgunned",war.power(mine),view.known_power()])
		return false
	if s.get("t2_after_wave",false) and war.waves==0:
		tell("t2",["wave"])
		return false
	tell("t2",["army",mine.size(),int(s.t2_army)])
	return mine.size()>=int(s.t2_army)

# The deadline of T2 has come: it is bought now, whoever is about.
func t2_due()->bool:
	return cfg.smart and book.t2.on and ceiling()>1 and view.purse.tier<2 and sim.clock>=float(book.t2.latest) and not t2_held()

# Past the deadline, but an enemy was at the base just now and the money does not reach for the research and "spare"
# minerals of tanks on top of it: the tanks come first. Never longer than "storm" seconds past the deadline.
func t2_held()->bool:
	var q=book.t2
	if not cfg.smart or not q.on or ceiling()<2 or view.purse.tier>=2: return false
	if sim.clock<float(q.latest) or sim.clock>=float(q.latest)+float(q.storm) or sim.clock-alarmed>=float(q.quiet): return false
	return view.purse.minerals<float(sim.econ.tier.research["2"].minerals)+float(q.spare)

func tier_target()->int:
	var s=book.styles[style]
	var slow=1. if cfg.smart else 1.7
	var t=1
	if cfg.smart and book.t2.on:
		if view.purse.tier>=2 or t2_ready(): t=2
	elif sim.clock>=float(s.t2)*slow: t=2
	if sim.clock>=float(s.t3)*slow: t=3
	if eager and eager.hurry(): t=maxi(t,view.purse.tier+1)
	# never above the ceiling of the wave: nothing is saved or waited for that cannot be had
	return mini(t,mini(int(cfg.tier),ceiling()))
func ceiling()->int: return Economy.top(sim.econ)

# The medium level answers what it has seen.
func judge():
	if not cfg.smart or sim.clock-judged<20.: return
	judged=sim.clock
	if sim.clock<90.: return
	var mine=war.power(view.of("tank"))
	var theirs=view.known_power()
	var seen=view.foe_buildings()
	var separators=seen.filter(func(b): return b.kind=="separator").size()
	var factories=seen.filter(func(b): return b.kind=="factory").size()
	var high=view.ghosts.values().any(func(g): return g.kind=="tank" and g.value>=17.)
	if theirs>mine*1.35 and theirs>40.: choose_style("economy")          # outgunned: hold and grow
	elif high and view.purse.tier<2 and ceiling()>1: choose_style("tech")
	elif war.scouted and theirs<mine*(float(book.t2.weak) if book.t2.on else .4) and (theirs>0. or not book.t2.on) and sim.clock<420.: choose_style("rush")
	elif separators>=2 and factories<2 and sim.clock<360.: choose_style("rush")
	elif factories>=2 and style=="rush": choose_style("tech")

# ---------- giving up ----------
# Nothing to rebuild with (no factory and no builder, or two minutes without income) and less than a fifth of the
# strongest rival's army, for a minute on end. With an ally still in strength the side fights on.
const DRY=120.
const DOOMED=60.
const SHARE=.2
func broke()->bool:
	if view.purse.income>earned_+.5:
		earned_=view.purse.income
		fed=sim.clock
	return view.of("factory").is_empty() and view.of("builder").is_empty() or sim.clock-fed>DRY

func give_up_check():
	if not broke():
		hopeless=INF
		return
	if not sim.outmatched(team,SHARE):
		hopeless=INF
		return
	if hopeless==INF: hopeless=sim.clock
	elif sim.clock-hopeless>=DOOMED: sim.surrender(team)

# ---------- orders ----------
func may()->bool:
	while given and sim.clock-given[0]>60.: given.pop_front()
	return given.size()<int(cfg.apm) and sim.clock-last>=float(cfg.gap)

# queued: the shift-click that follows at once; it counts, but needs no pause of its own
func order(units:Array,o:Dictionary,queued:=false)->Dictionary:
	if not queued and not may(): return {"done":[],"reason":""}
	var free:Array=clear.allowed(units,o)
	if free.is_empty() and units: return {"done":[],"reason":""}
	units=free
	last=sim.clock
	given.append(sim.clock)
	count+=1
	if keep_log: log.append([snappedf(sim.clock,.01),o.type,units.size(),o.get("point",o.get("cell",o.get("what",""))),o.get("hull","")+o.get("gun","")])
	var t=Time.get_ticks_usec()
	var result=sim.orders.issue(team,units,o,queued)
	var spent=Time.get_ticks_usec()-t
	issuing+=spent
	if spent>by_order.get(o.type,[0,0])[0]: by_order[o.type]=[spent,units.size()]
	return result

# ---------- time ----------
func step(dt:float):
	if sim.winner>=0 or sim.out(team): return
	var started=Time.get_ticks_usec()
	issuing=0
	if focus: focus.step(dt)
	var t1=Time.get_ticks_usec()
	clear.step(dt)
	peaks["clear"]=maxi(peaks.get("clear",0),Time.get_ticks_usec()-t1)
	if eager:
		var t0=Time.get_ticks_usec()
		eager.step(dt)
		peaks["eager"]=maxi(peaks.get("eager",0),Time.get_ticks_usec()-t0)
	wait-=dt
	if phase>=PHASES.size() and wait<=0.:
		wait=float(cfg.think)
		phase=0
	if phase<PHASES.size():
		var name=PHASES[phase]
		var t=Time.get_ticks_usec()
		think(name)
		peaks[name]=maxi(peaks.get(name,0),Time.get_ticks_usec()-t)
		phase+=1
	else:
		# between decisions: the search for a building place, a cell at a time
		var t=Time.get_ticks_usec()
		if cost_steps%4:
			base.spots.work()
			peaks["spots"]=maxi(peaks.get("spots",0),Time.get_ticks_usec()-t)
		else:
			cover.work()
			peaks["cover"]=maxi(peaks.get("cover",0),Time.get_ticks_usec()-t)
	var spent=Time.get_ticks_usec()-started
	cost_total+=spent
	cost_peak=maxi(cost_peak,spent)
	issue_total+=issuing
	issue_peak=maxi(issue_peak,issuing)
	own_peak=maxi(own_peak,spent-issuing)
	if spent-issuing>4000: over[0]+=1
	if issuing>4000: over[1]+=1
	cost_steps+=1

# A lapse of attention: the household is forgotten for a while.
func lapsing()->bool:
	if sim.clock>=lapse_at:
		lapse_end=sim.clock+rng.randf_range(cfg.lapse_long[0],cfg.lapse_long[1])
		lapse_at=lapse_end+rng.randf_range(cfg.lapse_every[0],cfg.lapse_every[1])
	if sim.clock<lapse_end: tell("lapse",[lapse_end])
	return sim.clock<lapse_end

func think(what:String):
	if what=="look":
		view.refresh()
		judge()
		give_up_check()
		return
	# something may have fallen since the look
	view.seen=view.seen.filter(func(u): return u.alive)
	match what:
		"base": if not lapsing(): base.step()
		# the buildings of T3 think in the same turn: before that level the bot keeps the rhythm it had without them
		"study": if not lapsing() and not study.step(): late.step()
		"war": war.step()
		"produce": if not lapsing(): army.produce()
		"upgrades": if not R2Bot.step(self): army.upgrades()
