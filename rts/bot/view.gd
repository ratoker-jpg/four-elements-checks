extends RefCounted
# The only window of the bot on the world. Its own things, what its side sees now (sim.visible_to), what it
# remembers (vision.remembered) and what every player knows: the map and who has fallen. Nothing else in rts/bot/
# may ask the match about units.
var sim
var team:int
var purse
var own={}               # kind -> [units]
var seen=[]              # enemy units in sight now
var friends=[]           # buildings and harvesters of the allies
var ghosts={}            # id -> {value, pos, kind, team, time}: enemies seen before
var walls={}             # team -> [share of its headquarters left, when it was seen so]
const FORGET=100.

func _init(match_,team_:int):
	sim=match_
	team=team_
	purse=sim.purses[team]

func now()->float: return sim.clock
func daylight()->float: return sim.daylight      # everybody sees the sky

func refresh():
	own={}
	for u in sim.units_of(team):
		if not own.has(u.kind): own[u.kind]=[]
		own[u.kind].append(u)
	seen=sim.units.values().filter(func(u): return u.alive and sim.hostile(team,u.team) and not sim.out(u.team) and sim.visible_to(team,u))
	friends=sim.units.values().filter(func(u): return u.alive and u.team!=team and not sim.hostile(team,u.team) and (u.building() or u.kind=="harvester") and sim.visible_to(team,u))
	var here={}
	for u in seen:
		here[u.id]=true
		if u.building():
			if u.kind=="hq": walls[u.team]=[u.hp_left/u.full,now()]
		else: ghosts[u.id]={"value":value(u),"pos":u.pos(),"kind":u.kind,"team":u.team,"time":now()}
	for id in ghosts.keys():
		if here.has(id): continue
		var g=ghosts[id]
		# the place is in sight and it is not there; or the news is old
		if now()-g.time>FORGET or sim.out(g.team) or (sim.vision!=null and sim.vision.sees(team,g.pos)): ghosts.erase(id)

func of(kind:String)->Array: return own.get(kind,[]).filter(func(u): return u.alive)
func done(kind:String)->Array: return of(kind).filter(func(u): return u.progress>=1.)
func buildings()->Array:
	var out=[]
	for kind in ["hq","separator","powerplant","factory","laboratory"]: out.append_array(of(kind))
	return out
func hq(): return sim.bases[team]
# Where the army lives: the own headquarters, else an ally's that still stands, else the ruin of the own one.
func home():
	if hq()!=null and hq().alive: return hq()
	for n in sim.allies(team):
		if sim.bases[n]!=null and sim.bases[n].alive: return sim.bases[n]
	return hq()

# What a machine is worth: its price, the levels and the health it has left.
func value(u)->float:
	if not u.combat(): return 0.
	var t=u.body
	return purse.tank_price(t.hull_type,t.turret_type)*(1.+.12*(t.hull_mod+t.turret_mod))*(.4+.6*t.hp/t.max_hp)

# Enemy tanks known of: the strength the other side showed lately.
func known_power()->float:
	var sum=0.
	for g in ghosts.values(): if g.kind=="tank": sum+=g.value
	return sum

# What is left of the headquarters of a rival by the last look at it. Drones mend it after that, as everybody knows.
# 1 when nobody has looked.
func wall(foe:int)->float:
	if not walls.has(foe): return 1.
	var d=sim.traits.rule("drones")
	return minf(1.,walls[foe][0]+(float(d.repair)*maxf(0.,now()-walls[foe][1]-float(d.calm)) if d.on else 0.))

# The strength of its tanks seen lately by that place.
func guards(foe:int,p:Vector2,reach:float)->float:
	var sum=0.
	for g in ghosts.values(): if g.kind=="tank" and g.team==foe and g.pos.distance_to(p)<reach: sum+=g.value
	return sum

func foe_tanks()->Array: return seen.filter(func(u): return u.combat())

# Enemy buildings in sight or remembered: {team, pos, kind}.
func foe_buildings()->Array:
	var out=[]
	if sim.vision==null:
		for u in seen: if u.building(): out.append({"team":u.team,"pos":u.at,"kind":u.kind})
		return out
	var memory=sim.vision.remembered(team)
	for id in memory:
		var b=memory[id]
		if sim.hostile(team,b.team) and not sim.out(b.team): out.append({"team":b.team,"pos":b.pos,"kind":b.info.kind})
	return out

# The places the sides started from are marked on the map for everybody.
func starts()->Array:
	var out=[]
	for q in sim.stage.map.data.buildings:
		if q.type!="hq": continue
		for n in sim.sides.size():
			if int(sim.sides[n].hq)==int(q.team) and sim.hostile(team,n) and not sim.lost[n]: out.append({"team":n,"pos":sim.stage.map.pt(q.at)})
	return out

func explored(p:Vector2)->bool: return sim.vision==null or sim.vision.explored_at(team,p)
func in_sight(p:Vector2)->bool: return sim.vision==null or sim.vision.sees(team,p)
