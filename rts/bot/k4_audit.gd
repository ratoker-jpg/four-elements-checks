extends RefCounted
# Optional FULL observer of candidate-policy data actually evaluated. No actions, no
# enemy-purse/unit scans, no extra visibility/path queries, no game-state writes.
static func active(w)->bool:return "diagnostic_full" in w.sim and w.sim.diagnostic_full.is_valid()
static func record(w,kind:String,data:Dictionary):
	if active(w):w.sim.diagnostic_event("hard_"+kind,w.bot.team,"HardAudit.player_view",data)
static func serial(w)->int:return int(w.sim.diagnostic_bot_attempt_serial) if active(w) else -1
static func roster(units:Array)->Array:
	return units.map(func(u):
		return {"id":u.id,"team":u.team,"point":u.pos(),"hull":u.body.hull_type,"gun":u.body.turret_type,
			"hull_mod":int(u.body.get("hull_mod")),"gun_mod":int(u.body.turret_mod),"hp":u.body.hp,"max_hp":u.body.max_hp})
static func observe(w):
	if not active(w):return
	var i=w.k4_intel
	var observed=[]
	for u in w.view.seen:
		var q=i.houses.get(u.id,i.contacts.get(u.id,{}))
		if not q.is_empty():observed.append(q.duplicate(true))
	record(w,"observation",{"at":w.view.now(),"seen":observed,"retained_houses":i.houses.keys(),"retained_contacts":i.contacts.keys(),"hq_last":i.hq_at,"hq_tier":i.hq_tier})
static func order_result(w,before:int,units:Array,command:String,accepted:bool,action:String,detail:Dictionary={}):
	if not active(w):return
	var last=serial(w)
	record(w,"order_link",{"attempt":last if last>before else null,"before_serial":before,"after_serial":last,
		"units":units.map(func(u):return u.id),"command":command,"accepted_any":accepted,"purpose":action,"detail":detail})
