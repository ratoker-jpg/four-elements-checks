extends RefCounted
# The handed-in bots of the tournament that ride with the game (brief 423): entrants/<name>/<round>/ with bot.py,
# faction.json, emblem.svg and round.json, put there by entrant.py. The number is the round of the tournament, not the
# count of the hand-ins. Whoever has a folder is listed. No folder: no bots, the game is as it was.
# Here too: where Python is, and which of the four colour places a bot of its own colour takes.
const Paint=preload("res://rts/paint.gd")
const DIR="res://rts/tournament/entrants"
const LIMITS="res://rts/tournament/limits.json"
const OVERLAY="res://rts/tournament/overlay.json"
const PLACES=["cyan","green","yellow","purple"]
const USUAL=Paint.USUAL
static var found_python:=""
static var looked:=false

static func folder()->String:
	var set_:=OS.get_environment("RTS_ENTRANTS")
	return set_ if set_!="" else DIR

# The rules and the map a match with a bot of the tournament is played on: the ones the tournament plays now (limits.json).
static func limits()->Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(LIMITS))
static func profile()->String: return str(limits().profile)
static func map_id()->String: return str(limits().get("map","duel"))
# The sides stand where the referee puts them (rts/tournament/arena.gd takes the sides of the map as they are, not the
# farthest corners of the lobby): the state of a bot is then the one it was written and tested against.
static func arena_sides(sides:Array,land:Dictionary)->Array:
	var drawn:Array=preload("res://rts/maps.gd").sides(land,preload("res://rts/rules.gd").all().control)
	for i in mini(sides.size(),drawn.size()): sides[i].hq=drawn[i].hq
	return sides

# [{id, name, version, final, old, title, path, faction_name, color, color2, svg, emblem}]: by name, then by round
static func list()->Array:
	var out:=[]
	var root:=folder()
	if not DirAccess.dir_exists_absolute(root): return out
	var names:=Array(DirAccess.get_directories_at(root))
	names.sort()
	for name_ in names:
		var versions:=Array(DirAccess.get_directories_at(root.path_join(name_))).filter(func(v): return v.is_valid_int())
		versions.sort_custom(func(a,b): return a.to_int()<b.to_int())
		for v in versions:
			var q:=read("bot:%s/%s"%[name_,v])
			if not q.is_empty(): out.append(q)
	return out

static func is_bot(id:String)->bool: return id.begins_with("bot:")
static func name_of(id:String)->String: return id.substr(4).get_slice("/",0) if is_bot(id) else ""

static func read(id:String)->Dictionary:
	if not is_bot(id): return {}
	var parts:=id.substr(4).split("/")
	if parts.size()!=2: return {}
	var path:=folder().path_join(parts[0]).path_join(parts[1])
	if not FileAccess.file_exists(path.path_join("bot.py")): return {}
	var f=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("faction.json"))) if FileAccess.file_exists(path.path_join("faction.json")) else null
	if not f is Dictionary: f={}
	var svg:=FileAccess.get_file_as_string(path.path_join("emblem.svg")) if FileAccess.file_exists(path.path_join("emblem.svg")) else ""
	var r=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("round.json"))) if FileAccess.file_exists(path.path_join("round.json")) else null
	var final:bool=r is Dictionary and r.get("final",false)==true
	# "old_rules" in round.json: handed in under the rules of an earlier tournament, it may stand or err on these
	var old:bool=r is Dictionary and r.get("old_rules",false)==true
	return {"id":id,"name":parts[0],"version":parts[1].to_int(),"final":final,"old":old,"title":"%s, версия %d%s"%[parts[0],parts[1].to_int(),", финальная" if final else ""],"path":ProjectSettings.globalize_path(path),
		"faction_name":str(f.get("name",parts[0])).strip_edges().left(16),"color":str(f.get("color","")),"color2":str(f.get("color2","")),"svg":svg,"emblem":picture(svg)}

