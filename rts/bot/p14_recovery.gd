extends RefCounted
# Optional Hard Profile S corrections. Six independent flags; existing native orders remain authoritative.
const Flags=preload("res://rts/bot/k4_hard_flags.gd")
const SRules=preload("res://rts/s_rules.gd")
const Scout=preload("res://rts/bot/p14_scout_progress.gd")
const KEYS=["p14_local_queues","p14_worker_recovery","p14_income_window","p14_scout_progress","p14_known_ore","p14_observed_surrender"]
const OLD_MINERALS=150.
const DRY=120.
var flags:Dictionary={}
var ore:Dictionary={}
var ledger:Array=[]
var receipt_at:=-INF
var low_since:=-INF
var scout=null

func _init(b):
	for key in KEYS:flags[key]=SRules.lab_tiers(b.sim.econ) and Flags.active(b.sim.econ,key,b.level,b.team,b.sim.sides.size())
	if on("p14_scout_progress"):scout=Scout.new()
	if live():sample(b)
func on(key:String)->bool:return bool(flags.get(key,false))
func live()->bool:return flags.values().has(true)

# Read only our own monotonically increasing game ledger, not the bank or a syntactic gather order.
func receipts(b):
	var p=b.view.purse
	var current:Array=[float(p.income),float(p.brought),float(p.converted)]
	if ledger.is_empty() or current[0]>ledger[0]+.001 or current[1]>ledger[1]+.001 or current[2]>ledger[2]+.001:receipt_at=b.view.now()
	ledger=current
func sample(b):
	if on("p14_income_window") or on("p14_observed_surrender") or on("p14_worker_recovery"):receipts(b)
	if on("p14_known_ore") or on("p14_worker_recovery") or on("p14_observed_surrender"):
		for d in b.sim.works.deposits.list:
			if b.view.in_sight(d.at):ore[d.at]=INF if d.endless else float(d.left)
func recent(b,seconds:float)->bool:
	receipts(b)
	return b.view.now()-receipt_at<seconds
func starved(b)->bool:
	receipts(b)
	if b.view.now()<900. or b.view.purse.minerals>=OLD_MINERALS:
		low_since=-INF;return false
	if low_since==-INF:low_since=b.view.now()
	return b.view.now()-maxf(low_since,receipt_at)>=60.

# The list retains depleted deposits; use only public starting full and remembered/visible amounts.
func amount(b,d)->float:
	if b.view.in_sight(d.at):ore[d.at]=INF if d.endless else float(d.left)
	return float(ore.get(d.at,INF if d.endless else d.full))
func known_ore_from(b,p:Vector2)->float:
	var best:=INF
	for d in b.sim.works.deposits.list:
		if b.view.explored(d.at) and amount(b,d)>.01:best=minf(best,p.distance_to(d.at))
	return best
func homes(b)->Array:return b.view.done("hq")+b.view.done("outpost")
func local_ore(b,gates:Array)->bool:
	for q in gates:
		if known_ore_from(b,q.at)<=45.:return true
	return false

# Independent building queues, never invent a slot or override an engine refusal.
# Only the missing last builder may use the front of a nonempty worker queue, as native Produce permits.
func local_gates(b,gates:Array,kind:String,builders:int)->Array:
	return gates.filter(func(q):
		return (q.job.queue.is_empty() or (kind=="builder" and builders==0)) and b.sim.works.produce.can_worker(b.team,kind,q)=="")
func legal_worker(b,gates:Array,kind:String)->bool:
	return gates.any(func(q):return b.sim.works.produce.can_worker(b.team,kind,q)=="")

# Conservative funds/energy check for a legal grid recovery; an existing paid plant is counted once
# by the ordinary base planner. It is not a new order or a promise of successful siting.
func grid_cost(b,needed:int)->float:
	var p=b.view.purse
	var missing:int=needed-(b.base.supply_coming()-p.used())
	if missing<=0:return 0.
	if p.used()+needed>p.cap() or int(b.sim.econ.energy.plant)<=0:return INF
	return ceilf(float(missing)/float(b.sim.econ.energy.plant))*p.price("powerplant")
func funded_worker_path(b,gates:Array,need_builder:bool)->bool:
	if gates.is_empty() or not local_ore(b,gates):return false
	var p=b.view.purse
	if need_builder and not legal_worker(b,gates,"builder"):return false
	var extra:int=p.energy_of("harvester")+(p.energy_of("builder") if need_builder else 0)
	var price:float=p.price("harvester")+(p.price("builder") if need_builder else 0.)+grid_cost(b,extra)
	return p.minerals+.001>=price
