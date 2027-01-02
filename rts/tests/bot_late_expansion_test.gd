extends "res://rts/tests/kit.gd"
# Short symmetric contract. R2-sized home stock, no whole matches. Hold B ON for the A comparison.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Rules=preload("res://rts/rules.gd")

func _initialize(): go.call_deferred()

func go():
	await stage()
	open("duel")
	ok("A is OFF without overlay",not sim.econ.k4.bot_late_expansion.on)
	ok("JSON overlay accepted",Rules.merge(Rules.all(),JSON.parse_string('{"economy":{"k4":{"bot_late_expansion":{"on":true,"teams":[0]}}}}'),"")=="")
	await close()
	for team in [0,1]:
		open("duel")
		Senses.headless(sim)
		check_side(team)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func pick(dep,u):
	var got:Array=dep.choose(u)
	return got[0] if got else null

func find_candidates(team:int,u,dep)->Array:
	var home=null
	var away=null
	var centre=null
	for pair in dep.ranked(team):
		var d=pair[1]
		if d.dead or pair[0]>=10000. or not dep.room(d,u) or not dep.spot(d,u).is_finite(): continue
		if d.endless and centre==null: centre=pair
		elif dep.home_ore(team,d) and home==null: home=pair
		elif not d.endless and not dep.home_ore(team,d) and away==null and d.at.distance_to(hq(team).at)<=d.at.distance_to(hq(1-team).at): away=pair
	return [home,away,centre]

func set_fraction(list:Array,value:float):
	# A controlled input to the threshold fixture, not a balance change or earnings.
	for d in list: d.left=float(d.full)*value

