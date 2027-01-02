extends RefCounted
# What a bot does now and why, in words: from what rts/bot wrote down (bot.mind) and from the match as it stands.
# It only reads. Nothing is called that would change the bot (war.gather_point(), war.target() and bot.tier_target()
# would), so a bot plays the same watched and unwatched.
const Names=preload("res://rts/names.gd")
const Study=preload("res://rts/ui/study.gd")
const Look=preload("res://rts/ui/skin.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STYLES={"rush":"натиск","economy":"хозяйство","tech":"наука"}
const LEVELS={"easy":"лёгкий","medium":"средний","hard":"сложный"}
const FRESH=6.             # seconds a decision of the household stays news

static func all(sim)->Array: return sim.parts.filter(func(x): return x.get_script()==Bot)
static func of(sim,team:int):
	for b in all(sim): if b.team==team: return b
	return null

static func team_name(sim,team:int)->String: return Look.TITLES[sim.sides[team].faction]
static func title(bot)->String:
	return "%s · %s · характер «%s»"%[team_name(bot.sim,bot.team),LEVELS.get(bot.level,bot.level),STYLES.get(bot.style,bot.style)]

# The data of a decision, [] when there is none or it is older than "age" seconds.
static func note(bot,topic:String,age:=FRESH)->Array:
	var q=bot.mind.get(topic)
	return q[1] if q!=null and bot.sim.clock-q[0]<=age else []

static func building(kind:String)->String: return Names.BUILDINGS.get(kind,Names.WORKERS.get(kind,kind))
static func kit(hull:String,gun:String)->String: return Names.HULLS[hull]+" + "+Names.GUNS[gun]
static func study_name(sim,id:String)->String:
	var it=sim.works.tech.book.get(id)
	if it==null: return id
	if it.kind=="open": return "открыть "+Names.of(it.of)
	if it.kind=="percent": return Study.title(it)+", процент"
	return Study.title(it)
static func tanks_word(n:int)->String: return Names.plural(n,"танк","танка","танков")
static func have(now:float,need:float)->String: return "%d из %d"%[int(now),int(need)]

# ---------- the blocks of the window: [[heading, [lines]]] ----------
static func blocks(bot,groups:Array)->Array:
	var out=[["Деньги",money(bot)],["Стройка",builds(bot)],["Наука",science(bot)],["Заводы",factories(bot)]]
	var list=[]
	for g in groups: list.append(g.text)
	if list.is_empty(): list.append("Танков нет")
	out.append(["Танки",list])
	return out

static func money(bot)->Array:
	var p=bot.sim.purses[bot.team]
	return ["Минералы %d · элементы %d · энергия %s · уровень T%d"%[int(p.minerals),int(p.elements),have(p.used(),p.supply()),p.tier]]

static func why_words(why:String,type:String)->String:
	if why.begins_with("for_"): return "чтобы хватило энергии на «%s»"%building(why.substr(4))
	if why.begins_with("cap_"): return "на «%s» нет энергии, а потолок уровня достигнут"%building(why.substr(4))
	match why:
		"no_digger": return "копать некому, а без завода сборщика не собрать"
		"opening": return "по начальному плану"
		"first_plant": return "первая электростанция"
		"post": return {"turret":"по базе били","radar":"слышать врага заранее","outpost":"руда у базы кончается"}.get(type,"сторожевое здание")
		"late": return "здание третьего уровня"
		"ahead": return "энергия с запасом"
		"extra": return {"laboratory":"пора открывать новое","separator":"больше добычи","factory":"деньги копятся, нужны ещё ворота"}.get(type,"здание третьего уровня")
		"room": return "энергия под новые танки"
		"nothing": return "всё, что хотел, стоит"
	return ""

static func builds(bot)->Array:
	var sim=bot.sim
	var p=sim.purses[bot.team]
	var out=[]
	var units=sim.units_of(bot.team)
	for u in units:
		if u.building() and u.kind!="hq" and u.alive and u.progress<1.:
			var hands=units.filter(func(v): return v.kind=="builder" and v.order.get("target")==u).size()
			out.append("Строится: %s, %d %%%s"%[building(u.kind),int(u.progress*100.),"" if hands else " · строитель не назначен"])
	var w=note(bot,"worker")
	if not w.is_empty():
		var who=building(w[1])
		match w[0]:
			"order": out.append("Заказал рабочего: %s"%who)
			"wait": out.append("Нужен %s: ждёт очереди приказов"%who)
			"queued": out.append("Рабочий уже собирается на заводе")
			"no_gate": out.append("Нужен %s, а завода нет"%who)
			"cant": out.append("Нужен %s: %s"%[who,str(w[2]).to_lower()])
			"raise": out.append("Нет сборщика: отменяет заказы и возвращает деньги (нужно %d)"%int(w[2]))
	var q=note(bot,"build")
	if not q.is_empty():
		var type:String=q[1] if q.size()>1 else ""
		var name=building(type)
		var reason=why_words(q[2],type) if q.size()>2 else ""
		var line=""
		match q[0]:
			"site": line="Сначала достроить брошенное: %s"%name
			"nothing": line="Новых построек сейчас не задумано"
			"no_room": line="Для постройки «%s» не нашлось места"%name
			"no_builder": line="Следующее: %s. Строителей нет"%name
			"builder": line="Следующее: %s. Строитель занят"%name
			"place": line="Следующее: %s. Ищет место"%name
			"order": line="Приказал строить: %s"%name
			"refused": line="Не вышло поставить «%s»: %s"%[name,str(q[4]).to_lower()]
			"price":
				var need=[]
				if p.minerals<q[3]: need.append("минералы "+have(p.minerals,q[3]))
				if p.elements<q[4]: need.append("элементы "+have(p.elements,q[4]))
				if q[5]>0 and p.spare()<q[5]: need.append("энергия: свободно %d, нужно %d"%[p.spare(),q[5]])
				line="Копит на: %s. %s"%[name,", ".join(need) if need else "хватает, скоро поставит"]
		out.append(line)
		if reason!="" and q[0]!="site": out.append("Зачем: "+reason)
	if out.is_empty(): out.append("Пока ничего не решал")
	return out

static func science(bot)->Array:
	var sim=bot.sim
	var p=sim.purses[bot.team]
	var out=[]
	var r=sim.works.research[bot.team]
	if r!=null: out.append("Штаб изучает T%d: %d %%"%[r.tier,int((1.-r.left/r.time)*100.)])
	for u in sim.units_of(bot.team):
		if u.kind=="laboratory" and u.alive and not u.job.queue.is_empty():
			var item=u.job.queue[0]
			out.append("Лаборатория: %s, %d %%"%[study_name(sim,item.study),int((1.-item.left/item.time)*100.)])
	var t=note(bot,"tier")
	if not t.is_empty():
		match t[0]:
			"no_separator": out.append("Новый уровень ждёт: нет сепаратора")
			"held": out.append("T2 ждёт: враг был у базы, сначала танки")
			"threat": out.append("Новый уровень ждёт: враг на виду, а танков меньше трёх")
			"order": out.append("Приказал изучать T%d"%t[1])
			"wait": out.append("Копит на T%d: минералы %s, элементы %s"%[t[1],have(p.minerals,t[2]),have(p.elements,t[3])])
	var two=note(bot,"t2")
	if p.tier<2 and r==null and not two.is_empty():
		match two[0]:
			"quiet": out.append("T2 позже: враг недавно был у базы, ждёт ещё %d с"%ceili(two[1]))
			"outgunned": out.append("T2 позже: враг сильнее (свои силы %d, известные враги %d)"%[int(two[1]),int(two[2])])
			"wave": out.append("T2 позже: сначала первая волна танков")
			"army": if two[1]<two[2]: out.append("T2 позже: сначала армия, %s"%have(two[1],two[2]))
	var s=note(bot,"study")
	if not s.is_empty():
		match s[0]:
			"elements": out.append("Копит на «%s»: элементы %s%s"%[study_name(sim,s[1]),have(p.elements,s[2]),", из них %d берёт на уровень штаба"%int(s[3]) if s[3]>0. else ""])
			"minerals": out.append("Копит на «%s»: минералы %s"%[study_name(sim,s[1]),have(p.minerals,s[2])])
			"order": out.append("Заказал в лаборатории: %s"%study_name(sim,s[1]))
			"no_lab": out.append("Лаборатории пока нет")
			"nothing": out.append("В лаборатории открывать пока нечего")
			"refit": out.append("Переделывает здания под изученное")
	if out.is_empty(): out.append("Пока ничего не изучает")
	return out

static func factories(bot)->Array:
	var sim=bot.sim
	var p=sim.purses[bot.team]
	var out=[]
	for u in sim.units_of(bot.team):
		if u.kind!="factory" or not u.alive or u.job.queue.is_empty(): continue
		var item=u.job.queue[0]
		var what=kit(item.hull,item.gun) if item.has("hull") else building(item.kind)
		var more=u.job.queue.size()-1
		out.append("Собирает: %s, %d %%%s"%[what,int(sim.works.produce.progress(u)*100.)," · в очереди ещё %d"%more if more>0 else ""])
	var q=note(bot,"make")
	if not q.is_empty():
		var what=kit(q[1],q[2]) if q.size()>2 else ""
		match q[0]:
			"order": out.append("Заказал танк: "+what)
			"wait": out.append("Хочет %s: ждёт очереди приказов"%what)
			"deficit": out.append("Заводы стоят: не хватает энергии (занято %s)"%have(p.used(),p.supply()))
			"no_gate": out.append("Заводов нет")
			"queue": out.append("Все очереди заводов полны")
			"energy": out.append("Не заказывает %s: бережёт энергию для постройки"%what)
			"reserve": out.append("Не заказывает %s: копит на стройку или науку (танк %d и запас %d, есть %d)"%[what,int(q[3]),int(q[4]),int(p.minerals)])
			"short": out.append("Ждёт денег на %s: %s"%[what,have(p.minerals,q[3])])
			"cant": out.append("Заказать нечего: не открыто или не по карману")
	var lapse=note(bot,"lapse",1e9)
	if not lapse.is_empty() and lapse[0]>sim.clock: out.append("Отвлёкся: ещё %d с не смотрит на хозяйство"%ceili(lapse[0]-sim.clock))
	if out.is_empty(): out.append("Ничего не собирает")
	return out

# ---------- the tanks: who, where and why ----------
# [{"text": line of the window, "words": caption on the field, "ids": [unit ids], "to": Vector2 or null}]
static func groups(bot)->Array:
	var sim=bot.sim
	var war=bot.war
	var tanks=sim.units_of(bot.team).filter(func(u): return u.alive and u.combat())
	var left={}
	for u in tanks: left[u.id]=u
	var take=func(pick:Callable)->Array:
		var list=left.values().filter(pick)
		for u in list: left.erase(u.id)
		return list
	var out=[]
	var guard=note(bot,"guard",4.)
	var add=func(list:Array,head:String,short:String,why:String,to=null):
		if list.is_empty(): return
		var spot=to if to!=null else goal_of(list)
		var where=place_words(bot,spot)
		var text="%s: %s%s"%[head,tanks_word(list.size())," "+where if where!="" else ""]
		if why!="": text+=". "+why.left(1).to_upper()+why.substr(1)
		out.append({"text":text,"words":"%s: %d"%[short,list.size()],"ids":list.map(func(u): return u.id),"to":spot})
	add.call(take.call(func(u): return bot.clear.held.has(u.id)),"Уходят из-под реактора","Уходят","реактор сейчас взорвётся")
	add.call(take.call(func(u): return u.id==war.scout),"Разведка","Разведка",scout_words(bot))
	add.call(take.call(func(u): return war.raiders.has(u.id)),"Набег на сборщиков","Набег","бьёт по добыче врага")
	add.call(take.call(func(u): return war.grab.squad.has(u.id)),"За объектом","Объект","встать на него и взять усиление")
	add.call(take.call(func(u): return war.ambush.has(u.id)),"Засада в лесу","Засада","ждут врага у дороги")
	var wave=take.call(func(u): return war.wave.has(u.id))
	var back=note(bot,"back",1e9)
	match war.state:
		"attack": add.call(wave,"Атака","Атака",attack_words(bot,wave))
		"siege": add.call(wave,"Блокада","Блокада","держит выходы из базы врага и бьёт добытчиков")
	var rest=left.values()
	if war.state=="back":
		add.call(rest.filter(func(u): return u.order.type!="idle"),"Отходят","Отход",back_words(back),war.home if war.home.is_finite() else null)
		rest=rest.filter(func(u): return u.order.type=="idle")
	if not guard.is_empty():
		var why="Врагов у базы %d"%guard[1]
		if guard[0]=="gather": why="Враг стоит у выхода (%d танков): сначала собрать кулак"%guard[4]
		add.call(rest,"Оборона","Оборона",why,null if guard[0]=="enemy" else goal_of(rest))
	else: add.call(rest,"Дома","Дома",hold_words(bot))
	return out

static func scout_words(bot)->String:
	var q=note(bot,"scout",1e9)
	return "смотрит, что у %s"%{"cyan":"Голубых","green":"Зелёных","yellow":"Жёлтых","purple":"Фиолетовых"}[bot.sim.sides[q[1]].faction] if not q.is_empty() and q[0]=="go" else ""

static func attack_words(bot,wave:Array)->String:
	for u in wave:
		if u.order.type=="attack" and u.order.get("target")!=null and u.order.target.kind=="hq": return "Бьют штаб"
	var q=note(bot,"launch",1e9)
	if q.is_empty(): return ""
	match q[0]:
		"go": if q.size()>4: return "Пошли: свои силы %d против известных %d"%[int(q[3]),int(q[4])]
		"punish": return "Пошли рано: у врага почти ничего не видно"
	return ""

static func back_words(q:Array)->String:
	if q.is_empty(): return ""
	match q[0]:
		"stronger": return "Враг там сильнее"
		"thin": return "Осталось слишком мало"
		"lost": return "Волна погибла"
		"no_target": return "Цели не осталось"
		"siege_small": return "Для блокады мало"
		"siege_weak": return "У главного выхода враг сильнее"
		"recall": return "Позвали защищать базу"
	return ""

static func hold_words(bot)->String:
	var q=note(bot,"launch",4.)
	if q.is_empty(): return "Ждёт"
	match q[0]:
		"early": return "Для большой волны рано, ещё %d с"%ceili(q[1])
		"rest": return "Передышка после волны, ещё %d с"%ceili(q[1])
		"threat": return "Враг у своих построек, волну не шлёт"
		"first": return "Первая волна по плану через %d с (танков %s)"%[ceili(q[1]),have(q[2],q[3])]
		"few": return "Набирает волну: %s"%have(q[1],q[2])
		"dark": return "Ночь: не идёт вслепую, пока не разведает или не станет много сильнее"
		"weak": return "Ждёт: сил мало, свои %d против %d (надо в %s раза больше)"%[int(q[3]),int(q[4]),str(q[5]).replace(".",",")]
		"all_in": return "Копит на решающий удар: танков %s"%have(q[1],q[2])
	return "Выходит"

# The middle of where a group is going; a group with no orders: where it stands.
static func goal_of(list:Array):
	var sum=Vector2.ZERO
	var n=0
	for u in list:
		var o=u.order
		var p=null
		if o.type=="attack" and o.get("target")!=null and o.target.alive: p=o.target.pos()
		elif o.type in ["attack_move","move","patrol"]: p=o.get("click",o.get("point"))
		if p!=null:
			sum+=p
			n+=1
	if n: return sum/n
	for u in list: sum+=u.pos()
	return sum/maxi(1,list.size()) if list.size() else Vector2.ZERO

static func place_words(bot,p:Vector2)->String:
	var sim=bot.sim
	if bot.war.home.is_finite() and p.distance_to(bot.war.home)<22.: return "у места сбора"
	for n in sim.bases.size():
		var hq=sim.bases[n]
		if hq==null or p.distance_to(hq.at)>65.: continue
		if n==bot.team: return "у своей базы"
		return "к базе %s"%{"cyan":"Голубых","green":"Зелёных","yellow":"Жёлтых","purple":"Фиолетовых"}[sim.sides[n].faction]
	if sim.objects.on:
		for q in sim.objects.pads: if p.distance_to(q.at)<14.: return "у объекта"
	for d in sim.works.deposits.list: if p.distance_to(d.at)<d.r+14.: return "у руды"
	return "в поле"
