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
const K4TechPlan=preload("res://rts/bot/k4_tech_plan.gd")
const P12HardFlags=preload("res://rts/bot/k4_hard_flags.gd")
const P12Adaptive=preload("res://rts/bot/p12_adaptive_rush.gd")
const P12Basic=preload("res://rts/bot/p12_basic_hard.gd")
const P13Door=preload("res://rts/bot/p13_worker_door.gd")
const P13Rush=preload("res://rts/bot/p13_rush_group.gd")
const P14=preload("res://rts/bot/p14_recovery.gd")
const SRules=preload("res://rts/s_rules.gd")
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
var k4_registered=false
var tech_progression=null
var p12_rush_active:bool=false
var p12_adaptive=null
var p12_basic=null
var p13_door=null
var p13_rush=null
var p14=null
var p12_gone_hook:Callable
var k4_flow=[]          # capped sample window; only enabled HARD economy writes it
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
# Optional, read-only hooks installed only by botwar diagnostics.
var diagnostic_note:Callable
var diagnostic_order:Callable
static var mute=false
func tell(topic:String,data:Array):
	if not mute: mind[topic]=[sim.clock,data]
	if diagnostic_note.is_valid(): diagnostic_note.call(topic,data)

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
	p12_rush_active=P12HardFlags.active(sim.econ,"p12_one_base_rush",level,team,sim.sides.size())
	if not p12_rush_active and P12HardFlags.active(sim.econ,"p12_adaptive_rush_v1",level,team,sim.sides.size()):
		p12_adaptive=P12Adaptive.new()
		p12_rush_active=true
	if SRules.lab_tiers(sim.econ) and P12HardFlags.active(sim.econ,"p12_basic_hard",level,team,sim.sides.size()):
		p12_basic=P12Basic.new(seed_,team,sim.econ.k4.p12_basic_hard)
		p12_basic.saved_builders=int(cfg.get("builders",1))
		p12_rush_active=p12_basic.early();p12_adaptive=p12_basic.adaptive if p12_basic.plan=="rush" else null
	if p12_rush_active: cfg["builders"]=1
	rng.seed=hash([seed_,team,level])
	choose_style(("rush" if p12_basic.plan=="rush" else "economy") if p12_basic!=null else (style_ if style_ in STYLES else STYLES[rng.randi()%STYLES.size()]))
	fed=sim.clock
	view=View.new(sim,team)
	base=Base.new(self)
	if SRules.lab_tiers(sim.econ) and level=="hard":
		var optional=P14.new(self)
		if optional.live():p14=optional
	if p12_basic!=null: base.expansion=p12_basic.expansion if p12_basic.plan=="bases" else null
	army=Army.new(self)
	war=War.new(self)
	if p12_basic!=null or p12_adaptive!=null:
		p12_gone_hook=(p12_basic.adaptive if p12_basic!=null else p12_adaptive).gone.bind(self)
		sim.unit_gone.connect(p12_gone_hook)
	cover=Cover.new(self)
	study=Study.new(self)
	if cfg.has("eager"): eager=Eager.new(self)
	if cfg.has("focus"): focus=Focus.new(self)
	late=Late.new(self)
	clear=Clear.new(self)
	if p12_basic!=null and P12HardFlags.active(sim.econ,"p13_rush_group",level,team,sim.sides.size()):p13_rush=P13Rush.new()
	if p12_basic!=null and P12HardFlags.active(sim.econ,"p13_worker_door",level,team,sim.sides.size()):
		p13_door=P13Door.new(self)
		sim.works.deposits.door_filters[team]=p13_door
	if not p12_rush_active and K4TechPlan.plan_enabled(self): tech_progression=K4TechPlan.new(self)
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
	if p13_door!=null:
		sim.works.deposits.door_filters.erase(team);p13_door.close();p13_door=null
	if p12_gone_hook.is_valid() and sim.unit_gone.is_connected(p12_gone_hook): sim.unit_gone.disconnect(p12_gone_hook)
	p12_gone_hook=Callable()
	if tech_progression!=null:
		tech_progression.close()
		tech_progression=null
	base.posts.end_center()
	if k4_registered: sim.works.deposits.controller_levels.erase(team)
	for q in [base,base.spots,base.posts,army,cover,war,study,eager,focus,late,clear]:
		if q!=null: q.bot=null
	war.grab.war=null

