extends RefCounted
# The hours of a match: dawn, day, dusk, night, round and round. A part of the match with no picture in it, so a fight
# without a window has the same hours. Everything is worked out from the clock of the match, nothing is drawn by lot:
# the same seed gives the same evening. Numbers: rules.json, "day".
#   sim.daylight        0 night .. 1 day, the common input of whoever cares (factions, bot, light)
#   sim.day.sight(8.)   how far eyes with this day range see now, cells
const K4Levels=preload("res://rts/k4_building_levels.gd")
const NAMES={"dawn":"Рассвет","day":"День","dusk":"Закат","night":"Ночь"}
const PHASES=["dawn","day","dusk","night"]
const MODES=["cycle","day","night"]
static var rules_:Dictionary
var sim
var rules:Dictionary
var mode="cycle"
var round_=600.          # seconds of a whole circle
var clock=0.
var lit={}               # crew -> [clock of the next flash, shots it had]
var warned=false

static func book()->Dictionary:
	if rules_.is_empty(): rules_=preload("res://rts/rules.gd").all().day
	return rules_

# title: "cycle", "day" or "night"; empty takes the one from the rules.
func _init(match_,title:=""):
	sim=match_
	rules=book()
	mode=title if title in MODES else str(rules.mode)
	round_=0.
	for p in PHASES: round_+=float(rules.length[p])
	sim.daylight=daylight()

func step(dt:float):
	clock+=dt
	sim.daylight=daylight()
	if sim.daylight<1.: flashes()
	warn()

# ---------- the hours ----------
# Second of the circle, 0 is the first moment of dawn.
func hour()->float:
	match mode:
		"day": return float(rules.length.dawn)+float(rules.length.day)*.5
		"night": return round_-float(rules.length.night)*.5
	return fmod(clock+float(rules.start),round_)
# [name of the phase, seconds passed in it, its length]
func phase()->Array:
	var t=hour()
	for p in PHASES:
		var long=float(rules.length[p])
		if t<long: return [p,t,long]
		t-=long
	return ["night",float(rules.length.night),float(rules.length.night)]
func title()->String: return NAMES[phase()[0]]
func dark()->bool: return phase()[0]=="night"

# Twilight comes in two steps, with a level stretch between them: down to one half, a pause, down to nothing.
func daylight()->float:
	var p=phase()
	match p[0]:
		"day": return 1.
		"night": return 0.
	var k=p[1]/p[2]
	var ramp=float(rules.ramp)
	var up=.5*smoothstep(0.,ramp,k)+.5*smoothstep(1.-ramp,1.,k)
	return up if p[0]=="dawn" else 1.-up

# Seconds to the next night, or, at night, to the dawn. INF when the hours stand still.
func left()->float:
	if mode!="cycle": return INF
	var t=round_-hour()
	return t if dark() else t-float(rules.length.night)

func warn():
	if mode!="cycle": return
	var soon=not dark() and left()<=float(rules.warning)
	if soon and not warned: sim.note.emit(sim.player,"Через %d секунд ночь: обзор станет меньше"%int(rules.warning))
	warned=soon

# ---------- eyes ----------
func factor()->float:
	var q=rules.sight
	var v:float=sim.daylight
	return lerpf(q.night,q.dusk,v*2.) if v<.5 else lerpf(q.dusk,q.day,v*2.-1.)
# Cells. Nobody goes blinder than the least, and nobody sees farther than by day.
func sight(cells:float)->float: return minf(cells,maxf(float(rules.least_cells),cells*factor()))

# ---------- fire is seen from afar ----------
# A shot or a burning tank shows its place to every enemy who would see it by day. By day there is nothing to add.
func flashes():
	if sim.vision==null: return
	for c in sim.fight.crews:
		var t=c.tank
		if not t.alive: continue
		var q=lit.get(c)
		if q==null:
			q=[0.,c.shots]
			lit[c]=q
		var fired:bool=c.shots!=q[1] or c.firing
		if not fired and t.heat<=float(rules.flash.heat): continue
		if clock<q[0]: continue          # the shot is not lost: the count is compared again next time
		q[1]=c.shots
		q[0]=clock+float(rules.flash.every)
		var p:Vector2=c.m.p
		for team in sim.sides.size():
			if sim.hostile(team,c.team) and would_see(team,p):
				sim.vision.reveal(team,p,float(rules.flash.time),float(rules.flash.radius))
	for c in lit.keys(): if not is_instance_valid(c.tank) or not c.tank.alive: lit.erase(c)      # by day nobody looks here, and a wreck may be gone by the evening

# By the rule of daylight: near enough and not above the eyes.
func would_see(team:int,p:Vector2)->bool:
	var map=sim.stage.map
	var high:float=map.ground(p)-float(sim.vision.cfg.cliff_tolerance)
	var most:=farthest()
	for u in sim.units.values():
		var at:Vector2=u.m.p if u.m else u.at
		if at.distance_squared_to(p)>most or sim.hostile(team,u.team): continue
		var r=day_range(u)*sim.works.tech.perks.sight(u)
		if at.distance_squared_to(p)<=r*r and map.ground(at)>=high: return true
	return false

# Squared metres: nobody at all sees farther than that. Most of the machines are farther from a shot and are done with it.
var farthest_:=-1.
func farthest()->float:
	if farthest_<0.:
		var best:=0.
		for k in sights(): best=maxf(best,float(cells_[k]))
		if K4Levels.on(sim.econ,"radar"): best=maxf(best,float(sights().radar)*K4Levels.max_radius_multiplier(sim.econ))
		farthest_=pow(best*LandMap.CELL*(1.+float(sim.works.tech.perks.gives("wasp_eye").sight))+1.,2.)
	return farthest_

static var cells_:Dictionary
static func sights()->Dictionary:
	if cells_.is_empty(): cells_=JSON.parse_string(FileAccess.get_file_as_string("res://rts/vision_rules.json")).sight_cells
	return cells_
# Of a kind of building, without one at hand.
static func cells_of(kind:String)->float: return float(sights().get(kind,sights().building))
func day_cells(u)->float:
	sights()
	var kind="tank"
	if u.building():
		kind="turret2" if u.kind=="turret" and u.job.get("level",1)==2 else u.kind
		if not cells_.has(kind): kind="building"
	elif u.worker(): kind="worker"
	elif u.body.hull_type=="wasp": kind="wasp"
	return float(cells_[kind])*(K4Levels.multiplier(sim.econ,u) if kind=="radar" else 1.)
func day_range(u)->float: return day_cells(u)*LandMap.CELL
