extends RefCounted
# Where a building may stand, and how a builder puts it up and finishes it. It repairs nothing: drones do (drones.gd).
const Crawl=preload("res://rts/crawl.gd")
const TurretRule=preload("res://rts/k4_turret.gd")
const SRules=preload("res://rts/s_rules.gd")
const TYPES=["separator","powerplant","factory","laboratory","turret","radar","outpost","workshop","market","reactor","shield"]
const GATELESS=["powerplant","laboratory","turret","radar","workshop","market","reactor","shield"]      # nobody drives in or out
const DOCKS=["separator","outpost"]             # harvesters back up to their gate
const POSTS=["turret","radar","outpost"]        # each with its own rules and switch in rules.json
const NAMES=preload("res://rts/names.gd").BUILDINGS
const CELL=4.
const SHOO=8.
const CLOSE=2.6            # metres from the line of a berth
const BERTH=.8             # room the machine needs where it stands backed up: no rock or tree under its tail
const EASE=7.              # from here on he drives no faster than lets him turn onto the line: else he rings round it
const GRIP=.8              # how much of that speed he takes
const SLOWEST=.15
const ASK=15.              # this far from the line he asks his own off the site, so that it is clear when he comes
const DITHER=1.            # seconds that close without getting there
const HUNG=40.             # seconds on the way to the site without moving at all: the order is dropped
var sim
var cfg
var plans=[]             # paid and placed, not started: {id,team,type,cell,yaw,rect,cost}
var next_plan=1

func _init(match_):
	sim=match_
	cfg=sim.econ

# ---------- places ----------
func cell_of(p:Vector2)->Vector2i: return Vector2i(((p-sim.stage.map.org)/CELL).round())-Vector2i.ONE
func centre(cell:Vector2i)->Vector2: return sim.stage.map.org+(Vector2(cell)+Vector2.ONE)*CELL
func rect_at(c:Vector2,half:float)->Rect2: return Rect2(c-Vector2.ONE*half,Vector2.ONE*half*2.)
func front(yaw:float)->Vector2: return Vector2(roundf(sin(deg_to_rad(yaw))),roundf(cos(deg_to_rad(yaw))))

# The ground before the gates that must stay free.
func apron(type:String,c:Vector2,yaw:float)->Rect2:
	if type in GATELESS: return Rect2()
	var f=front(yaw)
	var half=float(cfg.size[type][0])
	var long=8.
	var wide=8. if type!="hq" else 10.
	var mid=c+f*(half+long*.5)
	var size=Vector2(wide,long) if f.x==0. else Vector2(long,wide)
	return Rect2(mid-size*.5,size)

# Rectangles of everything that stands or is about to: [rect, apron]
func taken()->Array:
	var out=[]
	for u in sim.units.values():
		if not u.building() or not u.alive: continue
		var yaw=rad_to_deg(atan2(u.get_meta("front").x,u.get_meta("front").y)) if u.kind=="hq" else u.job.yaw
		out.append([rect_at(u.at,u.half),apron(u.kind,u.at,yaw)])
	for p in plans: out.append([p.rect,apron(p.type,centre(p.cell),p.yaw)])
	return out

func ground_reason(r:Rect2)->String:
	var so_far={"low":INF,"high":-INF,"steep":false}
	var reason=ground_rows(r,0,int(r.size.x*2.)+1,so_far)
	return reason if reason!="" else ground_rest(r,so_far)
# The same by pieces: some rows of half a metre, then what is known only after all of them.
func ground_rows(r:Rect2,from:int,to:int,so_far:Dictionary)->String:
	var map=sim.stage.map
	var low=so_far.low
	var high=so_far.high
	var steep=so_far.steep
	var blocks=sim.works.blocks
	var n=int(r.size.x*2.)
	for i in range(from,mini(to,n+1)):
		for k in n+1:
			var p=r.position+Vector2(i,k)*.5
			var s=map.solid[map.nearest(p)]
			if s==1: return "Здесь скалы"
			if s==2: return "Мешают деревья"
			if s==4: return "Здесь залежь"
			if map.bridge_at(p): return "Нельзя на мосту"
			if map.surface_at(p) in ["water","ford"]: return "Нельзя на воде"
			var h=map.height_at(p)
			low=minf(low,h)
			high=maxf(high,h)
			if blocks.base_room[blocks.node_index(p)]==0.: steep=true
	so_far.low=low
	so_far.high=high
	so_far.steep=steep
	return ""
# The head of a ramp is nearly level, a house of two cells fits on it. On a map of three floors a base has one way out, and it would be
# shut for good: nothing stands on a ramp there, nor within two metres of its head and foot.
func on_way_up(r:Rect2)->bool:
	var map=sim.stage.map
	if not map.three: return false
	for q in map.ramps:
		var side:Vector2=q.side*q.half
		var a:Vector2=q.top-q.down*2.-side
		var b:Vector2=q.top+q.down*(q.long+2.)+side
		if Rect2(a.min(b),(a-b).abs()).intersects(r): return true
	return false
