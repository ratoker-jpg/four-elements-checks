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
	if sim.diagnostic_predicate((not bot.cfg.smart or not bot.cfg.has("cover")),bot.team,"cover:23:1"): return false
	if sim.diagnostic_predicate((shade==null and sim.vision!=null),bot.team,"cover:24:1"): shade=sim.vision.shade
	return shade!=null

func work():
	if sim.diagnostic_predicate((not ready()),bot.team,"cover:28:1"): return
	if sim.diagnostic_predicate((not trip.is_empty() and not trip.done),bot.team,"cover:29:1"): weigh()
	else: search()

# ---------- lying in wait ----------
func search():
	if sim.diagnostic_predicate((way.is_empty()),bot.team,"cover:34:1"):
		var starts=bot.war.rivals()
		var hq=bot.view.home()
		if sim.diagnostic_predicate((starts.is_empty() or hq==null),bot.team,"cover:37:2"): return
		for p in sim.field.route(starts[0].pos,hq.at+hq.get_meta("front")*14.):
			var d:float=p.distance_to(hq.at)
			if sim.diagnostic_predicate((d>24. and d<float(bot.cfg.cover.far)),bot.team,"cover:40:3"): way.append(p)
		if sim.diagnostic_predicate((way.is_empty()),bot.team,"cover:41:2"): way.append(Vector2.INF)
		return
	if sim.diagnostic_predicate((not way[0].is_finite()),bot.team,"cover:43:1"): return
	# the wood has changed: is the place still a hiding place?
	if sim.diagnostic_predicate((hideout.is_finite() and stamp!=shade.version),bot.team,"cover:45:1"):
		stamp=shade.version
		if sim.diagnostic_predicate((hidden(hideout,gate)<.45),bot.team,"cover:47:2"):
			hideout=Vector2.INF
			best=0.
			looked=0
		return
	if sim.diagnostic_predicate((looked>=way.size()*RINGS.size()),bot.team,"cover:52:1"): return
	var i:int=looked/RINGS.size()
	var ring:float=RINGS[looked%RINGS.size()]
	looked+=1
	for a in 14:
		var p:Vector2=way[i]+Vector2.from_angle(a*TAU/14.)*ring
		if sim.diagnostic_predicate((sim.field.space(p)<ROOM or sim.stage.map.footing(p)!="grass" or shade.between(p,way[i])),bot.team,"cover:58:2"): continue
		if sim.diagnostic_predicate((not bot.base.spots.clear_of_lanes(p,4.)),bot.team,"cover:59:2"): continue
		var score:=hidden(p,i)
		if sim.diagnostic_predicate((score<.6 or score<=best+.02),bot.team,"cover:61:2"): continue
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
		if sim.diagnostic_predicate((d>30.),bot.team,"cover:73:2"): break
		if sim.diagnostic_predicate((d<11.),bot.team,"cover:74:2"): continue
		n+=1
		shut+=int(shade.between(way[k],p))
	return float(shut)/n if n>=3 else 0.

# ---------- a way round ----------
# Asks for one more point between two that shows the machines to as few known enemies as may be. The answer comes some
# steps later: null until then, INF when straight is as good.
func round_(from:Vector2,to:Vector2):
	if sim.diagnostic_predicate((not ready()),bot.team,"cover:83:1"): return Vector2.INF
	if sim.diagnostic_predicate((trip.is_empty() or trip.to.distance_to(to)>12.),bot.team,"cover:84:1"):
		var eyes=[]
		for g in bot.view.ghosts.values(): if sim.diagnostic_predicate((g.pos.distance_to(to)<90.),bot.team,"cover:86:37"): eyes.append(g.pos)
		for b in bot.view.foe_buildings(): eyes.append(b.pos)
		var side:=from.direction_to(to).orthogonal()
		var left=[Vector2.INF]
		for f in [.45,.7]: for off in [-45.,-28.,28.,45.]: left.append(from.lerp(to,f)+side*off)
		trip={"from":from,"to":to,"eyes":eyes,"left":left,"half":INF,"least":INF,"pick":Vector2.INF,"done":eyes.is_empty()}
	if sim.diagnostic_predicate((not trip.done),bot.team,"cover:92:1"): return null
	var out=trip.pick
	trip={}
	return out
# One road a call.
func weigh():
	if sim.diagnostic_predicate((trip.left.is_empty()),bot.team,"cover:98:1"):
		trip.done=true
		return
	var p:Vector2=trip.left[0]
	if sim.diagnostic_predicate((not p.is_finite()),bot.team,"cover:102:1"):
		trip.least=shown(trip.from,trip.to)*.8
		trip.left.pop_front()
	elif sim.diagnostic_predicate((trip.half==INF),bot.team,"cover:105:1"):
		p=sim.field.settle(p,2.5)
		trip.left[0]=p
		if sim.diagnostic_predicate((sim.field.space(p)<2.),bot.team,"cover:108:2"): trip.left.pop_front()
		else: trip.half=shown(trip.from,p)
	else:
		var cost:float=trip.half+shown(p,trip.to)
		trip.half=INF
		trip.left.pop_front()
		if sim.diagnostic_predicate((cost<trip.least),bot.team,"cover:114:2"):
			trip.least=cost
			trip.pick=p
func shown(a:Vector2,b:Vector2)->float:
	var line=sim.field.route(a,b)
	var sum:=float(line.size())*.05      # a longer road is worse by itself
	for i in range(0,line.size(),4):
		for e in trip.eyes:
			if sim.diagnostic_predicate((e.distance_squared_to(line[i])<784. and not shade.between(e,line[i])),bot.team,"cover:122:3"): sum+=1.
	return sum