static func join(match_,team_:int,level_:String,seed_:=0,style_:=""):
	var bot=load("res://rts/bot/bot.gd").new(match_,team_,level_,seed_,style_)
	match_.parts.append(bot)
	match_.works.deposits.bold[team_]=true
	var rk:Dictionary=match_.econ.get("k4",{})
	for key in ["bot_ore_visibility","bot_late_expansion","p11_expansion"]:
		var q:Dictionary=rk.get(key,{})
		if q.get("hard_only",false) and q.get("on",false):
			match_.works.deposits.controller_levels[team_]=bot.level
			bot.k4_registered=true
			break
	bot.base.posts.sync_center()
	return bot

func choose_style(name:String):
	if p12_rush_active: name="rush"
	if sim.diagnostic_predicate((name==style),team,"bot:121:1"): return
	style=name
	styles.append([snappedf(sim.clock,.1),name])
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("style_selected",team,"Bot.choose_style",{"style":name})

# ---------- the numbers of the plan ----------
func plan(key:String):
	var s=book.styles[style]
	var tier:int=view.purse.tier
	match key:
		"harvesters": return int(mini(int(cfg.harvesters),int(s.harvesters)))
		"separators":
			if sim.diagnostic_predicate((R2.on(sim.econ)),team,"bot:132:3"): return R2Bot.separators(self)
			var n=mini(int(cfg.separators),int(s.separators))
			# raw piles up in the separators: one more
			if sim.diagnostic_predicate((cfg.smart and tier>=2 and view.done("separator").any(func(u): return u.job.store>400.)),team,"bot:135:3"): n=mini(int(cfg.separators),n+1)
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
	if sim.diagnostic_predicate((not war.threats().is_empty()),team,"bot:149:1"): alarmed=sim.clock
	if sim.diagnostic_predicate((sim.clock>=float(q.latest)),team,"bot:150:1"): return true
	if sim.diagnostic_predicate((sim.clock-alarmed<float(q.quiet)),team,"bot:151:1"):
		tell("t2",["quiet",float(q.quiet)-(sim.clock-alarmed)])
		return false
	var s=book.styles[styles[0][1]]      # the character it began with: rush, economy and tech stay apart
	var mine=view.of("tank")
	if sim.diagnostic_predicate((view.known_power()>war.power(mine)*float(q.outgunned)),team,"bot:156:1"):
		tell("t2",["outgunned",war.power(mine),view.known_power()])
		return false
	if sim.diagnostic_predicate((s.get("t2_after_wave",false) and war.waves==0),team,"bot:159:1"):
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
	if sim.diagnostic_predicate((not cfg.smart or not q.on or ceiling()<2 or view.purse.tier>=2),team,"bot:173:1"): return false
	if sim.diagnostic_predicate((sim.clock<float(q.latest) or sim.clock>=float(q.latest)+float(q.storm) or sim.clock-alarmed>=float(q.quiet)),team,"bot:174:1"): return false
	return view.purse.minerals<float(sim.econ.tier.research["2"].minerals)+float(q.spare)

