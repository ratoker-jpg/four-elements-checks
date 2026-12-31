extends RefCounted
# The household: workers, energy, what to build next and where, research, and the way out of a dead end.
var bot
var sim
var view
var spots
var posts             # turrets, the radar and the outpost (posts.gd)
var saving=0.             # minerals kept for what must come next
var no_room={}            # type -> time until which it is not tried
var stuck={}              # builder id -> [time the plan was given, its cell]
var energy_hold=0         # energy the army must leave free for a building
var worker_hold=0         # and for the workers that keep the side alive
var picked={}             # type -> cell found, ordered on the next decision
var tried={}              # cell -> plans given for it: a place that keeps coming to nothing is left alone
var stage=""             # what the building of the next thing waits for, for the journal of a match
var sent={}               # site id -> [builders sent to it in vain, since when, how far the walls have got]
var why_=""               # by what next_type() chose last, only told to the window of the developer
var had_separator=false   # economy.r2: it has had one, so none now means it was lost
const GIVE_UP=4           # after so many goes without a brick laid
const PATIENCE=20.        # and no sooner than this
const HALT=40.            # so long on the way to a site, not getting anywhere and no wall growing: he is stuck
const HEADWAY=8.          # metres that count as getting somewhere: a machine that dithers against a wall stays within them
var going={}              # builder id -> [when he last got somewhere, where he stood, how far the walls were, the site]

const Spots=preload("res://rts/bot/spots.gd")
const Posts=preload("res://rts/bot/posts.gd")
const R2=preload("res://rts/r2.gd")

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	spots=Spots.new(bot)
	posts=Posts.new(bot)

# Notes about builders that are gone and sites that are built or gone.
func tidy():
	if stuck or sent or going:
		var mine:Dictionary=view.mine()
		for id in stuck.keys(): if not mine.has(id): stuck.erase(id)
		for id in going.keys(): if not mine.has(id): going.erase(id)
		for id in sent.keys(): if not mine.has(id) or mine[id].progress>=1.: sent.erase(id)
	spots.tidy()

func step():
	tidy()
	saving=0.
	energy_hold=0
	var hq=view.hq()
	if hq==null or not hq.alive: return
	if count("separator")>0: had_separator=true
	elif lost_separator(): saving+=view.purse.price("separator")
	# before anything else is spent, while there is somebody to dig and somebody to build
	if lost_separator() and roomy("separator") and view.of("builder").size()>0 and view.of("harvester").size()>0:
		construct()
		return
	if workers(hq): return
	if research(hq): return
	construct()

# economy.r2: the last separator is gone, only the trickle of the headquarters is left: it comes back first of all.
func lost_separator()->bool: return R2.on(sim.econ) and had_separator and count("separator")==0

# ---------- workers ----------
# Only a factory makes them; they share its line with the tanks.
func queued(kind:String)->int:
	var n=0
	for b in view.buildings(): n+=b.job.queue.filter(func(q): return q.get("kind","")==kind).size()
	return n

func workers(_hq)->bool:
	var p=view.purse
	var builders=view.of("builder").size()+queued("builder")
	var harvesters=view.of("harvester").size()+queued("harvester")
	var gates=view.done("factory")
	# nobody digs: the money for a harvester (and for the factory that makes it) is taken back from wherever it went
	if harvesters==0:
		var need=p.price("harvester")+(p.price("factory") if count("factory")==0 else 0.)
		if p.minerals<need and raise_money():
			bot.tell("worker",["raise","harvester",need])
			return true
	# tanks share the line and the grid: the energy of the workers that keep the side alive is not theirs
	worker_hold=(maxi(0,2-harvesters)+maxi(0,1-builders))*p.energy_of("harvester")
	energy_hold=worker_hold
	var kind=""
	if harvesters<1: kind="harvester"
	elif builders<1: kind="builder"
	elif harvesters<bot.plan("harvesters"): kind="harvester"
	elif builders<int(bot.cfg.get("builders",1)): kind="builder"
	elif builders<2 and needs_hand(): kind="builder"
	if kind=="":
		bot.tell("worker",[])
		return false
	var price=p.price(kind)
	if harvesters<2 or builders<1: saving+=price
	if gates.is_empty() or queued("harvester")+queued("builder")>0:
		bot.tell("worker",["no_gate" if gates.is_empty() else "queued",kind])
		return false
	# no energy left for the worker that keeps the side alive: the next power plant comes first
	gates.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	var no:String=sim.works.produce.can_worker(bot.team,kind,gates[0])
	if no!="":
		bot.tell("worker",["cant",kind,no])
		return false
	var done:bool=not bot.order(gates,{"type":"train","what":kind}).done.is_empty()
	bot.tell("worker",["order" if done else "wait",kind])
	return done

