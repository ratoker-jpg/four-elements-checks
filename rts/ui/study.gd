extends RefCounted
# The laboratory for the player: what works.tech gives (reports/59_contract.md) put into words and laid out for the plate lab.gd.
# The rules give numbers and names only, every sentence is made here.
const Names=preload("res://rts/names.gd")
const Economy=preload("res://rts/economy.gd")
const SRules=preload("res://rts/s_rules.gd")
const Perks=preload("res://rts/perks.gd")
const SECTIONS=["guns","hulls","buildings","workers"]
const TITLES={"guns":"Пушки","hulls":"Корпуса","buildings":"Здания","workers":"Рабочие"}
# the lamp of the laboratory, laboratory.gd SECTIONS, a little lighter for the glass
const LAMPS={"guns":Color(.90,.97,1.),"hulls":Color(1.,.34,.28),"buildings":Color(1.,.46,.74),"workers":Color(1.,.80,.56)}
const CONDITIONS=["later","tier","before","level","rival","cargo_fixed","workshop"]      # what stays closed whatever money there is

# A half of a separator takes a double portion: what the usual one makes of as much, to compare with.
static var rules=preload("res://rts/rules.gd").all()
static func portion(text:String)->String:
	var k=float(rules.tech.pair.cycles)
	var c=rules.economy.cycle
	for q in [["raw",c.raw],["usual_e",c.elements],["usual_m",c.minerals]]: text=text.replace("{%s}"%q[0],str(roundi(float(q[1])*k)))
	return text

# The words of a percent: [name, what it gives, the whole sentence], with the numbers of the rules.
static func percent(it:Dictionary)->Array:
	var out=Names.PERCENTS.get(str(it.id).get_slice("_plus_",1),["","",""]).duplicate()
	for i in out.size():
		for k in it.get("gives",{}): out[i]=out[i].replace("{%s}"%k,"%d %%"%roundi(absf(float(it.gives[k]))*100.))
		# it heals itself by a share of the damage it does: both grow, and so the healing grows twice
		var g=it.get("gives",{})
		out[i]=out[i].replace("{self}","%d %%"%roundi(((1.+float(g.get("damage",0.)))*(1.+float(g.get("vampire",0.)))-1.)*100.))
	return out

static func title(it:Dictionary)->String:
	match it.kind:
		"tier": return "Уровень T%d"%int(it.level)
		"percent":
			var q=percent(it)
			return "%s, %s"%[Names.of(it.of),(q[0]+(" "+q[1] if q[1].left(1) in ["+","−"] else "")).to_lower()]
		"open": return Names.of(it.of)
		"mod": return "Завод "+str(it.id).get_slice("_",1).to_upper()
		"paid_mod": return "%s M%d"%[Names.of(it.of),it.stage]
	var key=it.get("words",it.get("id",""))
	return Names.PERKS[key][0] if Names.PERKS.has(key) else Names.of(it.of)

# What a step of M gives to this hull or gun, in numbers.
static func stage_gain(it:Dictionary)->String:
	var F=load("res://rts/ui/feed.gd")
	var n:=int(it.stage)
	if it.part=="hull":
		var a=F.facts(it.of,"smoky",n-1,0)
		var b=F.facts(it.of,"smoky",n,0)
		return "Прочность %s → %s, ход %s → %s"%[a.hp,b.hp,a.speed,b.speed]
	return "Урон %s → %s"%[F.facts("wasp",it.of,0,n-1).damage,F.facts("wasp",it.of,0,n).damage]

# What a half does, with the numbers of the rules when all of them are there.
static func what(it:Dictionary,brief:=false)->String:
	if it.kind=="percent": return percent(it)[2]
	if it.kind=="tier": return "Новые корпуса, пушки и здания сразу для всех заводов"
	if it.kind=="paid_mod": return stage_gain(it)+("" if brief else ". Потом платишь за каждый танк")
	if it.kind=="mod": return "" if brief else "Завод сразу собирает танки %s"%str(it.id).get_slice("_",1).to_upper()
	var key=it.get("words",it.id)
	if not Names.PERKS.has(key): return ""
	var both=Names.PERKS[key][1].split("|")
	var out:String=portion(both[2] if brief else both[0])
	var gives=it.get("gives",{})
	# the heavy blow comes the oftener the higher the gun stands: under S it is taken at any M, so both ends are told
	if it.id=="smoky_crit" and SRules.lab_tiers(rules.economy):
		var share:=float(rules.tech.perk.crit.share)
		var ends:=[Perks.crit_facts(share,0),Perks.crit_facts(share,3)]
		return out.replace("{chance}","%d–%d %%"%[roundi(ends[0].chance*100.),roundi(ends[1].chance*100.)]).replace("{damage}",str(roundi(ends[0].damage)))
	for k in gives:
		var v=float(gives[k])
		if k in ["elements","minerals"]:
			var more=roundi(v-float(rules.economy.cycle[k])*float(rules.tech.pair.cycles))
			out=out.replace("{%s_more}"%k,Names.elements(more) if k=="elements" else Names.minerals(more))
		out=out.replace("{%s_n}"%k,Names.elements(roundi(v)) if k=="elements" else Names.minerals(roundi(v)))
		var words=("%.1f"%v).replace(".",",").trim_suffix(",0") if k in ["xp","gun_mod"] or absf(v)>1. else "%d %%"%roundi(absf(v)*100.)
		out=out.replace("{%s}"%k,words)
	# numbers of the half that are not in what it gives: the pause of the ram, how near the cover reaches
	var shared:Dictionary=rules.tech.perk
	if it.id=="viking_ram": out=out.replace("{pause}",str(roundi(float(shared.ram.pause))))
	if it.id=="titan_cover": out=out.replace("{radius}",str(roundi(float(shared.cover.radius)))).replace("{felt}","%d %%"%roundi(float(gives.get("share",0.))*float(shared.cover.felt)*100.))
	return out if not "{" in out else ("" if brief else both[1])