func tier_target()->int:
	if p12_basic!=null and p12_basic.weak(): return view.purse.tier
	if p12_rush_active: return 1
	var s=book.styles[style]
	var slow=1. if cfg.smart else 1.7
	var t=1
	if sim.diagnostic_predicate((cfg.smart and book.t2.on),team,"bot:181:1"):
		if sim.diagnostic_predicate((view.purse.tier>=2 or t2_ready()),team,"bot:182:2"): t=2
	elif sim.diagnostic_predicate((sim.clock>=float(s.t2)*slow),team,"bot:183:1"): t=2
	if sim.diagnostic_predicate((sim.clock>=float(s.t3)*slow),team,"bot:184:1"): t=3
	if sim.diagnostic_predicate((eager and eager.hurry()),team,"bot:185:1"): t=maxi(t,view.purse.tier+1)
	# never above the ceiling of the wave: nothing is saved or waited for that cannot be had
	var target=mini(t,mini(int(cfg.tier),ceiling()))
	if tech_progression!=null: target=tech_progression.clamp_hq(target)
	return sim.diagnostic_choice(target,team,"Bot.tier_target",{"unclamped":t,"current":view.purse.tier,"style":style})
func ceiling()->int: return 1 if p12_rush_active else Economy.top(sim.econ)

# The medium level answers what it has seen.
func judge():
	if war.k4_faction!=null: war.k4_faction.announce(war)
	if war.k4_intel!=null: war.K4Field.observe(war)
	if sim.diagnostic_predicate((not cfg.smart or sim.clock-judged<20.),team,"bot:192:1"): return
	judged=sim.clock
	if sim.diagnostic_predicate((sim.clock<90.),team,"bot:194:1"): return
	if war.k4_intel!=null:
		war.K4Field.style(war)
		return
	var mine=war.power(view.of("tank"))
	var theirs=view.known_power()
	var seen=view.foe_buildings()
	var separators=seen.filter(func(b): return b.kind=="separator").size()
	var factories=seen.filter(func(b): return b.kind=="factory").size()
	var high=view.ghosts.values().any(func(g): return g.kind=="tank" and g.value>=17.)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("style_judge",team,"Bot.judge",{"own_power":mine,"known_enemy_power":theirs,"known_separators":separators,"known_factories":factories,"high_value_ghost":high,"tier":view.purse.tier,"style_before":style,"scouted":war.scouted,"ghosts":view.ghosts})
	if sim.diagnostic_predicate((theirs>mine*1.35 and theirs>40.),team,"bot:201:1"): choose_style("economy")          # outgunned: hold and grow
	elif sim.diagnostic_predicate((high and view.purse.tier<2 and ceiling()>1),team,"bot:202:1"): choose_style("tech")
	elif sim.diagnostic_predicate((war.scouted and theirs<mine*(float(book.t2.weak) if book.t2.on else .4) and (theirs>0. or not book.t2.on) and sim.clock<420.),team,"bot:203:1"): choose_style("rush")
	elif sim.diagnostic_predicate((separators>=2 and factories<2 and sim.clock<360.),team,"bot:204:1"): choose_style("rush")
	elif sim.diagnostic_predicate((factories>=2 and style=="rush"),team,"bot:205:1"): choose_style("tech")

# ---------- giving up ----------
# Nothing to rebuild with (no factory and no builder, or two minutes without income) and less than a fifth of the
# strongest rival's army, for a minute on end. With an ally still in strength the side fights on.
const DRY=120.
const DOOMED=60.
const SHARE=.2
func broke()->bool:
	if sim.diagnostic_predicate((view.purse.income>earned_+.5),team,"bot:214:1"):
		earned_=view.purse.income
		fed=sim.clock
	if p14!=null and p14.on("p14_observed_surrender"):
		var ok:bool=p14.recoverable(self)
		var old:bool=view.of("factory").is_empty() and view.of("builder").is_empty() or sim.clock-fed>DRY
		if old==ok: tell("p14_surrender",["kept_by_p14" if ok else "broke_by_p14_only"])      # note 445
		return not ok
	return view.of("factory").is_empty() and view.of("builder").is_empty() or sim.clock-fed>DRY

