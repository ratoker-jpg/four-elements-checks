extends "res://rts/tests/kit.gd"
# The print of a match with no picture: places, health and dice of everybody, hashed step after step and printed every ten seconds. Two versions of the
# code that must play alike give the same lines. Also what a step costs. auto/run.ps1 trace [bots|crowd|big|march|night, comma separated]
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Maps=preload("res://rts/maps.gd")
const STEP=.04
const KITS=[["viking","twins"],["hunter","smoky"],["wasp","smoky"],["hunter","freeze"],["titan","thunder"],["hornet","railgun"],["viking","flamethrower"],["mammoth","vulcan"],["viking","isida"],["dictator","ricochet"],["hunter","shotgun"]]
func _initialize(): go.call_deferred()
func go():
	var parts=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	parts=Array(parts[0].split(",")) if parts else ["bots","crowd"]
	await stage()
	for p in parts:
		open("duel")
		Senses.headless(sim)
		var total=0
		if p=="bots":
			for t in 2: Bot.join(sim,t,"medium",3+t,["rush","tech"][t])
			total=play(p,240.)
		else:
			if p=="night": sim.day.mode="night"      # the shots are seen from afar
			if p=="march": march(50)
			else: crowd(50 if p in ["big","night"] else 22)
			total=play(p,40.)
		if p=="crowd": pieces()
		await close()
		print("COST ",p," ms a step ",snappedf(total/1000.,.001))
	print("END trace")
	quit()
func crowd(many:=22):
	for team in 2:
		var out=Vector2.from_angle(PI*team+.6)
		var side=out.orthogonal()
		for i in many:
			var k=KITS[i%KITS.size()]
			var u=sim.spawn_tank(team,[k[0],k[1],1,1],sim.field.settle(Vector2(14,14),4.)+out*(11.+5.*(i/5))+side*((i%5)-2.)*4.4,-out)
			if u: issue([u],{"type":"attack_move","point":Vector2(14,14)},false,team)
# Two armies sent across the map as two groups: the orders keep a group together.
func march(many:int):
	for team in 2:
		var out=Vector2.from_angle(PI*team+.6)
		var side=out.orthogonal()
		var mine=[]
		for i in many:
			var k=KITS[i%KITS.size()]
			var u=sim.spawn_tank(team,[k[0],k[1],1,1],sim.field.settle(out*(58.+5.*(i/8))+side*((i%8)-3.5)*4.4,4.),-out)
			if u: mine.append(u)
		issue(mine,{"type":"attack_move","point":sim.field.settle(-out*40.,4.)},false,team)
# The price of the pieces of a step, microseconds a unit, at the pace of the screen.
func pieces():
	var dt=1./120.
	var units=sim.fleet.units.filter(func(m): return m.tank!=null)
	var crews=sim.fight.crews.duplicate()
	var list={"water":func(): for m in units: sim.fleet.water.step(m,dt),
		"tick of a tank":func(): for m in units: m.tank.tick(dt),
		"contact":func(): for m in units: sim.fleet.contact(m,dt),
		"place":func(): for m in units: sim.fleet.place(m),
		"drive, all of it":func(): for m in units: sim.fleet.drive(m,dt),
		"think of a driver":func(): for m in units: sim.fleet.think(m),
		"thermal":func(): for c in crews: sim.fight.thermal(c,dt),
		"update of a crew":func():
			for c in crews:
				c.look=1.
				sim.fight.update(c,dt),
		"fire_at":func(): for c in crews: if c.foe: sim.fight.fire_at(c,c.foe,false,false,dt),
		"choose":func(): for c in crews: sim.fight.choose(c),
		"think of a crew":func(): for c in crews: sim.fight.think(c),
		"orders":func(): for u in sim.units.values(): sim.drill.tick(u,dt),
		"economy":func(): sim.works.step(dt),
		"veterans":func(): sim.works.veterans(),
		"produce":func(): sim.works.produce.step(dt)}
	for k in list:
		var t=Time.get_ticks_usec()
		for i in 40: list[k].call()
		print("COST piece ",k," us ",snappedf((Time.get_ticks_usec()-t)/40./units.size(),.1))

func play(title:String,seconds:float)->int:
	var spent=0
	var n=0
	var next=10.
	var worst=0
	var chain=0
	var each=[]              # microseconds of every step
	sim.prof.clear()
	while sim.clock<seconds and sim.winner<0:       # a match that is won stands still
		var t=Time.get_ticks_usec()
		sim.step(STEP)
		t=Time.get_ticks_usec()-t
		spent+=t
		worst=maxi(worst,t)
		each.append(t)
		n+=1
		var line=[chain]
		for u in sim.units.values(): line.append([u.id,u.team,u.pos(),u.hp(),u.xp,u.order.type,u.body.turret.rotation if u.c else 0,u.body.rotation if u.c else 0])
		chain=hash([line,sim.rng.state,sim.fleet.rng.state,sim.fight.rng.state])
		if sim.clock>=next-.001 or sim.winner>=0:
			next+=10.
			print("PASS trace ",title," ",roundi(sim.clock)," ",chain," units ",sim.units.size())
	print("COST ",title," worst step ms ",snappedf(worst/1000.,.1),", parts ms a step ",sim.prof.keys().map(func(k): return "%s %.3f"%[k,sim.prof[k]/1000./n]))
	each.sort()
	# other programs on the computer hardly touch these two
	print("COST ",title," ms a step, the best tenth ",snappedf(each[each.size()/10]/1000.,.01)," the middle ",snappedf(each[each.size()/2]/1000.,.01))
	return spent/n
