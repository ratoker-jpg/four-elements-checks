extends RefCounted
# What the player's plate says about raw material and energy: how much waits, how much a minute, who takes the energy.
# Only reads the match. Lives in ui_state.gd, one for a running match.
const Names=preload("res://rts/names.gd")
const R2=preload("res://rts/r2.gd")
const SPAN=60.             # rates are taken over the last minute
const LEAST=20.            # at the start of a match over no less than this
const STEP=1.
const CLASSES=["лёгкий","средний","тяжёлый"]      # hulls of the three levels
var sim
var marks=[]               # [clock, mined, brought, converted]
var piled=false

func _init(match_): sim=match_

static func sum(list:Array)->float: return list.reduce(func(a,b): return a+b,0.)

# {waiting, mined, digging, bringing, sorting, could, separators, piled, stalled}: the rates are a minute
func raw(team:int)->Dictionary:
	var purse=sim.purses[team]
	var now=[sim.clock,purse.mined,purse.brought,purse.converted]
	if marks.is_empty() or sim.clock-marks[-1][0]>=STEP: marks.append(now)
	while marks.size()>1 and sim.clock-marks[1][0]>=SPAN: marks.pop_front()
	var span=maxf(LEAST,sim.clock-marks[0][0])
	var rate=range(1,4).map(func(i): return roundi((now[i]-marks[0][i])/span*60.))
	var stores=[]
	var could=0.
	var tech=sim.works.tech
	for u in sim.units_of(team):
		if u.kind!="separator" or u.progress<1.: continue
		if R2.on(sim.econ):
			stores.append(0.)
			if not tech.refitting(u) or R2.grows_on(sim.econ,u): could+=R2.speed(sim.econ,R2.level(u))*tech.speed(u)
			continue
		stores.append(float(u.job.store))
		# a halved or a quickened one takes in as much as its own cycle says, one under rebuilding nothing
		var cycle=tech.cycle(u)
		if not tech.refitting(u): could+=float(cycle.raw)/float(cycle.time)*60.*tech.speed(u)*pace(team)
	var waiting:float=purse.stock if R2.on(sim.econ) else sum(stores)
	# too much for them: two loads before one separator, or more is brought than they can take. Told until the heap is small again
	var load=R2.cargo_limit(false) if R2.fixed_cargo(sim.econ) else float(sim.econ.cargo)
	var most=stores.max() if stores else 0.
	if R2.on(sim.econ): most=waiting/maxi(1,stores.size())      # one heap for all of them
	piled=not stores.is_empty() and (most>=load*2. or (rate[1]>could and waiting>=load) or (piled and most>=load))
	return {"waiting":int(waiting),"mined":int(purse.mined),"digging":rate[0],"bringing":rate[1],"sorting":rate[2],"could":roundi(could),"separators":stores.size(),"r2":R2.on(sim.econ),"piled":piled,"stalled":purse.deficit() and not stores.is_empty()}

# Some rules make the separators of a faction quicker.
func pace(team:int)->float: return float(sim.traits.separator_rate(team)) if sim.traits.has_method("separator_rate") else 1.

# Who holds the energy: {buildings, workers, tanks, ordered: [sum, words], hq, plants, plant}
func energy(team:int)->Dictionary:
	var purse=sim.purses[team]
	var found={"buildings":{},"workers":{},"tanks":{},"ordered":{}}
	for key in purse.reserved:
		var n=int(purse.reserved[key])
		var u=sim.units.get(int(key.substr(1))) if key[0]=="u" else null
		var part="ordered"
		var what=""
		if u==null: what="site" if key[0]=="s" else "order"
		elif u.building():
			part="buildings" if u.progress>=1. else "ordered"
			what=u.kind if u.progress>=1. else "site"
		elif u.worker():
			part="workers"
			what=u.kind
		else:
			part="tanks"
			what=CLASSES[int(sim.econ.tier.hull[u.body.hull_type])-1]
		var id=[what,n]
		found[part][id]=found[part].get(id,0)+1
	var out={"hq":int(sim.econ.energy.hq)*purse.hq,"plants":purse.plants,"plant":int(sim.econ.energy.plant)}
	for part in found:
		var all=0
		var ids=found[part].keys()
		ids.sort_custom(func(a,b): return a[1]<b[1] if a[0]==b[0] else a[0]<b[0])
		for id in ids: all+=id[1]*found[part][id]
		out[part]=[all,", ".join(ids.map(func(id): return words(id[0],found[part][id],id[1])))]
	return out

# "сепаратор 8 × 2": who, how much one takes, how many of them
static func words(what:String,count:int,each:int)->String:
	var title=Names.of(what).to_lower()
	if what=="site": title="стройка"
	elif what=="order": title="заказ"
	return (title+" "+str(each)+(" × %d"%count if count>1 else "")).strip_edges()
