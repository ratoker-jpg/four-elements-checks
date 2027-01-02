extends "res://auto/battle.gd"
# A match of any number of sides on any map (a duel has two), one of them led by a person. Owns the units, the clock and the joining points
# for what comes later (economy, bot, fog).
signal unit_added(unit)
signal unit_gone(unit)
signal alarm(team,point,text)
signal over(winner)
signal wounded(victim,by,taken,left)      # harm done, for the journal of a replay (417): nothing of the rules listens
signal note(team,text)        # a short message for one side
var note_at=Vector2.INF       # where it happened, set right before the note; the interface leads the camera there
const Unit=preload("res://rts/unit.gd")
const HullHp=preload("res://rts/hull_hp.gd")
const DuelFleet=preload("res://rts/duel_fleet.gd")
const DuelFight=preload("res://rts/duel_fight.gd")
const Orders=preload("res://rts/orders.gd")
const Drill=preload("res://rts/drill.gd")
const Works=preload("res://rts/works.gd")
const Water=preload("res://rts/water.gd")
const Traits=preload("res://rts/traits.gd")
const Maps=preload("res://rts/maps.gd")
const Names=preload("res://rts/names.gd")
const Overload=preload("res://rts/overload.gd")

var book=preload("res://rts/rules.gd").all().control
var units={}               # id -> unit
var of_body={}             # node -> unit
var next_id=1
var orders
var drill
var sandbox=false
var day                    # the hours (day.gd)
var day_mode=""            # "cycle", "day", "night"; set before start(), empty takes the one of rules.json
var daylight=1.            # 0 night .. 1 day
var winner=-1
var sides=book.sides       # who plays: faction, map headquarters, what it does without a player
static var forced:Array=[]  # factions by team for checks and series of bots; empty: as above
var player=int(book.player)
var bases=[]               # the headquarters of each side
var lost=[]                # a side whose headquarters fell
var observer_notice:Callable    # the shell names a fallen side for a spectator
var camps=PackedInt32Array()     # side -> its alliance: sides[n].ally, else a camp of its own
var econ=preload("res://rts/rules.gd").all().economy
var purses=[]              # money, energy and level of each side (economy.gd)
var works
var comeback               # help for the side that has fallen behind (comeback.gd)
var woods                  # trees that fall and grow, bushes (woods.gd)
var drones                 # the repair drones of the headquarters (drones.gd)
var objects                # objects with buffs on the flanks (objects.gd)
var defend                 # tanks without orders answer for their own (defend.gd)
var traits                 # what differs between the factions (traits.gd)
var territory              # painted ground, set together with the fog (senses.gd)
# the fog tells where buildings may go: func(team,point)->bool, empty means everywhere
var explored:Callable
# joining points: anything with step(dt) added here runs with the match (economy, bot, fog)
var parts=[]
var posts             # turrets and radars (posts.gd)
# fog of war: func(team,unit)->bool, empty means everything is seen
var sight:Callable
# Read-only spectator callbacks installed only by the optional botwar journal.
var diagnostic_hq:Callable
var diagnostic_worker:Callable
var diagnostic_full:Callable
var diagnostic_order_id=-1
var diagnostic_bot_attempt_id=-1
var diagnostic_bot_attempt_serial=0
var diagnostic_policy_live=true
var diagnostic_actor="engine"
var diagnostic_tank:Callable
var diagnostic_isida:Callable
# the data of that fog (vision.gd), set together with it: a bot reads what its side remembers
var vision
static var duel_field        # of the map on the stage, whichever it is
static var duel_empty=[]     # seats of that map nobody took when the field was made
static var duel_solid        # what stood on the map before any seat was emptied

