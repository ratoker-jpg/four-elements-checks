extends RefCounted
# A made-up laboratory that speaks exactly as reports/59_contract.md says: for pictures and checks, and as an example for rts/tech.gd.
# Never in a real match. Prices are those of docs/12.
signal event(team,what,id)
const OPEN2=["hunter","viking","dictator","flamethrower","freeze","isida","twins"]
const OPEN3=["titan","mammoth","ricochet","thunder","shotgun","vulcan"]
const START=["wasp","hornet","smoky","railgun"]
const HULLS=["wasp","hornet","hunter","viking","dictator","titan","mammoth"]
const GUNS=["smoky","railgun","flamethrower","freeze","isida","twins","ricochet","thunder","shotgun","vulcan"]
const PAIRS=[["guns","smoky","smoky_crit","smoky_reload",{"chance":.15,"damage":2.},{"reload":-.3}],["guns","railgun","railgun_quick","railgun_whole",{"charge":-.4},{"damage":.25}],["guns","isida","isida_revive","isida_vampire",{"hp":.4},{"heal":.8}],
	["hulls","wasp","wasp_steady","wasp_eye",{"shake":-.5},{"sight":.25}],["hulls","viking","viking_ram","viking_close",{"damage":35},{"armour":.3}],["hulls","titan","titan_cover","titan_return",{"share":.3},{"share":.15}],
	["guns","freeze","freeze_brittle","freeze_deep",{"damage":.25},{"thaw":.5}],["guns","shotgun","shotgun_last","shotgun_clip",{"damage":.5},{"charge":-.3}],["guns","vulcan","vulcan_fury","vulcan_cool",{"damage":.25},{"time":.5}],
	["hulls","hornet","hornet_dodge","hornet_rover",{"armour":.25},{"speed":.2}],["hulls","hunter","hunter_aim","hunter_agile",{"shake":-.6},{"turn":.3}],["hulls","mammoth","mammoth_march","mammoth_coffin",{"speed":.25},{"armour":.3,"speed":-.35,"heal":-.5}],
	["buildings","separator","separator_elements","separator_minerals",{"elements":3,"minerals":14},{"elements":1,"minerals":26}],["buildings","factory","factory_belt","factory_temper",{"time":-.15},{"xp":100}],
	["buildings","turret","turret_light","turret_heavy",{"damage":.35},{"damage":.35}],["buildings","radar","radar_far","radar_count",{"ring":.25},{}],["buildings","outpost","outpost_fast","outpost_plot",{"cells":7,"speed":2},{"cells":5}],
	["workers","harvester","harvester_cargo","harvester_speed",{"cargo":.2},{"speed":.5}],["workers","builder","builder_floor","builder_fast",{"floor":-.5},{"build":.2}],
	["buildings","laboratory","laboratory_fast","laboratory_cheap",{"speed":.25},{"discount":.2}],["buildings","reactor","reactor_long","reactor_strong",{"time":125},{"boost":.55}],
	["buildings","shield","shield_wide","shield_hard",{"tanks":1},{"strength":.2}],
	["guns","flamethrower","flamethrower_soot","flamethrower_scorch",{"heal":-.35},{"time":35}],["hulls","dictator","dictator_tower","dictator_shield",{},{"strength":10,"regen":5,"quiet":5}],["guns","thunder","thunder_wide","thunder_narrow",{"blast":.35,"damage":-.08},{"blast":-.45,"damage":.15}],
	["guns","twins","twins_spin","twins_ball",{"reload":-.25},{"chance":.12,"damage":1.}],["guns","ricochet","ricochet_next","ricochet_straight",{"share":.65,"radius":6},{"damage":.15}]]
var tier=2
var elements=26.
var minerals=140.
var labs=1
var open=START.duplicate()
var taken=[]                 # halves and factory levels already studied
var dealt={}                 # gun or hull -> what is gathered of the 600
var queue=[]                 # ids, the first one is under way
var done=.4
var full=false
var lab_id=1
var mod=0
var pace={}                  # unit id -> -1, 0, 1
var fit=""                   # half that waits to be put into the selected building
var fit_state="ready"

