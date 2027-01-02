extends RefCounted
# The deposits of the map with the stocks of the duel rules: what is left, who works where, where to go next.
const SRules=preload("res://rts/s_rules.gd")
var sim
var cfg
var list=[]              # {o, node, klass, at, r, left, full, endless, dead, users:{unit id -> spot}}
var taken=[]             # deposits the rules took off the map for this match (Profile S): kept only for restore()
var ranked_cache={}      # team -> [[path length, deposit]]
var bold={}              # team -> true: the computer's side. It knows where the ore lies and asks nobody
var controller_levels={} # own controller difficulty; no hidden game info
var center_filters={}    # registered callbacks only for opted-in HARD seats
var door_filters={}      # optional Hard S observed-route guard; never a player rule
var feared={}            # team -> {deposit's place: until when}: a harvester was driven away from there
# What lies at every base in all, raw: rules.json, economy.home_stock, one number or {"2": .., "4": ..} by how many play
# (three count as four); no number there or 0 is what the map has. A series compares with `trial`.
const HOME_ORE=60.       # metres from the headquarters, as the bot counts the ore of its base
static var trial=0.
var careful=true         # the switch of the rule below: rules.json, economy.auto_next
var written=false         # the map says itself how much lies in every deposit ("stock" in its "ores"): no rule counts it anew
var stock_grouped=false   # opt-in region stocks are assigned exactly once, with the original HQs

func _init(match_):
	sim=match_
	cfg=sim.econ
	careful=bool(cfg.get("auto_next",true))
	var stocks={}
	for q in sim.stage.map.data.get("ores",[]): if q.has("stock"): stocks[sim.stage.map.pt(q.at).snapped(Vector2.ONE*.1)]=float(q.stock)
	for o in sim.stage.map.ores:
		if o.gone or not is_instance_valid(o.node): continue
		var klass:String=o.node.klass
		var endless=klass=="endless"
		var full=0. if endless else float(cfg.stock.get(klass,400.))
		if stocks.has(o.at.snapped(Vector2.ONE*.1)) and not endless:
			full=stocks[o.at.snapped(Vector2.ONE*.1)]
			written=true
		if not endless: o.node.set_amount(1.)
		list.append({"o":o,"node":o.node,"klass":klass,"at":o.at,"r":o.r,"left":full,"full":full,"endless":endless,"dead":false,"users":{}})

# Every deposit of a base becomes smaller or larger in the same measure; the rest of the map stays. Called by match.gd once
# the headquarters stand.
func stock_home():
	if written: return
	var told=cfg.get("home_stock",0.)
	var want=trial if trial>0. else float(told.get("2" if sim.lost.count(false)<3 else "4",0.) if told is Dictionary else told)
	if stock_grouped: return
	var map_rules:Dictionary=base_rules()
	if not map_rules.is_empty():
		stock_grouped=true
		stock_bases(map_rules)
		return
	if stock_groups_on():
		stock_grouped=true
		group_stocks(want)
		return
	if want<=0.: return
	for hq in sim.bases:
		if hq==null: continue
		var own=list.filter(func(d): return not d.endless and d.at.distance_to(hq.at)<HOME_ORE)
		var sum=own.reduce(func(a,d): return a+d.full,0.)
		for d in own:
			d.full*=want/sum
			d.left=d.full

# Profile S: the map as bases. rules.json, economy.s.bases.maps.<map>; a map with no rules there keeps the usual stocks.
func base_rules()->Dictionary:
	if not SRules.on(cfg,"bases"): return {}
	var title:String=sim.stage.map_file.get_file().get_basename().trim_prefix("map_")
	var q:Dictionary=cfg.s.bases.maps.get(title,{})
	return q if not q.get("zones",[]).is_empty() else {}
# The endless druse goes, a few deposits come, and every finite one counts for the nearest base: a base holds its number.
func stock_bases(q:Dictionary):
	var map=sim.stage.map
	if q.get("remove_endless",false):
		for d in list.duplicate():
			if d.endless and not d.dead: take_away(d)
	var n:=0
	for a in q.get("add",[]):
		add_deposit(a,n)
		n+=1
	var groups:Array=q.zones.map(func(_z): return [])
	for d in list:
		if d.endless or d.dead: continue
		var best:=0
		for i in range(1,q.zones.size()):
			if d.at.distance_squared_to(map.pt(q.zones[i].at))<d.at.distance_squared_to(map.pt(q.zones[best].at)): best=i
		groups[best].append(d)
		d.stock_group=str(q.zones[best].get("name",""))
	for i in q.zones.size(): normalize_stock(groups[i],float(q.zones[i].stock))
	sim.works.blocks.flush()