# To choose who plays, set `sides` before start(): [{faction, hq: number of the seat's headquarters in the map file, stance, ally}].
# Sides with the same `ally` number see for each other, do not hurt each other and win together.
# Left alone, every seat of the map gets a side: the first two from rules.json, the rest stand their ground.
# ---------- ground ----------
# Only the headquarters stand at the start: the ready-made plots of the old base are freed before the bake.
# `empty`: headquarters numbers of the seats nobody took; their place is free ground too.
static func duel_ground(stage,empty:=[]):
	var map=stage.map
	if duel_field and duel_field.map==map and duel_empty==empty: return duel_field
	map.hold()
	if duel_field and duel_field.map==map: map.solid=duel_solid.duplicate()
	else: duel_solid=map.solid.duplicate()
	duel_empty=empty.duplicate()
	var cleared=[]
	for q in map.data.buildings:
		if q.type=="hq" and not int(q.team) in empty: continue
		var p=map.pt(q.at)
		cleared.append(p)
		var half=Vector2.ONE*(7. if q.type=="hq" else 5.5)
		var a=((p-half-map.org)/LandMap.STEP).ceil()
		var b=((p+half-map.org)/LandMap.STEP).floor()
		for z in range(maxi(0,int(a.y)),mini(map.gz-1,int(b.y))+1):
			for x in range(maxi(0,int(a.x)),mini(map.gx-1,int(b.x))+1):
				if map.solid[z*map.gx+x]==3: map.solid[z*map.gx+x]=0
	var cache=stage.map_file.get_file().get_basename().trim_prefix("map_")
	if not empty.is_empty(): cache+="_without_"+"".join(empty.map(func(n): return str(n)))
	var key=stage.stamp+"duel"+str(cleared)
	duel_field=Field.new(map,[],key,Field.MapCache.OWN+"field_%s.dat"%cache,Field.MapCache.field(cache,stage.stamp,key+Field.BAKED))
	Water.new(map).weigh(duel_field)
	return duel_field

# ---------- start ----------
func start(main,run:String,seed_add:=0):
	stage=main
	mode=run
	sandbox=run=="sandbox"
	blind=DisplayServer.get_name()=="headless"
	rng.seed=int(book.seed)+seed_add
	for u in stage.units+stage.workers:
		if u.visible and not u.is_queued_for_deletion():
			saved.append(u)
			u.hide()
	if sides==book.sides: sides=Maps.sides(stage.map.data,book)
	if forced:
		sides=sides.duplicate(true)
		for i in mini(forced.size(),sides.size()): sides[i].faction=forced[i]
	camps.clear()
	for team in sides.size(): camps.append(int(sides[team].get("ally",-1-team)))
	var taken=sides.map(func(q): return int(q.hq))
	var empty=[]
	for q in stage.map.data.buildings: if q.type=="hq" and not int(q.team) in taken: empty.append(int(q.team))
	empty.sort()
	field=duel_ground(stage,empty)
	fleet=DuelFleet.new(field)
	fleet.rng.seed=rng.seed+1
	fleet.play=book.stance.hold_play
	fight=DuelFight.new(field,fleet,cfg)
	fight.sim=self
	fleet.water=Water.new(field.map)
	fight.water=fleet.water
	fight.rng.seed=rng.seed+2
	orders=Orders.new(self)
	drill=Drill.new(self)
	if not blind:
		fight.fx=preload("res://vfx/vfx.gd").new()
		add_child(fight.fx)
		fight.fx.set_process(false)
		fight.dust=stage.effects
	# the old battle code keeps two of everything per side
	for list in [made,losses,bag,bases,lost,fight.center]: list.clear()
	for team in sides.size():
		made.append(0)
		losses.append(0)
		bag.append([])
		bases.append(null)
		lost.append(false)
		fight.center.append(false)
	traits=Traits.new(self,mode!="bare")
	fleet.water.traits=traits
	day=preload("res://rts/day.gd").new(self,day_mode)
	parts.append(day)
	works=Works.new(self)
	parts.append(works)
	comeback=preload("res://rts/comeback.gd").new(self)
	parts.append(comeback)
	posts=preload("res://rts/posts.gd").new(self)
	parts.append(posts)
	drones=preload("res://rts/drones.gd").new(self)
	parts.append(drones)
	woods=preload("res://rts/woods.gd").new(self)
	fleet.woods=woods
	parts.append(woods)
	objects=preload("res://rts/objects.gd").new(self)
	parts.append(objects)
	var aim=traits.rule("aim")
	if aim.on: fight.aim=aim
	var guns=traits.rule("t1_guns")
	Tank.tune(guns.set if guns.on else {})
	Tank.through=guns.get("through",[]) if guns.on else []
	var pierce:Dictionary=guns.get("pierce",{})
	Tank.pierce=pierce.get("shares",[]) if guns.on and pierce.get("on",false) else []
	defend=preload("res://rts/defend.gd").new(self)
	parts.append(defend)
	setup()
	for team in sides.size():
		if not lost[team]: works.deposits.ranked(team)      # here, not in the middle of a fight
	preload("res://rts/replay/recorder.gd").from_env(self)      # a replay of this match, only when RTS_REPLAY asks (413)

