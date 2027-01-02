extends RefCounted
# The one boundary between the match and a tournament bot: snapshot() copies out plain values of what this side sees,
# apply() checks the bot's commands and hands them to Orders.issue. Never give the bot, or anything it feeds, a Match.
# Built on the P4 prototype of Dot (bridge/balance/0101/kit), reworked for several commands a turn.
const COMMANDS={
	"move":["point","stay"],"attack_move":["point","stay"],"patrol":["point","stay"],"attack":["target","stay"],"stop":[],"hold":[],
	"gather":["point"],"return_cargo":["dock"],"build":["target","what","cell","yaw"],"rally":["point"],"produce":["hull","gun","hull_mod","gun_mod"],
	"train":["what"],"research":[],"cancel":["at"],"upgrade":["part","hull_mod","gun_mod"],"demolish":[],"fell":["point"],"study":["what"],
	"modification":["to"],"pace":["to"],"refit":[],"trade":["to"],"ignite":[],"ward":["targets"],"factory_level":[]}
# for these the game's own words about a refusal are passed on: they speak of the side's own money, houses and seen ground
const TELLS=["build","produce","train","research","cancel","upgrade","demolish","study","modification","pace","refit","trade","ignite","ward","factory_level","rally","return_cargo"]
var sim
var team:int
var group:=64
var most:=3
var refs:Dictionary={}    # internal id -> the side's own numbering: no global counter and no gaps leak
var seq:=0
var current:Dictionary={} # token -> enemy seen in the last snapshot
var own:Dictionary={}
var receipts:Array=[]

func _init(match_,seat:int,limits:Dictionary):
	sim=match_
	team=seat
	group=int(limits.get("group",64))
	most=int(limits.get("commands_per_turn",3))

func token(u)->String:
	if not refs.has(u.id):
		seq+=1
		refs[u.id]="u%d"%seq
	return refs[u.id]

static func point(p:Vector2)->Array: return [snappedf(p.x,.01),snappedf(p.y,.01)]
static func mask(bits:PackedInt64Array)->String:
	var bytes=PackedByteArray()
	bytes.resize(bits.size()*8)
	for i in bits.size(): bytes.encode_s64(i*8,bits[i])
	return Marshalls.raw_to_base64(bytes)

func observed(u)->Dictionary:
	var row={"id":token(u),"team":u.team,"kind":u.kind,"point":point(u.pos()),"hp":snappedf(u.hp(),.1),"max_hp":u.max_hp(),"progress":snappedf(u.progress,.001)}
	if u.combat(): row.merge({"hull":u.body.hull_type,"gun":u.body.turret_type,"hull_mod":u.body.hull_mod,"gun_mod":u.body.turret_mod})
	# of a foreign headquarters only the level its look shows, never its purse or research
	if u.kind=="hq" and u.team!=team:
		var memory=sim.vision.remembered(team).get(u.id,{})
		row.tier=clampi(1+floori(float(memory.get("info",{}).get("grown",0.))),1,3)
	return row

func own_record(u)->Dictionary:
	var row=observed(u)
	row.order=str(u.order.get("type","idle"))
	row.orders=u.queue.map(func(q): return str(q.get("type","idle")))
	row.queue=[]
	# plain values only: no job objects, plan ids, targets or paths
	for q in u.job.get("queue",[]):
		if not q is Dictionary:
			if q is String: row.queue.append({"what":q})
			continue
		var safe={}
		for k in ["kind","what","id","hull","gun","hull_mod","gun_mod","mod","study","left","time","cost","elements"]:
			if q.has(k) and (q[k] is String or q[k] is int or q[k] is float): safe[k]=q[k]
		row.queue.append(safe)
	for k in ["load","store","phase","state","level","pace","mode","left"]:
		if u.job.has(k) and (u.job[k] is String or u.job[k] is int or u.job[k] is float): row[k]=u.job[k]
	if u.job.get("rally",null) is Vector2 and u.job.rally.is_finite(): row.rally=point(u.job.rally)
	return row

# The ore a player's screen shows: what is seen now, and the deposits near the own headquarters, known from the start.
func ore()->Array:
	var out=[]
	var deps=sim.works.deposits
	var hq=sim.bases[team]
	for d in deps.list:
		var seen:bool=sim.vision.sees(team,d.at)
		if not seen and (hq==null or d.at.distance_to(hq.at)>=float(deps.HOME)): continue
		var row={"point":point(d.at),"class":d.klass,"radius":d.r,"infinite":d.endless,"visible":seen}
		if seen:
			row.remaining=int(d.left)
			row.depleted=d.dead
		out.append(row)
	return out

