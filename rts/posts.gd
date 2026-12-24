extends RefCounted
# The buildings of a base that act by themselves: turrets shoot, radars listen. A "part" of the match: step(dt).
# Numbers and switches: rules.json, "turret" and "radar".
const LOOK=.3             # seconds between two looks round of a turret
const AIMED=.1            # radians off at which it fires
var sim
var rng=RandomNumberGenerator.new()
var blips=[]              # per side: what its radars heard lately, {at, time}. No kind and no name.
var tallies=[]            # per side: the last count of a radar that counts, {at, n, time}; {} none
const Senses=preload("res://rts/senses.gd")
signal heard(team:int,points:Array)

func _init(match_):
	sim=match_
	rng.seed=sim.fight.rng.seed+5
	for team in sim.sides.size():
		blips.append([])
		tallies.append({})

func step(dt:float):
	for list in blips:
		while not list.is_empty() and sim.clock-list[0].time>float(sim.traits.rule("radar").keep): list.pop_front()
	for u in sim.units.values():
		if not u.alive or u.progress<1.: continue
		if u.kind=="turret": turret(u,dt)
		elif u.kind=="radar": radar(u,dt)

# Out of the game, or without energy: a post stands dumb.
func dumb(u)->bool: return sim.out(u.team) or sim.purses[u.team].deficit()

# The half a building has been rebuilt with (tech.gd), "" for none, and what it gives.
func half(u)->String: return sim.works.tech.fit(u)
func gives(id:String)->Dictionary: return sim.works.tech.book[id].gives

# ---------- turrets ----------
func level(u)->int: return int(u.job.get("level",1))
func reach(u)->float:
	var cfg:Dictionary=sim.traits.rule("turret")
	return float(cfg.upgrade.range) if level(u)==2 else float(cfg.range)

# Where a shell would leave from towards this point: just outside the own walls, at the height of the barrel.
func clear(u,p:Vector2)->bool:
	var map=sim.stage.map
	var from:Vector2=u.at+u.at.direction_to(p)*(u.half+.4)
	var up:float=float(u.body.joint(level(u)).y)
	return not sim.field.blocked(Vector3(from.x,map.height_at(u.at)+up,from.y),Vector3(p.x,map.height_at(p)+1.2,p.y)).is_finite()

# May this turret fire at that: an enemy machine within reach, seen by the side, with nothing in the way.
func prey(u,t)->bool:
	if not t.alive or t.building() or not sim.hostile(u.team,t.team) or sim.out(t.team): return false
	if t.combat() and not t.body.alive: return false
	var p:Vector2=t.pos()
	return u.at.distance_to(p)<=reach(u) and sim.visible_to(u.team,t) and clear(u,p)

# The nearest tank; a worker only with no tank to shoot.
func choose(u):
	var best=INF
	var pick=null
	var far:float=reach(u)
	for t in sim.units.values():
		if t.building() or not sim.hostile(u.team,t.team): continue
		var d:float=u.at.distance_to(t.pos())+(0. if t.combat() else 1000.)
		if d>=best or u.at.distance_to(t.pos())>far or not prey(u,t): continue
		best=d
		pick=t
	return pick

func turret(u,dt:float):
	var j:Dictionary=u.job
	var cfg:Dictionary=sim.traits.rule("turret")
	if j.get("growing",0.)>0.:
		# no energy, no work on it
		if not sim.purses[u.team].deficit(): j.growing-=dt
		if j.growing<=0.:
			j.level=2
			u.body.set_level(2)
		return
	if not cfg.on or dumb(u): return
	j.cool=maxf(0.,j.get("cool",0.)-dt*sim.works.tech.speed(u))
	j.look=j.get("look",0.)-dt
	var t=sim.units.get(j.get("target",-1))
	if t==null or j.look<=0. or not prey(u,t):
		t=choose(u)
		j.target=t.id if t else -1
		j.look=LOOK
	if t==null: return
	var p:Vector2=t.pos()
	var want:float=atan2(p.x-u.at.x,p.y-u.at.y)
	var yaw:float=j.get("yaw",0.)
	var turn:float=float(cfg.turn)*dt
	j.yaw=wrapf(yaw+clampf(angle_difference(yaw,want),-turn,turn),-PI,PI)
	if not sim.blind: u.body.aim_at(sim.stage.place(p)+Vector3.UP*1.2)
	if j.cool>0. or absf(angle_difference(j.yaw,want))>AIMED: return
	# two guns fire by turns, each as often as the one
	j.cool=float(cfg.reload)/(2. if level(u)==2 else 1.)
	strike(u,t,rng.randf_range(cfg.damage[0],cfg.damage[1]))
	if not sim.blind:
		var mouth:Transform3D=u.body.shoot()
		var touch=sim.fight.fx.touch if sim.fight.fx else null
		if touch and sim.visible_to(sim.player,u):
			touch.blow("turret",mouth.origin,mouth.basis.z)
			if sim.visible_to(sim.player,t): touch.hit("turret",sim.stage.place(p)+Vector3.UP*.9,mouth.basis.z,"armour")

