extends RefCounted
# One side's purse, energy and level. Pure numbers: no nodes, no map. The same for both sides.
const SRules=preload("res://rts/s_rules.gd")
var cfg
var minerals=0.
var elements=0.
var tier=1
var plants=0                 # finished power plants
var outposts=0               # finished outposts: they give energy in Profile S
var hq_level=1               # the level of the headquarters, Profile S only: there it opens nothing
var hq=1                     # 0 once the headquarters is down
var gift=0                   # energy given by the window of the developer, over the ceiling too
var reserved={}              # key -> energy: units, sites and queued orders
# every movement of money and raw material, so that the books always balance
var start_minerals=0.
var income=0.
var spent=0.
var refunded=0.
var mined=0.                 # raw taken out of deposits
var brought=0.               # raw unloaded at separators and at the headquarters
var converted=0.             # raw eaten by separators
var handed=0.                # raw sorted by hand in the headquarters
var lost_raw=0.              # raw that went down with a harvester or a separator
# ---------- what the summary of a match reads ----------
var made_elements=0.         # elements out of separators
var dock_wait=0.             # seconds harvesters stood waiting for a free dock
var sep_wait=0.              # seconds separators stood waiting for raw
# ---------- economy.r2 (rts/r2.gd); all of it stays zero with the old rules ----------
var stock=0.                 # raw handed in, the common heap of the side
var burned=0.                # raw that was in work in a separator that was lost
var emergency_work=0.        # raw the headquarters is sorting while there is no separator
var emergency_part=0.        # how far it is, 0..1
var emergency_s=0.           # seconds of that work
var mode_s=[0.,0.]           # seconds separators worked: "minerals", "elements"
var part_minerals=0.         # fractions of the output not yet given out
var part_elements=0.

# ---------- the ceiling of the wave ----------
# economy.tier.max of rules.json: the highest level that may be had (3 since 29.12.2026, brief 312); the build for the
# friend stays at T1 whatever is written there. Nothing above it is cut out, it is only not given: levels of tanks (M1 at most in T1, the help to a side
# behind included), buildings, studies. A check that needs T2 or T3 lifts it: Economy.lifted=3.
const LATER="Будет в следующем обновлении"
static var lifted:=0
static func top(econ:Dictionary)->int:
	if preload("res://rts/ui/build.gd").friend(): return 1
	return lifted if lifted>0 else int(econ.tier.get("max",3))
static func building_tier(econ:Dictionary,type:String)->int:
	if SRules.lab_tiers(econ): return int(econ.tier.get("building",{}).get(type,1))
	if type=="laboratory" and bool(econ.get("k4",{}).get("lab_levels",{}).get("on",false)): return int(econ.k4.lab_levels.get("base_tier",1))
	if type=="radar" and bool(econ.get("k4",{}).get("radar_levels",{}).get("on",false)): return int(econ.k4.radar_levels.get("base_tier",2))
	if type=="turret" and preload("res://rts/k4_turret.gd").on(econ): return 3
	return int(econ.tier.get("building",{}).get(type,1))
# Why a thing of this level may not be had yet.
static func refusal(econ:Dictionary,need:int)->String: return LATER if need>top(econ) else SRules.tier_words(econ,need)

func _init(settings:Dictionary,minerals_:=0.):
	cfg=settings
	minerals=minerals_
	start_minerals=minerals_

# ---------- prices ----------
func price(kind:String)->float: return float(cfg.price[kind])
static func workshop_perks_on(econ:Dictionary)->bool: return bool(econ.get("k4",{}).get("workshop_perks",{}).get("on",false))
func elements_of(kind:String)->float:
	if kind=="workshop" and workshop_perks_on(cfg): return float(cfg.k4.workshop_perks.get("elements",10))
	return float(cfg.get("elements",{}).get(kind,0.))
func parts_on()->bool: return bool(cfg.get("k4",{}).get("parts_cost",{}).get("on",false))
# [minerals, elements] of one hull or gun: part is "hull" or "gun"
func part_price(part:String,id:String)->Array:
	if parts_on(): return cfg.k4.parts_cost[part][id]
	return [cfg.price[part][id],0.]