func give_up_check():
	if sim.diagnostic_predicate((not broke()),team,"bot:220:1"):
		hopeless=INF
		return
	var outmatched:bool=p14.observed_outmatched(self,SHARE) if p14!=null and p14.on("p14_observed_surrender") else sim.outmatched(team,SHARE)
	if p14!=null and p14.on("p14_observed_surrender") and outmatched!=sim.outmatched(team,SHARE): tell("p14_surrender",["weaker_seen_only" if outmatched else "weaker_in_truth_only"])      # note 445
	if sim.diagnostic_predicate((not outmatched),team,"bot:223:1"):
		hopeless=INF
		return
	if sim.diagnostic_predicate((hopeless==INF),team,"bot:226:1"): hopeless=sim.clock
	elif sim.diagnostic_predicate((sim.clock-hopeless>=DOOMED),team,"bot:227:1"): sim.surrender(team)

# ---------- orders ----------
func may()->bool:
	while sim.diagnostic_predicate((given and sim.clock-given[0]>60.),team,"bot:231:1"): given.pop_front()
	var allowed:bool=given.size()<int(cfg.apm) and sim.clock-last>=float(cfg.gap)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("apm_gate",team,"Bot.may",{"allowed":allowed,"recent_orders":given.size(),"apm_limit":cfg.apm,"last":last,"gap":cfg.gap})
	return allowed

# queued: the shift-click that follows at once; it counts, but needs no pause of its own
func order(units:Array,o:Dictionary,queued:=false)->Dictionary:
	if not sim.diagnostic_full.is_valid(): return order_actual(units,o,queued)
	var old=sim.diagnostic_bot_attempt_id
	sim.diagnostic_bot_attempt_serial+=1
	sim.diagnostic_bot_attempt_id=sim.diagnostic_bot_attempt_serial
	sim.diagnostic_event("bot_order_attempt",team,"Bot.order",{"units":units.map(func(u): return u.id),"command":sim.diagnostic_command(o),"queued":queued})
	var result=order_actual(units,o,queued)
	sim.diagnostic_event("bot_order_outcome",team,"Bot.order",{"accepted":result.done.map(func(u): return u.id),"reason":result.reason})
	sim.diagnostic_bot_attempt_id=old
	return result

func order_actual(units:Array,o:Dictionary,queued:=false)->Dictionary:
	var before={}
	if sim.diagnostic_predicate((diagnostic_order.is_valid()),team,"bot:237:1"): before={"minerals":view.purse.minerals,"elements":view.purse.elements,"energy_used":view.purse.used(),"energy_supply":view.purse.supply()}
	if sim.diagnostic_predicate((not queued and not may()),team,"bot:238:1"):
		var refused={"done":[],"reason":""}
		if sim.diagnostic_predicate((diagnostic_order.is_valid()),team,"bot:240:2"): diagnostic_order.call(units,o,queued,refused,"apm",before)
		return refused
	var requested=units
	var free:Array=clear.allowed(units,o)
	if p13_door!=null:free=p13_door.command_units(free,o)
	if war.k4_care!=null:
		var before_care=free
		free=war.k4_care.allowed(free,o,clear.mine)
		if free.size()!=before_care.size(): tell("k4_care_reserved",[o.type,before_care.map(func(u):return u.id),free.map(func(u):return u.id)])
	if sim.diagnostic_predicate((free.is_empty() and units),team,"bot:244:1"):
		var refused={"done":[],"reason":""}
		if sim.diagnostic_predicate((diagnostic_order.is_valid()),team,"bot:246:2"): diagnostic_order.call(requested,o,queued,refused,"clear",before)
		return refused
	units=free
	last=sim.clock
	given.append(sim.clock)
	count+=1
	if sim.diagnostic_predicate((keep_log),team,"bot:252:1"): log.append([snappedf(sim.clock,.01),o.type,units.size(),o.get("point",o.get("cell",o.get("what",""))),o.get("hull","")+o.get("gun","")])
	var t=Time.get_ticks_usec()
	var actor=sim.diagnostic_actor
	if sim.diagnostic_full.is_valid(): sim.diagnostic_actor="bot"
	if war.k4_care!=null: war.k4_care.own_issue=true
	var result=sim.orders.issue(team,units,o,queued)
	if war.k4_care!=null: war.k4_care.own_issue=false
	if sim.diagnostic_full.is_valid(): sim.diagnostic_actor=actor
	var spent=Time.get_ticks_usec()-t
	issuing+=spent
	if sim.diagnostic_predicate((spent>by_order.get(o.type,[0,0])[0]),team,"bot:257:1"): by_order[o.type]=[spent,units.size()]
	if sim.diagnostic_predicate((diagnostic_order.is_valid()),team,"bot:258:1"): diagnostic_order.call(requested,o,queued,result,"",before)
	return result

