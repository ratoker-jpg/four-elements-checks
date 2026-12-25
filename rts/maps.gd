extends RefCounted
# The list of maps and what a match has to know before one is loaded. maps/index.json is written by tools/mapgen.
#   world.map_name="crater"; await world.build()        the first map of a run
#   await world.change("pass")                          another one later
#   Maps.fit(4)                                         maps for four seats
const FOLDER="res://maps/"

# The maps of the game, then the ones from the store that were played last (random_map.gd).
static func index()->Array:
	var list=JSON.parse_string(FileAccess.get_file_as_string(FOLDER+"index.json")).maps
	var last=preload("res://rts/random_map.gd").recent()
	return list+(pool().filter(func(q): return q.id in last) if last else [])
# The store: random maps made beforehand for a computer without Python, pool_01 and so on.
const POOL="pool_"
static func pool()->Array:
	var file=FOLDER+"pool.json"
	return JSON.parse_string(FileAccess.get_file_as_string(file)).maps if FileAccess.file_exists(file) else []
static func names()->Array: return index().map(func(q): return q.id)
static func info(title:String)->Dictionary:
	for q in (pool() if title.begins_with(POOL) else index()): if q.id==title: return q
	return {}
static func fit(seats:int)->Array: return index().filter(func(q): return int(q.seats)>=seats)
# "canyon", "maps/canyon.json" and a full path all do.
static func path(title:String)->String:
	if title.begins_with("res://") or title.is_absolute_path(): return title
	return FOLDER+title.get_file().get_basename()+".json"
# The whole file with the land itself, wherever it lies.
static func land(title:String)->Dictionary:
	var q=JSON.parse_string(FileAccess.get_file_as_string(path(title)))
	return JSON.parse_string(FileAccess.get_file_as_string(q.land)) if q.has("land") else q
static func preview(title:String)->Texture2D:
	var im=Image.new()
	if im.load_png_from_buffer(FileAccess.get_file_as_bytes(FOLDER+"preview/"+title+".png"))!=OK: return null
	return ImageTexture.create_from_image(im)

# Which headquarters of the map each player of a lobby takes. camps: the alliance of every player, in the order of the
# seats. Allies are put close to each other and rivals far apart; the measure is the Wasp's road where the map file
# gives it (a ridge makes the straight line lie). The first player keeps the first place when that is no worse.
static func seating(title:String,camps:Array)->Array:
	var q=info(title)
	var places:Array=q.places
	var road={}
	var facts=q.get("facts")
	if facts: road=facts.get("wasp_s",{})
	var far=func(a:int,b:int)->float:
		var key="%d-%d"%[mini(a,b),maxi(a,b)]
		if road.has(key): return float(road[key])
		return Vector2(places[a].x-places[b].x,places[a].y-places[b].y).length()*50.
	var best={"score":INF,"pick":[]}
	var choose=func(self_,pick:Array):
		if pick.size()==camps.size():
			var near=0.
			var apart=0.
			var pairs=[0,0]
			for i in pick.size():
				for j in range(i+1,pick.size()):
					if camps[i]==camps[j]:
						near+=far.call(pick[i],pick[j])
						pairs[0]+=1
					else:
						apart+=far.call(pick[i],pick[j])
						pairs[1]+=1
			var score=(near/maxi(1,pairs[0])*4.-apart/maxi(1,pairs[1]))
			if score<best.score-.001:
				best.score=score
				best.pick=pick.duplicate()
			return
		for n in places.size():
			if not n in pick: self_.call(self_,pick+[n])
	choose.call(choose,[])
	return best.pick.map(func(n): return int(places[n].hq))

# A side for every headquarters of the map. The first ones as rules.json says, the rest take the factions still free.
static func sides(land:Dictionary,book:Dictionary)->Array:
	var out=[]
	var free=book.factions.duplicate()
	for q in book.sides:
		out.append(q.duplicate())
		free.erase(q.faction)
	var known=out.map(func(q): return int(q.hq))
	for b in land.buildings:
		if b.type!="hq" or int(b.team) in known or free.is_empty(): continue
		known.append(int(b.team))
		out.append({"faction":free.pop_front(),"hq":int(b.team),"stance":"hold"})
	return out
