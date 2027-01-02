extends "res://rts/tests/kit.gd"
# Isolated real-engine Duel scenario, not an outcome or comparison. Uses test setup to create staged own structures
# and industrial conditions. Decisions, faction access, orders, affordability and spending go through production code.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const Cap=preload("res://rts/bot/k4_capacity.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	for team in [0,1]:
		open("duel")
		Senses.headless(sim)
		check_team(team)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func check_team(team:int):
	var label="s%d "%team
	var p=purse(team)
	var b=Bot.join(sim,team,"hard",14,"economy")
	var m=Bot.join(sim,1-team,"medium",14,"economy")
	# No game ticks with either bot; only the real decisions named below are stepped.
	b.view.refresh(); m.view.refresh()
	var c=b.base.posts.center
	ok(label+"joined real hard and medium selection",c!=null and m.base.posts.center==null and not works.deposits.bot_late_expansion_enabled(1-team))
	if c==null: return
	c.refresh()
	ok(label+"full home refuses early center",c.closed and c.center==null)
	# Starting physical resources explicitly staged by the fixture; no policy may grant resources.
	rich(team,800.,70.)
	p.tier=2
	for kind in ["separator","powerplant","factory"]:
		var here=cell(kind,team)
		if here==Vector2i(-999,-999):
			ok(label+"legal setup cell "+kind,false); return
		put(team,kind,here)
	b.view.refresh()
	var left=p.minerals
	var e=p.elements
	# Fog knows the actual map in this scenario, not omniscient lookup by the tested bot.
	sim.vision.reveal(team,hq(team).at,120.,225.)
	sim.vision.refresh()
	for d in works.deposits.list:
		if not d.endless: d.left=0.
	sim.clock+=3.
	b.view.refresh(); c.refresh()
	ok(label+"real safe explored route and exhausted home request center",not c.closed and c.safe and c.wants_post(),"reason="+c.reason)
	if c.center==null or not c.safe: return
	var ore=c.center
	ok(label+"economy has not paid itself while reasoning",p.minerals==left and p.elements==e)
	ok(label+"no post: one fallback worker; remaining workers don't leak through auto picker",c.crew.size()==1)
	var permitted=b.view.of("harvester").filter(func(w): return c.permitted(w,ore))
	ok(label+"real building planner chooses center outpost",b.base.posts.wanted()=="outpost" and b.base.next_type()=="outpost")
	if permitted.is_empty(): return
	b.war.scout=b.view.of("tank")[0].id # reserve the only fighting machine for scouting, so next order is gather
	var did=c.step(b.war)
	var worker=permitted[0]
	ok(label+"real HARD issues named gather on actual center ore",did and worker.order.type=="gather" and worker.order.get("dep")==ore)
	b.war.scout=-1
	var at:Vector2=b.base.posts.anchor("outpost")
	var pc=cell("outpost",team,at)
	ok(label+"actual legal outpost footprint close to center",pc!=Vector2i(-999,-999) and works.build.centre(pc).distance_to(ore.at)<c.POST)
	if pc==Vector2i(-999,-999): return
	# Cached position only bypasses the multiframe spot search, not legality, payment, builder or authority.
	b.base.picked["outpost"]=pc
	sim.clock+=3.; b.base.construct()
	var plans=works.build.plans.filter(func(q): return q.team==team and q.type=="outpost" and q.cell==pc)
	ok(label+"autonomous construction gave actual accepted paid plan",plans.size()==1 and absf(left-p.minerals-p.price("outpost"))<.001,"stage="+b.base.stage+" balance="+str(p.minerals))
	ok(label+"existing plan suppresses duplicate center outpost",not c.wants_post())
	# Let the actual builder drive, lay the site, and finish. Stop all unrelated policy decisions;
	# worker movement, ordered build/production, fog, pathing and economy continue normally.
	sim.parts.erase(b)
	sim.parts.erase(m)
	var spent_s=run(140.,func(): return works.finished(team,"outpost").size()>0)
	sim.parts.append(b)
	sim.parts.append(m)
	b.view.refresh(); sim.clock+=3.; c.refresh()
	var completed=works.finished(team,"outpost")
	ok(label+"actual builder completed this paid center post before time limit",not completed.is_empty(),"seconds="+str(snappedf(spent_s,.1))+" plans="+str(works.build.plans.size()))
	if completed.is_empty(): return
	var out=completed[0]
	ok(label+"two genuine workers considered for actual completed post",c.post==out and c.crew.size()==2)
	var frontline:Vector2=sim.field.settle(ore.at+ore.at.direction_to(hq(team).at)*(ore.r+18.),2.5)
	for n in 3:
		sim.spawn_tank(team,["wasp","smoky",0,0],sim.field.settle(frontline+Vector2(4.*n,0),2.),Vector2.RIGHT)
	b.view.refresh(); sim.clock+=3.; c.step(b.war)
	ok(label+"guard is actual subset of tanks, leaves home force",c.guards.size()>=1 and c.guards.size()<b.view.of("tank").size())
	# A ready opposing harvester is visible near the real contested center.
	var prey=sim.spawn_worker(1-team,"harvester",frontline+Vector2(0,3),Vector2.RIGHT)
	sim.vision.reveal(team,frontline,90.,55.); sim.vision.refresh()
	sim.clock+=3.; b.view.refresh(); c.step(b.war)
	var attacker=b.view.of("tank").filter(func(t): return c.guards.has(t.id) and t.order.type=="attack" and t.order.get("target")==prey)
	ok(label+"visible rival harvester actually targeted by local guard",not attacker.is_empty())
	# Stage a real red combatant near the crystal and a laden own worker at it. Verify the legal engine return order.
	var gpos:Vector2=sim.field.settle(ore.at+ore.at.direction_to(hq(team).at)*(ore.r+6.),2.5)
	var enemy=sim.spawn_tank(1-team,["wasp","smoky",0,0],gpos,Vector2.RIGHT)
	if enemy==null: ok(label+"actual hostile fixture spawn",false); return
	worker.m.p=gpos+Vector2(3,0)
	worker.job.load=40.
	sim.clock+=3.; b.view.refresh()
	var paid_before=p.minerals
	var e_before=p.elements
	did=false
	for attempt in 4:
		sim.clock+=3.; b.view.refresh()
		did=c.step(b.war) or did
		if worker.order.type=="return_cargo" and worker.order.get("dock",-1)==hq(team).id: break
	ok(label+"visible threat: loaded harvester really returns to own HQ preserving cargo",did and worker.order.type=="return_cargo" and worker.order.get("dock",-1)==hq(team).id and is_equal_approx(worker.job.load,40.),"last="+str(b.mind.get("k4_center_order",[])))
	ok(label+"no free minerals/elements or invented repair during defense",p.minerals==paid_before and p.elements==e_before)
	sim.damage_building(out,out.full*2.)
	sim.clock+=3.; b.view.refresh(); c.refresh()
	ok(label+"after post loss, do not rebuild while enemy guards the route",not out.alive and not c.wants_post() and not c.safe)
	enemy.m.p=hq(1-team).at
	if prey!=null and prey.alive: sim.hurt(prey,prey.full*5.)
	sim.clock+=maxf(c.NEWS,works.deposits.FEAR)+3.; sim.vision.reveal(team,ore.at,120.,225.); sim.vision.refresh(); b.view.refresh(); c.refresh()
	ok(label+"after actual post destruction, request retake when freshly safe",not out.alive and c.occupied_before.has(ore.at) and c.wants_post(),"reason="+c.reason)

