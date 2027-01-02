extends RefCounted
# While a map is put up: its picture, its name, who plays, how far it is, one line about the game.
# p is the page (screens.gd), p.loading: {part, text, tip, first, seats}
const Look=preload("res://rts/ui/skin.gd")
const Feed=preload("res://rts/ui/feed.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Place=preload("res://rts/ui/page_lobby.gd")
const ALL_TIPS=["Без сепаратора штаб берёт сырьё за полцены, и элемента не будет",
	"Не хватает энергии — здания и турели стоят, а танки воюют всегда",
	"Клавиша F1 выберет свободного рабочего, F2 — всю армию",
	"Ctrl и цифра назначат группу, одна цифра её вызовет, вторая покажет",
	"Приказ «Атака» (A): отряд едет и дерётся со всеми, кого встретит",
	"Зажми Shift, и новые приказы встанут в очередь",
	"Ночью обзор меньше, но выстрел выдаёт стрелка",
	"Вода замедляет: по мосту быстрее, чем вброд",
	"Танк набрал опыт? Улучши корпус (Z) или пушку (X)",
	"Отмени заказ, который ещё не начат: вернётся вся цена",
	"Пробел ведёт камеру к последней тревоге",
	"Сырьё копится? Подними уровень сепаратора или построй ещё один",
	"Уровни T2 и T3 изучают в штабе, а новые корпуса и пушки открывает лаборатория",
	"Форсажный реактор ускоряет здания рядом, а через 90 секунд взрывается: ставь его в стороне",
	"До M3 танки растут, только пока стоит оружейный цех"]
# A tip about a level that is not in the game yet is not given (rules.json, economy.tier.max).
static var TIPS:Array=ALL_TIPS.filter(func(t): return Feed.ceiling()>=3 or not ("T2" in t or "M3" in t or "Форсажный" in t))
# Profile S: no experience and no level of the headquarters that opens anything, so other words about them.
const S_TIPS=["T2 и T3 изучают в лаборатории: одно изучение открывает новые корпуса и пушки всем заводам",
	"Турели ставятся у штаба или Форпоста, не больше двух у каждого",
	"Энергию дают электростанции, потолок 200 у всех",
	"Сборщиков и строителей делают штаб и Форпост, завод собирает только танки"]
# The same two tips where the numbers are others: the headquarters sorts raw slowly, the reactor does not blow up.
const R2=preload("res://rts/r2.gd")
const SLOW="Без сепаратора штаб перерабатывает сырьё медленно и только в минералы"
const COOLS="Форсажный реактор ускоряет здания рядом, потом они остывают и работают медленнее"
static func tips()->Array:
	var list:Array=TIPS.duplicate()
	for i in list.size():
		if "за полцены" in list[i] and R2.on(Feed.econ): list[i]=SLOW
		if "взрывается" in list[i] and Feed.reusable_reactor: list[i]=COOLS
	if not Feed.SRules.lab_tiers(Feed.econ): return list
	return list.filter(func(t): return not ("опыт" in t or "изучают в штабе" in t or "оружейный цех" in t))+S_TIPS
const WIDE=1500.
const SIDE=560.

static func draw(p):
	var q=p.loading
	var l=p.shell.lobby
	var m=l.maps[l.shown_map()]
	var x=(p.units.x-WIDE)*.5
	var y=150.
	# the map as in the lobby, the colours of the sides stand on their places
	p.slab(Rect2(x-16,y-16,SIDE+32,SIDE+32),28.,Look.own(),.1,.15)
	Place.picture(p,l,Vector2(x,y),SIDE,q.get("seats"))
	var x2=x+SIDE+76
	p.say(m.name,x2-3,y+42,68,Look.TXT,800)
	p.say("%s  ·  %s"%[mode(l),{"cycle":"день сменяет ночь","day":"всегда день","night":"всегда ночь"}["cycle" if l.rival()!="" else l.hours]],x2,y+100,20,Look.label(),700)
	var lines=[""]
	for w in m.note.split(" "):
		if lines[-1]!="" and p.width(lines[-1]+" "+w,18,500)>WIDE-SIDE-90.: lines.append(w)
		else: lines[-1]=(lines[-1]+" "+w).strip_edges()
	for i in lines.size(): p.say(lines[i],x2,y+140+i*26,18,Look.DIM)
	sides(p,l,x2,y+SIDE)
	# how far it is
	var part=clampf(p.soft("loaded",q.part,.25),0.,1.)
	var at=y+SIDE+86
	p.say(q.text,x,at,18,Look.TXT,600)
	p.num("%d %%"%roundi(part*100.),x+WIDE,at,18,Look.TXT,700,1.)
	p.bar(x,at+24,WIDE,part,Look.own(),10)
	if q.first: p.say("Эта карта открывается впервые: один раз подольше",x,at+58,15,Look.ENERGY,600)
	p.icon("idle",Vector2(x+12,at+102),22,Look.own().lightened(.3))
	p.say(q.tip,x+36,at+102,18,Look.DIM,500)

# Where the living numeral stands, see shell.gd.
static func numeral(p)->Rect2: return Rect2((p.units.x+WIDE)*.5-404,322,404,404)

static func mode(l)->String:
	var now=l.preset_now()
	for q in Lobby.PRESETS: if q[0]==now: return "Бой "+q[1] if now!="ffa" else q[1]
	return "Своя расстановка"

# One under another from the foot up, the teams apart.
static func sides(p,l,x:float,foot:float):
	var live=l.playing()
	var teams=[]
	for s in live: if not s.team in teams: teams.append(s.team)
	var tall=68.
	var gap=34.
	var y=foot-live.size()*tall-(teams.size()-1)*gap
	for t in teams.size():
		if t:
			p.line(Vector2(x,y+gap*.5),Vector2(x+20,y+gap*.5),Look.LINE)
			var w=p.say("против",x+32,y+gap*.5,14,Look.DIM,600)
			p.line(Vector2(x+44+w,y+gap*.5),Vector2(x+420,y+gap*.5),Look.LINE)
			y+=gap
		for s in live:
			if s.team!=teams[t]: continue
			var c:Color=Look.COATS[s.faction]
			var me:bool=s.who=="you"
			var bot:Dictionary={} if me else l.entrant()
			if not bot.is_empty(): c=Color.from_string(bot.color,c)
			if bot.get("emblem"): p.draw_texture_rect(bot.emblem,p.big(Rect2(x+1,y+tall*.5-23,46,46)),false)
			else: p.art("element_"+s.faction,Vector2(x+24,y+tall*.5),46)
			p.say("Ты" if me else str(bot.get("name","Бот")),x+64,y+tall*.5-12,22,Look.TXT,700)
			p.say("версия %d"%bot.version if not bot.is_empty() else Look.TITLES[s.faction],x+64,y+tall*.5+14,15,c.lerp(Color.WHITE,.35),700)
			if not me and bot.is_empty(): for w in Lobby.WHO: if w[0]==s.who: p.say(w[1].to_lower(),x+420,y+tall*.5,17,Look.DIM,600,1.)
			y+=tall