func snapshot(turn:int)->Dictionary:
	own.clear()
	current.clear()
	var us=[]
	var them=[]
	var ids=sim.units.keys()
	ids.sort()
	for id in ids:
		var u=sim.units[id]
		if not u.alive: continue
		if u.team==team:
			own[token(u)]=u
			us.append(own_record(u))
		elif sim.visible_to(team,u):
			current[token(u)]=u
			them.append(observed(u))
	var memory=[]
	var known=sim.vision.remembered(team)
	for id in known:
		var b=known[id]
		if b.team==team: continue
		memory.append({"team":b.team,"point":point(b.pos),"kind":str(b.info.get("kind",""))})
	var radar=[]
	for b in sim.posts.blips_of(team): radar.append({"point":point(b.at),"time":b.time})
	var p=sim.purses[team]
	var items=sim.works.tech.view(team).items
	var research={}
	for id in items:
		var it=items[id]
		research[id]={"state":it.state,"price":it.price,"left":it.left,"done":it.done,"need":it.need}
	var fog=sim.vision
	var eyes=fog.sides[team]
	# the objects on the flanks and the buffs, as the panel of the player shows them
	var things=sim.objects.view(team).map(func(q): return {"point":point(q.at),"owner":q.owner,"buff":q.buff,"title":q.title,"closed_for":snappedf(q.left,.1),"holder":q.holder,"hold":snappedf(q.hold,.01),"contest":q.contest,"soon":q.soon})
	var buffs=sim.objects.active(team).map(func(q): return {"buff":q.buff,"left":snappedf(q.left,.1),"bad":q.bad})
	var out={"v":1,"objects":things,"buffs":buffs,"turn":turn,"time":snappedf(sim.clock,.01),"team":team,"daylight":snappedf(sim.daylight,.001),
		"own":us,"enemies":them,"remembered":memory,"ore":ore(),"radar":radar,
		"economy":{"minerals":int(p.minerals),"elements":snappedf(p.elements,.01),"raw":p.stock,"tier":p.tier,"energy_used":p.used(),"energy_supply":p.supply(),"energy_cap":p.cap()},
		"research":research,"receipts":receipts,
		"fog":{"origin":point(fog.org),"width":fog.w,"height":fog.h,"words_per_row":fog.words,"visible":mask(eyes.visible),"explored":mask(eyes.explored)}}
	receipts=[]
	return out

# ---------- commands ----------
func integer(x,lo:int,hi:int)->bool: return (x is int or x is float) and is_finite(float(x)) and float(x)==floorf(float(x)) and x>=lo and x<=hi
func number(x)->bool: return (x is int or x is float) and is_finite(float(x)) and absf(float(x))<=100000.
func word(x)->bool: return x is String and x.length()<=100
func fields(d:Dictionary,allowed:Array)->bool: return d.keys().all(func(k): return k is String and k in allowed)
func vector(raw)->bool: return raw is Array and raw.size()==2 and number(raw[0]) and number(raw[1])
func vec(raw:Array)->Vector2: return Vector2(float(raw[0]),float(raw[1]))
func inside(p:Vector2)->bool: return Rect2(sim.vision.org,Vector2(sim.vision.w,sim.vision.h)).has_point(p)

func owned_units(ids)->Variant:
	if not ids is Array or ids.size()>group: return null
	var out=[]
	for key in ids:
		if not word(key): return null
		var u=own.get(key)
		if u==null or not u.alive or u.team!=team or u in out: return null
		out.append(u)
	return out

func visible_area(c:Vector2,r:float)->bool:
	for dx in range(-ceili(r),ceili(r)+1):
		for dz in range(-ceili(r),ceili(r)+1):
			if not sim.vision.sees(team,c+Vector2(dx,dz)): return false
	return true

# The commands of one turn, in the bot's order. Returns the receipts, which the bot also gets with its next state.
func apply(commands)->Array:
	receipts=[]
	if not commands is Array: return receipts
	for i in commands.size():
		if i>=most:
			receipts.append({"n":i,"status":"LIMIT","done":[]})
			break
		var got=one(commands[i])
		got.n=i
		receipts.append(got)
	return receipts

static func no(status:String,why:="")->Dictionary:
	var out={"status":status,"done":[]}
	if why!="": out.reason=why
	return out