# One thing that is missing, short enough for a card.
static func lack(n:Dictionary,it:Dictionary)->String:
	var left=maxi(0,ceili(float(n.get("want",0))-float(n.get("have",0))))
	if it.kind=="paid_mod" and n.what in ["minerals","elements"]: return "Не хватает "+str(maxf(0.,float(n.get("want",0))-float(n.get("have",0)))).trim_suffix(".0").replace(".",",")+(" Э" if n.what=="elements" else " М")
	match n.what:
		"tier": return SRules.tier_words(rules.economy,int(n.want))
		"paid_mod_config": return "Не задана цена/время исследования M"
		"paid_mod_mastery": return "Нужен оружейный цех для M3"
		"later": return Economy.LATER
		"cargo_fixed": return "Кузов фиксирован: 80 / 160"
		"elements": return "Не хватает "+Names.plural(left,"элемента","элементов","элементов")
		"minerals": return "Не хватает "+Names.plural(left,"минерала","минералов","минералов")
		"level": return Names.raise(it.of,int(n.want))
		"before" when str(n.id)=="tier2": return "Сначала изучи T2"
		"before" when Names.PERKS.has(n.id): return "Сначала возьми перк"
		"before": return "Сначала предыдущая M этой детали" if it.kind=="paid_mod" and str(n.id).begins_with("paid_mod_") else "Сначала «%s»"%(title({"kind":"mod","id":n.id,"of":"factory"}) if str(n.id).begins_with("factory_m") else Names.of(str(n.id).trim_prefix("open_"))) if not str(n.id).begins_with("open_") else "Сначала открой %s"%("корпус" if it.get("section","")=="hulls" else "пушку")
		"energy": return "Не хватает %d энергии"%left
		"queue": return "Очередь полна"
		"lab": return "Нужна лаборатория"
		"workshop": return "Нужен готовый оружейный цех"
		"rival": return "Выбран другой процент" if it.kind=="percent" else "Выбрана другая половина"
	return ""
static func reason(it:Dictionary)->String:
	return lack(it.need[0],it) if it.get("need",[]) else ""

# How much of it is in the way: nothing, only money, or a condition.
static func money(it:Dictionary)->Dictionary:
	var out={"elements":false,"minerals":false}
	for n in it.get("need",[]): if out.has(n.what): out[n.what]=true
	return out

# The plate of one laboratory. u: the selected one as ui_state gives it, tab: the section that is open.
# A node is a gun, a hull or a building: how to open it, its levels, its two halves.
static func board(tech:Dictionary,u:Dictionary,tab:String,keys:Dictionary)->Dictionary:
	var items=tech.items
	var out={"tab":tab,"lamp":u.get("tech",{}).get("section",""),"hp":u.hp,"max_hp":u.max_hp,"tabs":[],"nodes":[],"got":[],"now":null}
	if u.get("tech",{}).has("k4_level"): out.k4_level=u.tech.k4_level
	for s in SECTIONS:
		var mine=items.values().filter(func(it): return it.section==s and it.kind!="tier")
		# a pair is one thing to choose, not two
		var ready={}
		# the percents of one gun or hull are one thing to choose as well
		for it in mine: if it.state=="ready": ready[it.of if it.kind in ["perk","pair"] else (str(it.of)+"%" if it.kind=="percent" else it.id)]=true
		out.tabs.append({"id":s,"title":TITLES[s],"ready":ready.size(),"empty":mine.is_empty()})
	var at={}
	var tier_key:=str(keys.get("tier_next",""))
	for it in items.values():
		if it.state=="active" and int(it.get("lab",0))==int(u.id): out.now={"id":it.id,"title":title(it),"section":it.section,"done":snappedf(it.done,.005),"left":ceili(it.left)}
		if it.state=="taken" and it.kind!="tier" and (it.kind!="open" or it.price.elements+it.price.minerals>0): out.got.append(face(it))
		if it.section!=tab or it.kind=="tier": continue
		if not at.has(it.of):
			at[it.of]={"of":it.of,"title":Names.of(it.of),"photo":portrait(it),"key":str(keys.get(("hull_" if tab=="hulls" else "gun_")+str(it.of),"")).replace("+"," ") if tab in ["guns","hulls"] else "","open":null,"mods":[],"pair":[],"more":[],"count":null,"state":"","words":"","got":""}
			out.nodes.append(at[it.of])
			# in the laboratory T is the next level: the hull of that letter is picked with Shift
			if tab=="hulls" and at[it.of].key==tier_key and tier_key!="": at[it.of].key="Shift "+tier_key
		var n=at[it.of]
		match it.kind:
			"open": n.open=face(it)
			"mod","paid_mod": n.mods.append(face(it))
			"percent": n.more.append(face(it))
			_:
				n.pair.append(face(it))
				if it.has("count"): n.count=it.count
				if it.state=="taken": n.got=it.id
	out.got=out.got.filter(func(q): return q.kind!="open")+out.got.filter(func(q): return q.kind=="open")
	for n in out.nodes: if n.pair: n.merge(verdict(n.pair.map(func(q): return items[q.id])),true)
	var tiers=items.values().filter(func(it): return it.kind=="tier")
	if tiers: out.tiers=tiers.map(func(it): return face(it).merged({"level":int(it.level),"opens":opens(int(it.level))}))
	return out