# ---------- time ----------
func step(dt:float):
	if sim.diagnostic_predicate((sim.winner>=0 or sim.out(team)),team,"bot:263:1"): return
	var started=Time.get_ticks_usec()
	issuing=0
	if sim.diagnostic_predicate((focus),team,"bot:266:1"): focus.step(dt)
	var t1=Time.get_ticks_usec()
	clear.step(dt)
	peaks["clear"]=maxi(peaks.get("clear",0),Time.get_ticks_usec()-t1)
	if sim.diagnostic_predicate((eager),team,"bot:270:1"):
		var t0=Time.get_ticks_usec()
		eager.step(dt)
		peaks["eager"]=maxi(peaks.get("eager",0),Time.get_ticks_usec()-t0)
	wait-=dt
	if sim.diagnostic_predicate((phase>=PHASES.size() and wait<=0.),team,"bot:275:1"):
		wait=float(cfg.think)
		phase=0
	if sim.diagnostic_predicate((phase<PHASES.size()),team,"bot:278:1"):
		var name=PHASES[phase]
		var t=Time.get_ticks_usec()
		think(name)
		peaks[name]=maxi(peaks.get(name,0),Time.get_ticks_usec()-t)
		phase+=1
	else:
		# between decisions: the search for a building place, a cell at a time
		var t=Time.get_ticks_usec()
		if sim.diagnostic_predicate((cost_steps%4),team,"bot:287:2"):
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
	if sim.diagnostic_predicate((spent-issuing>4000),team,"bot:299:1"): over[0]+=1
	if sim.diagnostic_predicate((issuing>4000),team,"bot:300:1"): over[1]+=1
	cost_steps+=1

# A lapse of attention: the household is forgotten for a while.
func lapsing()->bool:
	if sim.diagnostic_predicate((sim.clock>=lapse_at),team,"bot:305:1"):
		lapse_end=sim.clock+rng.randf_range(cfg.lapse_long[0],cfg.lapse_long[1])
		lapse_at=lapse_end+rng.randf_range(cfg.lapse_every[0],cfg.lapse_every[1])
	if sim.diagnostic_predicate((sim.clock<lapse_end),team,"bot:308:1"): tell("lapse",[lapse_end])
	return sim.clock<lapse_end

func think(what:String):
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("policy_phase",team,"Bot.think",{"phase":what})
	if sim.diagnostic_predicate((what=="look"),team,"bot:312:1"):
		view.refresh()
		if p14!=null:p14.sample(self)
		if p13_door!=null:p13_door.observe()
		if p12_basic!=null:
			p12_basic.refresh(self)
			if tech_progression==null and not p12_rush_active and not p12_basic.weak() and K4TechPlan.plan_enabled(self):tech_progression=K4TechPlan.new(self)
		else:judge()
		if tech_progression!=null: tech_progression.refresh()
		give_up_check()
		return
	# something may have fallen since the look
	view.seen=view.seen.filter(func(u): return u.alive)
	match what:
		"base": if not lapsing(): base.step()
		# the buildings of T3 think in the same turn: before that level the bot keeps the rhythm it had without them
		"study": if not p12_rush_active and (p12_basic==null or not p12_basic.weak()) and not lapsing() and not study.step(): late.step()
		"war": war.step()
		"produce": if not lapsing(): army.produce()
		"upgrades": if not R2Bot.step(self) and not p12_rush_active and (p12_basic==null or not p12_basic.weak()): army.upgrades()