func one(cmd)->Dictionary:
	if not cmd is Dictionary or not fields(cmd,["units","queued","order"]) or not cmd.get("queued",false) is bool or not cmd.get("order") is Dictionary: return no("INVALID","приказ не того вида")
	var src:Dictionary=cmd.order
	var type=src.get("type")
	if not word(type) or not COMMANDS.has(type): return no("INVALID","нет такого приказа")
	if not fields(src,["type"]+COMMANDS[type]): return no("INVALID","лишнее поле приказа "+type)
	var actors=owned_units(cmd.get("units"))
	if actors==null or actors.is_empty(): return no("UNAVAILABLE","нет таких своих машин или домов")
	var dest={"type":type}
	for k in src.keys():
		var x=src[k]
		match k:
			"type": pass
			"point":
				if not vector(x) or not inside(vec(x)): return no("INVALID","point вне карты")
				dest.point=vec(x)
			"cell":
				if not vector(x) or not integer(x[0],-10000,10000) or not integer(x[1],-10000,10000): return no("INVALID","cell: два целых")
				dest.cell=Vector2i(int(x[0]),int(x[1]))
			"stay":
				if not x is bool: return no("INVALID","stay: True или False")
				dest[k]=x
			"target":
				if not word(x): return no("INVALID","target: имя")
				var u=current.get(x) if type=="attack" else own.get(x)
				if u==null or not u.alive or (type=="attack" and (not sim.hostile(team,u.team) or not sim.visible_to(team,u))) or (type=="build" and u.team!=team): return no("UNAVAILABLE")
				dest.target=u
			"targets":
				var targets=owned_units(x)
				if targets==null or not targets.all(func(u): return u.combat()): return no("UNAVAILABLE")
				dest.targets=targets
			"dock":
				if not word(x): return no("INVALID","dock: имя")
				var u=own.get(x)
				if u==null or not u.alive or not u.kind in ["hq","outpost"]: return no("UNAVAILABLE")
				dest.dock=u.id
			"yaw":
				if not number(x) or not float(x) in [-1.,0.,90.,180.,270.]: return no("INVALID","yaw: -1, 0, 90, 180, 270")
				dest.yaw=float(x)
			"hull_mod","gun_mod":
				if not integer(x,0,3): return no("INVALID",k+": 0..3")
				dest[k]=int(x)
			"at":
				if not integer(x,-1,100): return no("INVALID","at: число")
				dest.at=int(x)
			"to":
				if type=="trade":
					if not x is String or not x in ["elements","minerals"]: return no("INVALID","to: elements или minerals")
					dest.to=x
				else:
					if not integer(x,-1 if type=="pace" else 0,1 if type=="pace" else 3): return no("INVALID","to: не то число")
					dest.to=int(x)
			"part","what","hull","gun":
				if not word(x): return no("INVALID",k+": имя")
				dest[k]=x
	if type in ["move","attack_move","patrol","gather","rally","fell"] and not dest.has("point"): return no("INVALID","нужен point")
	if type=="attack" and not dest.has("target"): return no("INVALID","нужен target")
	if type=="gather":
		var dep=sim.works.deposits.at(dest.point)
		var hq=sim.bases[team]
		# only a deposit the side knows of: seen now, or by its own headquarters
		if dep==null or not (sim.vision.sees(team,dep.at) or hq!=null and dep.at.distance_to(hq.at)<float(sim.works.deposits.HOME)): return no("UNAVAILABLE")
	if type=="fell":
		if not sim.vision.sees(team,dest.point): return no("UNAVAILABLE")
		var idx:int=sim.woods.at(dest.point)
		if idx<0 or not sim.vision.sees(team,sim.woods.list[idx].at): return no("UNAVAILABLE")
	if type=="build":
		if dest.has("target"):
			if src.size()!=2: return no("INVALID","достройка: только type и target")
		elif not dest.get("what","") in sim.works.build.TYPES or not dest.has("cell"): return no("INVALID","нужны what и cell")
		else:
			var center:Vector2=sim.works.build.centre(dest.cell)
			var half:float=float(sim.econ.size[dest.what][0])
			if not inside(center) or not visible_area(center,half+4.): return no("UNAVAILABLE","площадка и подход к ней должны быть на виду")
			var yaw:float=dest.get("yaw",-1.)
			for angle in [0.,90.,180.,270.] if yaw<0. else [yaw]:
				var apron:Rect2=sim.works.build.apron(dest.what,center,angle)
				if apron.size!=Vector2.ZERO and not visible_area(apron.get_center(),maxf(apron.size.x,apron.size.y)*.5): return no("UNAVAILABLE","площадка и подход к ней должны быть на виду")
			dest._exact=true    # the exact cell: the game's search of a neighbour would look where the side does not
	if type=="produce" and (not sim.econ.price.hull.has(dest.get("hull","")) or not sim.econ.price.gun.has(dest.get("gun",""))): return no("INVALID","нет такого корпуса или пушки")
	if type=="train" and not dest.get("what","") in ["builder","harvester"]: return no("INVALID","what: builder или harvester")
	if type=="study" and not sim.works.tech.book.has(dest.get("what","")): return no("INVALID","нет такого исследования")
	if type=="upgrade" and not dest.get("part","") in ["hull","gun","both"]: return no("INVALID","part: hull, gun, both")
	if type in ["pace","modification","trade"] and not dest.has("to"): return no("INVALID","нужен to")
	if type=="modification" and dest.to>1 and actors.any(func(u):return u.kind=="separator"): return no("INVALID","to: 0 или 1")
	var result=sim.orders.issue(team,actors,dest,cmd.get("queued",false))
	var done=[]
	for u in result.done:
		if u.team==team and refs.has(u.id): done.append(refs[u.id])
	var out={"status":"OK" if not done.is_empty() else "UNAVAILABLE","done":done,"type":type}
	if done.is_empty() and type in TELLS: out.reason=str(result.reason)
	return out
