extends RefCounted
# Who plays, for whom and where: the data of the setup page. Whoever starts the match reads config().
# The maps come from maps/index.json (rts/maps.gd).
const Look=preload("res://rts/ui/skin.gd")
const WHO=[["easy","Лёгкий"],["medium","Средний"],["hard","Сложный"],["closed","Закрыто"]]
const PRESETS=[["1x1","1×1"],["2x2","2×2"],["1x2","1×2"],["ffa","Каждый за себя"]]
const Maps=preload("res://rts/maps.gd")
const INDEX="res://maps/index.json"
var maps=[{"id":"duel","name":"Дуэль","size":"224 × 224 м","seats":2,"note":"Река посередине, два моста","ready":true,"places":[],"hqs":[]}]
var map=0
var seats=[]
var level="medium"
const HOURS=[["cycle","Смена"],["day","Всегда день"],["night","Всегда ночь"]]
var hours="cycle"          # time of day in the match (rts/day.gd)

func _init():
	var list=Maps.index() if FileAccess.file_exists(INDEX) else []
	if list: maps=list.map(func(q): return {"id":str(q.id),"name":str(q.title),"size":"%d × %d м"%[int(q.metres),int(q.metres)],"seats":int(q.seats),"note":str(q.idea),"ready":true,"places":q.get("places",[]).map(func(p): return Vector2(p.x,p.y)),"hqs":q.get("places",[]).map(func(p): return int(p.hq))})
	preset("1x1")

func seat(who:String,faction:String,team:int)->Dictionary: return {"who":who,"faction":faction,"team":team}
func mine()->String: return seats[0].faction if seats else "green"
func preset(name:String):
	var me=mine()
	var rest=["purple","cyan","yellow","green"].filter(func(f): return f!=me)
	var teams={"1x1":[1,2,3,4],"2x2":[1,1,2,2],"1x2":[1,2,2,3],"ffa":[1,2,3,4]}[name]
	var play={"1x1":2,"2x2":4,"1x2":3,"ffa":4}[name]
	# the ally comes third in the list of colours, so the first rival is always the contrasting one
	var order=[me]+([rest[1],rest[0],rest[2]] if name=="2x2" else rest)
	seats=[]
	for i in 4: seats.append(seat("you" if i==0 else (level if i<play else "closed"),order[i],teams[i]))
	if int(maps[map].seats)<play:
		for i in maps.size():
			if int(maps[i].seats)>=play:
				map=i
				break
	elif play==2 and int(maps[map].seats)>2: map=0
func preset_now()->String:
	var live=playing()
	var teams=live.map(func(s): return s.team)
	var sizes={}
	for t in teams: sizes[t]=sizes.get(t,0)+1
	if live.size()==2 and sizes.size()==2: return "1x1"
	if sizes.size()==live.size() and live.size()>2: return "ffa"
	if live.size()==4 and sizes.size()==2 and sizes[teams[0]]==2: return "2x2"
	if live.size()==3 and sizes.size()==2 and sizes[teams[0]]==1: return "1x2"
	return ""

func playing()->Array: return seats.filter(func(s): return s.who!="closed")
func set_who(i:int,who:String):
	if i==0: return
	seats[i].who=who
	if who!="closed": level=who
# A colour that is taken changes hands.
func set_faction(i:int,faction:String):
	for s in seats: if s.faction==faction: s.faction=seats[i].faction
	seats[i].faction=faction
func set_team(i:int,team:int): seats[i].team=team
var pictures={}
func preview(i:int)->Texture2D:
	if not pictures.has(i): pictures[i]=Maps.preview(maps[i].id)
	return pictures[i]
func turn_map(step:int): map=posmod(map+step,maps.size())

# Why this cannot be started, in the words of the player; empty when it can.
func reason()->String:
	var live=playing()
	var m=maps[map]
	if live.size()<2: return "Нужен хотя бы один соперник"
	if live.all(func(s): return s.team==live[0].team): return "Все в одной команде: воевать не с кем"
	if live.size()>int(m.seats): return "На карте «%s» мест: %d, а играют %d"%[m.name,m.seats,live.size()]
	if not m.ready: return "Карта «%s» ещё в работе"%m.name
	return ""

func config()->Dictionary: return {"map":maps[map].id,"seats":playing().map(func(s): return s.duplicate())}

# The place of every player on the chosen map (headquarters numbers of the map file), in the order of playing().
func seating()->Array: return Maps.seating(maps[map].id,playing().map(func(s): return s.team))
# The sides of the match, for sim.sides. The player is the first.
func sides()->Array:
	var hq=seating()
	var live=playing()
	var out=[]
	for i in live.size():
		var side={"faction":live[i].faction,"hq":hq[i],"ally":live[i].team}
		if i: side.merge({"stance":"hold","level":live[i].who})
		out.append(side)
	return out
