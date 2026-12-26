extends RefCounted
# How a clever bot uses the woods (brief 65): a place to lie in wait behind trees by the road to its base, and a way round
# for a raid that keeps trees between it and those it knows of. It asks the trees of the map, never the hidden enemy.
# Everything is worked out a little at a time, so no step of the match carries the whole search. Numbers: bot.json, "cover".
var bot
var sim
var shade                # rts/shade.gd of the match, null when trees hide nothing
var hideout=Vector2.INF  # where to lie in wait
var gate:=-1              # the point of the road under its guns
var way=PackedVector2Array()       # from the rival towards the own base, only its last part
var looked:=0             # how far the search has come: rings of places round the points of the road
var best=0.
var stamp=-1
var trip={}              # the way round being looked for: {from, to, eyes, left, least, pick, done}
const RINGS:Array[float]=[8.,11.,14.]
const ROOM=2.4

func _init(bot_):
	bot=bot_
	sim=bot.sim

func ready()->bool:
	if not bot.cfg.smart or not bot.cfg.has("cover"): return false
	if shade==null and sim.vision!=null: shade=sim.vision.shade
	return shade!=null

func work():
	if not ready(): return
	if not trip.is_empty() and not trip.done: weigh()
	else: search()

# ---------- lying in wait ----------
func search():
	if way.is_empty():
		var starts=bot.war.rivals()
		var hq=bot.view.home()
		if starts.is_empty() or hq==null: return
		for p in sim.field.route(starts[0].pos,hq.at+hq.get_meta("front")*14.):
			var d:float=p.distance_to(hq.at)
			if d>24. and d<float(bot.cfg.cover.far): way.append(p)
		if way.is_empty(): way.append(Vector2.INF)
		return
	if not way[0].is_finite(): return
	# the wood has changed: is the place still a hiding place?
	if hideout.is_finite() and stamp!=shade.version:
		stamp=shade.version
		if hidden(hideout,gate)<.45:
			hideout=Vector2.INF
			best=0.
			looked=0
		return
	if looked>=way.size()*RINGS.size(): return
	var i:int=looked/RINGS.size()
	var ring:float=RINGS[looked%RINGS.size()]
	looked+=1
	for a in 14:
		var p:Vector2=way[i]+Vector2.from_angle(a*TAU/14.)*ring
		if sim.field.space(p)<ROOM or sim.stage.map.footing(p)!="grass" or shade.between(p,way[i]): continue
		if not bot.base.spots.clear_of_lanes(p,4.): continue
		var score:=hidden(p,i)
		if score<.6 or score<=best+.02: continue
		best=score
		hideout=p
		gate=i
		stamp=shade.version

# Share of the road before point i from which this place cannot be seen.
func hidden(p:Vector2,i:int)->float:
	var n:=0
	var shut:=0
	for k in range(i-1,-1,-1):
		var d:=way[k].distance_to(p)
		if d>30.: break
		if d<11.: continue
		n+=1
		shut+=int(shade.between(way[k],p))
	return float(shut)/n if n>=3 else 0.

# ---------- a way round ----------
# Asks for one more point between two that shows the machines to as few known enemies as may be. The answer comes some
# steps later: null until then, INF when straight is as good.
func round_(from:Vector2,to:Vector2):
	if not ready(): return Vector2.INF
	if trip.is_empty() or trip.to.distance_to(to)>12.:
		var eyes=[]
		for g in bot.view.ghosts.values(): if g.pos.distance_to(to)<90.: eyes.append(g.pos)
		for b in bot.view.foe_buildings(): eyes.append(b.pos)
		var side:=from.direction_to(to).orthogonal()
		var left=[Vector2.INF]
		for f in [.45,.7]: for off in [-45.,-28.,28.,45.]: left.append(from.lerp(to,f)+side*off)
		trip={"from":from,"to":to,"eyes":eyes,"left":left,"half":INF,"least":INF,"pick":Vector2.INF,"done":eyes.is_empty()}
	if not trip.done: return null
	var out=trip.pick
	trip={}
	return out
# One road a call.
func weigh():
	if trip.left.is_empty():
		trip.done=true
		return
	var p:Vector2=trip.left[0]
	if not p.is_finite():
		trip.least=shown(trip.from,trip.to)*.8
		trip.left.pop_front()
	elif trip.half==INF:
		p=sim.field.settle(p,2.5)
		trip.left[0]=p
		if sim.field.space(p)<2.: trip.left.pop_front()
		else: trip.half=shown(trip.from,p)
	else:
		var cost:float=trip.half+shown(p,trip.to)
		trip.half=INF
		trip.left.pop_front()
		if cost<trip.least:
			trip.least=cost
			trip.pick=p
func shown(a:Vector2,b:Vector2)->float:
	var line=sim.field.route(a,b)
	var sum:=float(line.size())*.05      # a longer road is worse by itself
	for i in range(0,line.size(),4):
		for e in trip.eyes:
			if e.distance_squared_to(line[i])<784. and not shade.between(e,line[i]): sum+=1.
	return sum