# ---------- who played a record ----------
# The head of a replay says "opus v16" (the arena: v and the number of the hand-in) or "Astra, версия 1" (the game). The round is
# found by the hand-in in round.json, so a new round needs nothing here. A hand-in of no round was a training one, and is said so.
# name -> [{version, submission, final}], kept for the time of the game: the folder does not change under it.
static var shelf:={}
static var shelf_of:=""
static func versions(who:String)->Dictionary:
	if shelf_of!=folder():
		shelf_of=folder()
		shelf={}
		if DirAccess.dir_exists_absolute(shelf_of):
			for name_ in DirAccess.get_directories_at(shelf_of):
				var list_:=[]
				for v in DirAccess.get_directories_at(shelf_of.path_join(name_)):
					if not v.is_valid_int(): continue
					var at:=shelf_of.path_join(name_).path_join(v).path_join("round.json")
					var r=JSON.parse_string(FileAccess.get_file_as_string(at)) if FileAccess.file_exists(at) else null
					list_.append({"version":v.to_int(),"submission":int(r.get("submission",-1)) if r is Dictionary else -1,"final":r is Dictionary and r.get("final",false)==true})
				list_.sort_custom(func(a,b): return a.version<b.version)
				if list_: shelf[name_.to_lower()]={"name":name_,"list":list_,"newest":read("bot:%s/%d"%[name_,list_[-1].version])}
	return shelf.get(who.get_slice(",",0).get_slice(" v",0).strip_edges().to_lower(),{})

# sides: of the head; told: {team: what the file of the thoughts says of it}. Looks are those of the newest version in the game.
# {"round": 0 when it was no match of a round, "plates": [{team, place, title, sub, emblem, colour}]}
static func played(sides:Array,told:={})->Dictionary:
	var found:=[]
	for team in sides.size():
		var who:=str(told[team].get("title","")) if told.has(team) else str(sides[team].who)
		var tail:=who.get_slice(" v",1)
		var q:={"who":who,"known":versions(who),"rounds":[],"arena":" v" in who and tail.is_valid_int()}
		if q.arena and q.known: q.rounds=q.known.list.filter(func(v): return v.submission==tail.to_int()).map(func(v): return v.version)
		found.append(q)
	# the same hand-in may have played two rounds: the one both were in
	var round_:=0
	if found.all(func(q): return not q.rounds.is_empty()):
		var both:Array=found[0].rounds.filter(func(r): return found.all(func(q): return r in q.rounds))
		if both: round_=both[0]
	var plates:=[]
	for team in sides.size():
		var q:Dictionary=found[team]
		var said:Dictionary=told.get(team,{})
		if q.known.is_empty() and said.is_empty(): continue
		var new:Dictionary=q.known.newest if q.known else {}
		var sub:String=q.who
		if q.arena:
			var v:Array=q.known.list.filter(func(x): return x.version==(round_ if round_ else (q.rounds[-1] if q.rounds else -1)))
			sub=q.known.name+(", версия %d%s"%[v[0].version,", финальная" if v[0].final else ""] if v else ", тренировочная")
		elif q.known: sub=q.known.name+q.who.substr(q.known.name.length())
		var colour:=Color.from_string(str(new.get("color","")),Color.from_string(str(said.get("colour","")),Color.WHITE))
		for p in plates: if alike(p.colour,colour): colour=Color.from_string(str(new.get("color2","")),colour)
		var title:=str(new.get("faction_name",said.get("faction_name","Бот"))).left(16)
		if plates.any(func(p): return p.title==title): title+=" (второй)"
		plates.append({"team":team,"place":str(sides[team].faction),"at":Vector2.INF,"emblem":new.emblem if new else picture(str(said.get("svg",""))),"title":title,"sub":sub,"colour":colour})
	return {"round":round_,"plates":plates}

static func picture(svg:String)->Texture2D:
	if svg=="" or svg.length()>16*1024: return null
	var im:=Image.new()
	var head:=svg.substr(svg.find("<svg"))
	var size:=64.
	var box:=RegEx.create_from_string("viewBox\\s*=\\s*\"[\\d.\\-]+[ ,]+[\\d.\\-]+[ ,]+([\\d.]+)").search(head)
	if box: size=maxf(1.,box.get_string(1).to_float())
	if im.load_svg_from_string(svg,clampf(128./size,.05,64.))!=OK or im.is_empty(): return null
	if im.get_width()>256 or im.get_height()>256: im.resize(128,128)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