func setup():
	for i in stage.map.data.buildings.size():
		var q=stage.map.data.buildings[i]
		var node=stage.works[i]
		if node.has_method("renew"): node.renew()      # the node is the map's and may come from the match before
		var team=-1
		for n in sides.size():
			if int(sides[n].hq)==int(q.team): team=n
		if q.type!="hq" or team<0:
			node.hide()
			node.set_process(false)
			continue
		node.show()
		node.set_color(color(team))
		var u=add_unit(team,"hq",node)
		u.at=stage.map.pt(q.at)
		u.half=float(econ.size.hq[0])
		u.tall=float(econ.size.hq[1])
		u.full=book.hq.hp
		u.hp_left=u.full
		u.seen_hp=u.full
		u.set_meta("front",Vector2(sin(deg_to_rad(q.yaw)),cos(deg_to_rad(q.yaw))))
		bases[team]=u
		if not blind:
			var burn=preload("res://rts/burn.gd").new()
			add_child(burn)
			burn.start(u,self)
	# a side the map has no headquarters for does not play
	for team in sides.size(): lost[team]=bases[team]==null
	works.deposits.stock_home()
	if mode=="bare": return          # checks and demos place their own machines
	for team in sides.size():
		var hq=bases[team]
		if hq==null: continue
		var out:Vector2=hq.get_meta("front")
		var flat=Vector2(-out.y,out.x)*works.build.hand(team)      # mirrored on a mirrored map
		for i in int(book.start.builders): spawn_worker(team,"builder",hq.at+out*11.+flat*(5.+i*4.),out)
		for i in int(book.start.harvesters): spawn_worker(team,"harvester",hq.at+out*(11.+i*5.5)-flat*4.,out)
		if sandbox and team<book.sandbox.armies.size():
			var army=book.sandbox.armies[team]
			var centre=Vector2(army.at[0],army.at[1])
			var face=Vector2(army.face[0],army.face[1]).normalized()
			var right=Vector2(-face.y,face.x)
			var list=book.sandbox.tanks
			for i in list.size():
				spawn_tank(team,list[i],centre+right*(i%4-1.5)*4.6-face*(i/4-1)*5.2,face)
		else:
			var list=book.start.tanks
			# clear of the lane in front of the headquarters, where harvesters back in
			for i in list.size(): spawn_tank(team,list[i],hq.at+out*17.+flat*(8.+i*4.),out)
		# a side that waits for the bot stands its ground and shoots back
		if stands(team):
			for u in units_of(team): if u.combat(): drill.start(u,{"type":"hold"})

# ---------- sides ----------
func hostile(a:int,b:int)->bool: return camps[a]!=camps[b]
func allies(team:int)->Array: return range(sides.size()).filter(func(n): return not hostile(team,n))      # itself among them
func stands(team:int)->bool: return sides[team].get("stance","")=="hold"
func color(team:int)->int: return book.factions.find(sides[team].faction)      # the colour index of the models
func ink(team:int)->Color: return preload("res://rts/paint.gd").ink(sides[team].faction,Color(str(book.ink[sides[team].faction])))
func lamp(team:int)->Color: return preload("res://rts/paint.gd").flag(sides[team].faction,Color(str(book.ink[sides[team].faction])))      # the light of its machines
# Every headquarters of the alliance is down: the match is lost for all of it.
func defeated(team:int)->bool:
	for n in lost.size(): if camps[n]==camps[team] and not lost[n]: return false
	return true
# Out of the game: a side goes with its own headquarters, an ally or not; the alliance wins or loses all the same.
# With "each" off in rules.json, "out", it plays on with what it has while an ally holds out.
func out(team:int)->bool: return lost[team] and book.out.each or defeated(team)
func won(team:int)->bool: return winner>=0 and not hostile(winner,team)
# A side of the only alliance that still has a headquarters, -1 while several have. Without `groups` every side is alone.
static func last_standing(out:Array,groups:=[])->int:
	var left=-1
	for n in out.size():
		if out[n]: continue
		if left<0: left=n
		elif groups.is_empty() or groups[n]!=groups[left]: return -1
	return left

# A headquarters is down: its side is out, the last one of an alliance ends the match for all of it. The match goes on
# while two alliances are left.
func defeat(team:int):
	var after=lost.duplicate()
	after[team]=true
	var gone_=allies(team).all(func(n): return after[n])
	# an ally that fell before has been seen to in its time
	var leaving=[team] if book.out.each else allies(team) if gone_ else []
	for n in leaving: orders.issue(n,units_of(n),{"type":"stop"},false)
	if book.out.blow_up and leaving: condemn(leaving)
	lost[team]=true
	if leaving and not gone_: objects.forsake(team)
	# the energy of a headquarters and whatever it was studying go down with it
	purses[team].hq=0
	works.research[team]=null
	var left=last_standing(lost,camps)
	if left>=0:
		winner=left
		over.emit(winner)
		return
	var notice=fallen_notice(team)
	for n in sides.size():
		if notice!="": note.emit(n,notice)
		elif n==team: note.emit(n,"Ваш штаб пал" if gone_ else ALONE if book.out.each else "Ваш штаб пал: командуй тем, что осталось")
		elif not hostile(n,team): note.emit(n,"Штаб союзника пал")
		else: note.emit(n,"Фракция выбыла из боя" if out(team) else "Штаб противника снесён")