func take_away(d):
	# out of the list altogether, not only dead: whoever looks for an endless deposit (the bot, a siege) must not find it,
	# or it sends harvesters there again and again, and each order starts their swing over, so nothing is ever dug
	list.erase(d)
	taken.append(d)
	d.dead=true
	d.left=0.
	if is_instance_valid(d.node): d.node.hide()
	sim.works.blocks.open_deposit(d.o)
	d.o.bare=0.
	sim.stage.map.paint_ores()
# A deposit the rules put down for this match only (restore takes it away). The ground under it is closed like a wall.
func add_deposit(a:Dictionary,n:int):
	var map=sim.stage.map
	var p:Vector2=map.pt(a.at)
	var node=preload("res://deposit.gd").new()
	node.of_class(str(a["class"]))
	node.variant=int(a.get("variant",0))
	sim.stage.add_child(node)
	node.position=sim.stage.place(p)
	var r:float=node.diameter*.53
	var o:Dictionary=map.add_ore(p,r,node)
	sim.works.blocks.add(-200-n,Rect2(p-Vector2.ONE*r*.8,Vector2.ONE*r*1.6))
	var full:=float(cfg.stock.get(node.klass,400.))
	node.set_amount(1.)
	list.append({"o":o,"node":node,"klass":node.klass,"at":p,"r":r,"left":full,"full":full,"endless":false,"dead":false,"users":{},"added":-200-n})

# Separate R2 game-rule candidate. No new stocks when R2 or the region option is OFF.
func stock_groups_on()->bool:
	var r:Dictionary=cfg.get("r2",{})
	return bool(r.get("on",false)) and bool(r.get("stock_groups",{}).get("on",false))

# A finite deposit belongs to the nearest active starting HQ for stock accounting only.
# Iterating seats in order breaks exact distance ties deterministically. This does not
# restrict who can gather the ore, and it is never redone when a headquarters falls.
func group_stocks(home_stock:float):
	var q:Dictionary=cfg.r2.stock_groups
	var near_end=maxf(HOME_ORE,float(q.near_end_m))
	var groups:Array=[]
	var seats:Array=[]
	for team in sim.bases.size():
		groups.append({"home":[],"near":[],"far":[]})
		var hq=sim.bases[team]
		if hq!=null and hq.alive and not sim.lost[team]: seats.append(team)
	for d in list:
		if d.endless or d.dead: continue
		var best=INF
		var owner=-1
		for team in seats:
			var distance:float=d.at.distance_squared_to(sim.bases[team].at)
			if distance<best:
				best=distance
				owner=team
		if owner<0: continue
		var zone="home" if best<HOME_ORE*HOME_ORE else ("near" if best<near_end*near_end else "far")
		d.stock_team=owner
		d.stock_group=zone
		groups[owner][zone].append(d)
	for team in seats:
		var near_stock=float(q.near_stock)
		var far_stock=float(q.far_stock)
		# The borders of the zones were measured on "Duel". Some maps for four have no deposit between home and near_end_m:
		# that side's near ore was simply lost. With more than two sides an empty zone hands its ore to the other one.
		if sim.sides.size()>2:
			if groups[team].near.is_empty(): far_stock+=near_stock
			elif groups[team].far.is_empty(): near_stock+=far_stock
		normalize_stock(groups[team].home,home_stock)
		normalize_stock(groups[team].near,near_stock)
		normalize_stock(groups[team].far,far_stock)

# The original class proportions, one exact group total. No deposit is created for an empty group.
# Assign the small floating remainder to the last deposit, in deterministic map order.
func normalize_stock(group:Array,want:float):
	if group.is_empty() or want<=0. or not is_finite(want): return
	var sum:float=group.reduce(func(a,d): return a+float(d.full),0.)
	if sum<=0.: return
	var remaining=want
	for i in group.size():
		var d=group[i]
		var amount=remaining if i==group.size()-1 else want*float(d.full)/sum
		d.full=amount
		d.left=amount
		remaining-=amount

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
	if d.has("added"): sim.works.blocks.remove(d.added)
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

# Where a machine comes to a deposit from. On a map of bases they stand in an arc, and the straight line to one may end in the gap between
# two neighbours, for one seat and not for the other: there it is the side that looks at the middle of its base.
func open_side(d,from:Vector2)->Vector2:
	var map=sim.stage.map
	for q in map.data.get("bases",[]):
		var p:Vector2=map.pt(q.at)
		if d.at.distance_to(p)<27.: return p
	return from