# No harvester and no money for one: whatever was paid ahead is taken back.
func raise_money()->bool:
	for b in view.buildings():
		if b.progress<1.:
			if b.kind=="factory": continue       # the harvester will come out of it
			return not bot.order([b],{"type":"cancel"}).done.is_empty()
		if b.job.queue.size()>0 and not b.job.queue.any(func(q): return q.get("kind","")=="harvester" or q.get("rescue",false)):
			return not bot.order([b],{"type":"cancel"}).done.is_empty()
	var hq=view.hq()
	if sim.works.research[bot.team]!=null and hq.job.queue.is_empty(): return not bot.order([hq],{"type":"cancel"}).done.is_empty()
	return false

# ---------- research ----------
func research(hq)->bool:
	var p=view.purse
	if p.tier>=bot.tier_target() or sim.works.research[bot.team]!=null:
		bot.tell("tier",[])
		return false
	if view.done("separator").is_empty():
		bot.tell("tier",["no_separator"])
		return false
	if bot.t2_held():
		bot.tell("tier",["held"])
		return false
	if view.of("tank").size()<3 and view.foe_tanks().size()>0 and not bot.t2_due():
		bot.tell("tier",["threat"])
		return false
	var r=sim.econ.tier.research[str(p.tier+1)]
	var no:String=sim.works.produce.can_research(bot.team)
	if no=="":
		bot.tell("tier",["order",p.tier+1])
		return not bot.order([hq],{"type":"research"}).done.is_empty()
	if p.elements>=float(r.elements)*.7: saving+=float(r.minerals)
	bot.tell("tier",["wait",p.tier+1,float(r.minerals),float(r.elements),no])
	return false

# ---------- buildings ----------
func plans(type:String)->int: return sim.works.build.plans.filter(func(q): return q.team==bot.team and q.type==type).size()
func count(type:String)->int: return view.of(type).size()+plans(type)
# Energy there will be when everything begun is finished.
func supply_coming()->int:
	var n=plans("powerplant")+view.of("powerplant").filter(func(u): return u.progress<1.).size()
	return mini(view.purse.cap(),view.purse.supply()+n*int(sim.econ.energy.plant))

# Minerals have been piling up for a while and every gate has work: one more factory, then the pile is watched anew.
# At the end of long matches a bot of two gates sat on two or three thousand. bot.json, "hoard"; a beginner has none of it.
# "duel" is for matches of two sides: between four the bigger armies only made it harder to finish anybody (48 matches
# with it and without, 24.12), and two against two counts as four.
var rich_since=INF
func hoards()->bool: return switched(bot.cfg.hoard.on)
func switched(value)->bool: return str(value)=="true" or str(value)=="duel" and sim.sides.size()==2

# The grid is full below the ceiling of the level, there is money, and the only builder is at another site or on its way
# to one: four fifths of the time without energy went so (journals of 24.12). A second pair of hands. bot.json, "hand".
func needs_hand()->bool:
	var q=bot.cfg.hand
	var p=view.purse
	if not switched(q.on) or p.tier<2 or p.minerals<float(q.minerals): return false
	return p.supply()<p.cap() and p.spare()<int(q.spare) and view.of("builder").all(func(u): return u.order.type=="build")