func worker_kind(b,gates:Array,kind:String,builders:int,harvesters:int)->String:
	if kind!="harvester" or harvesters>0 or legal_worker(b,gates,"harvester"):return kind
	# The old planner has already tried lawful cancellation to raise the money. Zero new orders when no legal path.
	if builders==0 and funded_worker_path(b,gates,true):
		b.tell("p14_recovery",["builder_then_worker",b.view.purse.minerals]);return "builder"
	b.tell("p14_recovery",["worker_not_orderable",b.view.purse.minerals,b.view.purse.price("harvester")])
	return ""

# Do not declare the bot insolvent just because the old worker factory is gone. Check actual native
# train/produce paths, paid queues, and sufficient funds for a replacement at ordinary game prices.
func recoverable(b)->bool:
	var v=b.view;var p=v.purse;var gates=homes(b)
	if recent(b,DRY):return true
	var factories=v.done("factory")
	for q in factories:
		if not p.deficit() and (q.job.queue.any(func(it):return it.has("hull")) or b.sim.works.produce.can_tank(b.team,"wasp","smoky",q)==""):return true
	var builders:int=v.of("builder").size()+b.base.queued("builder")
	var harvesters:int=v.of("harvester").size()+b.base.queued("harvester")
	# A paid factory/worker queue under a damaged grid is recoverable only when a builder
	# exists (or can legally be ordered) and the missing supply can actually be financed.
	if p.deficit() and (not factories.is_empty() or b.base.queued("harvester")>0):
		var cost:=0.
		var energy:=0
		if builders==0:
			if legal_worker(b,gates,"builder"):
				cost=p.price("builder");energy=p.energy_of("builder")
			else:cost=INF
		var paid:bool=b.base.queued("harvester")>0 and local_ore(b,gates) or factories.any(func(q):return q.job.queue.any(func(it):return it.has("hull")))
		if paid and p.minerals+.001>=cost+grid_cost(b,energy):return true
		if not factories.is_empty() and p.minerals+.001>=cost+grid_cost(b,energy+p.energy_of("wasp"))+p.tank_price("wasp","smoky") and p.elements+.001>=p.tank_elements("wasp","smoky"):return true
	if local_ore(b,gates):
		if harvesters==0 and legal_worker(b,gates,"harvester"):return true
		if v.of("harvester").is_empty() and b.base.queued("harvester")>0 and not p.deficit():return true
		if harvesters==0 and funded_worker_path(b,gates,builders==0):return true
	# Can an existing or legally recoverable builder finance a new production line? No forced building order.
	var paid_site:bool=v.of("factory").any(func(q):return q.progress<1.)
	if factories.is_empty() and (paid_site or b.base.roomy("factory")):
		var builder_cost:=0.
		var builder_energy:=0
		if builders==0:
			if not legal_worker(b,gates,"builder"):return false
			builder_cost=p.price("builder");builder_energy=p.energy_of("builder")
		var price:float=builder_cost+(0. if paid_site else p.price("factory"))+p.tank_price("wasp","smoky")
		var need:int=builder_energy+(0 if paid_site else p.energy_of("factory"))+p.energy_of("wasp")
		if p.minerals+.001>=price+grid_cost(b,need) and p.elements+.001>=p.tank_elements("wasp","smoky")+(0. if paid_site else p.elements_of("factory")):return true
	return false

# Only observed, recent enemy tank values from the ordinary View memory. No Match.army_of/outmatched,
# no live hidden opponent objects. A living ally is conservatively allowed to continue rather than guessed weak.
func observed_outmatched(b,share:float)->bool:
	if b.sim.allies(b.team).any(func(n):return n!=b.team and not b.sim.out(n)):return false
	var seen:Dictionary={}
	for g in b.view.ghosts.values():
		if g.kind=="tank" and b.view.now()-float(g.time)<=60.:seen[g.team]=float(seen.get(g.team,0.))+float(g.value)
	var strongest:=0.
	for worth in seen.values():strongest=maxf(strongest,float(worth))
	var own:=0.
	for u in b.view.of("tank"):own+=b.view.value(u)
	return strongest>0. and own<strongest*share