func fallen_notice(team:int)->String:
	return observer_notice.call(team) if observer_notice.is_valid() else ""

# Said to a side that is out while its ally fights on, and kept on the screen (ui_state.gd).
const ALONE="Твой штаб снесли. Союзник ещё держится"

# What a side out of the game leaves behind blows up, one after another over a few seconds. Till its turn comes
# it is dead weight: it harms nobody and nobody earns anything by shooting it (see duel_fight.gd and hurt()).
var doomed=[]            # [when, unit id], the soonest first
func condemn(teams:Array):
	var all=units.values().filter(func(u): return u.alive and u.team in teams)
	all.sort_custom(func(a,b): return a.id<b.id)
	var step_s:float=float(book.out.seconds)/maxi(1,all.size())
	for i in all.size(): doomed.append([clock+step_s*(i+1),all[i].id])
	doomed.sort_custom(func(a,b): return a[0]<b[0])
func written_off(team:int)->bool: return book.out.blow_up and out(team)
func blow_up():
	while not doomed.is_empty() and doomed[0][0]<=clock:
		var u=units.get(doomed.pop_front()[1])
		if u==null or not u.alive: continue
		if not u.combat(): fall(u)
		else:
			# the way a machine dies in battle: the fight takes its crew out on the next step
			u.body.hp=0.
			u.body.alive=false

# Machines a player sits down to are not left on the "hold" the empty seat gave them.
func release(team:int):
	var held=units_of(team).filter(func(u): return u.combat() and u.order.type=="hold")
	if held: orders.issue(team,held,{"type":"stop"},false)
	for u in held: u.order.erase("stay")          # nobody told them so: they answer for their own

# What an army is worth: the prices of its machines, their levels and the health they have left.
func army_of(team:int)->float:
	var sum=0.
	for u in units_of(team):
		if u.alive and u.combat(): sum+=purses[team].tank_price(u.body.hull_type,u.body.turret_type)*(1.+.12*(u.body.hull_mod+u.body.turret_mod))*(.4+.6*u.body.hp/u.body.max_hp)
	return sum
# Less than that share of the strongest rival, and no ally with more: the side cannot turn it round by itself.
func outmatched(team:int,share:float)->bool:
	var strongest=0.
	for n in sides.size():
		if hostile(team,n) and not out(n): strongest=maxf(strongest,army_of(n))
	if army_of(team)>=strongest*share: return false
	return not allies(team).any(func(n): return n!=team and not out(n) and army_of(n)>=strongest*share)

# A side that sees no way back blows its own base up: everything it built falls, the headquarters last.
signal surrendered(team:int)
func surrender(team:int):
	if diagnostic_full.is_valid(): diagnostic_event("surrender",team,"Match.surrender",{})
	if winner>=0 or lost[team]: return
	surrendered.emit(team)
	for n in sides.size(): note.emit(n,"Соперник сдался" if hostile(n,team) else "Союзник сдался" if n!=team else "Вы сдались")
	var own=units_of(team).filter(func(u): return u.alive and u.building())
	own.sort_custom(func(a,b): return int(a.kind=="hq")<int(b.kind=="hq"))
	for u in own: fall(u)

# ---------- units ----------
func add_unit(team:int,kind:String,body:Node3D):
	var u=Unit.new()
	u.id=next_id
	next_id+=1
	u.team=team
	u.kind=kind
	u.body=body
	units[u.id]=u
	of_body[body]=u
	unit_added.emit(u)
	return u

func make_tank(team:int,k:Array)->Tank:
	var t=Tank.new()
	stage.add_child(t)
	t.setup(k[0],k[1],sides[team].faction,k[2],k[3])
	t.max_hp=HullHp.full(hulls,t.hull_type,t.hull_mod)
	t.hp=t.max_hp
	t.equip()
	t.righting=traits.righting(team)
	return t

func spawn_tank(team:int,k:Array,p:Vector2,dir:Vector2):
	var spot=open_spot(p)
	if not spot.is_finite(): return null
	var t=make_tank(team,[k[0],k[1],int(k[2]),int(k[3])])
	var m=fleet.add(t,team,spot,dir)
	m.lane=rng.randf_range(-.95,.95)
	return enlist_tank(team,t,m)

