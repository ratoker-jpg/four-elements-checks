extends RefCounted
# Percents after a perk (step 5 of the concept): once a side has a perk of a gun or a hull, the laboratory offers a
# few plain improvements of it, and one of them may be taken. tech.gd keeps the list, the queue and the money; this
# file says what is special about these studies. Numbers: rules.json, "tech.percent". No words for the player here.
# A share in "gives" is added to every number of the tank that goes by that name (below).
const DAMAGE=["damage_min","damage_max","damage_per_shot","damage_per_sec","crit_damage","damage_per_pellet","burn_damage_per_sec"]
const GUN={"damage":DAMAGE,"reload":["reload","charge"],"turret":["turret_turn_speed","turret_turn_accel"],"heal":["heal_per_sec"],"vampire":["self_heal_pct"],
	"time":["time_to_overheat"],"cone":["cone_angle"],"chill":["chill"],"ignite":["ignite"],"stay":["stay"],"recharge":["energy_recharge"]}
# How fast a flame sets fire and how long it burns, how fast the cold bites: not in the tables of the guns, 1 until a percent.
const OWN=["chill","ignite","stay"]
const HULL={"speed":["maxSpeed"],"turn":["maxTurnSpeed","turnAcceleration","reverseTurnAcceleration"],"grip":["sideAcceleration"]}
var tech
var cfg:Dictionary
var taken=[]       # per team: gun or hull -> the id it has taken
var halves={}      # gun or hull -> the perk half that is named when a perk is still missing

func _init(tech_):
	tech=tech_
	cfg=tech.cfg.get("percent",{"on":false})
	for team in tech.sim.sides.size(): taken.append({})

# The list: after the perks, so that the order of the screen stays as it was.
func write():
	if not cfg.on: return
	for of in cfg.of:
		if not cfg.get("rest",true) and of in cfg.get("rest_of",[]): continue
		var perk={}
		for id in tech.book:
			if tech.book[id].kind=="perk" and tech.book[id].of==of:
				perk=tech.book[id]
				break
		if perk.is_empty(): continue
		halves[of]=perk.id
		for what in cfg.of[of]:
			var id="%s_plus_%s"%[of,what]
			tech.book[id]={"id":id,"kind":"percent","section":perk.section,"of":of,"rival":"","tier":perk.tier,"price":tech.price_of(cfg),"time":float(cfg.time),"gives":cfg.gives[what]}

# ---------- which one may be taken ----------
func lost(team:int,it:Dictionary)->bool: return it.kind=="percent" and taken[team].get(it.of,it.id)!=it.id
func conditions(team:int,it:Dictionary,line:Dictionary)->Array:
	if it.kind!="percent": return []
	for id in line:
		if id!=it.id and tech.book[id].kind=="percent" and (tech.book[id].section==it.section if mut_("percents") else tech.book[id].of==it.of): return [{"what":"rival"}]
	if not tech.sides[team].half.has(it.of): return [{"what":"before","id":halves[it.of]}]
	return []
func learned(team:int,it:Dictionary):
	taken[team][it.of]=it.id
	tech.perks.dress_all(team,it.of)

# ---------- on a tank ----------
# Called at the end of perks.dress: the numbers of the perk are already there. Everything is counted from what the
# rules say, never from what is on the tank, so dressing twice changes nothing.
func dress(u):
	var t=u.body
	var mine:Dictionary=taken[u.team]
	if mine.has(t.turret_type): arm(t,tech.book[mine[t.turret_type]].gives)
	if mine.has(t.hull_type): plate(u,tech.book[mine[t.hull_type]].gives)

func arm(t,gives:Dictionary):
	var a:Dictionary=t.stats.duplicate()
	for k in OWN: if gives.has(k): a[k]=a.get(k,1.)
	if gives.has("spill"): a.spill=true      # the cold reaches the enemies beside the one aimed at (duel_fight.gd)
	for k in gives:
		for f in GUN.get(k,[]):
			if a.has(f): a[f]*=1.+float(gives[k])
	t.stats=a
	t.damage=(a.damage_min+a.damage_max)*.5 if a.has("damage_min") else a.get("damage_per_sec",a.get("damage_per_shot",0.))
	t.gun.turret_turn_speed=deg_to_rad(a.turret_turn_speed)
	t.gun.turretTurnAcceleration=deg_to_rad(a.turret_turn_accel)
	if gives.has("reload"): t.gun.reload=1000.*(a.charge if t.turret_type=="railgun" else a.reload)
	if gives.has("recharge"): t.gun.energyRechargeSpeed=a.energy_recharge

func plate(u,gives:Dictionary):
	var t=u.body
	var h:Dictionary=tech.perks.hull_numbers(t,u.c.hull_half)      # a half that changes the hull stays under the percent
	for k in gives:
		for f in HULL.get(k,[]): h[f]*=1.+float(gives[k])
	t.h=h
	u.m.top=h.maxSpeed
	u.m.turn=h.maxTurnSpeed
	if gives.has("grip"): t.steady*=1.-float(gives.grip)
	if gives.has("hp"):
		var hulls=tech.sim.hulls
		var full:float=hulls.hulls[t.hull_type].hp*hulls.m_level_multipliers[str(t.hull_mod)].hp*(1.+float(gives.hp))
		if not is_equal_approx(full,t.max_hp):
			t.hp*=full/t.max_hp
			t.max_hp=full
			u.seen_hp=t.hp

# ---------- the bot ----------
# One percent of every perk it has, drawn aside of its other chances, the way its halves of the posts are.
func wishes(team:int,seed_:int)->Array:
	var out=[]
	for of in halves:
		if not tech.sides[team].half.has(of) or taken[team].has(of): continue
		var list:Array=cfg.of[of]
		out.append("%s_plus_%s"%[of,list[hash([seed_,of,"percent"])%list.size()]])
	return out

# proof only: all five swaps are on, unless the first argument "m_<name>" picks one (m_none: none)
static func mut_(k:String)->bool:
	var a=OS.get_cmdline_user_args()
	return a.size()==0 or not a[0].begins_with("m_") or a[0]=="m_"+k