func tank_price(hull:String,gun:String)->float: return float(part_price("hull",hull)[0])+float(part_price("gun",gun)[0])
func tank_elements(hull:String,gun:String)->float: return float(part_price("hull",hull)[1])+float(part_price("gun",gun)[1])
func energy_of(kind:String)->int:
	if kind in ["separator","factory","laboratory","turret","radar","outpost","workshop","market","reactor","shield"]: return int(cfg.energy[kind])
	if kind in ["builder","harvester"]: return int(cfg.energy.worker)
	return int(cfg.energy.hull.get(kind,0))
func tank_tier(hull:String,gun:String)->int: return maxi(int(cfg.tier.hull[hull]),int(cfg.tier.gun[gun]))

# ---------- energy ----------
# While the wave stops at T1 its ceiling is its own (energy.cap_only_t1): with 65 the armies were too small to take a
# headquarters. With the ceiling of the wave at 2 or 3, or lifted, the ceilings of energy.cap stand as before.
func cap()->int:
	if tier==1 and top(cfg)==1: return int(cfg.energy.get("cap_only_t1",cfg.energy.cap[0]))
	return int(cfg.energy.cap[tier-1])
func supply()->int: return mini(cap(),int(cfg.energy.hq)*hq+int(cfg.energy.plant)*plants+extra_energy())+gift
func extra_energy()->int:
	var n:=0
	if SRules.hq_levels(cfg): n+=int(cfg.s.hq_levels.energy)*(hq_level-1)*hq
	if SRules.on(cfg,"outpost_energy"): n+=int(cfg.s.outpost_energy.amount)*outposts
	return n
func used()->int:
	var n=0
	for k in reserved: n+=reserved[k]
	return n
func spare()->int: return supply()-used()
# Separators and factories stand still while more is taken than is given. Tanks always work.
func deficit()->bool: return used()>supply()
var diagnostic_ledger:Callable
func reserve(key:String,amount:int):
	if amount>0:
		reserved[key]=amount
		if diagnostic_ledger.is_valid(): diagnostic_ledger.call("reserve",{"key":key,"amount":amount})
func release(key:String):
	if diagnostic_ledger.is_valid(): diagnostic_ledger.call("release",{"key":key,"amount":reserved.get(key,0),"existed":reserved.has(key)})
	reserved.erase(key)

# ---------- money ----------
func shortage(cost:float,elements_cost:=0.)->String:
	if minerals<cost-.001: return "Не хватает %d минералов"%ceili(cost-minerals-.001)
	if elements<elements_cost-.001: return "Не хватает %d элементов"%ceili(elements_cost-elements-.001)
	return ""
# "more": what stations paid for and standing in front of it in the same line will add.
func no_energy(amount:int,more:=0)->String:
	var free=spare()+more
	if amount<=0 or amount<=free: return ""
	var tail="нужна электростанция" if supply()<cap() else "достигнут потолок уровня"
	return "Нет энергии: нужно %d, свободно %d, %s"%[amount,maxi(0,free),tail]
func pay(cost:float,elements_cost:=0.)->bool:
	var reason=shortage(cost,elements_cost)
	if reason!="":
		if diagnostic_ledger.is_valid(): diagnostic_ledger.call("pay_refused",{"minerals":cost,"elements":elements_cost,"reason":reason,"bank_m":minerals,"bank_e":elements})
		return false
	minerals-=cost
	elements-=elements_cost
	spent+=cost
	if diagnostic_ledger.is_valid(): diagnostic_ledger.call("pay",{"minerals":cost,"elements":elements_cost,"bank_m":minerals,"bank_e":elements})
	return true
func refund(cost:float,elements_cost:=0.):
	minerals+=cost
	elements+=elements_cost
	refunded+=cost
	if diagnostic_ledger.is_valid(): diagnostic_ledger.call("refund",{"minerals":cost,"elements":elements_cost,"bank_m":minerals,"bank_e":elements})
func earn(amount:float):
	minerals+=amount
	income+=amount
	if diagnostic_ledger.is_valid(): diagnostic_ledger.call("earn",{"minerals":amount,"bank_m":minerals,"bank_e":elements})
# What the books say should be in the purse.
func balance()->float: return start_minerals+income+refunded-spent
