extends RefCounted
# The deposits of the map with the stocks of the duel rules: what is left, who works where, where to go next.
var sim
var cfg
var list=[]              # {o, node, klass, at, r, left, full, endless, dead, users:{unit id -> spot}}
var ranked_cache={}      # team -> [[path length, deposit]]
var bold={}              # team -> true: the computer's side. It knows where the ore lies and asks nobody
var feared={}            # team -> {deposit's place: until when}: a harvester was driven away from there
# What lies at every base in all, raw: rules.json, economy.home_stock, one number or {"2": .., "4": ..} by how many play
# (three count as four); no number there or 0 is what the map has. A series compares with `trial`.
const HOME_ORE=60.       # metres from the headquarters, as the bot counts the ore of its base
static var trial=0.
var careful=true         # the switch of the rule below: rules.json, economy.auto_next

func _init(match_):
	sim=match_
	cfg=sim.econ
	careful=bool(cfg.get("auto_next",true))
	for o in sim.stage.map.ores:
		if o.gone or not is_instance_valid(o.node): continue
		var klass:String=o.node.klass
		var endless=klass=="endless"
		var full=0. if endless else float(cfg.stock.get(klass,400.))
		if not endless: o.node.set_amount(1.)
		list.append({"o":o,"node":o.node,"klass":klass,"at":o.at,"r":o.r,"left":full,"full":full,"endless":endless,"dead":false,"users":{}})

# Every deposit of a base becomes smaller or larger in the same measure; the rest of the map stays. Called by match.gd once
# the headquarters stand.
func stock_home():
	var told=cfg.get("home_stock",0.)
	var want=trial if trial>0. else float(told.get("2" if sim.lost.count(false)<3 else "4",0.) if told is Dictionary else told)
	if want<=0.: return
	for hq in sim.bases:
		if hq==null: continue
		var own=list.filter(func(d): return not d.endless and d.at.distance_to(hq.at)<HOME_ORE)
		var sum=own.reduce(func(a,d): return a+d.full,0.)
		for d in own:
			d.full*=want/sum
			d.left=d.full

func alive(d)->bool: return d!=null and not d.dead
func at(p:Vector2):
	for d in list:
		if not d.dead and d.at.distance_to(p)<d.r+1.: return d
	return null
func slots(d)->int: return int(cfg.slots.get(d.klass,2))
func room(d,u)->bool: return d.users.has(u.id) or d.users.size()<slots(d)

func take(d,amount:float)->float:
	if d.dead: return 0.
	if d.endless: return amount
	var got=minf(amount,d.left)
	d.left-=got
	if is_instance_valid(d.node): d.node.set_amount(d.left/d.full)
	if d.left<=.001: deplete(d)
	return got

func deplete(d):
	d.dead=true
	d.left=0.
	d.users.clear()
	if is_instance_valid(d.node): d.node.set_amount(0.)
	var t=Time.get_ticks_usec()
	sim.works.blocks.open_deposit(d.o,reroute)
	sim.works.cost("deposit",t)

# Free ground at the rim of the deposit where this machine can stand and others can pass behind.
func spot(d,u)->Vector2:
	if d.users.has(u.id): return d.users[u.id]
	var m=u.m
	var home:Vector2=sim.bases[u.team].at
	var best=INF
	var pick=Vector2.INF
	for pass_i in 3:
		var reach=maxf(d.r*.81+2.95,d.r+m.keep+.35+pass_i*.8)
		for i in 24:
			var q=d.at+Vector2.from_angle(i*TAU/24.)*reach
			if sim.field.space(q)<m.keep+.1: continue
			if pass_i==0 and sim.field.space(q+d.at.direction_to(q)*3.2)<1.5: continue
			if d.users.values().any(func(s): return s.distance_to(q)<4.6): continue
			var w=q.distance_to(home)+q.distance_to(m.p)*.2
			if w<best and sim.field.paths.is_in_boundsv(sim.field.node_near(q)):
				best=w
				pick=q
		if pick.is_finite(): break
	return pick

