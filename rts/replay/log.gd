extends RefCounted
# The journal of one match beside its replay (brief 417): same name, same ids of machines and houses, same clock of the
# match. The orders of every machine of both sides as they change, the orders given, building and production, money,
# shots and what they did, losses, what the bots hold in mind. A "part" of the match (step(dt)). IT ONLY READS: no dice,
# no orders, nothing of the rules is touched, so a match with it and without it is the same to the last shot.
# A line is "t=<seconds of the match> | word | key=value | ...".
const Names=preload("res://rts/names.gd")
const EXT=".журнал.txt"
const POLL=.2          # seconds between two looks at what every machine is doing
const MONEY=5.
const MIND=2.
const SUMMED=["vulcan","flamethrower","freeze","isida"]      # many times a second: a line a second

var sim
var file:FileAccess
var path:=""
var done:=false
var spent:=0                        # microseconds
var buf:=PackedStringArray()
var doing:={}                       # id -> what the last "машина" line said
var shots:={}                       # id -> shots counted
var hits:=[]                        # [victim id, its team, attacker id (0: none), taken, strength left] since the last step
var sums:={}                        # "from>to" -> [from, to, damage, strength left, shots, gun]
var minds:={}                       # team -> the last "бот" line
var due_poll:=0.
var due_money:=0.
var due_mind:=0.
var due_sum:=1.
var due_flush:=2.

static func beside(replay:String)->String: return replay.get_basename()+EXT

static func attach(match_,replay:String,who:String,levels:=[]):
	var r=new()
	if not r.begin(match_,replay,who,levels): return null
	match_.parts.append(r)
	match_.set_meta("journal",r)
	return r

func begin(match_,replay:String,who:String,levels:Array)->bool:
	sim=match_
	path=beside(replay)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	file=FileAccess.open(path,FileAccess.WRITE)
	if file==null: return false
	line("партия","номер=%s | повтор=%s | кто=%s | карта=%s | зерно=%d | правила=%s | стороны=%s"%[replay.get_file().get_basename(),replay.get_file(),who,str(sim.stage.map_name),sim.rng.seed,
		preload("res://rts/rules.gd").profile if preload("res://rts/rules.gd").profile!="" else "обычные",
		"; ".join(range(sim.sides.size()).map(func(n): return "%d %s %s"%[n,sim.sides[n].faction,levels[n] if n<levels.size() else ""]))])
	sim.orders.issued.connect(issued)
	sim.unit_added.connect(added)
	sim.unit_gone.connect(gone)
	sim.wounded.connect(wounded)
	sim.works.built.connect(func(u): line("построено","№=%d | сторона=%d | что=%s | место=%s"%[u.id,u.team,name_of(u),place(u.pos())]))
	sim.works.upgraded.connect(func(u,part): line("уровень","№=%d | сторона=%d | поднят=%s"%[u.id,u.team,"корпус" if part=="hull" else "пушка"]))
	sim.works.tech.event.connect(func(team,what,id): line("наука","сторона=%d | %s=%s"%[team,what,id]))
	sim.surrendered.connect(func(team): line("сдался","сторона=%d"%team))
	sim.over.connect(func(_w): finish())
	for u in sim.units.values(): added(u)
	return true

func line(what:String,more:String):
	if done: return
	buf.append("t=%.2f | %s | %s"%[sim.clock,what,more])
	if buf.size()>=400: flush()
func flush():
	if file==null or buf.is_empty(): return
	file.store_string("\n".join(buf)+"\n")
	file.flush()
	buf=PackedStringArray()

static func place(p:Vector2)->String: return "(%.0f,%.0f)"%[p.x,p.y]
static func name_of(u)->String:
	if u.kind=="tank": return "танк %s+%s M%d/%d"%[Names.HULLS.get(u.body.hull_type,u.body.hull_type),Names.GUNS.get(u.body.turret_type,u.body.turret_type),u.body.hull_mod,u.body.turret_mod]
	return Names.BUILDINGS.get(u.kind,Names.WORKERS.get(u.kind,u.kind))

