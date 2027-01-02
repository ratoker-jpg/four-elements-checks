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
const FORGET=100.

func _init(match_,team_:int):
	sim=match_
	team=team_
	purse=sim.purses[team]

func now()->float: return sim.clock
func daylight()->float: return sim.daylight      # everybody sees the sky

# For the notes a bot keeps about its own: {number: unit} of all that is still in the match.
func mine()->Dictionary:
	var out={}
	for u in sim.units_of(team): out[u.id]=u
	return out

func refresh():
	own={}
	for u in sim.units_of(team):
		if sim.diagnostic_predicate((not own.has(u.kind)),team,"view:31:2"): own[u.kind]=[]
		own[u.kind].append(u)
	seen=sim.units.values().filter(func(u): return u.alive and sim.hostile(team,u.team) and not sim.out(u.team) and sim.visible_to(team,u))
	friends=sim.units.values().filter(func(u): return u.alive and u.team!=team and not sim.hostile(team,u.team) and (u.building() or u.kind=="harvester") and sim.visible_to(team,u))
	var here={}
	for u in seen:
		here[u.id]=true
		if sim.diagnostic_predicate((not u.building()),team,"view:38:2"):
			var prior=ghosts.get(u.id)
			ghosts[u.id]={"value":value(u),"pos":u.pos(),"kind":u.kind,"team":u.team,"time":now()}
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("intel_ghost",team,"View.refresh",{"event":"added" if prior==null else "refreshed","id":u.id,"previous":prior,"memory":ghosts[u.id],"freshness":"seen_filter"})
	for id in ghosts.keys():
		if sim.diagnostic_predicate((here.has(id)),team,"view:40:2"): continue
		var g=ghosts[id]
		# the place is in sight and it is not there; or the news is old
		var expired=now()-g.time>FORGET
		var defeated=not expired and sim.out(g.team)
		var place_visible=not expired and not defeated and sim.vision!=null and sim.vision.sees(team,g.pos)
		if sim.diagnostic_predicate((expired or defeated or place_visible),team,"view:43:2"):
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("intel_ghost",team,"View.refresh",{"event":"removed","id":id,"memory":g,"age":now()-g.time,"reason":"expired" if expired else "side_out" if defeated else "last_place_visible_empty"})
			ghosts.erase(id)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("intel_refresh",team,"View.refresh",{"seen_ids":seen.map(func(u): return u.id),"ghosts":ghosts})

func of(kind:String)->Array: return own.get(kind,[]).filter(func(u): return u.alive)
func done(kind:String)->Array: return of(kind).filter(func(u): return u.progress>=1.)
func buildings()->Array:
	var out=[]
	for kind in ["hq","separator","powerplant","factory","laboratory","turret","radar","outpost","workshop","market","reactor","shield"]: out.append_array(of(kind))
	return out
func hq(): return sim.bases[team]
# Where the army lives: the own headquarters, else an ally's that still stands, else the ruin of the own one.
func home():
	if sim.diagnostic_predicate((hq()!=null and hq().alive),team,"view:54:1"): return hq()
	for n in sim.allies(team):
		if sim.diagnostic_predicate((sim.bases[n]!=null and sim.bases[n].alive),team,"view:56:2"): return sim.bases[n]
	return hq()

# What a machine is worth: its price, the levels and the health it has left.
func value(u)->float:
	if sim.diagnostic_predicate((not u.combat()),team,"view:61:1"): return 0.
	var t=u.body
	return purse.tank_price(t.hull_type,t.turret_type)*(1.+.12*(t.hull_mod+t.turret_mod))*(.4+.6*t.hp/t.max_hp)

# Enemy tanks known of: the strength the other side showed lately.
func known_power()->float:
	var sum=0.
	for g in ghosts.values(): if sim.diagnostic_predicate((g.kind=="tank"),team,"view:68:27"): sum+=g.value
	if sim.diagnostic_full.is_valid() and sim.diagnostic_policy_live: sim.diagnostic_event("known_power_evaluated",team,"View.known_power",{"power":sum,"ghosts":ghosts,"metric":"remembered_price_mod_hp"})
	return sum

func foe_tanks()->Array: return seen.filter(func(u): return u.combat())

# A cached look is not enough to use current HP: recheck the same visibility gate as a player order.
func visible_enemy_hq(u)->bool:
	return u!=null and u in seen and u.kind=="hq" and u.alive and sim.hostile(team,u.team) and not sim.out(u.team) and sim.visible_to(team,u)

# Enemy buildings in sight or remembered: {team, pos, kind}.
func foe_buildings()->Array:
	var out=[]
	if sim.diagnostic_predicate((sim.vision==null),team,"view:80:1"):
		for u in seen: if sim.diagnostic_predicate((u.building()),team,"view:81:17"): out.append({"team":u.team,"pos":u.at,"kind":u.kind})
		return out
	var memory=sim.vision.remembered(team)
	for id in memory:
		var b=memory[id]
		if sim.diagnostic_predicate((sim.hostile(team,b.team) and not sim.out(b.team)),team,"view:86:2"): out.append({"team":b.team,"pos":b.pos,"kind":b.info.kind})
	return out

# The places the sides started from are marked on the map for everybody.
func starts()->Array:
	var out=[]
	for q in sim.stage.map.data.buildings:
		if sim.diagnostic_predicate((q.type!="hq"),team,"view:93:2"): continue
		for n in sim.sides.size():
			if sim.diagnostic_predicate((int(sim.sides[n].hq)==int(q.team) and sim.hostile(team,n) and not sim.lost[n]),team,"view:95:3"): out.append({"team":n,"pos":sim.stage.map.pt(q.at)})
	return out

func explored(p:Vector2)->bool: return sim.vision==null or sim.vision.explored_at(team,p)
func in_sight(p:Vector2)->bool: return sim.vision==null or sim.vision.sees(team,p)

# Visible HQ model reveals its completed tier. Read only the player's remembered
# appearance and only for a currently observed building, never the enemy purse.
func k4_public_hq_tier(u)->int:
	if u.kind!="hq" or not u in seen or sim.vision==null: return 1
	var b=sim.vision.remembered(team).get(u.id,{})
	return clampi(1+floori(float(b.get("info",{}).get("grown",0.))),1,3)

# Public equipment values shared by everybody, not observed enemy internals.
func k4_public_guns()->Dictionary: return Tank.rules.types