func needs_gate()->bool:
	var q=bot.cfg.hoard
	if not hoards() or view.purse.minerals<float(q.minerals):
		rich_since=INF
		return false
	rich_since=minf(rich_since,sim.clock)
	var gates=view.done("factory")
	var n=count("factory")
	if view.purse.tier<2 or n!=gates.size() or n<bot.plan("factories") or n>=int(q.gates): return false
	if view.now()<no_room.get("factory",0.): return false      # nowhere to put it: the rest of the building goes on
	return sim.clock-rich_since>=float(q.seconds) and gates.all(func(u): return not u.job.queue.is_empty())

func roomy(type:String)->bool: return view.now()>=no_room.get(type,0.)

# The same type back, with the reason kept for the window of the developer.
func pick_(type:String,why:String)->String:
	why_=why
	return type
func next_type()->String:
	var p=view.purse
	var coming=supply_coming()
	if lost_separator() and roomy("separator"):
		if coming-p.used()>=p.energy_of("separator"): return pick_("separator","lost")
		if coming<p.cap(): return pick_("powerplant","for_separator")
		energy_hold=maxi(energy_hold,p.energy_of("separator"))
	# nobody digs and no factory: it comes before everything else
	if view.of("harvester").is_empty() and count("factory")<1 and coming-p.used()>=p.energy_of("factory"): return pick_("factory","no_digger")
	# the factory fits into the headquarters' own energy: with it first the workers come a minute sooner
	if count("factory")<1 and bot.cfg.opening[0]=="factory" and coming-p.used()>=p.energy_of("factory"): return pick_("factory","opening")
	if count("powerplant")<1: return pick_("powerplant","first_plant")
	for type in bot.cfg.opening:
		if count(type)>0: continue
		# without room for it in the grid a power plant comes first
		if coming-p.used()>=p.energy_of(type): return pick_(type,"opening")
		if coming<p.cap(): return pick_("powerplant","for_"+type)
		energy_hold=maxi(energy_hold,p.energy_of(type))
		return pick_("","cap_"+type)
	# a turret, the radar or an outpost when there is a reason (posts.gd): ahead of the plants the army keeps asking for,
	# or its turn would not come until the grid is at its ceiling. The radar is no such hurry: not ahead of a laboratory
	var post:String=posts.wanted()
	# a type there was no room for a moment ago is passed by: it must not stand in the way of the others
	if post=="radar" and roomy("laboratory") and bot.study.wants_lab(): post=""
	if post!="":
		var need:int=p.energy_of(post)
		energy_hold=maxi(energy_hold,need)      # the army leaves it room
		if need==0 or coming-p.used()-worker_hold>=need: return pick_(post,"post")
		if coming<p.cap(): return pick_("powerplant","for_"+post)
	var after:String=bot.late.wants()
	# a building of T3 that takes no energy (the reactor) does not wait for the plants: the army asks for them without end
	if after!="" and p.energy_of(after)==0: return pick_(after,"late")
	if coming<mini(p.cap(),p.used()+int(bot.cfg.get("ahead",6))): return pick_("powerplant","ahead")
	var wants=[]
	if bot.study.wants_lab(): wants.append("laboratory")
	if after!="": wants.append(after)
	var made:int=sim.works.stats[bot.team].tanks
	if count("separator")<bot.plan("separators") and made>=2: wants.append("separator")
	if count("factory")<bot.plan("factories") and (count("separator")>=(mini(2,bot.plan("separators")) if R2.on(sim.econ) else 2) or p.minerals>150.): wants.append("factory")
	# money piles up: more gates to spend it
	if p.minerals>float(bot.cfg.get("spill",300.)) and count("factory")<int(bot.cfg.factories) and p.cap()-p.used()>=int(bot.cfg.get("spill_room",-999)): wants.append("factory")
	if needs_gate(): wants.append("factory")
	for type in wants:
		if not roomy(type): continue
		var need:int=p.energy_of(type)
		if coming-p.used()-worker_hold>=need: return pick_(type,"extra")      # an extra building never takes a worker's place
		if coming<p.cap(): return pick_("powerplant","for_"+type)
		# at the ceiling of the level: the machines to come leave room for another separator
		if type=="separator": energy_hold=maxi(energy_hold,need)
	# room up to the ceiling of the level while there is money to fill it
	if coming<mini(p.cap(),p.used()+(12 if p.minerals<250. or not bot.cfg.smart else 60)): return pick_("powerplant","room")
	return pick_("","nothing")