# A tank that stands on the ground joins the fight and the side.
func enlist_tank(team:int,t,m):
	made[team]+=1
	var c=fight.add(t,m)
	var u=add_unit(team,"tank",t)
	u.c=c
	u.m=m
	u.anchor=m.p
	u.seen_hp=t.hp
	works.tech.reached(team,t)
	works.tech.perks.dress(u)
	if diagnostic_full.is_valid(): diagnostic_attach_mover(u)
	if diagnostic_tank.is_valid(): diagnostic_tank.call("enlisted",u,{})
	return u

func spawn_worker(team:int,kind:String,p:Vector2,dir:Vector2):
	var w=stage.add_worker(kind,book.worker.mass[kind])
	w.rig.set_color(color(team))
	w.rig.set_process(false)
	var spot=open_spot(p)
	var m=fleet.add(w,team,spot if spot.is_finite() else field.settle(p,1.8),dir)
	m.lane=rng.randf_range(.2,.8)
	m.builder=kind=="builder"
	var u=add_unit(team,kind,w)
	u.m=m
	u.anchor=m.p
	u.full=book.worker.hp[kind]
	u.hp_left=u.full
	u.seen_hp=u.full
	if diagnostic_full.is_valid(): diagnostic_attach_mover(u)
	return u

func unit_of(body): return of_body.get(body)
func units_of(team:int)->Array: return units.values().filter(func(u): return u.team==team)
# The optional journal is an observer. The argument is evaluated once by its existing caller.
func diagnostic_predicate(value,team:int,site:String):
	if diagnostic_full.is_valid() and diagnostic_policy_live: diagnostic_full.call("predicate",team,"policy_branch",{"site":site,"result":true if value else false})
	return value

func diagnostic_choice(value,team:int,source:String,inputs:Dictionary):
	if diagnostic_full.is_valid() and diagnostic_policy_live: diagnostic_event("policy_choice",team,source,{"result":value,"inputs":inputs})
	return value

func diagnostic_event(kind:String,team:int,source:String,data:Dictionary):
	if diagnostic_full.is_valid(): diagnostic_full.call(kind,team,source,data)

func diagnostic_ref(u)->Dictionary:
	if u==null or not is_instance_valid(u): return {}
	var d={}
	for k in ["id","team","kind","seat","at","klass","endless"]:
		if k in u: d[k]=u.get(k)
	return d

func diagnostic_command(o:Dictionary)->Dictionary:
	var d={}
	for k in ["type","hull","gun","what","part","to","point","click","cell","at","yaw","tree","stay","aside","hull_mod","gun_mod","arrive","pace"]:
		if o.has(k): d[k]=o[k]
	for k in ["target","dep","dock"]:
		if o.has(k):
			var q=o[k]
			d[k]=diagnostic_ref(q) if typeof(q)==TYPE_OBJECT else q
	for k in ["group","targets"]:
		if o.has(k): d[k]=o[k].map(func(u): return diagnostic_ref(u))
	if o.has("plan"):
		var p=o.plan
		d.plan={"id":p.id,"type":p.type,"cell":p.cell,"cost":p.cost,"elements":p.get("elements",0.)}
	return d

func diagnostic_motion(event:String,data:Dictionary,unit:int,team:int):
	diagnostic_event("movement_"+event,team,"spectator_movement_state",data.merged({"unit":unit},true))

func diagnostic_attach_mover(u):
	if diagnostic_full.is_valid() and u.m!=null: u.m.diagnostic_motion=diagnostic_motion.bind(u.id,u.team)

func diagnostic_order_state(u)->Dictionary:
	var d=diagnostic_unit_state(u)
	d.alive=u.alive
	d.progress=u.progress
	for k in ["queue","phase","left","refit","pace","mode","level","older","rally","rest","fire","state","load"]:
		if u.job.has(k): d["job_"+k]=u.job[k]
	if u.combat() and is_instance_valid(u.body):
		d.hull_mod=u.body.hull_mod
		d.gun_mod=u.body.turret_mod
	return d

func diagnostic_unit_state(u)->Dictionary:
	return {"id":u.id,"kind":u.kind,"order":diagnostic_command(u.order),"queue":u.queue.map(func(q): return diagnostic_command(q))}


func visible_to(team:int,u)->bool: return not hostile(team,u.team) or not sight.is_valid() or sight.call(team,u)
# What the screen shows: with the map opened by the window of the developer, everything. The rules and the bots ask visible_to.
var eyes_open:=false
func seen(team:int,u)->bool: return eyes_open or visible_to(team,u)