func claim(d,u,p:Vector2): d.users[u.id]=p
func vacate(u):
	for d in list: d.users.erase(u.id)

func way(team:int,d)->float:
	var hq=sim.bases[team]
	var from:Vector2=hq.at+hq.get_meta("front")*9.
	var to=d.at+d.at.direction_to(from)*(d.r+2.2)
	var line=sim.field.route(from,to)
	var long=0.
	for i in line.size()-1: long+=line[i].distance_to(line[i+1])
	if line.is_empty() or line[-1].distance_to(to)>d.r+7.: long=10000.+from.distance_to(d.at)
	return long

# A way may have opened: only the unreachable ones are measured again. Measuring all of them costs a long frame,
# so it is done once, when the match starts; buildings hardly change the order.
func reroute():
	for team in ranked_cache:
		ranked_cache[team]=ranked_cache[team].filter(func(pair): return not pair[1].dead)
		var moved=false
		for pair in ranked_cache[team]:
			if pair[0]<10000.: continue
			pair[0]=way(team,pair[1])
			moved=moved or pair[0]<10000.
		if moved: ranked_cache[team].sort_custom(func(a,b): return a[0]<b[0])

# Path length from the gate of the headquarters, "by the road", not through rocks.
func ranked(team:int)->Array:
	if ranked_cache.has(team): return ranked_cache[team]
	var out=[]
	for d in list:
		if not d.dead: out.append([way(team,d),d])
	out.sort_custom(func(a,b): return a[0]<b[0])
	ranked_cache[team]=out
	return out

# Own choice of a harvester: the nearest from the base with a free place; the endless one only when nothing else is left.
# A player's harvester goes only where the land is scouted and quiet; with no such place it stays and asks (harvest.gd).
# A side of the computer prefers the same, but goes to the others rather than stand.
const WATCH=26.          # metres round a deposit in which an armed enemy makes it unsafe
const HOME=60.           # metres round the headquarters where the ore is known from the start
const FEAR=40.           # seconds a place is avoided after a harvester has fled from it
func choose(u)->Array:
	if not careful: return pick_of(u)
	var got=pick_of(u,func(d): return scouted(u.team,d) and quiet(u.team,d))
	return got if got or not bold.has(u.team) else pick_of(u)
func scouted(team:int,d)->bool:
	return not sim.explored.is_valid() or sim.bases[team].at.distance_to(d.at)<HOME or sim.explored.call(team,d.at)
func quiet(team:int,d)->bool:
	if feared.get(team,{}).get(d.at,0.)>sim.clock: return false
	for u in sim.units.values():
		if u.combat() and sim.hostile(team,u.team) and u.pos().distance_to(d.at)<WATCH and sim.visible_to(team,u): return false
	return true
func fear(team:int,d):
	if d==null: return
	if not feared.has(team): feared[team]={}
	feared[team][d.at]=sim.clock+FEAR
func pick_of(u,fits:=Callable())->Array:
	for endless in [false,true]:
		for pair in ranked(u.team):
			var d=pair[1]
			if d.dead or d.endless!=endless or pair[0]>=10000. or not room(d,u): continue
			if fits.is_valid() and not fits.call(d): continue
			var p=spot(d,u)
			if p.is_finite(): return [d,p]
	return []

# The nodes are shared with the next match of the same stage: put them back.
func restore():
	var map=sim.stage.map
	map.hold()
	for d in list:
		var o=d.o
		o.gone=false
		o.shade=1.
		o.bare=0.
		if not o in map.ores: map.ores.append(o)
		var n=d.node
		if not is_instance_valid(n): continue
		n.show()
		if n.dying>=0.:
			for f in n.puffs: f[0].queue_free()
			n.puffs.clear()
			n.dying=-1.
			n.set_process(true)
			if n.rock: n.rock.set_instance_shader_parameter("sink",0.)
			if n.glow: n.glow.visible=not n.klass in ["tiny","small"]
		if not d.endless: n.set_amount(1.)
	map.laid=false
	map.paint_ores()