func added(u): line("появился","№=%d | сторона=%d | кто=%s | место=%s"%[u.id,u.team,name_of(u),place(u.pos())])
func gone(u):
	var dead:bool=(not u.body.alive or u.body.hp<=0.) if u.c!=null else u.hp_left<=.001
	line("погиб" if dead else "убран","№=%d | сторона=%d | кто=%s | место=%s"%[u.id,u.team,name_of(u),place(u.pos())])
	doing.erase(u.id)
	shots.erase(u.id)

# The orders given through the one door, by the player or a bot: the houses' production and research among them.
func issued(team:int,list:Array,order:Dictionary,queued:bool):
	var more:="сторона=%d | кому=%s | что=%s"%[team,",".join(list.map(func(u): return str(u.id))),order.get("type","")]
	more+=aims(order)
	for key in ["what","hull","gun","part","to"]: if order.has(key) and not order[key] is Object: more+=" | %s=%s"%[key,str(order[key])]
	if queued: more+=" | в_очередь=да"
	line("приказ",more)
static func aims(order:Dictionary)->String:
	var out:=""
	var point=order.get("point",order.get("b") if order.get("leg",0)==1 else order.get("a"))
	if point is Vector2: out+=" | куда="+place(point)
	var target=order.get("target")
	if target!=null and typeof(target)==TYPE_OBJECT and is_instance_valid(target) and "id" in target: out+=" | цель=%d"%target.id
	return out

func wounded(victim,by,taken:float,left:float):
	if victim==null: return
	var from=sim.unit_of(by.tank) if by!=null and is_instance_valid(by.tank) else null
	hits.append([victim.id,victim.team,from.id if from else 0,taken,left])

# ---------- time ----------
func step(dt:float):
	if done: return
	var from:=Time.get_ticks_usec()
	var now:float=sim.clock
	fire()
	if now>=due_poll:
		due_poll=now+POLL-.001
		poll()
	if now>=due_sum:
		due_sum=now+1.
		tell_sums()
	if now>=due_money:
		due_money=now+MONEY
		money()
	if now>=due_mind:
		due_mind=now+MIND
		think()
	if now>=due_flush:
		due_flush=now+2.
		flush()
	spent+=Time.get_ticks_usec()-from

# A shot and what it did: the guns here strike at once, so the harm done by this crew since the last step is the shot's.
func fire():
	var left:=hits
	hits=[]
	for c in sim.fight.crews:
		var u=sim.unit_of(c.tank)
		if u==null: continue
		var before=shots.get(u.id)
		shots[u.id]=c.shots
		if before==null or c.shots==before: continue
		var mine:=left.filter(func(h): return h[2]==u.id)
		left=left.filter(func(h): return h[2]!=u.id)
		var aim=c.foe if c.foe!=null and c.foe.alive else sim.fight.aims.get(c)
		var at_:int=aim.id if aim!=null and "id" in aim else (sim.unit_of(aim).id if aim!=null and aim is Node and sim.unit_of(aim) else 0)
		var gun:String=c.tank.turret_type
		if gun in SUMMED:
			if mine.is_empty(): sum(u.id,at_,0.,-1.,c.shots-before,gun)
			for i in mine.size(): sum(u.id,mine[i][0],mine[i][3],mine[i][4],c.shots-before if i==0 else 0,gun)
			continue
		line("выстрел","№=%d | сторона=%d | пушка=%s | цель=%d | исход=%s"%[u.id,u.team,Names.GUNS.get(gun,gun),at_,
			"мимо (урона нет)" if mine.is_empty() else "попал: "+", ".join(mine.map(func(h): return "№%d −%d (осталось %d)"%[h[0],roundi(h[3]),maxi(0,roundi(h[4]))]))])
	# harm with no shot counted: streams, rams, fire, blasts, turrets
	for h in left: sum(h[2],h[0],h[3],h[4],0,"")