func item(id:String,kind:String,section:String,of:String,t:int,price:Dictionary,time:float,extra:={})->Dictionary:
	var it={"id":id,"kind":kind,"section":section,"of":of,"rival":"","tier":t,"price":price,"time":time,"state":"ready","need":[],"done":0.,"left":time,"lab":0,"gives":{}}
	it.merge(extra,true)
	var closed=[]
	if tier<t: closed.append({"what":"tier","have":tier,"want":t})
	if id=="factory_m2" and not "factory_m1" in taken: closed.append({"what":"before","id":"factory_m1"})
	if kind=="perk":
		if not of in open: closed.append({"what":"before","id":"open_"+of})
		it.count={"what":"dealt" if section=="guns" else "taken_damage","have":mini(600,int(dealt.get(of,0))),"want":600}
		if it.count.have<600: closed.append(it.count.duplicate())
	if it.rival!="" and it.rival in queue: closed=[{"what":"rival"}]
	if id in taken or (kind=="open" and of in open): it.state="taken"
	elif it.rival in taken: it.state="lost"
	elif id in queue:
		it.state="active" if queue[0]==id else "queued"
		it.lab=lab_id
		if it.state=="active": it.merge({"done":done,"left":time*(1.-done)},true)
	elif closed:
		it.state="closed"
		it.need=closed
	else:
		for k in ["elements","minerals"]: if get(k)<float(price[k]): it.need.append({"what":k,"have":int(get(k)),"want":int(price[k])})
		if labs==0: it.need.append({"what":"lab"})
		if queue.size()>=3: it.need.append({"what":"queue"})
		if it.need: it.state="short"
	return it

func view(_team:int,_chosen:Array=[])->Dictionary:
	var out={}
	for q in [["guns",GUNS],["hulls",HULLS]]:
		for of in q[1]:
			var t=1 if of in START else (2 if of in OPEN2 else 3)
			out["open_"+of]=item("open_"+of,"open",q[0],of,t,{"elements":0 if t==1 else (8 if t==2 else 14),"minerals":0},15. if t<3 else 25.)
	out.factory_m1=item("factory_m1","mod","buildings","factory",2,{"elements":20,"minerals":80},40.)
	out.factory_m2=item("factory_m2","mod","buildings","factory",3,{"elements":40,"minerals":150},60.)
	for q in PAIRS:
		var perk=q[0] in ["guns","hulls"]
		for i in 2: out[q[2+i]]=item(q[2+i],"perk" if perk else "pair",q[0],q[1],3 if q[1] in OPEN3 else 2,{"elements":40 if perk else 20,"minerals":0},50. if perk else 40.,{"rival":q[3-i],"gives":q[4+i]})
	return {"items":out,"labs":labs,"queue_max":3}

func unit_view(u)->Dictionary:
	var kind=str(u.kind)
	var out={"pace":{"now":pace.get(int(u.id),0),"speed":[.7,1.,1.2],"energy":[4,8,12],"need":[]}}
	if kind=="laboratory":
		out.pace.energy=[2,4,6]
		out.section=view(0).items[queue[0]].section if queue else ""
	if kind=="factory":
		var top=2 if "factory_m2" in taken else (1 if "factory_m1" in taken else 0)
		out.mod={"now":mod,"choices":[top-1,top] if top else [0],"extra":.10}
	if fit!="" and view(0).items[fit].of==kind: out.fit={"id":fit,"state":fit_state,"price":{"elements":0,"minerals":50},"time":20.,"done":.35 if fit_state=="active" else 0.,"left":13. if fit_state=="active" else 20.,"need":[] if fit_state!="short" else [{"what":"minerals","have":22,"want":50}]}
	return out

# The places of the queue as ui_state gives them.
func line()->Array: return queue.map(func(id): return {"study":id,"cost":0.})