func ground_rest(r:Rect2,so_far:Dictionary)->String:
	for d in sim.works.deposits.list:
		if not d.dead and d.at.distance_to(d.at.clamp(r.position,r.end))<d.r: return "Здесь залежь"
	if sim.objects and sim.objects.holds(r): return "Здесь объект"
	if so_far.high-so_far.low>.4 or on_way_up(r): return "Нужна ровная площадка, тут склон"
	if so_far.steep: return "Сюда не подъехать: склон или край"
	return ""

# A harvester lines up beyond the apron, then backs in: that point must be somewhere it can drive to.
const LINE_UP=12.54       # from the middle of a separator, the numbers of harvest.gd dock_spot and home
const WIDE=1.7            # room it takes there

func dock_line(c:Vector2,yaw:float)->Vector2:
	var f=front(yaw)
	return c+f*LINE_UP+Vector2(f.y,-f.x)*.18

# Of every separator that stands or is ordered.
func dock_lines()->Array:
	var out=[]
	for u in sim.units.values():
		if u.kind in DOCKS and u.alive: out.append(dock_line(u.at,u.job.yaw))
	for p in plans:
		if p.type in DOCKS: out.append(dock_line(centre(p.cell),p.yaw))
	return out

func dock_free(c:Vector2,yaw:float,others:Array)->bool:
	var p=dock_line(c,yaw)
	if sim.field.space(p)<WIDE: return false
	return not others.any(func(q): return q[0].grow(WIDE).has_point(p))

func open_for_gate(a:Rect2,others:Array)->bool:
	if a.size==Vector2.ZERO: return true
	for q in others:
		if a.intersects(q[0]): return false
	var blocks=sim.works.blocks
	for i in int(a.size.x)+1:
		for k in int(a.size.y)+1:
			if blocks.base_room[blocks.node_index(a.position+Vector2(i,k))]==0.: return false
	return true

# Every side looks round in the frame of its own headquarters: on a turned map both then pick the turned places.
# Choices taken in the compass order gave one corner its separator behind the base and the other one far in front.
func way_out(team:int)->Vector2:
	var hq=sim.bases[team]
	return hq.get_meta("front") if hq else Vector2.DOWN
# +1 or -1: which hand of that headquarters looks at the middle of the map. On a map mirrored rather than turned
# the two seats have left and right swapped, and a choice made "to the left first" must be swapped with them.
func hand(team:int)->float:
	var hq=sim.bases[team]
	return -1. if hq and way_out(team).cross(-hq.at)>1. else 1.
func flank(team:int)->Vector2:
	var f=way_out(team)
	return Vector2(f.y,-f.x)*hand(team)
# cells ordered by distance, equal ones as seen from that headquarters
func ring(cells:Array,team:int)->Array:
	var f=way_out(team)
	var r=flank(team)
	# the key once for each cell: sorting some five hundred of them through a callable was the dearest step of a match
	var list:=cells.map(func(o): return [Vector3(o.length_squared(),roundf(Vector2(o).dot(r)*100.),roundf(Vector2(o).dot(f)*100.)),o])
	list.sort()
	return list.map(func(q): return q[1])

# The side for the gate: the most room in front, towards the own headquarters when equal. -1: nowhere to open.
func auto_yaw(team:int,type:String,cell:Vector2i)->float:
	if type in GATELESS: return 0.
	var c=centre(cell)
	var others=taken()
	var home:Vector2=sim.bases[team].at
	var best=-INF
	var pick=-1.
	var first=roundf(rad_to_deg(atan2(way_out(team).x,way_out(team).y))/90.)*90.
	for turn in 4:
		var yaw=fposmod(first+turn*90.,360.)
		if not open_for_gate(apron(type,c,yaw),others): continue
		if type in DOCKS and not dock_free(c,yaw,others): continue
		var f=front(yaw)
		var score=0.
		for d in [6.,10.,14.]:
			for side in [-3.,0.,3.]: score+=minf(4.,sim.field.space(c+f*(4.+d)+Vector2(-f.y,f.x)*side))
		score+=3.*f.dot(c.direction_to(home))
		if score>best:
			best=score
			pick=yaw
	return pick

