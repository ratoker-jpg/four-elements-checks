extends RefCounted
# Per-experiment opt in: economy.k4.<key> = {"on":true,"teams":[0,1]}.
# [] is all seats. An absent, ill-typed or partly malformed mask never opts in.
static func active(econ:Dictionary, key:String, level:String, team:int, seats:int)->bool:
	if level!="hard" or team<0 or team>=seats: return false
	var k=econ.get("k4",null)
	if not k is Dictionary: return false
	var v=k.get(key,null)
	if not v is Dictionary or typeof(v.get("on",null))!=TYPE_BOOL or not v.on: return false
	var teams=v.get("teams",[])
	if not teams is Array: return false
	var include:bool=teams.is_empty()
	for n in teams:
		if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(n)) or n!=floor(float(n)) or n<0 or n>=seats: return false
		if int(n)==team: include=true
	return include
