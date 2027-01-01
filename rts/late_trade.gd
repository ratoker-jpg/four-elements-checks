extends RefCounted
# The trade centre. The charges belong to the side, not to the building: a second centre adds none.
# A spent charge comes back by itself while a centre stands and has energy.
var late
var sim
var cfg:Dictionary
var waiting=[]             # per side: seconds left of every spent charge, the oldest first

func _init(late_):
	late=late_
	sim=late.sim
	cfg=late.cfg.market
	for team in sim.sides.size(): waiting.append([])

func charges(team:int)->int: return int(cfg.charges)-waiting[team].size()
func deal(to:String)->Dictionary: return cfg[to]      # {"minerals","elements"}: what is given and what comes

# to: "elements" buys them for minerals, "minerals" sells elements. Why not, "" if it may.
func can(team:int,to:String)->String:
	if not to in ["elements","minerals"]: return "Такого обмена нет"
	var list=late.standing(team,"market")
	if not cfg.on or list.is_empty(): return "Нужен Торговый центр"
	if sim.purses[team].deficit(): return "Нет энергии: обмен стоит"
	if charges(team)<=0: return "Заряды кончились: следующий через %d с"%ceili(waiting[team].min()/pace(team))
	var q=deal(to)
	return sim.purses[team].shortage(float(q.minerals),0.) if to=="elements" else sim.purses[team].shortage(0.,float(q.elements))

func order(b,to:String)->String:
	if b.progress<1.: return "Ещё строится"      # the key works where the card shows no button
	var reason=can(b.team,to)
	if reason!="": return reason
	var purse=sim.purses[b.team]
	var q=deal(to)
	if to=="elements":
		purse.pay(float(q.minerals))
		purse.elements+=float(q.elements)
	else:
		purse.pay(0.,float(q.elements))
		purse.earn(float(q.minerals))
	waiting[b.team].append(float(cfg.refill))
	b.job.trips=b.job.get("trips",[])+[1 if to=="elements" else -1]
	late.event.emit(b.team,"traded",b)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("trade_applied",b.team,"LateTrade.order",{"building":b.id,"to":to,"deal":q,"charges_waiting":waiting[b.team],"bank_m":purse.minerals,"bank_e":purse.elements})
	return ""

# The quickest centre sets the pace.
func pace(team:int)->float:
	var best=0.
	for b in late.standing(team,"market"): best=maxf(best,sim.works.tech.speed(b))
	return maxf(.01,best)

func step(dt:float):
	for team in waiting.size():
		if waiting[team].is_empty() or sim.out(team) or sim.purses[team].deficit() or late.standing(team,"market").is_empty(): continue
		var k=dt*pace(team)
		waiting[team]=waiting[team].map(func(q): return q-k).filter(func(q): return q>0.)
	if sim.blind: return
	# the arm carries one portion for every deal, one after another
	for b in sim.units.values():
		if b.kind!="market" or not b.job.has("trips"): continue
		if b.job.trips.is_empty():
			b.body.trade(0)
			b.job.erase("trips")
		elif b.body.t==0. and not b.job.get("busy",false):
			b.job.busy=true
			b.body.trade(b.job.trips[0])
		elif b.job.get("busy",false) and b.body.t>.6:
			b.job.busy=false
			b.job.trips.pop_front()
			b.body.trade(b.job.trips[0] if b.job.trips else 0)

func view(u)->Dictionary:
	var team:int=u.team
	var k=pace(team)
	return {"kind":"market","charges":charges(team),"most":int(cfg.charges),"refill":float(cfg.refill),"waiting":waiting[team].map(func(q): return q/k),
		"share":waiting[team].map(func(q): return 1.-q/float(cfg.refill)),"elements":cfg.elements,"minerals":cfg.minerals}