func forget(u):
	if diagnostic_full.is_valid(): diagnostic_event("unit_removed",u.team,"Match.forget",{"unit":diagnostic_unit_state(u),"job_queue":u.job.get("queue",[]),"alive_before":u.alive})
	if u.m!=null and u.m.diagnostic_motion.is_valid(): u.m.diagnostic_motion=Callable()
	u.alive=false
	u.queue.clear()
	unseen.erase(u.id)
	units.erase(u.id)
	of_body.erase(u.body)
	owed.erase(u.body)
	unit_gone.emit(u)
	unhold(u)

# The order of a group names its members, the order of an attack its target: a unit that keeps such an order keeps
# itself, and with it everything it knows. An order is let go of when its unit leaves the match.
func unhold(u): u.order={"type":"idle"}

# a tank fell in the fight
func gone(c):
	var u=unit_of(c.tank)
	if u:
		var order=u.order         # the one an Isida puts back on its tracks takes it up again
		forget(u)
		works.tech.perks.fallen(u,order)

# Fire from higher ground hits harder, from below weaker. "Higher" is what hides a plateau from the eyes below it.
static var height_:Dictionary
var step_=float(JSON.parse_string(FileAccess.get_file_as_string("res://rts/vision_rules.json")).vision.cliff_tolerance)
func height_damage(from:Vector2,to:Vector2)->float:
	if height_.is_empty(): height_=preload("res://rts/rules.gd").all().height
	if not height_.on: return 1.
	var rise:float=stage.map.ground(from)-stage.map.ground(to)
	if rise>step_: return float(height_.down)
	return float(height_.up) if rise<-step_ else 1.

# Workers and buildings take damage through this door; a headquarters down ends the match. Returns what was taken.
func hurt(u,value:float,by=null)->float:
	if not u.alive or value<=0. or u.combat(): return 0.
	if by and u.kind!="tree" and (written_off(u.team) or written_off(by.team)): return 0.
	if u.kind=="drone": return drones.hurt(u,value)
	if u.kind=="tree": return woods.hurt(u,value,by)
	u.hit_at=clock
	if by: value*=height_damage(by.m.p,u.pos())*objects.mult(by.team,"damage")
	value=minf(value,u.hp_left)
	u.hp_left-=value
	wounded.emit(u,by,value,u.hp_left)
	if u.kind=="hq" and diagnostic_hq.is_valid(): diagnostic_hq.call("damage",u,value,by)
	elif diagnostic_full.is_valid(): diagnostic_event("non_tank_hp_change",u.team,"Match.hurt",{"target":diagnostic_ref(u),"source":diagnostic_ref(unit_of(by.tank)) if by!=null else {},"damage":value,"hp_before":u.hp_left+value,"hp_after":u.hp_left})
	if by:
		defend.struck(u,by)
		var k=float(econ.xp.building if u.building() else econ.xp.worker)
		var shooter=unit_of(by.tank)
		if shooter and not preload("res://rts/s_rules.gd").no_xp(econ): shooter.xp+=value*k*comeback.boost(by.team)
		works.stats[by.team].damage+=value
	if u.hp_left>.001: return value
	if value>0.: lethal_alarm(u)
	fall(u,by)
	return value
func damage_building(u,value:float): hurt(u,value)

# Only a real lethal HP transition reaches this notification, not removal or surrender.
func lethal_alarm(u):
	if u!=null and u.alive: alarm.emit(u.team,u.pos(),Names.alarm(u.kind))

func fall(u,by=null):
	u.hp_left=0.
	if by: works.stats[by.team].killed+=1
	forget(u)
	if u.building():
		if not works.late.drive.fell(u): works.ruin(u)
		if u==bases[u.team]: defeat(u.team)
		return
	fleet.remove(u.m)
	var w=u.body
	if blind: w.hide()
	else: w.destroy()
	retired.append([w,clock+6.5])

# ---------- time ----------
func roam(_c): pass

# A headquarters down: the match stands still.
func step(dt:float):
	if winner<0: super.step(dt)

func manage(dt:float):
	var t=Time.get_ticks_usec()
	for u in units.values():
		if u.m!=null: drill.tick(u,dt)
		var now:float=u.body.hp if u.c else u.hp_left
		if now<u.seen_hp-.01: alarm.emit(u.team,u.pos(),Names.alarm(u.kind))
		u.seen_hp=now
	t=lap("orders and healing",t)
	blow_up()
	for part in parts: part.step(dt)

# What stands in the picture, with a margin: the rest is animated a few times a second.
var eye_at:=Vector2.ZERO
var eye_far:=0.
func look_from():
	var cam:Camera3D=stage.cam
	var back:=cam.basis.z
	var p:=cam.position-back*(cam.position.y/maxf(.1,back.y))
	eye_at=Vector2(p.x,p.z)
	eye_far=cam.size*1.25+14.
