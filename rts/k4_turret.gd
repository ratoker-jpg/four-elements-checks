extends RefCounted
# Optional gameplay rules: T3 + paid laboratory unlock, and the in-game turret heating window.
static func rule(econ:Dictionary)->Dictionary: return econ.get("k4",{}).get("turret_rule",{})
static func on(econ:Dictionary)->bool: return bool(rule(econ).get("on",false))
static func heat_on(econ:Dictionary)->bool: return bool(rule(econ).get("heat_on",false))
static func study(econ:Dictionary)->Dictionary:
	var q=rule(econ).research
	return {"id":"open_turret","kind":"open","section":"buildings","of":"turret","rival":"","tier":3,
		"price":{"minerals":int(q.minerals),"elements":int(q.elements)},"time":float(q.time),"gives":{}}
static func refusal(econ:Dictionary,tech,team:int,type:String)->String:
	if type=="turret" and on(econ) and not tech.known(team,"open_turret"): return "Сначала изучи турель в лаборатории"
	return ""

# Real simulation seconds, not production speed. Once begun, cooling is not skipped by refits or power loss.
static func cooling(econ:Dictionary,j:Dictionary,dt:float)->bool:
	if not heat_on(econ) or float(j.get("turret_heat_rest",0.))<=0.: return false
	j.turret_heat_rest=maxf(0.,float(j.turret_heat_rest)-dt)
	if j.turret_heat_rest<=.000001: j.turret_heat_rest=0.
	return true

# Starts after an actual shot. Only valid, aimed engagement contributes, including reload between shots.
# Idle/losing a target pauses but does not reset accumulated firing time.
static func advance(econ:Dictionary,j:Dictionary,dt:float,aimed:bool)->bool:
	if not heat_on(econ) or not aimed or not j.get("turret_heat_fired",false): return false
	var q=rule(econ).heat
	j.turret_heat_used=float(j.get("turret_heat_used",0.))+dt
	if j.turret_heat_used<float(q.firing)-.000001: return false
	j.turret_heat_used=0.
	j.turret_heat_fired=false
	j.turret_heat_rest=float(q.cool)
	return true
static func fired(econ:Dictionary,j:Dictionary):
	if heat_on(econ): j.turret_heat_fired=true
static func facts(econ:Dictionary,j:Dictionary)->Dictionary:
	var q=rule(econ).heat
	return {"used":float(j.get("turret_heat_used",0.)),"limit":float(q.firing),"rest":float(j.get("turret_heat_rest",0.)),"cool":float(q.cool)}
