extends RefCounted
# The thoughts of the bots of the tournament beside a replay (brief 423): "<replay>.боты.jsonl". The first line says who
# the bots are (name, colour, emblem), every other one a new thought or error at its second of the match.
const EXT=".боты.jsonl"

static func beside(replay:String)->String: return replay.get_basename()+EXT

# bots: [{team, place, colour: Color, entrant}]
static func open(replay:String,bots:Array)->FileAccess:
	var f:=FileAccess.open(beside(replay),FileAccess.WRITE)
	if f==null: return null
	f.store_line(JSON.stringify({"bots":bots.map(func(q): return {"team":q.team,"place":q.place,"colour":q.colour.to_html(false),
		"title":q.entrant.title,"faction_name":q.entrant.faction_name,"svg":q.entrant.svg})}))
	f.flush()
	return f
static func line(f:FileAccess,team:int,time:float,thought,error:String):
	f.store_line(JSON.stringify({"t":snappedf(time,.01),"team":team,"thought":thought,"error":error}))
	f.flush()

# team -> what is said of its bot; only the first line is read, for the list of the menu.
static func who(replay:String)->Dictionary:
	var out:={}
	if not FileAccess.file_exists(beside(replay)): return out
	var f:=FileAccess.open(beside(replay),FileAccess.READ)
	var head=JSON.parse_string(f.get_line()) if f else null
	if head is Dictionary and head.get("bots") is Array: for q in head.bots: if q is Dictionary: out[int(q.get("team",-1))]=q
	return out

# {} when the replay has none. {"bots":[..],"lines":[{t,team,thought,error}]}
static func read(replay:String)->Dictionary:
	var path:=beside(replay)
	if not FileAccess.file_exists(path): return {}
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>32*1024*1024: return {}
	var head=JSON.parse_string(f.get_line())
	if not head is Dictionary or not head.get("bots") is Array: return {}
	var lines:=[]
	while not f.eof_reached():
		var text:=f.get_line()
		if text=="": continue
		var q=JSON.parse_string(text)
		if q is Dictionary and q.has("t") and q.has("team"): lines.append(q)
	return {"bots":head.bots,"lines":lines}
