extends RefCounted
# The laboratory of the bot: which machines this match will be fought with, what to open for them and when,
# the perks, the levels of the factory, the pairs of the buildings. It asks only tech.gd about its own side.
# Numbers and the lists of machines: bot.json, "study".
const POSTS=["turret","radar","outpost"]
var bot
var sim
var view
var tech
var cfg:Dictionary
var plan_:Dictionary       # the doctrine of this match
var title=""
var tastes={}              # pair -> which half it will take, drawn once: the style leans one way
var mix_=[]                # what the factories should make now, counted again when something opens
var known=-1

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	tech=sim.works.tech
	cfg=bot.book.study
	var list=cfg.doctrines.keys()
	title=list[bot.rng.randi()%list.size()]
	plan_=cfg.doctrines[title]
	for of in cfg.halves:
		# the posts came later: drawn aside, so that the rest of the bot goes on as it did
		tastes[of]=float(hash([bot.rng.seed,of])%1000)/1000. if of in POSTS or of in tech.SECOND or of in tech.THIRD or of in tech.FOURTH else bot.rng.randf()

# The half this style leans to is taken six times out of ten, the other one the rest: neither may be known beforehand.
var told={}                # pair -> half, for series that compare two halves
func half_of(of:String)->String:
	if told.has(of): return told[of]
	var q=cfg.halves[of]
	var first:bool=bot.styles[0][1] in q.first_for      # the style it began with: later nearly everybody turns to economy
	var lean=float(cfg.lean)
	return q.pair[0] if (tastes[of]<lean)==first else q.pair[1]

# The pairs of brief 102 by what the side has before it now, so that no half is always the one. No dice: with the
# pairs switched off the bot goes on exactly as without them.
func half_now(of:String)->String:
	if told.has(of): return told[of]      # a series that compares two halves
	match of:
		# its harvesters have been driven off lately, or the ore by the base is gone and no outpost shortens the road: faster;
		# else carry more, which pays better on a short road
		"harvester": return "harvester_speed" if chased() or (bot.base.count("outpost")<1 and bot.base.posts.far_ore()!=null) else "harvester_cargo"
		# it builds far from home: an outpost, or the far ore that asks for one
		"builder": return "builder_floor" if bot.base.count("outpost")>0 or bot.base.posts.far_ore()!=null else "builder_fast"
		# elements to spare (a pile, or a separator that cooks more of them): the laboratory is what holds it back
		"laboratory": return "laboratory_fast" if view.purse.elements>=float(cfg.pair_elements) or tech.sides[bot.team].half.get("separator","")=="separator_elements" else "laboratory_cheap"
		"reactor": return "reactor_long" if view.done("factory").size()>1 else "reactor_strong"
		"shield": return "shield_wide" if view.of("tank").size()>=int(cfg.pair_army) else "shield_hard"
	return ""

# One of its harvesters was driven from its ore under fire in the last pair_hit seconds. A hit at the base is not
# that: there is always one by the time the pair is studied.
func chased()->bool:
	var ore=bot.sim.works.deposits
	return ore.feared.get(bot.team,{}).values().any(func(until): return until-ore.FEAR>view.now()-float(cfg.pair_hit))

# ---------- what to make ----------
# The list of the doctrine, as much of it as is open; what is closed gives its share to the light ones of the start.
func mix()->Array:
	var tier:int=view.purse.tier
	var stamp:int=tech.sides[bot.team].done.size()*10+tier
	if stamp==known: return mix_
	known=stamp
	mix_=[]
	var missing=0.
	for k in list_of(tier):
		if tech.closed_kit(bot.team,k[0],k[1])=="": mix_.append(k)
		else: missing+=float(k[2])
	if missing>0.:
		for k in list_of(1)+(list_of(2) if tier>2 else []):
			if tech.closed_kit(bot.team,k[0],k[1])=="" and not mix_.any(func(q): return q[0]==k[0] and q[1]==k[1]): mix_.append([k[0],k[1],float(k[2])*missing])
	return mix_
func list_of(tier:int)->Array: return cfg.start if tier<2 else plan_[str(mini(tier,3))]