func free_builder():
	for u in view.of("builder"):
		if u.order.type!="build": return u
		# sent to walls that stand already, he may drive at a shut way for ever: nothing else tells the bot, which asks
		# only idle builders. He is taken off, and resume() sends him anew or gives the site up
		if u.order.has("target") and halted(u):
			var site=u.order.target
			if bot.order([u],{"type":"stop"}).done:
				var q:Array=sent.get(site.id,[0,view.now(),site.progress])
				q[0]+=1          # a go in vain, the same as those resume() counts
				sent[site.id]=q
				going.erase(u.id)
		# somebody stands on the place and the walls never went up: give the plan up
		# or cannot find the way there: that place is not asked for again
		if u.order.has("plan") and stuck.has(u.id) and bot.view.now()-stuck[u.id][0]>40.:
			if bot.order([u],{"type":"stop"}).done:
				spots.bad[stuck[u.id][1]]=true
				stuck.erase(u.id)
	return null

func halted(u)->bool:
	var site=u.order.target
	var q=going.get(u.id)
	if q==null or q[3]!=site or site.progress>q[2]+.001 or u.pos().distance_to(q[1])>HEADWAY:
		going[u.id]=[view.now(),u.pos(),site.progress,site]
		return false
	return view.now()-q[0]>HALT

# A site nobody can drive up to takes every order and grows by nothing: it is cancelled for the refund and the
# household goes on, elsewhere.
func resume(builder,site):
	var q:Array=sent.get(site.id,[0,view.now(),-1.])
	if site.progress>q[2]+.001: q=[0,view.now(),site.progress]
	sent[site.id]=q
	if q[0]>=GIVE_UP and view.now()-q[1]>=PATIENCE:
		var cell:Vector2i=sim.works.build.cell_of(site.at)
		if bot.order([site],{"type":"cancel"}).done.is_empty(): return
		spots.bad[cell]=true
		sent.erase(site.id)
	elif not bot.order([builder],{"type":"build","target":site}).done.is_empty(): q[0]+=1

func construct():
	var builder=free_builder()
	# a started site without a builder is finished first
	for b in view.buildings():
		if b.progress<1. and builder!=null and not view.of("builder").any(func(u): return u.order.get("target")==b or u.queue.any(func(o): return o.get("target")==b)):
			resume(builder,b)
			stage="site"
			bot.tell("build",["site",b.kind])
			return
	var type=next_type()
	stage="nothing" if type=="" else "no_room "+type
	if type=="" or bot.view.now()<no_room.get(type,0.):
		bot.tell("build",["nothing" if type=="" else "no_room",type,why_])
		return
	var p=view.purse
	var price=p.price(type)
	saving+=price
	stage="builder" if view.of("builder").size()>0 else "no_builder"
	if builder==null:
		bot.tell("build",[stage,type,why_,price])
		return
	stage="price "+type
	if p.shortage(price,p.elements_of(type))!="" or p.no_energy(p.energy_of(type))!="":
		bot.tell("build",["price",type,why_,price,p.elements_of(type),p.energy_of(type)])
		return
	stage="place "+type
	bot.tell("build",["place",type,why_,price])
	# looking for a place and ordering it are both heavy: never in one frame
	if not picked.has(type):
		var found=spots.find(type,bot.late.anchor() if type=="reactor" else posts.anchor(type))
		if found==null: return
		if found==Vector2i(-999,-999): no_room[type]=view.now()+30.
		else: picked[type]=found
		return
	var cell:Vector2i=picked[type]
	if not bot.may(): return
	picked.erase(type)
	var result=bot.order([builder],{"type":"build","what":type,"cell":cell})
	bot.tell("build",["order" if result.done else "refused",type,why_,price,result.reason])
	if result.done:
		stuck[builder.id]=[view.now(),cell]
		if type=="factory": rich_since=INF
		tried[cell]=tried.get(cell,0)+1
		if tried[cell]>=3:
			spots.bad[cell]=true
			tried.erase(cell)
	elif result.reason!="": spots.bad[cell]=true