func on_screen(p:Vector2)->bool: return p.distance_squared_to(eye_at)<eye_far*eye_far

const FAR_EVERY=16
var unseen={}            # unit id -> seconds its picture is behind
var turn_=0
# Seconds to move the picture of this unit by now; 0 while it waits out of sight.
func show_time(u,left:float)->float:
	var sum:float=unseen.get(u.id,0.)+left
	if not on_screen(u.pos()) and (turn_+u.id)%FAR_EVERY:
		unseen[u.id]=sum
		return 0.
	if unseen.has(u.id): unseen.erase(u.id)
	return sum

# Goes on with the step under way up to this piece of it (PARTS: to the end). The nodes hold the truth only meanwhile.
func reckon(to:int):
	if part==0:
		if winner>=0:
			owed_time=0.
			return
		tick=length()
		owed_time=maxf(0.,owed_time-tick)
	elif to<=part: return
	glide.restore()
	while part<to:
		step_part(part,tick)
		part+=1
	if part<PARTS:
		if not blind: glide.keep()
		return
	part=0
	if not blind and winner<0:
		look_from()
		glide.take()

# Tracks and dust: a part of the machines in sight each frame, the others now and then. The passed way is never lost.
func trail(dt:float):
	var i:int=turn_
	var near:=3 if dt<.009 or fleet.units.size()>MANY else 2       # on a fast screen a third at a time, forty times a second each
	if owed.size()>fleet.units.size():      # a machine taken out of the hall before it was born leaves its note behind
		for b in owed.keys(): if not is_instance_valid(b): owed.erase(b)
	for m in fleet.units:
		i+=1
		var b=m.body
		if not is_instance_valid(b) or b.has_meta("wreck"): continue
		var sum:float=owed.get(b,0.)+dt
		var close:=on_screen(m.p)
		if close and m.tank and b.visible: b.ride_belt()      # the belts keep up with the hull every frame, or they jerk under it
		if sum<.09 and i%(near if close else 6):
			owed[b]=sum
			continue
		owed.erase(b)
		if m.tank: stage.effects.tank(b,sum)
		else: b.step(stage.effects,sum)

# The match goes by steps of one length however fast the screen is; a slow computer takes longer steps instead of more of them.
# A big battle goes by longer steps: the number of machines decides it, never the speed of the computer, so a match repeats.
const TICK=1./60.
const TICK_MANY=1./30.
const MANY=45
const SLOW=1./25.
var tick:=TICK           # the length of the step under way
var glide=preload("res://rts/glide.gd").new(self)
var owed_time=0.         # of the match, not yet reckoned
var steady:=false        # a match run faster than the clock: more steps of the usual length, never longer ones
var heavy=false          # this frame carries the driving: what can wait (the count of the fog) waits for the next one
var part:=0              # of the step under way: the next piece to reckon, 0 when none is
var half_done:bool:
	get: return part>0
func length()->float: return TICK_MANY if fleet.units.size()>MANY else TICK
#     # the fight of this step is reckoned, the driving is not
var shell_step:=-1         # the step whose way the shells are drawn on, and how much of it has been shown
var shell_at:=0.
var lag=.5               # one frame, in steps: a step takes two frames, the picture waits for the second
# A long step costs more than a frame has. It is laid over all the frames before the next one, a piece here and a piece
# there: rules.json, "frames", off for now: at eighty frames a second there is nothing to lay it over (reports/89, part 12);
# RTS_SPREAD=off|on for measuring. The pieces go in the same order and the step is as long,
# so the match is the same. The picture is BEHIND of a step late: by then the step is ready at any speed of the screen.
var spread:bool=OS.get_environment("RTS_SPREAD")=="on" or (bool(preload("res://rts/traits.gd").rule("frames").spread) and OS.get_environment("RTS_SPREAD")!="off")
const BEHIND=.8125
const DEBT=2.            # steps the match may be behind the clock before it is brought up at any price
var pace:=1./120.        # a usual frame of late, in seconds of the match
func lay(left:float):
	pace=lerpf(pace,left,.15)
	if part==0: tick=length()
	# after one long frame the match is caught up a piece a frame, not all at once: that would make the next one long too
	var most:=ceili(pace/tick*PARTS-.25)+1
	while most>0:
		if part==0:
			tick=length()
			if owed_time<tick-1e-5: return
		var owed:float=owed_time-(tick if part==0 else 0.)
		var to:=mini(clampi(ceili((owed+left)/tick*PARTS-.25),1,PARTS),part+most)
		if to<=part: return
		most-=to-part
		reckon(to)
		if part>0: return