func check_side(team:int):
	var label="s%d "%team
	var dep=works.deposits
	var h=of("harvester",team)[0]
	var other=1-team
	issue([h],{"type":"stop"},false,team)
	# Use the currently implemented R2 normalization on both bases; keep other rules unchanged.
	dep.cfg.home_stock=1920.
	dep.stock_home()
	var homes=dep.list.filter(func(d): return dep.home_ore(team,d))
	var entries=find_candidates(team,h,dep)
	ok(label+"fixture: home, away and endless are reachable",homes.size()>0 and entries.all(func(p): return p!=null))
	if homes.is_empty() or entries.any(func(p): return p==null): return
	var home=entries[0][1]
	var away=entries[1][1]
	var centre=entries[2][1]
	var q:Dictionary=sim.econ.k4.bot_late_expansion
	var b:Dictionary=sim.econ.k4.bot_ore_visibility
	b.merge(JSON.parse_string('{"on":true,"teams":[]}'),true)
	dep.bold[team]=true
	dep.bold[other]=true
	dep.careful=true
	var known=homes.map(func(d): return d.at)
	known.append(away.at)
	known.append(centre.at)
	sim.explored=func(_team,p): return p in known
	var seen_enemy=[false]
	sim.sight=func(_team,_u): return seen_enemy[0]
	# The planner's View uses the real vision object; explicitly reveal the far positions in the fixture.
	sim.vision.reveal(team,away.at,2.,12.)
	sim.vision.reveal(team,centre.at,2.,12.)
	sim.vision.refresh()
	var bot=Bot.new(sim,team,"medium",7,"economy")
	var posts=bot.base.posts
	ok(label+"B fixed ON both computer seats",dep.bot_visibility_enabled(team) and dep.bot_visibility_enabled(other))
	var start=dep.known_home_stock(team)
	ok(label+"actual normalized home is 1920, not ready",absf(start.initial-1920.)<.01 and absf(start.remaining-1920.)<.01 and not dep.home_expansion_ready(team))
	# Rank the only candidates of these micro-fixtures explicitly, retaining actual map deposits/paths.
	dep.ranked_cache[team]=entries
	q.merge(JSON.parse_string('{"on":false,"teams":[%d]}'%team),true)
	ok(label+"A OFF: old outpost planner sees far ore too early",posts.far_ore()!=null)
	q.merge(JSON.parse_string('{"on":true,"teams":[%d]}'%other),true)
	ok(label+"parsed opposite mask remains OFF",not dep.bot_late_expansion_enabled(team) and posts.far_ore()!=null)
	q.merge(JSON.parse_string('{"on":true,"teams":[%d]}'%team),true)
	ok(label+"parsed selected seat only",dep.bot_late_expansion_enabled(team) and not dep.bot_late_expansion_enabled(other))
	ok(label+"full home: choose home, no far outpost",pick(dep,h)==home and posts.far_ore()==null)
	var front:Vector2=hq(team).get_meta("front")
	var enemy=sim.spawn_tank(other,["wasp","smoky",0,0],sim.field.settle(home.at+home.at.direction_to(hq(team).at)*12.,2.5),front)
	ok(label+"fixture: hostile tank near home ore",enemy!=null and enemy.pos().distance_to(home.at)<dep.WATCH)
	if enemy!=null:
		ok(label+"hidden threat does not force premature expansion",not sim.visible_to(team,enemy) and pick(dep,h)==home and posts.far_ore()==null)
		seen_enemy[0]=true
		ok(label+"visible threat: wait, not flee automatically to far ore",pick(dep,h)==null and posts.far_ore()==null)
		seen_enemy[0]=false
		ok(label+"hidden again: same allowed home route",pick(dep,h)==home)
	# Hidden change to a home deposit must not change the estimate until the player could inspect it.
	var amount:float=home.left
	known.erase(home.at)
	home.left=0.
	ok(label+"unexplored home remains conservatively full",absf(dep.known_home_stock(team).remaining-start.remaining)<.01)
	known.append(home.at)
	ok(label+"explored change is now available",absf(dep.known_home_stock(team).remaining-(start.remaining-amount))<.01)
	home.left=amount
	var enemy_ore=dep.list.filter(func(d): return dep.home_ore(other,d) and not dep.home_ore(team,d))[0]
	var enemy_left=enemy_ore.left
	enemy_ore.left=0.
	ok(label+"enemy home stock is not part of our decision",absf(dep.known_home_stock(team).remaining-start.remaining)<.01)
	enemy_ore.left=enemy_left
	# In this fixture all candidate home slots are occupied temporarily. No premature expansion.
	var old_users=home.users.duplicate()
	for i in dep.slots(home): home.users[-100-i]=home.at
	ok(label+"busy home slots: wait, even though far and centre explored",pick(dep,h)==null and posts.far_ore()==null)
	dep.ranked_cache[team]=[entries[0],entries[2]]
	ok(label+"infinite ore cannot bypass full home",pick(dep,h)==null)
	dep.ranked_cache[team]=entries
	b.on=false
	ok(label+"A independently ON: neither bold nor global auto_next=false can bypass",not dep.bot_visibility_enabled(team) and pick(dep,h)==null)
	dep.careful=false
	ok(label+"A independently ON even with careful disabled",pick(dep,h)==null)
	dep.careful=true
	b.on=true
	q.teams=JSON.parse_string('["%d"]'%team)
	ok(label+"invalid string mask is OFF and keeps B choice",not dep.bot_late_expansion_enabled(team) and pick(dep,h)==away)
	q.teams=JSON.parse_string('[%d,1.5]'%team)
	ok(label+"fraction mask fails closed",not dep.bot_late_expansion_enabled(team))
	q.teams=JSON.parse_string('[%d]'%team)
	dep.bold.erase(team)
	ok(label+"human unchanged with both rules ON",not dep.bot_late_expansion_enabled(team) and pick(dep,h)==away)
	dep.bold[team]=true
	# An inherited named rally cannot bypass the threshold, and the same ordinary retry resumes at home.
	var bank=[purse(team).minerals,purse(team).elements]
	issue([h],{"type":"gather","point":away.at},false,team)
	works.harvest.step(h,.04)
	ok(label+"far named rally blocked, idle and 3s retry",h.order.type=="idle" and h.order.get("dep")==null and h.job.dep==null and h.job.auto and is_equal_approx(h.job.retry,3.))
	home.users=old_users.duplicate()
	works.harvest.step(h,1.)
	works.harvest.step(h,1.)
	ok(label+"no spurious route before retry expires",h.order.type=="idle" and h.job.dep==null)
	works.harvest.step(h,1.1)
	ok(label+"freed home slot resumes automatic work",h.job.dep==home and h.job.state=="to ore")
	issue([h],{"type":"stop"},false,team)
	# Threshold is relative to actual initial known home stock.
	set_fraction(homes,.101)
	ok(label+"10.1 percent remaining: still closed",not dep.home_expansion_ready(team) and posts.far_ore()==null)
	set_fraction(homes,.10)
	ok(label+"at 10 percent (192 raw): threshold opens",absf(dep.known_home_stock(team).remaining-192.)<.01 and dep.home_expansion_ready(team) and posts.far_ore()!=null)
	set_fraction(homes,.09)
	ok(label+"below threshold: worker still prefers open home, but can expand",dep.home_expansion_ready(team) and pick(dep,h)==home)
	for i in dep.slots(home): home.users[-100-i]=home.at
	ok(label+"below threshold and full slots: choose explored far",pick(dep,h)==away)
	issue([h],{"type":"gather","point":away.at},false,team)
	works.harvest.step(h,.04)
	ok(label+"actual worker seeks allowed far deposit",h.job.dep==away and h.job.state=="to ore")
	issue([h],{"type":"stop"},false,team)
	dep.ranked_cache[team]=[entries[2]]
	ok(label+"normal late centre is available only now",pick(dep,h)==centre)
	# Fully empty home; no explored far choice still waits, not bold. Newly known centre recovers.
	set_fraction(homes,0.)
	known.erase(centre.at)
	ok(label+"empty home opens threshold, not unexplored ore",dep.home_expansion_ready(team) and pick(dep,h)==null)
	issue([h],{"type":"gather"},false,team)
	works.harvest.step(h,.04)
	ok(label+"empty and no explored ore: automatic idle retry",h.order.type=="idle" and h.job.auto and is_equal_approx(h.job.retry,3.))
	known.append(centre.at)
	works.harvest.step(h,3.1)
	ok(label+"explored centre resumes without new order",h.job.dep==centre and h.job.state=="to ore")
	ok(label+"planner and harvester made no free mineral or element",purse(team).minerals==bank[0] and purse(team).elements==bank[1])
	issue([h],{"type":"stop"},false,team)
	home.users=old_users.duplicate()
	bot.part_over()
