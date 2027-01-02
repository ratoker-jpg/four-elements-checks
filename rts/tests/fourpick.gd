extends SceneTree
# Headless check of "bot against bot" with three or four sides (brief 415): auto/run.ps1 check_fourpick -Limit 300
# The colour chosen for every side (and "random") reaches the match, and the watcher sees all of them.
const World=preload("res://rts/world.gd")
const Shell=preload("res://rts/ui/shell.gd")
const Look=preload("res://rts/ui/skin.gd")
const Rules=preload("res://rts/rules.gd")
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
const Capacity=preload("res://rts/bot/k4_capacity.gd")
const Support=preload("res://rts/bot/k4_tech_economy.gd")
const Plan=preload("res://rts/bot/k4_tech_plan.gd")
const T3=preload("res://rts/bot/k4_t3_support.gd")
var world
var shell
var dev
var Mind          # the reader of the bots, taken from the window: only the shell names its folder
var passed=0
var failed=0

func _initialize():
	create_timer(290.,true,false,true).timeout.connect(func():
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

# The colour of one side set by the arrows, as the owner does it.
func set_colour(i:int,faction:String):
	for k in 8:
		if dev.picks[i]==faction: return
		dev.act("colour:%d:1"%i)
func distinct(list:Array)->bool:
	var seen={}
	for f in list: seen[f]=true
	return seen.size()==list.size()

# The Hard skills of profile C a side does not have: [] when every one of them is on for it.
func missing(b):          # untyped: a broken call gives null, not a clean empty list
	var sim=b.sim
	var out_=[]
	for key in ["hard_strategy_v1","hard_formation_v1","hard_care_v1","hard_factions_v1"]:
		if not Flags.active(sim.econ,key,b.level,b.team,sim.sides.size()): out_.append(key)
	for key in ["bot_capacity","bot_opening","bot_field_support","bot_research_access","bot_center","bot_center_late_recovery","bot_center_finite_recheck"]:
		if not Capacity.enabled(b,key): out_.append(key)
	for key in ["turret","shield","reactor","market"]:
		if not T3.active(b,key): out_.append("t3 "+key)
	if not Support.enabled(b): out_.append("tech economy")
	if not Plan.plan_enabled(b): out_.append("tech plan")
	if not sim.works.deposits.bot_visibility_enabled(b.team): out_.append("ore visibility")
	if not sim.works.deposits.bot_late_expansion_enabled(b.team): out_.append("late expansion")
	return out_

func started():
	dev.act("bots")
	if dev.confirm_bots_until: dev.act("bots")        # a match of your own is closed only on the second press
	var till=Time.get_ticks_msec()+120000
	while (dev.session==null or not dev.observer) and Time.get_ticks_msec()<till: await process_frame
	await frames(20)

# What the match took of the window.
func check(title:String,want:Array,allied:bool):
	var sim=dev.session.sim
	var got:Array=sim.sides.map(func(q): return q.faction)
	ok(title+": sides",got.size()==want.size(),str(got))
	ok(title+": chosen colours, no two alike",range(want.size()).all(func(i): return want[i]=="random" or got[i]==want[i]) and distinct(got),str(want)+" -> "+str(got))
	ok(title+": panels and names in these colours",Look.sides==got and range(got.size()).all(func(n): return Mind.team_name(sim,n)==Look.TITLES[got[n]]),str(Look.sides))
	var wrong=sim.units.values().filter(func(u): return u.combat() and u.body.faction_color!=got[u.team])
	var tanks=sim.units.values().filter(func(u): return u.combat()).size()
	ok(title+": tanks in the colour of their side",wrong.is_empty(),"%d tanks, %d wrong"%[tanks,wrong.size()])
	var bots=Mind.all(sim)
	ok(title+": a hard bot at every side",bots.size()==got.size() and bots.all(func(b): return b.level=="hard"),str(bots.map(func(b): return [b.team,b.level])))
	var off=bots.map(func(b): return [b.team,missing(b)]).filter(func(q): return not (q[1] is Array and q[1].is_empty()))
	ok(title+": every Hard skill of profile C at every side",off.is_empty(),str(off))
	ok(title+": profile C",Rules.profile=="c",Rules.profile)
	if allied: ok(title+": two against two",not sim.hostile(0,1) and not sim.hostile(2,3) and sim.hostile(0,2))
	else: ok(title+": every side for itself",range(1,got.size()).all(func(n): return sim.hostile(0,n)))
	# the watcher: all at once, then by the eyes of each side
	ok(title+": watcher starts at all",dev.observer and dev.eyes<0 and sim.eyes_open)
	ok(title+": a key for every side and for all",dev.watch_keys().size()==got.size()+1,str(dev.watch_keys().map(func(k): return k[1])))
	var hidden=sim.units.values().filter(func(u): return not u.body.visible)
	ok(title+": nothing hidden from the watcher",hidden.is_empty(),"%d hidden of %d"%[hidden.size(),sim.units.size()])
	var seen=[]
	for n in got.size():
		dev.act("watch:%d"%n)
		await frames(3)
		if dev.session.selection.team==n and dev.eyes==n and Look.sides[Look.me]==got[n]: seen.append(n)
	ok(title+": the eyes of every side",seen.size()==got.size(),str(seen))
	dev.act("watch:all")
	await frames(3)
	ok(title+": back to all",dev.eyes<0 and sim.eyes_open)
	ok(title+": the bots think for each side",range(got.size()).all(func(n):
		dev.thinker=n
		return dev.rows().size()>3))

func go():
	world=World.new()
	root.add_child(world)
	shell=Shell.new()
	root.add_child(shell)
	shell.start(world,false)
	dev=shell.dev
	Mind=dev.Mind
	await frames(3)
	var seats=shell.lobby.seats.duplicate(true)
	var rules=str(shell.options.rules)
	dev.act("window")
	dev.act("tab:bots")
	var guard=0
	while dev.map_id!="four" and guard<40:
		dev.act("map:1")
		guard+=1
	ok("map for four is offered",dev.map_id=="four" and dev.seats_of_map()==4)
	dev.act("rules:1" if dev.rules_of_bots()!="c" else "rules:2")
	ok("rules: the switch goes to profile C",dev.rules_of_bots()=="c")
	for i in 4:
		dev.act("level:%d:1"%i)
	ok("levels: all four hard",dev.levels==["hard","hard","hard","hard"],str(dev.levels))
	# the arrows never give a colour another side holds
	set_colour(0,"green")
	set_colour(1,"cyan")
	var offered=[]
	for k in 8:
		dev.act("colour:2:1")
		offered.append(dev.picks[2])
	ok("colours: a taken one is not offered",not "green" in offered and not "cyan" in offered and "random" in offered and "yellow" in offered and "purple" in offered,str(offered))
	var clean=true
	var drawn={}
	set_colour(2,"random")
	for k in 60:
		var d=dev.dealt(4)
		clean=clean and d[0]=="green" and d[1]=="cyan" and distinct(d) and d.all(func(f): return f in Look.FACTIONS)
		drawn[d[2]]=true
	ok("random: only from the colours left, both of them come up",clean and drawn.size()==2,str(drawn.keys()))
	var rows=dev.rows().filter(func(r): return r[0]=="duo")
	ok("window: a colour and a level for each side",rows.size()==4 and rows[0][1][0]=="Зелёные" and rows[2][1][0]=="случайно" and rows[0][2][0]=="сложный",str(rows))

	await started()
	await check("ffa",["green","cyan","random","random"],false)
	# two against two, other colours, the first two are the allies
	dev.settings=true
	while dev.bot_mode!="2x2": dev.act("mode:1")
	for i in 4: dev.picks[i]="random"
	set_colour(0,"purple")
	set_colour(1,"yellow")
	set_colour(2,"green")
	set_colour(3,"cyan")
	await started()
	await check("2x2",["purple","yellow","green","cyan"],true)
	# one against one: green against cyan
	dev.settings=true
	while dev.bot_mode!="1x1": dev.act("mode:1")
	set_colour(0,"green")
	set_colour(1,"cyan")
	await started()
	await check("1x1",["green","cyan"],false)
	ok("the lobby of the player is as it was",shell.lobby.seats==seats and str(shell.options.rules)==rules,str(shell.lobby.seats.map(func(q): return q.faction)))
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