# The places of the sides of a match. `bots`: team -> entrant; `wanted`: what the other sides asked for ("random" too).
# A bot takes the place of the colour nearest to its own; returns {places:[..], colours:{team:Color}}.
static func seat(count:int,bots:Dictionary,wanted:Array)->Dictionary:
	var places:=[]
	places.resize(count)
	var colours:={}
	var teams:=bots.keys()
	teams.sort()
	# a colour asked for by a side of ours stays hers: the bot has its own paint on any place
	var asked:=range(mini(count,wanted.size())).filter(func(i): return not bots.has(i) and wanted[i]!="random").map(func(i): return wanted[i])
	for team in teams:
		var q:Dictionary=bots[team]
		var c:=Color.from_string(q.color,USUAL[PLACES[team]])
		for other in colours.values():
			if alike(c,other): c=Color.from_string(q.color2,c)
		colours[team]=c
		var free:=PLACES.filter(func(f): return not f in places and not f in asked)
		if free.is_empty(): free=PLACES.filter(func(f): return not f in places)
		free.sort_custom(func(a,b): return apart(USUAL[a],c)<apart(USUAL[b],c))
		places[team]=free[0]
	var rest:=PLACES.filter(func(f): return not f in places and not f in wanted.slice(0,count))
	rest.shuffle()
	for team in count:
		if places[team]!=null: continue
		var f:String=wanted[team] if team<wanted.size() else "random"
		if f=="random" or f in places:
			f=rest.pop_back() if rest else PLACES.filter(func(x): return not x in places)[0]
		places[team]=f
	return {"places":places,"colours":colours}
static func apart(a:Color,b:Color)->float:
	var d:=absf(a.h-b.h)
	return minf(d,1.-d)
static func alike(a:Color,b:Color)->bool:
	return apart(a,b)<.08 and absf(a.v-b.v)<.35 or pow(a.r-b.r,2)+pow(a.g-b.g,2)+pow(a.b-b.b,2)<.06

# Colours, names and emblems of the bots of a match. `sim` has its headquarters already, or is null.
static func dress(bots:Dictionary,places:Array,colours:Dictionary):
	Paint.clear()
	var names:=[]
	for team in bots:
		var q:Dictionary=bots[team]
		var title:String=q.faction_name
		if title in names: title+=" (второй)"
		names.append(title)
		Paint.put(places[team],colours[team],title)
		Paint.plates.append({"team":team,"place":places[team],"at":Vector2.INF,"emblem":q.emblem,"title":title,"sub":q.title})
	Paint.settle(places)

# ---------- Python ----------
# The interpreter itself (not a launcher), "" when there is none. RTS_PYTHON names one outright.
static func python()->String:
	if looked: return found_python
	looked=true
	var tries:=[]
	var set_:=OS.get_environment("RTS_PYTHON")
	if set_!="": tries.append(set_)
	else:
		for at in OS.get_environment("PATH").split(";",false):
			# the stub of the Microsoft store only opens the store
			if at.to_lower().contains("windowsapps"): continue
			var exe:=at.strip_edges().trim_prefix("\"").trim_suffix("\"").path_join("python.exe")
			if FileAccess.file_exists(exe): tries.append(exe)
		var launcher:=OS.get_environment("SystemRoot").path_join("py.exe")
		if FileAccess.file_exists(launcher): tries.append(launcher)
	for exe in tries.slice(0,4):
		var out:=[]
		if OS.execute(exe,["-I","-c","import sys;print(sys.executable if sys.version_info>=(3,9) else '')"],out)!=0 or out.is_empty(): continue
		var real:=str(out[0]).strip_edges()
		if real!="" and FileAccess.file_exists(real):
			found_python=real
			break
	return found_python
const NO_PYTHON="Для ботов турнира нужен Python 3.9 или новее, на компьютере он не найден"
