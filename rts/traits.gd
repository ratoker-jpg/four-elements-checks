extends RefCounted
# The character of each faction: pluses only, nothing to choose. Everything that differs between sides is asked here.
# The rest of the game never looks at a faction name. Numbers and the words for the lobby: rts/rules.json, "traits";
# "on": false makes all sides alike.
static var rules_:Dictionary
static var all_:Dictionary
# The other numbers of rules.json, by key.
static func rule(key:String)->Dictionary:
	if all_.is_empty(): all_=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json"))
	return all_[key]
var sim
var of_team=[]          # per side: its numbers, empty when switched off
var gifted={}           # side -> its gift has been handed out

static func book()->Dictionary:
	if rules_.is_empty(): rules_=JSON.parse_string(FileAccess.get_file_as_string("res://rts/rules.json")).traits
	return rules_
# For the lobby: {"style","plus"}; empty for an unknown faction.
static func about(faction:String)->Dictionary: return book().get(faction,{}).get("about",{})

func _init(match_,on:=true):
	sim=match_
	for side in sim.sides: of_team.append(book().get(side.faction,{}) if on and book().on else {})

func num(team:int,key:String,neutral:float)->float:
	return float(of_team[team].get(key,neutral)) if team<of_team.size() else neutral

# ---------- ground ----------
# Share of its speed a machine keeps (1 on open ground): water, and the own floor for tanks. Roads are added by water.gd.
func pace(team:int,p:Vector2,tank:bool,wet:bool,water:float)->float:
	if wet: return num(team,"water_speed",water)
	if tank and num(team,"own_speed",1.)!=1. and own_ground(team,p): return num(team,"own_speed",1.)
	return 1.
func own_ground(team:int,p:Vector2)->bool:
	if sim.territory==null: return false
	var land:Vector2=sim.territory.land_at(p)
	return int(land.x)==team and land.y>.5
# A builder is at home on the floor of its side and slows the farther it goes from it, down to half.
# The distance is looked up again only when the machine changes its cell or the floor changes.
func builder_pace(m)->float:
	var cfg=rule("builder")
	if not cfg.on or sim.territory==null: return 1.
	var key=Vector3i(floori(m.p.x/LandMap.CELL),floori(m.p.y/LandMap.CELL),sim.territory.version)
	if key!=m.floor_key:
		m.floor_key=key
		m.floor_far=from_floor(m.team,m.p,float(cfg.fade))
	var off:float=float(cfg.off_floor)*(1.+sim.works.tech.gain(m.team,"builder","floor"))      # a half of the builder's pair
	return 1.-off*clampf(m.floor_far/float(cfg.fade),0.,1.)
# The harvester's pair: faster wheels.
func harvester_pace(team:int)->float: return 1.+sim.works.tech.gain(team,"harvester","speed")
# Metres to the nearest painted cell of the side, `most` when there is none that near.
func from_floor(team:int,p:Vector2,most:float)->float:
	var cell=Vector2i((p/LandMap.CELL).floor())
	var best=most
	var reach=ceili(most/LandMap.CELL)
	for r in reach+1:
		if (r-1)*LandMap.CELL>=best: break
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if maxi(absi(x),absi(y))!=r: continue
				var c=cell+Vector2i(x,y)
				var centre=(Vector2(c)+Vector2(.5,.5))*LandMap.CELL
				if not own_ground(team,centre): continue
				best=minf(best,maxf(0.,p.distance_to(centre)-LandMap.CELL*.5))
	return best
# How fast the painted ground of a side creeps out.
func spread(team:int)->float: return num(team,"spread",1.)

# ---------- the start and the tanks ----------
func minerals(team:int)->float: return num(team,"minerals",0.)
# How fast an overturned tank of the side gets up.
func righting(team:int)->float: return num(team,"righting",1.)

# The first finished factory of a side brings one more tank, once a match.
func factory_ready(u):
	var gift:Array=of_team[u.team].get("gift",[]) if u.team<of_team.size() else []
	if gift.is_empty() or gifted.has(u.team): return
	gifted[u.team]=true
	var out:Vector2=u.get_meta("front")
	var t=sim.spawn_tank(u.team,[gift[0],gift[1],0,0],u.at+out*(u.half+7.),out)
	if t==null: return
	if sim.stands(u.team): sim.drill.start(t,{"type":"hold"})
	sim.note_at=t.pos()
	sim.note.emit(u.team,"Подкрепление к первому заводу: танк бесплатно")