# ---------- what to study ----------
# In the order of need; the first one that can still be had is what the elements are kept for.
func wishes()->Array:
	var out=[]
	var tier:int=view.purse.tier
	var parts=[]
	for t in [2,3]:
		if t>tier: break
		for k in list_of(t):
			for what in [k[1],k[0]]: if not what in parts and not tech.opened(bot.team,what): parts.append(what)
	# so many with every level before anything else
	var first=maxi(0,int(cfg.opens_first)*(tier-1)-(tech.sides[bot.team].open.size()-tech.cfg.open.start.size()))
	for i in mini(first,parts.size()): out.append("open_"+parts[i])
	if bot.cfg.smart:
		# cheap, needs no refit and pays back at once: right after the first opens, so that it is at work by minute 12
		if view.of("harvester").size()>0: out.append(half_now("harvester"))
		out.append("factory_m1")
		if tier>=3: out.append("factory_m2")
		out.append_array(perks())
	for i in range(first,parts.size()): out.append("open_"+parts[i])
	if bot.cfg.smart:
		for of in ["separator","factory"]+POSTS: if view.done(of).size()>0: out.append(half_of(of))
		if view.of("builder").size()>0: out.append(half_now("builder"))
		for of in ["laboratory","reactor","shield"]: if view.done(of).size()>0: out.append(half_now(of))
		out.append_array(tech.percents.wishes(bot.team,bot.rng.seed))      # last: nothing else waits for them
	return out

# The pairs of what it really has on the field, the most of it first.
func perks()->Array:
	var have={}
	for u in view.of("tank"):
		for k in [u.body.hull_type,u.body.turret_type]: have[k]=have.get(k,0)+1
	var list=[]
	for of in cfg.halves:
		if of in ["separator","factory"]+POSTS or have.get(of,0)<2 or not tech.book.has(cfg.halves[of].pair[0]): continue
		list.append([-have[of],of])
	list.sort_custom(func(a,b): return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
	return list.map(func(q): return half_of(q[1]))

func step()->bool:
	if tech.free: return false
	var labs=view.done("laboratory")
	if refits():
		bot.tell("study",["refit"])
		return true
	if labs.is_empty():
		bot.tell("study",["no_lab"])
		return false
	var idle=labs.filter(func(u): return u.job.queue.is_empty())
	if idle.is_empty():
		bot.tell("study",["busy"])
		return false
	var p=view.purse
	# the next level of the headquarters comes first when its time is near
	var kept=0.
	if view.hq().alive and p.tier<bot.tier_target() and sim.works.research[bot.team]==null: kept=float(sim.econ.tier.research[str(p.tier+1)].elements)
	kept+=bot.late.kept()
	var line=tech.ordered(bot.team)
	for id in wishes():
		if not tech.book.has(id) or tech.known(bot.team,id) or line.has(id): continue
		var it:Dictionary=tech.book[id]
		if it.rival!="" and (tech.known(bot.team,it.rival) or line.has(it.rival)): continue
		if not tech.conditions(bot.team,it,line).is_empty(): continue
		# what opens a machine never waits for the headquarters: without it the level is of no use
		var keep=kept if it.kind!="open" else 0.
		var lab=tech.taker(it,idle)
		var cost:Dictionary=tech.price(lab,it)
		if p.elements-keep<cost.elements:
			bot.tell("study",["elements",id,float(cost.elements),keep])
			return false
		if p.minerals<cost.minerals:
			bot.base.saving+=float(cost.minerals)
			bot.tell("study",["minerals",id,float(cost.minerals)])
			return false
		var done:bool=not bot.order([lab],{"type":"study","what":id}).done.is_empty()
		bot.tell("study",["order" if done else "wait",id])
		return done
	bot.tell("study",["nothing"])
	return false

# The studied half into every building of the kind, one at a time, when the money does not hurt.
func refits()->bool:
	if not bot.cfg.smart: return false
	var r=tech.cfg.pair.refit
	if view.purse.minerals<float(r.minerals)+float(cfg.refit_spare): return false
	# a house being rebuilt stands: one at a time in the whole base, never all of it at once
	if view.buildings().any(func(u): return tech.refitting(u)): return false
	for of in ["separator","factory"]+POSTS+["laboratory","reactor","shield"]:
		if not tech.sides[bot.team].half.has(of): continue
		for b in view.done(of):
			# a gun or a shield is not put out of work with the enemy at hand
			if of in ["turret","shield"] and view.seen.any(func(v): return v.combat() and v.alive and v.pos().distance_to(b.pos())<float(cfg.refit_clear)): continue
			if tech.fit(b)=="" and (of!="factory" or b.job.queue.is_empty()) and not (of=="reactor" and sim.works.late.drive.burning(b)): return not bot.order([b],{"type":"refit"}).done.is_empty()
	return false

# When does it want a laboratory: with the second level, a separator and a factory standing; a beginner thinks of it late.
func wants_lab()->bool:
	return not tech.free and view.purse.tier>=2 and sim.clock>=float(bot.cfg.lab) and view.done("separator").size()>0 and view.done("factory").size()>0 and bot.base.count("laboratory")<1