func sum(from:int,to:int,taken:float,hp:float,count:int,gun:String):
	var key:="%d>%d"%[from,to]
	if not sums.has(key): sums[key]=[from,to,0.,-1.,0,gun]
	var q:Array=sums[key]
	q[2]+=taken
	if hp>=0.: q[3]=hp
	q[4]+=count
func tell_sums():
	for q in sums.values():
		line("урон","от=%s | по=%d | за_секунду=%d%s%s"%[str(q[0]) if q[0] else "взрыв, огонь или турель",q[1],roundi(q[2]),
			" | выстрелов=%d"%q[4] if q[4] else ""," | осталось=%d"%maxi(0,roundi(q[3])) if q[3]>=0. else ""])
	sums.clear()

# What every machine is doing, told when it changes: an order given, or one the machine took up itself.
func poll():
	for u in sim.units.values():
		if u.m==null: continue
		var said:="приказ=%s%s"%[u.order.get("type","нет"),aims(u.order)]
		if doing.get(u.id)==said: continue
		doing[u.id]=said
		line("машина","№=%d | сторона=%d | %s | место=%s"%[u.id,u.team,said,place(u.pos())])

func money():
	for n in sim.sides.size():
		var p=sim.purses[n]
		line("деньги","сторона=%d | минералы=%d | элементы=%d | энергия=%d/%d | тир=%d"%[n,int(p.minerals),int(p.elements),p.used(),p.supply(),p.tier])

# Only what a bot itself keeps by name: its character, the state of its war, whom it chose, what it builds towards.
func think():
	for part in sim.parts:
		var s=part.get_script()
		if s==null or s.resource_path!="res://rts/bot/bot.gd": continue
		var said:="характер=%s | война=%s"%[part.style,part.war.state]
		if part.war.chosen>=0: said+=" | выбранный_враг=сторона %d"%part.war.chosen
		if part.war.aim>=0: said+=" | идёт_на=сторона %d"%part.war.aim
		if part.war.wave: said+=" | волна=%s"%",".join(part.war.wave.keys().map(func(k): return str(k)))
		said+=" | стройка=%s"%str(part.base.stage)
		if part.study.title!="": said+=" | доктрина=%s"%part.study.title
		if minds.get(part.team)==said: continue
		minds[part.team]=said
		line("бот","сторона=%d | уровень=%s | %s"%[part.team,part.level,said])

func finish():
	if done: return
	fire()
	tell_sums()
	money()
	line("конец","победитель=%d | длина=%.1f"%[sim.winner,sim.clock])
	done=true
	flush()
	if file: file.close()
	file=null
	if sim.has_meta("journal"): sim.remove_meta("journal")

# ---------- reading ----------
static func seconds_of(row:String)->float: return row.substr(2,row.find(" ",2)-2).to_float()
# The rows of [from, to] seconds.
static func cut(log_path:String,from:float,to:float)->PackedStringArray:
	var out:=PackedStringArray()
	var f:=FileAccess.open(log_path,FileAccess.READ)
	if f==null: return out
	while f.get_position()<f.get_length():
		var row:=f.get_line()
		if not row.begins_with("t="): continue
		var t:=seconds_of(row)
		if t>to: break
		if t>=from: out.append(row)
	return out
# id -> its last "машина" row not later than `at` seconds, for the ids asked.
static func orders_at(log_path:String,ids:Array,at:float)->Dictionary:
	var out:={}
	var want:={}
	for id in ids: want["| машина | №=%d |"%id]=id
	var f:=FileAccess.open(log_path,FileAccess.READ)
	if f==null or want.is_empty(): return out
	while f.get_position()<f.get_length():
		var row:=f.get_line()
		if not row.begins_with("t="): continue
		if seconds_of(row)>at+POLL: break
		var i:=row.find("| машина | №=")
		if i<0: continue
		var id:=row.substr(i+13).get_slice(" ",0).to_int()
		if id in ids: out[id]=row
	return out
