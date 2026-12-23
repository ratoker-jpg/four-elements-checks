extends RefCounted
# One side's purse, buildings and production. Pure numbers: no nodes, no map.
var cfg
var minerals=0.
var elements=0
var raw_in=0.          # everything the harvesters have brought
var sites=[]           # {type, plan:[x,z,yaw], state: plan|work|done, progress, store, cycle, phase, left, kit, since}
var orders=[]          # workers being made in the headquarters: [kind, seconds left]
var clock=0.
var log={}             # event -> second

func _init(settings):
	cfg=settings
	minerals=cfg.minerals

func add_site(type:String,x:float,z:float,yaw:float):
	sites.append({"type":type,"at":Vector2(x,z),"yaw":yaw,"state":"plan","progress":0.,"store":0.,"cycle":0.,"phase":"idle","left":0.,"kit":[],"made":0})

func done(type:String)->Array: return sites.filter(func(s): return s.type==type and s.state=="done")
func powered()->bool: return not done("powerplant").is_empty()
func price(kit:Array)->float:
	return roundf((cfg.hull_cost[kit[0]]+cfg.gun_cost[kit[1]])*(1.+cfg.level_cost*(kit[2]+kit[3])))

# The first building of the plan that can be paid for. The second plant and separator wait for savings.
func next_site():
	for i in sites.size():
		var s=sites[i]
		if s.state=="done": continue
		if s.state=="work": return s
		var cost=cfg.cost[s.type]
		return s if minerals>=cost else null
	return null
func begin(s):
	if s.state!="plan": return
	s.state="work"
	minerals-=cfg.cost[s.type]
func build(s,dt:float)->bool:
	s.progress=minf(1.,s.progress+dt/cfg.build_time[s.type])
	if s.progress<1.: return false
	s.state="done"
	var k=s.type+("" if not log.has(s.type) else " 2")
	log[k]=snappedf(clock,.1)
	return true

func deliver(amount:float,s=null):
	raw_in+=amount
	if not log.has("first ore"): log["first ore"]=snappedf(clock,.1)
	# the headquarters sorts the first ore by hand, without elements
	if s: s.store+=amount
	else: minerals+=amount*.5

func order(kind:String)->bool:
	if minerals<cfg.cost[kind]: return false
	minerals-=cfg.cost[kind]
	orders.append([kind,float(cfg.worker_time)])
	return true

func step(dt:float)->Array:
	clock+=dt
	var ready=[]
	for s in sites:
		if s.state!="done": continue
		if s.type=="separator":
			if s.cycle>0. or s.store>=cfg.raw_per_cycle:
				if s.cycle==0.: s.store-=cfg.raw_per_cycle
				s.cycle+=dt
				if s.cycle>=cfg.cycle:
					s.cycle=0.
					minerals+=cfg.minerals_per_cycle
					elements+=1
	for i in range(orders.size()-1,-1,-1):
		orders[i][1]-=dt
		if orders[i][1]<=0.: ready.append(orders.pop_at(i)[0])
	return ready
