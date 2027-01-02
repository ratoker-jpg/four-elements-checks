extends RefCounted
# Who plays, for whom and where: the data of the setup page. Whoever starts the match reads config().
# The maps come from maps/index.json (rts/maps.gd).
const Look=preload("res://rts/ui/skin.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
const WHO=[["easy","Лёгкий"],["medium","Средний"],["hard","Сложный"],["closed","Закрыто"]]
# Levels of the bot that are not written yet: shown, but not to be chosen.
static var ready_levels=JSON.parse_string(FileAccess.get_file_as_string("res://rts/bot/bot.json")).levels.keys()
static func soon(who:String)->bool: return who!="closed" and not who in ready_levels
const PRESETS=[["1x1","1×1"],["2x2","2×2"],["1x2","1×2"],["ffa","Каждый за себя"]]
const Maps=preload("res://rts/maps.gd")
const RandomMap=preload("res://rts/random_map.gd")
const INDEX="res://maps/index.json"
var maps=[{"id":"duel","name":"Дуэль","size":"224 × 224 м","seats":2,"note":"Река посередине, два моста","biome":"green","layers":[],"ready":true,"places":[],"hqs":[]}]
var map=0
var seats=[]
var level="medium"
const HOURS=[["cycle","Смена"],["day","Всегда день"],["night","Всегда ночь"]]
var pictures={}
var hours="cycle"          # time of day in the match (rts/day.gd)

func _init():
	read_maps()
	preset("1x1")

# The list of the lobby: the maps of the index and at its end the one that is put together when the match starts.
func read_maps():
	var list=Maps.index() if FileAccess.file_exists(INDEX) else []
	if list: maps=list.map(func(q): return {"id":str(q.id),"name":str(q.title),"size":"%d × %d м"%[int(q.metres),int(q.metres)],"seats":int(q.seats),"note":str(q.idea),"biome":str(q.get("biome","green")),"layers":q.get("layers",[]),"ready":true,"places":q.get("places",[]).map(func(p): return Vector2(p.x,p.y)),"hqs":q.get("places",[]).map(func(p): return int(p.hq))})
	pictures.clear()
	if RandomMap.possible(): maps.append({"id":RandomMap.ID,"name":"Случайная карта","size":"каждый раз новая","seats":4,"note":"Соберу карту из кусочков: дороги, горы и залежи каждый раз лягут иначе. Первая загрузка дольше.","biome":"green","layers":[],"ready":true,"places":[],"hqs":[]})
func is_random()->bool: return maps[shown_map()].id==RandomMap.ID

# ---------- the player against a bot of the tournament (brief 463) ----------
# The seat stays "hard" for whoever reads levels, "rival" names the participant who sits there. One against one only, on the
# map of the tournament: the map the player had chosen waits and comes back with any other rival.
var found:=[]
var found_at:=-100000
# The participants with their latest versions, by name.
func bots()->Array:
	if Time.get_ticks_msec()-found_at>=3000:
		found_at=Time.get_ticks_msec()
		var latest={}
		for q in Entrants.list(): latest[q.name]=q
		found=latest.values()
	return found
func rival()->String: return str(seats[1].get("rival","")) if seats.size()>1 and seats[1].who!="closed" else ""
func entrant()->Dictionary:
	var who:=rival()
	for q in bots(): if q.name==who: return q
	return {}
func set_rival(name_:String):
	if Entrants.python()=="" or bots().all(func(q): return q.name!=name_): return
	for i in range(2,4): seats[i].who="closed"
	seats[1].who="hard"
	seats[1].team=2 if seats[0].team!=2 else 1
	seats[1].rival=name_
func shown_map()->int:
	if rival()!="":
		var id:=Entrants.map_id()
		for i in maps.size(): if maps[i].id==id: return i
	return map
# What shell.outsiders takes for this choice: the bot on seat 1 and the colour places of both. {} with no bot or no Python.
func challenge()->Dictionary:
	var q:=entrant()
	if q.is_empty() or Entrants.python()=="": return {}
	var got:=Entrants.seat(2,{1:q},[mine(),"random"])
	return {"bots":{1:q},"colours":got.colours,"places":got.places,"play":true}
# The new map takes the place of the entry that ordered it.
func choose(id:String):
	read_maps()
	little.erase(id)
	for i in maps.size(): if maps[i].id==id: map=i

func seat(who:String,faction:String,team:int)->Dictionary: return {"who":who,"faction":faction,"team":team}
func mine()->String: return seats[0].faction if seats else "green"
# The colours a preset deals to its four seats, the first is the own one. The ally comes third in the list of colours,
# so the first rival is always the contrasting one.
func colours(name:String)->Array:
	var me=mine()
	var rest=["purple","cyan","yellow","green"].filter(func(f): return f!=me)
	return [me]+([rest[1],rest[0],rest[2]] if name=="2x2" else rest)
func preset(name:String):
	var teams={"1x1":[1,2,3,4],"2x2":[1,1,2,2],"1x2":[1,2,2,3],"ffa":[1,2,3,4]}[name]
	var play={"1x1":2,"2x2":4,"1x2":3,"ffa":4}[name]
	var order=colours(name)
	seats=[]
	for i in 4: seats.append(seat("you" if i==0 else (level if i<play else "closed"),order[i],teams[i]))
	if int(maps[map].seats)<play:
		for i in maps.size():
			if int(maps[i].seats)>=play:
				map=i
				break
	elif play==2 and int(maps[map].seats)>2 and not is_random(): map=0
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
	if i==0 or soon(who): return
	seats[i].who=who
	# a bot of the tournament leaves when his seat is given away, or a third side sits down
	if i==1 or who!="closed": seats[1].erase("rival")
	if who!="closed": level=who
# A colour that is taken changes hands.
func set_faction(i:int,faction:String):
	for s in seats: if s.faction==faction: s.faction=seats[i].faction
	seats[i].faction=faction
func set_team(i:int,team:int): seats[i].team=team

# ---------- the sheet of maps (page_maps.gd) ----------
const RANDOM="random"
const KINDS=[["open","Поле"],["lanes","Три дороги"],["ring","Кольцо"],["river","Река"],["pass","Хребет"],["thicket","Чаща"]]
const RICHES={"scatter":"залежи повсюду","fat":"богатый центр","flanks":"богатые края","between":"спорная межа","bases":"три этажа, пять баз"}
# the maps made whole before the layers (tools/mapgen/layers.py): what they are like
const WHOLE={"duel":["river","fat"],"canyon":["lanes","fat"],"delta":["river","scatter"],"four":["river","fat"],"crater":["ring","fat"],"pass":["pass","fat"]}
var seats_shown=2          # 0: maps for any number
var kind_shown=""
var leaf=0
var little={}
# What a map is built round and where its riches lie.
func nature(m:Dictionary)->Array:
	if WHOLE.has(m.id): return WHOLE[m.id]
	if m.id==RANDOM: return ["",""]
	# an older list does not say it, the file of the map does
	if m.layers.is_empty(): m.layers=Maps.land(m.id).get("layers",["","","","",""])
	return [m.layers[1],m.layers[3]]
func line(m:Dictionary)->String:
	if m.id==RANDOM: return "каждый раз новая"
	var n=nature(m)
	var words=KINDS.filter(func(q): return q[0]==n[0]).map(func(q): return q[1])+[RICHES.get(n[1],"")]
	return ", ".join(words.filter(func(w): return w!=""))
func fits(m:Dictionary,places:int,kind:String)->bool: return m.id!=RANDOM and (places==0 or int(m.seats)==places) and (kind=="" or nature(m)[0]==kind)
# Numbers of the maps to show. The one that is made up every time stands first, whatever is asked for.
func shown()->Array:
	var all=range(maps.size())
	return all.filter(func(i): return maps[i].id==RANDOM)+all.filter(func(i): return fits(maps[i],seats_shown,kind_shown))
func open_maps():
	seats_shown=4 if playing().size()>2 else 2
	kind_shown=""
	leaf=maxi(0,shown().find(map))/21
func take(i:int): map=i
# A small picture for the sheet: thirty whole ones would take fifty megabytes. One a frame is read, null until then.
var read_at=-1
func small(i:int)->Texture2D:
	var id:String=maps[i].id
	if little.has(id): return little[id]
	if read_at==Engine.get_process_frames(): return null
	read_at=Engine.get_process_frames()
	var im=Image.new()
	var file=Maps.FOLDER+"preview/"+id+".png"
	if not FileAccess.file_exists(file) or im.load_png_from_buffer(FileAccess.get_file_as_bytes(file))!=OK: little[id]=null
	else:
		im.resize(320,320,Image.INTERPOLATE_LANCZOS)
		im.generate_mipmaps()
		little[id]=ImageTexture.create_from_image(im)
	return little[id]
func unread()->bool: return shown().any(func(i): return not little.has(maps[i].id))
func preview(i:int)->Texture2D:
	if not pictures.has(i): pictures[i]=Maps.preview(maps[i].id) if FileAccess.file_exists(Maps.FOLDER+"preview/"+maps[i].id+".png") else null
	return pictures[i]
func turn_map(step:int): map=posmod(map+step,maps.size())

# Why this cannot be started, in the words of the player; empty when it can.
func reason()->String:
	var live=playing()
	var m=maps[shown_map()]
	if rival()!="":
		if entrant().is_empty(): return "Бот «%s» не найден"%rival()
		if Entrants.python()=="": return Entrants.NO_PYTHON
		if m.id!=Entrants.map_id(): return "Нет карты турнира, на которой играет %s"%rival()
	if live.size()<2: return "Нужен хотя бы один соперник"
	if live.all(func(s): return s.team==live[0].team): return "Все в одной команде: воевать не с кем"
	if live.size()>int(m.seats): return "На карте «%s» мест: %d, а играют %d"%[m.name,m.seats,live.size()]
	if not m.ready: return "Карта «%s» ещё в работе"%m.name
	return ""

func config()->Dictionary: return {"map":maps[shown_map()].id,"seats":playing().map(func(s): return s.duplicate())}

# The place of every player on the chosen map (headquarters numbers of the map file), in the order of playing().
func seating()->Array: return [] if is_random() else Maps.seating(maps[shown_map()].id,playing().map(func(s): return s.team))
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