func frame(dt:float):
	if paused!=frozen: still(paused)
	if paused: return
	var left:float=minf(dt,.1)*rate
	if stage.effects: stage.effects.wait()      # a step and the thread of the tracks never go together
	ride(left)
	if not blind: enliven(left)

# On pause and under the results what moves by itself stands with the match: a bursting shield, the strain and the blast of
# a reactor, the cooling of new walls, the sparks of hits. The rest goes by the steps and frames of the match anyway.
var frozen:=false
func still(on:bool):
	frozen=on
	var mode:=Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	for u in units.values(): if is_instance_valid(u.body): u.body.process_mode=mode
	for pair in retired: if is_instance_valid(pair[0]): pair[0].process_mode=mode
	if is_instance_valid(fight.fx): fight.fx.process_mode=mode

# The steps that are due, and the machines and shells drawn on their way between them.
func ride(left:float):
	owed_time+=left
	if not half_done: tick=length()
	var fast:=left<=tick*.75
	var before:=part
	var was:int=ticks
	heavy=half_done and fast
	var laid:bool=spread and not steady and tick>TICK and owed_time<=maxf(tick*DEBT,left+tick)
	if laid:
		lay(left)
		heavy=fast and part<before      # the last piece is the longest
	elif left>SLOW and not steady:
		if half_done: reckon(PARTS)
		var n=ceili(owed_time/STEP_MAX)
		glide.restore()
		for i in n: step(owed_time/n)
		owed_time=0.
		if winner<0 and not blind:
			look_from()
			glide.take()
	else:
		if half_done: reckon(PARTS)
		while owed_time>=tick-1e-5:
			reckon(2 if fast and not blind else PARTS)
			if fast: break
	var busy:bool=part!=before or ticks!=was
	if blind: return
	turn_+=1
	look_from()
	if busy: glide.nod()
	# drawn a step and a frame behind: by then the next place is always known. While a step is half done its time counts too
	lag=lerpf(lag,BEHIND if laid else left/tick,.1)
	var ahead:float=owed_time/tick+float(half_done)
	var shell:=1. if left>SLOW and not laid and not steady else clampf(owed_time/tick,0.,1.)
	# a long frame shows the shells at the end of their way: there they wait for the next step and never fly back
	if shell_step==ticks: shell=maxf(shell,shell_at)
	shell_step=ticks
	shell_at=shell
	if laid: glide.pose(clampf(ahead-lag,-1.,1.),shell)
	else: glide.pose(1. if left>SLOW and not steady else (clampf(ahead-lag,0.,1.) if fast else clampf(ahead,0.,1.)),shell)

# What moves with every frame and is no part of the match.
func enliven(left:float):
	var u=Time.get_ticks_usec()
	flames(left)
	u=lap("explosions",u)
	trail(left)
	u=lap("tracks",u)
	stage.effects.finish(left)
	u=lap("prints",u)
	for q in units.values():
		if not q.worker(): continue
		var t:=show_time(q,left)
		if t>0.: q.body.rig._process(t)
	works.animate(left)
	drones.animate(left)
	woods.animate(left)
	lap("machines and houses",u)

# The end of finish() is not the end of the frame: the screen and the bots may look into the match once more. What names each
# other is let go of only when the match leaves the tree and nobody reads it any longer.
var ended:=false
func _exit_tree():
	if not ended: return
	works.let_go()
	for part in parts: if part.has_method("part_over"): part.part_over()      # the bots
	for u in units.values():
		u.queue.clear()
		unhold(u)
		u.job={}                  # a dock and the digger in it name each other too
	for m in fleet.units: m.near.clear()      # neighbours name each other

func finish():
	if frozen: still(false)          # the houses of the map stay with the map
	if has_meta("tape"): get_meta("tape").finish()      # a replay of a match nobody won is closed here
	woods.finish()
	works.finish()
	ended=true
	for u in units.values(): if u.worker(): u.body.queue_free()
	for q in stage.map.data.buildings.size():
		stage.works[q].show()
		stage.works[q].set_process(true)
		# the strain of a reactor does not stay on the house: nobody in the menu would let it cool
		var strain=Overload.of(stage.works[q])
		if strain: strain.stop()
		if stage.works[q].has_meta("driven"): stage.works[q].remove_meta("driven")
	for c in fight.crews: c.tank.queue_free()
	for pair in retired: if is_instance_valid(pair[0]): pair[0].queue_free()
	for u in saved: u.show()
	for d in get_tree().get_nodes_in_group("blast27"): d.queue_free()
	stage.map.wrecks.clear()
	if stage.effects: stage.effects.cut()      # there are none without a picture
	queue_free()