# Near the painted ground of the side, or close to one of its builders. A match without painted ground (some
# checks) takes the neighbourhood of the own buildings for it.
func in_zone(team:int,c:Vector2,half:float)->bool:
	var z=sim.traits.rule("build_zone")
	if not z.on: return true
	var margin=float(z.floor_margin)*CELL
	for u in sim.units.values():
		if u.team!=team or not u.alive: continue
		if u.kind=="builder" and u.pos().distance_to(c)<=float(z.near_builder)*CELL: return true
		if sim.territory==null and u.building() and rect_at(u.at,u.half).grow(margin+CELL*3.).grow(half).has_point(c): return true
	if sim.territory==null: return false
	var reach=half+margin
	var n=ceili(reach*2./CELL)
	for x in n+1:
		for y in n+1:
			if sim.traits.own_ground(team,c-Vector2.ONE*reach+Vector2(x,y)*(reach*2./n)): return true
	return false

# Standing and ordered.
func count_of(team:int,type:String)->int:
	return sim.units.values().filter(func(u): return u.team==team and u.kind==type and u.alive).size()+plans.filter(func(q): return q.team==team and q.type==type).size()

# The whole footprint on the painted ground of the side; without painted ground, next to an own building.
func on_own(team:int,c:Vector2,half:float)->bool:
	if sim.territory==null:
		return sim.units.values().any(func(u): return u.team==team and u.alive and u.building() and rect_at(u.at,u.half).grow(CELL*3.+half).has_point(c))
	for o in [Vector2.ZERO,Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		if not sim.traits.own_ground(team,c+o*(half-.5)): return false
	return true

var rings_={}             # team -> cells in the order it tries them
func around(team:int)->Array:
	if not rings_.has(team):
		var far=int(sim.traits.rule("build_zone").search)
		var cells=[]
		for x in range(-far,far+1):
			for y in range(-far,far+1):
				if Vector2(x,y).length()<=far+.5 and (x or y): cells.append(Vector2i(x,y))
		rings_[team]=ring(cells,team)
	return rings_[team]

# The place nearest to the pointed one where the building may stand: the builder looks round by itself.
# The pointed one itself when it fits or when nothing near it does.
func nearby(team:int,type:String,cell:Vector2i,yaw:=-1.)->Vector2i:
	if can_build(team,type,cell,yaw,false)=="": return cell
	for off in around(team):
		if can_build(team,type,cell+off,yaw,false)=="": return cell+off
	return cell

# "" when a building may be put here, else the reason in words. yaw<0: any side will do for the gate.
func can_build(team:int,type:String,cell:Vector2i,yaw:=-1.,paying:=true,more:=0)->String:
	var others=taken()
	var half=float(cfg.size.get(type,[4.])[0])
	var reason=plainly_no(team,type,cell,others)
	if reason=="": reason=ground_reason(rect_at(centre(cell),half))
	if reason=="": reason=too_close(team,type,cell,yaw,others)
	if reason=="" and not approachable(team,centre(cell),half): reason="Строителю не подъехать к площадке"
	return reason if reason!="" or not paying else unpaid(team,type,more)
func unpaid(team:int,type:String,more:=0)->String:
	var purse=sim.purses[team]
	var reason=purse.shortage(purse.price(type),purse.elements_of(type))
	return reason if reason!="" else purse.no_energy(purse.energy_of(type),more)

# ---------- a building behind its own power plant ----------
# Energy that the stations in the line of this builder will add before he gets to the next order, less what already
# waits for it. A building ordered on that promise takes its energy only when its turn comes.
func promised(u)->int:
	var line=[u.order]+u.queue
	# what is ordered now goes to the end of the line, and behind a patrol or a post nobody ever gets to anything
	if line.any(func(o): return o.type in ["patrol","hold"]): return 0
	if not line.any(is_station): return 0
	# A station being finished by two builders still feeds the side only once.
	var stations={}
	var own={}
	for b in sim.units_of(u.team):
		if b.kind!="builder" or not b.alive: continue
		for o in [b.order]+b.queue:
			if o.type in ["patrol","hold"]: break
			if not is_station(o): continue
			stations[o.point]=true
			if b==u: own[o.point]=true
	var purse=sim.purses[u.team]
	var plant=int(cfg.energy.plant)
	var local=own.size()*plant
	var total=mini(purse.cap()-purse.supply(),stations.size()*plant)
	for p in plans:
		if p.team!=u.team or not p.has("waits"): continue
		var cost=purse.energy_of(p.type)
		total-=cost
		if line.any(func(o): return o.get("plan")==p): local-=cost
	return maxi(0,mini(local,total))
func credit(list:Array)->int: return list.reduce(func(a,u): return maxi(a,promised(u)) if u.kind=="builder" else a,0)
# An order to put up a station, or to finish one.
func is_station(o:Dictionary)->bool:
	return o.type=="build" and o.get("what","")=="powerplant" and (o.get("plan") in plans or (o.has("target") and o.target.alive and o.target.progress<1.))
# Will this builder get to a station by himself? Behind a patrol or a post nobody ever gets to anything.
func brings_station(v)->bool:
	for o in [v.order]+v.queue:
		if is_station(o): return true
		if o.type in ["patrol","hold"]: return false
	return false
# The turn of a building that was ordered on a promise. True when it may start. Otherwise he never just stands: he takes
# a station that lies further on in his own line or was left half done, waits for the one of another builder and says so,
# or gives the building up with its money back and says what is missing.
func settled(u,p:Dictionary)->bool:
	if not p.has("waits"): return true
	var purse=sim.purses[u.team]
	var need:int=purse.energy_of(p.type)
	var lack:String=purse.no_energy(need)
	if lack=="":
		purse.reserve("s%d"%p.id,need)
		p.erase("waits")
		return true
	if purse.supply()<purse.cap():
		var own=u.queue.filter(is_station)
		var left=forsaken(u.team).filter(func(b): return b.kind=="powerplant" and sim.clock-float(b.get_meta("shut",-1e9))>30.)
		if own or left:
			var first={"type":"build","target":left[0],"what":"powerplant","point":left[0].at} if own.is_empty() else own[0]
			u.queue.erase(first)
			u.queue.push_front(u.order)
			sim.drill.start(u,first)
			tell(u.team,p,"%s подождёт: сначала станция")
			return false
		if sim.units.values().any(func(v): return v!=u and v.team==u.team and v.kind=="builder" and v.alive and brings_station(v)):
			tell(u.team,p,"%s ждёт станцию другого строителя")
			return false
	drop_plan(p)
	p.erase("told")
	tell(u.team,p,"%s: стройка снята, минералы вернулись. "+lack.replace("%","%%"))
	return false
func tell(team:int,p:Dictionary,words:String):
	if p.has("told"): return
	p.told=true
	sim.note_at=centre(p.cell)
	sim.note.emit(team,words%NAMES[p.type])
# Profile S: some buildings ask for a finished factory of the side.
func needs_factory(team:int,type:String)->String:
	if not SRules.on(cfg,"needs_factory") or not type in cfg.s.needs_factory.buildings: return ""
	return "" if not sim.works.finished(team,"factory").is_empty() else "Сначала нужен завод"
# Profile S: a turret stands at an own base, the headquarters or an outpost, and a base holds no more than its number.
# Every turret, standing or ordered, counts for the nearest base within the radius.
func turret_bases(team:int)->Array:
	var out=[]
	for u in sim.units.values():
		if u.team==team and u.alive and (u.kind=="hq" or u.kind=="outpost"): out.append(u.at)
	return out
func base_of(bases:Array,p:Vector2)->int:
	var best:=float(cfg.s.turret_bases.radius)
	var pick:=-1
	for i in bases.size():
		var d:float=p.distance_to(bases[i])
		if d<=best:
			best=d
			pick=i
	return pick
func turrets_at(b)->int:
	var bases:=turret_bases(b.team)
	var at:=bases.find(b.at)
	return sim.units.values().filter(func(u): return u.team==b.team and u.alive and u.kind=="turret" and base_of(bases,u.at)==at).size()
# but: an order that is not to count, the one that is asked about.
func turret_refusal(team:int,c:Vector2,but=null)->String:
	var bases:=turret_bases(team)
	var at:=base_of(bases,c)
	if at<0: return "Турель ставится у своей базы: штаба или Форпоста"
	var most:=int(cfg.s.turret_bases.max)
	var held:=0
	for u in sim.units.values(): if u.team==team and u.alive and u.kind=="turret" and base_of(bases,u.at)==at: held+=1
	for p in plans: if p.team==team and p.type=="turret" and (but==null or p.id!=but.id) and base_of(bases,centre(p.cell))==at: held+=1
	return "" if held<most else "У этой базы уже %d турели"%most
# May this base be given up by its owner (the site cancelled, the outpost taken down)? Its turrets would be left with no base, or
# crowd the next one over its number: a site put up and cancelled again was a way to any number of turrets. Lost in battle it
# is another matter: the turrets that were paid for go on standing, only no new one is added to them.
func leaves_turrets(b)->String:
	if not SRules.on(cfg,"turret_bases") or not b.kind in ["hq","outpost"]: return ""
	var now_:=turret_bases(b.team)
	var after:=now_.filter(func(p): return p!=b.at)
	var mine:=now_.find(b.at)
	var load_:={}
	var touched:={}
	for u in sim.units.values():
		if u.team!=b.team or not u.alive or u.kind!="turret": continue
		var to:=base_of(after,u.at)
		load_[to]=load_.get(to,0)+1
		if base_of(now_,u.at)==mine: touched[to]=true
	for to in touched: if to<0 or load_[to]>int(cfg.s.turret_bases.max): return "Сначала снеси турели у этого Форпоста"
	return ""
# A turret ordered while the base still stood, and the base is gone or full by the time the builder has come.
func late_turret(p:Dictionary)->String:
	if p.type!="turret" or not SRules.on(cfg,"turret_bases"): return ""
	return turret_refusal(p.team,centre(p.cell),p)
# The parts of the answer, the cheap ones first; siting.gd asks them one at a time.
func plainly_no(team:int,type:String,cell:Vector2i,others:Array)->String:
	if type=="hq": return "Второй штаб строить нельзя"
	if not type in TYPES or sim.works.late.closed(type)!="": return "Такого здания нет"
	var post:Dictionary=sim.traits.rule(type) if type in POSTS else {}
	if post and not post.on: return "Такого здания нет"
	var need:int=preload("res://rts/economy.gd").building_tier(cfg,type)
	if need>sim.purses[team].tier: return preload("res://rts/economy.gd").refusal(cfg,need)
	var unlock:=TurretRule.refusal(cfg,sim.works.tech,team,type)
	if unlock!="": return unlock
	var gate:=needs_factory(team,type)
	if gate!="": return gate
	var map=sim.stage.map
	var c=centre(cell)
	var r=rect_at(c,float(cfg.size[type][0]))
	if not Rect2(map.org+Vector2.ONE*CELL,Vector2(map.cells)*CELL-Vector2.ONE*CELL*2.).encloses(r): return "За краем карты"
	var hq=sim.bases[team]
	if hq==null or not hq.alive: return "Штаба больше нет"
	if sim.explored.is_valid() and not sim.explored.call(team,c): return "Эта земля ещё не разведана"
	var per_base:=type=="turret" and SRules.on(cfg,"turret_bases")
	if not per_base and post.has("max") and count_of(team,type)>=int(post.max): return "Турелей не больше %d"%int(post.max)
	if per_base:
		var full:=turret_refusal(team,c)
		if full!="": return full
	if type=="reactor":
		var limit:String=sim.works.late.drive.construction_refusal(count_of(team,type))
		if limit!="": return limit
	# an outpost goes to the far ore, wherever that lies; a turret only on the own ground
	if type=="turret":
		if not on_own(team,c,float(cfg.size[type][0])): return "Турель ставится только на своей земле"
	elif type!="outpost" and not in_zone(team,c,float(cfg.size[type][0])): return "Только у своей земли или рядом со строителем"
	# standing on a building reads as broken ground, so it is told apart first
	for q in others:
		if r.intersects(q[0]): return "Здесь уже стоит здание"
	return ""
func too_close(team:int,type:String,cell:Vector2i,yaw:float,others:Array)->String:
	var c=centre(cell)
	var r=rect_at(c,float(cfg.size[type][0]))
	for q in others:
		if r.grow(CELL-.05).intersects(q[0]): return "Нужна свободная клетка до соседнего здания"
	for q in others:
		if q[1].size!=Vector2.ZERO and r.intersects(q[1]): return "Это место перед воротами"
	for p in dock_lines():
		if r.grow(WIDE).has_point(p): return "Перекроет подъезд к месту сдачи сырья"
	if yaw<0.:
		if auto_yaw(team,type,cell)<0.: return "К воротам не подъехать" if type in DOCKS else "Воротам некуда открыться"
	elif not open_for_gate(apron(type,c,yaw),others): return "Воротам некуда открыться: поверни (R)"
	elif type in DOCKS and not dock_free(c,yaw,others): return "К воротам не подъехать: поверни (R)"
	return ""

# Pays and reserves; the building appears when a builder gets there.
func place(team:int,type:String,cell:Vector2i,yaw:=-1.,more:=0)->Dictionary:
	var reason=can_build(team,type,cell,yaw,true,more)
	if reason!="": return {"reason":reason}
	if yaw<0.: yaw=auto_yaw(team,type,cell)
	var purse=sim.purses[team]
	var p={"id":next_plan,"team":team,"type":type,"cell":cell,"yaw":yaw,"rect":rect_at(centre(cell),float(cfg.size[type][0])),"cost":purse.price(type),"elements":purse.elements_of(type)}
	next_plan+=1
	purse.pay(p.cost,p.elements)
	if purse.no_energy(purse.energy_of(type))!="": p.waits=true
	else: purse.reserve("s%d"%p.id,purse.energy_of(type))
	plans.append(p)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_planned",team,"Construct.place",{"plan":p})
	return {"reason":"","plan":p}

func drop_plan(p,refund:=true):
	if not p in plans: return
	plans.erase(p)
	var purse=sim.purses[p.team]
	purse.release("s%d"%p.id)
	if refund: purse.refund(p.cost,p.elements)
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_plan_dropped",p.team,"Construct.drop_plan",{"plan":p,"refund_m":p.cost if refund else 0.,"refund_e":p.elements if refund else 0.})

# A plan nobody is going to build any more is given back in full.
func sweep():
	if plans.is_empty(): return
	var wanted={}
	for u in sim.units.values():
		if u.kind!="builder": continue
		for o in [u.order]+u.queue:
			if o.has("plan"): wanted[o.plan.id]=true
	for p in plans.duplicate():
		if not wanted.has(p.id): drop_plan(p)

# ---------- the builder ----------
static func fresh()->Dictionary: return {"state":"idle","t":0.,"spot":Vector2.ZERO,"face":Vector2.DOWN,"still":0.,"hp":INF}

func leave(u):
	var j=u.job
	if u.m.pinned: Crawl.release(u.m)
	var rig=u.body.rig
	# dead with the frame still folding after "stop": the action is cleared already, and a wreck folds nothing itself
	if not u.alive: rig.lost()
	elif rig.action!="": rig.stop()
	j.state="idle"
	j.still=0.
	j.t=0.

# Begun and left: nobody is on the way to it or has it in his line.
func forsaken(team:int)->Array:
	var busy={}
	var out=[]
	for u in sim.units.values():
		if u.team!=team or not u.alive: continue
		if u.kind=="builder":
			for o in [u.order]+u.queue: if o.type=="build" and o.has("target"): busy[o.target]=true
		elif u.building() and u.progress<1.: out.append(u)
	return out.filter(func(b): return not busy.has(b))
# The one a builder who has just finished goes back to by itself: the nearest, not under fire, not one it could not
# drive up to a moment ago. The computer's side sees to that with orders of its own (bot/base.gd).
func unfinished(u):
	var rule=sim.traits.rule("builder")
	if not rule.get("resume",false) or sim.works.deposits.bold.has(u.team): return null
	var list=forsaken(u.team).filter(func(b): return sim.clock-b.hit_at>float(rule.resume_calm) and sim.clock-float(b.get_meta("shut",-1e9))>30.)
	list.sort_custom(func(a,b): return a.at.distance_squared_to(u.pos())<b.at.distance_squared_to(u.pos()))
	return list[0] if list else null
# Somebody prints at it right now: the machine shows the work by itself.
func at_work(b)->bool: return sim.units.values().any(func(u): return u.kind=="builder" and u.team==b.team and u.order.get("target")==b and u.job.state=="build")

# Somebody else of the side is turning to it, backing up or printing.
func taken_up(u,target)->bool:
	return sim.units_of(u.team).any(func(v): return v!=u and v.kind=="builder" and v.order.get("target")==target and v.job.state in ["turn","back","build"])

func reachable(from:Vector2,to:Vector2)->bool:
	var path=sim.field.route(from,to)
	return not path.is_empty() and path[-1].distance_to(to)<2.

# It backs up to a side of the site, tail to the wall: the portal opens over the tail. Best against the middle,
# but the frame can be shifted, so a little to the left or right will do. [spot, face, how far from the middle]
const TAIL=2.15             # from the wall to the middle of the machine
const SHIFT=1.6
func berths(c:Vector2,half:float)->Array:
	var out=[]
	for off in [0.,SHIFT,-SHIFT]:
		for i in 4:
			var f=Vector2.DOWN.rotated(i*PI*.5)
			out.append([c+f*(half+TAIL)+Vector2(-f.y,f.x)*off,f,absf(off)])
	return out

# Where it stands backed up to that side: at the wall, or a little short of it where rock or wood come under the tail.
func stand_at(b:Array)->Vector2:
	for short in [0.,.4,.8,1.2,1.6]:
		var p:Vector2=b[0]+b[1]*short
		if sim.field.space(p)>=BERTH: return p
	return Vector2.INF

# Is there a side a builder coming from the headquarters can back up to: said before the order, not after.
func approachable(team:int,c:Vector2,half:float)->bool:
	var hq=sim.bases[team]
	var from:Vector2=hq.at+hq.get_meta("front")*9.
	for b in berths(c,half):
		if sim.field.space(b[0]+b[1]*4.)>=1.2 and sim.field.space(b[0]+b[1]*1.5)>=.5 and stand_at(b).is_finite() and reachable(from,b[0]+b[1]*4.): return true
	return false

func berth(u,c:Vector2,half:float,body=null)->bool:
	var j=u.job
	var best=INF
	var found=false
	# half-printed layers go on along the same line if that side is free
	var line=Vector2.ZERO
	if body and body.has_meta("along"):
		var way:Vector2=body.get_meta("along")
		var v=body.global_basis*Vector3(way.x,0,way.y)
		line=Vector2(v.x,v.z)
	for loose in [false,true]:
		for b in berths(c,half):
			var out=b[0]+b[1]*4.
			if sim.field.space(out)<(1.2 if loose else u.m.keep+.1) or sim.field.space(b[0]+b[1]*1.5)<.5: continue
			var stand:=stand_at(b)
			if not stand.is_finite(): continue
			var d=u.m.p.distance_to(out)+b[2]*4.+(12. if line!=Vector2.ZERO and absf(line.dot(b[1]))<.5 else 0.)
			# a pocket of the rocks has room enough and no way in: the route then ends short of it
			if d<best and reachable(u.m.p,out) and drives_out(out,rect_at(c,half),u.team):
				best=d
				j.spot=stand
				j.face=b[1]
				found=true
		if found: return true
	return false

# Will a machine standing there still drive home once the walls are up? Without this a builder that backed up to
# the far side of a factory stood walled in between it and the edge of the map to the end of the match.
# The driver's own grid is asked, with the ground of the walls shut for the question.
func drives_out(from:Vector2,walls:Rect2,team:int)->bool:
	var hq=sim.bases[team]
	if hq==null: return true
	var field=sim.field
	var home:Vector2=hq.at+hq.get_meta("front")*9.
	var reach=walls.grow(field.HULL)
	var start:Vector2i=field.node_near(from)
	var goal:Vector2i=field.node_near(home)
	var shut=[]
	for x in range(floori(reach.position.x*.5),ceili(reach.end.x*.5)+1):
		for y in range(floori(reach.position.y*.5),ceili(reach.end.y*.5)+1):
			var k=Vector2i(x,y)
			if k!=start and k!=goal and reach.has_point(Vector2(k)*2.) and field.paths.is_in_boundsv(k) and not field.paths.is_point_solid(k):
				field.paths.set_point_solid(k)
				shut.append(k)
	var line:PackedVector2Array=field.paths.get_point_path(start,goal,true)
	for k in shut: field.paths.set_point_solid(k,false)
	return not line.is_empty() and line[-1].distance_to(Vector2(goal)*2.)<3.

func step(u,dt:float):
	var j=u.job
	var o=u.order
	if o.type=="build": build(u,dt)

func build(u,dt:float):
	if not sim.diagnostic_full.is_valid():
		build_actual(u,dt)
		return
	var old_state=u.job.state
	var old_order=u.order.type
	build_actual(u,dt)
	if old_state!=u.job.state or old_order!=u.order.type: sim.diagnostic_event("builder_transition",u.team,"Construct.build",{"unit":u.id,"from_state":old_state,"to_state":u.job.state,"from_order":old_order,"to_order":u.order.type})

func build_actual(u,dt:float):
	var j=u.job
	var o=u.order
	var m=u.m
	var target=o.get("target")
	if j.state!="leave":
		if target!=null and (not target.alive or target.progress>=1.):
			leave(u)
			sim.drill.next(u)
			return
		if target==null and not o.plan in plans:
			leave(u)
			sim.drill.next(u)
			return
	var type:String=o.what
	match j.state:
		"idle":
			if target==null and not settled(u,o.plan): return
			var c=target.at if target!=null else centre(o.plan.cell)
			var half=float(cfg.size[type][0])
			# somebody else is already on it: wait beside it
			if target!=null and taken_up(u,target): return
			if not berth(u,c,half,target.body if target!=null else null):
				sim.note_at=u.pos()
				sim.note.emit(u.team,"Строителю не подъехать к площадке")
				if target!=null: target.set_meta("shut",sim.clock)
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_blocked",u.team,"Construct.build",{"builder":u.id,"target":sim.diagnostic_ref(target),"reason":"no_berth"})
				leave(u)
				sim.drill.next(u)
				return
			m.go(j.spot+j.face*4.,.8)
			j.state="to site"
			j.still=0.
			j.t=0.
			j.was=m.p
			j.hung=0.
		"to site":
			var line=j.spot+j.face*4.
			j.t+=dt
			# In a tight place the driver keeps off the walls and dithers short of the line. Near enough and on the right
			# side of it, the machine turns where it is and backs in from there: the way back is straight and clear.
			var off=m.p.distance_to(line)
			# two set out for one site together: the one who comes second waits, else the walls go up twice as fast
			if target!=null and off<EASE and taken_up(u,target):
				m.halt()
				j.state="idle"
				return
			if target==null and off<ASK: ask_aside(u,o.plan.rect,under(u,o.plan.rect))
			j.still=j.still+dt if off<CLOSE and (m.p-j.spot).dot(j.face)>2. else 0.
			m.slow=1.
			if off<EASE:
				# the arc to a point goes through it when its radius is off/2/sin(angle)
				var angle:float=absf(m.dir.angle_to(line-m.p))
				if m.back: angle=PI-angle
				m.slow=clampf(GRIP*m.turn*off*.5/maxf(.01,1. if angle>PI/2. else sin(angle))/m.top,SLOWEST,1.)
			var near:bool=j.still>DITHER and sim.field.straight(m.p,j.spot+j.face*1.5,.5)
			if near or (m.arrived and (off<1.3 or j.t>25.)):
				if target==null:
					if not start(u,o,dt): return
				m.halt()
				j.state="turn"
				j.t=0.
			elif m.arrived:
				m.why=""
				m.go(line,.8)
			else:
				# still driving but not moving: it never arrives, and nothing else here would end it
				if m.p.distance_to(j.get("was",Vector2.INF))>=.5:
					j.was=m.p
					j.hung=0.
				else: j.hung+=dt
				if j.hung>=HUNG:
					sim.note_at=u.pos()
					sim.note.emit(u.team,"Строителю не подъехать к площадке")
					if target!=null: target.set_meta("shut",sim.clock)
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_blocked",u.team,"Construct.build",{"builder":u.id,"target":sim.diagnostic_ref(target),"reason":"hung"})
					leave(u)
					sim.drill.next(u)
		"turn":
			if Crawl.turn(sim.fleet,m,j.face,dt):
				j.state="back"
				j.still=0.
		"back":
			j.still+=dt
			if Crawl.crawl(sim.fleet,m,j.spot,2.4,dt) or j.still>8.:
				j.state="build"
				if not sim.blind: u.body.rig.raise(target.body,float(cfg.time[target.kind])/sim.works.tech.build_rate(u.team))
		"build":
			if advance(target,dt*sim.objects.mult(u.team,"construction")*sim.works.tech.build_rate(u.team)):
				if u.body.rig.action!="": u.body.rig.stop()
				j.state="leave"
				j.still=0.
		"leave":
			j.still+=dt
			if Crawl.crawl(sim.fleet,m,j.spot+j.face*4.,3.,dt) or j.still>6.:
				leave(u)
				sim.drill.next(u)

# Everybody under the ghost drives away, then the walls go up. False while the site is not clear.
func start(u,o:Dictionary,dt:float)->bool:
	var p=o.plan
	var j=u.job
	var inside=under(u,p.rect)
	if inside:
		j.still+=dt
		var foreign=false
		for m in inside:
			var v=sim.unit_of(m.body)
			if v==null or sim.hostile(u.team,v.team): foreign=true
			elif j.still>SHOO:
				m.p=sim.field.settle(out_of(p.rect,m.p,m.keep+1.),m.keep+.5)
				sim.fleet.place(m)
		if j.still<=SHOO: ask_aside(u,p.rect,inside)
		# somebody of the enemy on the spot: nothing to do but wait
		if j.still<=SHOO or foreign: return false
	var late:=late_turret(p)
	if late!="":
		drop_plan(p)
		sim.note_at=centre(p.cell)
		sim.note.emit(u.team,late+". Минералы вернулись")
		return false
	var target=sim.works.raise_building(p.team,p.type,centre(p.cell),p.yaw,p.cost)
	target.job.elements=p.elements
	plans.erase(p)
	sim.purses[p.team].release("s%d"%p.id)
	o.erase("plan")
	o.target=target
	j.still=0.
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_started",u.team,"Construct.start",{"builder":u.id,"plan":p,"building":target.id})
	return true

func under(u,r:Rect2)->Array: return sim.fleet.units.filter(func(m): return m!=u.m and r.grow(m.half_w*.8).has_point(m.p))

func ask_aside(u,r:Rect2,inside:Array):
	for m in inside:
		var v=sim.unit_of(m.body)
		if v!=null and not sim.hostile(u.team,v.team) and (m.arrived or v.order.type in ["idle","hold"]): shoo(v,r)

func out_of(r:Rect2,p:Vector2,extra:float)->Vector2:
	var c=r.get_center()
	var d=(p-c)
	if d.length()<.1: d=Vector2.DOWN
	var k=(r.size.x*.5+extra)/maxf(absf(d.x),absf(d.y))
	return c+d*k

func shoo(v,r:Rect2):
	var to=sim.field.settle(out_of(r,v.pos(),v.m.keep+2.),v.m.keep+.5)
	if v.kind=="harvester":
		sim.works.harvest.leave(v)
		v.m.go(to,1.)
		return
	# out of the way first, then on with what it was told: its order and its line stay behind the drive
	var rest:Array=[] if v.order.type=="idle" or v.order.has("aside") else [{"type":"hold"} if v.order.type=="hold" else v.order]
	rest+=v.queue
	sim.drill.start(v,{"type":"move","point":to,"click":to,"arrive":1.,"pace":v.m.top,"group":[v],"aside":true})
	v.queue=rest

# True when finished.
func advance(b,dt:float)->bool:
	var long=float(cfg.time[b.kind])
	var step=minf(dt/long,1.-b.progress)
	b.progress+=step
	b.hp_left=minf(b.full,b.hp_left+step*b.full*.9)
	b.seen_hp=b.hp_left
	b.body.set_build_progress(b.progress)
	if b.progress<.99999: return false
	b.progress=1.
	b.body.set_build_progress(1.)
	sim.works.finished_building(b)
	return true