# A turret rebuilt against light hulls or against heavy ones hits its own harder; workers are neither.
func against(u,t)->float:
	var id=half(u)
	if id=="" or not t.combat(): return 1.
	var light:bool=t.body.hull_type in sim.traits.rule("turret").light
	return 1.+float(gives(id).damage) if (id=="turret_light")==light else 1.

# Nobody earns experience for it and a turret earns none: a building has no levels.
func strike(u,t,amount:float):
	amount*=sim.height_damage(u.at,t.pos())*against(u,t)
	var stats:Dictionary=sim.works.stats[u.team]
	if t.combat():
		var was:float=t.body.hp
		sim.fight.damage(t.body,amount,null)
		var taken:float=was-t.body.hp
		stats.damage+=taken
		# the hull has taken it in battle all the same: it counts for its perk
		sim.works.tech.gather(t.team,t.body.hull_type,taken)
		if not t.body.alive: stats.killed+=1
	else:
		stats.damage+=sim.hurt(t,amount)
		if not t.alive: stats.killed+=1

# ---------- radars ----------
# How far this one hears; with `u` left out, a new one.
func ring(u=null)->float:
	var far:float=float(sim.traits.rule("radar").ring)
	return far*(1.+float(gives("radar_far").ring)) if u!=null and half(u)=="radar_far" else far
# Machines of the other side in the fog, inside a wide ring: a dot each, every few seconds.
func radar(u,dt:float):
	var j:Dictionary=u.job
	var cfg:Dictionary=sim.traits.rule("radar")
	if not cfg.on or dumb(u): return
	j.wait=j.get("wait",0.)-dt*sim.works.tech.speed(u)
	if j.wait>0.: return
	j.wait=float(cfg.every)
	var found=[]
	for t in sim.units.values():
		if not t.alive or not t.combat() or not sim.hostile(u.team,t.team) or sim.out(t.team): continue
		var p:Vector2=t.pos()
		if u.at.distance_to(p)<=ring(u) and not sim.visible_to(u.team,t): found.append(p)
	if found.is_empty(): return
	found.sort_custom(func(a,b): return a.distance_squared_to(u.at)<b.distance_squared_to(u.at))
	# the first after a long quiet is called out loud
	var news:bool=sim.clock-j.get("last",-1e9)>float(cfg.quiet)
	j.last=sim.clock
	var counted:bool=half(u)=="radar_count"
	var words="Радар: противник на подходе"
	if counted: words+=", машин %s"%rough_words(rough(found.size()))
	for team in sim.allies(u.team):
		if counted: tallies[team]={"at":found[0],"n":rough(found.size()),"time":sim.clock}
		for p in found: blips[team].append({"at":p,"time":sim.clock})
		heard.emit(team,found)
		if news: sim.alarm.emit(team,found[0],words)
	if not sim.blind: u.body.signal_caught(sim.stage.place(found[0]))

# Not the exact number: 2, 4, 7 or "ten and more".
static func rough(n:int)->int: return 2 if n<=2 else (4 if n<=5 else (7 if n<=9 else 10))
static func rough_words(n:int)->String: return "10 и больше" if n>=10 else "около %d"%n

# What the minimap of this side draws.
func blips_of(team:int)->Array: return blips[team]
# The count that goes with the dots, as long as they last.
func tally_of(team:int)->Dictionary:
	var q:Dictionary=tallies[team]
	return q if not q.is_empty() and sim.clock-q.time<=float(sim.traits.rule("radar").keep) else {}

# ---------- the outpost ----------
# Rebuilt: its land spreads anew and farther, or a plot of it is there at once. A second source of the same
# ground beside the first (senses.gd takes both away with the building): the plates already laid do not flicker.
func fitted(u):
	var id=half(u)
	if sim.territory==null or id=="": return
	var q=gives(id)
	sim.territory.add(-u.id,u.team,Senses.cells_under(u),float(q.cells),id=="outpost_plot",sim.traits.spread(u.team)*float(q.get("speed",1.)))