func way(team:int,d)->float:
	var hq=sim.bases[team]
	var from:Vector2=hq.at+hq.get_meta("front")*9.
	var to=d.at+d.at.direction_to(open_side(d,from))*(d.r+2.2)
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
# Only selected computer sides lose the omniscient fallback. The player's auto-choice stays as it was.
func bot_policy_enabled(team:int,key:String)->bool:
	var q:Dictionary=cfg.get("k4",{}).get(key,{})
	if bool(q.get("hard_only",false)) and controller_levels.get(team,"")!="hard": return false
	var teams:Array=q.get("teams",[])
	if not bool(q.get("on",false)) or not bold.has(team) or team<0 or team>=sim.sides.size(): return false
	if teams.is_empty(): return true
	# JSON numbers arrive as floats. Accept only real, integral, in-range seat ids.
	# An invalid mask fails closed, not as the empty (all computer seats) mask.
	var selected=false
	for seat in teams:
		if not (seat is int or seat is float): return false
		if not is_finite(float(seat)) or float(seat)!=floorf(float(seat)) or seat<0 or seat>=sim.sides.size(): return false
		if int(seat)==team: selected=true
	return selected

func bot_visibility_enabled(team:int)->bool: return bot_policy_enabled(team,"bot_ore_visibility")
func bot_late_expansion_enabled(team:int)->bool: return bot_policy_enabled(team,"bot_late_expansion")

# Exactly the same home grouping used for stock_home() today. No new stock or region rules.
func home_ore(team:int,d)->bool:
	var hq=sim.bases[team]
	return hq!=null and not d.endless and d.at.distance_to(hq.at)<HOME_ORE

# An explored deposit's live amount is shown on its player card. A not-yet-explored home
# deposit is conservatively counted as full: never infer a hidden change from dead/left.
func known_home_stock(team:int)->Dictionary:
	var initial=0.
	var remaining=0.
	for d in list:
		if not home_ore(team,d): continue
		initial+=float(d.full)
		remaining+=float(d.left) if not sim.explored.is_valid() or sim.explored.call(team,d.at) else float(d.full)
	return {"initial":initial,"remaining":remaining}

func home_expansion_ready(team:int)->bool:
	if sim.bases[team]==null or not sim.bases[team].alive: return false
	var stock=known_home_stock(team)
	var fraction=clampf(float(cfg.k4.bot_late_expansion.home_fraction),0.,1.)
	return float(stock.remaining)<=float(stock.initial)*fraction+.001

func auto_permitted(team:int,d,allow_far:=true)->bool:
	return (allow_far or home_ore(team,d)) and scouted(team,d) and quiet(team,d)

# Includes a new worker's named rally deposit, not just automatic selection.
func inherited_permitted(team:int,d)->bool:
	if bot_policy_enabled(team,"p11_expansion") and scouted(team,d) and feared.get(team,{}).get(d.at,-INF)<=sim.clock:
		var danger=sim.units.values().any(func(u):return u.alive and sim.hostile(team,u.team) and sim.visible_to(team,u) and (u.combat() or u.kind=="turret") and u.pos().distance_to(d.at)<WATCH)
		if danger: return false
		for b in sim.units_of(team):
			if b.kind=="outpost" and b.alive and b.progress>=1. and b.at.distance_to(d.at)<26.: return true
	if bot_late_expansion_enabled(team):
		return auto_permitted(team,d,home_ore(team,d) or home_expansion_ready(team))
	return not bot_visibility_enabled(team) or auto_permitted(team,d)

func door_permitted(u,d)->bool:return not door_filters.has(u.team) or door_filters[u.team].permitted_deposit(u,d)
func door_position(u,p:Vector2)->bool:return not door_filters.has(u.team) or door_filters[u.team].permitted_position(u,p)

func choose(u)->Array:
	if bot_late_expansion_enabled(u.team):
		var go_far=home_expansion_ready(u.team)
		return pick_of(u,func(d): return auto_permitted(u.team,d,go_far))
	if bot_visibility_enabled(u.team): return pick_of(u,func(d): return auto_permitted(u.team,d))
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
			if center_filters.has(u.team) and not center_filters[u.team].call(u,d): continue
			if not door_permitted(u,d):continue
			if fits.is_valid() and not fits.call(d): continue
			var p=spot(d,u)
			if p.is_finite(): return [d,p]
	return []

# The nodes are shared with the next match of the same stage: put them back.
func restore():
	var map=sim.stage.map
	map.hold()
	list.append_array(taken)
	taken.clear()
	for d in list:
		var o=d.o
		if d.has("added"):
			map.ores.erase(o)
			if is_instance_valid(d.node): d.node.queue_free()
			continue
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