# What a level of the side brings, in three lines: hulls, guns and buildings.
const BRIEF={"reactor":"Реактор","shield":"Щит"}      # the whole names do not fit into the line
static func opens(level:int)->Array:
	var econ=rules.economy
	var out=[]
	for part in [["Корпуса",Names.HULLS,econ.tier.hull],["Пушки",Names.GUNS,econ.tier.gun],["Здания",Names.BUILDINGS,econ.tier.get("building",{})]]:
		var list=part[1].keys().filter(func(id): return int(part[2].get(id,1))==level and (part[0]!="Здания" or econ.price.has(id)))
		if list: out.append("%s: %s"%[part[0],", ".join(list.map(func(id): return BRIEF.get(id,part[1][id])))])
	return out

# The half that is already in force for this hull, gun or building, "" when none.
static func perk_of(tech,of:String)->String:
	if tech==null: return ""
	for it in tech.items.values(): if it.of==of and it.state=="taken" and it.kind in ["perk","pair"]: return it.id
	return ""
static func perk_words(id:String)->String: return "Перк: "+Names.PERKS[id][0] if Names.PERKS.has(id) else ""

static func face(it:Dictionary,key:="")->Dictionary:
	var out={"id":it.id,"of":it.of,"kind":it.kind,"tier":int(it.get("tier",1)),"title":title(it),"what":what(it),"brief":what(it,true),"state":it.state,"reason":reason(it),"key":key,"price":it.price,"time":roundi(it.get("takes",it.time)),"lacks":money(it),
		"done":snappedf(it.get("done",0.),.005) if it.state=="active" else 0.,"left":ceili(it.get("left",0.)) if it.state=="active" else 0}
	if it.kind=="percent": out.merge({"chip":percent(it)[0],"gain":percent(it)[1]})
	if it.kind=="paid_mod": out.stage=it.stage
	return out

# What the foot of a pair says: {state, words}. state: ready, short, closed, busy, taken.
static func verdict(halves:Array)->Dictionary:
	for it in halves: if it.state=="taken": return {"state":"taken","words":"Выбор сделан навсегда"}
	for it in halves:
		if it.state=="active": return {"state":"busy","words":"Изучается, %d с"%ceili(it.left)}
		if it.state=="queued": return {"state":"busy","words":"Ждёт в очереди"}
	var it=halves[0]
	# In this explicitly enabled candidate only the large body is disabled, not the other half.
	if it.id=="harvester_cargo" and it.get("need",[]).any(func(n): return n.what=="cargo_fixed"):
		for q in halves:
			if q.id=="harvester_speed":
				return {"state":q.state,"words":"Доступен быстрый ход" if q.state=="ready" else reason(q)}
	if it.state=="ready": return {"state":"ready","words":"Выбери одно навсегда" if halves.size()>1 else "Можно изучить"}
	return {"state":it.state,"words":reason(it)}

# A line for the player when something has happened in the laboratory.
static func news(what_:String,it:Dictionary)->String:
	match what_:
		"unlocked": return "%s: выбери перк"%Names.of(it.of)
		"studied": return "Изучено: "+title(it)
		"fitted": return title(it) if it.kind=="percent" else "%s: %s"%[Names.of(it.of),title(it).to_lower()]
		"stopped": return "Исследование прервано: "+title(it)
	return title(it)
static func portrait(it:Dictionary)->String:
	if it.kind=="tier": return "factory"
	return ("gun_" if Names.GUNS.has(it.of) else ("hull_" if Names.HULLS.has(it.of) else ""))+str(it.of)
